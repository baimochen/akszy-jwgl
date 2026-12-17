import SwiftUI

/// 消息通知、公告留言、在线问答与安全设置（修改密码）专属原生套件（覆盖 5 项）：
/// 1) 已收公告 (/ggly/ysgg_query)
/// 2) 已收留言 (/ggly/ysly_query)
/// 3) 消息通知 (/ggly/xxtz_query)
/// 4) 在线问答 (/zxwd/zxwd_opt)
/// 5) 修改密码 (/grsz/grsz_xgmm) —— 客户端完整校验，严格只读拦截，不提交真实密码变更

enum MessagesSecurityMode: Hashable {
    case notices
    case messages
    case notifications
    case onlineQA
    case changePassword
}

struct MessagesAndSecurityView: View {
    let mode: MessagesSecurityMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .notices:
            PaginatedApplicationListView(
                title: "已收公告",
                subtitle: "查看教务系统发布的校园公告与通知正文",
                icon: "megaphone",
                tint: .cyan,
                entryPath: "/ggly/ysgg_query",
                onOpenWeb: onOpenWeb
            )
        case .messages:
            PaginatedApplicationListView(
                title: "已收留言",
                subtitle: "查看收件箱留言记录与回复详情",
                icon: "envelope.open",
                tint: .cyan,
                entryPath: "/ggly/ysly_query",
                readOnlyNotice: "安全保护：删除或回复留言操作已锁定为只读查阅。",
                onOpenWeb: onOpenWeb
            )
        case .notifications:
            PaginatedApplicationListView(
                title: "消息通知",
                subtitle: "查看教务各业务待办提醒与推送记录",
                icon: "bell.badge",
                tint: .cyan,
                entryPath: "/ggly/xxtz_query",
                readOnlyNotice: "安全保护：标为已读/清理消息通知等状态写操作已锁定为只读查阅。",
                onOpenWeb: onOpenWeb
            )
        case .onlineQA:
            PaginatedApplicationListView(
                title: "在线问答",
                subtitle: "浏览教务常见问题解答与历史提问回复",
                icon: "bubble.left.and.bubble.right",
                tint: .cyan,
                entryPath: "/zxwd/zxwd_opt",
                readOnlyNotice: "安全保护：发送新提问与写操作已在原生端锁定为只读预览。",
                onOpenWeb: onOpenWeb
            )
        case .changePassword:
            PasswordChangeView(onOpenWeb: onOpenWeb)
        }
    }
}

private struct PasswordChangeView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var accountID = ""
    @State private var oldPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var showPreview = false

    private var meetsLength: Bool { newPassword.count >= 8 }
    private var hasDigit: Bool { newPassword.range(of: "\\d", options: .regularExpression) != nil }
    private var hasLetter: Bool { newPassword.range(of: "[a-zA-Z]", options: .regularExpression) != nil }
    private var matchesConfirm: Bool { !newPassword.isEmpty && newPassword == confirmPassword }
    private var allValid: Bool { !oldPassword.isEmpty && meetsLength && hasDigit && hasLetter && matchesConfirm }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DomainHeaderBar(
                title: "修改密码",
                subtitle: "校对新密码复杂度规则（测试期严禁真实改密）",
                icon: "key",
                tint: .cyan,
                busy: loading,
                webPath: "/grsz/grsz_xgmm",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadAccount() } }
            )

            ReadOnlySafetyBanner(message: "安全保护：为防止测试期间误改真实教务/统一身份认证密码，本页严格只读校验规则与参数预览，绝不向服务端提交修改请求。如确实需要改密，请点右侧切回网页模式完成。") {
                onOpenWeb("/grsz/grsz_xgmm")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在读取当前账号信息…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/grsz/grsz_xgmm",
                    onRetry: { Task { await loadAccount() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        GroupBox("密码安全规则校验（本地）") {
                            VStack(alignment: .leading, spacing: 10) {
                                #if os(macOS)
                                HStack {
                                    Text("登录账号").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                                    Text(accountID.isEmpty ? auth.activeUsername : accountID)
                                        .font(AppFont.f(13, .semibold))
                                        .textSelection(.enabled)
                                }
                                HStack {
                                    Text("旧密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                                    SecureField("输入当前密码（仅本地模拟校验）", text: $oldPassword)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: 280)
                                }
                                HStack {
                                    Text("新密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                                    SecureField("至少 8 位且包含数字与字母", text: $newPassword)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: 280)
                                }
                                HStack {
                                    Text("确认新密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                                    SecureField("再次输入新密码", text: $confirmPassword)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(maxWidth: 280)
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    ruleRow("长度至少 8 位", ok: meetsLength)
                                    ruleRow("包含字母（A-Z / a-z）", ok: hasLetter)
                                    ruleRow("包含数字（0-9）", ok: hasDigit)
                                    ruleRow("两次新密码输入一致", ok: matchesConfirm)
                                }
                                .padding(.leading, 98)
                                .padding(.top, 4)

                                HStack(spacing: 10) {
                                    Spacer().frame(width: 90)
                                    Button(showPreview ? "收起参数预览" : "本地校验并预览请求（不发送）") {
                                        showPreview.toggle()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(!allValid)

                                    Button("在网页模式真实改密") {
                                        onOpenWeb("/grsz/grsz_xgmm")
                                    }
                                    .buttonStyle(.bordered)
                                }
                                #else
                                LabeledContent("登录账号") {
                                    Text(accountID.isEmpty ? auth.activeUsername : accountID)
                                        .font(AppFont.f(13, .semibold))
                                        .textSelection(.enabled)
                                }
                                SecureField("旧密码（仅本地模拟校验）", text: $oldPassword)
                                    .textFieldStyle(.roundedBorder)
                                SecureField("新密码（至少 8 位含数字与字母）", text: $newPassword)
                                    .textFieldStyle(.roundedBorder)
                                SecureField("确认新密码", text: $confirmPassword)
                                    .textFieldStyle(.roundedBorder)
                                VStack(alignment: .leading, spacing: 5) {
                                    ruleRow("长度至少 8 位", ok: meetsLength)
                                    ruleRow("包含字母（A-Z / a-z）", ok: hasLetter)
                                    ruleRow("包含数字（0-9）", ok: hasDigit)
                                    ruleRow("两次新密码输入一致", ok: matchesConfirm)
                                }
                                .padding(.top, 4)
                                VStack(spacing: 8) {
                                    Button(showPreview ? "收起参数预览" : "本地校验并预览请求（不发送）") {
                                        showPreview.toggle()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .frame(maxWidth: .infinity)
                                    .disabled(!allValid)

                                    Button("在网页模式真实改密") {
                                        onOpenWeb("/grsz/grsz_xgmm")
                                    }
                                    .buttonStyle(.bordered)
                                    .frame(maxWidth: .infinity)
                                }
                                #endif
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if showPreview {
                            GroupBox("模拟请求摘要（已拦截，未发送）") {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("目标接口：POST /jsxsd/grsz/grsz_xgmm")
                                    Text("参数字段：id=\(accountID.isEmpty ? auth.activeUsername : accountID), upt=1, oldpassword=***, password1=***, password2=***")
                                    Text("本地规则结果：\(allValid ? "全部通过" : "未满足复杂度要求")")
                                }
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadAccount() }
    }

    private func ruleRow(_ text: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .font(AppFont.f(11))
                .foregroundStyle(ok ? .green : .secondary)
            Text(text)
                .font(AppFont.f(11.5))
                .foregroundStyle(ok ? .primary : .secondary)
        }
    }

    private func loadAccount() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/grsz/grsz_xgmm")
            if let f = HTMLFormParser.parseForms(html).first,
               let idField = f.fields.first(where: { $0.name == "id" }), !idField.value.isEmpty {
                accountID = idField.value
            } else {
                accountID = auth.activeUsername
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}
