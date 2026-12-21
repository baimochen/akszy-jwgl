import Foundation

/// Cookie 存储：存放在 macOS 标准的 ~/Library/Application Support/AkszyJW/（目录 0700 / 文件 0600，不污染用户主目录），
/// 并自动清理/迁移早期版本遗留在 ~/akszy_cookies*.json 的文件，与 Python 工具共用登录态。
enum CookieFile {
    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSString(string: "~/Library/Application Support").expandingTildeInPath, isDirectory: true)
        return base.appendingPathComponent("AkszyJW", isDirectory: true)
    }()

    static let accountsDirectory: URL = {
        supportDirectory.appendingPathComponent("accounts", isDirectory: true)
    }()

    static var path: String {
        supportDirectory.appendingPathComponent("cookies.json").path
    }

    private static func accountPath(for username: String) -> String {
        let safe = username.replacingOccurrences(of: "[^a-zA-Z0-9_.-]", with: "_", options: .regularExpression)
        return accountsDirectory.appendingPathComponent("\(safe).json").path
    }

    private static func ensureSecureDirectories() {
        let fm = FileManager.default
        for dir in [supportDirectory, accountsDirectory] {
            if !fm.fileExists(atPath: dir.path) {
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
            } else {
                try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            }
        }
    }

    /// 一次性将早期版本写入 $HOME 根目录的 ~/akszy_cookies*.json 迁移进 Application Support 并删除原文件
    static func migrateLegacyHomeFilesIfNeeded() {
        ensureSecureDirectories()
        #if os(macOS)
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path

        let legacyActive = (home as NSString).appendingPathComponent("akszy_cookies.json")
        if fm.fileExists(atPath: legacyActive) {
            if !fm.fileExists(atPath: path) {
                try? fm.copyItem(atPath: legacyActive, toPath: path)
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            }
            try? fm.removeItem(atPath: legacyActive)
        }

        if let entries = try? fm.contentsOfDirectory(atPath: home) {
            for name in entries where name.hasPrefix("akszy_cookies_") && name.hasSuffix(".json") {
                let src = (home as NSString).appendingPathComponent(name)
                let acct = String(name.dropFirst("akszy_cookies_".count).dropLast(".json".count))
                let dst = accountPath(for: acct)
                if !acct.isEmpty, !fm.fileExists(atPath: dst) {
                    try? fm.copyItem(atPath: src, toPath: dst)
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst)
                }
                try? fm.removeItem(atPath: src)
            }
        }
        #endif
    }

    static func load(at filePath: String? = nil) -> [String: String] {
        migrateLegacyHomeFilesIfNeeded()
        let target = filePath ?? path
        guard let data = FileManager.default.contents(atPath: target),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: String]]
        else { return [:] }
        var map: [String: String] = [:]
        for c in arr {
            if let n = c["name"], let v = c["value"] { map[n] = v }
        }
        return map
    }

    static func loadAccount(_ username: String) -> [String: String] {
        migrateLegacyHomeFilesIfNeeded()
        return load(at: accountPath(for: username))
    }

    static func save(_ map: [String: String], username: String? = nil) {
        migrateLegacyHomeFilesIfNeeded()
        ensureSecureDirectories()
        let domains: [(String, String, String)] = [
            ("JSESSIONID", "jwgl.akszy.com", "/jsxsd"),
            ("SESSION", "sso.akszy.com", "/cas"),
            ("TGC", "sso.akszy.com", "/cas"),
        ]
        var out: [[String: String]] = []
        for (n, d, p) in domains {
            if let v = map[n] { out.append(["name": n, "value": v, "domain": d, "path": p]) }
        }
        if let data = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted]) {
            writeSecureFile(data, to: path)
            let acct = username ?? UserDefaults.standard.string(forKey: "active_username")
            if let acct, !acct.isEmpty {
                writeSecureFile(data, to: accountPath(for: acct))
            }
        }
    }

    static func writeSecureFile(_ data: Data, to filePath: String) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: filePath)
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        }
        let tmp = dir.appendingPathComponent(".tmp_\(UUID().uuidString)")
        if fm.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600]) {
            if fm.fileExists(atPath: filePath) {
                try? fm.removeItem(atPath: filePath)
            }
            try? fm.moveItem(at: tmp, to: url)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
        }
    }

    static func removeActive() {
        try? FileManager.default.removeItem(atPath: path)
    }

    static func removeAccount(_ username: String) {
        try? FileManager.default.removeItem(atPath: accountPath(for: username))
    }

    static func header(for url: URL) -> String {
        guard let host = url.host?.lowercased() else { return "" }
        let cookies = load()
        let scoped = cookies.filter { (name, _) in
            if name == "TGC" || name == "SESSION" { return host == "sso.akszy.com" }
            if name == "JSESSIONID" { return host == "jwgl.akszy.com" }
            return host == "akszy.com" || host.hasSuffix(".akszy.com")
        }
        return scoped.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    static var header: String {
        load().filter { $0.key == "JSESSIONID" }.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }
}

enum NetError: LocalizedError {
    case invalidURL(String)
    case sessionExpired

    var errorDescription: String? {
        switch self {
        case .invalidURL(let s): return "无效地址：\(s)"
        case .sessionExpired: return "登录态已过期（教务系统空闲约 30 分钟会失效），请重新登录"
        }
    }
}

/// 利用长期 TGC Cookie 静默续期教务 JSESSIONID（单飞去重，避免并发重复刷票）
actor SessionRenewer {
    static let shared = SessionRenewer()
    private var inFlight: Task<Bool, Never>?

    /// 使用指定账号 Cookie 隔离续期，避免切换账号时将新账号 Cookie 误写入旧账号文件
    func renew(cookies inputCookies: [String: String], targetUsername: String?) async -> [String: String]? {
        guard let tgc = inputCookies["TGC"], !tgc.isEmpty else { return nil }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: cfg)
        let jar = CookieJar(inputCookies)

        guard var comps = URLComponents(string: "https://sso.akszy.com/cas/login") else { return nil }
        comps.queryItems = [URLQueryItem(name: "service", value: AkszyCASClient.defaultService)]
        guard let loginURL = comps.url else { return nil }

        var req = URLRequest(url: loginURL)
        if let h = jar.header(for: loginURL) { req.setValue(h, forHTTPHeaderField: "Cookie") }

        guard let (_, resp) = try? await session.data(for: req, delegate: RedirectBlocker()),
              let http = resp as? HTTPURLResponse,
              (300..<400).contains(http.statusCode),
              let loc = http.value(forHTTPHeaderField: "Location"),
              loc.contains("ticket="),
              var nextURL = URL(string: loc, relativeTo: loginURL)?.absoluteURL
        else {
            return nil
        }
        jar.absorb(http)

        for _ in 0..<5 {
            var r = URLRequest(url: nextURL)
            if let h = jar.header(for: nextURL) { r.setValue(h, forHTTPHeaderField: "Cookie") }
            guard let (d, resp2) = try? await session.data(for: r, delegate: RedirectBlocker()),
                  let http2 = resp2 as? HTTPURLResponse else { return nil }
            jar.absorb(http2)
            if (300..<400).contains(http2.statusCode),
               let l2 = http2.value(forHTTPHeaderField: "Location"),
               let u2 = URL(string: l2, relativeTo: nextURL)?.absoluteURL {
                nextURL = u2
                continue
            }
            let body = String(decoding: d, as: UTF8.self)
            if http2.statusCode == 200 && !body.contains("sso.akszy.com/cas/login") && jar.cookies["JSESSIONID"] != nil {
                if let targetUsername, !targetUsername.isEmpty {
                    let curActive = UserDefaults.standard.string(forKey: "active_username") ?? ""
                    if curActive == targetUsername {
                        CookieFile.save(jar.cookies, username: targetUsername)
                        await MainActor.run {
                            NotificationCenter.default.post(name: .syncWebCookies, object: nil)
                            diag("TGC 静默续期 JSESSIONID 成功")
                        }
                    }
                }
                return jar.cookies
            }
            return nil
        }
        return nil
    }

    func renewIfPossible() async -> Bool {
        if let task = inFlight {
            return await task.value
        }
        let targetUser = UserDefaults.standard.string(forKey: "active_username")
        let initialCookies = CookieFile.load()
        let task = Task<Bool, Never> {
            let renewed = await self.renew(cookies: initialCookies, targetUsername: targetUser)
            if let renewed, (targetUser == nil || targetUser?.isEmpty == true) {
                CookieFile.save(renewed, username: nil)
                await MainActor.run {
                    NotificationCenter.default.post(name: .syncWebCookies, object: nil)
                    diag("TGC 静默续期 JSESSIONID 成功")
                }
            }
            return renewed != nil
        }
        inFlight = task
        let ok = await task.value
        inFlight = nil
        return ok
    }
}

/// 教务业务请求封装（独立 ephemeral 会话，严格域隔离 Cookie，支持过期时 TGC 自动续期）。
enum Net {
    static let baseURL = URL(string: "https://jwgl.akszy.com/jsxsd/")!
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 25
        return URLSession(configuration: cfg)
    }()

    private static func isAllowedHost(_ url: URL) -> Bool {
        guard let h = url.host?.lowercased(),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return false }
        return h == "jwgl.akszy.com" || h == "sso.akszy.com"
    }

    static func resolve(_ path: String, relativeTo base: String? = nil) -> URL? {
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            guard let u = URL(string: path), isAllowedHost(u) else { return nil }
            return u
        }
        if path.hasPrefix("/") {
            let full = path.hasPrefix("/jsxsd") ? path : "/jsxsd" + path
            return URL(string: "https://jwgl.akszy.com" + full)
        }
        if let base, let baseURL = resolve(base) {
            guard let u = URL(string: path, relativeTo: baseURL)?.absoluteURL, isAllowedHost(u) else { return nil }
            return u
        }
        return URL(string: "https://jwgl.akszy.com/jsxsd/" + path)
    }

    private static func sanitizeDisposition(_ s: String) -> String {
        s.replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
    }

    static func isSessionExpired(_ html: String) -> Bool {
        html.contains("sso.akszy.com/cas/login")
    }

    static func get(_ path: String, query: [String: String]? = nil, relativeTo base: String? = nil) async throws -> String {
        try await executeWithRenewal {
            guard var url = resolve(path, relativeTo: base) else {
                throw NetError.invalidURL(path)
            }
            if let query, !query.isEmpty, var comps = URLComponents(url: url, resolvingAgainstBaseURL: true) {
                var items = comps.queryItems ?? []
                for (k, v) in query {
                    items.append(URLQueryItem(name: k, value: v))
                }
                comps.queryItems = items
                if let built = comps.url { url = built }
            }
            var req = URLRequest(url: url)
            let cookie = CookieFile.header(for: url)
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (data, _) = try await session.data(for: req)
            return String(decoding: data, as: UTF8.self)
        }
    }

    static func post(_ path: String, form: [String: String], relativeTo base: String? = nil) async throws -> String {
        try await executeWithRenewal {
            guard let url = resolve(path, relativeTo: base) else {
                throw NetError.invalidURL(path)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            let cookie = CookieFile.header(for: url)
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
            let (data, _) = try await session.data(for: req)
            return String(decoding: data, as: UTF8.self)
        }
    }

    static func postMultipart(_ path: String,
                              fields: [String: String],
                              files: [(fieldName: String, fileURL: URL)],
                              relativeTo base: String? = nil) async throws -> String {
        try await executeWithRenewal {
            guard let url = resolve(path, relativeTo: base) else {
                throw NetError.invalidURL(path)
            }
            let boundary = "Boundary-\(UUID().uuidString)"
            var body = Data()
            for (k, v) in fields {
                let safeKey = sanitizeDisposition(k)
                body.append(Data("--\(boundary)\r\n".utf8))
                body.append(Data("Content-Disposition: form-data; name=\"\(safeKey)\"\r\n\r\n".utf8))
                body.append(Data("\(v)\r\n".utf8))
            }
            for file in files {
                let fileData = try Data(contentsOf: file.fileURL)
                let safeField = sanitizeDisposition(file.fieldName)
                let filename = sanitizeDisposition(file.fileURL.lastPathComponent)
                body.append(Data("--\(boundary)\r\n".utf8))
                body.append(Data("Content-Disposition: form-data; name=\"\(safeField)\"; filename=\"\(filename)\"\r\n".utf8))
                body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
                body.append(fileData)
                body.append(Data("\r\n".utf8))
            }
            body.append(Data("--\(boundary)--\r\n".utf8))

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            let cookie = CookieFile.header(for: url)
            if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
            let (data, _) = try await session.data(for: req)
            return String(decoding: data, as: UTF8.self)
        }
    }

    private static func executeWithRenewal(_ op: () async throws -> String) async throws -> String {
        let html = try await op()
        if !isSessionExpired(html) { return html }
        if await SessionRenewer.shared.renewIfPossible() {
            let retried = try await op()
            if !isSessionExpired(retried) { return retried }
        }
        throw NetError.sessionExpired
    }
}

extension Notification.Name {
    static let reloadWeb = Notification.Name("reloadWeb")
    static let syncWebCookies = Notification.Name("syncWebCookies")
    static let akszyAccountWillChange = Notification.Name("akszyAccountWillChange")
}
