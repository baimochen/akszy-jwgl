import SwiftUI

struct LoginView: View {
    @EnvironmentObject var auth: Auth
    @FocusState private var focus: Field?
    @State private var showPassword = false
    @State private var zoomCaptcha = false
    @State private var webLogin = false
    enum Field { case user, pass, code }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LoginBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack {
                        Spacer(minLength: 16)
                        loginCard
                        Spacer(minLength: 16)
                    }
                    .frame(minHeight: geo.size.height)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .desktopMinFrame(width: 860, height: 620)
        .onAppear {
            #if os(macOS)
            focus = .user
            #endif
            if auth.captcha == nil {
                Task { await auth.refreshCaptcha() }
            }
        }
        .sheet(isPresented: $zoomCaptcha) {
            VStack(spacing: 14) {
                if let img = auth.captcha {
                    Image(platformImage: img)
                        .interpolation(.high)
                        .resizable()
                        .aspectRatio(118.0 / 40.0, contentMode: .fit)
                        .frame(maxWidth: 472)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                HStack {
                    Button("换一张") { Task { await auth.refreshCaptcha() } }
                    Button("关闭") { zoomCaptcha = false }
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $webLogin) {
            WebLoginSheet { cookies in auth.adopt(cookies) }
        }
    }

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            accountRow

            passwordRow

            captchaRow

            HStack(spacing: 8) {
                Toggle(isOn: $auth.remember) {
                    Text("记住账号密码").font(AppFont.f(11))
                }
                .adaptiveCheckboxToggle()
                Text(Biometrics.available() ? "（下次用生物识别解锁）" : "（下次用设备密码解锁）")
                    .font(AppFont.f(10))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.top, 2)

            if !auth.message.isEmpty {
                Text(auth.message)
                    .font(AppFont.f(12))
                    .foregroundStyle(auth.message.contains("成功") ? Color.green : Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
            }

            // 服务器返回的原始信息（登录失败时才有）
            if !auth.diagnostic.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("服务器返回").font(AppFont.f(10, .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("改用网页登录") { webLogin = true }
                            .adaptiveLinkButton().font(AppFont.f(10))
                        Button("复制") {
                            PlatformPasteboard.copy(auth.diagnostic)
                        }
                        .adaptiveLinkButton().font(AppFont.f(10))
                    }
                    Text(auth.diagnostic)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(8)
                .background(.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                .padding(.top, 8)
            }

            Button {
                Task { await auth.login() }
            } label: {
                HStack(spacing: 8) {
                    if auth.busy { ProgressView().controlSize(.small) }
                    Text(auth.busy ? "登录中…" : "登 录")
                        .font(AppFont.f(14, .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(auth.busy || auth.captcha == nil)
            .padding(.top, 16)

            HStack(spacing: 12) {
                Button("用网页登录（验证码更清楚）") { webLogin = true }
                    .adaptiveLinkButton()
                    .font(AppFont.f(11))
            }
            .padding(.top, 8)

            Text("密码存在本机钥匙串，填回前要过一次生物识别；关掉「记住」就只存账号。")
                .font(AppFont.f(10))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(26)
        .frame(maxWidth: 420, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
        .padding(.horizontal, 16)
    }

    // MARK: 头部
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("统一身份认证").font(AppFont.f(26, .bold))
            Text("sso.akszy.com · 阿克苏职业技术学院")
                .font(AppFont.f(12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 20)
    }

    // MARK: 账号 + 历史
    private var accountRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("学号 / 工号").font(AppFont.f(11)).foregroundStyle(.secondary)
                if !Credentials.usernames.isEmpty {
                    Menu {
                        ForEach(Credentials.usernames, id: \.self) { name in
                            Button(name) { Task { await pick(name) } }
                        }
                        Divider()
                        Menu("清除记录") {
                            ForEach(Credentials.usernames, id: \.self) { name in
                                Button(name) { Credentials.forget(username: name); auth.refreshTick += 1 }
                            }
                        }
                    } label: {
                        Label("历史账号", systemImage: "clock.arrow.circlepath")
                            .font(AppFont.f(10))
                    }
                    .adaptiveBorderlessMenu()
                    .fixedSize()
                }
                Spacer()
            }
            HStack(spacing: 8) {
                TextField("", text: $auth.username)
                    .textFieldStyle(.plain)
                    .font(AppFont.f(14))
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(PlatformColor.fieldBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(.black.opacity(0.08)))
                    .focused($focus, equals: .user)
                    .onSubmit { focus = .pass }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.bottom, 12)
        .id(auth.refreshTick)          // 改了历史账号后重新渲染
    }

    // MARK: 密码（可切换显示，方便核对）
    private var passwordRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("密码").font(AppFont.f(11)).foregroundStyle(.secondary)
                Button(showPassword ? "隐藏" : "显示") { showPassword.toggle() }
                    .adaptiveLinkButton().font(AppFont.f(10))
                Spacer()
            }
            Group {
                if showPassword {
                    TextField("", text: $auth.password).focused($focus, equals: .pass)
                } else {
                    SecureField("", text: $auth.password).focused($focus, equals: .pass)
                }
            }
            .textFieldStyle(.plain)
            .font(AppFont.f(14))
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(PlatformColor.fieldBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(.black.opacity(0.08)))
            .frame(maxWidth: .infinity, alignment: .leading)
            .onSubmit { focus = .code }
        }
        .padding(.bottom, 12)
    }

    private var captchaRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("验证码").font(AppFont.f(11)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                TextField("", text: $auth.code)
                    .textFieldStyle(.plain)
                    .font(AppFont.f(14))
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(PlatformColor.fieldBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(.black.opacity(0.08)))
                    .frame(width: 132)
                    .focused($focus, equals: .code)
                    .onSubmit { Task { await auth.login() } }

                if let img = auth.captcha {
                    Image(platformImage: img)
                        .interpolation(.high)
                        .resizable()
                        .frame(width: 118, height: 40)          // 原尺寸
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9)
                            .stroke(.black.opacity(0.08)))
                        .onTapGesture { zoomCaptcha = true }
                        .desktopHelp("点一下看大图")
                } else {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(PlatformColor.fieldBg.opacity(0.6))
                        .frame(width: 118, height: 40)
                        .overlay(ProgressView().controlSize(.small))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Button("换一张") { Task { await auth.refreshCaptcha() } }
                        .adaptiveLinkButton()
                        .font(AppFont.f(11))
                    Button("看大图") { zoomCaptcha = true }
                        .adaptiveLinkButton()
                        .font(AppFont.f(11))
                        .disabled(auth.captcha == nil)
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 选历史账号
    private func pick(_ name: String) async {
        guard await Biometrics.authorize("解锁已保存的账号 \(name)") else {
            auth.message = "未通过验证"
            return
        }
        auth.username = name
        if let pwd = Credentials.password(for: name) {
            auth.password = pwd
            auth.message = "已填入 \(name) 的账号密码"
        } else {
            auth.message = "已填入账号，密码请自己输"
        }
        focus = auth.password.isEmpty ? .pass : .code
    }
}

struct LoginBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.87, green: 0.91, blue: 0.97),
                                    Color(red: 0.97, green: 0.94, blue: 0.94)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color.blue.opacity(0.22)).frame(width: 520).blur(radius: 90)
                .offset(x: -220, y: -160)
            Circle().fill(Color.pink.opacity(0.18)).frame(width: 460).blur(radius: 90)
                .offset(x: 240, y: 180)
            Circle().fill(Color.teal.opacity(0.14)).frame(width: 380).blur(radius: 80)
                .offset(x: 120, y: -220)
        }
        .ignoresSafeArea()
    }
}
