import Foundation
import Security

/// Логин/пароль облака в Keychain + флаг Face ID.
enum Keychain {
    private static let service = "ru.cherfam.cloud"

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func set(_ value: String, account: String) {
        guard let data = value.data(using: .utf8) else { return }
        SecItemDelete(query(account) as CFDictionary)
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    // MARK: - Учётные данные

    struct Credentials {
        var login: String
        var password: String
    }

    static var credentials: Credentials? {
        get {
            guard let login = get("login"), let password = get("password"), !login.isEmpty else { return nil }
            return Credentials(login: login, password: password)
        }
        set {
            if let newValue {
                set(newValue.login, account: "login")
                set(newValue.password, account: "password")
            } else {
                delete("login")
                delete("password")
            }
        }
    }

    static var faceIDEnabled: Bool {
        get { get("faceid") == "1" }
        set { set(newValue ? "1" : "0", account: "faceid") }
    }
}
