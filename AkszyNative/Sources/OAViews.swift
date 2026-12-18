import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import WebKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - 办公工作台（18 项原生 SF Symbols 图标网格）

struct OAWorkbenchView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var store: OAStore
    var onSelectItem: (OAWorkbenchItem) -> Void

    private var columns: [GridItem] {
        #if os(iOS)
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        #else
        return [GridItem(.adaptive(minimum: 84, maximum: 120), spacing: 12)]
        #endif
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                if let err = store.statusError {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(err)
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 10) {
                            Button("重试") { Task { await store.loadOverview(force: true) } }
                                .buttonStyle(.bordered)
                            if err.contains("重新登录") {
                                Button("重新登录") { auth.logout() }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
                }

                summaryStrip

                VStack(alignment: .leading, spacing: 12) {
                    Text("办公工作台（18 项）")
                        .font(AppFont.f(13, .semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(OAWorkbenchItem.allItems) { item in
                            Button {
                                onSelectItem(item)
                            } label: {
                                workbenchCell(item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.primary.opacity(0.06)))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .refreshable {
            await store.loadOverview(force: true)
        }
        .task {
            await store.loadOverview()
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 10) {
            statCard(title: "待办事宜", count: store.flowCounts["1"] ?? 0, tint: .orange) {
                if let it = OAWorkbenchItem.allItems.first(where: { $0.id == "doing" }) { onSelectItem(it) }
            }
            statCard(title: "已办事宜", count: store.flowCounts["2"] ?? 0, tint: .teal) {
                if let it = OAWorkbenchItem.allItems.first(where: { $0.id == "done" }) { onSelectItem(it) }
            }
            statCard(title: "我发起", count: store.flowCounts["3"] ?? 0, tint: .blue) {
                if let it = OAWorkbenchItem.allItems.first(where: { $0.id == "mine" }) { onSelectItem(it) }
            }
            statCard(title: "流程代理", count: store.flowCounts["5"] ?? 0, tint: .cyan) {
                if let it = OAWorkbenchItem.allItems.first(where: { $0.id == "proxy" }) { onSelectItem(it) }
            }
        }
    }

    private func statCard(title: String, count: Int, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text("\(count)")
                    .font(AppFont.f(20, .bold))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                Text(title)
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }

    private func workbenchCell(_ item: OAWorkbenchItem) -> some View {
        let badge = item.badgeKey.flatMap { store.flowCounts[$0] } ?? 0
        return VStack(spacing: 7) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(item.tint.opacity(0.14))
                    .frame(width: 50, height: 50)
                    .overlay {
                        Image(systemName: item.icon)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(item.tint)
                    }

                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.red, in: Capsule())
                        .offset(x: 6, y: -4)
                }
            }

            Text(item.title)
                .font(AppFont.f(12, .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct OAStartDirectChatKey: EnvironmentKey {
    static let defaultValue: ((OAChatConversation) -> Void)? = nil
}

extension EnvironmentValues {
    var oaStartDirectChat: ((OAChatConversation) -> Void)? {
        get { self[OAStartDirectChatKey.self] }
        set { self[OAStartDirectChatKey.self] = newValue }
    }
}

// MARK: - OA 即时消息工作区（与待办/消息通知完全分离）

struct OAChatWorkspaceView: View {
    private enum MobileSegment: String, CaseIterable, Identifiable {
        case chat = "消息"
        case contacts = "通讯录"
        var id: String { rawValue }
    }

    @ObservedObject var store: OAStore
    @ObservedObject var chat: OAChatStore

    @State private var searchText = ""
    @State private var selectedConvId: String?
    @State private var showPeerPicker = false
    @State private var pushedConv: OAChatConversation?
    @State private var mobileSegment: MobileSegment = .chat

    init(store: OAStore) {
        self.store = store
        self._chat = ObservedObject(wrappedValue: store.chat)
    }

    private var filteredConversations: [OAChatConversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return chat.conversations }
        return chat.conversations.filter {
            FuzzySearch.matches(q, in: [$0.title, $0.lastContent, $0.position])
        }
    }

    private var selectedConversation: OAChatConversation? {
        if let id = selectedConvId, let hit = chat.conversations.first(where: { $0.id == id }) {
            return hit
        }
        return chat.conversations.first
    }

    var body: some View {
        Group {
            #if os(macOS)
            VStack(spacing: 0) {
                topBar
                Divider()
                macChatWorkspace
            }
            #else
            Group {
                if mobileSegment == .chat {
                    iosConversationList
                } else {
                    OAContactsView(store: store)
                        .environment(\.oaStartDirectChat) { conv in
                            mobileSegment = .chat
                            pushedConv = conv
                        }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await chat.ensureConnectedAndRefresh() }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(chat.isConnected ? Color.green : (chat.isConnecting ? Color.orange : Color.red))
                                .frame(width: 7, height: 7)
                            Text(chat.isConnected ? "在线" : (chat.isConnecting ? "连接中" : "重连"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                ToolbarItem(placement: .principal) {
                    Picker("OA 消息切换", selection: $mobileSegment) {
                        ForEach(MobileSegment.allCases) { seg in
                            Text(seg.rawValue).tag(seg)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 172)
                }
                if mobileSegment == .chat {
                    ToolbarItem(placement: .primaryAction) {
                        Button { showPeerPicker = true } label: {
                            Image(systemName: "square.and.pencil")
                        }
                    }
                }
            }
            .navigationDestination(item: $pushedConv) { conv in
                OAChatThreadPane(store: store, chat: chat, conversation: conv)
            }
            #endif
        }
        .navigationTitle(mobileSegment == .chat ? "OA 消息" : "通讯录")
        .task {
            await chat.ensureConnectedAndRefresh()
            if selectedConvId == nil {
                selectedConvId = chat.conversations.first?.id
            }
        }
        .onChange(of: chat.conversations) { _, next in
            if selectedConvId == nil, let first = next.first {
                selectedConvId = first.id
            }
        }
        .sheet(isPresented: $showPeerPicker) {
            OAChatPeerPickerSheet(store: store) { person in
                let conv = chat.openOrCreateConversation(with: person)
                selectedConvId = conv.id
                showPeerPicker = false
                #if os(iOS)
                mobileSegment = .chat
                pushedConv = conv
                #else
                Task { await chat.loadHistory(for: conv) }
                #endif
            }
        }
    }

    #if os(macOS)
    private var topBar: some View {
        HStack(spacing: 12) {
            Label {
                Text(chat.totalUnreadCount > 0 ? "OA 即时消息（\(chat.totalUnreadCount) 条未读）" : "OA 即时消息")
                    .font(AppFont.f(13.5, .bold))
            } icon: {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundStyle(.cyan)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(chat.isConnected ? Color.green : (chat.isConnecting ? Color.orange : Color.secondary.opacity(0.4)))
                    .frame(width: 7, height: 7)
                Text(chat.isConnected ? "已连接" : (chat.isConnecting ? "连接中…" : "未连接"))
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                showPeerPicker = true
            } label: {
                Label("发起聊天", systemImage: "square.and.pencil")
                    .font(AppFont.f(11.5, .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                Task { await chat.ensureConnectedAndRefresh() }
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
                    .font(AppFont.f(11.5))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var macChatWorkspace: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                    TextField("搜索同事 / 聊天内容…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(AppFont.f(12.5))
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                .padding(10)

                if let err = chat.errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(AppFont.f(11))
                        Text(err)
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button("重连") { Task { await chat.ensureConnectedAndRefresh() } }
                            .font(AppFont.f(11))
                            .buttonStyle(.link)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }

                Divider()

                if chat.isLoadingConversations && chat.conversations.isEmpty {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("正在同步会话…")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredConversations.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary.opacity(0.4))
                        Text("暂无会话记录")
                            .font(AppFont.f(13, .medium))
                            .foregroundStyle(.secondary)
                        Button("从通讯录找同事聊天") {
                            showPeerPicker = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(filteredConversations) { conv in
                                let active = selectedConversation?.id == conv.id
                                Button {
                                    selectedConvId = conv.id
                                    Task { await chat.loadHistory(for: conv) }
                                } label: {
                                    OAConversationListRow(conv: conv, store: store, isSelected: active)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(6)
                    }
                }
            }
            .frame(width: 268)
            .background(Color.primary.opacity(0.02))

            Divider()

            if let conv = selectedConversation {
                OAChatThreadPane(store: store, chat: chat, conversation: conv)
                    .id(conv.id)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary.opacity(0.35))
                    Text("选择左侧同事查看消息或发送私信")
                        .font(AppFont.f(13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
    #endif

    private var iosConversationList: some View {
        List {
            if let err = chat.errorMessage {
                Section {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("重连") { Task { await chat.ensureConnectedAndRefresh() } }
                            .font(AppFont.f(12, .semibold))
                    }
                }
            }

            if filteredConversations.isEmpty {
                ContentUnavailableView {
                    Label("暂无 OA 私信会话", systemImage: "bubble.left.and.bubble.right")
                } description: {
                    Text("下拉刷新同步，或点击右上角按钮找同事发起对话")
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(filteredConversations) { conv in
                    Button {
                        pushedConv = conv
                    } label: {
                        OAConversationListRow(conv: conv, store: store, isSelected: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索同事 / 消息")
        .refreshable {
            await chat.ensureConnectedAndRefresh()
        }
    }
}

// MARK: - OA 待办与消息通知视图（系统待办与 MsgCenter 分类通知）

struct OAMessagesView: View {
    @ObservedObject var store: OAStore
    var onOpenTodo: () -> Void

    @State private var searchText = ""

    private var filteredGroups: [OAMessageGroupItem] {
        let active = store.msgGroups.filter { $0.count > 0 }
        let base = active.isEmpty ? store.msgGroups : active
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        noticesList
            .task {
                await store.loadOverview()
            }
    }

    private var noticesList: some View {
        List {
            Section("办公提醒") {
                Button(action: onOpenTodo) {
                    HStack(spacing: 12) {
                        Image(systemName: "bell.badge.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                            .frame(width: 34, height: 34)
                            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("待办事宜")
                                .font(AppFont.f(14, .semibold))
                                .foregroundStyle(.primary)
                            Text("待办 \(store.flowCounts["1"] ?? 0) 项 · 系统消息 \(store.msgCount) 条")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if !store.recentTodoItems.isEmpty {
                Section("最新待办动态") {
                    ForEach(store.recentTodoItems) { row in
                        Button(action: onOpenTodo) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]))
                                    .font(AppFont.f(13.5, .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                let meta = [
                                    row.firstValue(for: ["creater", "creatername", "creator"]),
                                    row.firstValue(for: ["createdate"])
                                ].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !meta.isEmpty {
                                    Text(meta)
                                        .font(AppFont.f(11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("未读与通知分类") {
                if filteredGroups.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary.opacity(0.45))
                        Text("暂无新的消息通知")
                            .font(AppFont.f(13))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(filteredGroups) { item in
                        HStack {
                            Label(item.title, systemImage: "envelope.badge.fill")
                                .font(AppFont.f(13.5))
                            Spacer()
                            if item.count > 0 {
                                Text("\(item.count)")
                                    .font(AppFont.f(11.5, .semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.red, in: Capsule())
                                    .foregroundStyle(.white)
                            } else {
                                Text("0")
                                    .font(AppFont.f(12))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .searchable(text: $searchText, prompt: "搜索消息…")
        #endif
        .refreshable {
            await store.refreshCountsAndMessages()
        }
    }
}

private struct OAConversationListRow: View {
    let conv: OAChatConversation
    @ObservedObject var store: OAStore
    let isSelected: Bool
    @State private var avatarImg: PlatformImage?

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let img = avatarImg ?? store.cachedAvatarImage(path: conv.avatarPath) {
                    Image(platformImage: img).resizable().scaledToFill()
                } else {
                    Circle()
                        .fill((conv.isGroup ? Color.indigo : Color.blue).opacity(0.16))
                        .overlay {
                            Text(conv.shortTitle)
                                .font(AppFont.f(12, .semibold))
                                .foregroundStyle(conv.isGroup ? .indigo : .blue)
                        }
                }
            }
            .frame(width: 38, height: 38)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(conv.title)
                        .font(AppFont.f(13, .semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .lineLimit(1)
                    if !conv.workStatus.isEmpty {
                        Text(conv.workStatus)
                            .font(AppFont.f(10))
                            .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(conv.formattedTime)
                        .font(AppFont.f(10.5))
                        .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                }

                HStack {
                    Text(conv.lastContent)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)
                        .lineLimit(1)
                    Spacer()
                    if conv.unreadCount > 0 {
                        Text("\(conv.unreadCount)")
                            .font(AppFont.f(10, .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.red, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            isSelected ? Color.accentColor : Color.clear,
            in: RoundedRectangle(cornerRadius: 10)
        )
        .contentShape(Rectangle())
        .task(id: conv.avatarPath) {
            if !conv.avatarPath.isEmpty {
                avatarImg = await store.loadAvatarImage(path: conv.avatarPath)
            }
        }
    }
}

struct OAChatThreadPane: View {
    @ObservedObject var store: OAStore
    @ObservedObject var chat: OAChatStore
    let conversation: OAChatConversation

    @State private var draft = ""
    @State private var peerAvatar: PlatformImage?
    @StateObject private var voiceRecorder = OAVoiceRecorder()
    @State private var previewImageMsg: OAChatMessage? = nil
    @State private var previewVideoURL: URL? = nil
    @State private var downloadingMsgId: String? = nil
    @State private var shakeOffsetX: CGFloat = 0
    @State private var showFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var selectedVideoItem: PhotosPickerItem? = nil

    private var messages: [OAChatMessage] {
        chat.messagesByPeer[conversation.id] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部对端信息栏
            HStack(spacing: 10) {
                Group {
                    if let img = peerAvatar ?? store.cachedAvatarImage(path: conversation.avatarPath) {
                        Image(platformImage: img).resizable().scaledToFill()
                    } else {
                        Circle()
                            .fill(Color.accentColor.opacity(0.16))
                            .overlay {
                                Text(conversation.shortTitle)
                                    .font(AppFont.f(12, .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                    }
                }
                .frame(width: 30, height: 30)
                .clipShape(Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(conversation.title)
                        .font(AppFont.f(14, .bold))
                    let meta = [conversation.position, conversation.workStatus].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta)
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if chat.loadingHistoryPeerId == conversation.id {
                    ProgressView().scaleEffect(0.75)
                }
                if !conversation.isGroup {
                    Button {
                        chat.sendReadReceipts.toggle()
                    } label: {
                        Label(
                            chat.sendReadReceipts ? "回执开" : "回执关",
                            systemImage: chat.sendReadReceipts ? "eye.fill" : "eye.slash.fill"
                        )
                        .font(AppFont.f(11))
                        .foregroundStyle(chat.sendReadReceipts ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(chat.sendReadReceipts ? "当前允许对方看到你已读，点击切换为隐私免回执" : "当前对方看你为未读（不影响本地消红点），点击恢复发送已读回执")
                }
                Button {
                    Task { await chat.loadHistory(for: conversation) }
                } label: {
                    Label("拉取记录", systemImage: "arrow.clockwise")
                        .font(AppFont.f(11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            // 消息气泡列表
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if messages.isEmpty && chat.loadingHistoryPeerId != conversation.id {
                            Text("暂无历史消息，在下方输入文字即可发送 OA 消息")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                                .padding(.top, 36)
                        }
                        ForEach(messages) { msg in
                            let isMine = msg.fromUserId == chat.currentUserId
                            Group {
                                if msg.isShakeMessage || msg.isNoShakeHint {
                                    HStack {
                                        Spacer()
                                        HStack(spacing: 5) {
                                            Image(systemName: msg.isNoShakeHint ? "exclamationmark.circle" : "iphone.radiowaves.left.and.right")
                                                .font(.system(size: 11))
                                            Text(
                                                msg.isNoShakeHint
                                                    ? msg.content
                                                    : (isMine ? "您发送了一个窗口抖动" : "\(conversation.title) 给您发送了一个窗口抖动")
                                            )
                                        }
                                        .font(AppFont.f(11.5))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                        Spacer()
                                    }
                                } else {
                                    HStack(alignment: .bottom, spacing: 8) {
                                        if isMine { Spacer(minLength: 48) }

                                        VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
                                            messageBubbleContent(msg: msg, isMine: isMine)

                                            HStack(spacing: 6) {
                                                if msg.isSending {
                                                    Text("发送中…")
                                                } else if let err = msg.sendError {
                                                    Text(err).foregroundStyle(.red)
                                                } else if isMine && !conversation.isGroup {
                                                    Text(msg.peerHasRead ? "已读" : "未读")
                                                        .foregroundStyle(msg.peerHasRead ? Color.teal : Color.secondary)
                                                }
                                                Text(msg.formattedTime)
                                            }
                                            .font(AppFont.f(10))
                                            .foregroundStyle(.secondary)
                                        }

                                        if !isMine { Spacer(minLength: 48) }
                                    }
                                }
                            }
                            .id(msg.id)
                        }
                    }
                    .padding(14)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onAppear {
                    if let last = messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            Divider()

            // 底部工具栏 + 输入栏
            VStack(spacing: 8) {
                composerToolbar

                if voiceRecorder.isRecording {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(.red)
                            .frame(width: 8, height: 8)
                        Text("正在录音 \(voiceRecorder.elapsedSeconds)\"")
                            .font(AppFont.f(13, .semibold))
                        Spacer()
                        Button("取消") {
                            _ = voiceRecorder.stopRecording(cancel: true)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button("发送语音") {
                            if let res = voiceRecorder.stopRecording(cancel: false) {
                                Task { await chat.sendVoiceMessage(to: conversation, audioURL: res.url, durationSec: res.duration) }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                } else {
                    HStack(spacing: 10) {
                        TextField("给 \(conversation.title) 发送 OA 消息…", text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .font(AppFont.f(13))
                            .onSubmit { submit() }

                        Button("发送") {
                            submit()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if let recErr = voiceRecorder.lastError, !recErr.isEmpty {
                    Text(recErr)
                        .font(AppFont.f(11))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .offset(x: shakeOffsetX)
        .task(id: conversation.id) {
            chat.enterConversation(conversation)
            if !conversation.avatarPath.isEmpty {
                peerAvatar = await store.loadAvatarImage(path: conversation.avatarPath)
            }
            await chat.loadHistory(for: conversation)
        }
        .onDisappear {
            if voiceRecorder.isRecording {
                _ = voiceRecorder.stopRecording(cancel: true)
            }
            chat.stopVoicePlayback()
            chat.leaveConversation(conversation.id)
        }
        .onChange(of: chat.shakeEventCount) { _, _ in
            if chat.lastShakePeerId == conversation.id || chat.lastShakePeerId == nil {
                triggerShakeFeedback()
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await chat.sendFileMessage(to: conversation, fileURL: url) }
            }
        }
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            selectedPhotoItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                    await chat.sendImageMessage(to: conversation, imageData: data, fileName: "photo_\(Int(Date().timeIntervalSince1970)).jpg")
                }
            }
        }
        .onChange(of: selectedVideoItem) { _, item in
            guard let item else { return }
            selectedVideoItem = nil
            Task {
                if let movie = try? await item.loadTransferable(type: OAPickedMovieFile.self) {
                    await chat.sendFileMessage(to: conversation, fileURL: movie.url)
                }
            }
        }
        .sheet(item: $previewImageMsg) { imgMsg in
            OAChatImagePreviewSheet(
                chat: chat,
                message: imgMsg,
                groupId: conversation.isGroup ? conversation.id : nil
            )
        }
        .sheet(isPresented: Binding(
            get: { previewVideoURL != nil },
            set: { if !$0 { previewVideoURL = nil } }
        )) {
            if let url = previewVideoURL {
                OAChatVideoPlayerSheet(url: url)
            }
        }
    }

    @ViewBuilder
    private var composerToolbar: some View {
        HStack(spacing: 12) {
            #if os(macOS)
            Button { pickMacFiles(types: [.image]) { url in
                if let data = try? Data(contentsOf: url), !data.isEmpty {
                    Task { await chat.sendImageMessage(to: conversation, imageData: data, fileName: url.lastPathComponent) }
                }
            } } label: {
                Label("图片", systemImage: "photo")
            }
            .buttonStyle(.borderless)
            .font(AppFont.f(12))

            Button { pickMacFiles(types: [.movie, .mpeg4Movie, .quickTimeMovie]) { url in
                Task { await chat.sendFileMessage(to: conversation, fileURL: url) }
            } } label: {
                Label("视频", systemImage: "video")
            }
            .buttonStyle(.borderless)
            .font(AppFont.f(12))

            Button { pickMacFiles(types: []) { url in
                Task { await chat.sendFileMessage(to: conversation, fileURL: url) }
            } } label: {
                Label("文件", systemImage: "paperclip")
            }
            .buttonStyle(.borderless)
            .font(AppFont.f(12))
            #else
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label("图片", systemImage: "photo")
                    .font(AppFont.f(12))
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                Label("视频", systemImage: "video")
                    .font(AppFont.f(12))
            }
            .buttonStyle(.plain)

            Button {
                showFileImporter = true
            } label: {
                Label("文件", systemImage: "paperclip")
                    .font(AppFont.f(12))
            }
            .buttonStyle(.plain)
            #endif

            Button {
                Task {
                    if voiceRecorder.isRecording {
                        if let res = voiceRecorder.stopRecording(cancel: false) {
                            await chat.sendVoiceMessage(to: conversation, audioURL: res.url, durationSec: res.duration)
                        }
                    } else {
                        _ = await voiceRecorder.startRecording()
                    }
                }
            } label: {
                Label(voiceRecorder.isRecording ? "完成" : "语音", systemImage: voiceRecorder.isRecording ? "stop.circle.fill" : "mic")
                    .font(AppFont.f(12))
                    .foregroundStyle(voiceRecorder.isRecording ? Color.red : Color.accentColor)
            }
            .buttonStyle(.plain)

            Button {
                Task { await chat.sendShakeMessage(to: conversation) }
            } label: {
                Label("抖一抖", systemImage: "iphone.radiowaves.left.and.right")
                    .font(AppFont.f(12))
            }
            .buttonStyle(.plain)

            Spacer()
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func messageBubbleContent(msg: OAChatMessage, isMine: Bool) -> some View {
        let groupId = conversation.isGroup ? conversation.id : nil
        if msg.isImageMessage {
            OAChatImageBubble(chat: chat, message: msg, groupId: groupId, isMine: isMine) {
                previewImageMsg = msg
            }
        } else if msg.isVideoAttachment {
            OAChatVideoBubble(
                chat: chat,
                message: msg,
                groupId: groupId,
                isMine: isMine,
                isDownloading: downloadingMsgId == msg.id
            ) {
                openVideoMessage(msg)
            }
        } else if msg.isAttachmentMessage {
            OAChatFileBubble(
                message: msg,
                isMine: isMine,
                isDownloading: downloadingMsgId == msg.id
            ) {
                openFileMessage(msg)
            }
        } else if msg.isVoiceMessage {
            let isPlaying = chat.playingVoiceMsgId == msg.id
            Button {
                chat.togglePlayVoice(message: msg, groupId: groupId)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "waveform")
                        .font(.system(size: 16, weight: .semibold))
                        .symbolEffect(.pulse, isActive: isPlaying)
                    Text("\(max(1, msg.voiceDuration))\"")
                        .font(AppFont.f(13, .medium))
                    if !isPlaying {
                        Text("点击播放")
                            .font(AppFont.f(11))
                            .opacity(0.75)
                    } else {
                        Text("播放中…")
                            .font(AppFont.f(11))
                    }
                }
                .foregroundStyle(isMine ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(minWidth: CGFloat(min(220, 110 + max(0, msg.voiceDuration) * 4)), alignment: isMine ? .trailing : .leading)
                .background(
                    isMine ? Color.accentColor : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }
            .buttonStyle(.plain)
        } else {
            Text(msg.content)
                .font(AppFont.f(13))
                .foregroundStyle(isMine ? .white : .primary)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    isMine ? Color.accentColor : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 12)
                )
        }
    }

    private func openVideoMessage(_ msg: OAChatMessage) {
        if !msg.localFilePath.isEmpty, FileManager.default.fileExists(atPath: msg.localFilePath) {
            previewVideoURL = URL(fileURLWithPath: msg.localFilePath)
            return
        }
        guard !msg.fileId.isEmpty else { return }
        downloadingMsgId = msg.id
        Task {
            defer { if downloadingMsgId == msg.id { downloadingMsgId = nil } }
            do {
                let url = try await chat.downloadMediaFile(
                    mediaId: msg.fileId,
                    groupId: conversation.isGroup ? conversation.id : nil,
                    fileName: msg.resolvedFileName
                )
                previewVideoURL = url
            } catch {
                chat.errorMessage = error.localizedDescription
            }
        }
    }

    private func openFileMessage(_ msg: OAChatMessage) {
        if !msg.localFilePath.isEmpty, FileManager.default.fileExists(atPath: msg.localFilePath) {
            PlatformActions.revealOrShareFile(URL(fileURLWithPath: msg.localFilePath))
            return
        }
        guard !msg.fileId.isEmpty else { return }
        downloadingMsgId = msg.id
        Task {
            defer { if downloadingMsgId == msg.id { downloadingMsgId = nil } }
            do {
                let url = try await chat.downloadMediaFile(
                    mediaId: msg.fileId,
                    groupId: conversation.isGroup ? conversation.id : nil,
                    fileName: msg.resolvedFileName
                )
                PlatformActions.revealOrShareFile(url)
            } catch {
                chat.errorMessage = error.localizedDescription
            }
        }
    }

    private func triggerShakeFeedback() {
        #if os(macOS)
        NSSound.beep()
        if let win = NSApp.keyWindow ?? NSApp.mainWindow {
            let origin = win.frame.origin
            let offsets: [CGFloat] = [10, -10, 8, -8, 5, -5, 0]
            for (idx, dx) in offsets.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(idx) * 0.045) {
                    win.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + (idx % 2 == 0 ? 3 : -3)))
                    if idx == offsets.count - 1 {
                        win.setFrameOrigin(origin)
                    }
                }
            }
        }
        #else
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
        let steps: [CGFloat] = [10, -10, 7, -7, 4, -4, 0]
        for (idx, dx) in steps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(idx) * 0.045) {
                withAnimation(.linear(duration: 0.04)) {
                    shakeOffsetX = dx
                }
            }
        }
    }

    #if os(macOS)
    private func pickMacFiles(types: [UTType], onPick: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if !types.isEmpty {
            panel.allowedContentTypes = types
        }
        if panel.runModal() == .OK, let url = panel.url {
            onPick(url)
        }
    }
    #endif

    private func submit() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        Task { await chat.sendTextMessage(to: conversation, text: text) }
    }
}

private struct OAPickedMovieFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OAMediaPicked", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let name = received.file.lastPathComponent.isEmpty ? "\(UUID().uuidString).mp4" : received.file.lastPathComponent
            let copy = dir.appendingPathComponent("\(UUID().uuidString.prefix(8))_\(name)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Self(url: copy)
        }
    }
}

private struct OAChatImageBubble: View {
    @ObservedObject var chat: OAChatStore
    let message: OAChatMessage
    let groupId: String?
    let isMine: Bool
    var onTap: () -> Void

    @State private var image: PlatformImage? = nil
    @State private var loading = true

    var body: some View {
        Button(action: onTap) {
            Group {
                if let image {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: 210, maxHeight: 210)
                        .clipped()
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isMine ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.08))
                            .frame(width: 150, height: 120)
                        if loading {
                            ProgressView()
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: "photo")
                                    .font(.title3)
                                Text("点击查看图片")
                                    .font(AppFont.f(11))
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .task(id: "\(message.id)_\(message.thumbnailId)_\(message.imgUri)") {
            loading = true
            defer { loading = false }
            if let data = await chat.loadImageData(for: message, fullResolution: false, groupId: groupId),
               let img = PlatformImage(data: data) {
                image = img
            }
        }
    }
}

private struct OAChatVideoBubble: View {
    @ObservedObject var chat: OAChatStore
    let message: OAChatMessage
    let groupId: String?
    let isMine: Bool
    let isDownloading: Bool
    var onTap: () -> Void

    @State private var thumbImage: PlatformImage? = nil

    var body: some View {
        Button(action: onTap) {
            ZStack {
                if let thumbImage {
                    Image(platformImage: thumbImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 210, height: 140)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.black.opacity(0.75))
                        .frame(width: 210, height: 140)
                }

                Color.black.opacity(0.24)

                VStack(spacing: 6) {
                    if isDownloading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.white)
                            .shadow(radius: 4)
                    }
                    Text(message.resolvedFileName)
                        .font(AppFont.f(11, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                }

                VStack {
                    Spacer()
                    HStack {
                        if message.videoDuration > 0 {
                            Text(String(format: "%d:%02d", message.videoDuration / 60, message.videoDuration % 60))
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.55), in: Capsule())
                        }
                        Spacer()
                        if !message.formattedFileSize.isEmpty {
                            Text(message.formattedFileSize)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.55), in: Capsule())
                        }
                    }
                    .padding(8)
                }
            }
            .frame(width: 210, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.1), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .task(id: "\(message.id)_\(message.thumbnailId)") {
            if !message.thumbnailId.isEmpty || !message.imageBase64.isEmpty {
                if let data = await chat.loadImageData(for: message, fullResolution: false, groupId: groupId),
                   let img = PlatformImage(data: data) {
                    thumbImage = img
                }
            }
        }
    }
}

private struct OAChatFileBubble: View {
    let message: OAChatMessage
    let isMine: Bool
    let isDownloading: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isMine ? Color.white.opacity(0.22) : Color.accentColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                    .overlay {
                        if isDownloading {
                            ProgressView().scaleEffect(0.75)
                        } else {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(isMine ? Color.white : Color.accentColor)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(message.resolvedFileName)
                        .font(AppFont.f(13, .semibold))
                        .lineLimit(2)
                        .foregroundStyle(isMine ? .white : .primary)
                    let meta = [message.formattedFileSize, isDownloading ? "下载中…" : "点击保存 / 打开"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    Text(meta)
                        .font(AppFont.f(11))
                        .foregroundStyle(isMine ? Color.white.opacity(0.8) : .secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: 250, alignment: .leading)
            .background(
                isMine ? Color.accentColor : Color.primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 12)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct OAChatImagePreviewSheet: View {
    @ObservedObject var chat: OAChatStore
    let message: OAChatMessage
    let groupId: String?
    @Environment(\.dismiss) private var dismiss

    @State private var fullImage: PlatformImage? = nil
    @State private var savedURL: URL? = nil
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let fullImage {
                    Image(platformImage: fullImage)
                        .resizable()
                        .scaledToFit()
                        .padding()
                } else if loading {
                    ProgressView("加载原图…").tint(.white).foregroundStyle(.white)
                } else {
                    Text("图片加载失败").foregroundStyle(.white.opacity(0.8))
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                if let savedURL {
                    ToolbarItem(placement: .primaryAction) {
                        Button("保存 / 分享") {
                            PlatformActions.revealOrShareFile(savedURL)
                        }
                    }
                }
            }
        }
        .desktopMinFrame(width: 560, height: 460)
        .task {
            loading = true
            defer { loading = false }
            if let data = await chat.loadImageData(for: message, fullResolution: true, groupId: groupId),
               let img = PlatformImage(data: data) {
                fullImage = img
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OAMediaCache", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let out = dir.appendingPathComponent("\(message.id).jpg")
                try? data.write(to: out)
                savedURL = out
            }
        }
    }
}

private struct OAChatVideoPlayerSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let player {
                    VideoPlayer(player: player)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        player?.pause()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("保存 / 分享") {
                        PlatformActions.revealOrShareFile(url)
                    }
                }
            }
        }
        .desktopMinFrame(width: 640, height: 460)
        .onAppear {
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

private struct OAChatPeerPickerSheet: View {
    @ObservedObject var store: OAStore
    var onSelect: (OAContactPerson) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var deptPeople: [OAContactPerson] = []
    @State private var results: [OAContactPerson] = []
    @State private var loading = true

    private var list: [OAContactPerson] {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? deptPeople : results
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索同事姓名 / 工号 / 手机号…", text: $query)
                        .textFieldStyle(.plain)
                        .onSubmit { Task { await search() } }
                }
                .padding(10)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                .padding(12)

                Divider()

                if loading {
                    ProgressView("加载同事列表…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(list) { p in
                        Button {
                            onSelect(p)
                        } label: {
                            OAContactRow(person: p, store: store) { onSelect(p) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("选择聊天对象")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .task {
                deptPeople = (try? await store.fetchContactsByCmd("underling")) ?? []
                loading = false
            }
            .onChange(of: query) { _, val in
                let q = val.trimmingCharacters(in: .whitespacesAndNewlines)
                if q.isEmpty { results = []; return }
                Task { await search() }
            }
        }
        .desktopMinFrame(width: 440, height: 500)
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        results = (try? await store.fetchContactsByCmd("search", keyword: q)) ?? []
    }
}

private struct OADirectChatSheet: View {
    @ObservedObject var store: OAStore
    let conversation: OAChatConversation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            OAChatThreadPane(store: store, chat: store.chat, conversation: conversation)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("关闭") { dismiss() }
                    }
                }
        }
        .desktopMinFrame(width: 520, height: 560)
    }
}

// MARK: - 单位通讯录（全部采用原生 SF Symbols 图标，支持我的部门 114 人与组织结构树）

struct OAContactsView: View {
    @ObservedObject var store: OAStore

    @State private var searchText = ""
    @State private var searchResults: [OAContactPerson] = []
    @State private var recentContacts: [OAContactPerson] = []
    @State private var searching = false
    @State private var selectedPerson: OAContactPerson?

    var body: some View {
        List {
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("搜索结果（\(searchResults.count)）") {
                    if searching {
                        HStack { Spacer(); ProgressView("正在搜索…"); Spacer() }
                            .padding(.vertical, 12)
                    } else if searchResults.isEmpty {
                        Text("未找到匹配的同事")
                            .font(AppFont.f(13))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(searchResults) { p in
                            OAContactRow(person: p, store: store) { selectedPerson = p }
                        }
                    }
                }
            } else {
                Section("企业通讯录") {
                    NavigationLink {
                        OAOrgTreeView(store: store)
                    } label: {
                        entryRow(title: "组织结构", icon: "list.bullet.indent", tint: .green)
                    }

                    NavigationLink {
                        OAMyDepartmentView(store: store)
                    } label: {
                        entryRow(title: "我的部门", icon: "person.3.fill", tint: .teal)
                    }

                    NavigationLink {
                        OAContactCmdListView(title: "我的下属", cmd: "branch", store: store)
                    } label: {
                        entryRow(title: "我的下属", icon: "person.2.fill", tint: .blue)
                    }

                    NavigationLink {
                        OAContactCmdListView(title: "最近联系人", cmd: "newly", store: store)
                    } label: {
                        entryRow(title: "常用组 / 最近联系人", icon: "clock.arrow.circlepath", tint: .indigo)
                    }
                }

                Section("常用联系人") {
                    if recentContacts.isEmpty {
                        Text("下拉或点击「我的部门 / 组织结构」浏览全校教职工")
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(recentContacts) { p in
                            OAContactRow(person: p, store: store) { selectedPerson = p }
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索姓名 / 部门 / 手机号…")
        .onChange(of: searchText) { _, q in
            if q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                searchResults = []
            }
        }
        .onSubmit(of: .search) {
            Task { await runSearch() }
        }
        .refreshable {
            await loadRecent()
        }
        .task {
            await store.loadOverview()
            if recentContacts.isEmpty {
                await loadRecent()
            }
        }
        .oaContactSheet($selectedPerson, store: store)
    }

    private func entryRow(title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(AppFont.f(14.5, .medium))
                .foregroundStyle(.primary)
        }
        .padding(.vertical, 2)
    }

    private func loadRecent() async {
        if let list = try? await store.fetchContactsByCmd("newly"), !list.isEmpty {
            recentContacts = list
        } else if let dept = try? await store.fetchContactsByCmd("underling") {
            recentContacts = Array(dept.prefix(10))
        }
    }

    private func runSearch() async {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searching = true
        defer { searching = false }
        searchResults = (try? await store.fetchContactsByCmd("search", keyword: q)) ?? []
    }
}

struct OAMyDepartmentView: View {
    @ObservedObject var store: OAStore

    @State private var members: [OAContactPerson] = []
    @State private var searchText = ""
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var selectedPerson: OAContactPerson?

    private var filtered: [OAContactPerson] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return members }
        return members.filter {
            $0.name.localizedCaseInsensitiveContains(q)
                || $0.jobTitle.localizedCaseInsensitiveContains(q)
                || $0.mobile.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            if !store.user.subCompany.isEmpty || !store.user.department.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(store.user.subCompany.isEmpty ? "阿克苏职业技术学院" : store.user.subCompany)(\(members.count))")
                            .font(AppFont.f(15, .bold))
                        if !store.user.department.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "minus")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                                Text("\(store.user.department)(\(members.count))")
                                    .font(AppFont.f(14, .semibold))
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("部门成员（\(filtered.count)）") {
                if loading {
                    HStack { Spacer(); ProgressView("正在读取我的部门…"); Spacer() }
                } else if let errorMsg {
                    Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
                } else if filtered.isEmpty {
                    Text("暂无成员数据").font(AppFont.f(13)).foregroundStyle(.secondary)
                } else {
                    ForEach(filtered) { p in
                        OAContactRow(person: p, store: store) { selectedPerson = p }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索部门成员…")
        .refreshable { await load() }
        .task {
            await store.loadOverview()
            await load()
        }
        .oaContactSheet($selectedPerson, store: store)
        .navigationTitle("我的部门")
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            members = try await store.fetchContactsByCmd("underling")
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

struct OAOrgTreeView: View {
    @ObservedObject var store: OAStore

    @State private var rootName = "阿克苏职业技术学院"
    @State private var rootCount: Int?
    @State private var categories: [OAOrgNode] = []
    @State private var expandedSubs: Set<String> = []
    @State private var expandedDepts: Set<String> = []
    @State private var deptMap: [String: [OAOrgNode]] = [:]
    @State private var membersMap: [String: [OAContactPerson]] = [:]
    @State private var loadingRoot = true
    @State private var loadingNodes: Set<String> = []
    @State private var errorMsg: String?
    @State private var selectedPerson: OAContactPerson?

    var body: some View {
        List {
            if loadingRoot {
                HStack { Spacer(); ProgressView("正在加载组织结构…"); Spacer() }
                    .padding(.vertical, 24)
            } else if let errorMsg {
                VStack(alignment: .leading, spacing: 8) {
                    Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
                    Button("重试") { Task { await loadRoot() } }
                }
            } else {
                Section {
                    HStack {
                        Text(countTitle(rootName, count: rootCount))
                            .font(AppFont.f(15.5, .bold))
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }

                ForEach(categories) { cat in
                    Section {
                        Button {
                            toggleSubCompany(cat)
                        } label: {
                            treeNodeRow(
                                title: countTitle(cat.name, count: cat.count),
                                expanded: expandedSubs.contains(cat.id),
                                isLoading: loadingNodes.contains("sub-\(cat.id)"),
                                bold: true
                            )
                        }
                        .buttonStyle(.plain)

                        if expandedSubs.contains(cat.id) {
                            ForEach(deptMap[cat.id] ?? []) { dept in
                                Button {
                                    toggleDepartment(dept)
                                } label: {
                                    treeNodeRow(
                                        title: countTitle(dept.name, count: dept.count),
                                        expanded: expandedDepts.contains(dept.id),
                                        isLoading: loadingNodes.contains("dept-\(dept.id)"),
                                        bold: false
                                    )
                                    .padding(.leading, 14)
                                }
                                .buttonStyle(.plain)

                                if expandedDepts.contains(dept.id) {
                                    ForEach(deptMap[dept.id] ?? []) { subDept in
                                        Button {
                                            toggleDepartment(subDept)
                                        } label: {
                                            treeNodeRow(
                                                title: countTitle(subDept.name, count: subDept.count),
                                                expanded: expandedDepts.contains(subDept.id),
                                                isLoading: loadingNodes.contains("dept-\(subDept.id)"),
                                                bold: false
                                            )
                                            .padding(.leading, 26)
                                        }
                                        .buttonStyle(.plain)

                                        if expandedDepts.contains(subDept.id) {
                                            ForEach(membersMap[subDept.id] ?? []) { person in
                                                OAContactRow(person: person, store: store) {
                                                    selectedPerson = person
                                                }
                                                .padding(.leading, 34)
                                            }
                                        }
                                    }
                                    ForEach(membersMap[dept.id] ?? []) { person in
                                        OAContactRow(person: person, store: store) {
                                            selectedPerson = person
                                        }
                                        .padding(.leading, 22)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .refreshable { await loadRoot() }
        .task {
            if categories.isEmpty { await loadRoot() }
        }
        .oaContactSheet($selectedPerson, store: store)
        .navigationTitle("组织结构")
    }

    private func countTitle(_ name: String, count: Int?) -> String {
        if let count, count > 0 { return "\(name)(\(count))" }
        return name
    }

    private func treeNodeRow(title: String, expanded: Bool, isLoading: Bool, bold: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: expanded ? "minus.circle.fill" : "plus.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            Text(title)
                .font(AppFont.f(bold ? 15 : 14, bold ? .semibold : .medium))
                .foregroundStyle(.primary)
            Spacer()
            if isLoading { ProgressView().controlSize(.small) }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private func loadRoot() async {
        loadingRoot = true
        errorMsg = nil
        defer { loadingRoot = false }
        do {
            let res = try await store.fetchOrgRoot()
            rootName = res.rootName
            rootCount = res.rootCount
            categories = res.categories
        } catch {
            errorMsg = error.localizedDescription
        }
    }

    private func toggleSubCompany(_ cat: OAOrgNode) {
        if expandedSubs.contains(cat.id) {
            expandedSubs.remove(cat.id)
            return
        }
        expandedSubs.insert(cat.id)
        if deptMap[cat.id] != nil { return }
        let tag = "sub-\(cat.id)"
        loadingNodes.insert(tag)
        Task {
            defer { loadingNodes.remove(tag) }
            if let list = try? await store.fetchSubCompanyDepartments(subCompanyId: cat.id) {
                deptMap[cat.id] = list
            }
        }
    }

    private func toggleDepartment(_ dept: OAOrgNode) {
        if expandedDepts.contains(dept.id) {
            expandedDepts.remove(dept.id)
            return
        }
        expandedDepts.insert(dept.id)
        if membersMap[dept.id] != nil { return }
        let tag = "dept-\(dept.id)"
        loadingNodes.insert(tag)
        Task {
            defer { loadingNodes.remove(tag) }
            if dept.type == .subCompany {
                if let sub = try? await store.fetchSubCompanyDepartments(subCompanyId: dept.id), !sub.isEmpty {
                    deptMap[dept.id] = sub
                    return
                }
            }
            if let members = try? await store.fetchDepartmentMembers(departmentId: dept.id) {
                membersMap[dept.id] = members
            }
        }
    }
}

struct OAContactCmdListView: View {
    let title: String
    let cmd: String
    @ObservedObject var store: OAStore

    @State private var items: [OAContactPerson] = []
    @State private var loading = true
    @State private var selectedPerson: OAContactPerson?

    var body: some View {
        List {
            if loading {
                HStack { Spacer(); ProgressView("正在加载…"); Spacer() }
            } else if items.isEmpty {
                Text("暂无\(title)数据")
                    .font(AppFont.f(13))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { p in
                    OAContactRow(person: p, store: store) { selectedPerson = p }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .task {
            loading = true
            items = (try? await store.fetchContactsByCmd(cmd)) ?? []
            loading = false
        }
        .oaContactSheet($selectedPerson, store: store)
        .navigationTitle(title)
    }
}

struct OAContactRow: View {
    let person: OAContactPerson
    @ObservedObject var store: OAStore
    var onTap: () -> Void

    @State private var avatarImg: PlatformImage?

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Group {
                    if let img = avatarImg ?? store.cachedAvatarImage(path: person.avatarPath) {
                        Image(platformImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Circle()
                            .fill(Color.accentColor.opacity(0.16))
                            .overlay {
                                Text(person.shortName)
                                    .font(AppFont.f(12, .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                    }
                }
                .frame(width: 38, height: 38)
                .clipShape(Circle())

                HStack(spacing: 10) {
                    Text(person.name)
                        .font(AppFont.f(14.5, .medium))
                        .foregroundStyle(.primary)
                    if !person.jobTitle.isEmpty {
                        Text(person.jobTitle)
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if !person.mobile.isEmpty {
                    Text(person.mobile)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: "\(person.id)-\(person.avatarPath)") {
            avatarImg = store.cachedAvatarImage(path: person.avatarPath)
            if avatarImg == nil, !person.avatarPath.isEmpty {
                avatarImg = await store.loadAvatarImage(path: person.avatarPath)
            }
        }
    }
}

private struct OAContactSheetModifier: ViewModifier {
    @Binding var selectedPerson: OAContactPerson?
    @ObservedObject var store: OAStore

    func body(content: Content) -> some View {
        content.sheet(item: $selectedPerson) { p in
            OAContactDetailSheet(person: p, store: store) {
                selectedPerson = nil
            }
        }
    }
}

extension View {
    func oaContactSheet(_ selectedPerson: Binding<OAContactPerson?>, store: OAStore) -> some View {
        modifier(OAContactSheetModifier(selectedPerson: selectedPerson, store: store))
    }
}

struct OAContactDetailSheet: View {
    let person: OAContactPerson
    @ObservedObject var store: OAStore
    var onClose: () -> Void

    @Environment(\.oaStartDirectChat) private var oaStartDirectChat
    @State private var avatarImg: PlatformImage?
    @State private var copiedHint = ""
    @State private var directChatConv: OAChatConversation?

    private var orgLine: String {
        [person.department, person.jobTitle].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 居中名片头
                    VStack(spacing: 10) {
                        Group {
                            if let img = avatarImg ?? store.cachedAvatarImage(path: person.avatarPath) {
                                Image(platformImage: img).resizable().scaledToFill()
                            } else {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.16))
                                    .overlay {
                                        Text(person.shortName)
                                            .font(AppFont.f(24, .bold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                            }
                        }
                        .frame(width: 78, height: 78)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))

                        Text(person.name)
                            .font(AppFont.f(20, .bold))

                        if !orgLine.isEmpty {
                            Text(orgLine)
                                .font(AppFont.f(13))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 8)

                    // 快捷操作按钮栏（Apple Contacts 风格 + OA 私信）
                    HStack(spacing: 10) {
                        actionPill(title: "OA 私信", icon: "bubble.left.and.bubble.right.fill", tint: .blue) {
                            let conv = store.chat.openOrCreateConversation(with: person)
                            if let oaStartDirectChat {
                                onClose()
                                oaStartDirectChat(conv)
                            } else {
                                directChatConv = conv
                            }
                        }
                        if !person.mobile.isEmpty {
                            actionPill(title: "拨号", icon: "phone.fill", tint: .green) {
                                if let u = URL(string: "tel:\(person.mobile)") {
                                    PlatformActions.openURL(u)
                                }
                            }
                            actionPill(title: "短信", icon: "message.fill", tint: .teal) {
                                if let u = URL(string: "sms:\(person.mobile)") {
                                    PlatformActions.openURL(u)
                                }
                            }
                            actionPill(title: "复制号码", icon: "doc.on.doc.fill", tint: .secondary) {
                                copyField(person.mobile, label: "已复制手机号")
                            }
                        }
                        if !person.email.isEmpty {
                            actionPill(title: "邮件", icon: "envelope.fill", tint: .indigo) {
                                if let u = URL(string: "mailto:\(person.email)") {
                                    PlatformActions.openURL(u)
                                }
                            }
                        }
                    }

                    if !copiedHint.isEmpty {
                        Label(copiedHint, systemImage: "checkmark.circle.fill")
                            .font(AppFont.f(12, .medium))
                            .foregroundStyle(.green)
                    }

                    // 结构化资料卡片
                    let rows = infoRows
                    if !rows.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.offset) { idx, item in
                                HStack(spacing: 12) {
                                    Text(item.label)
                                        .font(AppFont.f(12.5, .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 68, alignment: .leading)

                                    Text(item.value)
                                        .font(AppFont.f(13.5))
                                        .foregroundStyle(.primary)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    if item.copyable {
                                        Button {
                                            copyField(item.value, label: "已复制\(item.label)")
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(AppFont.f(12))
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .help("复制\(item.label)")
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)

                                if idx < rows.count - 1 {
                                    Divider().padding(.leading, 16)
                                }
                            }
                        }
                        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            #if os(iOS)
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            #endif
            .navigationTitle("联系人详情")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭", action: onClose)
                }
            }
            .task(id: person.avatarPath) {
                if !person.avatarPath.isEmpty {
                    avatarImg = await store.loadAvatarImage(path: person.avatarPath)
                }
            }
            .sheet(item: $directChatConv) { conv in
                OADirectChatSheet(store: store, conversation: conv)
            }
        }
        .desktopMinFrame(width: 420, height: 440)
    }

    private var infoRows: [(label: String, value: String, copyable: Bool)] {
        var out: [(String, String, Bool)] = []
        if !person.mobile.isEmpty { out.append(("手机号", person.mobile, true)) }
        if !person.email.isEmpty { out.append(("邮箱", person.email, true)) }
        if !person.department.isEmpty { out.append(("部门", person.department, false)) }
        if !person.jobTitle.isEmpty { out.append(("岗位", person.jobTitle, false)) }
        if !person.subCompany.isEmpty { out.append(("单位", person.subCompany, false)) }
        if !person.workcode.isEmpty { out.append(("工号", person.workcode, true)) }
        return out
    }

    private func actionPill(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(AppFont.f(11, .medium))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func copyField(_ value: String, label: String) {
        PlatformPasteboard.copy(value)
        copiedHint = label
    }
}

// MARK: - 工作台 18 项详情与移动 H5 容器

struct OAWebSheetItem: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let url: URL
}

struct OAModuleDetailView: View {
    let title: String
    let route: OAModuleRoute
    @ObservedObject var store: OAStore

    @State private var rows: [OATableRow] = []
    @State private var createGroups: [OACreateWorkflowGroup] = []
    @State private var emailUnread: Int = 0
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var webSheet: OAWebSheetItem?

    var body: some View {
        Group {
            if loading {
                ProgressView("正在加载 \(title)…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMsg {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)
                    Text(errorMsg)
                        .font(AppFont.f(13))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await load() } }
                            .buttonStyle(.borderedProminent)
                        Button("打开移动 H5 版") { openMobileWeb() }
                            .buttonStyle(.bordered)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                contentList
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItemGroup {
                Button { Task { await load() } } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                Button { openMobileWeb() } label: {
                    Label("移动网页版", systemImage: "safari")
                }
            }
        }
        .task(id: route) { await load() }
        .sheet(item: $webSheet) { item in
            NavigationStack {
                OAWebContainerView(title: item.title, targetURL: item.url)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { webSheet = nil }
                        }
                    }
            }
            .desktopMinFrame(width: 780, height: 600)
        }
    }

    @ViewBuilder
    private var contentList: some View {
        switch route {
        case .createWorkflow:
            List {
                if createGroups.isEmpty {
                    emptyBanner("暂无可新建的流程类型")
                } else {
                    ForEach(createGroups) { grp in
                        Section(grp.name) {
                            ForEach(grp.items) { entry in
                                Button {
                                    let path = entry.mobileURL.isEmpty ? route.mobileURLPath : entry.mobileURL
                                    openMobileWeb(path: path, customTitle: entry.name)
                                } label: {
                                    HStack {
                                        Text(entry.name).font(AppFont.f(14))
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif

        case .cloudDrive, .createDoc:
            VStack(spacing: 14) {
                Image(systemName: "safari")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.accentColor)
                Text("\(title)需调用网页完整交互组件")
                    .font(AppFont.f(14, .medium))
                Button("在内置移动网页打开") { openMobileWeb() }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        default:
            List {
                if case .email = route {
                    Section {
                        LabeledContent("收件箱未读", value: "\(emailUnread) 封")
                    }
                }

                if rows.isEmpty {
                    emptyBanner("当前暂无「\(title)」记录")
                } else {
                    Section("共 \(rows.count) 条") {
                        ForEach(rows) { row in
                            Button {
                                openMobileWeb(customTitle: rowTitle(row))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(rowTitle(row))
                                        .font(AppFont.f(14, .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    let sub = rowSubtitle(row)
                                    if !sub.isEmpty {
                                        Text(sub)
                                            .font(AppFont.f(12))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
        }
    }

    private func emptyBanner(_ text: String) -> some View {
        VStack(spacing: 10) {
            Text(text).font(AppFont.f(13)).foregroundStyle(.secondary)
            Button("去移动网页版查看") { openMobileWeb() }.font(AppFont.f(12))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func rowTitle(_ row: OATableRow) -> String {
        let candidate = row.firstValue(for: [
            "requestname", "requestnamenew", "subject", "docsubject",
            "title", "name", "workflowname", "coworkname"
        ])
        if !candidate.isEmpty { return candidate }
        return row.fields.values.first ?? "记录 #\(row.id)"
    }

    private func rowSubtitle(_ row: OATableRow) -> String {
        let parts = [
            row.firstValue(for: ["creater", "creatername", "creator", "sendname", "owner"]),
            row.firstValue(for: ["workflowname", "typename", "currentnodename"]),
            row.firstValue(for: ["createdate", "senddate", "begindate", "doclastmoddate", "lastdiscussant"]),
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            switch route {
            case .workflow(let scope):
                rows = try await store.fetchWorkflows(scope: scope)
            case .createWorkflow:
                createGroups = try await store.fetchCreateWorkflowGroups()
            case .news:
                rows = try await store.fetchNews()
            case .docs(let isAll):
                rows = try await store.fetchDocs(allDocs: isAll)
            case .cowork:
                rows = try await store.fetchCowork()
            case .email:
                let res = try await store.fetchEmails()
                emailUnread = res.unread
                rows = res.rows
            case .schedule:
                rows = try await store.fetchScheduleEvents()
            case .meeting:
                rows = try await store.fetchMeetingEvents()
            case .cloudDrive, .createDoc:
                rows = []
            }
        } catch {
            errorMsg = error.localizedDescription
        }
    }

    private func openMobileWeb(path: String? = nil, customTitle: String? = nil) {
        let p = path ?? route.mobileURLPath
        let url: URL? = p.hasPrefix("http") ? URL(string: p) : URL(string: p, relativeTo: OANet.oaBase)
        if let url {
            webSheet = OAWebSheetItem(title: customTitle ?? title, url: url)
        }
    }
}

struct OAWebContainerView: View {
    let title: String
    let targetURL: URL
    @State private var currentURL: URL?
    @State private var isLoading = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title).font(AppFont.f(13, .semibold)).lineLimit(1)
                if isLoading { ProgressView().controlSize(.small) }
                Spacer()
                if let url = currentURL ?? Optional(targetURL) {
                    Button {
                        PlatformActions.openURL(url)
                    } label: {
                        Label("浏览器打开", systemImage: "safari")
                            .font(AppFont.f(12))
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PlatformColor.cardBg)

            Divider()

            OAWebRepresentable(url: targetURL, isLoading: $isLoading, currentURL: $currentURL)
        }
        #if os(iOS)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#if os(macOS)
private struct OAWebRepresentable: NSViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    func makeCoordinator() -> OAWebCoordinator {
        OAWebCoordinator(isLoading: $isLoading, currentURL: $currentURL)
    }

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        Task { @MainActor in
            await OANet.syncCookiesToWebStore()
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#else
private struct OAWebRepresentable: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    func makeCoordinator() -> OAWebCoordinator {
        OAWebCoordinator(isLoading: $isLoading, currentURL: $currentURL)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        Task { @MainActor in
            await OANet.syncCookiesToWebStore()
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#endif

private final class OAWebCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    init(isLoading: Binding<Bool>, currentURL: Binding<URL?>) {
        _isLoading = isLoading
        _currentURL = currentURL
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentURL = webView.url
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }
}

// MARK: - macOS 侧栏 OA 详情容器

struct OAMacDetailContainer: View {
    let destination: OADestination
    @ObservedObject var store: OAStore
    @State private var navPath: [OAWorkbenchItem] = []

    var body: some View {
        NavigationStack(path: $navPath) {
            rootContent
                .navigationDestination(for: OAWorkbenchItem.self) { item in
                    OAModuleDetailView(title: item.title, route: item.route, store: store)
                }
        }
        .onChange(of: destination) { _, _ in
            navPath.removeAll()
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch destination {
        case .chat:
            OAChatWorkspaceView(store: store)
        case .messages:
            OAMessagesView(store: store) {
                if let todo = OAWorkbenchItem.allItems.first(where: { $0.id == "doing" }) {
                    navPath.append(todo)
                }
            }
        case .workbench:
            OAWorkbenchView(store: store) { item in
                navPath.append(item)
            }
        case .todo:
            OAModuleDetailView(title: "待办事宜", route: .workflow(.doing), store: store)
        case .contacts:
            OAContactsView(store: store)
        case .myDepartment:
            OAMyDepartmentView(store: store)
        case .orgTree:
            OAOrgTreeView(store: store)
        }
    }
}
