import SwiftUI

struct SettingsView: View {
    private enum SectionTab: String, CaseIterable, Identifiable {
        case profile = "个人资料"
        case general = "通用设置"
        case account = "账号与接口"
        var id: String { rawValue }
    }

    @Binding var fontScale: Double
    @ObservedObject var oaStore: OAStore
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var auth: Auth
    @AppStorage("oa_send_read_receipts") private var sendReadReceipts = true
    @State private var selectedTab: SectionTab = .profile
    @State private var switchingTo: String?
    @State private var mcpCopied = false

    private var mcpBinaryPath: String {
        Bundle.main.executablePath
            ?? "/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW"
    }

    private var mcpConfigJSON: String {
        """
        {
          "mcpServers": {
            "akszy-jwgl": {
              "command": "\(mcpBinaryPath)",
              "args": ["--mcp"]
            }
          }
        }
        """
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("我的与设置").font(AppFont.f(18, .bold))
                Spacer()
                Picker("", selection: $selectedTab) {
                    ForEach(SectionTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .profile:
                        OAProfileSummaryCard(store: oaStore, chat: oaStore.chat)
                            .padding(14)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                            )

                    case .general:
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("字体大小").font(AppFont.f(12, .semibold))
                                Spacer()
                                Text(String(format: "%.0f%%", fontScale * 100))
                                    .font(AppFont.f(12, .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 10) {
                                Text("A").font(AppFont.f(10))
                                Slider(value: $fontScale, in: 0.85...1.35, step: 0.05)
                                Text("A").font(AppFont.f(16))
                            }
                            Text("调完立即生效，所有页面（含表格、课表）都会跟着变。")
                                .font(AppFont.f(10)).foregroundStyle(.tertiary)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Text("外观").font(AppFont.f(12, .semibold))
                            Text("跟随系统：系统切到深色就是一个深色界面（毛玻璃材质自动适配）。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("向对方显示消息已读状态", isOn: $sendReadReceipts)
                                .font(AppFont.f(12, .semibold))
                            Text("开启后，点开同事私信会向对方回传已读状态；关闭后对方始终看到「未读」，但不影响本地和角标消红点。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Text("版本与更新").font(AppFont.f(12, .semibold))
                            AppUpdateCheckRow()
                        }

                    case .account:
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("账号与切换").font(AppFont.f(12, .semibold))
                                Spacer()
                                if !auth.activeUsername.isEmpty {
                                    Text("当前：\(auth.activeUsername)")
                                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                                }
                            }

                            if !Credentials.usernames.isEmpty {
                                VStack(spacing: 6) {
                                    ForEach(Credentials.usernames, id: \.self) { user in
                                        HStack(spacing: 8) {
                                            Image(systemName: user == auth.activeUsername ? "checkmark.circle.fill" : "person.circle")
                                                .foregroundStyle(user == auth.activeUsername ? Color.accentColor : .secondary)
                                            Text(user).font(AppFont.f(12))
                                            if auth.hasCachedCookies(for: user) {
                                                Text("有缓存会话")
                                                    .font(AppFont.f(9))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                            }
                                            Spacer()
                                            if user != auth.activeUsername {
                                                Button(switchingTo == user ? "切换中…" : "切换") {
                                                    Task {
                                                        switchingTo = user
                                                        _ = await auth.switchAccount(to: user)
                                                        switchingTo = nil
                                                        dismiss()
                                                    }
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.small)
                                                .disabled(switchingTo != nil)
                                            }
                                        }
                                    }
                                }
                            }

                            HStack(spacing: 8) {
                                button("添加/切换其他账号") {
                                    auth.logout(keepCachedAccountCookies: true)
                                    dismiss()
                                }
                                button("退出当前登录") {
                                    auth.logout(keepCachedAccountCookies: false)
                                    dismiss()
                                }
                            }
                        }

                        #if os(macOS)
                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("MCP 接口（已预留 · 只读 stdio）").font(AppFont.f(12, .semibold))
                                Spacer()
                                Button(mcpCopied ? "已复制配置" : "复制 MCP 配置 JSON") {
                                    PlatformPasteboard.copy(mcpConfigJSON)
                                    mcpCopied = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            Text("二进制支持 `--mcp` 参数以 JSON-RPC 2.0 stdio 模式运行，与桌面端共用登录态（只读工具：课表、周历、查课表、考勤、调课记录、登分册名单、公告、个人信息）。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                            Text(mcpConfigJSON)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }
                        #endif
                    }
                }
            }

            HStack {
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .desktopSheetFrame(width: 510, height: 480)
        .background(.regularMaterial)
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(AppFont.f(12)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}
