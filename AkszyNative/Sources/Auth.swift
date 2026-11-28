import SwiftUI
import AppKit
import Foundation

/// 原生登录：走 CAS 的 HTTP 接口（取 execution → 取验证码 → RSA 加密密码 → 提交 → 换 ST 票据）
@MainActor
final class Auth: ObservableObject {
    enum Phase { case booting, login, ready }

    @Published var phase: Phase = .booting
    @Published var username = ""
    @Published var password = ""
    @Published var code = ""
    @Published var captcha: NSImage?
    @Published var message = ""
    @Published var busy = false
    @Published var cookieCount = 0
    @Published var remember = true
    @Published var refreshTick = 0
    @Published var diagnostic = ""
    @Published var activeUsername: String = UserDefaults.standard.string(forKey: "active_username") ?? ""
    @Published var sessionEpoch = 0

    private var client = AkszyCASClient()
    private var didBoot = false
    private var execution = ""

    // MARK: 启动
    func bootstrapOnce() async {
        guard !didBoot else { return }
        didBoot = true
        await bootstrap()
    }

    func bootstrap() async {
        diag("bootstrap 开始")
        let saved = CookieFile.load()
        if !saved.isEmpty {
            let c = AkszyCASClient(cookies: saved)
            if await c.isLoggedIn() {
                client = c
                cookieCount = saved.count
                if activeUsername.isEmpty, let first = Credentials.usernames.first {
                    activeUsername = first
                    UserDefaults.standard.set(first, forKey: "active_username")
                }
                phase = .ready
                return
            }
        }
        diag("bootstrap → login 页")
        phase = .login            // 取验证码交给 LoginView 自己触发：
                                  // 这里切 phase 会让 SwiftUI 取消当前 task，请求会被中断
    }

    // MARK: 验证码
    func refreshCaptcha() async {
        diag("refreshCaptcha 开始")
        let debugCode = ProcessInfo.processInfo.environment["AKSZY_CAPTCHA"] ?? ""
        message = ""
        captcha = nil
        do {
            let page = try await client.loadLoginPage()
            execution = page.execution
            captcha = NSImage(data: page.captcha)
            let idx = UserDefaults.standard.integer(forKey: "cap_seq") + 1
            UserDefaults.standard.set(idx, forKey: "cap_seq")
            let f = "/tmp/captcha_\(idx).jpg"
            try? page.captcha.write(to: URL(fileURLWithPath: f))
            diag("取码 #\(idx) → \(f)")
            if !debugCode.isEmpty {
                code = debugCode
                diag("调试验证码: \(debugCode)，自动提交")
                await login()
            }
            let flag = NSString(string: "~/akszy_test.flag").expandingTildeInPath
            if FileManager.default.fileExists(atPath: flag) {
                let ans = NSString(string: "~/akszy_captcha_answer.txt").expandingTildeInPath
                diag("等待测试答案文件…")
                for _ in 0..<120 {
                    if let v = try? String(contentsOfFile: ans, encoding: .utf8) {
                        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty {
                            try? FileManager.default.removeItem(atPath: ans)
                            code = t
                            diag("测试答案: \(t)，自动提交")
                            await login()
                            break
                        }
                    }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
            diag("原生取验证码 OK (\(page.captcha.count) 字节, execution=\(page.execution))")
        } catch {
            message = "验证码加载失败：\(error.localizedDescription)"
            diag("refreshCaptcha 失败: \(error)")
        }
    }

    // MARK: 登录
    func login() async {
        guard !busy else { return }
        username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        password = password.trimmingCharacters(in: .newlines)
        if username.isEmpty || password.isEmpty || code.isEmpty {
            message = "学号、密码、验证码都要填"
            return
        }
        busy = true
        message = "正在登录…"
        diag("提交登录 用户=\(username) captcha=\"\(code)\"(长度\(code.count)) execution=\(execution)")
        defer { busy = false }

        do {
            let ok = try await client.submit(username: username, password: password,
                                             captcha: code, execution: execution)
            CookieFile.save(ok.cookies, username: username)
            cookieCount = ok.cookies.count
            setActiveUsername(username)
            message = "登录成功"
            if remember {
                Credentials.remember(username: username)
                Credentials.savePassword(password, for: username)
            } else {
                Credentials.remember(username: username)
                Credentials.deletePassword(for: username)
            }
            refreshTick += 1
            sessionEpoch += 1
            diag("原生登录成功 ticket=\(ok.ticket ?? "-") cookie=\(ok.cookies.count) 条")
            phase = .ready
        } catch AkszyError.loginRejected {
            let code401 = client.lastFailureStatus
            if code401 == 401 {
                message = "认证被拒（HTTP 401）：账号 \(username) 的密码不对，或失败次数过多被临时锁定"
            } else if code401 == 403 {
                message = "账号可能被禁用（HTTP 403）"
            } else {
                message = "登录失败（HTTP \(code401)）：账号 \(username) 的密码或验证码不对"
            }
            diagnostic = describeFailure()
            diag("原生登录被拒（账号/密码/验证码错）")
            code = ""
            await refreshCaptcha()
        } catch {
            message = "登录出错：\(error.localizedDescription)"
        }
    }

    /// 网页登录成功后接管 cookie
    func adopt(_ map: [String: String]) {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        CookieFile.save(map, username: user.isEmpty ? nil : user)
        client = AkszyCASClient(cookies: map)
        cookieCount = map.count
        let label = user.isEmpty ? "网页登录" : user
        Credentials.remember(username: label)
        setActiveUsername(label)
        sessionEpoch += 1
        diag("网页登录接管 cookie \(map.count) 条")
        phase = .ready
    }

    /// 多账号切换：若该账号缓存的 cookie 仍有效则直接切换，否则退回登录页并预填账号
    func switchAccount(to target: String) async -> Bool {
        let cached = CookieFile.loadAccount(target)
        if !cached.isEmpty {
            let c = AkszyCASClient(cookies: cached)
            if await c.isLoggedIn() {
                CookieFile.save(cached, username: target)
                client = c
                cookieCount = cached.count
                setActiveUsername(target)
                sessionEpoch += 1
                NotificationCenter.default.post(name: .syncWebCookies, object: nil)
                diag("切换账号到 \(target)（缓存有效，已刷新应用状态）")
                return true
            }
        }
        logout(keepCachedAccountCookies: true)
        username = target
        return false
    }

    func hasCachedCookies(for user: String) -> Bool {
        !CookieFile.loadAccount(user).isEmpty
    }

    private func setActiveUsername(_ name: String) {
        activeUsername = name
        UserDefaults.standard.set(name, forKey: "active_username")
    }

    /// 把服务器返回的东西整理成人能看的一行
    private func describeFailure() -> String {
        let html = client.lastFailureHTML
        var ex = "-"
        if let re = try? NSRegularExpression(pattern: "name=\"execution\"\\s+value=\"([^\"]+)\""),
           let m = re.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)) {
            ex = (html as NSString).substring(with: m.range(at: 1))
        }
        let text = html
            .replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        diag("失败详情: status=\(client.lastFailureStatus) execution=\(ex) len=\(html.count)")
        return "HTTP \(client.lastFailureStatus) · 返回 execution=\(ex) · \(html.count) 字节\n\(String(text.prefix(180)))"
    }

    func logout(keepCachedAccountCookies: Bool = false) {
        CookieFile.removeActive()
        if !keepCachedAccountCookies && !activeUsername.isEmpty {
            CookieFile.removeAccount(activeUsername)
        }
        client = AkszyCASClient()          // 丢掉旧会话，否则复用旧 cookie 会一直失败
        captcha = nil
        execution = ""
        code = ""
        password = ""
        message = ""
        diagnostic = ""
        cookieCount = 0
        setActiveUsername("")
        phase = .login                     // LoginView.onAppear 会发现 captcha == nil 并重新取码
    }
}
