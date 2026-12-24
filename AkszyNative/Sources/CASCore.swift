//
//  AkszyCAS.swift
//  阿克苏职业技术学院统一身份认证 (sso.akszy.com / Apereo CAS) 原生登录
//
//  无第三方依赖。覆盖:
//    1. 取登录页 + execution 令牌
//    2. 取验证码 JPEG (UI 直接显示)
//    3. 取 RSA 公钥, 本地加密密码
//    4. 提交登录, 拿 ST 票据, 换到 jwgl.akszy.com 的会话
//
//  已用真实服务器验证的测试向量 (见 AkszyRSA.selfTest):
//    modulus  = b8339c34b8e19441095c4aebf64e4abd0eb150584a96fb2999b95c0f8ad649f9
//               0da64003aa442acf0640c77c701cff38d7ab71b9cbc16abd91ee3b4944665d0b
//               5d731137b5d6114429576cc16e8467cc430697965ab15ef915f2ce203bfd72cf
//               3d9d3a7b89e212dc5e76e3fcee07047a0fbf0331d943aabdddac9f249d7c6bb5
//    exponent = 10001
//    明文 "Abc123!@#" -> 77e0f0329f782c723b01fcc83334722c18dd58708503c370326208270a0a4d0b
//                        6a3b326eac5826c51de17205212c2148fb9dd7025e00d6c8872229f711cd6c2c
//                        0ad51f2d0836ae3d761d646d87b559c8102aae46534b4454de5da94924cb55d5
//                        b4e311592cffc13d0c1602de785d976826796f08632f34e1367515c0aa46355e
//

import Foundation

// MARK: - 错误

public enum AkszyError: LocalizedError {
    case badResponse(String)
    case missingField(String)
    case loginRejected          // 账号/密码/验证码错
    case notLoggedIn

    public var errorDescription: String? {
        switch self {
        case .badResponse(let s):  return "服务器返回异常: \(s)"
        case .missingField(let s): return "页面结构变了, 找不到 \(s)"
        case .loginRejected:       return "登录失败: 账号、密码或验证码错误"
        case .notLoggedIn:         return "尚未登录或会话已过期"
        }
    }
}

// MARK: - 迷你大整数 (只做 RSA 需要的: 乘法、比较、减法、按位取模、模幂)
// 32 位 limb, 小端。1024bit 模数 = 32 个 limb。

public struct Limbs {
    public var w: [UInt32]

    public init(_ w: [UInt32]) { self.w = w }
    public init(_ v: UInt64) { self.w = [UInt32(truncatingIfNeeded: v), UInt32(v >> 32)] }

    public static let zero = Limbs([0])

    public var isZero: Bool { w.allSatisfy { $0 == 0 } }

    /// 去掉高位 0
    public mutating func trim() {
        while w.count > 1 && w[w.count - 1] == 0 { w.removeLast() }
    }

    public var bitWidth: Int {
        guard let hi = w.last, hi != 0 else { return 0 }
        return (w.count - 1) * 32 + (32 - hi.leadingZeroBitCount)
    }

    public func bit(_ i: Int) -> Bool {
        let limb = i / 32, off = i % 32
        guard limb < w.count else { return false }
        return (w[limb] >> UInt32(off)) & 1 == 1
    }

    // MARK: 基本运算

    public static func < (a: Limbs, b: Limbs) -> Bool {
        let n = max(a.w.count, b.w.count)
        for i in stride(from: n - 1, through: 0, by: -1) {
            let x = i < a.w.count ? a.w[i] : 0
            let y = i < b.w.count ? b.w[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: Limbs, b: Limbs) -> Bool {
        let n = max(a.w.count, b.w.count)
        for i in 0..<n {
            let x = i < a.w.count ? a.w[i] : 0
            let y = i < b.w.count ? b.w[i] : 0
            if x != y { return false }
        }
        return true
    }

    public static func + (a: Limbs, b: Limbs) -> Limbs {
        let n = max(a.w.count, b.w.count)
        var r = [UInt32](repeating: 0, count: n + 1)
        var carry: UInt64 = 0
        for i in 0..<n {
            let s = UInt64(i < a.w.count ? a.w[i] : 0)
                  + UInt64(i < b.w.count ? b.w[i] : 0) + carry
            r[i] = UInt32(truncatingIfNeeded: s)
            carry = s >> 32
        }
        r[n] = UInt32(truncatingIfNeeded: carry)
        var out = Limbs(r); out.trim(); return out
    }

    /// 前提: a >= b
    public static func - (a: Limbs, b: Limbs) -> Limbs {
        var r = [UInt32](repeating: 0, count: a.w.count)
        var borrow: Int64 = 0
        for i in 0..<a.w.count {
            let x = Int64(a.w[i])
            let y = i < b.w.count ? Int64(b.w[i]) : 0
            var d = x - y - borrow
            if d < 0 { d += Int64(1) << 32; borrow = 1 } else { borrow = 0 }
            r[i] = UInt32(truncatingIfNeeded: d)
        }
        var out = Limbs(r); out.trim(); return out
    }

    /// 学校
    public static func * (a: Limbs, b: Limbs) -> Limbs {
        guard !a.isZero && !b.isZero else { return .zero }
        var r = [UInt64](repeating: 0, count: a.w.count + b.w.count)
        for i in 0..<a.w.count {
            var carry: UInt64 = 0
            let ai = UInt64(a.w[i])
            if ai == 0 { continue }
            for j in 0..<b.w.count {
                let cur = r[i + j] + ai * UInt64(b.w[j]) + carry
                r[i + j] = cur & 0xFFFF_FFFF
                carry = cur >> 32
            }
            var k = i + b.w.count
            while carry > 0 {
                let cur = r[k] + carry
                r[k] = cur & 0xFFFF_FFFF
                carry = cur >> 32
                k += 1
            }
        }
        var w32 = r.map { UInt32(truncatingIfNeeded: $0) }
        while w32.count > 1 && w32.last == 0 { w32.removeLast() }
        return Limbs(w32)
    }

    /// 左移 1 位
    public func shl1() -> Limbs {
        var r = [UInt32](repeating: 0, count: w.count + 1)
        var carry: UInt32 = 0
        for i in 0..<w.count {
            r[i] = (w[i] << 1) | carry
            carry = w[i] >> 31
        }
        r[w.count] = carry
        var out = Limbs(r); out.trim(); return out
    }

    /// 从字节(大端)构造
    public init(bigEndianBytes bytes: [UInt8]) {
        var limbs: [UInt32] = []
        var cur: UInt32 = 0, shift: UInt32 = 0
        for b in bytes.reversed() {
            cur |= UInt32(b) << shift
            shift += 8
            if shift == 32 { limbs.append(cur); cur = 0; shift = 0 }
        }
        if shift > 0 { limbs.append(cur) }
        self.w = limbs.isEmpty ? [0] : limbs
    }

    /// 从十六进制构造
    public init(hex: String) {
        var bytes: [UInt8] = []
        var h = hex.lowercased()
        if h.count % 2 == 1 { h = "0" + h }
        var i = h.startIndex
        while i < h.endIndex {
            let j = h.index(i, offsetBy: 2)
            bytes.append(UInt8(h[i..<j], radix: 16) ?? 0)
            i = j
        }
        self.init(bigEndianBytes: bytes)
    }

    /// 输出十六进制, 无前导零 (和页面 biToHex 一致)
    public var hexString: String {
        var s = ""
        for (idx, limb) in w.enumerated().reversed() {
            s += idx == w.count - 1 ? String(limb, radix: 16) : String(format: "%08x", limb)
        }
        return s.isEmpty ? "0" : s
    }
}

// MARK: - RSA (学校这套没有 PKCS#1 padding, 就是裸模幂)

public enum AkszyRSA {
    /// 把密码加密成登录表单里 `password` 字段的十六进制串。
    ///
    /// 页面 security.js 的做法: 密码字符串整体反转, 再交给老版 RSAUtils.encryptedString。
    /// 那个库把每个字符拆成 16bit digit 直接当大整数, 所以等价于:
    ///   明文按 UTF-8 字节解释成大端整数 m, 输出 m^e mod n 的小写十六进制(无前导零)。
    /// 结果没有 PKCS#1 v1.5 填充 —— 千万别用 Security.framework 的 SecKeyEncrypt 替代。
    public static func encryptPassword(_ password: String,
                                       modulusHex: String,
                                       exponentHex: String) -> String {
        let n = Limbs(hex: modulusHex)
        let e = Limbs(hex: exponentHex)
        let m = Limbs(bigEndianBytes: Array(password.utf8))
        var hex = powMod(base: m, exp: e, mod: n).hexString
        // 对齐页面 security.js 的 RSAUtils.biToHex：每个 16-bit digit 固定输出 4 位十六进制（保留前导 0）
        let modTrimmed = modulusHex.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLen = max(0, ((modTrimmed.count + 3) / 4) * 4)
        if hex.count < targetLen {
            hex = String(repeating: "0", count: targetLen - hex.count) + hex
        }
        return hex
    }

    /// 模幂: 平方-乘。e 一般就是 10001, 循环 17 次。
    public static func powMod(base: Limbs, exp: Limbs, mod n: Limbs) -> Limbs {
        guard !n.isZero else { return .zero }
        var result = Limbs(1)
        var b = mod(base, n)
        let e = exp
        let bits = e.bitWidth
        for i in 0..<bits {
            if e.bit(i) { result = mod(result * b, n) }
            b = mod(b * b, n)
        }
        return result
    }

    /// 二进制长除求余。r < n 时, r<<1+1 < 2n, 所以一次减法就够。
    public static func mod(_ x: Limbs, _ n: Limbs) -> Limbs {
        if x < n { return x }
        var r = Limbs.zero
        for i in stride(from: x.bitWidth - 1, through: 0, by: -1) {
            r = r.shl1()
            if x.bit(i) { r.w[0] |= 1 }
            if !(r < n) { r = r - n }
        }
        return r
    }

    /// 自检: 跑通说明大数和加密实现和服务器一致
    public static func selfTest() -> Bool {
        let modulus = "b8339c34b8e19441095c4aebf64e4abd0eb150584a96fb2999b95c0f8ad649f9"
                    + "0da64003aa442acf0640c77c701cff38d7ab71b9cbc16abd91ee3b4944665d0b"
                    + "5d731137b5d6114429576cc16e8467cc430697965ab15ef915f2ce203bfd72cf"
                    + "3d9d3a7b89e212dc5e76e3fcee07047a0fbf0331d943aabdddac9f249d7c6bb5"
        let expected = "77e0f0329f782c723b01fcc83334722c18dd58708503c370326208270a0a4d0b"
                     + "6a3b326eac5826c51de17205212c2148fb9dd7025e00d6c8872229f711cd6c2c"
                     + "0ad51f2d0836ae3d761d646d87b559c8102aae46534b4454de5da94924cb55d5"
                     + "b4e311592cffc13d0c1602de785d976826796f08632f34e1367515c0aa46355e"
        return encryptPassword("Abc123!@#", modulusHex: modulus, exponentHex: "10001") == expected
    }
}

// MARK: - Cookie 罐子 (自己管, 方便多账号 / 持久化)

public final class CookieJar {
    public private(set) var cookies: [String: String] = [:]
    public init(_ initial: [String: String] = [:]) { cookies = initial }

    public func header(for url: URL) -> String? {
        guard !cookies.isEmpty, let host = url.host?.lowercased() else { return nil }
        let scoped: [(String, String)] = cookies.compactMap { (name, val) in
            guard !val.isEmpty else { return nil }
            if name == "TGC" || name == "SESSION" {
                return host == "sso.akszy.com" ? (name, val) : nil
            }
            if name == "JSESSIONID" {
                return host == "jwgl.akszy.com" ? (name, val) : nil
            }
            return (host == "akszy.com" || host.hasSuffix(".akszy.com")) ? (name, val) : nil
        }
        guard !scoped.isEmpty else { return nil }
        return scoped.map { "\($0.0)=\($0.1)" }.joined(separator: "; ")
    }

    public func absorb(_ response: HTTPURLResponse) {
        if let url = response.url {
            var strFields: [String: String] = [:]
            for (k, v) in response.allHeaderFields {
                if let ks = k as? String, let vs = v as? String {
                    strFields[ks] = vs
                }
            }
            let parsed = HTTPCookie.cookies(withResponseHeaderFields: strFields, for: url)
            if !parsed.isEmpty {
                for c in parsed where !c.name.isEmpty {
                    cookies[c.name] = c.value
                }
                return
            }
        }
        for (key, value) in response.allHeaderFields {
            guard let k = key as? String, k.lowercased() == "set-cookie",
                  let v = value as? String else { continue }
            let chunks = v.replacingOccurrences(of: ", (?=[A-Za-z0-9_.-]+=)", with: "\n", options: .regularExpression)
                .components(separatedBy: "\n")
            for part in chunks {
                guard let first = part.components(separatedBy: ";").first,
                      let eq = first.firstIndex(of: "=") else { continue }
                let name = first[..<eq].trimmingCharacters(in: .whitespaces)
                let val = first[first.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { cookies[name] = val }
            }
        }
    }
}

// MARK: - 客户端

public final class AkszyCASClient {

    public struct LoginPage {
        public let execution: String
        public let captcha: Data          // JPEG, 118x40
    }

    public struct LoginSuccess {
        public let ticket: String?
        public let landingURL: URL
        public let cookies: [String: String]
    }

    public static let defaultService = "https://jwgl.akszy.com/jsxsd/"
    static let casBase = URL(string: "https://sso.akszy.com/cas")!
    static let jwglBase = URL(string: "https://jwgl.akszy.com")!

    /// 最近一次登录失败时服务器返回的原始 HTML / 状态码（给界面显示用）
    public private(set) var lastFailureHTML: String = ""
    public private(set) var lastFailureStatus: Int = 0

    public let service: String
    public let jar: CookieJar
    private let session: URLSession

    public init(service: String = AkszyCASClient.defaultService,
                cookies: [String: String] = [:]) {
        self.service = service
        self.jar = CookieJar(cookies)
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage = nil            // 我们手动管 cookie
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 20
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
            "Accept-Language": "zh-CN,zh;q=0.9",
        ]
        self.session = URLSession(configuration: cfg)
    }

    /// 本地已缓存的 cookie 是否等价于已登录
    public var hasSession: Bool { jar.cookies["JSESSIONID"] != nil }

    // MARK: 底层

    private func request(_ url: URL, method: String = "GET",
                         form: [String: String]? = nil,
                         headers: [String: String]? = nil,
                         followRedirects: Bool = false) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let cookie = jar.header(for: url) { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        if let headers {
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        }
        if let form {
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }
        // 用 delegate 拦掉自动跟随, 这样能拿到 302 的 Location
        let (data, resp) = try await session.data(for: req, delegate: RedirectBlocker())
        guard let http = resp as? HTTPURLResponse else {
            throw AkszyError.badResponse("非 HTTP 响应")
        }
        jar.absorb(http)
        return (data, http)
    }

    /// 手动跟随 302, 同时把 cookie 带给下一跳
    private func follow(_ resp: HTTPURLResponse, data: Data) async throws -> (Data, HTTPURLResponse) {
        var current = (data, resp)
        var hops = 0
        while (300..<400).contains(current.1.statusCode),
              let loc = current.1.value(forHTTPHeaderField: "Location"),
              let next = URL(string: loc, relativeTo: current.1.url)?.absoluteURL,
              hops < 6 {
            current = try await request(next)
            hops += 1
        }
        return current
    }

    // MARK: 流程

    /// 第 1 步: 打开登录页 + 取验证码。两者共用同一个 SESSION cookie。
    public func loadLoginPage() async throws -> LoginPage {
        var comps = URLComponents(url: Self.casBase.appendingPathComponent("login"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "service", value: service)]
        let (html, _) = try await fetch(comps.url!)

        guard let execution = Self.firstMatch(#"name="execution"\s+value="([^"]+)""#, in: html) else {
            throw AkszyError.missingField("execution")
        }

        var capComps = URLComponents(url: Self.casBase.appendingPathComponent("captcha"),
                                     resolvingAgainstBaseURL: false)!
        capComps.queryItems = [URLQueryItem(name: "timestamp", value: "\(Int(Date().timeIntervalSince1970 * 1000))")]
        let (captcha, capResp) = try await request(capComps.url!)
        guard capResp.statusCode == 200, captcha.starts(with: [0xFF, 0xD8]) else {
            throw AkszyError.badResponse("验证码不是 JPEG (HTTP \(capResp.statusCode))")
        }
        return LoginPage(execution: execution, captcha: captcha)
    }

    private func fetch(_ url: URL) async throws -> (String, HTTPURLResponse) {
        let (data, resp) = try await followChain(url)
        return (String(decoding: data, as: UTF8.self), resp)
    }

    private func followChain(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        let (data, resp) = try await request(url)
        return try await follow(resp, data: data)
    }

    /// 第 2 步: 加密密码并提交。成功返回 ST 票据 + jwgl 会话 cookie。
    public func submit(username: String, password: String,
                       captcha: String, execution: String) async throws -> LoginSuccess {

        // 公钥每次请求都会换, 必须现取现用, 且只取一次
        let (keyData, _) = try await request(Self.casBase.appendingPathComponent("getKey"))
        guard let keyJSON = try? JSONSerialization.jsonObject(with: keyData) as? [String: Any],
              let modulus = keyJSON["modulus"] as? String,
              let exponent = keyJSON["exponent"] as? String else {
            throw AkszyError.badResponse("getKey 返回不是预期 JSON")
        }
        let encPwd = AkszyRSA.encryptPassword(password, modulusHex: modulus, exponentHex: exponent)

        var comps = URLComponents(url: Self.casBase.appendingPathComponent("login"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "service", value: service)]
        let form = [
            "execution": execution,
            "_eventId": "submit",
            "lm": "usernameLogin",
            "geolocation": "",
            "username": username,
            "password": encPwd,
            "captcha": captcha,
            "rememberMe": "on",          // 勾上"一周内免登录"，少跳验证码
        ]
        let postHeaders = [
            "Origin": "https://sso.akszy.com",
            "Referer": comps.url!.absoluteString,
        ]
        let (data, resp) = try await request(comps.url!, method: "POST", form: form, headers: postHeaders)

        // 成功: 302 -> https://jwgl.akszy.com/jsxsd/?ticket=ST-xxx
        lastFailureStatus = resp.statusCode
        lastFailureHTML = String(decoding: data, as: UTF8.self)
        guard (300..<400).contains(resp.statusCode),
              let loc = resp.value(forHTTPHeaderField: "Location"),
              !loc.contains("sso.akszy.com/cas/login"),
              let landing = URL(string: loc, relativeTo: resp.url)?.absoluteURL else {
            // 失败: HTTP 200 重新渲染登录页，或跳转回 CAS 登录页
            throw AkszyError.loginRejected
        }
        let ticket = Self.firstMatch(#"ticket=(ST-[^&]+)"#, in: loc)

        // 带着 ticket 回业务系统完成校验, 这里会下发 jwgl 的 JSESSIONID
        let (finalData, final) = try await followChain(landing)
        let finalHTML = String(decoding: finalData, as: UTF8.self)
        if final.url?.absoluteString.contains("sso.akszy.com/cas/login") == true
            || finalHTML.contains("sso.akszy.com/cas/login") {
            lastFailureStatus = final.statusCode
            lastFailureHTML = finalHTML
            throw AkszyError.loginRejected
        }
        guard final.statusCode == 200 else {
            throw AkszyError.badResponse("ticket 换会话失败 HTTP \(final.statusCode)")
        }
        guard jar.cookies["JSESSIONID"] != nil || jar.cookies["TGC"] != nil || ticket != nil else {
            lastFailureStatus = final.statusCode
            lastFailureHTML = finalHTML
            throw AkszyError.loginRejected
        }
        return LoginSuccess(ticket: ticket,
                            landingURL: final.url ?? landing,
                            cookies: jar.cookies)
    }

    /// 第 3 步: 校验会话是否还能用
    public enum SessionStatus {
        case valid
        case expired
        case networkError
    }

    public func checkSessionStatus(path: String = "/jsxsd/framework/xsMain.jsp") async -> SessionStatus {
        guard let url = URL(string: path, relativeTo: Self.jwglBase) else { return .networkError }
        do {
            let (data, resp) = try await request(url)
            if (300..<400).contains(resp.statusCode) {
                let loc = resp.value(forHTTPHeaderField: "Location") ?? ""
                return loc.contains("sso.akszy.com") ? .expired : .valid
            }
            if resp.statusCode == 401 || resp.statusCode == 403 {
                return .expired
            }
            guard resp.statusCode == 200 else { return .networkError }
            let html = String(decoding: data, as: UTF8.self)
            return html.contains("sso.akszy.com/cas/login") ? .expired : .valid
        } catch {
            return .networkError
        }
    }

    public func isLoggedIn(path: String = "/jsxsd/framework/xsMain.jsp") async -> Bool {
        await checkSessionStatus(path: path) == .valid
    }

    // MARK: 工具

    static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}

/// 阻止 URLSession 自动跟随 302
final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - 用法示例 (SwiftUI)
//
//  @State var image: NSImage?
//  @State var page: AkszyCASClient.LoginPage?
//  let client = AkszyCASClient()
//
//  func startLogin() async {
//      let p = try! await client.loadLoginPage()
//      page = p
//      image = NSImage(data: p.captcha)          // 直接把验证码显示出来给用户看
//  }
//
//  func doLogin(user: String, pwd: String, code: String) async {
//      let r = try! await client.submit(username: user, password: pwd,
//                                       captcha: code, execution: page!.execution)
//      // r.cookies["JSESSIONID"] 就是教务系统的会话, 存 Keychain 里下次直接用
//  }
//
//  提醒: 密码千万不要明文存盘, 用 Keychain (SecItemAdd)。
