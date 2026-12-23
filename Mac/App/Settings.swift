import Foundation
import Security

/// Everything is in the app's own preferences, except the password, which is in the Keychain.
struct Settings {
    var defaults = UserDefaults.standard

    var address: String {
        get { defaults.string(forKey: "address") ?? "" }
        nonmutating set { defaults.set(newValue, forKey: "address") }
    }
    var alerts: Bool {
        get { defaults.object(forKey: "alerts") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "alerts") }
    }
    var memory: AlertMemory? {
        get { defaults.data(forKey: "alertMemory").flatMap { try? JSONDecoder().decode(AlertMemory.self, from: $0) } }
        nonmutating set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "alertMemory") }
    }
}

enum Keychain {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: Bundle.main.bundleIdentifier ?? "com.heyitsbrian.soteria",
        kSecAttrAccount: "server password",
    ]

    static func read() -> String? {
        var out: CFTypeRef?
        let query = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns what went wrong, or nil.
    static func save(_ password: String) -> String? {
        let value = [kSecValueData: Data(password.utf8)]
        var status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil)
        }
        guard status != errSecSuccess else { return nil }
        return SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
    }
}
