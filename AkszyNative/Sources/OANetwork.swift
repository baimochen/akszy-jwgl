import CommonCrypto
import Foundation
import WebKit

// MARK: - Portal OAuth AES-256-CBC（对齐 portal.akszy.com）

enum OAPortalAES {
    private static let keyBytes: [UInt8] = Array("1234567890ABCDEF1234567890ABCDEf".utf8)
    private static let ivBytes: [UInt8] = Array("0123456789ABCDEF".utf8)

    static func encryptHex(_ plaintext: String) -> String? {
        let data = Array(plaintext.utf8)
        var outLen = 0
        var outBuf = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionPKCS7Padding),
            keyBytes,
            keyBytes.count,
            ivBytes,
            data,
            data.count,
            &outBuf,
            outBuf.count,
            &outLen
        )
        guard status == kCCSuccess else { return nil }
        return outBuf.prefix(outLen).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - 多域名 OA Cookie 存储（复用教务 CAS 的 TGC 单点换票）

struct OACookieRecord: Codable, Hashable {
    let name: String
    let value: String
    let domain: String
    let path: String
}

final class OACookieJar {
    private let lock = NSLock()
    private var _records: [OACookieRecord] = []

    var records: [OACookieRecord] {
        lock.lock()
        defer { lock.unlock() }
        return _records
    }

    init(_ initial: [OACookieRecord] = []) {
        self._records = initial
    }

    func value(named name: String, domainHint: String? = nil) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let domainHint,
           let hit = _records.first(where: { $0.name == name && domainMatches($0.domain, host: domainHint) }) {
            return hit.value
        }
        return _records.first(where: { $0.name == name })?.value
    }

    func set(_ record: OACookieRecord) {
        lock.lock()
        defer { lock.unlock() }
        _records.removeAll { $0.name == record.name && $0.domain == record.domain && $0.path == record.path }
        _records.append(record)
    }

    func removeAll(where predicate: (OACookieRecord) -> Bool) {
        lock.lock()
        defer { lock.unlock() }
        _records.removeAll(where: predicate)
    }

    func reset(_ newRecords: [OACookieRecord]) {
        lock.lock()
        defer { lock.unlock() }
        _records = newRecords
    }

    func header(for url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        let snapshot = records
        let isSSO = (host == "sso.akszy.com")
        let savedTGC = isSSO ? CookieFile.load()["TGC"] : nil
        var pairs: [String] = []
        var seen = Set<String>()

        for r in snapshot where domainMatches(r.domain, host: host) && !r.value.isEmpty {
            if isSSO, r.name == "TGC", let savedTGC, !savedTGC.isEmpty {
                continue
            }
            if seen.insert(r.name).inserted {
                pairs.append("\(r.name)=\(r.value)")
            }
        }
        // 访问 CAS 时，复用教务主登录态持久化的 TGC
        if isSSO, !seen.contains("TGC"),
           let savedTGC, !savedTGC.isEmpty {
            pairs.append("TGC=\(savedTGC)")
        }
        return pairs.isEmpty ? nil : pairs.joined(separator: "; ")
    }

    func absorb(_ response: HTTPURLResponse) {
        let host = response.url?.host?.lowercased() ?? ""
        var toRemove: [(String, String)] = []
        var toSet: [OACookieRecord] = []
        for (key, value) in response.allHeaderFields {
            guard let k = key as? String, k.lowercased() == "set-cookie",
                  let raw = value as? String else { continue }
            let chunks = raw.replacingOccurrences(of: ", (?=[A-Za-z0-9_.-]+=)", with: "\n", options: .regularExpression)
                .components(separatedBy: "\n")
            for chunk in chunks {
                let parts = chunk.components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                guard let first = parts.first, let eq = first.firstIndex(of: "=") else { continue }
                let name = String(first[..<eq]).trimmingCharacters(in: .whitespaces)
                let val = String(first[first.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { continue }
                var domain = host
                var path = "/"
                for attr in parts.dropFirst() {
                    let lower = attr.lowercased()
                    if lower.hasPrefix("domain=") {
                        domain = String(attr.dropFirst(7)).trimmingCharacters(in: .whitespaces).lowercased()
                    } else if lower.hasPrefix("path=") {
                        path = String(attr.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    }
                }
                if val.isEmpty || val == "deleted" {
                    toRemove.append((name, domain))
                } else {
                    toSet.append(OACookieRecord(name: name, value: val, domain: domain, path: path))
                }
            }
        }
        guard !toRemove.isEmpty || !toSet.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        for (name, domain) in toRemove {
            _records.removeAll { $0.name == name && $0.domain == domain }
        }
        for record in toSet {
            _records.removeAll { $0.name == record.name && $0.domain == record.domain && $0.path == record.path }
            _records.append(record)
        }
    }

    private func domainMatches(_ cookieDomain: String, host: String) -> Bool {
        let cd = cookieDomain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let h = host.lowercased()
        if cd.isEmpty { return false }
        return h == cd || h.hasSuffix("." + cd)
    }
}

enum OACookieFile {
    private static func fileURL(for username: String? = nil) -> URL {
        let raw = username ?? UserDefaults.standard.string(forKey: "active_username") ?? ""
        let safe = raw.replacingOccurrences(of: "[^a-zA-Z0-9_.-]", with: "_", options: .regularExpression)
        let filename = safe.isEmpty ? "oa_cookies.json" : "oa_cookies_\(safe).json"
        return CookieFile.supportDirectory.appendingPathComponent(filename)
    }

    static func load(for username: String? = nil) -> [OACookieRecord] {
        let url = fileURL(for: username)
        guard let data = FileManager.default.contents(atPath: url.path),
              let list = try? JSONDecoder().decode([OACookieRecord].self, from: data) else {
            return []
        }
        return list
    }

    static func save(_ records: [OACookieRecord], for username: String? = nil) {
        let url = fileURL(for: username)
        if let data = try? JSONEncoder().encode(records) {
            CookieFile.writeSecureFile(data, to: url.path)
        }
    }

    static func clear(for username: String? = nil) {
        try? FileManager.default.removeItem(at: fileURL(for: username))
    }
}

enum OANetError: LocalizedError {
    case badResponse(String)
    case casSessionNeeded

    var errorDescription: String? {
        switch self {
        case .badResponse(let s): return "OA 服务响应异常：\(s)"
        case .casSessionNeeded: return "需要统一认证（CAS）票据才能单点进入 OA，请退出后重新登录教务账号"
        }
    }
}

/// 串行化 / 合并并发的 CAS -> Portal OAuth 换票，避免 auth.akszy.com 一次性的 password 票据被并发请求覆盖而返回 HTTP 400
private actor OABootstrapCoordinator {
    private var inflight: (id: UUID, task: Task<Void, Error>)?
    private var generation: Int = 0

    func currentGeneration() -> Int {
        generation
    }

    private func finish(id: UUID, succeeded: Bool) {
        if inflight?.id == id {
            inflight = nil
        }
        if succeeded {
            generation += 1
        }
    }

    func run(
        forceRefreshPortal: Bool,
        sinceGeneration: Int? = nil,
        work: @escaping @Sendable (Bool) async throws -> Void
    ) async throws {
        if let current = inflight {
            try await current.task.value
            if !forceRefreshPortal {
                return
            }
            if let sinceGeneration, generation > sinceGeneration {
                return
            }
        }
        if let sinceGeneration, generation > sinceGeneration {
            return
        }
        let id = UUID()
        let task = Task {
            do {
                try await work(forceRefreshPortal)
                self.finish(id: id, succeeded: true)
            } catch {
                self.finish(id: id, succeeded: false)
                throw error
            }
        }
        inflight = (id, task)
        try await task.value
    }
}

/// 泛微 OA 网络层：自动复用教务已登录的 CAS TGC 静默换票进入 Portal 与 OA
enum OANet {
    static let authEntry = URL(string: "http://auth.akszy.com/?type=default")!
    static let portalBase = URL(string: "https://portal.akszy.com")!
    static let oaBase = URL(string: "http://oa.akszy.com")!
    private static let portalBasicAuth = "Basic cGMtc2VydmljZS1wb3J0YWwtdWk6MTIzNDU2"
    private static let bootstrapCoordinator = OABootstrapCoordinator()

    static let jar = OACookieJar(OACookieFile.load())

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 20
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
            "Accept-Language": "zh-CN,zh;q=0.9",
        ]
        return URLSession(configuration: cfg)
    }()

    static func reloadForActiveAccount() {
        let active = UserDefaults.standard.string(forKey: "active_username") ?? ""
        jar.reset(active.isEmpty ? [] : OACookieFile.load(for: active))
    }

    static func clearForActiveAccount() {
        OACookieFile.clear()
        jar.reset([])
    }

    static func rawRequest(_ url: URL, method: String = "GET",
                           form: [String: String]? = nil,
                           multipart: [String: String]? = nil,
                           headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let cookieHeader = jar.header(for: url) {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }
        if url.host == "portal.akszy.com",
           headers["Authorization"] == nil,
           let token = jar.value(named: "Authorization", domainHint: "portal.akszy.com") ?? jar.value(named: "Authorization") {
            req.setValue(token, forHTTPHeaderField: "Authorization")
        }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let multipart {
            let boundary = "----AkszyJWBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
            var body = Data()
            for (k, v) in multipart {
                let safeKey = k.replacingOccurrences(of: "\"", with: "")
                    .replacingOccurrences(of: "\r", with: "")
                    .replacingOccurrences(of: "\n", with: "")
                body.append(Data("--\(boundary)\r\n".utf8))
                body.append(Data("Content-Disposition: form-data; name=\"\(safeKey)\"\r\n\r\n".utf8))
                body.append(Data("\(v)\r\n".utf8))
            }
            body.append(Data("--\(boundary)--\r\n".utf8))
            req.httpBody = body
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        } else if let form {
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await session.data(for: req, delegate: RedirectBlocker())
        guard let http = resp as? HTTPURLResponse else {
            throw OANetError.badResponse("非 HTTP 响应")
        }
        jar.absorb(http)
        return (data, http)
    }

    static func follow(_ url: URL, method: String = "GET",
                       form: [String: String]? = nil,
                       headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var current = try await rawRequest(url, method: method, form: form, headers: headers)
        var hops = 0
        while (300..<400).contains(current.1.statusCode),
              let loc = current.1.value(forHTTPHeaderField: "Location"),
              let next = URL(string: loc, relativeTo: current.1.url ?? url)?.absoluteURL,
              hops < 12 {
            current = try await rawRequest(next)
            hops += 1
        }
        return current
    }

    /// 复用教务 CAS 的 TGC 静默换取 Portal Token 与 OA 会话（单飞并发保护）
    static func bootstrapFromCAS(forceRefreshPortal: Bool = false, sinceGeneration: Int? = nil) async throws {
        try await bootstrapCoordinator.run(forceRefreshPortal: forceRefreshPortal, sinceGeneration: sinceGeneration) { force in
            try await performBootstrap(forceRefreshPortal: force)
        }
    }

    private static func performBootstrap(forceRefreshPortal: Bool) async throws {
        var force = forceRefreshPortal
        for attempt in 0..<2 {
            if force || jar.value(named: "Authorization") == nil {
                if force {
                    jar.removeAll { rec in
                        rec.domain.contains("auth.akszy.com") ||
                        (rec.domain.contains("portal.akszy.com") && rec.name == "Authorization")
                    }
                }
                let (data, resp) = try await follow(authEntry)
                let body = String(decoding: data, as: UTF8.self)
                if let finalURL = resp.url, finalURL.host == "portal.akszy.com" {
                    try await exchangePortalToken(from: finalURL)
                } else if resp.url?.host?.contains("sso.akszy.com") == true || body.contains("sso.akszy.com/cas/login") {
                    throw OANetError.casSessionNeeded
                }
            }
            guard jar.value(named: "Authorization") != nil else {
                throw OANetError.casSessionNeeded
            }
            let tokenURL = URL(string: "\(portalBase.absoluteString)/api/portal/fanwei/getTokenPC?type=1")!
            let (tokData, tokResp) = try await follow(tokenURL)
            if tokResp.statusCode == 401 && attempt == 0 && !force {
                force = true
                continue
            }
            guard tokResp.statusCode == 200,
                  let tokObj = try? JSONSerialization.jsonObject(with: tokData) as? [String: Any],
                  let ssoURLStr = tokObj["data"] as? String,
                  let ssoURL = URL(string: ssoURLStr) else {
                if attempt == 0 && !force {
                    force = true
                    continue
                }
                throw OANetError.casSessionNeeded
            }
            _ = try await follow(ssoURL)
            OACookieFile.save(jar.records)
            await syncCookiesToWebStore()
            return
        }
    }

    private static func exchangePortalToken(from authCallbackURL: URL) async throws {
        guard let comps = URLComponents(url: authCallbackURL, resolvingAgainstBaseURL: false),
              let items = comps.queryItems,
              let uname = items.first(where: { $0.name == "username" })?.value,
              let rawToken = items.first(where: { $0.name == "password" })?.value,
              let encPwd = OAPortalAES.encryptHex(rawToken) else {
            if jar.value(named: "Authorization") != nil { return }
            throw OANetError.casSessionNeeded
        }
        let tokenEndpoint = portalBase.appendingPathComponent("api/auth/oauth/token")
        let (data, resp) = try await rawRequest(
            tokenEndpoint,
            method: "POST",
            multipart: [
                "username": uname,
                "password": encPwd,
                "have_cas_login": "1",
                "is_encrypt": "1",
                "grant_type": "password",
            ],
            headers: ["Authorization": portalBasicAuth]
        )
        guard resp.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = obj["access_token"] as? String, !accessToken.isEmpty else {
            let serverMsg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            let detail = serverMsg?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let detail, !detail.isEmpty {
                throw OANetError.badResponse("Portal OAuth 换票失败 (HTTP \(resp.statusCode)：\(detail))")
            }
            throw OANetError.badResponse("Portal OAuth 换票失败 (HTTP \(resp.statusCode))")
        }
        jar.set(OACookieRecord(name: "Authorization", value: "Bearer \(accessToken)", domain: "portal.akszy.com", path: "/"))
        OACookieFile.save(jar.records)
    }

    static func syncCookiesToWebStore() async {
        await CookieBridge.clearCookies(forHosts: ["oa.akszy.com", "portal.akszy.com", "auth.akszy.com"])
        let store = await MainActor.run { WKWebsiteDataStore.default().httpCookieStore }
        for rec in jar.records {
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: rec.name,
                .value: rec.value,
                .domain: rec.domain,
                .path: rec.path.isEmpty ? "/" : rec.path,
            ]
            let d = rec.domain.lowercased()
            if d == "sso.akszy.com" || d == "portal.akszy.com" {
                props[.secure] = true
            }
            if let cookie = HTTPCookie(properties: props) {
                await store.setCookie(cookie)
            }
        }
    }

    static func getOAJSON(_ path: String) async throws -> [String: Any] {
        try await requestOAJSON(path, method: "GET", form: nil)
    }

    static func postOAJSON(_ path: String, form: [String: String] = [:], allowRetryOnAuth: Bool = true) async throws -> [String: Any] {
        try await requestOAJSON(path, method: "POST", form: form, allowRetryOnAuth: allowRetryOnAuth)
    }

    static func getPortalJSON(_ path: String) async throws -> [String: Any] {
        if jar.value(named: "Authorization") == nil {
            try await bootstrapFromCAS()
        }
        let genBefore = await bootstrapCoordinator.currentGeneration()
        guard let url = URL(string: path, relativeTo: portalBase)?.absoluteURL else {
            throw OANetError.badResponse("无效 Portal 地址：\(path)")
        }
        let (data, resp) = try await follow(url)
        if resp.statusCode == 401 {
            try await bootstrapFromCAS(forceRefreshPortal: true, sinceGeneration: genBefore)
            let (retryData, retryResp) = try await follow(url)
            guard retryResp.statusCode == 200,
                  let obj = try? JSONSerialization.jsonObject(with: retryData) as? [String: Any] else {
                throw OANetError.casSessionNeeded
            }
            return obj
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw OANetError.badResponse("Portal 返回非 JSON")
        }
        return obj
    }

    private static func requestOAJSON(_ path: String, method: String, form: [String: String]?, retried: Bool = false, allowRetryOnAuth: Bool = true) async throws -> [String: Any] {
        if jar.value(named: "ecology_JSessionid") == nil && !retried {
            try await bootstrapFromCAS()
        }
        let genBefore = await bootstrapCoordinator.currentGeneration()
        guard let url = URL(string: path, relativeTo: oaBase)?.absoluteURL else {
            throw OANetError.badResponse("无效 OA 地址：\(path)")
        }
        let (data, _) = try await follow(url, method: method, form: form)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            if !retried && allowRetryOnAuth {
                try await bootstrapFromCAS(forceRefreshPortal: true, sinceGeneration: genBefore)
                return try await requestOAJSON(path, method: method, form: form, retried: true, allowRetryOnAuth: allowRetryOnAuth)
            }
            throw OANetError.badResponse("OA 接口 \(path) 返回非 JSON")
        }
        let errCode = obj["errorCode"] as? String ?? ""
        let msg = obj["msg"] as? String ?? ""
        if errCode == "002" || msg.contains("超时") {
            if !retried && allowRetryOnAuth {
                try await bootstrapFromCAS(forceRefreshPortal: true, sinceGeneration: genBefore)
                return try await requestOAJSON(path, method: method, form: form, retried: true, allowRetryOnAuth: allowRetryOnAuth)
            }
            throw OANetError.casSessionNeeded
        }
        return obj
    }
}
