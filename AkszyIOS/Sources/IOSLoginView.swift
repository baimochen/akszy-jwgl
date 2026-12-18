import SwiftUI

/// iOS 原生登录界面（严格按确认的极光流体 Liquid Glass 单屏居中方案实现）
struct IOSLoginView: View {
    @EnvironmentObject var auth: Auth
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focus: Field?
    @State private var showPassword = false
    @State private var enlargeCaptcha = false
    @State private var webLogin = false
    @State private var showErrorAlert = false
    @State private var wasBusy = false

    enum Field { case user, pass, code }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 18) {
                            heroSection
                            loginCard
                        }
                        .frame(maxWidth: 420)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 20)
                        .frame(minHeight: geo.size.height)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: auth.busy) { _, nowBusy in
                        if nowBusy {
                            wasBusy = true
                        } else if wasBusy {
                            wasBusy = false
                            if auth.phase != .ready,
                               !auth.message.isEmpty,
                               !auth.message.contains("成功") {
                                focus = nil
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    proxy.scrollTo("loginErrorBanner", anchor: .center)
                                }
                                showErrorAlert = true
                            }
                        }
                    }
                }
            }
            .background { IOSAuroraBackdrop() }
            .alert("登录失败", isPresented: $showErrorAlert) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(auth.message)
            }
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

    // MARK: - 顶部三层液态玻璃校徽与标题

    private var heroSection: some View {
        VStack(spacing: 10) {
            IOSSchoolCrestIcon(size: 82)

            VStack(spacing: 4) {
                Text("阿克苏教务")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text("统一身份认证 · sso.akszy.com")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 主悬浮 Liquid Glass 登录卡片

    private var loginCard: some View {
        VStack(spacing: 11) {
            // 工号 / 学号胶囊输入
            glassCapsuleRow {
                Image(systemName: "person.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)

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

            // 密码胶囊输入
            glassCapsuleRow {
                Image(systemName: "lock.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)

                Group {
                    if showPassword {
                        TextField("统一认证密码", text: $auth.password)
                    } else {
                        SecureField("统一认证密码", text: $auth.password)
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
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
            }

            // 验证码胶囊输入 + 内嵌验证码 + 刷新
            glassCapsuleRow {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)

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
                        .frame(width: 82, height: 30)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 0.6))
                        .onTapGesture {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                enlargeCaptcha.toggle()
                            }
                        }
                } else {
                    ProgressView()
                        .frame(width: 82, height: 30)
                }

                Button {
                    Task { await auth.refreshCaptcha() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .liquidGlassPill(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("刷新验证码")
            }

            if enlargeCaptcha, let img = auth.captcha {
                Image(platformImage: img)
                    .interpolation(.high)
                    .resizable()
                    .aspectRatio(118.0 / 40.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.6), lineWidth: 0.8)
                    )
                    .onTapGesture {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            enlargeCaptcha = false
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            // 记住账号与密码勾选行
            Button {
                auth.remember.toggle()
            } label: {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(auth.remember ? Color.accentColor : Color.white.opacity(scheme == .dark ? 0.16 : 0.55))
                            .frame(width: 18, height: 18)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(auth.remember ? Color.accentColor : Color.white.opacity(0.68), lineWidth: 1.2)
                            )
                        if auth.remember {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }

                    (
                        Text("记住账号与密码 ")
                            .foregroundColor(.secondary)
                        + Text("（加密存入钥匙串）")
                            .foregroundColor(.primary)
                            .fontWeight(.semibold)
                    )
                    .font(.caption)
                    .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 状态/错误/诊断提示（仅存在时显示）
            if !auth.message.isEmpty {
                Label {
                    Text(auth.message)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: auth.message.contains("成功") ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
                .foregroundStyle(auth.message.contains("成功") ? .green : .red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .background((auth.message.contains("成功") ? Color.green : Color.red).opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .id("loginErrorBanner")
            }

            if !auth.diagnostic.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("认证返回详情").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button("复制") { PlatformPasteboard.copy(auth.diagnostic) }
                            .font(.caption)
                    }
                    Text(auth.diagnostic)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            // 蓝色高光胶囊主登录按钮
            Button {
                focus = nil
                Task { await auth.login() }
            } label: {
                HStack(spacing: 8) {
                    if auth.busy { ProgressView().tint(.white) }
                    Text(auth.busy ? "正在登录…" : "登 录")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .contentShape(Capsule())
            }
            .liquidGlassProminentButton()
            .buttonBorderShape(.capsule)
            .disabled(auth.busy || auth.captcha == nil)

            // 分隔线
            HStack(spacing: 10) {
                Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 0.6)
                Text("或快捷登录")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 0.6)
            }
            .padding(.vertical, 2)

            // 面容 ID 填充已保存账号（有历史账号时展示）
            if !Credentials.usernames.isEmpty {
                Menu {
                    ForEach(Credentials.usernames, id: \.self) { name in
                        Button {
                            Task { await pickSavedAccount(name) }
                        } label: {
                            Label(name, systemImage: Biometrics.available() ? "faceid" : "key.fill")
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
                        Text(Biometrics.available() ? "使用面容 ID 填充已保存账号" : "使用已保存账号快速填充")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .liquidGlassPill(interactive: true)
                }
                .id(auth.refreshTick)
            }

            // 内置网页登录（去掉括号和多余解释）
            Button {
                webLogin = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "globe")
                    Text("使用内置网页登录")
                        .lineLimit(1)
                }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .liquidGlassPill(interactive: true)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .liquidGlassCard(cornerRadius: 30, interactive: false)
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(scheme == .dark ? 0.28 : 0.72), .white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        )
        .shadow(color: .black.opacity(scheme == .dark ? 0.36 : 0.14), radius: 22, x: 0, y: 12)
    }

    private func glassCapsuleRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            content()
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            Capsule()
                .fill(Color.white.opacity(scheme == .dark ? 0.10 : 0.28))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.24 : 0.68), lineWidth: 0.9)
        )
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
