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
        case chat = "信息"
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
            VStack(spacing: 0) {
                iosPinnedSearchBar
                Group {
                    if mobileSegment == .chat {
                        iosConversationList
                    } else {
                        OAContactsView(store: store, externalSearchText: $searchText)
                            .environment(\.oaStartDirectChat) { conv in
                                mobileSegment = .chat
                                pushedConv = conv
                            }
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: mobileSegment) { _, _ in
                searchText = ""
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await chat.ensureConnectedAndRefresh() }
                    } label: {
                        Image(systemName: chat.isConnected ? "checkmark" : "exclamationmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(
                                chat.isConnected
                                    ? Color.green
                                    : (chat.isConnecting ? Color.yellow : Color.red)
                            )
                    }
                    .accessibilityLabel(chat.isConnected ? "已连接" : (chat.isConnecting ? "连接中" : "未连接，点击重连"))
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
        .navigationTitle(mobileSegment == .chat ? "信息" : "通讯录")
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
                                } label: {
                                    OAConversationListRow(conv: conv, store: store, onlineState: conv.isGroup ? .offline : store.chat.onlineState(for: conv.id), isSelected: active)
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

    #if os(iOS)
    private var iosPinnedSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(
                mobileSegment == .chat ? "搜索同事 / 消息" : "搜索姓名 / 部门 / 手机号…",
                text: $searchText
            )
            .font(AppFont.f(14.5))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(Color(uiColor: .systemGroupedBackground))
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
                        OAConversationListRow(conv: conv, store: store, onlineState: conv.isGroup ? .offline : store.chat.onlineState(for: conv.id), isSelected: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .refreshable {
            await Task { @MainActor in
                await chat.ensureConnectedAndRefresh()
            }.value
        }
    }
}

// MARK: - OA 待办与消息通知视图（系统待办与 MsgCenter 分类通知）

struct OAMessagesView: View {
    @ObservedObject var store: OAStore
    var onOpenTodo: () -> Void
    var onOpenItem: ((OAWorkbenchItem) -> Void)? = nil

    private enum MessageFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case unread = "仅未读"
        case workflow = "流程"
        case other = "邮件与办公"
        var id: String { rawValue }
    }

    @State private var searchText = ""
    @State private var activeFilter: MessageFilter = .all
    @State private var selectedTodoRow: OATableRow?
    @State private var sheetItem: OAWorkbenchItem?
    @State private var webSheet: OAWebSheetItem?

    private var filteredGroups: [OAMessageGroupItem] {
        var base = store.msgGroups
        switch activeFilter {
        case .all:
            break
        case .unread:
            base = base.filter { $0.count > 0 }
        case .workflow:
            base = base.filter { matchesWorkflow($0.title) }
        case .other:
            base = base.filter { !matchesWorkflow($0.title) }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        noticesList
            .task {
                await store.loadOverview()
            }
            .sheet(item: $selectedTodoRow) { row in
                OARowDetailSheet(
                    store: store,
                    itemId: "doing",
                    title: row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]),
                    moduleTitle: "待办事宜",
                    row: row,
                    onOpenWeb: { customURL in
                        let target = customURL ?? oaWorkflowDeepLink(row)
                        selectedTodoRow = nil
                        webSheet = OAWebSheetItem(title: row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]), url: target)
                    },
                    onActionCompleted: {
                        Task { await store.refreshCountsAndMessages() }
                    }
                )
            }
            .sheet(item: $sheetItem) { item in
                NavigationStack {
                    OAModuleDetailView(title: item.title, route: item.route, store: store)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { sheetItem = nil }
                            }
                        }
                }
                .desktopMinFrame(width: 720, height: 560)
            }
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

    private var noticesList: some View {
        List {
            Section {
                OAFilterChipsBar(
                    options: MessageFilter.allCases.map(\.rawValue),
                    selected: Binding(
                        get: { activeFilter.rawValue },
                        set: { val in activeFilter = MessageFilter(rawValue: val) ?? .all }
                    ),
                    tint: .pink
                )
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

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

            if !store.recentTodoItems.isEmpty && (activeFilter == .all || activeFilter == .unread || activeFilter == .workflow) {
                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                let todos = q.isEmpty ? store.recentTodoItems : store.recentTodoItems.filter {
                    FuzzySearch.matches(q, in: [
                        $0.firstValue(for: ["requestname", "requestnamenew", "workflowname"]),
                        $0.firstValue(for: ["creater", "creatername", "creator"]),
                    ])
                }
                if !todos.isEmpty {
                    Section("最新待办动态") {
                        ForEach(todos) { row in
                            Button {
                                selectedTodoRow = row
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]))
                                            .font(AppFont.f(13.5, .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        let meta = [
                                            row.firstValue(for: ["creater", "creatername", "creator"]),
                                            row.firstValue(for: ["currentnodename", "workflowname"]),
                                            row.firstValue(for: ["createdate", "receivedate"]),
                                        ].filter { !$0.isEmpty }.joined(separator: " · ")
                                        if !meta.isEmpty {
                                            Text(meta)
                                                .font(AppFont.f(11.5))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Section("未读与通知分类（点击进入对应模块）") {
                if filteredGroups.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary.opacity(0.45))
                        Text(activeFilter == .unread ? "当前没有未读分类" : "暂无匹配的消息通知")
                            .font(AppFont.f(13))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(filteredGroups) { item in
                        let target = workbenchItem(for: item.title)
                        Button {
                            if let onOpenItem {
                                onOpenItem(target)
                            } else {
                                sheetItem = target
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: target.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(target.tint)
                                    .frame(width: 28, height: 28)
                                    .background(target.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(AppFont.f(13.5, .medium))
                                        .foregroundStyle(.primary)
                                    Text("点击打开「\(target.title)」")
                                        .font(AppFont.f(11))
                                        .foregroundStyle(.secondary)
                                }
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
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索消息与通知分类…")
        .refreshable {
            await store.refreshCountsAndMessages()
        }
    }

    private func matchesWorkflow(_ title: String) -> Bool {
        ["流程", "待办", "审批", "督办", "抄送", "代理"].contains { title.contains($0) }
    }

    private func workbenchItem(for groupTitle: String) -> OAWorkbenchItem {
        let lower = groupTitle.lowercased()
        let id: String
        if lower.contains("邮件") || lower.contains("email") || lower.contains("mail") {
            id = "email"
        } else if lower.contains("新闻") || lower.contains("公告") || lower.contains("news") {
            id = "news"
        } else if lower.contains("文档") || lower.contains("doc") {
            id = "docs"
        } else if lower.contains("协作") || lower.contains("cowork") {
            id = "cowork"
        } else if lower.contains("日程") || lower.contains("plan") {
            id = "schedule"
        } else if lower.contains("会议") || lower.contains("meeting") {
            id = "meeting"
        } else if lower.contains("督办") {
            id = "supervise"
        } else if lower.contains("抄送") {
            id = "copy"
        } else if lower.contains("代理") {
            id = "proxy"
        } else if lower.contains("已办") {
            id = "done"
        } else if lower.contains("我的请求") {
            id = "mine"
        } else {
            id = "doing"
        }
        return OAWorkbenchItem.allItems.first(where: { $0.id == id }) ?? OAWorkbenchItem.allItems[0]
    }

    private func oaWorkflowDeepLink(_ row: OATableRow) -> URL {
        let reqId = row.firstValue(for: ["requestid", "requestId"])
        if !reqId.isEmpty,
           let u = URL(string: "\(OANet.oaBase.absoluteString)/spa/workflow/static4mobile/index.html#/req?requestid=\(reqId)") {
            return u
        }
        return URL(string: "\(OANet.oaBase.absoluteString)/spa/workflow/static4mobile/index.html#/center/doing") ?? OANet.oaBase
    }
}

private struct OAConversationListRow: View {
    let conv: OAChatConversation
    @ObservedObject var store: OAStore
    let onlineState: OAOnlineState
    let isSelected: Bool
    @State private var avatarImg: PlatformImage?

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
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

                if !conv.isGroup && onlineState.isOnline {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(PlatformColor.cardBg, lineWidth: 1.5))
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(conv.title)
                        .font(AppFont.f(13, .semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .lineLimit(1)
                    if !conv.isGroup && onlineState.isOnline {
                        Text(onlineState.shortLabel)
                            .font(AppFont.f(9.5, .medium))
                            .foregroundStyle(isSelected ? .white.opacity(0.95) : Color.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                (isSelected ? Color.white.opacity(0.22) : Color.green.opacity(0.12)),
                                in: Capsule()
                            )
                    }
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

/// 经典 Apple iMessage 曲线尾标气泡形状
private struct iMessageBubbleShape: Shape {
    let isMine: Bool
    let hasTail: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let tail: CGFloat = 5
        let bodyRect = CGRect(
            x: isMine ? 0 : tail,
            y: 0,
            width: max(12, w - tail),
            height: h
        )
        let r = min(18, min(bodyRect.width, bodyRect.height) / 2)

        guard hasTail else {
            return Path(roundedRect: bodyRect, cornerRadius: r, style: .continuous)
        }

        // 先按右侧发出的气泡绘制，再在左侧接收时水平镜像
        let bw = bodyRect.width
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: bw - r, y: 0))
        p.addQuadCurve(to: CGPoint(x: bw, y: r), control: CGPoint(x: bw, y: 0))
        p.addLine(to: CGPoint(x: bw, y: max(r, h - 14)))
        // 右下柔和弧形尾标
        p.addCurve(
            to: CGPoint(x: bw + tail, y: h),
            control1: CGPoint(x: bw, y: h - 4),
            control2: CGPoint(x: bw + tail * 0.7, y: h - 0.5)
        )
        p.addCurve(
            to: CGPoint(x: bw - 9, y: h - 2),
            control1: CGPoint(x: bw + 1, y: h + 0.5),
            control2: CGPoint(x: bw - 4, y: h - 0.5)
        )
        p.addQuadCurve(
            to: CGPoint(x: max(r, bw - 18), y: h),
            control: CGPoint(x: bw - 13, y: h)
        )
        p.addLine(to: CGPoint(x: r, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - r), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: 0, y: 0))
        p.closeSubpath()

        if !isMine {
            let mirror = CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -w, y: 0)
            return p.applying(mirror)
        }
        return p
    }
}

/// 边缘对齐横向填满整条容器宽度的 GPU 声波轨道（零留白，精确还原 iOS 26 短信音轨）
private struct AudioWaveformTrackView: View {
    enum Mode {
        case liveScrolling      // 录音中：取末尾 barCount 个样本，静默为红点，说话时实时右向左滚动
        case resampledProgress  // 试听/气泡：整段波形重采样铺满整条宽度，按 progress 从左向右点亮
    }

    let samples: [CGFloat]
    let mode: Mode
    let progress: Double
    let isPlaying: Bool
    let activeColor: Color
    let inactiveColor: Color
    var barWidth: CGFloat = 2.0
    var gap: CGFloat = 2.5
    var minBarHeight: CGFloat = 2.5

    var body: some View {
        Canvas { context, size in
            guard size.width > 4, size.height > 4 else { return }
            let pitch = barWidth + gap
            let barCount = max(10, Int(floor((size.width + gap) / pitch)))
            let totalW = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * gap
            let startX = (size.width - totalW) / 2.0
            let maxH = max(minBarHeight, size.height - 2)

            let levels: [CGFloat]
            switch mode {
            case .liveScrolling:
                if samples.count >= barCount {
                    levels = Array(samples.suffix(barCount))
                } else {
                    levels = Array(repeating: CGFloat(0.06), count: barCount - samples.count) + samples
                }
            case .resampledProgress:
                levels = OAVoiceRecorder.resampleBars(samples, targetCount: barCount)
            }

            for i in 0..<barCount {
                let lvl = max(0.06, min(1.0, levels[i]))
                let h = max(minBarHeight, lvl * maxH)
                let x = startX + CGFloat(i) * pitch
                let y = (size.height - h) / 2.0
                let rect = CGRect(x: x, y: y, width: barWidth, height: h)
                let path = Path(roundedRect: rect, cornerRadius: barWidth / 2.0)

                let color: Color
                switch mode {
                case .liveScrolling:
                    color = lvl > 0.11 ? activeColor : inactiveColor
                case .resampledProgress:
                    let pos = Double(i + 1) / Double(barCount)
                    color = (isPlaying && pos <= progress) ? activeColor : inactiveColor
                }
                context.fill(path, with: .color(color))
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
    @State private var showMorePanel = false
    @State private var isRecordingSession = false
    @State private var isHoldingAudioTouch = false
    @State private var audioTouchDownAt: Date? = nil
    @State private var isCancelVoiceDrag = false
    @State private var recordedPreview: (url: URL, duration: Int, bars: [CGFloat])? = nil
    @State private var replyingToMessage: OAChatMessage? = nil
    @State private var peerContactSheet: OAContactPerson? = nil
    @State private var loadingPeerContact = false
    @State private var showTeacherTimetable = false
    @State private var pendingScrollTargetId: String? = nil

    private static let iMessageBlue = Color(red: 0.0, green: 0.478, blue: 1.0)

    /// 实时同步最新会话元数据（保证在线状态、工作状态「学习中」、头像变化即时刷新）
    private var liveConversation: OAChatConversation {
        chat.conversations.first(where: { $0.id == conversation.id }) ?? conversation
    }

    private var messages: [OAChatMessage] {
        chat.messagesByPeer[conversation.id] ?? []
    }

    private var isAudioRecordingUI: Bool {
        isRecordingSession || isHoldingAudioTouch || voiceRecorder.isRecording
    }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var lastOutgoingId: String? {
        messages.last(where: { $0.fromUserId == chat.currentUserId && !$0.isSystemBannerMessage })?.id
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if messages.isEmpty && chat.loadingHistoryPeerId != conversation.id {
                        Text("OA 即时消息 · 给 \(liveConversation.title) 发条信息吧")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 32)
                    }

                    ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                        let prevMsg = idx > 0 ? messages[idx - 1] : nil
                        let nextMsg = idx + 1 < messages.count ? messages[idx + 1] : nil
                        let isMine = msg.fromUserId == chat.currentUserId
                        let showTimeDivider = shouldShowTimestamp(current: msg, previous: prevMsg)
                        let sameSenderNext = nextMsg != nil
                            && !nextMsg!.isSystemBannerMessage
                            && nextMsg!.fromUserId == msg.fromUserId
                            && !shouldShowTimestamp(current: nextMsg!, previous: msg)
                        let isLastInRun = !sameSenderNext
                        let topPad: CGFloat = showTimeDivider ? 10 : ((prevMsg != nil && !prevMsg!.isSystemBannerMessage && prevMsg?.fromUserId == msg.fromUserId) ? 3 : 10)

                        VStack(spacing: 0) {
                            if showTimeDivider {
                                Text(iMessageDividerTimestamp(msg.sendTimeMs))
                                    .font(AppFont.f(11.5, .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, idx == 0 ? 2 : 12)
                                    .padding(.bottom, 8)
                            }

                            if msg.isWithdrawMessage || msg.isDeletedMessage {
                                HStack {
                                    Spacer()
                                    Text(withdrawBannerText(for: msg))
                                        .font(AppFont.f(11.5))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                    Spacer()
                                }
                                .padding(.top, 10)
                            } else if msg.isShakeMessage || msg.isNoShakeHint {
                                HStack {
                                    Spacer()
                                    HStack(spacing: 5) {
                                        Image(systemName: msg.isNoShakeHint ? "exclamationmark.circle" : "iphone.radiowaves.left.and.right")
                                            .font(.system(size: 11))
                                        Text(
                                            msg.isNoShakeHint
                                                ? msg.content
                                                : (isMine ? "您发送了一个窗口抖动" : "\(liveConversation.title) 给您发送了一个窗口抖动")
                                        )
                                    }
                                    .font(AppFont.f(11.5))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                    Spacer()
                                }
                                .padding(.top, 10)
                            } else {
                                HStack(alignment: .bottom, spacing: 6) {
                                    if isMine { Spacer(minLength: 44) }

                                    VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
                                        if !msg.replyMsgId.isEmpty {
                                            quotedReferencePill(replyMsgId: msg.replyMsgId, isMine: isMine)
                                        }

                                        HStack(alignment: .center, spacing: 6) {
                                            messageBubbleContent(msg: msg, isMine: isMine, isLastInRun: isLastInRun)

                                            if isMine && msg.sendError != nil {
                                                Image(systemName: "exclamationmark.circle")
                                                    .font(.system(size: 19, weight: .regular))
                                                    .foregroundStyle(.red)
                                            }
                                        }

                                        if chat.withdrawingMsgIds.contains(msg.id) {
                                            HStack(spacing: 4) {
                                                ProgressView()
                                                    .controlSize(.mini)
                                                Text("正在验证撤回…")
                                                    .font(AppFont.f(11))
                                                    .foregroundStyle(.secondary)
                                            }
                                            .padding(.horizontal, 6)
                                        } else if msg.isSending {
                                            Text("正在发送…")
                                                .font(AppFont.f(11))
                                                .foregroundStyle(.secondary)
                                                .padding(.trailing, 6)
                                        } else if let err = msg.sendError {
                                            Text(err.isEmpty ? "尚未送达" : err)
                                                .font(AppFont.f(11))
                                                .foregroundStyle(.red)
                                                .padding(.trailing, 6)
                                        } else if isMine && !conversation.isGroup && msg.id == lastOutgoingId {
                                            Text(msg.peerHasRead ? "已读" : "已送达")
                                                .font(AppFont.f(11, .medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.trailing, 6)
                                        }
                                    }

                                    if !isMine { Spacer(minLength: 44) }
                                }
                                .padding(.top, topPad)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity
                                ))
                            }
                        }
                        .id(msg.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .background(iMessageCanvasBackground)
            .onChange(of: messages.last?.id) { _, lastId in
                guard let lastId else { return }
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    proxy.scrollTo(lastId, anchor: .bottom)
                }
            }
            .onChange(of: pendingScrollTargetId) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(target, anchor: .center)
                }
                pendingScrollTargetId = nil
            }
            .onAppear {
                if let last = messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
        #if os(macOS)
        .safeAreaInset(edge: .top, spacing: 0) {
            macThreadHeader
        }
        #else
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                iosThreadHeaderPrincipal
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if !conversation.isGroup {
                        Button {
                            openPeerContactProfile()
                        } label: {
                            Label("查看个人信息", systemImage: "person.crop.circle")
                        }

                        Button {
                            showTeacherTimetable = true
                        } label: {
                            Label("查看该老师课表", systemImage: "calendar")
                        }

                        Button {
                            PlatformPasteboard.copy(liveConversation.title)
                        } label: {
                            Label("复制姓名", systemImage: "doc.on.doc")
                        }

                        if chat.secretRecallUnlocked {
                            let isAutoWithdrawOn = chat.isAutoWithdrawEnabled(for: conversation.id)
                            Button {
                                chat.toggleAutoWithdraw(for: conversation.id)
                            } label: {
                                Label(
                                    isAutoWithdrawOn ? "关闭鬼畜撤回模式" : "开启鬼畜撤回模式（仅对此人）",
                                    systemImage: isAutoWithdrawOn ? "bolt.slash.fill" : "bolt.fill"
                                )
                            }
                        }

                        Divider()

                        Button {
                            chat.sendReadReceipts.toggle()
                        } label: {
                            Label(
                                chat.sendReadReceipts ? "已读回执：开启（点击关闭）" : "已读回执：关闭（点击开启）",
                                systemImage: chat.sendReadReceipts ? "eye.fill" : "eye.slash.fill"
                            )
                        }
                    }
                    Button {
                        Task { await chat.loadHistory(for: conversation) }
                    } label: {
                        Label("刷新历史记录", systemImage: "arrow.clockwise")
                    }
                } label: {
                    if chat.loadingHistoryPeerId == conversation.id || loadingPeerContact {
                        ProgressView()
                    } else {
                        Image(systemName: "ellipsis")
                    }
                }
            }
        }
        #endif
        .oaContactSheet($peerContactSheet, store: store)
        .sheet(isPresented: $showTeacherTimetable) {
            teacherTimetableSheetContent
        }
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                #if os(iOS)
                if !conversation.isGroup && chat.isAutoWithdrawEnabled(for: conversation.id) {
                    Button {
                        chat.toggleAutoWithdraw(for: conversation.id)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("鬼畜撤回中 · 点此关闭")
                                .font(AppFont.f(11.5, .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.orange, in: Capsule())
                        .shadow(color: Color.black.opacity(0.12), radius: 5, y: 2)
                    }
                    .buttonStyle(.plain)
                }
                #endif

                if let toast = chat.transientNotice, !toast.isEmpty {
                    Text(toast)
                        .font(AppFont.f(12.5, .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.7)
                        )
                        .shadow(color: Color.black.opacity(0.10), radius: 8, y: 3)
                        .allowsHitTesting(false)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let err = chat.errorMessage, !err.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(AppFont.f(12.5, .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(3)
                        Spacer(minLength: 4)
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                chat.errorMessage = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.8)
                    )
                    .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.top, 8)
            .animation(.easeInOut(duration: 0.22), value: chat.transientNotice)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            appleMessagesComposerBar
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
            isRecordingSession = false
            isHoldingAudioTouch = false
            isCancelVoiceDrag = false
            audioTouchDownAt = nil
            if voiceRecorder.isRecording {
                _ = voiceRecorder.stopRecording(cancel: true)
            }
            if let preview = recordedPreview {
                try? FileManager.default.removeItem(at: preview.url)
                recordedPreview = nil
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
    private var teacherTimetableSheetContent: some View {
        #if os(macOS)
        LookupView(
            initialKind: .teacher,
            initialName: liveConversation.title,
            autoQuery: true,
            onDismiss: { showTeacherTimetable = false }
        )
        .frame(minWidth: 780, idealWidth: 940, minHeight: 560, idealHeight: 680)
        #else
        IOSLookupView(
            initialKind: .teacher,
            initialName: liveConversation.title,
            autoQuery: true,
            onDismiss: { showTeacherTimetable = false }
        )
        #endif
    }

    private var iMessageCanvasBackground: Color {
        #if os(iOS)
        return Color(UIColor.systemBackground)
        #else
        return Color(nsColor: .windowBackgroundColor)
        #endif
    }

    private var iMessageReceivedBubbleColor: Color {
        #if os(iOS)
        return Color(UIColor.systemGray5)
        #else
        return Color.primary.opacity(0.09)
        #endif
    }

    private func isTeacherPosition(_ position: String) -> Bool {
        let p = position.trimmingCharacters(in: .whitespacesAndNewlines)
        return p.contains("教师") || p.contains("老师") || p.contains("讲师")
            || p.contains("教授") || p.contains("辅导员") || p.contains("教研")
    }

    /// 统一的聊天顶部双行抬头（无头像）：
    /// 第一行：[教师图标] 姓名 [手机在线图标][电脑在线图标]
    /// 第二行：个人状态（如「学习中」）或 在线/离线
    private func threadHeaderStack(alignment: HorizontalAlignment) -> some View {
        let conv = liveConversation
        let online = conv.isGroup ? OAOnlineState.offline : chat.onlineState(for: conv.id)
        let statusLine: String = {
            if !conv.workStatus.isEmpty { return conv.workStatus }
            if conv.isGroup { return "群聊" }
            return online.isOnline ? "在线" : "离线"
        }()

        return VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 5) {
                if !conv.isGroup && isTeacherPosition(conv.position) {
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Self.iMessageBlue)
                }

                Text(conv.title)
                    .font(AppFont.f(15, .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !conv.isGroup && online.isOnline {
                    HStack(spacing: 3) {
                        if online == .mobile || online == .both {
                            Image(systemName: "iphone")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.green)
                        }
                        if online == .pc || online == .both {
                            Image(systemName: "laptopcomputer")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            Text(statusLine)
                .font(AppFont.f(11))
                .foregroundStyle(
                    !conv.workStatus.isEmpty
                        ? Color.secondary
                        : (online.isOnline ? Color.green : Color.secondary)
                )
                .lineLimit(1)
        }
    }

    #if os(iOS)
    private var iosThreadHeaderPrincipal: some View {
        threadHeaderStack(alignment: .center)
    }
    #endif

    #if os(macOS)
    private var macThreadHeader: some View {
        let isAutoWithdrawOn = chat.secretRecallUnlocked && !conversation.isGroup && chat.isAutoWithdrawEnabled(for: conversation.id)
        return HStack(spacing: 10) {
            threadHeaderStack(alignment: .leading)
            Spacer()
            if chat.loadingHistoryPeerId == conversation.id || loadingPeerContact {
                ProgressView().scaleEffect(0.75)
            }
            if isAutoWithdrawOn {
                Button {
                    chat.toggleAutoWithdraw(for: conversation.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("鬼畜撤回中")
                            .font(AppFont.f(11, .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.orange, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("已对 \(liveConversation.title) 开启鬼畜撤回模式（对方每发消息自动撤回），点击立即关闭")
            }
            Menu {
                if !conversation.isGroup {
                    Button {
                        openPeerContactProfile()
                    } label: {
                        Label("查看个人信息", systemImage: "person.crop.circle")
                    }

                    Button {
                        showTeacherTimetable = true
                    } label: {
                        Label("查看该老师课表", systemImage: "calendar")
                    }

                    Button {
                        PlatformPasteboard.copy(liveConversation.title)
                    } label: {
                        Label("复制姓名", systemImage: "doc.on.doc")
                    }

                    if chat.secretRecallUnlocked {
                        Button {
                            chat.toggleAutoWithdraw(for: conversation.id)
                        } label: {
                            Label(
                                isAutoWithdrawOn ? "关闭鬼畜撤回模式" : "开启鬼畜撤回模式（仅对此人）",
                                systemImage: isAutoWithdrawOn ? "bolt.slash.fill" : "bolt.fill"
                            )
                        }
                    }

                    Divider()

                    Button {
                        chat.sendReadReceipts.toggle()
                    } label: {
                        Label(
                            chat.sendReadReceipts ? "已读回执：开启（点击关闭）" : "已读回执：关闭（点击开启）",
                            systemImage: chat.sendReadReceipts ? "eye.fill" : "eye.slash.fill"
                        )
                    }
                }
                Button {
                    Task { await chat.loadHistory(for: conversation) }
                } label: {
                    Label("刷新历史记录", systemImage: "arrow.clockwise")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 15, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("聊天菜单")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        // 用 Rectangle 画底部横线：HStack 上直接 overlay(Divider()) 会继承水平轴，变成居中竖线
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 0.5)
        }
    }
    #endif

    // MARK: - 1:1 复刻 iOS 26 Apple iMessage 底部悬浮液态玻璃输入栏与三态语音流
    private var appleMessagesComposerBar: some View {
        VStack(spacing: 8) {
            if let recErr = voiceRecorder.lastError, !recErr.isEmpty {
                Text(recErr)
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .adaptiveFloatingGlass(in: Capsule(), tint: Color.red.opacity(0.10), interactive: false)
            }

            if let replyMsg = replyingToMessage {
                HStack(spacing: 8) {
                    Capsule()
                        .fill(Self.iMessageBlue)
                        .frame(width: 3, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("回复 \(replyMsg.fromUserId == chat.currentUserId ? "我" : liveConversation.title)")
                            .font(AppFont.f(11, .semibold))
                            .foregroundStyle(Self.iMessageBlue)
                        Text(replyMsg.content)
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            replyingToMessage = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .adaptiveFloatingGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: false)
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showMorePanel {
                appleMessagesPlusDrawer
                    .adaptiveFloatingGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // ZStack 保持右侧手势宿主在长按期间永不销毁，确保长按/轻点都能零延迟平滑变粗进入录音
            ZStack(alignment: .trailing) {
                AdaptiveGlassContainer(spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        if let preview = recordedPreview {
                            // State 3（未发送前保持 54pt 粗胶囊）：左侧独立 ✕ 圆钮 + 右侧一体化 54pt 粗试听胶囊（播放 / 铺满横向音轨 / 时长 / 内嵌蓝箭头）
                            Button {
                                #if os(iOS)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                #endif
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                    if chat.playingVoiceMsgId == "__preview__" {
                                        chat.stopVoicePlayback()
                                    }
                                    try? FileManager.default.removeItem(at: preview.url)
                                    recordedPreview = nil
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .frame(width: 44, height: 44)
                                    .adaptiveFloatingGlass(in: Circle(), interactive: true)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))

                            appleMessagesPreviewPill(preview)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.90, anchor: .trailing).combined(with: .opacity),
                                    removal: .scale(scale: 0.94, anchor: .trailing).combined(with: .opacity)
                                ))
                        } else if isAudioRecordingUI {
                            // State 2（录音中变粗至 54pt）：纯净液态玻璃粗胶囊 · 100% 横向铺满红色声波 + 红计时 + 浅粉圆底红方块停止钮
                            appleMessagesRecordingPill
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.86, anchor: .trailing).combined(with: .opacity),
                                    removal: .scale(scale: 0.94, anchor: .trailing).combined(with: .opacity)
                                ))
                        } else {
                            // State 1（默认输入态 40pt 细胶囊）：左悬浮 + 圆钮 · 右悬浮输入胶囊
                            Button {
                                #if os(iOS)
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                #endif
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                    showMorePanel.toggle()
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 18, weight: .regular))
                                    .foregroundStyle(.primary)
                                    .rotationEffect(.degrees(showMorePanel ? 45 : 0))
                                    .frame(width: 40, height: 40)
                                    .adaptiveFloatingGlass(in: Circle(), interactive: true)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))

                            HStack(alignment: .bottom, spacing: 6) {
                                TextField("信息", text: $draft, axis: .vertical)
                                    .textFieldStyle(.plain)
                                    .font(AppFont.f(16))
                                    .lineLimit(1...5)
                                    .padding(.leading, 16)
                                    .padding(.vertical, 9)
                                    .onSubmit {
                                        #if os(macOS)
                                        submit()
                                        #endif
                                    }
                                    .onTapGesture {
                                        if showMorePanel {
                                            withAnimation(.easeOut(duration: 0.16)) { showMorePanel = false }
                                        }
                                    }

                                if !trimmedDraft.isEmpty {
                                    Button {
                                        submit()
                                    } label: {
                                        Circle()
                                            .fill(Self.iMessageBlue)
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                Image(systemName: "arrow.up")
                                                    .font(.system(size: 14.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.trailing, 5)
                                    .padding(.bottom, 5)
                                    .transition(.scale.combined(with: .opacity))
                                } else {
                                    appleMessagesAudioIconVisual
                                        .padding(.trailing, 6)
                                        .padding(.bottom, 5)
                                }
                            }
                            .frame(minHeight: 40)
                            .adaptiveFloatingGlass(in: RoundedRectangle(cornerRadius: 21, style: .continuous), interactive: true)
                        }
                    }
                }

                // 持久手势热区：在空闲态覆盖右侧波形符号，长按开始后继续驻留视图树直到松手，彻底解决长按被中断问题
                if trimmedDraft.isEmpty && recordedPreview == nil && (!isAudioRecordingUI || isHoldingAudioTouch) {
                    persistentAudioGestureHitTarget
                }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.78), value: isAudioRecordingUI)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: recordedPreview != nil)
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 8)
        }
    }

    private var appleMessagesAudioIconVisual: some View {
        Image(systemName: "waveform")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 34, height: 30)
            .contentShape(Rectangle())
    }

    /// 持久驻留的语音触发热区（iOS 同时支持长按变粗录音松手进入粗试听态 + 轻点进入粗录音态；macOS 点击开录）
    @ViewBuilder
    private var persistentAudioGestureHitTarget: some View {
        #if os(macOS)
        Button {
            startVoiceRecordingSession()
        } label: {
            Color.clear
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("点击开始录制语音消息")
        #else
        Color.clear
            .frame(width: 46, height: isAudioRecordingUI ? 54 : 40)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isHoldingAudioTouch {
                            if !OAVoiceRecorder.hasImmediatePermission {
                                Task { _ = await voiceRecorder.requestPermissionIfNeeded() }
                                return
                            }
                            audioTouchDownAt = Date()
                            isCancelVoiceDrag = false
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                isHoldingAudioTouch = true
                                showMorePanel = false
                                isRecordingSession = true
                            }
                            startVoiceRecordingSession()
                        }
                        let shouldCancel = value.translation.width < -72 || value.translation.height < -60
                        if shouldCancel != isCancelVoiceDrag {
                            isCancelVoiceDrag = shouldCancel
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                    }
                    .onEnded { value in
                        let holdDuration = Date().timeIntervalSince(audioTouchDownAt ?? Date())
                        let shouldCancel = isCancelVoiceDrag || value.translation.width < -72 || value.translation.height < -60
                        isHoldingAudioTouch = false
                        isCancelVoiceDrag = false
                        audioTouchDownAt = nil

                        if shouldCancel {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                isRecordingSession = false
                            }
                            _ = voiceRecorder.stopRecording(cancel: true)
                            UINotificationFeedbackGenerator().notificationOccurred(.warning)
                        } else if holdDuration >= 0.30 {
                            // 长按松手：停录并直接进入 54pt 粗试听确认态（未发送前保持粗胶囊，点蓝箭头发送 / ✕ 取消）
                            finishRecordingIntoPreview()
                        }
                        // 轻点（< 0.30s）：保持在 54pt 粗录音态，等待点击右侧红方块停止钮
                    }
            )
        #endif
    }

    private func startVoiceRecordingSession() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
        if chat.playingVoiceMsgId != nil {
            chat.stopVoicePlayback()
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            showMorePanel = false
            isRecordingSession = true
        }
        Task { @MainActor in
            let ok = await voiceRecorder.startRecording { url, dur, bars in
                withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                    isRecordingSession = false
                    recordedPreview = (url, dur, bars)
                }
            }
            if !ok {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                    isRecordingSession = false
                    isHoldingAudioTouch = false
                }
            }
        }
    }

    private func finishRecordingIntoPreview() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        let res = voiceRecorder.stopRecording(cancel: false)
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
            isRecordingSession = false
            if let res {
                recordedPreview = (res.url, res.duration, res.bars)
            }
        }
    }

    private var appleMessagesRecordingPill: some View {
        HStack(spacing: 10) {
            if isCancelVoiceDrag {
                Spacer()
                Text("松开取消录音")
                    .font(AppFont.f(14, .semibold))
                    .foregroundStyle(.red)
                Spacer()
            } else {
                // 100% 横向铺满整条轨道宽度的细腻红色滚动声波（静默淡红点，说话上下对称跃动）
                AudioWaveformTrackView(
                    samples: voiceRecorder.meterLevels,
                    mode: .liveScrolling,
                    progress: 0,
                    isPlaying: false,
                    activeColor: Color.red.opacity(0.92),
                    inactiveColor: Color.red.opacity(0.32),
                    barWidth: 2.0,
                    gap: 2.5,
                    minBarHeight: 2.5
                )
                .frame(maxWidth: .infinity)
                .frame(height: 28)

                Text(formatVoiceDuration(voiceRecorder.elapsedSeconds))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.red)
                    .monospacedDigit()
            }

            // 右侧：淡粉圆底 + 实心红方块停止钮（点击进入 54pt 粗试听胶囊）
            Button {
                finishRecordingIntoPreview()
            } label: {
                Circle()
                    .fill(Color.red.opacity(0.14))
                    .frame(width: 36, height: 36)
                    .overlay {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.red)
                            .frame(width: 11, height: 11)
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 18)
        .padding(.trailing, 9)
        .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54)
        .adaptiveFloatingGlass(
            in: Capsule(),
            tint: isCancelVoiceDrag ? Color.red.opacity(0.16) : nil,
            interactive: true
        )
    }

    private func appleMessagesPreviewPill(_ preview: (url: URL, duration: Int, bars: [CGFloat])) -> some View {
        let isPlayingPreview = chat.playingVoiceMsgId == "__preview__"
        let progress = isPlayingPreview ? chat.playingVoiceProgress : 0
        let displaySec = isPlayingPreview ? Int(chat.playingVoiceCurrentTime) : preview.duration

        return HStack(spacing: 10) {
            // 左：播放 / 暂停键
            Button {
                chat.togglePlayPreviewAudio(url: preview.url)
            } label: {
                Image(systemName: isPlayingPreview ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            // 中：100% 横向铺满整条轨道的真实波形（播放时从左向右实时由灰扫黑）
            AudioWaveformTrackView(
                samples: preview.bars,
                mode: .resampledProgress,
                progress: progress,
                isPlaying: isPlayingPreview,
                activeColor: Color.primary,
                inactiveColor: Color.primary.opacity(0.28),
                barWidth: 2.0,
                gap: 2.5,
                minBarHeight: 2.5
            )
            .frame(maxWidth: .infinity)
            .frame(height: 28)

            // 右中：时长（静置显示 + 0:03，播放时实时走表 0:00 -> 0:03）
            Text(isPlayingPreview ? formatVoiceDuration(displaySec) : "+ \(formatVoiceDuration(displaySec))")
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.85))
                .monospacedDigit()

            // 最右内嵌：蓝色圆形向上箭头发送钮（发送后才恢复 40pt 细输入框）
            Button {
                #if os(iOS)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                #endif
                let url = preview.url
                let dur = preview.duration
                let capturedBars = preview.bars
                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                    if chat.playingVoiceMsgId == "__preview__" {
                        chat.stopVoicePlayback()
                    }
                    recordedPreview = nil
                }
                Task { await chat.sendVoiceMessage(to: conversation, audioURL: url, durationSec: dur, waveformBars: capturedBars) }
            } label: {
                Circle()
                    .fill(Self.iMessageBlue)
                    .frame(width: 36, height: 36)
                    .overlay {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.trailing, 9)
        .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54)
        .adaptiveFloatingGlass(in: Capsule(), interactive: true)
    }

    private var appleMessagesPlusDrawer: some View {
        HStack(spacing: 0) {
            #if os(macOS)
            Button {
                showMorePanel = false
                pickMacFiles(types: [.image]) { url in
                    if let data = try? Data(contentsOf: url), !data.isEmpty {
                        Task { await chat.sendImageMessage(to: conversation, imageData: data, fileName: url.lastPathComponent) }
                    }
                }
            } label: {
                applePlusItem("照片", icon: "photo.fill", color: .blue)
            }
            .buttonStyle(.plain)

            Button {
                showMorePanel = false
                pickMacFiles(types: [.movie, .mpeg4Movie, .quickTimeMovie]) { url in
                    Task { await chat.sendFileMessage(to: conversation, fileURL: url) }
                }
            } label: {
                applePlusItem("视频", icon: "video.fill", color: .purple)
            }
            .buttonStyle(.plain)

            Button {
                showMorePanel = false
                pickMacFiles(types: []) { url in
                    Task { await chat.sendFileMessage(to: conversation, fileURL: url) }
                }
            } label: {
                applePlusItem("文件", icon: "doc.fill", color: .teal)
            }
            .buttonStyle(.plain)
            #else
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                applePlusItem("照片", icon: "photo.fill", color: .blue)
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                applePlusItem("视频", icon: "video.fill", color: .purple)
            }
            .buttonStyle(.plain)

            Button {
                showMorePanel = false
                showFileImporter = true
            } label: {
                applePlusItem("文件", icon: "doc.fill", color: .teal)
            }
            .buttonStyle(.plain)
            #endif

            Button {
                showMorePanel = false
                Task { await chat.sendShakeMessage(to: conversation) }
            } label: {
                applePlusItem("抖一抖", icon: "iphone.radiowaves.left.and.right", color: .orange)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func applePlusItem(_ title: String, icon: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 46, height: 46)
                .overlay {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                }
            Text(title)
                .font(AppFont.f(11.5, .medium))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func bubbleShape(isMine: Bool, isLastInRun: Bool) -> iMessageBubbleShape {
        iMessageBubbleShape(isMine: isMine, hasTail: isLastInRun)
    }

    @ViewBuilder
    private func messageBubbleContent(msg: OAChatMessage, isMine: Bool, isLastInRun: Bool) -> some View {
        let groupId = conversation.isGroup ? conversation.id : nil
        let shape = bubbleShape(isMine: isMine, isLastInRun: isLastInRun)
        if msg.isImageMessage {
            OAChatImageBubble(chat: chat, message: msg, groupId: groupId, isMine: isMine) {
                previewImageMsg = msg
            }
            .contextMenu { messageActionContextMenu(msg: msg, groupId: groupId) }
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
            .contextMenu { messageActionContextMenu(msg: msg, groupId: groupId) }
        } else if msg.isAttachmentMessage {
            OAChatFileBubble(
                message: msg,
                isMine: isMine,
                isDownloading: downloadingMsgId == msg.id
            ) {
                openFileMessage(msg)
            }
            .contextMenu { messageActionContextMenu(msg: msg, groupId: groupId) }
        } else if msg.isVoiceMessage {
            let isPlaying = chat.playingVoiceMsgId == msg.id
            let dur = max(1, msg.voiceDuration)
            let progress = isPlaying ? chat.playingVoiceProgress : 0
            let displaySec = isPlaying ? Int(chat.playingVoiceCurrentTime) : dur
            let bars: [CGFloat] = chat.waveformBarsByMsgId[msg.id] ?? [
                0.10, 0.14, 0.08, 0.24, 0.52, 0.78, 0.44, 0.30, 0.65, 0.88,
                0.56, 0.28, 0.46, 0.72, 0.92, 0.60, 0.34, 0.20, 0.48, 0.80,
                0.62, 0.38, 0.22, 0.54, 0.74, 0.42, 0.18, 0.30, 0.24, 0.14,
                0.10, 0.08,
            ]

            Button {
                chat.togglePlayVoice(message: msg, groupId: groupId)
            } label: {
                HStack(spacing: 10) {
                    // 精确还原录屏 00:11：蓝气泡内为纯白圆形播放按钮 + 蓝三角
                    Circle()
                        .fill(isMine ? Color.white : Self.iMessageBlue)
                        .frame(width: 28, height: 28)
                        .overlay {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(isMine ? Self.iMessageBlue : Color.white)
                                .offset(x: isPlaying ? 0 : 0.8)
                        }

                    // 横向填满的细腻真实声波，播放时实时从左向右扫过点亮
                    AudioWaveformTrackView(
                        samples: bars,
                        mode: .resampledProgress,
                        progress: progress,
                        isPlaying: isPlaying,
                        activeColor: isMine ? Color.white : Self.iMessageBlue,
                        inactiveColor: isMine ? Color.white.opacity(isPlaying ? 0.36 : 0.78) : Color.primary.opacity(0.32),
                        barWidth: 2.0,
                        gap: 2.5,
                        minBarHeight: 2.5
                    )
                    .frame(width: 156, height: 24)

                    Text(String(format: "%02d:%02d", displaySec / 60, displaySec % 60))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isMine ? Color.white.opacity(0.92) : .secondary)
                }
                .padding(.leading, isMine ? 10 : 15)
                .padding(.trailing, isMine ? 16 : 12)
                .padding(.vertical, 8)
                .background(
                    isMine ? Self.iMessageBlue : iMessageReceivedBubbleColor,
                    in: shape
                )
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .onAppear {
                chat.ensureWaveformBars(for: msg)
            }
            .contextMenu {
                messageActionContextMenu(msg: msg, groupId: groupId)
            }
        } else {
            Text(msg.content)
                .font(AppFont.f(16))
                .foregroundStyle(isMine ? .white : .primary)
                .textSelection(.enabled)
                .padding(.leading, isMine ? 14 : 19)
                .padding(.trailing, isMine ? 19 : 14)
                .padding(.vertical, 9)
                .background(
                    isMine ? Self.iMessageBlue : iMessageReceivedBubbleColor,
                    in: shape
                )
                .contextMenu {
                    messageActionContextMenu(msg: msg, groupId: groupId)
                }
        }
    }

    @ViewBuilder
    private func messageActionContextMenu(msg: OAChatMessage, groupId: String?) -> some View {
        if msg.isVoiceMessage {
            let isPlaying = chat.playingVoiceMsgId == msg.id
            Button {
                chat.togglePlayVoice(message: msg, groupId: groupId)
            } label: {
                Label(isPlaying ? "暂停播放" : "播放语音", systemImage: isPlaying ? "pause.circle" : "play.circle")
            }
        } else if !msg.isImageMessage && !msg.isAttachmentMessage {
            Button {
                PlatformPasteboard.copy(msg.content)
            } label: {
                Label("复制", systemImage: "doc.on.doc")
            }
        }

        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                replyingToMessage = msg
            }
        } label: {
            Label("引用", systemImage: "arrowshape.turn.up.left")
        }

        let isMine = msg.fromUserId == chat.currentUserId
        if isMine || chat.secretRecallUnlocked {
            Button {
                Task { await chat.withdrawMessage(msg, in: liveConversation) }
            } label: {
                Label(isMine ? "撤回" : "撤回对方消息", systemImage: "arrow.uturn.backward")
            }
        }

        Divider()

        Button(role: .destructive) {
            Task { await chat.deleteMessage(msg, in: liveConversation) }
        } label: {
            Label("删除", systemImage: "trash")
        }
    }

    @ViewBuilder
    private func quotedReferencePill(replyMsgId: String, isMine: Bool) -> some View {
        let quoted = messages.first(where: { $0.id == replyMsgId })
        let senderText: String = {
            guard let q = quoted else { return "引用消息" }
            return q.fromUserId == chat.currentUserId ? "我" : liveConversation.title
        }()
        let previewText: String = {
            guard let q = quoted else { return "原消息已不可见" }
            if q.isWithdrawMessage { return "原消息已撤回" }
            if q.isDeletedMessage { return "原消息已删除" }
            return q.content
        }()

        Button {
            if let q = quoted {
                pendingScrollTargetId = q.id
            }
        } label: {
            HStack(spacing: 6) {
                Capsule()
                    .fill(isMine ? Self.iMessageBlue.opacity(0.7) : Color.secondary.opacity(0.6))
                    .frame(width: 2.5, height: 14)
                Text("\(senderText)：\(previewText)")
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func withdrawBannerText(for msg: OAChatMessage) -> String {
        if msg.isDeletedMessage { return "该消息已删除" }
        return OAChatStore.formatWithdrawText(
            fromUserId: msg.fromUserId,
            withdrawUserId: msg.withdrawUserId,
            withdrawFromUserId: msg.withdrawFromUserId,
            myUserId: chat.currentUserId,
            peerTitle: liveConversation.title
        )
    }

    private func openPeerContactProfile() {
        let conv = liveConversation
        guard !conv.isGroup, !loadingPeerContact else { return }
        loadingPeerContact = true
        Task {
            defer { loadingPeerContact = false }
            let person = await chat.fetchContactDetail(
                userId: conv.id,
                fallbackTitle: conv.title,
                fallbackPosition: conv.position,
                fallbackAvatar: conv.avatarPath
            )
            peerContactSheet = person
        }
    }

    private func formatVoiceDuration(_ sec: Int) -> String {
        let s = max(0, sec)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func shouldShowTimestamp(current: OAChatMessage, previous: OAChatMessage?) -> Bool {
        guard let previous else { return current.sendTimeMs > 0 }
        guard current.sendTimeMs > 0 && previous.sendTimeMs > 0 else { return false }
        return (current.sendTimeMs - previous.sendTimeMs) >= 300_000
    }

    private func iMessageDividerTimestamp(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        if cal.isDateInToday(date) {
            fmt.dateFormat = "今天 HH:mm"
        } else if cal.isDateInYesterday(date) {
            fmt.dateFormat = "昨天 HH:mm"
        } else {
            fmt.dateFormat = "M月d日 HH:mm"
        }
        return fmt.string(from: date)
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
        let replyTarget = replyingToMessage
        draft = ""
        replyingToMessage = nil
        Task { await chat.sendTextMessage(to: conversation, text: text, replyTo: replyTarget) }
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
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                    .frame(width: 210, height: 140)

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
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.1), lineWidth: 0.8))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isMine ? Color.white.opacity(0.22) : Color.blue.opacity(0.14))
                    .frame(width: 38, height: 38)
                    .overlay {
                        if isDownloading {
                            ProgressView().scaleEffect(0.75)
                        } else {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(isMine ? Color.white : Color.blue)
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
                isMine ? Color.blue : Color.primary.opacity(0.085),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
    var externalSearchText: Binding<String>? = nil

    @State private var localSearchText = ""
    @State private var searchResults: [OAContactPerson] = []
    @State private var recentContacts: [OAContactPerson] = []
    @State private var searching = false
    @State private var selectedPerson: OAContactPerson?
    @State private var searchDebounceTask: Task<Void, Never>? = nil

    private var activeSearchText: String {
        externalSearchText?.wrappedValue ?? localSearchText
    }

    var body: some View {
        contactsList
            .modifier(OptionalSearchableModifier(
                enabled: externalSearchText == nil,
                text: $localSearchText,
                prompt: "搜索姓名 / 部门 / 手机号…"
            ))
            .onChange(of: activeSearchText) { _, q in
                searchDebounceTask?.cancel()
                let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    searchResults = []
                    searching = false
                    return
                }
                searchDebounceTask = Task {
                    try? await Task.sleep(nanoseconds: 260_000_000)
                    guard !Task.isCancelled else { return }
                    await runSearch(query: trimmed)
                }
            }
            .onSubmit(of: .search) {
                let q = activeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await runSearch(query: q) }
            }
            .refreshable {
                await Task { @MainActor in
                    await store.loadOverview(force: true)
                    await loadRecent()
                    let q = activeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !q.isEmpty {
                        await runSearch(query: q)
                    }
                }.value
            }
            .task {
                await store.loadOverview()
                if recentContacts.isEmpty {
                    await loadRecent()
                }
            }
            .oaContactSheet($selectedPerson, store: store)
    }

    private var contactsList: some View {
        List {
            if !activeSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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

    private func runSearch(query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searching = true
        defer { searching = false }
        searchResults = (try? await store.fetchContactsByCmd("search", keyword: q)) ?? []
    }
}

private struct OptionalSearchableModifier: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    let prompt: String

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, prompt: prompt)
        } else {
            content
        }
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
        .refreshable {
            await Task { @MainActor in
                await store.loadOverview(force: true)
                await load()
            }.value
        }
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
        .refreshable {
            await Task { @MainActor in
                await loadRoot()
            }.value
        }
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
                    if let img = await store.loadAvatarImage(path: person.avatarPath) {
                        avatarImg = img
                    } else if let empData = await store.chat.loadEMPMediaImageData(mediaId: person.avatarPath),
                              let empImg = PlatformImage(data: empData) {
                        avatarImg = empImg
                    }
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

// MARK: - 工作台模块通用组件（轻量拆分子视图，保证快速类型检查）

private struct OAWBKPIItem: Identifiable {
    let id: String
    let label: String
    let value: String
    let tint: Color
}

private struct OAWorkbenchKPIStrip: View {
    let items: [OAWBKPIItem]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                VStack(spacing: 3) {
                    Text(item.value)
                        .font(AppFont.f(18, .bold))
                        .foregroundStyle(item.tint)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(item.label)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.primary.opacity(0.06)))
            }
        }
    }
}

private struct OAFilterChipsBar: View {
    let options: [String]
    @Binding var selected: String
    var tint: Color = .accentColor

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(options, id: \.self) { opt in
                    let active = selected == opt
                    Button {
                        selected = opt
                    } label: {
                        Text(opt)
                            .font(AppFont.f(12, active ? .semibold : .regular))
                            .foregroundStyle(active ? .white : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                active ? AnyShapeStyle(tint) : AnyShapeStyle(PlatformColor.cardBg),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().stroke(active ? Color.clear : Color.primary.opacity(0.1))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }
}

private struct OAMetaTag: View {
    let text: String
    var icon: String? = nil
    var tint: Color = .secondary
    var filled: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .font(AppFont.f(10.5, filled ? .semibold : .medium))
                .lineLimit(1)
        }
        .foregroundStyle(filled ? tint : tint.opacity(0.92))
        .padding(.horizontal, filled ? 6 : 0)
        .padding(.vertical, filled ? 2 : 0)
        .background(filled ? tint.opacity(0.14) : Color.clear, in: Capsule())
    }
}

// MARK: - 各业务域行卡片

private struct OAWorkflowRowCard: View {
    let row: OATableRow
    let scope: OAWorkflowScope
    let tint: Color

    private var title: String {
        let t = row.firstValue(for: ["requestname", "requestnamenew", "title", "workflowname"])
        return t.isEmpty ? "流程 #\(row.id)" : t
    }
    private var sender: String { row.firstValue(for: ["creater", "creatername", "creator"]) }
    private var wfType: String { row.firstValue(for: ["workflowname", "typename"]) }
    private var nodeName: String { row.firstValue(for: ["currentnodename", "nodename"]) }
    private var dateStr: String {
        row.firstValue(for: ["receivedate", "receivetime", "createdate", "operatedate"])
    }
    private var isUrgent: Bool {
        let u = row.firstValue(for: ["urgent", "isurgent", "requestlevel", "level"]).lowercased()
        return u == "1" || u == "2" || u.contains("急") || title.contains("急") || title.contains("紧急")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((isUrgent ? Color.red : tint).opacity(0.14))
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: isUrgent ? "flame.fill" : scopeIcon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isUrgent ? .red : tint)
                }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    Text(title)
                        .font(AppFont.f(13.5, .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if isUrgent {
                        OAMetaTag(text: "加急", tint: .red, filled: true)
                    }
                }

                HStack(spacing: 8) {
                    if !wfType.isEmpty {
                        OAMetaTag(text: wfType, tint: tint, filled: true)
                    }
                    if !nodeName.isEmpty {
                        OAMetaTag(text: nodeName, icon: "arrow.triangle.turn.up.right.circle", tint: .secondary)
                    }
                }

                HStack(spacing: 10) {
                    if !sender.isEmpty {
                        OAMetaTag(text: sender, icon: "person.fill", tint: .secondary)
                    }
                    if !dateStr.isEmpty {
                        OAMetaTag(text: dateStr, icon: "clock", tint: .secondary)
                    }
                    Spacer()
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private var scopeIcon: String {
        switch scope {
        case .doing: return "doc.badge.clock.fill"
        case .done: return "checkmark.seal.fill"
        case .mine: return "person.text.rectangle.fill"
        case .complete: return "checkmark.circle.fill"
        case .copy: return "arrowshape.turn.up.right.fill"
        case .supervise: return "exclamationmark.bubble.fill"
        case .proxy: return "arrow.triangle.branch"
        case .center: return "flowchart.fill"
        }
    }
}

private struct OAEmailRowCard: View {
    let row: OATableRow

    private var isUnread: Bool {
        let v = row.firstValue(for: ["isRead", "isread", "status", "readstatus"]).lowercased()
        return v == "0" || v == "false" || v == "unread" || v.contains("未读")
    }
    private var subject: String {
        let s = row.firstValue(for: ["subject", "title", "name"])
        return s.isEmpty ? "(无主题邮件)" : s
    }
    private var sender: String { row.firstValue(for: ["sendname", "from", "sender", "creater"]) }
    private var sendDate: String { row.firstValue(for: ["senddate", "createdate", "receivedate"]) }
    private var snippet: String { row.firstValue(for: ["summary", "content", "snippet"]) }
    private var hasAttachment: Bool {
        let a = row.firstValue(for: ["hasAttachment", "attachment", "attachCount", "isattach"]).lowercased()
        return a == "1" || a == "true" || (Int(a) ?? 0) > 0
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(isUnread ? Color.blue : Color.clear)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(subject)
                        .font(AppFont.f(13.5, isUnread ? .bold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if !sendDate.isEmpty {
                        Text(sendDate)
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                HStack(spacing: 8) {
                    if !sender.isEmpty {
                        OAMetaTag(text: sender, icon: "envelope.fill", tint: isUnread ? .orange : .secondary)
                    }
                    if isUnread {
                        OAMetaTag(text: "未读", tint: .blue, filled: true)
                    }
                    if hasAttachment {
                        OAMetaTag(text: "附件", icon: "paperclip", tint: .secondary, filled: true)
                    }
                    Spacer()
                }

                if !snippet.isEmpty {
                    Text(snippet)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 5)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OANewsRowCard: View {
    let row: OATableRow

    private var title: String {
        let t = row.firstValue(for: ["docsubject", "title", "subject", "name"])
        return t.isEmpty ? "新闻动态 #\(row.id)" : t
    }
    private var category: String {
        let c = row.firstValue(for: ["typename", "seccategoryname", "category", "newstype"])
        return c.isEmpty ? "校园新闻" : c
    }
    private var author: String { row.firstValue(for: ["creater", "creatername", "owner", "author"]) }
    private var dateStr: String { row.firstValue(for: ["doclastmoddate", "createdate", "pubdate", "publishdate"]) }
    private var summary: String { row.firstValue(for: ["summary", "content", "docsummary"]) }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [.purple.opacity(0.85), .indigo.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 52, height: 52)
                .overlay {
                    VStack(spacing: 2) {
                        Image(systemName: "newspaper.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(String(category.prefix(2)))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(AppFont.f(13.5, .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if !summary.isEmpty {
                    Text(summary)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    OAMetaTag(text: category, tint: .purple, filled: true)
                    if !author.isEmpty {
                        OAMetaTag(text: author, icon: "person", tint: .secondary)
                    }
                    if !dateStr.isEmpty {
                        OAMetaTag(text: dateStr, icon: "calendar", tint: .secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OADocRowCard: View {
    let row: OATableRow
    let isAllDocs: Bool

    private var title: String {
        let t = row.firstValue(for: ["docsubject", "title", "subject", "name"])
        return t.isEmpty ? "文档 #\(row.id)" : t
    }
    private var category: String { row.firstValue(for: ["seccategoryname", "typename", "category", "maincategoryname"]) }
    private var author: String { row.firstValue(for: ["creater", "creatername", "owner"]) }
    private var dateStr: String { row.firstValue(for: ["doclastmoddate", "createdate", "doccreatedate"]) }
    private var fileVisual: (icon: String, tint: Color, label: String) {
        let lower = title.lowercased()
        if lower.hasSuffix(".pdf") || lower.contains("pdf") { return ("doc.richtext.fill", .red, "PDF") }
        if lower.hasSuffix(".xls") || lower.hasSuffix(".xlsx") || lower.contains("表") { return ("tablecells.fill", .green, "表格") }
        if lower.hasSuffix(".ppt") || lower.hasSuffix(".pptx") { return ("play.rectangle.fill", .orange, "幻灯") }
        if lower.hasSuffix(".zip") || lower.hasSuffix(".rar") { return ("archivebox.fill", .brown, "压缩") }
        return (isAllDocs ? "folder.fill" : "doc.text.fill", isAllDocs ? .mint : .indigo, isAllDocs ? "系统" : "文档")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            let visual = fileVisual
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(visual.tint.opacity(0.14))
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: visual.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(visual.tint)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(AppFont.f(13.5, .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    OAMetaTag(text: category.isEmpty ? visual.label : category, tint: visual.tint, filled: true)
                    if !author.isEmpty {
                        OAMetaTag(text: author, icon: "person", tint: .secondary)
                    }
                    if !dateStr.isEmpty {
                        OAMetaTag(text: dateStr, icon: "clock", tint: .secondary)
                    }
                    Spacer()
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OAEventRowCard: View {
    let row: OATableRow
    let isMeeting: Bool

    private var title: String {
        let t = row.firstValue(for: ["title", "name", "subject", "requestname"])
        return t.isEmpty ? (isMeeting ? "会议 #\(row.id)" : "日程 #\(row.id)") : t
    }
    private var startRaw: String { row.firstValue(for: ["start", "begindate", "beginDate", "createdate"]) }
    private var timeRange: String {
        let b = row.firstValue(for: ["begintime", "beginTime"])
        let e = row.firstValue(for: ["endtime", "endTime"])
        if !b.isEmpty && !e.isEmpty { return "\(b) - \(e)" }
        if !b.isEmpty { return b }
        if let spaceIdx = startRaw.firstIndex(of: " ") {
            return String(startRaw[startRaw.index(after: spaceIdx)...]).prefix(5).description
        }
        return "全天"
    }
    private var dateBadge: (month: String, day: String) {
        let clean = startRaw.replacingOccurrences(of: "/", with: "-")
        let parts = clean.prefix(10).split(separator: "-")
        if parts.count >= 3 {
            return ("\(parts[1])月", String(parts[2]))
        }
        return (isMeeting ? "会议" : "日程", "—")
    }
    private var location: String { row.firstValue(for: ["address", "location", "roomname", "room", "meetingroom"]) }
    private var organizer: String { row.firstValue(for: ["creater", "creatername", "caller", "organizer", "owner"]) }
    private var statusText: String { row.firstValue(for: ["status", "statusName", "meetingstatus"]) }

    var body: some View {
        let tint: Color = isMeeting ? .green : .red
        let badge = dateBadge
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 1) {
                Text(badge.month)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(tint)
                Text(badge.day)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .padding(.vertical, 4)
            }
            .frame(width: 44)
            .background(PlatformColor.fieldBg)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(tint.opacity(0.35)))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(AppFont.f(13.5, .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if !statusText.isEmpty {
                        OAMetaTag(text: statusText, tint: tint, filled: true)
                    }
                }

                HStack(spacing: 10) {
                    OAMetaTag(text: timeRange, icon: "clock.fill", tint: tint)
                    if !location.isEmpty {
                        OAMetaTag(text: location, icon: "mappin.and.ellipse", tint: .secondary)
                    }
                }

                if !organizer.isEmpty {
                    OAMetaTag(text: "\(isMeeting ? "召集" : "创建")：\(organizer)", icon: "person.2.fill", tint: .secondary)
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OACoworkRowCard: View {
    let row: OATableRow

    private var title: String {
        let t = row.firstValue(for: ["coworkname", "name", "title", "subject"])
        return t.isEmpty ? "协作主题 #\(row.id)" : t
    }
    private var owner: String { row.firstValue(for: ["creater", "creatername", "principal", "owner"]) }
    private var participants: String { row.firstValue(for: ["coworker", "participants", "members", "joiner"]) }
    private var lastDiscussant: String { row.firstValue(for: ["lastdiscussant", "lastDiscussant"]) }
    private var lastDate: String { row.firstValue(for: ["lastdiscussdate", "lastDiscussDate", "createdate", "doclastmoddate"]) }
    private var isImportant: Bool {
        let imp = row.firstValue(for: ["important", "isImportant", "level"]).lowercased()
        return imp == "1" || imp == "true" || title.contains("重要")
    }
    private var category: String { row.firstValue(for: ["typename", "labelname", "category"]) }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.blue.opacity(0.14))
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.blue)
                }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(AppFont.f(13.5, .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if isImportant {
                        OAMetaTag(text: "重要", icon: "star.fill", tint: .orange, filled: true)
                    }
                }

                HStack(spacing: 8) {
                    if !category.isEmpty {
                        OAMetaTag(text: category, tint: .blue, filled: true)
                    }
                    if !owner.isEmpty {
                        OAMetaTag(text: owner, icon: "person.fill", tint: .secondary)
                    }
                    if !participants.isEmpty {
                        OAMetaTag(text: participants, icon: "person.2", tint: .secondary)
                    }
                }

                if !lastDiscussant.isEmpty || !lastDate.isEmpty {
                    let text = [
                        lastDiscussant.isEmpty ? "" : "最后回复：\(lastDiscussant)",
                        lastDate,
                    ].filter { !$0.isEmpty }.joined(separator: " · ")
                    Text(text)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 6)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OACloudDriveRowCard: View {
    let row: OATableRow

    var isFolder: Bool {
        row.fields["isFolder"] == "1"
    }
    private var name: String {
        let n = row.firstValue(for: ["name", "filename", "docsubject", "title", "categoryname"])
        return n.isEmpty ? "项目 #\(row.id)" : n
    }
    private var sizeText: String { row.firstValue(for: ["filesize", "showSize", "size"]) }
    private var modified: String { row.firstValue(for: ["doclastmoddate", "modifyDate", "updatedate", "createdate"]) }
    private var owner: String { row.firstValue(for: ["creater", "creatername", "owner"]) }

    var body: some View {
        HStack(spacing: 11) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill((isFolder ? Color.cyan : Color.indigo).opacity(0.14))
                .frame(width: 38, height: 38)
                .overlay {
                    Image(systemName: isFolder ? "folder.fill" : fileIcon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isFolder ? .cyan : .indigo)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(AppFont.f(13.5, isFolder ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                let meta = [
                    isFolder ? "文件夹" : sizeText,
                    owner,
                    modified,
                ].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private var fileIcon: String {
        let l = name.lowercased()
        if l.hasSuffix(".pdf") { return "doc.richtext.fill" }
        if l.hasSuffix(".xls") || l.hasSuffix(".xlsx") { return "tablecells.fill" }
        if l.hasSuffix(".png") || l.hasSuffix(".jpg") || l.hasSuffix(".jpeg") { return "photo.fill" }
        return "doc.fill"
    }
}

private struct OACreateDocTemplateCard: View {
    let row: OATableRow

    private var title: String { row.firstValue(for: ["title", "name", "templatename", "docsubject"]) }
    private var category: String { row.firstValue(for: ["category", "typename"]) }
    private var summary: String { row.firstValue(for: ["summary", "description"]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.teal)
                    .frame(width: 32, height: 32)
                    .background(Color.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.isEmpty ? "标准模板" : title)
                        .font(AppFont.f(13.5, .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    OAMetaTag(text: category.isEmpty ? "通用文档" : category, tint: .teal, filled: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            if !summary.isEmpty {
                Text(summary)
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct OADocTemplatePreviewSheet: View {
    let row: OATableRow
    let onOpenWeb: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var title: String { row.firstValue(for: ["title", "name", "templatename", "docsubject"]) }
    private var category: String { row.firstValue(for: ["category", "typename"]) }
    private var summary: String { row.firstValue(for: ["summary", "description"]) }
    private var outline: String { row.firstValue(for: ["outline"]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    OAMetaTag(text: category.isEmpty ? "文档模板" : category, icon: "doc.badge.plus", tint: .teal, filled: true)
                    Text(title.isEmpty ? "文档模板预览" : title)
                        .font(AppFont.f(16, .bold))
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !summary.isEmpty {
                        Text(summary)
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("模板提纲预览")
                            .font(AppFont.f(12, .semibold))
                            .foregroundStyle(.secondary)
                        Text(outline.isEmpty ? "该模板来源于校内 OA 文档目录，请点击下方按钮打开内置网页编辑器填写完整正文并选择存储目录。" : outline)
                            .font(AppFont.f(13))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.06)))
                    }
                }
                .padding(18)
            }

            Divider()

            HStack(spacing: 10) {
                if !outline.isEmpty {
                    Button {
                        PlatformPasteboard.copy(outline)
                        copied = true
                    } label: {
                        Label(copied ? "已复制提纲" : "复制模板提纲", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
                Button {
                    onOpenWeb()
                } label: {
                    Label("在网页编辑器新建", systemImage: "safari")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        #if os(macOS)
        .frame(width: 520, height: 460)
        #endif
    }
}

// MARK: - 升级版详情弹窗（异步拉取正文/附件 + AppSafetyUnlock 写操作门禁）

private struct OARowDetailSheet: View {
    @ObservedObject var store: OAStore
    let itemId: String
    let title: String
    let moduleTitle: String
    let row: OATableRow
    let onOpenWeb: (URL?) -> Void
    var onActionCompleted: (() -> Void)? = nil

    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    @Environment(\.dismiss) private var dismiss

    @State private var detail: OARowDetailPayload?
    @State private var isLoading = true
    @State private var commentText = ""
    @State private var pendingAction: OAWorkbenchActionKind?
    @State private var isExecutingAction = false
    @State private var actionFeedback: String?
    @State private var actionError: String?
    @State private var copiedFlag = false

    private var availableActions: [OAWorkbenchActionKind] {
        switch itemId {
        case "doing":
            return [.approve, .reject, .forward, .delete]
        case "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter":
            return [.forward, .delete]
        case "email":
            return [.markRead, .delete]
        default:
            return []
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    safetyStatusCard

                    if let actionFeedback {
                        Label(actionFeedback, systemImage: "checkmark.circle.fill")
                            .font(AppFont.f(12.5, .medium))
                            .foregroundStyle(.green)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    if let actionError {
                        Label(actionError, systemImage: "exclamationmark.triangle.fill")
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在从 OA 拉取实时正文与附件…")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }

                    if let payload = detail {
                        detailBodySection(payload)
                        detailAttachmentsSection(payload)
                        detailFieldsSection(payload)
                    }

                    if !availableActions.isEmpty && safetyUnlock.isUnlocked {
                        actionPanel
                    }
                }
                .padding(18)
            }

            Divider()
            footerBar
        }
        #if os(macOS)
        .frame(width: 580, height: 560)
        #endif
        .task(id: row.id) {
            isLoading = true
            let loaded = await store.fetchRowDetail(itemId: itemId, row: row)
            detail = loaded
            isLoading = false
        }
        .alert(
            pendingAction?.confirmTitle ?? "确认操作",
            isPresented: Binding(
                get: { pendingAction != nil },
                set: { if !$0 { pendingAction = nil } }
            ),
            presenting: pendingAction
        ) { action in
            Button(action.title, role: action.isDestructive ? .destructive : nil) {
                executeAction(action)
            }
            Button("取消", role: .cancel) {}
        } message: { action in
            if action.needsComment && !commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("将提交处理意见：「\(commentText)」")
            } else {
                Text("目标：\(title)\n该操作将直接发送到 OA 服务器。")
            }
        }
    }

    private var headerBar: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    OAMetaTag(text: moduleTitle, tint: .accentColor, filled: true)
                    if let payload = detail {
                        OAMetaTag(
                            text: payload.isFallback ? "列表摘要回退" : "在线详情",
                            icon: payload.isFallback ? "info.circle" : "checkmark.seal.fill",
                            tint: payload.isFallback ? .orange : .green,
                            filled: true
                        )
                    }
                }
                Text(detail?.title ?? title)
                    .font(AppFont.f(15.5, .bold))
                    .lineLimit(2)
                    .textSelection(.enabled)
                if let sub = detail?.subtitle, !sub.isEmpty {
                    Text(sub)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("关闭") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var safetyStatusCard: some View {
        ReadOnlySafetyBanner(
            message: "当前处于只读保护模式：可查看正文、字段与附件。如需审批/退回/标已读/删除，请使用「网页模式处理」。",
            unlockedMessage: "已临时解锁 OA 写操作：执行退回或删除前会二次确认，请核对处理意见。",
            onOpenWeb: { onOpenWeb(detail?.deepLinkURL) }
        )
    }

    @ViewBuilder
    private func detailBodySection(_ payload: OARowDetailPayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("正文与摘要")
                    .font(AppFont.f(12, .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(payload.sourceLabel)
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.tertiary)
            }
            if payload.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("接口未返回额外正文段落，请查看下方结构化字段或点击「在内置网页打开详情 / 办理」。")
                    .font(AppFont.f(12.5))
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 10))
            } else {
                Text(payload.bodyText)
                    .font(AppFont.f(13))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.06)))
            }
        }
    }

    @ViewBuilder
    private func detailAttachmentsSection(_ payload: OARowDetailPayload) -> some View {
        if !payload.attachments.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("附件列表（\(payload.attachments.count)）")
                    .font(AppFont.f(12, .semibold))
                    .foregroundStyle(.secondary)
                VStack(spacing: 6) {
                    ForEach(payload.attachments) { att in
                        Button {
                            onOpenWeb(att.url)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "paperclip")
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(att.name)
                                        .font(AppFont.f(12.5, .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    let meta = [att.typeLabel, att.sizeText].filter { !$0.isEmpty }.joined(separator: " · ")
                                    if !meta.isEmpty {
                                        Text(meta)
                                            .font(AppFont.f(10.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right.square")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func detailFieldsSection(_ payload: OARowDetailPayload) -> some View {
        if !payload.fields.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("结构化字段明细")
                    .font(AppFont.f(12, .semibold))
                    .foregroundStyle(.secondary)
                VStack(spacing: 0) {
                    ForEach(Array(payload.fields.enumerated()), id: \.element.id) { idx, kv in
                        HStack(alignment: .top, spacing: 10) {
                            Text(kv.label)
                                .font(AppFont.f(11.5, .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 90, alignment: .leading)
                            Text(kv.value)
                                .font(AppFont.f(12.5))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        if idx < payload.fields.count - 1 {
                            Divider().padding(.leading, 12)
                        }
                    }
                }
                .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.06)))
            }
        }
    }

    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快捷办理（已解锁写操作）")
                .font(AppFont.f(12, .semibold))
                .foregroundStyle(.orange)

            if availableActions.contains(where: { $0.needsComment }) {
                TextField("填写审批/退回意见（可选）…", text: $commentText, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 8) {
                ForEach(availableActions) { act in
                    Button(role: act.isDestructive ? .destructive : nil) {
                        pendingAction = act
                    } label: {
                        Label(act.title, systemImage: act.icon)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(act.tint)
                    .disabled(isExecutingAction)
                }
                if isExecutingAction {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.25)))
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                let copyText = (detail?.bodyText.isEmpty == false)
                    ? "\(title)\n\n\(detail!.bodyText)"
                    : title
                PlatformPasteboard.copy(copyText)
                copiedFlag = true
            } label: {
                Label(copiedFlag ? "已复制" : "复制内容", systemImage: copiedFlag ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.bordered)

            Spacer()

            Button {
                onOpenWeb(detail?.deepLinkURL)
            } label: {
                Label(safetyUnlock.isUnlocked ? "内置网页详情 / 办理" : "网页模式处理", systemImage: "safari")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func executeAction(_ action: OAWorkbenchActionKind) {
        isExecutingAction = true
        actionError = nil
        actionFeedback = nil
        Task {
            defer { isExecutingAction = false }
            do {
                let msg = try await store.performWorkbenchAction(
                    itemId: itemId,
                    row: row,
                    action: action.rawValue,
                    comment: commentText
                )
                actionFeedback = msg
                onActionCompleted?()
            } catch {
                actionError = error.localizedDescription
            }
        }
    }
}

// MARK: - 18 项工作台专属模块详情视图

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
    @State private var selectedRow: OATableRow?
    @State private var previewTemplateRow: OATableRow?
    @State private var searchText = ""
    @State private var activeFilter = "全部"
    @State private var cloudBreadcrumbs: [(id: String, name: String)] = [("0", "根目录")]
    @State private var cloudIsFallback = false

    private var itemId: String { route.workbenchItemId }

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
                        .multilineTextAlignment(.center)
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
        .task(id: route) {
            activeFilter = "全部"
            cloudBreadcrumbs = [("0", "根目录")]
            await load()
        }
        .searchable(text: $searchText, prompt: "筛选\(title)…")
        .sheet(item: $selectedRow) { row in
            OARowDetailSheet(
                store: store,
                itemId: itemId,
                title: rowTitle(row),
                moduleTitle: title,
                row: row,
                onOpenWeb: { customURL in
                    let target = customURL ?? rowDeepLinkURL(row)
                    selectedRow = nil
                    webSheet = OAWebSheetItem(title: rowTitle(row), url: target)
                },
                onActionCompleted: {
                    Task { await load() }
                }
            )
        }
        .sheet(item: $previewTemplateRow) { tpl in
            OADocTemplatePreviewSheet(row: tpl) {
                previewTemplateRow = nil
                openMobileWeb()
            }
        }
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
            createWorkflowContent
        case .cloudDrive:
            cloudDriveContent
        case .createDoc:
            createDocContent
        default:
            domainListContent
        }
    }

    private var createWorkflowContent: some View {
        let cats = ["全部"] + createGroups.map(\.name)
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleGroups = createGroups.filter { activeFilter == "全部" || $0.name == activeFilter }
            .map { grp in
                OACreateWorkflowGroup(
                    id: grp.id,
                    name: grp.name,
                    items: q.isEmpty ? grp.items : grp.items.filter { FuzzySearch.matches(q, in: [$0.name, grp.name]) }
                )
            }
            .filter { !$0.items.isEmpty }
        let totalFlows = createGroups.reduce(0) { $0 + $1.items.count }

        return List {
            Section {
                OAWorkbenchKPIStrip(items: [
                    .init(id: "cats", label: "流程分类", value: "\(createGroups.count)", tint: .indigo),
                    .init(id: "flows", label: "可发起数", value: "\(totalFlows)", tint: .blue),
                    .init(id: "shown", label: "当前筛选", value: "\(visibleGroups.reduce(0) { $0 + $1.items.count })", tint: .teal),
                ])
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)

                OAFilterChipsBar(options: cats, selected: $activeFilter, tint: .indigo)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            if visibleGroups.isEmpty {
                emptyBanner("暂无匹配的可新建流程类型")
            } else {
                ForEach(visibleGroups) { grp in
                    Section(grp.name) {
                        ForEach(grp.items) { entry in
                            Button {
                                let path = entry.mobileURL.isEmpty ? route.mobileURLPath : entry.mobileURL
                                openMobileWeb(path: path, customTitle: entry.name)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(.indigo)
                                        .font(.system(size: 16))
                                    Text(entry.name)
                                        .font(AppFont.f(13.5, .medium))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    OAMetaTag(text: "发起", tint: .indigo, filled: true)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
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
    }

    private var cloudDriveContent: some View {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let folders = rows.filter { $0.fields["isFolder"] == "1" }
        let files = rows.filter { $0.fields["isFolder"] != "1" }
        let filtered = rows.filter { row in
            let isDir = row.fields["isFolder"] == "1"
            let matchFilter: Bool
            switch activeFilter {
            case "文件夹": matchFilter = isDir
            case "文档": matchFilter = !isDir
            case "表格与图片":
                let t = rowTitle(row).lowercased()
                matchFilter = !isDir && (t.contains(".xls") || t.contains(".png") || t.contains(".jpg") || t.contains("表"))
            default: matchFilter = true
            }
            let matchSearch = q.isEmpty || FuzzySearch.matches(q, in: [rowTitle(row), rowSubtitle(row)])
            return matchFilter && matchSearch
        }

        return List {
            Section {
                OAWorkbenchKPIStrip(items: [
                    .init(id: "dir", label: "文件夹", value: "\(folders.count)", tint: .cyan),
                    .init(id: "file", label: "文件数", value: "\(files.count)", tint: .indigo),
                    .init(id: "lvl", label: "当前层级", value: "\(cloudBreadcrumbs.count)", tint: .teal),
                ])
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(cloudBreadcrumbs.enumerated()), id: \.offset) { idx, crumb in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                            }
                            Button(crumb.name) {
                                cloudBreadcrumbs = Array(cloudBreadcrumbs.prefix(idx + 1))
                                Task { await loadCloudFolder(crumb.id) }
                            }
                            .font(AppFont.f(12, idx == cloudBreadcrumbs.count - 1 ? .semibold : .regular))
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
                .listRowBackground(Color.clear)

                OAFilterChipsBar(options: ["全部", "文件夹", "文档", "表格与图片"], selected: $activeFilter, tint: .cyan)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)

                if cloudIsFallback {
                    HStack(spacing: 8) {
                        Image(systemName: "icloud.and.arrow.down")
                            .foregroundStyle(.cyan)
                        Text("校内独立云盘（share.akszy.com）需 SSO 打开；当前已展示 OA 文档库供浏览。")
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("打开云盘") { openMobileWeb() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }

            if filtered.isEmpty {
                emptyBanner(q.isEmpty ? "当前目录暂无文件" : "无匹配「\(q)」的项目")
            } else {
                Section("共 \(filtered.count) 项") {
                    ForEach(filtered) { row in
                        Button {
                            if row.fields["isFolder"] == "1" {
                                let fid = row.firstValue(for: ["folderId", "id"])
                                if !fid.isEmpty {
                                    cloudBreadcrumbs.append((fid, rowTitle(row)))
                                    Task { await loadCloudFolder(fid) }
                                }
                            } else {
                                selectedRow = row
                            }
                        } label: {
                            OACloudDriveRowCard(row: row)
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

    private var createDocContent: some View {
        let cats = ["全部"] + Array(Set(rows.compactMap { r in
            let c = r.firstValue(for: ["category", "typename"])
            return c.isEmpty ? nil : c
        })).sorted()
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = rows.filter { row in
            let cat = row.firstValue(for: ["category", "typename"])
            let okCat = activeFilter == "全部" || cat == activeFilter
            let okQ = q.isEmpty || FuzzySearch.matches(q, in: [rowTitle(row), cat, row.firstValue(for: ["summary"])])
            return okCat && okQ
        }

        return List {
            Section {
                OAWorkbenchKPIStrip(items: [
                    .init(id: "tpl", label: "模板总数", value: "\(rows.count)", tint: .teal),
                    .init(id: "cat", label: "文档分类", value: "\(max(cats.count - 1, 0))", tint: .indigo),
                    .init(id: "shown", label: "当前可见", value: "\(filtered.count)", tint: .blue),
                ])
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)

                OAFilterChipsBar(options: cats, selected: $activeFilter, tint: .teal)
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)

                HStack(spacing: 8) {
                    Image(systemName: "doc.badge.plus")
                        .foregroundStyle(.teal)
                    Text("选择模板可预览标准提纲与一键复制，完整富文本新建需在网页编辑器完成。")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("直接新建") { openMobileWeb() }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .controlSize(.small)
                }
            }

            if filtered.isEmpty {
                emptyBanner("暂无匹配的文档模板")
            } else {
                Section("模板库（\(filtered.count)）") {
                    ForEach(filtered) { row in
                        Button {
                            previewTemplateRow = row
                        } label: {
                            OACreateDocTemplateCard(row: row)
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

    private var domainListContent: some View {
        let filtered = filteredDomainRows
        return List {
            Section {
                OAWorkbenchKPIStrip(items: domainKPIs)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)

                OAFilterChipsBar(
                    options: domainFilterOptions,
                    selected: $activeFilter,
                    tint: domainTint
                )
                .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if filtered.isEmpty {
                emptyBanner(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "当前暂无「\(title)」记录"
                    : "无匹配「\(searchText)」的记录")
            } else {
                Section("共 \(filtered.count) 条") {
                    ForEach(filtered) { row in
                        Button {
                            selectedRow = row
                        } label: {
                            domainRowCard(row)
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

    @ViewBuilder
    private func domainRowCard(_ row: OATableRow) -> some View {
        switch route {
        case .workflow(let scope):
            OAWorkflowRowCard(row: row, scope: scope, tint: domainTint)
        case .email:
            OAEmailRowCard(row: row)
        case .news:
            OANewsRowCard(row: row)
        case .docs(let isAll):
            OADocRowCard(row: row, isAllDocs: isAll)
        case .schedule:
            OAEventRowCard(row: row, isMeeting: false)
        case .meeting:
            OAEventRowCard(row: row, isMeeting: true)
        case .cowork:
            OACoworkRowCard(row: row)
        default:
            OADocRowCard(row: row, isAllDocs: false)
        }
    }

    private var domainTint: Color {
        switch route {
        case .workflow(let s):
            switch s {
            case .doing: return .orange
            case .done: return .teal
            case .mine: return .blue
            case .complete: return .green
            case .copy: return .pink
            case .supervise: return .red
            case .proxy: return .cyan
            case .center: return .blue
            }
        case .email: return .orange
        case .news: return .purple
        case .docs(let isAll): return isAll ? .mint : .indigo
        case .schedule: return .red
        case .meeting: return .green
        case .cowork: return .blue
        default: return .accentColor
        }
    }

    private var domainFilterOptions: [String] {
        switch route {
        case .workflow:
            let types = Array(Set(rows.compactMap { r in
                let t = r.firstValue(for: ["workflowname", "typename"])
                return t.isEmpty ? nil : t
            })).sorted().prefix(4)
            return ["全部", "加急", "今日"] + Array(types)
        case .email:
            return ["全部", "未读", "已读", "含附件"]
        case .news:
            let cats = Array(Set(rows.compactMap { r in
                let c = r.firstValue(for: ["typename", "seccategoryname", "category"])
                return c.isEmpty ? nil : c
            })).sorted().prefix(5)
            return ["全部"] + Array(cats)
        case .docs:
            let cats = Array(Set(rows.compactMap { r in
                let c = r.firstValue(for: ["seccategoryname", "typename", "category"])
                return c.isEmpty ? nil : c
            })).sorted().prefix(5)
            return ["全部", "文档", "表格与PDF"] + Array(cats)
        case .schedule:
            return ["全部", "今日", "待进行", "含地点"]
        case .meeting:
            return ["全部", "今日", "含会议室", "有召集人"]
        case .cowork:
            return ["全部", "重要", "有回复"]
        default:
            return ["全部"]
        }
    }

    private var domainKPIs: [OAWBKPIItem] {
        let today = Self.todayDateString
        switch route {
        case .workflow(let scope):
            let urgent = rows.filter { isUrgentRow($0) }.count
            let todayCount = rows.filter { rowContainsDate($0, today) }.count
            return [
                .init(id: "all", label: scope.title, value: "\(rows.count)", tint: domainTint),
                .init(id: "urgent", label: "加急", value: "\(urgent)", tint: urgent > 0 ? .red : .secondary),
                .init(id: "today", label: "今日", value: "\(todayCount)", tint: .blue),
            ]
        case .email:
            let attachCount = rows.filter { isAttachmentRow($0) }.count
            return [
                .init(id: "all", label: "收件总数", value: "\(rows.count)", tint: .orange),
                .init(id: "unread", label: "未读", value: "\(emailUnread)", tint: emailUnread > 0 ? .red : .green),
                .init(id: "att", label: "含附件", value: "\(attachCount)", tint: .blue),
            ]
        case .news:
            let withSummary = rows.filter { !$0.firstValue(for: ["summary", "content", "docsummary"]).isEmpty }.count
            return [
                .init(id: "all", label: "新闻总数", value: "\(rows.count)", tint: .purple),
                .init(id: "today", label: "今日发布", value: "\(rows.filter { rowContainsDate($0, today) }.count)", tint: .indigo),
                .init(id: "sum", label: "含摘要", value: "\(withSummary)", tint: .teal),
            ]
        case .docs(let isAll):
            let cats = Set(rows.compactMap { r in
                let c = r.firstValue(for: ["seccategoryname", "typename", "category"])
                return c.isEmpty ? nil : c
            }).count
            return [
                .init(id: "all", label: isAll ? "系统文档" : "文档总数", value: "\(rows.count)", tint: domainTint),
                .init(id: "cats", label: "目录分类", value: "\(cats)", tint: .indigo),
                .init(id: "today", label: "今日更新", value: "\(rows.filter { rowContainsDate($0, today) }.count)", tint: .teal),
            ]
        case .schedule:
            let locCount = rows.filter { !$0.firstValue(for: ["address", "location"]).isEmpty }.count
            return [
                .init(id: "all", label: "日程总数", value: "\(rows.count)", tint: .red),
                .init(id: "today", label: "今日安排", value: "\(rows.filter { rowContainsDate($0, today) }.count)", tint: .orange),
                .init(id: "loc", label: "含地点", value: "\(locCount)", tint: .blue),
            ]
        case .meeting:
            let roomCount = rows.filter { !$0.firstValue(for: ["roomname", "address", "location"]).isEmpty }.count
            return [
                .init(id: "all", label: "会议总数", value: "\(rows.count)", tint: .green),
                .init(id: "today", label: "今日会议", value: "\(rows.filter { rowContainsDate($0, today) }.count)", tint: .orange),
                .init(id: "room", label: "已定会议室", value: "\(roomCount)", tint: .teal),
            ]
        case .cowork:
            let impCount = rows.filter { isImportantRow($0) }.count
            let activeCount = rows.filter { !$0.firstValue(for: ["lastdiscussant", "lastDiscussant"]).isEmpty }.count
            return [
                .init(id: "all", label: "协作总数", value: "\(rows.count)", tint: .blue),
                .init(id: "imp", label: "重要协作", value: "\(impCount)", tint: .orange),
                .init(id: "rep", label: "有回复", value: "\(activeCount)", tint: .green),
            ]
        default:
            return [.init(id: "all", label: "记录数", value: "\(rows.count)", tint: .accentColor)]
        }
    }

    private var filteredDomainRows: [OATableRow] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = Self.todayDateString
        return rows.filter { row in
            let matchQ = q.isEmpty || FuzzySearch.matches(q, in: [rowTitle(row), rowSubtitle(row)])
            guard matchQ else { return false }
            guard activeFilter != "全部" else { return true }
            switch route {
            case .workflow:
                if activeFilter == "加急" { return isUrgentRow(row) }
                if activeFilter == "今日" { return rowContainsDate(row, today) }
                return row.firstValue(for: ["workflowname", "typename"]) == activeFilter
            case .email:
                let isUnread = isUnreadEmail(row)
                if activeFilter == "未读" { return isUnread }
                if activeFilter == "已读" { return !isUnread }
                if activeFilter == "含附件" { return isAttachmentRow(row) }
                return true
            case .news:
                return row.firstValue(for: ["typename", "seccategoryname", "category"]) == activeFilter
            case .docs:
                if activeFilter == "文档" {
                    let t = rowTitle(row).lowercased()
                    return !t.hasSuffix(".pdf") && !t.hasSuffix(".xls") && !t.hasSuffix(".xlsx")
                }
                if activeFilter == "表格与PDF" {
                    let t = rowTitle(row).lowercased()
                    return t.hasSuffix(".pdf") || t.hasSuffix(".xls") || t.hasSuffix(".xlsx") || t.contains("表")
                }
                return row.firstValue(for: ["seccategoryname", "typename", "category"]) == activeFilter
            case .schedule:
                if activeFilter == "今日" { return rowContainsDate(row, today) }
                if activeFilter == "待进行" { return row.firstValue(for: ["start", "begindate"]) >= today }
                if activeFilter == "含地点" { return !row.firstValue(for: ["address", "location"]).isEmpty }
                return true
            case .meeting:
                if activeFilter == "今日" { return rowContainsDate(row, today) }
                if activeFilter == "含会议室" { return !row.firstValue(for: ["roomname", "address", "location"]).isEmpty }
                if activeFilter == "有召集人" { return !row.firstValue(for: ["caller", "organizer", "creater"]).isEmpty }
                return true
            case .cowork:
                if activeFilter == "重要" { return isImportantRow(row) }
                if activeFilter == "有回复" { return !row.firstValue(for: ["lastdiscussant", "lastDiscussant"]).isEmpty }
                return true
            default:
                return true
            }
        }
    }

    private func isUrgentRow(_ row: OATableRow) -> Bool {
        let u = row.firstValue(for: ["urgent", "isurgent", "requestlevel", "level"]).lowercased()
        let t = rowTitle(row)
        return u == "1" || u == "2" || u.contains("急") || t.contains("急") || t.contains("紧急")
    }

    private func isUnreadEmail(_ row: OATableRow) -> Bool {
        let v = row.firstValue(for: ["isRead", "isread", "status", "readstatus"]).lowercased()
        return v == "0" || v == "false" || v == "unread" || v.contains("未读")
    }

    private func isAttachmentRow(_ row: OATableRow) -> Bool {
        let a = row.firstValue(for: ["hasAttachment", "attachment", "attachCount", "isattach"]).lowercased()
        return a == "1" || a == "true" || (Int(a) ?? 0) > 0
    }

    private func isImportantRow(_ row: OATableRow) -> Bool {
        let imp = row.firstValue(for: ["important", "isImportant", "level"]).lowercased()
        return imp == "1" || imp == "true" || rowTitle(row).contains("重要")
    }

    private func rowContainsDate(_ row: OATableRow, _ date: String) -> Bool {
        let vals = [
            row.firstValue(for: ["receivedate", "createdate", "senddate", "start", "begindate", "doclastmoddate", "pubdate"])
        ]
        return vals.contains { $0.contains(date) }
    }

    private static var todayDateString: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func rowDeepLinkURL(_ row: OATableRow) -> URL {
        let base = OANet.oaBase.absoluteString
        let reqId = row.firstValue(for: ["requestid", "requestId"])
        if case .workflow = route, !reqId.isEmpty,
           let u = URL(string: "\(base)/spa/workflow/static4mobile/index.html#/req?requestid=\(reqId)") {
            return u
        }
        let docId = row.firstValue(for: ["docid", "id"])
        if case .docs = route, !docId.isEmpty,
           let u = URL(string: "\(base)/spa/document/index.jsp?id=\(docId)") {
            return u
        }
        if case .news = route, !docId.isEmpty,
           let u = URL(string: "\(base)/spa/document/index.jsp?id=\(docId)") {
            return u
        }
        if case .cloudDrive = route, row.fields["_cloudFallback"] == "1", !docId.isEmpty,
           let u = URL(string: "\(base)/spa/document/index.jsp?id=\(docId)") {
            return u
        }
        if case .email = route, !docId.isEmpty,
           let u = URL(string: "\(base)/spa/email/static4mobile/index.html#/view?id=\(docId)") {
            return u
        }
        if route.mobileURLPath.hasPrefix("http"), let u = URL(string: route.mobileURLPath) {
            return u
        }
        return URL(string: base + route.mobileURLPath) ?? OANet.oaBase
    }

    private func emptyBanner(_ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 26))
                .foregroundStyle(.secondary.opacity(0.45))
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
            row.firstValue(for: ["workflowname", "typename", "currentnodename", "category"]),
            row.firstValue(for: ["createdate", "senddate", "begindate", "doclastmoddate", "lastdiscussant"]),
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    private func loadCloudFolder(_ folderId: String) async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            let items = try await store.fetchCloudDriveItems(folderId: folderId)
            rows = items
            cloudIsFallback = items.contains { $0.fields["_cloudFallback"] == "1" }
        } catch {
            errorMsg = error.localizedDescription
        }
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
            case .cloudDrive:
                let currentFolder = cloudBreadcrumbs.last?.id
                let items = try await store.fetchCloudDriveItems(folderId: currentFolder)
                rows = items
                cloudIsFallback = items.contains { $0.fields["_cloudFallback"] == "1" }
            case .createDoc:
                rows = try await store.fetchDocTemplates()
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

    private static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "akszy.com" || host.hasSuffix(".akszy.com")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if url.absoluteString == "about:blank" || Self.isAllowed(url) {
            decisionHandler(.allow)
            return
        }
        if url.scheme?.lowercased() == "https" { PlatformActions.openURL(url) }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            if Self.isAllowed(url) {
                webView.load(navigationAction.request)
            } else if url.scheme?.lowercased() == "https" {
                PlatformActions.openURL(url)
            }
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
            OAMessagesView(
                store: store,
                onOpenTodo: {
                    if let todo = OAWorkbenchItem.allItems.first(where: { $0.id == "doing" }) {
                        navPath.append(todo)
                    }
                },
                onOpenItem: { item in
                    navPath.append(item)
                }
            )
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

// MARK: - 个人 OA 名片与资料编辑（供 macOS 设置与 iOS「我的」页面共用）

struct OAProfileSummaryCard: View {
    @ObservedObject var store: OAStore
    @ObservedObject var chat: OAChatStore
    @State private var avatarImage: PlatformImage? = nil
    @State private var showEditor = false
    @State private var loading = false
    @State private var loadError = ""

    private var profile: OAEmpUserDetail? { chat.myEmpProfile }

    private var displayWorkStatus: String {
        let txt = (profile?.workCondText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawIcon = (profile?.workCondIcon ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let icon = (rawIcon.contains("/") || rawIcon.contains(".")) ? "" : rawIcon
        if !txt.isEmpty {
            return icon.isEmpty ? txt : "\(icon) \(txt)"
        }
        if let selfConv = chat.conversations.first(where: { $0.targetId == chat.currentUserId && !$0.workStatus.isEmpty }) {
            return selfConv.workStatus
        }
        return ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Button {
                    showEditor = true
                } label: {
                    Group {
                        if let avatarImage {
                            Image(platformImage: avatarImage).resizable().scaledToFill()
                        } else {
                            Circle()
                                .fill(Color.accentColor.opacity(0.18))
                                .overlay {
                                    let display = profile?.name.isEmpty == false ? (profile?.name ?? "") : store.user.name
                                    Text(display.count >= 2 ? String(display.suffix(2)) : (display.isEmpty ? "我" : display))
                                        .font(AppFont.f(16, .bold))
                                        .foregroundStyle(Color.accentColor)
                                }
                        }
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())
                    .overlay(
                        Circle().stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(profile?.name.isEmpty == false ? (profile?.name ?? "") : (store.user.name.isEmpty ? "OA 个人名片" : store.user.name))
                            .font(AppFont.f(16, .bold))
                        if let code = profile?.workCode ?? (store.user.loginId.isEmpty ? nil : store.user.loginId), !code.isEmpty {
                            Text(code)
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    let org = [
                        profile?.department.isEmpty == false ? (profile?.department ?? "") : store.user.department,
                        profile?.position ?? "",
                    ].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !org.isEmpty {
                        Text(org)
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                    }

                    let ws = displayWorkStatus
                    if !ws.isEmpty {
                        HStack(spacing: 4) {
                            Circle().fill(Color.green).frame(width: 6, height: 6)
                            Text(ws)
                                .font(AppFont.f(11, .medium))
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                    } else if profile != nil {
                        HStack(spacing: 4) {
                            Circle().fill(Color.green).frame(width: 6, height: 6)
                            Text("在线（无自定义状态）")
                                .font(AppFont.f(11))
                        }
                        .foregroundStyle(.secondary)
                    } else if !loadError.isEmpty {
                        Button {
                            Task { await loadProfileAndAvatar() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(AppFont.f(10))
                                Text("状态读取失败，点此重试")
                                    .font(AppFont.f(10.5))
                            }
                            .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                if loading {
                    ProgressView().scaleEffect(0.75)
                }
                Button("编辑资料") {
                    showEditor = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if let profile {
                let infos: [(String, String)] = [
                    ("手机", profile.mobile),
                    ("座机", profile.telephone),
                    ("邮箱", profile.email),
                    ("昵称", profile.nickName),
                ].filter { !$0.1.isEmpty }
                if !infos.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 6) {
                        ForEach(infos, id: \.0) { k, v in
                            HStack(spacing: 4) {
                                Text("\(k)：").font(AppFont.f(11)).foregroundStyle(.secondary)
                                Text(v).font(AppFont.f(11.5)).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .task {
            await loadProfileAndAvatar()
        }
        .onChange(of: profile?.avatarMediaId ?? "") { _, _ in
            Task { await refreshAvatar() }
        }
        .sheet(isPresented: $showEditor, onDismiss: {
            Task { await loadProfileAndAvatar() }
        }) {
            OAProfileEditorSheet(store: store, chat: chat)
        }
    }

    private func loadProfileAndAvatar() async {
        loading = true
        loadError = ""
        defer { loading = false }
        do {
            _ = try await chat.fetchMyProfileDetail()
        } catch {
            loadError = error.localizedDescription
        }
        await refreshAvatar()
    }

    private func refreshAvatar() async {
        if let mid = chat.myEmpProfile?.avatarMediaId, !mid.isEmpty,
           let data = await chat.loadEMPMediaImageData(mediaId: mid),
           let img = PlatformImage(data: data) {
            avatarImage = img
            return
        }
        if !store.user.avatarPath.isEmpty,
           let img = await store.loadAvatarImage(path: store.user.avatarPath) {
            avatarImage = img
        }
    }
}

struct OAProfileEditorSheet: View {
    @ObservedObject var store: OAStore
    @ObservedObject var chat: OAChatStore
    @Environment(\.dismiss) private var dismiss

    @State private var hrmForm: OAStore.HRMProfileForm? = nil
    @State private var editedValues: [String: String] = [:]
    @State private var browserOptionsByKey: [String: [OAStore.HRMFormOption]] = [:]
    @State private var loadingBrowserKeys: Set<String> = []
    @State private var empProfile: OAEmpUserDetail? = nil
    @State private var workStatusText = ""
    @State private var workStatusIcon = ""
    @State private var statusClearRequested = false
    @State private var pendingAvatarData: Data? = nil
    @State private var currentAvatarImage: PlatformImage? = nil
    @State private var selectedAvatarPhoto: PhotosPickerItem? = nil
    @State private var loadingProfile = false
    @State private var saving = false
    @State private var feedbackMsg = ""
    @State private var loadErrorMsg = ""

    private var canSaveAny: Bool {
        !saving && !loadingProfile && (hrmForm != nil || empProfile != nil)
    }

    private var displayName: String {
        if let v = editedValues["lastname"], !v.isEmpty { return v }
        if !store.user.name.isEmpty { return store.user.name }
        return empProfile?.name ?? ""
    }

    private var visibleEditableFields: [OAStore.HRMFormField] {
        (hrmForm?.fields ?? []).filter { !$0.isHidden && $0.isEditable }
    }

    private var visibleReadOnlyFields: [OAStore.HRMFormField] {
        (hrmForm?.fields ?? []).filter { !$0.isHidden && !$0.isEditable && !fieldDisplayText($0).isEmpty }
    }

    private func presetLabel(_ preset: OAWorkCondPreset) -> String {
        let ic = preset.icon.trimmingCharacters(in: .whitespacesAndNewlines)
        if ic.isEmpty || ic.contains("/") || ic.contains(".") {
            return preset.text
        }
        return "\(ic) \(preset.text)"
    }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("编辑 OA 个人资料")
                        .font(AppFont.f(16, .bold))
                    Text("头像与资料同步至 OA 人事卡片；在线状态同步至 E-Mobile")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(saving ? "保存中…" : "保存") {
                    Task { await saveAll() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSaveAny)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if !feedbackMsg.isEmpty || !loadErrorMsg.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if !feedbackMsg.isEmpty {
                        Text(feedbackMsg)
                            .font(AppFont.f(12, .medium))
                            .foregroundStyle(feedbackMsg.contains("成功") ? Color.green : Color.red)
                    }
                    if !loadErrorMsg.isEmpty {
                        Text(loadErrorMsg)
                            .font(AppFont.f(12))
                            .foregroundStyle(Color.red)
                    }
                    if (hrmForm == nil || empProfile == nil) && !loadingProfile {
                        Button("重新读取") {
                            Task { await loadEditorProfile() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background((feedbackMsg.contains("成功") && loadErrorMsg.isEmpty ? Color.green : Color.red).opacity(0.08))
                Divider()
            }

            editorForm
                .formStyle(.grouped)
        }
        .frame(width: 540, height: 640)
        .onChange(of: selectedAvatarPhoto) { _, item in
            guard let item else { return }
            selectedAvatarPhoto = nil
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    pendingAvatarData = Self.compressAvatarJPEG(raw) ?? raw
                }
            }
        }
        .task {
            await loadEditorProfile()
        }
        #else
        NavigationStack {
            editorForm
                .navigationTitle("编辑 OA 个人资料")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(saving ? "保存中…" : "保存") {
                            Task { await saveAll() }
                        }
                        .disabled(!canSaveAny)
                    }
                }
        }
        .onChange(of: selectedAvatarPhoto) { _, item in
            guard let item else { return }
            selectedAvatarPhoto = nil
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    pendingAvatarData = Self.compressAvatarJPEG(raw) ?? raw
                }
            }
        }
        .task {
            await loadEditorProfile()
        }
        #endif
    }

    private var editorForm: some View {
        Form {
            if loadingProfile {
                Section {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在读取最新 OA 资料与在线状态…")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            #if os(iOS)
            if !feedbackMsg.isEmpty || !loadErrorMsg.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if !feedbackMsg.isEmpty {
                            Text(feedbackMsg)
                                .font(AppFont.f(12))
                                .foregroundStyle(feedbackMsg.contains("成功") ? Color.green : Color.red)
                        }
                        if !loadErrorMsg.isEmpty {
                            Text(loadErrorMsg)
                                .font(AppFont.f(12))
                                .foregroundStyle(Color.red)
                        }
                        if (hrmForm == nil || empProfile == nil) && !loadingProfile {
                            Button("重新读取") {
                                Task { await loadEditorProfile() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }
            #endif

            Section("头像照片") {
                HStack(spacing: 14) {
                    Group {
                        if let data = pendingAvatarData, let img = PlatformImage(data: data) {
                            Image(platformImage: img).resizable().scaledToFill()
                        } else if let currentAvatarImage {
                            Image(platformImage: currentAvatarImage).resizable().scaledToFill()
                        } else {
                            Circle().fill(Color.accentColor.opacity(0.16))
                                .overlay {
                                    let dn = displayName
                                    Text(dn.count >= 2 ? String(dn.suffix(2)) : (dn.isEmpty ? "我" : dn))
                                        .font(AppFont.f(16, .bold))
                                        .foregroundStyle(Color.accentColor)
                                }
                        }
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayName.isEmpty ? "OA 头像" : displayName)
                            .font(AppFont.f(14, .semibold))
                        Text(hrmForm?.canEditAvatar == false ? "当前账号无修改头像权限" : (pendingAvatarData != nil ? "已选择新照片，点击保存生效" : "支持常见图片格式，自动压缩为 JPEG"))
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if hrmForm?.canEditAvatar != false {
                        #if os(macOS)
                        Button("更换头像") {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = true
                            panel.canChooseDirectories = false
                            panel.allowedContentTypes = [.image]
                            if panel.runModal() == .OK, let url = panel.url,
                               let raw = try? Data(contentsOf: url) {
                                pendingAvatarData = Self.compressAvatarJPEG(raw) ?? raw
                            }
                        }
                        .buttonStyle(.bordered)
                        #else
                        PhotosPicker(selection: $selectedAvatarPhoto, matching: .images) {
                            Label("选择新头像", systemImage: "photo.on.rectangle")
                        }
                        #endif
                    }
                }
                .padding(.vertical, 2)
            }

            Section("在线状态（E-Mobile）") {
                let cleanCurIcon = (workStatusIcon.contains("/") || workStatusIcon.contains(".")) ? "" : workStatusIcon.trimmingCharacters(in: .whitespacesAndNewlines)
                let curTextTrimmed = workStatusText.trimmingCharacters(in: .whitespacesAndNewlines)

                LabeledContent("状态预览") {
                    if curTextTrimmed.isEmpty {
                        Text("在线（无状态）")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(cleanCurIcon.isEmpty ? curTextTrimmed : "\(cleanCurIcon) \(curTextTrimmed)")
                            .font(AppFont.f(12, .medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                }

                LabeledContent("当前状态") {
                    HStack(spacing: 8) {
                        TextField("", text: $workStatusText, prompt: Text("留空即取消在线状态"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            #if os(macOS)
                            .textFieldStyle(.plain)
                            #endif
                            .onChange(of: workStatusText) { _, newVal in
                                if newVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    workStatusIcon = ""
                                } else {
                                    statusClearRequested = false
                                }
                            }
                        Button("清除") {
                            workStatusText = ""
                            workStatusIcon = ""
                            statusClearRequested = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                LabeledContent("状态图标") {
                    HStack(spacing: 8) {
                        TextField("", text: $workStatusIcon, prompt: Text("自定义 emoji（可留空）"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            #if os(macOS)
                            .textFieldStyle(.plain)
                            .frame(width: 140)
                            #endif
                        if !cleanCurIcon.isEmpty {
                            Button("无图标") {
                                workStatusIcon = ""
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                let iconChoices: [String] = ["", "💼", "💻", "📚", "🎓", "☕", "🏫", "📝", "🔧", "🏃", "🔕", "🌿", "✨", "😄", "🎯", "📅"]
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(iconChoices, id: \.self) { ic in
                            let selected = cleanCurIcon == ic
                            Button {
                                workStatusIcon = ic
                                if !curTextTrimmed.isEmpty { statusClearRequested = false }
                            } label: {
                                Text(ic.isEmpty ? "无" : ic)
                                    .font(AppFont.f(ic.isEmpty ? 11 : 14))
                                    .padding(.horizontal, ic.isEmpty ? 8 : 6)
                                    .padding(.vertical, 3)
                                    .background(selected ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }

                #if os(macOS)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84, maximum: 130), spacing: 6)], alignment: .leading, spacing: 6) {
                    Button("默认在线") {
                        workStatusText = ""
                        workStatusIcon = ""
                        statusClearRequested = true
                    }
                    .buttonStyle(.bordered)
                    .tint(workStatusText.isEmpty ? .accentColor : .secondary)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)

                    ForEach(chat.workCondPresets) { preset in
                        Button {
                            workStatusText = preset.text
                            let pIcon = preset.icon.trimmingCharacters(in: .whitespacesAndNewlines)
                            workStatusIcon = (pIcon.contains("/") || pIcon.contains(".")) ? "" : pIcon
                            statusClearRequested = false
                        } label: {
                            Text(presetLabel(preset))
                                .lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .tint(workStatusText == preset.text ? .accentColor : .secondary)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 2)
                #else
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button("默认在线（无状态）") {
                            workStatusText = ""
                            workStatusIcon = ""
                            statusClearRequested = true
                        }
                        .buttonStyle(.bordered)
                        .tint(workStatusText.isEmpty ? .accentColor : .secondary)
                        .controlSize(.small)

                        ForEach(chat.workCondPresets) { preset in
                            Button {
                                workStatusText = preset.text
                                let pIcon = preset.icon.trimmingCharacters(in: .whitespacesAndNewlines)
                                workStatusIcon = (pIcon.contains("/") || pIcon.contains(".")) ? "" : pIcon
                                statusClearRequested = false
                            } label: {
                                Text(presetLabel(preset))
                            }
                            .buttonStyle(.bordered)
                            .tint(workStatusText == preset.text ? .accentColor : .secondary)
                            .controlSize(.small)
                        }
                    }
                }
                #endif
            }

            if !visibleEditableFields.isEmpty {
                Section("OA 个人资料（可编辑）") {
                    ForEach(visibleEditableFields) { field in
                        hrmFieldRow(field)
                    }
                }
            } else if hrmForm != nil {
                Section("OA 个人资料") {
                    Text("当前 OA 人事卡片未开放可编辑字段")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                }
            }

            if !visibleReadOnlyFields.isEmpty {
                Section("OA 只读信息") {
                    ForEach(visibleReadOnlyFields) { field in
                        LabeledContent(field.label, value: fieldDisplayText(field))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hrmFieldRow(_ field: OAStore.HRMFormField) -> some View {
        let binding = Binding<String>(
            get: { editedValues[field.key] ?? field.value },
            set: { editedValues[field.key] = $0 }
        )
        let title = field.isRequired ? "\(field.label) *" : field.label
        if field.conditionType == "SELECT", !field.options.isEmpty {
            Picker(title, selection: binding) {
                ForEach(field.options) { opt in
                    Text(opt.showname.isEmpty ? "（空）" : opt.showname).tag(opt.key)
                }
            }
        } else if field.conditionType == "BROWSER" {
            let opts = browserOptionsByKey[field.key] ?? []
            let curVal = editedValues[field.key] ?? field.value
            if !opts.isEmpty {
                Picker(title, selection: binding) {
                    Text("请选择\(field.label)").tag("")
                    ForEach(opts) { opt in
                        Text(opt.showname).tag(opt.key)
                    }
                    if !curVal.isEmpty && !opts.contains(where: { $0.key == curVal }) {
                        Text(field.displayValue.isEmpty ? curVal : field.displayValue).tag(curVal)
                    }
                }
            } else {
                LabeledContent(title) {
                    HStack(spacing: 8) {
                        Text(fieldDisplayText(field).isEmpty ? "未设置" : fieldDisplayText(field))
                            .foregroundStyle(.secondary)
                        if loadingBrowserKeys.contains(field.key) {
                            ProgressView().controlSize(.small)
                        } else if !field.browserType.isEmpty {
                            Button("选择") {
                                Task { await loadBrowserOptions(for: field) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }
        } else {
            LabeledContent(title) {
                TextField("", text: binding, prompt: Text("请输入\(field.label)"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    #if os(macOS)
                    .textFieldStyle(.plain)
                    .frame(minWidth: 160, maxWidth: 280)
                    #endif
            }
        }
    }

    private func fieldDisplayText(_ field: OAStore.HRMFormField) -> String {
        if !field.displayValue.isEmpty { return field.displayValue }
        return field.value
    }

    private func loadBrowserOptions(for field: OAStore.HRMFormField) async {
        guard !field.browserType.isEmpty, !loadingBrowserKeys.contains(field.key) else { return }
        loadingBrowserKeys.insert(field.key)
        defer { loadingBrowserKeys.remove(field.key) }
        let opts = await store.fetchHRMBrowserOptions(type: field.browserType)
        if !opts.isEmpty {
            browserOptionsByKey[field.key] = opts
        }
    }

    private func loadEditorProfile() async {
        loadingProfile = true
        loadErrorMsg = ""
        feedbackMsg = ""
        defer { loadingProfile = false }

        var errs: [String] = []

        do {
            let form = try await store.fetchMyHRMProfileForm()
            hrmForm = form
            var map: [String: String] = [:]
            for f in form.fields {
                map[f.key] = f.value
            }
            editedValues = map
            for f in form.fields where f.isEditable && f.conditionType == "BROWSER" && !f.browserType.isEmpty {
                Task { await loadBrowserOptions(for: f) }
            }
        } catch {
            errs.append("读取 OA 人事卡片失败：\(error.localizedDescription)")
        }

        do {
            let p = try await chat.fetchMyProfileDetail()
            empProfile = p
            workStatusText = p.workCondText
            let cleanIc = p.workCondIcon.trimmingCharacters(in: .whitespacesAndNewlines)
            workStatusIcon = (cleanIc.contains("/") || cleanIc.contains(".")) ? "" : cleanIc
        } catch {
            if let cached = chat.myEmpProfile {
                empProfile = cached
                workStatusText = cached.workCondText
                let cleanIc = cached.workCondIcon.trimmingCharacters(in: .whitespacesAndNewlines)
                workStatusIcon = (cleanIc.contains("/") || cleanIc.contains(".")) ? "" : cleanIc
            }
            errs.append("读取在线状态失败：\(error.localizedDescription)")
        }

        if !errs.isEmpty {
            loadErrorMsg = errs.joined(separator: "；")
        }

        if let ap = hrmForm?.avatarPath ?? (store.user.avatarPath.isEmpty ? nil : store.user.avatarPath), !ap.isEmpty,
           let img = await store.loadAvatarImage(path: ap) {
            currentAvatarImage = img
        } else if let mid = empProfile?.avatarMediaId, !mid.isEmpty,
                  let data = await chat.loadEMPMediaImageData(mediaId: mid) {
            currentAvatarImage = PlatformImage(data: data)
        }
    }

    private func saveAll() async {
        saving = true
        feedbackMsg = ""
        defer { saving = false }

        var errors: [String] = []
        var anySaved = false

        // 1) OA HRM 头像（/api/hrm/usericon/saveUserIcon）
        if let avatarData = pendingAvatarData {
            if let form = hrmForm {
                do {
                    try await store.saveMyHRMAvatar(hrmId: form.hrmId, jpegData: avatarData)
                    pendingAvatarData = nil
                    anySaved = true
                    if let img = PlatformImage(data: avatarData) {
                        currentAvatarImage = img
                    }
                } catch {
                    errors.append("头像保存失败：\(error.localizedDescription)")
                }
            } else {
                errors.append("未读取到 OA 人事卡片，无法保存头像")
            }
        }

        // 2) OA HRM 基本资料与联系方式（/api/hrm/resource/editResource）
        if let form = hrmForm {
            var changed: [String: String] = [:]
            for f in form.fields where f.isEditable {
                let newVal = (editedValues[f.key] ?? f.value).trimmingCharacters(in: .whitespacesAndNewlines)
                let oldVal = (form.rawDefaults[f.key] ?? f.value).trimmingCharacters(in: .whitespacesAndNewlines)
                if newVal != oldVal {
                    changed[f.key] = newVal
                }
            }
            if !changed.isEmpty {
                do {
                    try await store.saveMyHRMProfile(form: form, editedValues: changed)
                    anySaved = true
                    if let refreshed = try? await store.fetchMyHRMProfileForm() {
                        hrmForm = refreshed
                        var map: [String: String] = [:]
                        for f in refreshed.fields { map[f.key] = f.value }
                        editedValues = map
                    }
                } catch {
                    errors.append("资料保存失败：\(error.localizedDescription)")
                }
            }
        }

        // 3) E-Mobile 在线工作状态（/emp/api/baseuser/workcond/set）
        if let baseEmp = empProfile {
            let trimmedStatus = workStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
            let targetIcon = trimmedStatus.isEmpty ? "" : workStatusIcon.trimmingCharacters(in: .whitespacesAndNewlines)
            let statusChanged = statusClearRequested
                || trimmedStatus != baseEmp.workCondText
                || (trimmedStatus.isEmpty ? !baseEmp.workCondIcon.isEmpty : (targetIcon != baseEmp.workCondIcon))
            if statusChanged {
                do {
                    try await chat.updateMyWorkStatus(text: trimmedStatus, icon: targetIcon)
                    statusClearRequested = false
                    if let fresh = try? await chat.fetchMyProfileDetail() {
                        empProfile = fresh
                        workStatusText = fresh.workCondText
                        workStatusIcon = fresh.workCondIcon
                    } else if let updated = chat.myEmpProfile {
                        empProfile = updated
                        workStatusText = updated.workCondText
                        workStatusIcon = updated.workCondIcon
                    }
                    anySaved = true
                } catch {
                    errors.append("状态保存失败：\(error.localizedDescription)")
                }
            }
        }

        if errors.isEmpty {
            feedbackMsg = anySaved ? "保存成功" : "保存成功（无变更）"
            try? await Task.sleep(nanoseconds: 450_000_000)
            dismiss()
        } else {
            feedbackMsg = (anySaved ? "部分保存成功；" : "") + errors.joined(separator: "；")
        }
    }

    private static func compressAvatarJPEG(_ raw: Data) -> Data? {
        #if os(macOS)
        guard let nsImg = NSImage(data: raw), nsImg.size.width > 0, nsImg.size.height > 0 else { return nil }
        let scale = min(1.0, 400.0 / max(nsImg.size.width, nsImg.size.height))
        let tw = max(1, Int(round(nsImg.size.width * scale)))
        let th = max(1, Int(round(nsImg.size.height * scale)))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: tw, pixelsHigh: th,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: tw, height: th)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        nsImg.draw(in: NSRect(x: 0, y: 0, width: tw, height: th))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
        #else
        guard let uiImg = UIImage(data: raw), uiImg.size.width > 0, uiImg.size.height > 0 else { return nil }
        let scale = min(1.0, 400.0 / max(uiImg.size.width, uiImg.size.height))
        let sz = CGSize(width: max(1, round(uiImg.size.width * scale)), height: max(1, round(uiImg.size.height * scale)))
        let out = UIGraphicsImageRenderer(size: sz).image { _ in uiImg.draw(in: CGRect(origin: .zero, size: sz)) }
        return out.jpegData(compressionQuality: 0.8)
        #endif
    }
}
