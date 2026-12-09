import Foundation
import SwiftData
import Testing
@testable import Inkstone

@Suite struct StoreFailureTests {
    @Test func copyDataTakesTheStoreItsLogAndAllBackups() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appending(path: "StoreFailureTests-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: root) }
        let support = root.appending(path: "Application Support")
        let backup = support.appending(path: "Backups/before-v8.0.0-x")
        try fileManager.createDirectory(at: backup, withIntermediateDirectories: true)
        let store = support.appending(path: "default.store")
        try Data("store".utf8).write(to: store)
        try Data("wal".utf8).write(to: URL(filePath: store.path + "-wal"))
        try Data("old".utf8).write(to: backup.appending(path: "default.store"))
        let destination = root.appending(path: "Desktop")
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        let copy = try StoreFailure(storeURL: store, message: "x").copyData(to: destination)

        #expect(copy.deletingLastPathComponent().standardizedFileURL == destination.standardizedFileURL)
        #expect(try String(contentsOf: copy.appending(path: "default.store"), encoding: .utf8) == "store")
        #expect(fileManager.fileExists(atPath: copy.appending(path: "default.store-wal").path))
        #expect(try String(contentsOf: copy.appending(path: "Backups/before-v8.0.0-x/default.store"), encoding: .utf8) == "old")
        // The originals stay.
        #expect(fileManager.fileExists(atPath: store.path))
    }

    @Test func backupsRepeatUntilTheStoreHasOpened() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appending(path: "StoreBackupTests-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: root) }
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let store = root.appending(path: "default.store")
        try Data("store".utf8).write(to: store)
        let suite = "inkstone.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let version = Schema.Version(9, 0, 0)
        let backups = root.appending(path: "Backups")
        func count() -> Int { (try? fileManager.contentsOfDirectory(atPath: backups.path).count) ?? 0 }

        // The backup fails (a file is in the way): the next launch tries again.
        try Data().write(to: backups)
        StoreBackup.backUpIfSchemaChanged(storeURL: store, version: version, defaults: defaults)
        try fileManager.removeItem(at: backups)
        StoreBackup.backUpIfSchemaChanged(storeURL: store, version: version, defaults: defaults)
        #expect(count() == 1)

        // Not opened yet (say the migration failed): still backed up on the next launch.
        StoreBackup.backUpIfSchemaChanged(storeURL: store, version: version, defaults: defaults)
        #expect(count() == 2)

        // Once it opened under this version, no more.
        StoreBackup.markOpened(version: version, defaults: defaults)
        StoreBackup.backUpIfSchemaChanged(storeURL: store, version: version, defaults: defaults)
        #expect(count() == 2)
        StoreBackup.backUpIfSchemaChanged(storeURL: store, version: Schema.Version(10, 0, 0), defaults: defaults)
        #expect(count() == 3)
    }
}
