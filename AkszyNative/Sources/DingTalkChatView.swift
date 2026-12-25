#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import QuickLook
import ImageIO

struct DingTalkChatView: View {
    @ObservedObject var store: DingTalkChatStore
    @State private var searchText = ""
    @State private var filter: ListFilter = .all
    @State private var composerText = ""
    @State private var showNewDMSheet = false
    @State private var showReadStatusSheet: DWSBridge.Chat.ReadStatusSummary? = nil

    // 会话内搜索
    @State private var showInChatSearch = false
    @State private var inChatQuery = ""
    @State private var inChatResults: [DWSBridge.Chat.Message] = []
    @State private var inChatMatchIndex = 0
    @State private var searchingInChat = false

    // 群成员与 @提及
    @State private var showGroupMembersSheet = false
    @State private var groupMembersByConv: [String: [DWSBridge.Chat.GroupMember]] = [:]
    @State private var loadingGroupMembers = false
    @State private var groupMembersError = ""
    @State private var mentionQuery: String? = nil

    // QuickLook 预览与本地缓存刷新令牌
    @State private var quickLookURL: URL? = nil
    @State private var localCacheRevision = 0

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
        .sheet(isPresented: $showGroupMembersSheet) {
            if let conv = store.selectedConversation {
                DingTalkGroupMembersSheet(
                    conversationName: conv.name,
                    members: groupMembersByConv[conv.id] ?? [],
                    loading: loadingGroupMembers,
                    errorMessage: groupMembersError,
                    onRefresh: { await loadGroupMembers(for: conv.id, force: true) },
                    onMention: { name in
                        insertMention(name)
                        showGroupMembersSheet = false
                    }
                )
            }
        }
        .quickLookPreview($quickLookURL)
        .onChange(of: store.selectedConversationId) { _, newId in
            inChatQuery = ""
            inChatResults = []
            inChatMatchIndex = 0
            showInChatSearch = false
            mentionQuery = nil
            groupMembersError = ""
            if let newId, let conv = store.conversations.first(where: { $0.id == newId }), conv.isGroup {
                Task { await loadGroupMembers(for: newId, force: false) }
            }
        }
        .onChange(of: store.downloadingResourceId) { oldVal, newVal in
            if oldVal != nil && newVal == nil {
                localCacheRevision &+= 1
            }
        }
        .onChange(of: composerText) { _, newText in
            if store.selectedConversation?.isGroup == true {
                mentionQuery = extractActiveMentionQuery(from: newText)
            } else {
                mentionQuery = nil
            }
        }
        .onChange(of: inChatQuery) { _, newQ in
            runLocalInChatSearch(query: newQ)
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

                if showInChatSearch {
                    inChatSearchBar(conv)
                    Divider()
                }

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
                withAnimation(.easeInOut(duration: 0.16)) {
                    showInChatSearch.toggle()
                    if !showInChatSearch {
                        inChatQuery = ""
                        inChatResults = []
                        inChatMatchIndex = 0
                    }
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(AppFont.f(11.5))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(showInChatSearch ? .accentColor : nil)
            .help("搜索当前会话消息")

            if conv.isGroup {
                Button {
                    showGroupMembersSheet = true
                    Task { await loadGroupMembers(for: conv.id, force: false) }
                } label: {
                    Label(conv.memberCount > 0 ? "\(conv.memberCount)" : "成员", systemImage: "person.2")
                        .font(AppFont.f(11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("查看群成员")
            }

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

    private func inChatSearchBar(_ conv: DWSBridge.Chat.Conversation) -> some View {
        let localMatchIds = Set(inChatResults.filter { msg in store.currentMessages.contains { $0.id == msg.id } }.map(\.id))
        let remoteOnly = inChatResults.filter { !localMatchIds.contains($0.id) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                TextField("搜索当前会话消息（Enter 调用云端 dws 检索）…", text: $inChatQuery)
                    .textFieldStyle(.plain)
                    .font(AppFont.f(12))
                    .onSubmit {
                        runRemoteInChatSearch(for: conv.id)
                    }

                if !inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(inChatResults.isEmpty ? "无匹配" : "\(min(inChatMatchIndex + 1, inChatResults.count)) / \(inChatResults.count)")
                        .font(AppFont.f(10.5, .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Button {
                        stepInChatMatch(-1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(AppFont.f(10.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(inChatResults.isEmpty)

                    Button {
                        stepInChatMatch(1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(AppFont.f(10.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(inChatResults.isEmpty)
                }

                Button {
                    runRemoteInChatSearch(for: conv.id)
                } label: {
                    if searchingInChat {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text("云端检索")
                            .font(AppFont.f(10.5))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(searchingInChat || inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showInChatSearch = false
                        inChatQuery = ""
                        inChatResults = []
                        inChatMatchIndex = 0
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if !remoteOnly.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("历史命中：")
                            .font(AppFont.f(10))
                            .foregroundStyle(.secondary)
                        ForEach(remoteOnly.prefix(12)) { m in
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(m.sender) · \(shortTime(m.createTime))")
                                    .font(AppFont.f(9.5, .semibold))
                                    .foregroundStyle(.secondary)
                                Text(DingTalkMessageFormatter.previewSummary(m.text))
                                    .font(AppFont.f(10.5))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .frame(maxWidth: 220, alignment: .leading)
                            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.035))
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
            .onChange(of: inChatMatchIndex) { _, idx in
                if let targetId = activeSearchMatchId(at: idx),
                   store.currentMessages.contains(where: { $0.id == targetId }) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(targetId, anchor: .center)
                    }
                }
            }
            .onChange(of: inChatResults.count) { _, _ in
                if let targetId = activeSearchMatchId(at: inChatMatchIndex),
                   store.currentMessages.contains(where: { $0.id == targetId }) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(targetId, anchor: .center)
                    }
                }
            }
        }
    }

    private func messageRow(_ msg: DWSBridge.Chat.Message, isGroup: Bool) -> some View {
        let isMine = store.isSelfMessage(msg)
        let isSearchMatched = showInChatSearch && !inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && inChatResults.contains { $0.id == msg.id }
        let isActiveSearchMatch = isSearchMatched && activeSearchMatchId(at: inChatMatchIndex) == msg.id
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
                            Text(DingTalkMessageFormatter.previewSummary(msg.quotedContent))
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

                    let parsed = DingTalkMessageFormatter.format(msg.text.isEmpty ? "" : msg.text, hasResources: !msg.resources.isEmpty)
                    if !parsed.body.isEmpty {
                        Text(parsed.body)
                            .font(AppFont.f(13))
                            .foregroundStyle(isMine ? Color.white : Color.primary)
                            .textSelection(.enabled)
                    } else if msg.resources.isEmpty && msg.attachments.isEmpty && parsed.links.isEmpty {
                        Text("[\(DingTalkMessageFormatter.friendlyMessageType(msg.messageType))]")
                            .font(AppFont.f(12))
                            .foregroundStyle(isMine ? Color.white.opacity(0.85) : .secondary)
                    }

                    if !parsed.links.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(parsed.links) { link in
                                    Button {
                                        if let u = URL(string: link.url) {
                                            NSWorkspace.shared.open(u)
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: link.isDingTalk ? "app.badge" : "link")
                                                .font(.system(size: 10, weight: .semibold))
                                            Text(link.title)
                                                .lineLimit(1)
                                        }
                                        .font(AppFont.f(11, .medium))
                                        .foregroundStyle(isMine ? Color.white : Color.blue)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(
                                            (isMine ? Color.white.opacity(0.22) : Color.blue.opacity(0.1)),
                                            in: Capsule()
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help(link.url)
                                }
                            }
                        }
                    }

                    if !msg.resources.isEmpty {
                        resourcesSection(msg: msg, isMine: isMine)
                    } else if !msg.attachments.isEmpty {
                        attachmentsSection(msg: msg, isMine: isMine)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    isMine ? Color.blue : Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            isActiveSearchMatch ? Color.orange : (isSearchMatched ? Color.orange.opacity(0.45) : Color.clear),
                            lineWidth: isActiveSearchMatch ? 2 : 1
                        )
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

    @ViewBuilder
    private func resourcesSection(msg: DWSBridge.Chat.Message, isMine: Bool) -> some View {
        let _ = localCacheRevision
        let _ = store.cachedMediaRevision
        let normalized = DWSBridge.Chat.normalizedResources(msg.resources, messageType: msg.messageType)
        ForEach(normalized) { res in
            resourceRow(res: res, msg: msg, isMine: isMine)
        }
    }

    @ViewBuilder
    private func resourceRow(res: DWSBridge.Chat.ResourceRef, msg: DWSBridge.Chat.Message, isMine: Bool) -> some View {
        let isImg = DWSBridge.Chat.isLikelyImageResource(res, messageType: msg.messageType)
        let kind: DingTalkAttachmentKind = isImg ? .image : DingTalkAttachmentHelper.classify(name: res.name, contentType: res.contentType)
        let cachedURL = DWSBridge.Chat.cachedResourceURL(for: res)
        if kind == .image, let localURL = cachedURL {
            LocalImageThumbnailView(
                url: localURL,
                title: res.name,
                isMine: isMine,
                onQuickLook: { quickLookURL = $0 }
            )
        } else if kind == .image {
            autoLoadingImageView(res: res, msg: msg, isMine: isMine)
        } else if let localURL = cachedURL {
            localFilePill(url: localURL, name: DWSBridge.Chat.cleanAttachmentName(res.name), kind: kind, isMine: isMine)
        } else {
            resourceDownloadButton(res: res, msg: msg, kind: kind, isMine: isMine)
        }
    }

    private func autoLoadingImageView(
        res: DWSBridge.Chat.ResourceRef,
        msg: DWSBridge.Chat.Message,
        isMine: Bool
    ) -> some View {
        let isLoading = store.activeImageDownloads.contains(res.resourceId) || store.downloadingResourceId == res.resourceId
        let didFail = store.failedImageDownloads.contains(res.resourceId)
        return Group {
            if didFail {
                Button {
                    Task { await store.ensureImageCached(res, message: msg, forceRetry: true) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.badge.exclamationmark")
                        Text("图片加载失败，点击重试")
                    }
                    .font(AppFont.f(11))
                    .foregroundStyle(isMine ? .white : .orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background((isMine ? Color.white.opacity(0.2) : Color.orange.opacity(0.10)), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill((isMine ? Color.white : Color.primary).opacity(0.08))
                    .frame(width: 170, height: 112)
                    .overlay(
                        VStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(isLoading ? "正在加载图片…" : "准备预览图片…")
                                .font(AppFont.f(10.5))
                                .foregroundStyle(isMine ? .white.opacity(0.85) : .secondary)
                        }
                    )
            }
        }
        .task(id: res.resourceId) {
            await store.ensureImageCached(res, message: msg)
        }
    }

    private func resourceDownloadButton(
        res: DWSBridge.Chat.ResourceRef,
        msg: DWSBridge.Chat.Message,
        kind: DingTalkAttachmentKind,
        isMine: Bool
    ) -> some View {
        let isDownloading = store.downloadingResourceId == res.resourceId
        let fg: Color = isMine ? .white : .blue
        let bg: Color = isMine ? Color.white.opacity(0.22) : Color.blue.opacity(0.1)
        let labelText = kind == .image ? "下载预览：\(res.name)" : res.name
        let helpText = kind == .image ? "点击下载并在聊天内预览图片" : "点击下载并打开此\(kind.label)"
        return Button {
            Task { await store.downloadAndOpenResource(res, message: msg) }
        } label: {
            HStack(spacing: 5) {
                if isDownloading {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: kind == .image ? "photo.badge.arrow.down" : kind.iconName)
                }
                Text(labelText).lineLimit(1)
            }
            .font(AppFont.f(10.5))
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(bg, in: Capsule())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    @ViewBuilder
    private func attachmentsSection(msg: DWSBridge.Chat.Message, isMine: Bool) -> some View {
        let _ = localCacheRevision
        ForEach(Array(msg.attachments.enumerated()), id: \.offset) { _, att in
            let kind = DingTalkAttachmentHelper.classify(name: att, contentType: "")
            let cachedURL = DWSBridge.Chat.cachedResourceURL(named: att)
            if kind == .image, let localURL = cachedURL {
                LocalImageThumbnailView(
                    url: localURL,
                    title: att,
                    isMine: isMine,
                    onQuickLook: { quickLookURL = $0 }
                )
            } else if let localURL = cachedURL {
                localFilePill(url: localURL, name: att, kind: kind, isMine: isMine)
            } else {
                Label(att, systemImage: kind.iconName)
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

    private func localFilePill(url: URL, name: String, kind: DingTalkAttachmentKind, isMine: Bool) -> some View {
        HStack(spacing: 5) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: kind.iconName)
                    Text(name)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .help("用默认应用打开\(kind.label)")

            Button {
                quickLookURL = url
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 10))
                    .opacity(0.85)
            }
            .buttonStyle(.plain)
            .help("快速预览（QuickLook）")
        }
        .font(AppFont.f(10.5))
        .foregroundStyle(isMine ? .white : .primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            (isMine ? Color.white.opacity(0.22) : Color.primary.opacity(0.08)),
            in: Capsule()
        )
    }

    private func composerBar(_ conv: DWSBridge.Chat.Conversation) -> some View {
        let showMentions = conv.isGroup && mentionQuery != nil
        let mentionCandidates = showMentions ? filteredMentionMembers(for: conv, query: mentionQuery ?? "") : []
        return VStack(spacing: 6) {
            if showMentions {
                mentionPickerCard(candidates: mentionCandidates, query: mentionQuery ?? "")
            }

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

                if conv.isGroup {
                    Button {
                        if !composerText.hasSuffix("@") {
                            composerText += "@"
                        }
                        mentionQuery = ""
                        Task { await loadGroupMembers(for: conv.id, force: false) }
                    } label: {
                        Image(systemName: "at")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(showMentions ? Color.accentColor : Color.secondary)
                            .frame(width: 26, height: 28)
                    }
                    .buttonStyle(.plain)
                    .help("@提及群成员")
                    .disabled(store.sending)
                }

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

    private func mentionPickerCard(candidates: [DWSBridge.Chat.GroupMember], query: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(query.isEmpty ? "选择要 @ 提及的成员" : "匹配「@\(query)」")
                    .font(AppFont.f(10.5, .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if loadingGroupMembers {
                    ProgressView().controlSize(.mini)
                }
                Button {
                    mentionQuery = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(AppFont.f(9.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if query.isEmpty || "所有人".contains(query) || "all".hasPrefix(query.lowercased()) {
                        Button {
                            insertMention("所有人")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "megaphone.fill")
                                    .font(.system(size: 10))
                                Text("@所有人")
                                    .font(AppFont.f(11, .semibold))
                            }
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.orange.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(candidates) { member in
                        Button {
                            insertMention(member.name)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: member.isBot ? "cpu" : "person.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(member.isBot ? .purple : .blue)
                                Text(member.name)
                                    .font(AppFont.f(11, .medium))
                                if !member.roleBadge.isEmpty {
                                    Text(member.roleBadge)
                                        .font(AppFont.f(9))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if candidates.isEmpty && !query.isEmpty && !("所有人".contains(query)) {
                        Text("未找到匹配成员")
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }

    private func triggerSend() {
        let draft = composerText
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !store.sending else { return }
        composerText = ""
        mentionQuery = nil
        Task {
            let ok = await store.sendText(draft)
            if !ok && composerText.isEmpty {
                composerText = draft
            }
        }
    }

    private func extractActiveMentionQuery(from text: String) -> String? {
        guard let atIdx = text.lastIndex(of: "@") else { return nil }
        let after = String(text[text.index(after: atIdx)...])
        if after.contains(where: { $0.isWhitespace || $0.isNewline }) { return nil }
        if after.count > 20 { return nil }
        return after
    }

    private func filteredMentionMembers(for conv: DWSBridge.Chat.Conversation, query: String) -> [DWSBridge.Chat.GroupMember] {
        var source = groupMembersByConv[conv.id] ?? []
        if source.isEmpty {
            // 若成员列表尚未拉取到，用当前会话出现过的发送者兜底，确保 @提及 随时可用
            var seen = Set<String>()
            source = store.currentMessages.compactMap { m in
                let name = m.sender.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, name != "未知", !store.isSelfMessage(m), seen.insert(name).inserted else { return nil }
                return DWSBridge.Chat.GroupMember(
                    name: name,
                    userId: "",
                    openDingTalkId: m.senderOpenDingTalkId,
                    role: "",
                    isBot: false,
                    title: ""
                )
            }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = q.isEmpty ? source : source.filter {
            $0.name.lowercased().contains(q) || $0.title.lowercased().contains(q)
        }
        return Array(filtered.prefix(24))
    }

    private func insertMention(_ name: String) {
        if let atIdx = composerText.lastIndex(of: "@") {
            let after = composerText[composerText.index(after: atIdx)...]
            if !after.contains(where: { $0.isWhitespace || $0.isNewline }) {
                composerText = String(composerText[..<atIdx]) + "@\(name) "
                mentionQuery = nil
                return
            }
        }
        composerText += "@\(name) "
        mentionQuery = nil
    }

    private func loadGroupMembers(for conversationId: String, force: Bool) async {
        if !force, let cached = groupMembersByConv[conversationId], !cached.isEmpty {
            return
        }
        loadingGroupMembers = true
        groupMembersError = ""
        defer { loadingGroupMembers = false }
        do {
            let list = try await DWSBridge.Chat.fetchGroupMembers(conversationId: conversationId)
            groupMembersByConv[conversationId] = list
        } catch {
            groupMembersError = error.localizedDescription
        }
    }

    private func runLocalInChatSearch(query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let cid = store.selectedConversationId else {
            inChatResults = []
            inChatMatchIndex = 0
            return
        }
        let loaded = store.currentMessages
        Task {
            let hits = await DWSBridge.Chat.searchMessages(
                conversationId: cid,
                keyword: q,
                limit: 50,
                loadedMessages: loaded,
                tryRemote: false
            )
            if inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines) == q {
                inChatResults = hits
                inChatMatchIndex = hits.isEmpty ? 0 : hits.count - 1
            }
        }
    }

    private func runRemoteInChatSearch(for conversationId: String) {
        let q = inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchingInChat = true
        let loaded = store.currentMessages
        Task {
            let hits = await DWSBridge.Chat.searchMessages(
                conversationId: conversationId,
                keyword: q,
                limit: 50,
                loadedMessages: loaded,
                tryRemote: true
            )
            if inChatQuery.trimmingCharacters(in: .whitespacesAndNewlines) == q {
                inChatResults = hits
                inChatMatchIndex = hits.isEmpty ? 0 : hits.count - 1
            }
            searchingInChat = false
        }
    }

    private func stepInChatMatch(_ delta: Int) {
        guard !inChatResults.isEmpty else { return }
        let count = inChatResults.count
        inChatMatchIndex = (inChatMatchIndex + delta + count) % count
    }

    private func activeSearchMatchId(at index: Int) -> String? {
        guard inChatResults.indices.contains(index) else { return nil }
        return inChatResults[index].id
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

    private static let todayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private func shortTime(_ raw: String) -> String {
        if raw.count >= 16 {
            let s = raw.replacingOccurrences(of: "T", with: " ")
            let today = Self.todayFormatter.string(from: Date())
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
// MARK: - 群成员面板
private struct DingTalkGroupMembersSheet: View {
    @Environment(\.dismiss) private var dismiss
    let conversationName: String
    let members: [DWSBridge.Chat.GroupMember]
    let loading: Bool
    let errorMessage: String
    let onRefresh: () async -> Void
    let onMention: (String) -> Void

    @State private var filterText = ""

    private var filtered: [DWSBridge.Chat.GroupMember] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return members }
        return members.filter {
            $0.name.lowercased().contains(q)
                || $0.title.lowercased().contains(q)
                || $0.roleBadge.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("群成员")
                        .font(AppFont.f(15, .bold))
                    Text("\(conversationName) · 共 \(members.count) 人")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    Task { await onRefresh() }
                } label: {
                    if loading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(loading)

                Button("关闭") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                    TextField("搜索成员姓名 / 角色 / 部门…", text: $filterText)
                        .textFieldStyle(.plain)
                        .font(AppFont.f(12))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))

                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(AppFont.f(11))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if loading && members.isEmpty {
                    Spacer()
                    ProgressView("正在拉取群成员…")
                    Spacer()
                } else if filtered.isEmpty {
                    Spacer()
                    Text(members.isEmpty ? "暂无群成员数据（可点击右上角刷新）" : "无匹配成员")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    List(filtered) { m in
                        HStack(spacing: 10) {
                            Image(systemName: m.isBot ? "cpu.fill" : "person.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(m.isBot ? Color.purple : Color.blue.opacity(0.85))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(m.name)
                                        .font(AppFont.f(12.5, .medium))
                                    if !m.roleBadge.isEmpty {
                                        Text(m.roleBadge)
                                            .font(AppFont.f(9.5, .semibold))
                                            .foregroundStyle(m.roleBadge == "群主" ? .orange : (m.isBot ? .purple : .blue))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(
                                                (m.roleBadge == "群主" ? Color.orange : (m.isBot ? Color.purple : Color.blue)).opacity(0.12),
                                                in: Capsule()
                                            )
                                    }
                                }
                                if !m.title.isEmpty {
                                    Text(m.title)
                                        .font(AppFont.f(10.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Button("@TA") {
                                onMention(m.name)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                        .padding(.vertical, 2)
                    }
                    .listStyle(.bordered)
                }
            }
            .padding(14)
        }
        .frame(width: 420, height: 460)
    }
}

// MARK: - 附件分类与本地图片异步缩略图预览
private enum DingTalkAttachmentKind {
    case image
    case audio
    case video
    case file

    var iconName: String {
        switch self {
        case .image: return "photo"
        case .audio: return "waveform"
        case .video: return "film"
        case .file: return "doc.fill"
        }
    }

    var label: String {
        switch self {
        case .image: return "图片"
        case .audio: return "音频"
        case .video: return "视频"
        case .file: return "文件"
        }
    }
}

private enum DingTalkAttachmentHelper {
    private static let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff", "tif"]
    private static let audioExts: Set<String> = ["mp3", "m4a", "wav", "aac", "amr", "ogg", "flac"]
    private static let videoExts: Set<String> = ["mp4", "mov", "mkv", "avi", "webm", "m4v"]

    static func classify(name: String, contentType: String) -> DingTalkAttachmentKind {
        let ct = contentType.lowercased()
        let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
        if ct.contains("image") || ct.contains("photo") || ct == "pic" || imageExts.contains(ext) {
            return .image
        }
        if ct.contains("audio") || ct.contains("voice") || audioExts.contains(ext) {
            return .audio
        }
        if ct.contains("video") || videoExts.contains(ext) {
            return .video
        }
        return .file
    }
}

private struct LocalImageThumbnailView: View {
    let url: URL
    let title: String
    let isMine: Bool
    let onQuickLook: (URL) -> Void

    @State private var thumbnail: NSImage? = nil
    @State private var loadFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: 220, maxHeight: 165)
                            .clipped()
                    } else if loadFailed {
                        HStack(spacing: 6) {
                            Image(systemName: "photo")
                            Text(title).lineLimit(1)
                        }
                        .font(AppFont.f(11))
                        .foregroundStyle(isMine ? .white : .secondary)
                        .padding(10)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.primary.opacity(0.08))
                            .frame(width: 150, height: 100)
                            .overlay(ProgressView().controlSize(.small))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke((isMine ? Color.white : Color.primary).opacity(0.18), lineWidth: 0.7)
                )
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .onTapGesture {
                    onQuickLook(url)
                }
                .contextMenu {
                    Button("QuickLook 预览") { onQuickLook(url) }
                    Button("用系统预览打开") { NSWorkspace.shared.open(url) }
                    Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }

                if thumbnail != nil {
                    Button {
                        onQuickLook(url)
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                    .help("QuickLook 预览")
                }
            }

            if !title.isEmpty && title != "图片" && title != "附件" {
                Text(DWSBridge.Chat.cleanAttachmentName(title))
                    .font(AppFont.f(9.5))
                    .foregroundStyle(isMine ? .white.opacity(0.85) : .secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 220, alignment: .leading)
            }
        }
        .task(id: url.path) {
            let targetURL = url
            let img = await Task.detached(priority: .utility) { () -> NSImage? in
                let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
                if let src = CGImageSourceCreateWithURL(targetURL as CFURL, opts as CFDictionary) {
                    let thumbOpts: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceThumbnailMaxPixelSize: 440,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                    ]
                    if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) {
                        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                    }
                }
                return NSImage(contentsOf: targetURL)
            }.value
            if let img {
                thumbnail = img
                loadFailed = false
            } else {
                loadFailed = true
            }
        }
    }
}

// MARK: - 钉钉消息长链接清理与卡片胶囊提取（折叠 dingtalk:// 与重复 Markdown 超长链接）
enum DingTalkMessageFormatter {
    struct LinkItem: Identifiable, Hashable {
        var id: String { url }
        let title: String
        let url: String
        var isDingTalk: Bool { url.lowercased().hasPrefix("dingtalk://") }
    }

    struct Formatted {
        let body: String
        let links: [LinkItem]
    }

    private static let markdownLinkRegex = try! NSRegularExpression(pattern: #"\[([^\]]+)\]\(((?:dingtalk|https?)://[^\s)]+)\)"#, options: [.caseInsensitive])
    private static let bareLinkRegex = try! NSRegularExpression(pattern: #"(?:dingtalk|https?)://[^\s\]\)]+"#, options: [.caseInsensitive])

    static func previewSummary(_ raw: String) -> String {
        let res = format(raw)
        let flat = res.body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !flat.isEmpty { return flat }
        if let first = res.links.first { return "[\(first.title)]" }
        let low = raw.lowercased()
        if low.contains("图片消息") || low.contains("mediaid=") { return "[图片]" }
        if low.contains("[文件]") || low.contains("fileid:") { return "[文件]" }
        if low.contains("语音消息") { return "[语音]" }
        if low.contains("视频消息") { return "[视频]" }
        return raw
    }

    static func friendlyMessageType(_ raw: String) -> String {
        switch raw.lowercased() {
        case "image", "pic", "photo": return "图片"
        case "file": return "文件"
        case "audio", "voice": return "语音"
        case "video": return "视频"
        case "richtext": return "富文本"
        case "markdown": return "卡片消息"
        default: return raw
        }
    }

    static func format(_ raw: String, hasResources: Bool = false) -> Formatted {
        var seen = Set<String>()
        var links: [LinkItem] = []

        func record(label: String?, url: String) {
            let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanURL.isEmpty, seen.insert(cleanURL).inserted else { return }
            links.append(LinkItem(title: friendlyLabel(label: label, url: cleanURL), url: cleanURL))
        }

        // 0) 去掉钉钉 dws 媒体占位符与奇怪后缀（如 [图片消息](mediaId=@lQLP...)、fileId: xxx、url: url、downloadCode=...）
        var cleanedRaw = raw.replacingOccurrences(of: "\r\n", with: "\n")
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"\[(?:图片消息|图片|语音消息|语音|视频消息|视频|表情|动画表情|附件)\]\s*\((?:mediaId|fileId|downloadCode|openId|url)=[^)]*\)"#,
            with: hasResources ? "" : "[图片]",
            options: [.regularExpression, .caseInsensitive]
        )
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"\(\s*(?:mediaId|fileId|downloadCode|spaceId|dentryId)=[^)]*\)"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"\s*(?:fileId|mediaId|downloadCode|spaceId|dentryId)\s*[:=]\s*[^\s\]\)]+"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"\s*\burl\s*[:=]\s*(?:url|https?://[^\s\)]+)"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        // 若已有附件卡片/胶囊，清理冗余的 `[文件] xxx.pptx` 整行
        if hasResources {
            cleanedRaw = cleanedRaw.replacingOccurrences(
                of: #"^\[文件\]\s*[^\n]*$"#,
                with: "",
                options: [.regularExpression]
            )
            // 同时处理单行多句里出现的 `[文件] ...`
            if cleanedRaw.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("[文件]") {
                cleanedRaw = ""
            }
        } else {
            cleanedRaw = cleanedRaw.replacingOccurrences(of: #"^\[文件\]\s*"#, with: "", options: .regularExpression)
        }
        // 清理冗余的 Markdown 标题/引用符号（如 `#### 我更新了...` `> ###### ...`）
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"(?m)^(?:>\s*)*#{1,6}\s*"#,
            with: "",
            options: .regularExpression
        )
        // 清理 `**加粗**` 星号
        cleanedRaw = cleanedRaw.replacingOccurrences(of: "**", with: "")
        // 清理文件名中残留的 Alibaba OSS 图片缩放/鉴权后缀
        cleanedRaw = cleanedRaw.replacingOccurrences(
            of: #"(?i)(\.(?:png|jpe?g|gif|webp|heic|bmp|tiff?))_\d+x\d+[^\s\]\)]*"#,
            with: "$1",
            options: .regularExpression
        )

        // 1) 提取并移除 Markdown 链接 [text](url)
        let ns1 = cleanedRaw as NSString
        var out1 = ""
        var cursor = 0
        for m in markdownLinkRegex.matches(in: cleanedRaw, range: NSRange(location: 0, length: ns1.length)) {
            out1 += ns1.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let label = ns1.substring(with: m.range(at: 1))
            let url = ns1.substring(with: m.range(at: 2))
            record(label: label, url: url)
            // 若标签本身就是超长链接，不留在正文里
            let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedLabel.lowercased().hasPrefix("dingtalk://") && trimmedLabel != url && trimmedLabel.count <= 40 {
                out1 += trimmedLabel
            }
            cursor = m.range.location + m.range.length
        }
        out1 += ns1.substring(from: cursor)

        // 2) 提取并移除裸长链接（dingtalk:// 或超长 http(s)://）
        let ns2 = out1 as NSString
        var out2 = ""
        cursor = 0
        for m in bareLinkRegex.matches(in: out1, range: NSRange(location: 0, length: ns2.length)) {
            let url = ns2.substring(with: m.range)
            if url.lowercased().hasPrefix("dingtalk://") || url.count > 60 {
                out2 += ns2.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                record(label: nil, url: url)
                cursor = m.range.location + m.range.length
            }
        }
        out2 += ns2.substring(from: cursor)

        // 3) 清理多余空行
        let cleanedLines = out2
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Formatted(body: cleanedLines.joined(separator: "\n"), links: links)
    }

    private static func friendlyLabel(label: String?, url: String) -> String {
        if let label {
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.lowercased().hasPrefix("dingtalk://") && !trimmed.lowercased().hasPrefix("http") && trimmed.count <= 24 {
                return trimmed
            }
        }
        let low = url.lowercased()
        if low.hasPrefix("dingtalk://") {
            if low.contains("attendstat") { return "查看考勤统计" }
            if low.contains("statisticnotify") { return "考勤通知设置" }
            if low.contains("open_mini_app") { return "打开钉钉小程序" }
            if low.contains("approve") || low.contains("process") { return "打开钉钉审批" }
            return "在钉钉中打开"
        }
        if let host = URL(string: url)?.host, !host.isEmpty {
            return host
        }
        return "打开链接"
    }
}

#endif
