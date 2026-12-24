#if os(macOS)
import SwiftUI

/// macOS 原生 AI 助手聊天框：
/// - 接入 DeepSeek / OpenAI 兼容 API（自动调用 22 个只读工具）
/// - 直接集成内置钉钉 `dws` CLI 状态探测与一键终端登录
struct AIAssistantView: View {
    struct ChatBubble: Identifiable {
        let id = UUID()
        let isUser: Bool
        let text: String
        let toolCalls: [String]
        let meta: String
        let isError: Bool
        let createdAt = Date()
    }

    @State private var messages: [ChatBubble] = []
    @State private var inputText = ""
    @State private var isSending = false
    @State private var activeTask: Task<Void, Never>? = nil

    @State private var dwsInstalled = false
    @State private var dwsBundled = false
    @State private var dwsLoggedIn = false
    @State private var dwsVersion = ""
    @State private var dwsPath = ""
    @State private var checkingDWS = false
    @State private var showConfigSheet = false

    private let quickPrompts: [(icon: String, title: String, prompt: String)] = [
        ("calendar", "课表查询", "帮我查一下今天的课表和当前是第几教学周"),
        ("tray.full", "待办汇总", "汇总一下我现在的 OA 待办流程、未读邮件和学工待办"),
        ("megaphone", "最新公告", "看看教务、OA 和学工最近有什么新公告"),
        ("terminal", "钉钉状态", "检查本机内置钉钉 dws CLI 的安装、版本和登录状态"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            messageArea
            Divider()
            composerBar
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            await refreshDWSStatus()
        }
        .sheet(isPresented: $showConfigSheet) {
            AIAssistantConfigSheet(
                dwsInstalled: dwsInstalled,
                dwsBundled: dwsBundled,
                dwsLoggedIn: dwsLoggedIn,
                dwsVersion: dwsVersion,
                dwsPath: dwsPath,
                onRefreshDWS: { await refreshDWSStatus() }
            )
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(AppFont.f(16, .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 1) {
                Text("AI 助手")
                    .font(AppFont.f(14, .bold))
                Text("已挂载 22 个只读工具（教务 / OA / 学工 / 内置钉钉 dws）")
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // 内置钉钉 dws 状态胶囊
            Button {
                showConfigSheet = true
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(dwsLoggedIn ? Color.green : (dwsInstalled ? Color.orange : Color.secondary.opacity(0.5)))
                        .frame(width: 7, height: 7)
                    Text(dwsBadgeText)
                        .font(AppFont.f(10.5, .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("查看内置钉钉 dws 状态或发起登录")

            Button {
                activeTask?.cancel()
                messages.removeAll()
                isSending = false
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("清空对话")
            .disabled(messages.isEmpty && !isSending)

            Button {
                showConfigSheet = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("DeepSeek API 与钉钉 dws 设置")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var dwsBadgeText: String {
        if checkingDWS { return "dws 检测中…" }
        if !dwsInstalled { return "dws 未找到" }
        let prefix = dwsBundled ? "dws 已内置" : "dws 外部"
        return dwsLoggedIn ? "\(prefix) · 已登录" : "\(prefix) · 待登录"
    }

    private var messageArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if messages.isEmpty && !isSending {
                    emptyState
                        .frame(maxWidth: .infinity)
                        .padding(.top, 54)
                        .padding(.horizontal, 28)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(messages) { msg in
                            bubbleRow(msg)
                                .id(msg.id)
                        }
                        if isSending {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("DeepSeek 正在思考并调用只读工具…")
                                    .font(AppFont.f(12))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                            .id("thinking")
                        }
                    }
                    .padding(18)
                }
            }
            .onChange(of: messages.count) { _, _ in
                if let last = messages.last?.id {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .onChange(of: isSending) { _, sending in
                if sending {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("thinking", anchor: .bottom) }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.accentColor.opacity(0.8))

            VStack(spacing: 6) {
                Text("阿克苏教务 AI 助手")
                    .font(AppFont.f(19, .bold))
                Text("所有查询工具均强制只读（绝不擅自提交、审批或发送消息）。\n外部桌面 AI 客户端（如 Antigravity）可继续通过 `--mcp` 调用同一套 22 个工具。")
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if AIAssistantClient.loadAPIKey().isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill").foregroundStyle(.orange)
                    Text("尚未填写 DeepSeek API Key，请先配置后开始对话")
                        .font(AppFont.f(11.5))
                    Button("去配置") { showConfigSheet = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                ForEach(quickPrompts, id: \.title) { item in
                    Button {
                        inputText = item.prompt
                        sendCurrent()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.icon)
                                .font(AppFont.f(14, .semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28, height: 28)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(AppFont.f(12.5, .semibold))
                                    .foregroundStyle(.primary)
                                Text(item.prompt)
                                    .font(AppFont.f(10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 560)
        }
    }

    @ViewBuilder
    private func bubbleRow(_ msg: ChatBubble) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if msg.isUser {
                Spacer(minLength: 60)
                Text(msg.text)
                    .font(AppFont.f(13))
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if !msg.toolCalls.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(msg.toolCalls.enumerated()), id: \.offset) { _, tool in
                                    Label(tool, systemImage: "wrench.and.screwdriver")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                        }
                    }

                    Text(msg.text.isEmpty ? "（无内容）" : msg.text)
                        .font(AppFont.f(13))
                        .foregroundStyle(msg.isError ? Color.red : Color.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 10) {
                        if !msg.meta.isEmpty {
                            Text(msg.meta)
                                .font(AppFont.f(10))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Button {
                            PlatformPasteboard.copy(msg.text)
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(AppFont.f(10))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(14)
                .background(
                    (msg.isError ? Color.red.opacity(0.07) : Color.primary.opacity(0.04)),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke((msg.isError ? Color.red.opacity(0.25) : Color.primary.opacity(0.08)), lineWidth: 1)
                )
                Spacer(minLength: 40)
            }
        }
    }

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("输入问题（如：明天有什么课？汇总 OA 与学工待办）…", text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(AppFont.f(13))
                .lineLimit(1...6)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                .onSubmit {
                    if !isSending { sendCurrent() }
                }

            if isSending {
                Button {
                    activeTask?.cancel()
                    activeTask = nil
                    isSending = false
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
                .help("停止")
            } else {
                Button {
                    sendCurrent()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary.opacity(0.4) : Color.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
                .help("发送（Enter / ⌘Enter）")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func sendCurrent() {
        let prompt = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isSending else { return }
        inputText = ""

        // 构造简短历史上下文供 DeepSeek 多轮对话
        let priorHistory: [[String: Any]] = messages.suffix(8).compactMap { b in
            if b.isError { return nil }
            return ["role": b.isUser ? "user" : "assistant", "content": b.text]
        }

        messages.append(ChatBubble(isUser: true, text: prompt, toolCalls: [], meta: "", isError: false))
        isSending = true

        activeTask = Task {
            do {
                let resp = try await AIAssistantClient.ask(prompt: prompt, history: priorHistory)
                guard !Task.isCancelled else { return }
                let meta = resp.totalTokens > 0
                    ? "\(resp.model) · \(resp.totalTokens) tokens"
                    : resp.model
                messages.append(ChatBubble(
                    isUser: false,
                    text: resp.content,
                    toolCalls: resp.toolCallsUsed,
                    meta: meta,
                    isError: false
                ))
            } catch {
                guard !Task.isCancelled else { return }
                messages.append(ChatBubble(
                    isUser: false,
                    text: error.localizedDescription,
                    toolCalls: [],
                    meta: "DeepSeek API",
                    isError: true
                ))
            }
            isSending = false
            activeTask = nil
        }
    }

    private func refreshDWSStatus() async {
        checkingDWS = true
        let st = await DWSBridge.status()
        dwsInstalled = (st["installed"] as? Bool) ?? false
        dwsBundled = (st["bundled"] as? Bool) ?? false
        dwsLoggedIn = (st["loggedIn"] as? Bool) ?? false
        dwsVersion = (st["version"] as? String) ?? ""
        dwsPath = (st["path"] as? String) ?? ""
        checkingDWS = false
    }
}

private struct AIAssistantConfigSheet: View {
    @Environment(\.dismiss) private var dismiss
    let dwsInstalled: Bool
    let dwsBundled: Bool
    let dwsLoggedIn: Bool
    let dwsVersion: String
    let dwsPath: String
    let onRefreshDWS: () async -> Void

    @State private var baseURL = AIAssistantClient.baseURL
    @State private var model = AIAssistantClient.model
    @State private var apiKey = AIAssistantClient.loadAPIKey()
    @State private var testing = false
    @State private var statusMsg = ""
    @State private var refreshingDWS = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("AI 助手与内置钉钉 dws 设置")
                    .font(AppFont.f(15, .bold))
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            Form {
                Section("DeepSeek / OpenAI 兼容 API") {
                    LabeledContent("Base URL") {
                        TextField("", text: $baseURL, prompt: Text("https://api.deepseek.com"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.plain)
                            .frame(minWidth: 220)
                    }
                    LabeledContent("Model") {
                        TextField("", text: $model, prompt: Text("deepseek-chat"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.plain)
                            .frame(minWidth: 220)
                    }
                    LabeledContent("API Key") {
                        SecureField("", text: $apiKey, prompt: Text("sk-...（保存在 Keychain）"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.plain)
                            .frame(minWidth: 220)
                    }
                    HStack {
                        if !statusMsg.isEmpty {
                            Text(statusMsg)
                                .font(AppFont.f(11))
                                .foregroundStyle(statusMsg.contains("成功") || statusMsg.contains("已保存") ? Color.green : Color.red)
                        }
                        Spacer()
                        Button("保存") {
                            AIAssistantClient.baseURL = baseURL
                            AIAssistantClient.model = model
                            AIAssistantClient.saveAPIKey(apiKey)
                            statusMsg = "已保存到系统 Keychain"
                        }
                        .buttonStyle(.bordered)
                        Button(testing ? "测试中…" : "测试连通") {
                            testing = true
                            statusMsg = ""
                            let cfg = AIAssistantClient.Config(baseURL: baseURL, model: model, apiKey: apiKey)
                            Task {
                                do {
                                    let reply = try await AIAssistantClient.testConnection(config: cfg)
                                    statusMsg = "连接成功：\(reply)"
                                } catch {
                                    statusMsg = "连接失败：\(error.localizedDescription)"
                                }
                                testing = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(testing)
                    }
                }

                Section("内置钉钉 dws CLI") {
                    LabeledContent("安装状态", value: dwsInstalled ? (dwsBundled ? "已内置于应用包" : "外部已安装") : "未找到")
                    if !dwsVersion.isEmpty {
                        LabeledContent("版本", value: dwsVersion)
                    }
                    if !dwsPath.isEmpty {
                        LabeledContent("路径") {
                            Text(dwsPath)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    }
                    LabeledContent("登录授权", value: dwsLoggedIn ? "已登录" : "未登录 / 待学校管理员授权")
                    HStack {
                        Spacer()
                        Button(refreshingDWS ? "刷新中…" : "刷新状态") {
                            refreshingDWS = true
                            Task {
                                await onRefreshDWS()
                                refreshingDWS = false
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(refreshingDWS)

                        Button("在终端登录 dws") {
                            DWSBridge.openLoginInTerminal()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!dwsInstalled)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 520, height: 430)
    }
}
#endif
