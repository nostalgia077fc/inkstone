import Foundation
import SwiftData

/// Copies the SwiftData store aside before a new schema version opens it for the first time, so a
/// failed migration can never cost the user their writing. Backups live next to the store in
/// `Application Support/Backups/<version>-<timestamp>/`; the newest 5 are kept.
enum StoreBackup {
    private static let versionKey = "storeSchemaVersion"

    /// Backs the store up unless this schema version has already opened it (`markOpened`). Until then,
    /// every launch backs it up again: a failed backup or a failed migration never leaves the next
    /// attempt without one.
    static func backUpIfSchemaChanged(storeURL: URL, version: Schema.Version, defaults: UserDefaults = .standard) {
        let current = label(version)
        guard defaults.string(forKey: versionKey) != current else { return }
        do {
            try backUp(storeURL: storeURL, label: "before-v\(current)")
        } catch {
            NSLog("Inkstone: store backup failed: \(error)")
        }
    }

    /// The store opened (and migrated) under this schema version: no more backups before it.
    static func markOpened(version: Schema.Version, defaults: UserDefaults = .standard) {
        defaults.set(label(version), forKey: versionKey)
    }

    private static func label(_ version: Schema.Version) -> String {
        "\(version.major).\(version.minor).\(version.patch)"
    }

    /// Copies the store (with its write-ahead log) to `Backups/<label>-<timestamp>/`, keeping the newest 5.
    static func backUp(storeURL: URL, label: String) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: storeURL.path) else { return }
        let stamp = ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-")
        let root = storeURL.deletingLastPathComponent().appending(path: "Backups")
        // Two backups within the same second get their own folders too.
        var folder = root.appending(path: "\(label)-\(stamp)")
        var attempt = 2
        while fileManager.fileExists(atPath: folder.path) {
            folder = root.appending(path: "\(label)-\(stamp)-\(attempt)")
            attempt += 1
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        // The store plus its write-ahead log and shared-memory files.
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: storeURL.path + suffix)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.copyItem(at: source, to: folder.appending(path: source.lastPathComponent))
            }
        }
        prune(root, keep: 5)
    }

    #if DEBUG
    /// Debug builds: `TestStores/<name>/default.store` next to the real store, copied from it the first time.
    /// Names starting with `fresh` start empty instead, as on a first launch.
    static func testCopy(of storeURL: URL, named name: String) -> URL {
        let fileManager = FileManager.default
        let folder = storeURL.deletingLastPathComponent().appending(path: "TestStores").appending(path: name)
        let copy = folder.appending(path: storeURL.lastPathComponent)
        guard !fileManager.fileExists(atPath: copy.path) else { return copy }
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        if name.hasPrefix("fresh") { return copy }
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: storeURL.path + suffix)
            if fileManager.fileExists(atPath: source.path) {
                try? fileManager.copyItem(at: source, to: URL(filePath: copy.path + suffix))
            }
        }
        return copy
    }
    #endif

    private static func prune(_ root: URL, keep: Int) {
        let fileManager = FileManager.default
        guard let folders = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey]) else { return }
        let sorted = folders.sorted {
            let a = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return a > b
        }
        for folder in sorted.dropFirst(keep) { try? fileManager.removeItem(at: folder) }
    }
}
