import Foundation
import Security

/// API keys live in the login Keychain only, never in a file.
enum Keychain {
    static let vaultChanged = Notification.Name("AivantaVaultEntriesChanged")
    static let service = "ai.wakeupmonster.dive"
    static let vaultService = "ai.wakeupmonster.dive.vault"

    struct VaultEntry: Codable, Identifiable {
        var id: String
        var name: String
        var url: String
        var username: String
        var password: String
        var notes: String
        var updatedAt: Date
    }

    static func read(_ account: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ account: String, _ value: String) -> Bool {
        delete(account)
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
        ]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(q as CFDictionary)
    }

    /// Vault records are separate Keychain items. Nothing credential-related
    /// is written to preferences, trace logs, or sent to the model.
    static func vaultEntries() -> [VaultEntry] {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: vaultService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let rows = out as? [Data] else { return [] }
        return rows.compactMap { try? JSONDecoder().decode(VaultEntry.self, from: $0) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    static func saveVaultEntry(_ entry: VaultEntry) -> Bool {
        let encoded: Data
        do { encoded = try JSONEncoder().encode(entry) } catch { return false }
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: vaultService,
            kSecAttrAccount as String: entry.id,
        ]
        let update: [String: Any] = [kSecValueData as String: encoded]
        let status = SecItemUpdate(q as CFDictionary, update as CFDictionary)
        if status == errSecSuccess {
            NotificationCenter.default.post(name: vaultChanged, object: nil)
            return true
        }
        guard status == errSecItemNotFound else { return false }
        var add = q
        add[kSecValueData as String] = encoded
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let saved = SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        if saved { NotificationCenter.default.post(name: vaultChanged, object: nil) }
        return saved
    }

    static func deleteVaultEntry(_ id: String) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: vaultService,
            kSecAttrAccount as String: id,
        ]
        SecItemDelete(q as CFDictionary)
        NotificationCenter.default.post(name: vaultChanged, object: nil)
    }
}
