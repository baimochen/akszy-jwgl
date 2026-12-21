import SwiftUI
import WebKit

/// iOS 原生「我的」主页：聚焦个人名片、账号与切换、以及独立「设置」二级入口
struct IOSSettingsView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var oaStore: OAStore

    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            List {
                // 个人名片与工作状态 / 编辑资料
                Section {
                    OAProfileSummaryCard(store: oaStore, chat: oaStore.chat)
                        .padding(.vertical, 4)
                }

                // 账号与安全管理入口
                Section {
                    NavigationLink {
                        IOSAccountManagementView()
                    } label: {
                        HStack(spacing: 12) {
                            menuIcon("person.crop.circle.badge.checkmark", color: .blue)
                            Text("账号与切换")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(auth.activeUsername.isEmpty ? "已登录" : auth.activeUsername)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 2)
                    }
                }

                // 独立「设置」二级页面入口（字体/外观、消息隐私、安全护栏、缓存、关于全部收纳于此）
                Section {
                    NavigationLink {
                        IOSAppSettingsSubView()
                    } label: {
                        HStack(spacing: 12) {
                            menuIcon("gearshape.fill", color: .gray)
                            Text("设置")
                                .foregroundStyle(.primary)
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmLogout = true
                    } label: {
                        HStack {
                            Spacer()
                            Text("退出登录")
                                .font(.body.weight(.medium))
                            Spacer()
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .confirmationDialog(
                "退出当前登录",
                isPresented: $confirmLogout,
                titleVisibility: .visible
            ) {
                Button("切换账号（保留本机登录缓存）") {
                    auth.logout(keepCachedAccountCookies: true)
                }
                Button("彻底退出并清除本机 Cookie", role: .destructive) {
                    auth.logout(keepCachedAccountCookies: false)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("保留登录缓存后下次可一键切回；彻底清除后需重新通过验证码登录。")
            }
        }
    }

    private func menuIcon(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// 二级页：账号与多账号切换
private struct IOSAccountManagementView: View {
    @EnvironmentObject var auth: Auth

    @State private var savedUsers: [String] = []
    @State private var switchingUser: String?
    @State private var statusMsg = ""
    @State private var confirmClearLogout = false

    var body: some View {
        Form {
            Section("当前登录") {
                LabeledContent("登录身份", value: auth.activeUsername.isEmpty ? "已登录教务会话" : auth.activeUsername)
                LabeledContent("认证通道", value: "CAS + 教务 + OA + 智慧学工")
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

            if !statusMsg.isEmpty {
                Section {
                    Text(statusMsg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("账号操作") {
                Button {
                    auth.logout(keepCachedAccountCookies: true)
                } label: {
                    Label("添加 / 切换其他账号（保留缓存）", systemImage: "person.2.badge.gearshape")
                }

                Button(role: .destructive) {
                    confirmClearLogout = true
                } label: {
                    Label("彻底退出并清除登录态", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
        .navigationTitle("账号与切换")
        .navigationBarTitleDisplayMode(.inline)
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

    private func switchAccount(to user: String) {
        switchingUser = user
        statusMsg = "正在切换至 \(user)…"
        Task {
            let ok = await auth.switchAccount(to: user)
            switchingUser = nil
            statusMsg = ok ? "已切换至 \(user)" : "快捷会话已过期，请在登录页点击验证码登录"
        }
    }
}

/// 二级页：全部应用设置（显示排版、消息隐私、安全护栏、缓存清理、关于与版本）
private struct IOSAppSettingsSubView: View {
    @AppStorage("fontScale") private var fontScale: Double = 1.0
    @AppStorage("oa_send_read_receipts") private var sendReadReceipts = true
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared

    @State private var cacheMsg = ""

    private var appVersionText: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.5.18"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "27"
        return "\(ver) (\(build))"
    }

    private var glassModeText: String {
        if #available(iOS 26.0, *) {
            return "iOS 26 原生液态玻璃（Liquid Glass）"
        }
        return "系统自适应毛玻璃材质"
    }

    var body: some View {
        Form {
            Section("显示与排版") {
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
                Text("消息隐私")
            } footer: {
                Text("关闭后，你查看同事私信时不会向对方发送已读回执（对方显示未读），但你的本地红点与底栏角标仍会正常消除。")
            }

            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: safetyUnlock.isUnlocked ? "lock.open.fill" : "shield.checkered")
                        .foregroundStyle(safetyUnlock.isUnlocked ? .orange : .green)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(safetyUnlock.isUnlocked ? "写操作保护已临时解锁" : "只读写操作安全护栏已启用")
                            .font(.subheadline.weight(.semibold))
                        Text(safetyUnlock.isUnlocked
                             ? "当前已通过隐藏口令解锁受保护的写接口；在工作台再次连续点击 5 次即可重新锁定。"
                             : "任何调课送审、修改密码、成绩保存或教务申请提交默认转为本地校验预览，不会向学校服务器发送真实写入。")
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

                if !cacheMsg.isEmpty {
                    Text(cacheMsg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("安全与存储")
            }

            Section("关于应用") {
                LabeledContent("应用名称", value: "阿克苏教务 iOS")
                LabeledContent("版本", value: appVersionText)
                AppUpdateCheckRow()
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clearWebCache() {
        let store = WKWebsiteDataStore.default()
        var types = WKWebsiteDataStore.allWebsiteDataTypes()
        types.remove(WKWebsiteDataTypeCookies)
        store.fetchDataRecords(ofTypes: types) { records in
            store.removeData(ofTypes: types, for: records) {
                DispatchQueue.main.async {
                    cacheMsg = "已清理 \(records.count) 项网页缓存（已保留登录 Cookie）"
                }
            }
        }
    }
}
