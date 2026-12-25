import CryptoKit
import Foundation
import WebKit

// MARK: - 联奕智慧学工 MD5 CSRF 签名

enum XGSignature {
    private static let csrfKey = "lianyi2019"

    static func makeCSRFParams(timestampMs: Int64? = nil) -> (timestamp: String, token: String) {
        let ms = timestampMs ?? Int64(Date().timeIntervalSince1970 * 1000)
        let ts = "\(ms)"
        let raw = "timestamp=\(ts),key=\(csrfKey)"
        let digest = Insecure.MD5.hash(data: Data(raw.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return (ts, hex)
    }
}

// MARK: - 学工会话与 Cookie 存储（复用教务 CAS TGC）

struct XGSavedSession: Codable {
    var cookies: [OACookieRecord] = []
    var userId: String = ""
    var tokenId: String = ""
    var orgId: String = "-1"
}

enum XGCookieFile {
    private static func fileURL(for username: String? = nil) -> URL {
        let raw = username ?? UserDefaults.standard.string(forKey: "active_username") ?? ""
        let safe = raw.replacingOccurrences(of: "[^a-zA-Z0-9_.-]", with: "_", options: .regularExpression)
        let filename = safe.isEmpty ? "xg_session.json" : "xg_session_\(safe).json"
        return CookieFile.supportDirectory.appendingPathComponent(filename)
    }

    static func load(for username: String? = nil) -> XGSavedSession {
        let url = fileURL(for: username)
        guard let data = FileManager.default.contents(atPath: url.path),
              let decoded = try? JSONDecoder().decode(XGSavedSession.self, from: data) else {
            return XGSavedSession()
        }
        return decoded
    }

    static func save(_ session: XGSavedSession, for username: String? = nil) {
        let url = fileURL(for: username)
        if let data = try? JSONEncoder().encode(session) {
            CookieFile.writeSecureFile(data, to: url.path)
        }
    }

    static func clear(for username: String? = nil) {
        try? FileManager.default.removeItem(at: fileURL(for: username))
    }
}

enum XGNetError: LocalizedError {
    case badResponse(String)
    case casSessionNeeded

    var errorDescription: String? {
        switch self {
        case .badResponse(let s): return "学工服务响应异常：\(s)"
        case .casSessionNeeded: return "需要统一认证（CAS）票据才能单点进入学工，请退出后重新登录教务账号"
        }
    }
}

/// 移动学工网络引擎（复用教务 TGC → /ydxg/auth → shiro-cas → tryLoginUserInfo + MD5 CSRF）
enum XGNet {
    static let xgBase = URL(string: "https://xg.akszy.com/ydxg")!
    static let xgAuthEntry = URL(string: "https://xg.akszy.com/ydxg/auth?service=https%3A%2F%2Fxg.akszy.com%2Fydxg%2F%23%2Findex")!

    private static let stateLock = NSLock()
    private static var _saved = XGCookieFile.load()
    static let jar = OACookieJar(_saved.cookies)
    static var userId: String {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _saved.userId }
        set { stateLock.lock(); defer { stateLock.unlock() }; _saved.userId = newValue }
    }
    static var tokenId: String {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _saved.tokenId }
        set { stateLock.lock(); defer { stateLock.unlock() }; _saved.tokenId = newValue }
    }
    static var orgId: String {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _saved.orgId }
        set { stateLock.lock(); defer { stateLock.unlock() }; _saved.orgId = newValue }
    }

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
        let loaded = active.isEmpty ? XGSavedSession() : XGCookieFile.load(for: active)
        stateLock.lock()
        _saved = loaded
        stateLock.unlock()
        jar.reset(loaded.cookies)
    }

    /// 供快速验证码重登后清理旧的过期学工会话，确保用新 CAS TGC 重新走 shiro-cas 换票
    static func resetForFreshCASLogin() {
        stateLock.lock()
        _saved = XGSavedSession()
        stateLock.unlock()
        jar.reset([])
        let active = UserDefaults.standard.string(forKey: "active_username") ?? ""
        if !active.isEmpty {
            XGCookieFile.clear(for: active)
        }
    }

    private static func persist(for username: String? = nil) {
        let target = username ?? (UserDefaults.standard.string(forKey: "active_username") ?? "")
        guard !target.isEmpty else { return }
        let snapshot: XGSavedSession = {
            stateLock.lock(); defer { stateLock.unlock() }
            _saved.cookies = jar.records
            return _saved
        }()
        XGCookieFile.save(snapshot, for: target)
    }

    static func rawRequest(_ url: URL, method: String = "GET",
                           jsonBody: [String: Any]? = nil,
                           form: [String: String]? = nil) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let cookie = jar.header(for: url) {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        if url.host == "xg.akszy.com" {
            if !tokenId.isEmpty { req.setValue(tokenId, forHTTPHeaderField: "Authorization") }
            if !userId.isEmpty { req.setValue(userId, forHTTPHeaderField: "loginuserid") }
            if !orgId.isEmpty { req.setValue(orgId, forHTTPHeaderField: "loginuserorgid") }
        }
        if let jsonBody {
            req.httpBody = try JSONSerialization.data(withJSONObject: jsonBody)
            req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        } else if let form {
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await session.data(for: req, delegate: RedirectBlocker())
        guard let http = resp as? HTTPURLResponse else {
            throw XGNetError.badResponse("非 HTTP 响应")
        }
        jar.absorb(http)
        return (data, http)
    }

    static func follow(_ url: URL, method: String = "GET",
                       jsonBody: [String: Any]? = nil,
                       form: [String: String]? = nil) async throws -> (Data, HTTPURLResponse) {
        var current = try await rawRequest(url, method: method, jsonBody: jsonBody, form: form)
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

    private static let bootstrapCoordinator = XGBootstrapCoordinator()

    static func bootstrapFromCAS(forceRefresh: Bool = false) async throws -> [String: Any] {
        let capturedUser = UserDefaults.standard.string(forKey: "active_username") ?? ""
        return try await bootstrapCoordinator.run(forceRefresh: forceRefresh) { force in
            if force || jar.value(named: "sid", domainHint: "xg.akszy.com") == nil {
                let (data, resp) = try await follow(xgAuthEntry)
                let body = String(decoding: data, as: UTF8.self)
                if resp.url?.host?.lowercased() == "sso.akszy.com" || body.contains("sso.akszy.com/cas/login") {
                    throw XGNetError.casSessionNeeded
                }
            }
            let ts = Int(Date().timeIntervalSince1970)
            guard let url = URL(string: "\(xgBase.absoluteString)/tryLoginUserInfo?priority=token&_t=\(ts)") else {
                throw XGNetError.badResponse("学工登录地址无效")
            }
            let (data, resp) = try await follow(url, method: "POST")
            if resp.statusCode == 200,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let userData = obj["data"] as? [String: Any],
               let uid = userData["userId"] as? String, !uid.isEmpty {
                userId = uid
                tokenId = (userData["tokenId"] as? String) ?? ""
                orgId = (userData["orgId"] as? String) ?? "-1"
                let curUser = UserDefaults.standard.string(forKey: "active_username") ?? ""
                if curUser == capturedUser {
                    persist(for: capturedUser)
                    await syncCookiesToWebStore()
                }
                return userData
            }
            throw XGNetError.casSessionNeeded
        }
    }

    static func syncCookiesToWebStore() async {
        await CookieBridge.clearCookies(forHosts: ["xg.akszy.com"])
        let store = await MainActor.run { WKWebsiteDataStore.default().httpCookieStore }
        for rec in jar.records where rec.value != "deleteMe" {
            let props: [HTTPCookiePropertyKey: Any] = [
                .name: rec.name,
                .value: rec.value,
                .domain: rec.domain,
                .path: rec.path.isEmpty ? "/" : rec.path,
                .secure: true,
            ]
            if let cookie = HTTPCookie(properties: props) {
                await store.setCookie(cookie)
            }
        }
    }

    static func getAPI(_ path: String) async throws -> [String: Any] {
        try await requestAPI(path, method: "GET", jsonBody: nil)
    }

    static func postAPI(_ path: String, jsonBody: [String: Any]? = nil) async throws -> [String: Any] {
        try await requestAPI(path, method: "POST", jsonBody: jsonBody)
    }

    private static func requestAPI(_ path: String, method: String, jsonBody: [String: Any]?, retried: Bool = false) async throws -> [String: Any] {
        if jar.value(named: "sid", domainHint: "xg.akszy.com") == nil && !retried {
            _ = try await bootstrapFromCAS()
        }
        let signed = try signedURL(for: path)
        let (data, resp) = try await follow(signed, method: method, jsonBody: jsonBody)
        let text = String(decoding: data, as: UTF8.self)
        if resp.statusCode == 401 || resp.url?.host?.lowercased() == "sso.akszy.com" || text.contains("sso.akszy.com/cas/login") {
            if !retried {
                _ = try await bootstrapFromCAS(forceRefresh: true)
                return try await requestAPI(path, method: method, jsonBody: jsonBody, retried: true)
            }
            throw XGNetError.casSessionNeeded
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            if !retried {
                _ = try await bootstrapFromCAS(forceRefresh: true)
                return try await requestAPI(path, method: method, jsonBody: jsonBody, retried: true)
            }
            throw XGNetError.badResponse("学工接口 \(path) 返回非 JSON (HTTP \(resp.statusCode))")
        }
        let code = (obj["code"] as? Int) ?? (obj["meta"] as? [String: Any])?["statusCode"] as? Int ?? 200
        if code == 302 || code == 401 {
            if !retried {
                _ = try await bootstrapFromCAS(forceRefresh: true)
                return try await requestAPI(path, method: method, jsonBody: jsonBody, retried: true)
            }
            throw XGNetError.casSessionNeeded
        }
        return obj
    }

    private static func signedURL(for path: String) throws -> URL {
        let full = path.hasPrefix("http") ? path : "\(xgBase.absoluteString)\(path)"
        guard var comps = URLComponents(string: full) else {
            throw XGNetError.badResponse("无效学工地址：\(path)")
        }
        var items = comps.queryItems ?? []
        let sig = XGSignature.makeCSRFParams()
        items.append(URLQueryItem(name: "csrfTimestamp", value: sig.timestamp))
        items.append(URLQueryItem(name: "csrfToken", value: sig.token))
        items.append(URLQueryItem(name: "_t", value: "\(Int(Date().timeIntervalSince1970))"))
        comps.queryItems = items
        guard let built = comps.url else {
            throw XGNetError.badResponse("学工地址构建失败：\(path)")
        }
        return built
    }
}

private actor XGBootstrapCoordinator {
    private var inflight: (id: UUID, task: Task<[String: Any], Error>)?

    private func finish(id: UUID) {
        if inflight?.id == id { inflight = nil }
    }

    func run(forceRefresh: Bool, work: @escaping @Sendable (Bool) async throws -> [String: Any]) async throws -> [String: Any] {
        if let current = inflight {
            let res = try await current.task.value
            if !forceRefresh { return res }
        }
        let id = UUID()
        let task = Task {
            do {
                let res = try await work(forceRefresh)
                self.finish(id: id)
                return res
            } catch {
                self.finish(id: id)
                throw error
            }
        }
        inflight = (id, task)
        return try await task.value
    }
}
