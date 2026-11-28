import Foundation

/// Cookie 存储：与 Python 版共用 ~/akszy_cookies.json，同时按账号缓存以支持多账号切换。
enum CookieFile {
    static let path = NSString(string: "~/akszy_cookies.json").expandingTildeInPath

    private static func accountPath(for username: String) -> String {
        let safe = username.replacingOccurrences(of: "[^a-zA-Z0-9_.-]", with: "_", options: .regularExpression)
        return NSString(string: "~/akszy_cookies_\(safe).json").expandingTildeInPath
    }

    static func load(at filePath: String = path) -> [String: String] {
        guard let data = FileManager.default.contents(atPath: filePath),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: String]]
        else { return [:] }
        var map: [String: String] = [:]
        for c in arr {
            if let n = c["name"], let v = c["value"] { map[n] = v }
        }
        return map
    }

    static func loadAccount(_ username: String) -> [String: String] {
        load(at: accountPath(for: username))
    }

    static func save(_ map: [String: String], username: String? = nil) {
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
            let acct = username ?? UserDefaults.standard.string(forKey: "active_username")
            if let acct, !acct.isEmpty {
                try? data.write(to: URL(fileURLWithPath: accountPath(for: acct)))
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

/// 教务业务请求封装（共享 ~/akszy_cookies.json 会话，支持过期时 TGC 自动续期）。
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
