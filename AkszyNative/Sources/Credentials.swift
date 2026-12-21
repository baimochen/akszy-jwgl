import Foundation
import Security

/// 账号密码存钥匙串，账号列表存 UserDefaults。
enum Credentials {
    static let service = "com.akszy.jwgl"
    static let listKey = "saved_usernames"

    static var usernames: [String] {
        get { UserDefaults.standard.stringArray(forKey: listKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: listKey) }
    }

    static func remember(username: String) {
        var list = usernames.filter { $0 != username }
        list.insert(username, at: 0)
        usernames = Array(list.prefix(6))
    }

    static func forget(username: String) {
        usernames = usernames.filter { $0 != username }
        deletePassword(for: username)
    }

    // MARK: 钥匙串
    private static func query(_ username: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: username]
    }

    static func savePassword(_ password: String, for username: String) {
        let data = Data(password.utf8)
        SecItemDelete(query(username) as CFDictionary)
        var attrs = query(username)
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(attrs as CFDictionary, nil)
    }

    static func password(for username: String) -> String? {
        var q = query(username)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func deletePassword(for username: String) {
        SecItemDelete(query(username) as CFDictionary)
    }

    // MARK: 通用加密密钥存储（用于持久化 EMP IM 会话等敏感令牌）
    private static func secretQuery(service: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func saveSecretData(_ data: Data, service: String, account: String) {
        let q = secretQuery(service: service, account: account)
        SecItemDelete(q as CFDictionary)
        var attrs = q
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(attrs as CFDictionary, nil)
    }

    static func loadSecretData(service: String, account: String) -> Data? {
        var q = secretQuery(service: service, account: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return data
    }

    static func deleteSecretData(service: String, account: String) {
        SecItemDelete(secretQuery(service: service, account: account) as CFDictionary)
    }
}
