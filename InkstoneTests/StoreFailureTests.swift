import Foundation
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
}
