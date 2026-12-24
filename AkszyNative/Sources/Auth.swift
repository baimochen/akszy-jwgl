import SwiftUI
import Foundation

/// 原生登录：走 CAS 的 HTTP 接口（取 execution → 取验证码 → RSA 加密密码 → 提交 → 换 ST 票据）
@MainActor
final class Auth: ObservableObject {
    enum Phase { case booting, login, ready }

    @Published var phase: Phase = .booting
    @Published var username = ""
    @Published var password = ""
    @Published var code = ""
    @Published var captcha: PlatformImage?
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
    private var lastKeepAliveAt: Date = .distantPast

    // MARK: 启动
    func bootstrapOnce() async {
        guard !didBoot else { return }
        didBoot = true
        await bootstrap()
    }

    private func ensureActiveUsernameIfNeeded() {
        if activeUsername.isEmpty, let first = Credentials.usernames.first {
            activeUsername = first
            UserDefaults.standard.set(first, forKey: "active_username")
        }
    }

    func bootstrap() async {
        diag("bootstrap 开始")
        let saved = CookieFile.load()
        if !saved.isEmpty {
            let c = AkszyCASClient(cookies: saved)
            switch await c.checkSessionStatus() {
            case .valid:
                client = c
                cookieCount = saved.count
                ensureActiveUsernameIfNeeded()
                lastKeepAliveAt = Date()
                phase = .ready
                return
            case .expired:
                diag("JSESSIONID 已失效，尝试 TGC 静默续期…")
                if await SessionRenewer.shared.renewIfPossible() {
                    let refreshed = CookieFile.load()
                    client = AkszyCASClient(cookies: refreshed)
                    cookieCount = refreshed.count
                    ensureActiveUsernameIfNeeded()
                    lastKeepAliveAt = Date()
                    phase = .ready
                    return
                }
            case .networkError:
                // 断网/弱网/临时超时不踢回登录页，先离线进入主界面保留上下文
                diag("网络暂不可用，离线保留登录态")
                client = c
                cookieCount = saved.count
                ensureActiveUsernameIfNeeded()
                phase = .ready
                return
            }
        }
        diag("bootstrap → login 页")
        phase = .login            // 取验证码交给 LoginView 自己触发：
                                  // 这里切 phase 会让 SwiftUI 取消当前 task，请求会被中断
    }

    /// 前台滑动保活：距离上次校验超过 10 分钟时静默检测并在失效时自动通过 TGC 续期
    func keepAliveIfNeeded() async {
        guard phase == .ready else { return }
        let now = Date()
        guard now.timeIntervalSince(lastKeepAliveAt) >= 600 else { return }
        lastKeepAliveAt = now
        let saved = CookieFile.load()
        guard !saved.isEmpty else { return }
        let c = AkszyCASClient(cookies: saved)
        let status = await c.checkSessionStatus()
        if status == .expired {
            if await SessionRenewer.shared.renewIfPossible() {
                let refreshed = CookieFile.load()
                client = AkszyCASClient(cookies: refreshed)
                cookieCount = refreshed.count
                diag("前台保活已通过 TGC 自动续期")
            }
        }
    }

    // MARK: 验证码
    func refreshCaptcha(preserveMessage: Bool = false) async {
        diag("refreshCaptcha 开始")
        let debugCode = ProcessInfo.processInfo.environment["AKSZY_CAPTCHA"] ?? ""
        if !preserveMessage {
            message = ""
        }
        captcha = nil
        do {
            let page = try await client.loadLoginPage()
            execution = page.execution
            captcha = PlatformImage(data: page.captcha)
            let idx = UserDefaults.standard.integer(forKey: "cap_seq") + 1
            UserDefaults.standard.set(idx, forKey: "cap_seq")
            let f = FileManager.default.temporaryDirectory.appendingPathComponent("captcha_\(idx).jpg")
            try? page.captcha.write(to: f)
            diag("取码 #\(idx) → \(f.path)")
            if !debugCode.isEmpty {
                code = debugCode
                diag("调试验证码: \(debugCode)，自动提交")
                await login()
            }
            diag("原生取验证码 OK (\(page.captcha.count) 字节, execution=\(page.execution))")
        } catch {
            if !preserveMessage || message.isEmpty {
                message = "验证码加载失败：\(error.localizedDescription)"
            }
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
            let failure = parseLoginFailure()
            message = failure
            diagnostic = ""
            diag("原生登录被拒：\(failure)")
            code = ""
            await refreshCaptcha(preserveMessage: true)
        } catch {
            let desc = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            message = desc.isEmpty ? "登录失败：网络异常或服务暂不可用" : "登录出错：\(desc)"
            diagnostic = ""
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

    /// 供学工/OA 快速验证码续期后就地更新会话（不退回登录页）
    func applyRefreshedCookies(_ map: [String: String], username: String) {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        CookieFile.save(map, username: user.isEmpty ? nil : user)
        client = AkszyCASClient(cookies: map)
        cookieCount = map.count
        if !user.isEmpty {
            Credentials.remember(username: user)
            setActiveUsername(user)
        } else {
            OANet.reloadForActiveAccount()
            XGNet.reloadForActiveAccount()
        }
        lastKeepAliveAt = Date()
    }

    /// 多账号切换：使用隔离续期校验目标账号 Cookie，避免写串旧账号文件；断网时保留当前会话并提示失败
    func switchAccount(to target: String) async -> Bool {
        let cached = CookieFile.loadAccount(target)
        if !cached.isEmpty {
            let c = AkszyCASClient(cookies: cached)
            let status = await c.checkSessionStatus()
            var finalCookies: [String: String]? = (status == .valid) ? cached : nil
            if status == .expired {
                finalCookies = await SessionRenewer.shared.renew(cookies: cached, targetUsername: nil)
            } else if status == .networkError {
                message = "网络暂不可用，无法验证目标账号"
                return false
            }
            if let validCookies = finalCookies {
                AppSafetyUnlock.shared.isUnlocked = false
                NotificationCenter.default.post(name: .akszyAccountWillChange, object: nil)
                CookieFile.save(validCookies, username: target)
                client = AkszyCASClient(cookies: validCookies)
                cookieCount = validCookies.count
                setActiveUsername(target)
                lastKeepAliveAt = Date()
                await CookieBridge.clearAllAkszyCookies()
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
        OANet.reloadForActiveAccount()
        XGNet.reloadForActiveAccount()
    }

    /// 从 CAS 登录失败响应中提取简洁、准确的中文错误提示（避免输出整页 HTML 文本）
    private func parseLoginFailure() -> String {
        let html = client.lastFailureHTML
        let status = client.lastFailureStatus
        var ex = "-"
        if let m = AkszyCASClient.firstMatch("name=\"execution\"\\s+value=\"([^\"]+)\"", in: html) {
            ex = m
        }

        let extracted = extractCASErrorText(from: html)
        diag("失败详情: status=\(status) execution=\(ex) len=\(html.count) extracted=\(extracted)")

        let combined = extracted.isEmpty ? html : extracted
        if extracted.contains("验证码")
            || combined.contains("验证码错误")
            || combined.contains("验证码不正确")
            || combined.contains("验证码无效")
            || combined.contains("验证码已过期") {
            return "验证码错误或已过期，已自动刷新验证码，请重新输入"
        }
        if extracted.contains("锁定") || extracted.contains("冻结") || extracted.contains("频繁")
            || combined.contains("已被锁定") || combined.contains("尝试次数过多") {
            return "密码错误次数过多，账号已被临时锁定，请稍后再试"
        }
        if extracted.contains("密码") || extracted.contains("用户名") || extracted.contains("凭证")
            || combined.contains("用户名或密码错误") || combined.contains("账号或密码错误")
            || combined.contains("Bad credentials") {
            let detail = extracted.isEmpty ? "账号或密码错误，请核对后重试" : extracted
            return detail.contains("核对") ? detail : "\(detail)（请点「显示」核对密码，或确认未选错历史账号）"
        }
        if status == 401 {
            if !extracted.isEmpty {
                return "\(extracted)（请核对学号、密码与验证码，或改用网页登录）"
            }
            return "账号或密码错误（或失败次数过多被临时锁定），请核对后重试"
        }
        if status == 403 {
            return "账号已被禁用或当前无登录权限"
        }
        if !extracted.isEmpty {
            return "登录失败：\(String(extracted.prefix(80)))"
        }
        return "登录失败：账号、密码或验证码有误（已自动刷新验证码，请核对后重试）"
    }

    private func extractCASErrorText(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["message", "msg", "error", "error_description"] {
                if let s = obj[key] as? String {
                    let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty { return clean }
                }
            }
        }

        let patterns = [
            "<[^>]*id=[\"'](?:errormsg|error|errors|errorTip|loginError)[\"'][^>]*>([\\s\\S]*?)</",
            "<li[^>]*class=[\"'][^\"']*tipLi[^\"']*[\"'][^>]*>([\\s\\S]*?)</li>",
            "<div[^>]*class=[\"'][^\"']*(?:errors?|alert-danger|alert-error)[^\"']*[\"'][^>]*>([\\s\\S]*?)</div>",
            "(?:errorMsg|errormsg)\\s*[:=]\\s*[\"']([^\"']+)[\"']",
        ]
        for pat in patterns {
            if let hit = AkszyCASClient.firstMatch(pat, in: raw) {
                let clean = hit
                    .replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
                    .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                    .replacingOccurrences(of: "&nbsp;", with: " ")
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty && !clean.contains("${") {
                    return clean
                }
            }
        }
        return ""
    }

    func logout(keepCachedAccountCookies: Bool = false) {
        let previousUser = activeUsername
        AppSafetyUnlock.shared.isUnlocked = false
        NotificationCenter.default.post(name: .akszyAccountWillChange, object: nil)
        CookieFile.removeActive()
        if !keepCachedAccountCookies && !previousUser.isEmpty {
            CookieFile.removeAccount(previousUser)
            OACookieFile.clear(for: previousUser)
            XGCookieFile.clear(for: previousUser)
            Credentials.deleteSecretData(service: "com.akszy.jwgl.emp", account: previousUser)
        }
        Task { await CookieBridge.clearAllAkszyCookies() }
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
