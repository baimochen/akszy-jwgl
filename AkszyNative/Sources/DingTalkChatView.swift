#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DingTalkChatView: View {
    @ObservedObject var store: DingTalkChatStore
    @State private var searchText = ""
    @State private var filter: ListFilter = .all
    @State private var composerText = ""
    @State private var showNewDMSheet = false
    @State private var showReadStatusSheet: DWSBridge.Chat.ReadStatusSummary? = nil

    enum ListFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case unread = "未读"
        case direct = "单聊"
        case group = "群聊"
        var id: String { rawValue }
    }

    private var filteredConversations: [DWSBridge.Chat.Conversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.conversations.filter { c in
            switch filter {
            case .all: break
            case .unread: if !c.isUnread { return false }
            case .direct: if c.isGroup { return false }
            case .group: if !c.isGroup { return false }
            }
            if !q.isEmpty {
                return c.name.lowercased().contains(q)
            }
            return true
        }
    }

    var body: some View {
        Group {
            if store.statusChecked && (!store.dwsInstalled || !store.loggedIn) {
                unauthenticatedView
            } else {
                HSplitView {
                    leftPane
                        .frame(minWidth: 245, idealWidth: 280, maxWidth: 340)
                    rightPane
                        .frame(minWidth: 420)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            await store.loadIfNeeded()
            store.startPolling()
        }
        .onDisappear {
            store.stopPolling()
        }
        .sheet(item: $showReadStatusSheet) { info in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("消息已读状态")
                        .font(AppFont.f(15, .bold))
                    Spacer()
                    Button("关闭") { showReadStatusSheet = nil }
                }
                Divider()
                HStack(spacing: 16) {
                    Label("已读 \(info.readCount)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Label("未读 \(info.unreadCount)", systemImage: "clock")
                        .foregroundStyle(.orange)
                }
                .font(AppFont.f(12.5, .semibold))
                if !info.readUsers.isEmpty {
                    Text("已读：\(info.readUsers.joined(separator: "、"))")
                        .font(AppFont.f(12))
                        .textSelection(.enabled)
                }
                if !info.unreadUsers.isEmpty {
                    Text("未读：\(info.unreadUsers.joined(separator: "、"))")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if info.readUsers.isEmpty && info.unreadUsers.isEmpty && !info.rawText.isEmpty {
                    ScrollView {
                        Text(info.rawText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 180)
                }
            }
            .padding(18)
            .frame(width: 400)
        }
        .onChange(of: store.readStatusDialog?.messageId) { _, _ in
            if let d = store.readStatusDialog {
                showReadStatusSheet = d
                store.readStatusDialog = nil
            }
        }
        .sheet(isPresented: $showNewDMSheet) {
            DingTalkNewDMSheet(store: store)
        }
    }

    // MARK: - 未登录引导
    private var unauthenticatedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                .font(.system(size: 40))
                .foregroundStyle(.blue)
            Text(store.dwsInstalled ? "钉钉尚未登录授权" : "未找到内置钉钉 dws CLI")
                .font(AppFont.f(18, .bold))
            Text("钉钉聊天复用应用内置的官方 dws CLI，只需在终端授权登录一次即可收发消息。")
                .font(AppFont.f(12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack(spacing: 10) {
                Button("刷新状态") {
                    Task { await store.refreshAll() }
                }
                .buttonStyle(.bordered)
                if store.dwsInstalled {
                    Button("在终端登录钉钉 dws") {
                        DWSBridge.openLoginInTerminal()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 左侧会话栏
    private var leftPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("钉钉消息")
                    .font(AppFont.f(14, .bold))
                if store.unreadCount > 0 {
                    Text("\(store.unreadCount)")
                        .font(AppFont.f(10, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.red, in: Capsule())
                }
                Spacer()
                Button {
                    showNewDMSheet = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.plain)
                .help("发起单聊")

                Button {
                    Task { await store.refreshAll() }
                } label: {
                    if store.loadingList {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.plain)
                .help("刷新会话")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                TextField("搜索会话 / 群聊", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(AppFont.f(12))
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Picker("", selection: $filter) {
                ForEach(ListFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            Divider()

            if filteredConversations.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text(store.loadingList ? "加载会话中…" : "暂无匹配会话")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            } else {
                List(filteredConversations, selection: Binding(
                    get: { store.selectedConversationId },
                    set: { id in if let id { store.selectConversation(id) } }
                )) { conv in
                    conversationRow(conv)
                        .tag(conv.id)
                }
                .listStyle(.plain)
            }

            if let me = store.selfProfile, !me.name.isEmpty {
                Divider()
                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text("\(me.name) · \(me.org.isEmpty ? "已登录" : me.org)")
                        .font(AppFont.f(10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
        }
        .background(.bar)
    }

    private func conversationRow(_ conv: DWSBridge.Chat.Conversation) -> some View {
        HStack(spacing: 10) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill((conv.isGroup ? Color.blue : Color.teal).opacity(0.16))
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: conv.isGroup ? "person.3.fill" : "person.fill")
                            .font(AppFont.f(13, .semibold))
                            .foregroundStyle(conv.isGroup ? Color.blue : Color.teal)
                    )
                if conv.isUnread {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -2)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(conv.name)
                        .font(AppFont.f(12.5, conv.isUnread ? .bold : .medium))
                        .lineLimit(1)
                    Spacer()
                    if !conv.latestTime.isEmpty {
                        Text(shortTime(conv.latestTime))
                            .font(AppFont.f(10))
                            .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 4) {
                    Text(conv.lastPreview.isEmpty ? (conv.isGroup ? (conv.memberCount > 0 ? "群聊 · \(conv.memberCount)人" : "群聊") : "单聊") : conv.lastPreview)
                        .font(AppFont.f(10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if conv.isUnread {
                        Text("未读")
                            .font(AppFont.f(9.5, .semibold))
                            .foregroundStyle(.red)
                    }
                    Spacer()
                }
            }
        }
        .padding(.vertical, 3)
    }

    // MARK: - 右侧消息区
    private var rightPane: some View {
        VStack(spacing: 0) {
            if let conv = store.selectedConversation {
                chatHeader(conv)
                Divider()

                if !store.errorMessage.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(store.errorMessage)
                            .font(AppFont.f(11))
                            .lineLimit(2)
                        Spacer()
                        Button { store.errorMessage = "" } label: {
                            Image(systemName: "xmark")
                                .font(AppFont.f(10))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.12))
                }

                if !store.toastMessage.isEmpty {
                    Text(store.toastMessage)
                        .font(AppFont.f(11, .medium))
                        .foregroundStyle(.green)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.1))
                }

                messagesList(conv)
                Divider()
                composerBar(conv)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 36))
                        .foregroundStyle(.tertiary)
                    Text("从左侧选择一个钉钉会话开始聊天")
                        .font(AppFont.f(13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func chatHeader(_ conv: DWSBridge.Chat.Conversation) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(conv.name)
                    .font(AppFont.f(14, .bold))
                    .lineLimit(1)
                Text(conv.isGroup ? (conv.memberCount > 0 ? "钉钉群聊 · \(conv.memberCount) 位成员" : "钉钉群聊") : "钉钉单聊")
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await store.loadMessages(for: conv.id, showSpinner: true) }
            } label: {
                if store.loadingMessages {
                    ProgressView().controlSize(.small)
                } else {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .font(AppFont.f(11.5))
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func messagesList(_ conv: DWSBridge.Chat.Conversation) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if store.currentMessages.isEmpty && store.loadingMessages {
                        HStack {
                            Spacer()
                            ProgressView("正在拉取消息…")
                            Spacer()
                        }
                        .padding(.top, 40)
                    } else if store.currentMessages.isEmpty {
                        Text("暂无消息")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        if store.canLoadOlderForSelected {
                            HStack {
                                Spacer()
                                Button {
                                    Task { await store.loadOlderMessages() }
                                } label: {
                                    if store.loadingOlder {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Text("加载更早消息")
                                            .font(AppFont.f(11))
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Spacer()
                            }
                            .padding(.bottom, 4)
                        }
                        ForEach(store.currentMessages) { msg in
                            messageRow(msg, isGroup: conv.isGroup)
                                .id(msg.id)
                        }
                    }
                }
                .padding(16)
            }
            .onChange(of: store.currentMessages.last?.id) { _, lastId in
                if let lastId {
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(lastId, anchor: .bottom)
                    }
                }
            }
            .onAppear {
                if let lastId = store.currentMessages.last?.id {
                    proxy.scrollTo(lastId, anchor: .bottom)
                }
            }
        }
    }

    private func messageRow(_ msg: DWSBridge.Chat.Message, isGroup: Bool) -> some View {
        let isMine = store.isSelfMessage(msg)
        return HStack(alignment: .top, spacing: 8) {
            if isMine { Spacer(minLength: 64) }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if !isMine && isGroup {
                        Text(msg.sender)
                            .font(AppFont.f(10.5, .semibold))
                            .foregroundStyle(.secondary)
                    }
                    if !msg.createTime.isEmpty {
                        Text(shortTime(msg.createTime))
                            .font(AppFont.f(9.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    if !msg.quotedContent.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            if !msg.quotedSender.isEmpty {
                                Text(msg.quotedSender)
                                    .font(AppFont.f(10, .semibold))
                                    .foregroundStyle(isMine ? .white.opacity(0.85) : .secondary)
                            }
                            Text(msg.quotedContent)
                                .font(AppFont.f(11))
                                .foregroundStyle(isMine ? .white.opacity(0.85) : .secondary)
                                .lineLimit(3)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            (isMine ? Color.white.opacity(0.18) : Color.primary.opacity(0.06)),
                            in: RoundedRectangle(cornerRadius: 7)
                        )
                    }

                    Text(msg.text.isEmpty ? "[\(msg.messageType)]" : msg.text)
                        .font(AppFont.f(13))
                        .foregroundStyle(isMine ? Color.white : Color.primary)
                        .textSelection(.enabled)

                    if !msg.resources.isEmpty {
                        ForEach(msg.resources) { res in
                            Button {
                                Task { await store.downloadAndOpenResource(res, message: msg) }
                            } label: {
                                HStack(spacing: 5) {
                                    if store.downloadingResourceId == res.resourceId {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "arrow.down.circle.fill")
                                    }
                                    Text(res.name)
                                        .lineLimit(1)
                                }
                                .font(AppFont.f(10.5))
                                .foregroundStyle(isMine ? .white : .blue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (isMine ? Color.white.opacity(0.22) : Color.blue.opacity(0.1)),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                            .help("点击下载并打开此附件")
                        }
                    } else if !msg.attachments.isEmpty {
                        ForEach(Array(msg.attachments.enumerated()), id: \.offset) { _, att in
                            Label(att, systemImage: "paperclip")
                                .font(AppFont.f(10.5))
                                .foregroundStyle(isMine ? .white.opacity(0.9) : .secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    (isMine ? Color.white.opacity(0.18) : Color.primary.opacity(0.06)),
                                    in: Capsule()
                                )
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    isMine ? Color.blue : Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .opacity(msg.isSending ? 0.72 : 1.0)
                .contextMenu {
                    Button("引用回复") {
                        store.replyTarget = msg
                    }
                    Button("复制内容") {
                        PlatformPasteboard.copy(msg.text)
                    }
                    if isMine && !msg.id.hasPrefix("pending_") {
                        Button("查看已读状态") {
                            Task { await store.checkReadStatus(msg) }
                        }
                        Divider()
                        Button("撤回消息", role: .destructive) {
                            Task { await store.recall(msg) }
                        }
                    }
                }

                if msg.isSending {
                    Text("发送中…")
                        .font(AppFont.f(9.5))
                        .foregroundStyle(.secondary)
                } else if let sendErr = msg.sendError, !sendErr.isEmpty {
                    Text(sendErr)
                        .font(AppFont.f(9.5))
                        .foregroundStyle(.red)
                }
            }

            if !isMine { Spacer(minLength: 64) }
        }
    }

    private func composerBar(_ conv: DWSBridge.Chat.Conversation) -> some View {
        VStack(spacing: 6) {
            if let target = store.replyTarget {
                HStack(spacing: 8) {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(AppFont.f(10))
                        .foregroundStyle(.blue)
                    Text("引用 \(target.sender)：\(target.text)")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        store.replyTarget = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    pickAndSendFile()
                } label: {
                    Image(systemName: "paperclip")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .help("发送本地文件")
                .disabled(store.sending)

                TextField("发消息给「\(conv.name)」…", text: $composerText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(AppFont.f(13))
                    .lineLimit(1...5)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.primary.opacity(0.1), lineWidth: 1))
                    .onSubmit {
                        triggerSend()
                    }

                Button {
                    triggerSend()
                } label: {
                    if store.sending {
                        ProgressView().controlSize(.small)
                            .frame(width: 28, height: 28)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary.opacity(0.4) : Color.blue)
                    }
                }
                .buttonStyle(.plain)
                .disabled(store.sending || composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
                .help("发送（Enter / ⌘Enter）")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func triggerSend() {
        let draft = composerText
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !store.sending else { return }
        composerText = ""
        Task {
            let ok = await store.sendText(draft)
            if !ok && composerText.isEmpty {
                composerText = draft
            }
        }
    }

    private func pickAndSendFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            Task { await store.sendFile(url) }
        }
    }

    private func shortTime(_ raw: String) -> String {
        if raw.count >= 16 {
            let s = raw.replacingOccurrences(of: "T", with: " ")
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            let today = df.string(from: Date())
            if s.hasPrefix(today) {
                return String(s.dropFirst(11).prefix(5))
            }
            return String(s.dropFirst(5).prefix(11))
        }
        return raw
    }
}

private struct DingTalkNewDMSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: DingTalkChatStore

    @State private var query = ""
    @State private var results: [DWSBridge.Chat.ContactUser] = []
    @State private var selected: DWSBridge.Chat.ContactUser? = nil
    @State private var message = ""
    @State private var searching = false
    @State private var err = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("发起钉钉单聊")
                    .font(AppFont.f(15, .bold))
                Spacer()
                Button("取消") { dismiss() }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    TextField("输入姓名或花名搜索通讯录…", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { runSearch() }
                    Button(searching ? "搜索中…" : "搜索") {
                        runSearch()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(searching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !results.isEmpty {
                    List(results) { u in
                        HStack {
                            Image(systemName: "person.circle.fill")
                                .foregroundStyle(selected?.id == u.id ? Color.blue : Color.secondary)
                            Text(u.name)
                                .font(AppFont.f(13, selected?.id == u.id ? .bold : .regular))
                            Spacer()
                            if selected?.id == u.id {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selected = u }
                    }
                    .listStyle(.bordered)
                    .frame(height: 150)
                }

                TextField("输入第一条消息内容…", text: $message, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)

                if !err.isEmpty {
                    Text(err)
                        .font(AppFont.f(11))
                        .foregroundStyle(.red)
                }

                HStack {
                    if let selected {
                        Text("接收人：\(selected.name)")
                            .font(AppFont.f(11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("发送") {
                        guard let selected else { return }
                        Task {
                            let ok = await store.startDirectMessage(to: selected, text: message)
                            if ok { dismiss() }
                            else { err = store.errorMessage }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selected == nil || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.sending)
                }
            }
            .padding(18)
        }
        .frame(width: 440)
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searching = true
        err = ""
        Task {
            do {
                let users = try await DWSBridge.Chat.searchUsers(query: q)
                results = users
                selected = users.first
                if users.isEmpty { err = "未找到匹配联系人" }
            } catch {
                err = error.localizedDescription
            }
            searching = false
        }
    }
}
#endif
