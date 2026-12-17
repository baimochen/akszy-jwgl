import SwiftUI

/// iOS 原生登录界面（遵循 iOS HIG + iOS 26 液态玻璃）：
/// - 系统标准输入体验（关闭首字母自动大写与拼写纠错、支持钥匙串/密码自动填充、键盘工具栏上一项/下一项）
/// - 支持 Face ID / 设备密码一键回填历史账号
/// - 轻触验证码原地展开 2× 清晰视图，旁置液态玻璃刷新按钮
struct IOSLoginView: View {
    @EnvironmentObject var auth: Auth
    @FocusState private var focus: Field?
    @State private var showPassword = false
    @State private var enlargeCaptcha = false
    @State private var webLogin = false

    enum Field { case user, pass, code }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    brandHeader
                    historyAccountPill
                    credentialsCard
                    actionStack
                    webFallbackSection
                }
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background { LoginBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Button {
                        moveFocus(-1)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .disabled(focus == .user || focus == nil)

                    Button {
                        moveFocus(1)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .disabled(focus == .code || focus == nil)

                    Spacer()

                    Button("完成") {
                        focus = nil
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if auth.captcha == nil {
                    Task { await auth.refreshCaptcha() }
                }
            }
            .sheet(isPresented: $webLogin) {
                NavigationStack {
                    WebLoginSheet { cookies in
                        auth.adopt(cookies)
                    }
                    .navigationTitle("网页认证")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
    }

    // MARK: - 顶部品牌区

    private var brandHeader: some View {
        VStack(spacing: 10) {
            ZStack {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 70, height: 70)
                    .liquidGlassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: .accentColor)
            }

            Text("阿克苏教务")
                .font(.system(size: 28, weight: .bold, design: .rounded))

            Text("统一身份认证 · sso.akszy.com")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
    }

    // MARK: - Face ID 历史账号快捷入口

    @ViewBuilder
    private var historyAccountPill: some View {
        if !Credentials.usernames.isEmpty {
            Menu {
                ForEach(Credentials.usernames, id: \.self) { name in
                    Button {
                        Task { await pickSavedAccount(name) }
                    } label: {
                        Label(name, systemImage: "faceid")
                    }
                }
                Divider()
                Menu("清除已保存账号") {
                    ForEach(Credentials.usernames, id: \.self) { name in
                        Button(name, role: .destructive) {
                            Credentials.forget(username: name)
                            auth.refreshTick += 1
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: Biometrics.available() ? "faceid" : "key.fill")
                        .foregroundStyle(.tint)
                    Text("使用已保存账号快速登录")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlassPill(interactive: true)
            }
            .id(auth.refreshTick)
        }
    }

    // MARK: - iOS 原生分组输入卡片

    private var credentialsCard: some View {
        VStack(spacing: 0) {
            // 工号/学号
            HStack(spacing: 12) {
                Image(systemName: "person.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                TextField("工号 / 学号", text: $auth.username)
                    .textContentType(.username)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .user)
                    .onSubmit { focus = .pass }
                if !auth.username.isEmpty {
                    Button {
                        auth.username = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider().padding(.leading, 50)

            // 密码
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                Group {
                    if showPassword {
                        TextField("密码", text: $auth.password)
                    } else {
                        SecureField("密码", text: $auth.password)
                    }
                }
                .textContentType(.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .pass)
                .onSubmit { focus = .code }

                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider().padding(.leading, 50)

            // 验证码
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 22)
                    TextField("验证码", text: $auth.code)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focus, equals: .code)
                        .onSubmit { Task { await auth.login() } }
                        .frame(minWidth: 0, maxWidth: .infinity)

                    if let img = auth.captcha {
                        Image(platformImage: img)
                            .interpolation(.high)
                            .resizable()
                            .frame(width: 84, height: 32)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.primary.opacity(0.12), lineWidth: 0.6)
                            )
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    enlargeCaptcha.toggle()
                                }
                            }
                    } else {
                        ProgressView()
                            .frame(width: 84, height: 32)
                    }

                    Button {
                        Task { await auth.refreshCaptcha() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                            .padding(7)
                    }
                    .liquidGlassButton()
                    .accessibilityLabel("刷新验证码")
                }

                if enlargeCaptcha, let img = auth.captcha {
                    Image(platformImage: img)
                        .interpolation(.high)
                        .resizable()
                        .aspectRatio(118.0 / 40.0, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                enlargeCaptcha = false
                            }
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider().padding(.leading, 50)

            // 记住账号密码开关
            Toggle(isOn: $auth.remember) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("记住账号与密码")
                        .font(.subheadline)
                    Text("密码加密存入钥匙串，再次使用需通过面容 ID / 锁屏密码验证")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.92),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.6)
        )
    }

    // MARK: - 登录按钮与诊断信息

    private var actionStack: some View {
        VStack(spacing: 12) {
            if !auth.message.isEmpty {
                Label {
                    Text(auth.message)
                        .font(.footnote)
                } icon: {
                    Image(systemName: auth.message.contains("成功") ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
                .foregroundStyle(auth.message.contains("成功") ? .green : .red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background((auth.message.contains("成功") ? Color.green : Color.red).opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if !auth.diagnostic.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("认证返回详情").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button("复制") { PlatformPasteboard.copy(auth.diagnostic) }
                            .font(.caption)
                    }
                    Text(auth.diagnostic)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                focus = nil
                Task { await auth.login() }
            } label: {
                HStack(spacing: 8) {
                    if auth.busy { ProgressView().tint(.white) }
                    Text(auth.busy ? "正在登录…" : "登 录")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
            .liquidGlassProminentButton()
            .controlSize(.large)
            .disabled(auth.busy || auth.captcha == nil)
        }
    }

    private var webFallbackSection: some View {
        VStack(spacing: 8) {
            Button {
                webLogin = true
            } label: {
                Label("使用内置网页登录（验证码更清晰）", systemImage: "globe")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .liquidGlassButton()
            .controlSize(.large)
        }
    }

    private func moveFocus(_ delta: Int) {
        let order: [Field] = [.user, .pass, .code]
        guard let current = focus, let idx = order.firstIndex(of: current) else { return }
        let next = idx + delta
        if order.indices.contains(next) {
            focus = order[next]
        }
    }

    private func pickSavedAccount(_ name: String) async {
        guard await Biometrics.authorize("解锁已保存的账号 \(name)") else {
            auth.message = "未通过生物识别验证"
            return
        }
        auth.username = name
        if let pwd = Credentials.password(for: name) {
            auth.password = pwd
            auth.message = "已填入 \(name) 的账号密码，请输入验证码"
            focus = .code
        } else {
            auth.message = "已填入账号，请填写密码"
            focus = .pass
        }
    }
}
