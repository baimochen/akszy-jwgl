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
        let fm = FileManager.default
        let dir = CookieFile.supportDirectory
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        }
        let url = fileURL(for: username)
        if let data = try? JSONEncoder().encode(session) {
            try? data.write(to: url)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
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

    private static var saved = XGCookieFile.load()
    static let jar = OACookieJar(saved.cookies)
    static var userId: String {
        get { saved.userId }
        set { saved.userId = newValue }
    }
    static var tokenId: String {
        get { saved.tokenId }
        set { saved.tokenId = newValue }
    }
    static var orgId: String {
        get { saved.orgId }
        set { saved.orgId = newValue }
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
        saved = XGCookieFile.load()
        jar.reset(saved.cookies)
    }

    private static func persist() {
        saved.cookies = jar.records
        XGCookieFile.save(saved)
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

    static func bootstrapFromCAS(forceRefresh: Bool = false) async throws -> [String: Any] {
        if forceRefresh || jar.value(named: "sid", domainHint: "xg.akszy.com") == nil {
            let (data, resp) = try await follow(xgAuthEntry)
            let body = String(decoding: data, as: UTF8.self)
            if resp.url?.host?.contains("sso.akszy.com") == true || body.contains("sso.akszy.com/cas/login") {
                throw XGNetError.casSessionNeeded
            }
        }
        let ts = Int(Date().timeIntervalSince1970)
        let url = URL(string: "\(xgBase.absoluteString)/tryLoginUserInfo?priority=token&_t=\(ts)")!
        let (data, resp) = try await follow(url, method: "POST")
        if resp.statusCode == 200,
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let userData = obj["data"] as? [String: Any],
           let uid = userData["userId"] as? String, !uid.isEmpty {
            userId = uid
            tokenId = (userData["tokenId"] as? String) ?? ""
            orgId = (userData["orgId"] as? String) ?? "-1"
            persist()
            await syncCookiesToWebStore()
            return userData
        }
        if !forceRefresh {
            return try await bootstrapFromCAS(forceRefresh: true)
        }
        throw XGNetError.casSessionNeeded
    }

    static func syncCookiesToWebStore() async {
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
        let signed = signedURL(for: path)
        let (data, resp) = try await follow(signed, method: method, jsonBody: jsonBody)
        let text = String(decoding: data, as: UTF8.self)
        if resp.statusCode == 401 || resp.url?.host?.contains("sso.akszy.com") == true || text.contains("sso.akszy.com/cas/login") {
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

    private static func signedURL(for path: String) -> URL {
        let full = path.hasPrefix("http") ? path : "\(xgBase.absoluteString)\(path)"
        var comps = URLComponents(string: full)!
        var items = comps.queryItems ?? []
        let sig = XGSignature.makeCSRFParams()
        items.append(URLQueryItem(name: "csrfTimestamp", value: sig.timestamp))
        items.append(URLQueryItem(name: "csrfToken", value: sig.token))
        items.append(URLQueryItem(name: "_t", value: "\(Int(Date().timeIntervalSince1970))"))
        comps.queryItems = items
        return comps.url!
    }
}
