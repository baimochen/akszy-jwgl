#if os(macOS)
import SwiftUI

/// macOS 原生 AI 助手聊天框：
/// - 接入 DeepSeek / OpenAI 兼容 API（自动调用 22 个只读工具）
/// - 多会话历史记录持久化（切换侧栏不丢记录）
/// - 直接集成内置钉钉 `dws` CLI 状态探测与一键终端登录
struct AIAssistantView: View {
    @ObservedObject var store: AIAssistantStore
    @ObservedObject private var liveStream = AIAssistantClient.liveState
    @State private var inputText = ""
    @State private var showHistory = true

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
        HStack(spacing: 0) {
            if showHistory {
                historySidebar
                    .frame(width: 214)
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 0.5)
            }

            VStack(spacing: 0) {
                topBar
                Divider()
                messageArea
                Divider()
                composerBar
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            store.refreshAPIKeyState()
            await refreshDWSStatus()
        }
        .sheet(isPresented: $showConfigSheet, onDismiss: {
            store.refreshAPIKeyState()
        }) {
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

    private var historySidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("会话记录")
                    .font(AppFont.f(12.5, .bold))
                Spacer()
                Button {
                    store.createNewSession()
                } label: {
                    Image(systemName: "plus.bubble")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .help("新建对话")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            if store.sessions.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("暂无历史对话")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(store.sessions) { s in
                            let selected = store.activeSessionId == s.id
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.title)
                                        .font(AppFont.f(12, selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? Color.white : Color.primary)
                                        .lineLimit(1)
                                    Text("\(s.messages.count) 条 · \(shortSessionTime(s.updatedAt))")
                                        .font(AppFont.f(9.5))
                                        .foregroundStyle(selected ? Color.white.opacity(0.8) : Color.secondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                selected ? Color.accentColor : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.selectSession(s.id)
                            }
                            .contextMenu {
                                Button("删除此对话", role: .destructive) {
                                    store.deleteSession(s.id)
                                }
                            }
                        }
                    }
                    .padding(6)
                }
            }
        }
        .background(Color.primary.opacity(0.02))
    }

    private static let toolCount = MCPServer.openAIToolDefinitions().count
    private static let sameDayTimeFmt: DateFormatter = {
        let df = DateFormatter(); df.dateFormat = "HH:mm"; return df
    }()
    private static let otherDayTimeFmt: DateFormatter = {
        let df = DateFormatter(); df.dateFormat = "M/d HH:mm"; return df
    }()

    private func shortSessionTime(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? Self.sameDayTimeFmt.string(from: date) : Self.otherDayTimeFmt.string(from: date)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) { showHistory.toggle() }
            } label: {
                Image(systemName: "sidebar.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("显示 / 隐藏会话记录")

            Image(systemName: "sparkles")
                .font(AppFont.f(15, .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 26, height: 26)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 1) {
                Text(store.activeSession?.title ?? "AI 助手")
                    .font(AppFont.f(13.5, .bold))
                    .lineLimit(1)
                Text("已挂载 \(Self.toolCount) 个只读工具（教务 / OA / 学工 / 内置钉钉 dws）")
                    .font(AppFont.f(10))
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
                store.createNewSession()
            } label: {
                Image(systemName: "square.and.pencil")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("新建对话")

            Button {
                store.clearCurrentSession()
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("清空当前对话")
            .disabled(store.currentMessages.isEmpty && !store.isSending)

            Button {
                showConfigSheet = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("DeepSeek API 与钉钉 dws 设置")
        }
        .padding(.horizontal, 14)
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
                if store.currentMessages.isEmpty && !store.isSending {
                    emptyState
                        .frame(maxWidth: .infinity)
                        .padding(.top, 54)
                        .padding(.horizontal, 28)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(store.currentMessages) { msg in
                            bubbleRow(msg)
                                .id(msg.id)
                        }
                        if store.isSending {
                            streamingAssistantRow
                                .id("thinking")
                        }
                    }
                    .padding(18)
                }
            }
            .onChange(of: store.currentMessages.count) { _, _ in
                if let last = store.currentMessages.last?.id {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .onChange(of: store.activeSessionId) { _, _ in
                if let last = store.currentMessages.last?.id {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
            .onChange(of: store.isSending) { _, sending in
                if sending {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("thinking", anchor: .bottom) }
                }
            }
            .onChange(of: liveStream.activeText.count) { _, count in
                if store.isSending && count > 0 {
                    proxy.scrollTo("thinking", anchor: .bottom)
                }
            }
            .onChange(of: liveStream.activeTool) { _, tool in
                if store.isSending && !tool.isEmpty {
                    proxy.scrollTo("thinking", anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private var streamingAssistantRow: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                if !liveStream.activeToolsUsed.isEmpty || !liveStream.activeTool.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(liveStream.activeToolsUsed.enumerated()), id: \.offset) { idx, tool in
                                if idx == liveStream.activeToolsUsed.count - 1 && tool == liveStream.activeTool {
                                    HStack(spacing: 5) {
                                        ProgressView().controlSize(.mini)
                                        Text("正在调用：\(tool)…")
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    }
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                                    .overlay(Capsule().stroke(Color.accentColor.opacity(0.28), lineWidth: 0.7))
                                } else {
                                    Label(tool, systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                            if !liveStream.activeTool.isEmpty && !liveStream.activeToolsUsed.contains(liveStream.activeTool) {
                                HStack(spacing: 5) {
                                    ProgressView().controlSize(.mini)
                                    Text("正在调用：\(liveStream.activeTool)…")
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                }
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                .overlay(Capsule().stroke(Color.accentColor.opacity(0.28), lineWidth: 0.7))
                            }
                        }
                    }
                }

                if !liveStream.activeText.isEmpty {
                    MarkdownMessageView(text: liveStream.activeText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(liveStream.activeTool.isEmpty ? "正在流式输出…" : "正在调用：\(liveStream.activeTool)…")
                            .font(AppFont.f(10))
                            .foregroundStyle(.tertiary)
                    }
                } else if !liveStream.activeReasoning.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("正在思考…")
                                .font(AppFont.f(11, .medium))
                                .foregroundStyle(.secondary)
                        }
                        Text(String(liveStream.activeReasoning.suffix(260)))
                            .font(AppFont.f(11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(4)
                    }
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(liveStream.activeTool.isEmpty ? "DeepSeek 正在思考并调用只读工具…" : "正在调用：\(liveStream.activeTool)…")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .padding(14)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.accentColor.opacity(0.18), lineWidth: 1)
            )
            Spacer(minLength: 40)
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
                Text("所有查询工具均强制只读（绝不擅自提交、审批或发送消息）。\n对话自动保存于本机；外部桌面 AI 客户端可继续通过 `--mcp` 调用。")
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if !store.hasAPIKey {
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
    private func bubbleRow(_ msg: AIAssistantStore.ChatBubble) -> some View {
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

                    if msg.isError {
                        Text(msg.text.isEmpty ? "（无内容）" : msg.text)
                            .font(AppFont.f(13))
                            .foregroundStyle(Color.red)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        MarkdownMessageView(text: msg.text.isEmpty ? "（无内容）" : msg.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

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
                    if !store.isSending { sendCurrent() }
                }

            if store.isSending {
                Button {
                    store.cancelSending()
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
        guard !prompt.isEmpty, !store.isSending else { return }
        inputText = ""
        store.send(prompt)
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

// MARK: - 原生 Markdown 消息渲染器（支持 GFM 表格、标题、列表、引用、代码块、行内粗体/代码/链接）

private enum MDBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case bullet(id: Int, text: String)
    case ordered(id: Int, marker: String, text: String)
    case quote(id: Int, text: String)
    case divider(id: Int)
    case code(id: Int, language: String, content: String)
    case table(id: Int, headers: [String], alignments: [HorizontalAlignment], rows: [[String]])

    var id: Int {
        switch self {
        case .heading(let id, _, _),
             .paragraph(let id, _),
             .bullet(let id, _),
             .ordered(let id, _, _),
             .quote(let id, _),
             .divider(let id),
             .code(let id, _, _),
             .table(let id, _, _, _):
            return id
        }
    }
}

private enum MarkdownParser {
    static func parse(_ source: String) -> [MDBlock] {
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [MDBlock] = []
        var nextId = 0
        var i = 0

        func bump() -> Int {
            defer { nextId += 1 }
            return nextId
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1) 代码块 ```lang
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.code(id: bump(), language: lang, content: codeLines.joined(separator: "\n")))
                continue
            }

            // 2) GFM 表格：当前行含 | 且下一行是分隔行（如 |---|---|）
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                let headers = splitTableRow(trimmed)
                let aligns = parseAlignments(lines[i + 1], count: headers.count)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") { break }
                    var cells = splitTableRow(rowTrimmed)
                    while cells.count < headers.count { cells.append("") }
                    if cells.count > headers.count { cells = Array(cells.prefix(headers.count)) }
                    rows.append(cells)
                    i += 1
                }
                blocks.append(.table(id: bump(), headers: headers, alignments: aligns, rows: rows))
                continue
            }

            // 3) 分割线 --- / *** / ___
            let noSpace = trimmed.replacingOccurrences(of: " ", with: "")
            if noSpace.count >= 3 && (noSpace.allSatisfy({ $0 == "-" }) || noSpace.allSatisfy({ $0 == "*" }) || noSpace.allSatisfy({ $0 == "_" })) {
                blocks.append(.divider(id: bump()))
                i += 1
                continue
            }

            // 4) 标题 # .. ####
            if let (level, title) = parseHeading(trimmed) {
                blocks.append(.heading(id: bump(), level: level, text: title))
                i += 1
                continue
            }

            // 5) 引用 > ...
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let qt = lines[i].trimmingCharacters(in: .whitespaces)
                    if qt.hasPrefix(">") {
                        var content = String(qt.dropFirst())
                        if content.hasPrefix(" ") { content.removeFirst() }
                        quoteLines.append(content)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.quote(id: bump(), text: quoteLines.joined(separator: "\n")))
                continue
            }

            // 6) 无序列表 - / * / •
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                let text = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                blocks.append(.bullet(id: bump(), text: text))
                i += 1
                continue
            }

            // 7) 有序列表 1. ...
            if let (marker, text) = parseOrderedList(trimmed) {
                blocks.append(.ordered(id: bump(), marker: marker, text: text))
                i += 1
                continue
            }

            // 8) 普通段落（合并相邻非结构行）
            var paraLines: [String] = [trimmed]
            i += 1
            while i < lines.count {
                let nt = lines[i].trimmingCharacters(in: .whitespaces)
                if nt.isEmpty
                    || nt.hasPrefix("```")
                    || nt.hasPrefix("#")
                    || nt.hasPrefix(">")
                    || nt.hasPrefix("- ")
                    || nt.hasPrefix("* ")
                    || nt.hasPrefix("• ")
                    || parseOrderedList(nt) != nil
                    || (nt.contains("|") && i + 1 < lines.count && isTableSeparator(lines[i + 1])) {
                    break
                }
                paraLines.append(nt)
                i += 1
            }
            blocks.append(.paragraph(id: bump(), text: paraLines.joined(separator: "\n")))
        }

        return blocks
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") || trimmed.contains("-") else { return false }
        let parts = splitTableRow(trimmed)
        guard !parts.isEmpty else { return false }
        return parts.allSatisfy { cell in
            let s = cell.trimmingCharacters(in: .whitespaces)
            guard s.count >= 2 else { return false }
            let core = s.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            return !core.isEmpty && core.allSatisfy({ $0 == "-" })
        }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") && !s.hasSuffix("\\|") { s.removeLast() }
        var cells: [String] = []
        var current = ""
        var escaping = false
        for ch in s {
            if escaping {
                current.append(ch)
                escaping = false
            } else if ch == "\\" {
                escaping = true
            } else if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseAlignments(_ sepLine: String, count: Int) -> [HorizontalAlignment] {
        let parts = splitTableRow(sepLine)
        return (0..<count).map { idx in
            guard idx < parts.count else { return .leading }
            let s = parts[idx].trimmingCharacters(in: .whitespaces)
            let left = s.hasPrefix(":")
            let right = s.hasSuffix(":")
            if left && right { return .center }
            if right { return .trailing }
            return .leading
        }
    }

    private static func parseHeading(_ line: String) -> (Int, String)? {
        var count = 0
        for ch in line {
            if ch == "#" { count += 1 } else { break }
        }
        guard (1...6).contains(count) else { return nil }
        let rest = line.dropFirst(count)
        guard rest.first == " " else { return nil }
        return (count, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func parseOrderedList(_ line: String) -> (String, String)? {
        let parts = line.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              parts[0].allSatisfy({ $0.isNumber }),
              parts[1].hasPrefix(" ") else {
            return nil
        }
        return ("\(parts[0]).", parts[1].trimmingCharacters(in: .whitespaces))
    }
}

private struct MarkdownMessageView: View {
    let text: String

    private var blocks: [MDBlock] {
        MarkdownParser.parse(text)
    }

    private func inlineAttributed(_ raw: String) -> AttributedString {
        if let attr = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return attr
        }
        return AttributedString(raw)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let content):
                    let size: CGFloat = level == 1 ? 16.5 : (level == 2 ? 15 : 13.5)
                    Text(inlineAttributed(content))
                        .font(AppFont.f(size, .bold))
                        .textSelection(.enabled)
                        .padding(.top, 2)

                case .paragraph(_, let content):
                    Text(inlineAttributed(content))
                        .font(AppFont.f(13))
                        .lineSpacing(3)
                        .textSelection(.enabled)

                case .bullet(_, let content):
                    HStack(alignment: .top, spacing: 7) {
                        Text("•")
                            .font(AppFont.f(13, .bold))
                            .foregroundStyle(.secondary)
                        Text(inlineAttributed(content))
                            .font(AppFont.f(13))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, 4)

                case .ordered(_, let marker, let content):
                    HStack(alignment: .top, spacing: 6) {
                        Text(marker)
                            .font(AppFont.f(13, .semibold))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 18, alignment: .trailing)
                        Text(inlineAttributed(content))
                            .font(AppFont.f(13))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                case .quote(_, let content):
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.accentColor.opacity(0.6))
                            .frame(width: 3)
                        Text(inlineAttributed(content))
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                case .divider:
                    Rectangle()
                        .fill(Color.primary.opacity(0.1))
                        .frame(height: 0.5)
                        .padding(.vertical, 2)

                case .code(_, let lang, let code):
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(lang.isEmpty ? "code" : lang)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("复制代码") {
                                PlatformPasteboard.copy(code)
                            }
                            .font(AppFont.f(10))
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06))

                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(code)
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(10)
                        }
                    }
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.1), lineWidth: 0.7))

                case .table(_, let headers, let alignments, let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                            GridRow {
                                ForEach(Array(headers.enumerated()), id: \.offset) { col, h in
                                    let align = col < alignments.count ? alignments[col] : .leading
                                    HStack(spacing: 0) {
                                        if align == .center || align == .trailing { Spacer(minLength: 0) }
                                        Text(inlineAttributed(h))
                                            .font(AppFont.f(12, .semibold))
                                            .textSelection(.enabled)
                                        if align == .center || align == .leading { Spacer(minLength: 0) }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .frame(minWidth: 76, alignment: Alignment(horizontal: align, vertical: .center))
                                    .background(Color.primary.opacity(0.065))
                                    .overlay(alignment: .trailing) {
                                        if col < headers.count - 1 {
                                            Rectangle()
                                                .fill(Color.primary.opacity(0.09))
                                                .frame(width: 0.5)
                                        }
                                    }
                                }
                            }

                            ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, cells in
                                Rectangle()
                                    .fill(Color.primary.opacity(0.1))
                                    .frame(height: 0.5)

                                GridRow {
                                    ForEach(Array(cells.enumerated()), id: \.offset) { col, cell in
                                        let align = col < alignments.count ? alignments[col] : .leading
                                        HStack(spacing: 0) {
                                            if align == .center || align == .trailing { Spacer(minLength: 0) }
                                            Text(inlineAttributed(cell))
                                                .font(AppFont.f(12))
                                                .textSelection(.enabled)
                                            if align == .center || align == .leading { Spacer(minLength: 0) }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6.5)
                                        .frame(minWidth: 76, alignment: Alignment(horizontal: align, vertical: .center))
                                        .background(rowIdx % 2 == 1 ? Color.primary.opacity(0.022) : Color.clear)
                                        .overlay(alignment: .trailing) {
                                            if col < cells.count - 1 {
                                                Rectangle()
                                                    .fill(Color.primary.opacity(0.08))
                                                    .frame(width: 0.5)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
                        )
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}
#endif
