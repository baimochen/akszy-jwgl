import SwiftUI
import WebKit

/// iOS 原生我的与设置页面（Apple HIG .insetGrouped 表单 + 多账号切换 + 安全护栏说明）
struct IOSSettingsView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var oaStore: OAStore
    @AppStorage("fontScale") private var fontScale: Double = 1.0
    @AppStorage("oa_send_read_receipts") private var sendReadReceipts = true

    @State private var savedUsers: [String] = []
    @State private var switchingUser: String?
    @State private var statusMsg = ""
    @State private var confirmClearLogout = false

    private var appVersionText: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "3"
        return "\(ver) (\(build))"
    }

    private var glassModeText: String {
        if #available(iOS 26.0, *) {
            return "iOS 26 原生液态玻璃（Liquid Glass）"
        }
        return "系统自适应毛玻璃材质"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("OA 个人名片") {
                    OAProfileSummaryCard(store: oaStore, chat: oaStore.chat)
                        .padding(.vertical, 4)
                }

                Section("当前账号") {
                    LabeledContent("登录身份", value: auth.activeUsername.isEmpty ? "已登录教务会话" : auth.activeUsername)
                    LabeledContent("认证通道", value: "CAS + 教务原生会话")

                    Button(role: .none) {
                        auth.logout(keepCachedAccountCookies: true)
                    } label: {
                        Label("切换账号（保留本机登录缓存）", systemImage: "person.2.badge.gearshape")
                    }

                    Button(role: .destructive) {
                        confirmClearLogout = true
                    } label: {
                        Label("彻底退出并清除登录态", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }

                if !savedUsers.isEmpty {
                    Section("本机已保存账号（一键热切）") {
                        ForEach(savedUsers, id: \.self) { user in
                            Button {
                                guard user != auth.activeUsername else { return }
                                switchAccount(to: user)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(user)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(auth.hasCachedCookies(for: user) ? "已缓存有效会话 Cookie" : "使用已保存密码静默校验")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if switchingUser == user {
                                        ProgressView()
                                    } else if user == auth.activeUsername {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color.accentColor)
                                    } else {
                                        Image(systemName: "arrow.left.arrow.right.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(switchingUser != nil)
                        }
                    }
                }

                Section("界面与排版") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("全局字号缩放")
                            Spacer()
                            Text("\(Int(round(fontScale * 100)))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $fontScale, in: 0.85...1.30, step: 0.05)
                            .onChange(of: fontScale) { _, newValue in
                                AppFont.scale = newValue
                            }
                    }
                    LabeledContent("视觉外观", value: glassModeText)
                }

                Section {
                    Toggle("向对方显示消息已读状态", isOn: $sendReadReceipts)
                } header: {
                    Text("OA 消息隐私")
                } footer: {
                    Text("关闭后，你查看同事私信时不会向对方发送已读回执（对方显示未读），但你的本地红点与底栏角标仍会正常消除。")
                }

                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "shield.checkered")
                            .foregroundStyle(.green)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("只读写操作安全护栏已启用")
                                .font(.subheadline.weight(.semibold))
                            Text("任何调课送审、修改密码、成绩保存或教务申请提交默认转为本地校验预览，不会向学校服务器发送真实写入。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)

                    Button {
                        clearWebCache()
                    } label: {
                        Label("清理内置浏览器缓存", systemImage: "trash")
                    }
                } header: {
                    Text("安全与缓存")
                }

                if !statusMsg.isEmpty {
                    Section {
                        Text(statusMsg)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("关于应用") {
                    LabeledContent("应用名称", value: "阿克苏教务 iOS")
                    LabeledContent("版本", value: appVersionText)
                }
            }
            .navigationTitle("我的")
            .onAppear {
                savedUsers = Credentials.usernames
            }
            .confirmationDialog(
                "确认彻底退出当前账号？",
                isPresented: $confirmClearLogout,
                titleVisibility: .visible
            ) {
                Button("清除本机 Cookie 并退出", role: .destructive) {
                    auth.logout(keepCachedAccountCookies: false)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("清除后下次使用此账号需要重新通过登录页验证码校验。")
            }
        }
    }

    private func switchAccount(to user: String) {
        switchingUser = user
        statusMsg = "正在切换至 \(user)…"
        Task {
            let ok = await auth.switchAccount(to: user)
            switchingUser = nil
            statusMsg = ok ? "已切换至 \(user)" : "快捷会话已过期，请在登录页点击验证码登录"
        }
    }

    private func clearWebCache() {
        let store = WKWebsiteDataStore.default()
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records) {
                DispatchQueue.main.async {
                    statusMsg = "已清理 \(records.count) 项网页缓存记录"
                }
            }
        }
    }
}
