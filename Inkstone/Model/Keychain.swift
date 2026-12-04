import Foundation
import Security
import Synchronization

/// API keys are stored in the login Keychain, never in the SwiftData store.
///
/// Reads are cached in memory for the life of the process: every Keychain read can trigger a
/// macOS access prompt (always, for ad-hoc–signed debug builds whose signature changes on each
/// build), so we read each key at most once per launch.
nonisolated enum Keychain {
    private static let service = "app.inkstone.api-key"
    /// `nil` value = looked up and not found.
    private static let cache = Mutex<[UUID: String?]>([:])

    /// What a Keychain read found. `failed` (the access prompt was denied, the keychain is locked…)
    /// is not the same as "no key": a request must not go out without the key the author saved.
    enum Lookup: Equatable {
        case found(String)
        case missing
        case failed(OSStatus)
    }

    static func lookup(for id: UUID) -> Lookup {
        if let cached = cache.withLock({ $0[id] }) { return cached.map(Lookup.found) ?? .missing }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let key = (result as? Data).flatMap({ String(data: $0, encoding: .utf8) }) else { return .failed(status) }
            cache.withLock { $0[id] = .some(key) }
            return .found(key)
        case errSecItemNotFound:
            cache.withLock { $0[id] = .some(nil) }
            return .missing
        default:
            // Not cached: the next request asks again.
            return .failed(status)
        }
    }

    static func apiKey(for id: UUID) -> String? {
        if case let .found(key) = lookup(for: id) { return key }
        return nil
    }

    @discardableResult
    static func setAPIKey(_ key: String, for id: UUID) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        // Saving the same value again would delete + re-add the item and reset its access list.
        if cache.withLock({ $0[id] }) == .some(trimmed.isEmpty ? nil : trimmed) { return true }

        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
        ]
        SecItemDelete(base as CFDictionary)
        guard !trimmed.isEmpty else {
            cache.withLock { $0[id] = .some(nil) }
            return true
        }
        var item = base
        item[kSecValueData as String] = Data(trimmed.utf8)
        item[kSecAttrLabel as String] = "Inkstone API key"
        let ok = SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        cache.withLock { $0[id] = ok ? .some(trimmed) : nil }
        return ok
    }

    static func deleteAPIKey(for id: UUID) {
        setAPIKey("", for: id)
    }
}
