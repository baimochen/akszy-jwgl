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
    #if os(macOS)
    @State private var deepseekBaseURL = AIAssistantClient.baseURL
    @State private var deepseekModel = AIAssistantClient.model
    @State private var deepseekAPIKey = AIAssistantClient.loadAPIKey()
    @State private var aiStatusMsg = ""
    @State private var aiTesting = false
    @State private var dwsStatusText = ""
    @State private var dwsChecking = false
    #endif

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
                                Text("MCP 接口（只读 stdio · 22 个工具）").font(AppFont.f(12, .semibold))
                                Spacer()
                                Button(mcpCopied ? "已复制配置" : "复制 MCP 配置 JSON") {
                                    PlatformPasteboard.copy(mcpConfigJSON)
                                    mcpCopied = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            Text("支持 `--mcp`（教务 9 + OA 6 + 学工 4 + 钉钉 dws 3，全部严格只读）与 `--ai \"问题\"`（DeepSeek + 自动调用只读工具）。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                            Text(mcpConfigJSON)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("钉钉 dws CLI 状态").font(AppFont.f(12, .semibold))
                                Spacer()
                                Button(dwsChecking ? "检测中…" : "检测本机 dws") {
                                    dwsChecking = true
                                    dwsStatusText = ""
                                    Task {
                                        let st = await DWSBridge.status()
                                        let installed = (st["installed"] as? Bool) ?? false
                                        if !installed {
                                            dwsStatusText = "未检测到 dws（可选安装：github.com/DingTalk-Real-AI/dingtalk-workspace-cli）"
                                        } else {
                                            let ver = (st["version"] as? String) ?? ""
                                            let logged = (st["loggedIn"] as? Bool) ?? false
                                            let path = (st["path"] as? String) ?? ""
                                            dwsStatusText = "已安装：\(path) \(ver) · \(logged ? "已登录" : "未登录/待管理员授权")"
                                        }
                                        dwsChecking = false
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(dwsChecking)
                            }
                            Text("通过只读白名单调用本机钉钉 `dws` CLI（拦截所有写/发送/审批/删除命令）。企业数据需学校钉钉管理员开启 DWS CLI 权限。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                            if !dwsStatusText.isEmpty {
                                Text(dwsStatusText)
                                    .font(AppFont.f(10.5))
                                    .foregroundStyle(dwsStatusText.contains("已登录") ? Color.green : Color.secondary)
                                    .textSelection(.enabled)
                            }
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("DeepSeek / OpenAI 兼容 API").font(AppFont.f(12, .semibold))
                                Spacer()
                                Button("保存配置") {
                                    AIAssistantClient.baseURL = deepseekBaseURL
                                    AIAssistantClient.model = deepseekModel
                                    AIAssistantClient.saveAPIKey(deepseekAPIKey)
                                    aiStatusMsg = "已保存（API Key 存于系统 Keychain）"
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button(aiTesting ? "测试中…" : "测试连通") {
                                    aiTesting = true
                                    aiStatusMsg = ""
                                    let cfg = AIAssistantClient.Config(
                                        baseURL: deepseekBaseURL,
                                        model: deepseekModel,
                                        apiKey: deepseekAPIKey
                                    )
                                    Task {
                                        do {
                                            let reply = try await AIAssistantClient.testConnection(config: cfg)
                                            aiStatusMsg = "连接成功：\(reply)"
                                        } catch {
                                            aiStatusMsg = "连接失败：\(error.localizedDescription)"
                                        }
                                        aiTesting = false
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(aiTesting)
                            }
                            HStack(spacing: 8) {
                                Text("Base URL").font(AppFont.f(11)).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                                TextField("https://api.deepseek.com", text: $deepseekBaseURL)
                                    .textFieldStyle(.roundedBorder)
                                    .font(AppFont.f(11))
                            }
                            HStack(spacing: 8) {
                                Text("Model").font(AppFont.f(11)).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                                TextField("deepseek-chat", text: $deepseekModel)
                                    .textFieldStyle(.roundedBorder)
                                    .font(AppFont.f(11))
                            }
                            HStack(spacing: 8) {
                                Text("API Key").font(AppFont.f(11)).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
                                SecureField("sk-...（留空则清除 Keychain）", text: $deepseekAPIKey)
                                    .textFieldStyle(.roundedBorder)
                                    .font(AppFont.f(11))
                            }
                            Text("保存后即可在终端运行 `AkszyJW --ai \"明天有什么课，OA 有什么待办？\"`，自动通过只读 Function Calling 调用上述 22 个工具。")
                                .font(AppFont.f(10)).foregroundStyle(.secondary)
                            if !aiStatusMsg.isEmpty {
                                Text(aiStatusMsg)
                                    .font(AppFont.f(10.5))
                                    .foregroundStyle(aiStatusMsg.contains("成功") || aiStatusMsg.contains("已保存") ? Color.green : Color.red)
                                    .textSelection(.enabled)
                            }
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
