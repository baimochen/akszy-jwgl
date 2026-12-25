import CryptoKit
import Foundation
import Security

/// 账号密码存钥匙串（带进程内缓存减少重复授权弹窗），账号列表存 UserDefaults。
/// macOS 自签名构建（ad-hoc codesign）每次重编译后 CDHash 会变化，
/// 因此应用级令牌（EMP IM 会话、DeepSeek API Key）改存 Application Support 0700/0600 私有文件，
/// 与 CookieFile 保持一致，避免每次启动反复弹钥匙串密码框。
enum Credentials {
    static let service = "com.akszy.jwgl"
    static let listKey = "saved_usernames"

    private static let cacheLock = NSLock()
    private static var passwordCache: [String: String?] = [:]
    private static var secretCache: [String: Data?] = [:]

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

    // MARK: 钥匙串（登录密码）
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
        cacheLock.lock()
        passwordCache[username] = password
        cacheLock.unlock()
    }

    static func password(for username: String) -> String? {
        cacheLock.lock()
        if let cached = passwordCache[username] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        var q = query(username)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let result: String?
        if SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data {
            result = String(data: data, encoding: .utf8)
        } else {
            result = nil
        }

        cacheLock.lock()
        passwordCache[username] = result
        cacheLock.unlock()
        return result
    }

    static func deletePassword(for username: String) {
        SecItemDelete(query(username) as CFDictionary)
        cacheLock.lock()
        passwordCache[username] = nil
        cacheLock.unlock()
    }

    // MARK: 通用应用级密钥存储（EMP IM 会话 / DeepSeek API Key）
    private static func secretCacheKey(service: String, account: String) -> String {
        "\(service)::\(account)"
    }

    #if os(macOS)
    private static func secretFileURL(service: String, account: String) -> URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSup.appendingPathComponent("AkszyJW/secrets", isDirectory: true)
        let digest = SHA256.hash(data: Data("\(service)::\(account)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return dir.appendingPathComponent("\(digest).bin")
    }
    #endif

    private static func secretQuery(service: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func saveSecretData(_ data: Data, service: String, account: String) {
        let key = secretCacheKey(service: service, account: account)
        #if os(macOS)
        let url = secretFileURL(service: service, account: account)
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        #else
        let q = secretQuery(service: service, account: account)
        SecItemDelete(q as CFDictionary)
        var attrs = q
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(attrs as CFDictionary, nil)
        #endif
        cacheLock.lock()
        secretCache[key] = data
        cacheLock.unlock()
    }

    static func loadSecretData(service: String, account: String) -> Data? {
        let key = secretCacheKey(service: service, account: account)
        cacheLock.lock()
        if let cached = secretCache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let result: Data?
        #if os(macOS)
        let url = secretFileURL(service: service, account: account)
        result = try? Data(contentsOf: url)
        #else
        var q = secretQuery(service: service, account: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data {
            result = data
        } else {
            result = nil
        }
        #endif

        cacheLock.lock()
        secretCache[key] = result
        cacheLock.unlock()
        return result
    }

    static func deleteSecretData(service: String, account: String) {
        let key = secretCacheKey(service: service, account: account)
        #if os(macOS)
        try? FileManager.default.removeItem(at: secretFileURL(service: service, account: account))
        // 顺带清理旧版本可能残留的钥匙串条目（不触发读取弹窗）
        SecItemDelete(secretQuery(service: service, account: account) as CFDictionary)
        #else
        SecItemDelete(secretQuery(service: service, account: account) as CFDictionary)
        #endif
        cacheLock.lock()
        secretCache[key] = nil
        cacheLock.unlock()
    }
}
