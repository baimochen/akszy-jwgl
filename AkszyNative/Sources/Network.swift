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
            try? data.write(to: URL(fileURLWithPath: path))
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            let acct = username ?? UserDefaults.standard.string(forKey: "active_username")
            if let acct, !acct.isEmpty {
                let dst = accountPath(for: acct)
                try? data.write(to: URL(fileURLWithPath: dst))
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst)
            }
        }
    }

    static func removeActive() {
        try? FileManager.default.removeItem(atPath: path)
    }

    static func removeAccount(_ username: String) {
        try? FileManager.default.removeItem(atPath: accountPath(for: username))
    }

    static var header: String {
        load().map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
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

    func renewIfPossible() async -> Bool {
        if let task = inFlight {
            return await task.value
        }
        let task = Task<Bool, Never> {
            let cookies = CookieFile.load()
            guard let tgc = cookies["TGC"], !tgc.isEmpty else { return false }

            let cfg = URLSessionConfiguration.ephemeral
            cfg.httpCookieStorage = nil
            cfg.httpShouldSetCookies = false
            cfg.timeoutIntervalForRequest = 15
            let session = URLSession(configuration: cfg)
            let jar = CookieJar(cookies)

            guard var comps = URLComponents(string: "https://sso.akszy.com/cas/login") else { return false }
            comps.queryItems = [URLQueryItem(name: "service", value: AkszyCASClient.defaultService)]
            guard let loginURL = comps.url else { return false }

            var req = URLRequest(url: loginURL)
            if let h = jar.header(for: loginURL) { req.setValue(h, forHTTPHeaderField: "Cookie") }

            guard let (_, resp) = try? await session.data(for: req, delegate: RedirectBlocker()),
                  let http = resp as? HTTPURLResponse,
                  (300..<400).contains(http.statusCode),
                  let loc = http.value(forHTTPHeaderField: "Location"),
                  loc.contains("ticket="),
                  var nextURL = URL(string: loc, relativeTo: loginURL)?.absoluteURL
            else {
                return false
            }
            jar.absorb(http)

            for _ in 0..<5 {
                var r = URLRequest(url: nextURL)
                if let h = jar.header(for: nextURL) { r.setValue(h, forHTTPHeaderField: "Cookie") }
                guard let (d, resp2) = try? await session.data(for: r, delegate: RedirectBlocker()),
                      let http2 = resp2 as? HTTPURLResponse else { return false }
                jar.absorb(http2)
                if (300..<400).contains(http2.statusCode),
                   let l2 = http2.value(forHTTPHeaderField: "Location"),
                   let u2 = URL(string: l2, relativeTo: nextURL)?.absoluteURL {
                    nextURL = u2
                    continue
                }
                let body = String(decoding: d, as: UTF8.self)
                if http2.statusCode == 200 && !body.contains("sso.akszy.com/cas/login") && jar.cookies["JSESSIONID"] != nil {
                    CookieFile.save(jar.cookies)
                    await MainActor.run {
                        NotificationCenter.default.post(name: .syncWebCookies, object: nil)
                        diag("TGC 静默续期 JSESSIONID 成功")
                    }
                    return true
                }
                return false
            }
            return false
        }
        inFlight = task
        let ok = await task.value
        inFlight = nil
        return ok
    }
}

/// 教务业务请求封装（共享 Application Support 会话，支持过期时 TGC 自动续期）。
enum Net {
    static let baseURL = URL(string: "https://jwgl.akszy.com/jsxsd/")!
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"

    static func resolve(_ path: String, relativeTo base: String? = nil) -> URL? {
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        if path.hasPrefix("/") {
            let full = path.hasPrefix("/jsxsd") ? path : "/jsxsd" + path
            return URL(string: "https://jwgl.akszy.com" + full)
        }
        if let base, let baseURL = resolve(base) {
            return URL(string: path, relativeTo: baseURL)?.absoluteURL
        }
        return URL(string: "https://jwgl.akszy.com/jsxsd/" + path)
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
            req.setValue(CookieFile.header, forHTTPHeaderField: "Cookie")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: req)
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
            req.setValue(CookieFile.header, forHTTPHeaderField: "Cookie")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
            let (data, _) = try await URLSession.shared.data(for: req)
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
                body.append("--\(boundary)\r\n".data(using: .utf8)!)
                body.append("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n".data(using: .utf8)!)
                body.append("\(v)\r\n".data(using: .utf8)!)
            }
            for file in files {
                let fileData = try Data(contentsOf: file.fileURL)
                let filename = file.fileURL.lastPathComponent
                body.append("--\(boundary)\r\n".data(using: .utf8)!)
                body.append("Content-Disposition: form-data; name=\"\(file.fieldName)\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
                body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
                body.append(fileData)
                body.append("\r\n".data(using: .utf8)!)
            }
            body.append("--\(boundary)--\r\n".data(using: .utf8)!)

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue(CookieFile.header, forHTTPHeaderField: "Cookie")
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
            let (data, _) = try await URLSession.shared.data(for: req)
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
}
