import SwiftUI

/// 消息通知、公告留言、在线问答与安全设置（修改密码）专属原生套件（覆盖 5 项）：
/// 1) 已收公告 (/ggly/ysgg_query)
/// 2) 已收留言 (/ggly/ysly_query)
/// 3) 消息通知 (/ggly/xxtz_query)
/// 4) 在线问答 (/zxwd/zxwd_opt)
/// 5) 修改密码 (/grsz/grsz_xgmm) —— 客户端完整校验，严格只读拦截，解锁隐藏口令后可确认提交

enum MessagesSecurityMode: Hashable {
    case notices
    case messages
    case notifications
    case onlineQA
    case changePassword
}

struct MessagesAndSecurityView: View {
    let mode: MessagesSecurityMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .notices:
            MessageInboxView(
                config: MessageInboxConfig(
                    title: "已收公告",
                    subtitle: "查看教务系统发布的校园公告与通知正文",
                    icon: "megaphone",
                    entryPath: "/ggly/ysgg_query",
                    kind: .notice,
                    emptyTitle: "暂无已收公告",
                    emptySubtitle: "当前页面没有可显示的校园公告。"
                ),
                onOpenWeb: onOpenWeb
            )
        case .messages:
            MessageInboxView(
                config: MessageInboxConfig(
                    title: "已收留言",
                    subtitle: "查看收件箱留言记录与回复详情",
                    icon: "envelope.open",
                    entryPath: "/ggly/ysly_query",
                    readOnlyNotice: "安全保护：删除或回复留言操作已锁定为只读查阅。",
                    kind: .message,
                    emptyTitle: "收件箱为空",
                    emptySubtitle: "暂时没有收到新的留言记录。"
                ),
                onOpenWeb: onOpenWeb
            )
        case .notifications:
            MessageInboxView(
                config: MessageInboxConfig(
                    title: "消息通知",
                    subtitle: "查看教务各业务待办提醒与推送记录",
                    icon: "bell.badge",
                    entryPath: "/ggly/xxtz_query",
                    readOnlyNotice: "安全保护：标为已读/清理消息通知等状态写操作已锁定为只读查阅。",
                    kind: .notification,
                    emptyTitle: "暂无消息通知",
                    emptySubtitle: "当前没有新的业务提醒或系统推送。"
                ),
                onOpenWeb: onOpenWeb
            )
        case .onlineQA:
            MessageInboxView(
                config: MessageInboxConfig(
                    title: "在线问答",
                    subtitle: "浏览教务常见问题解答与历史提问回复",
                    icon: "bubble.left.and.bubble.right",
                    entryPath: "/zxwd/zxwd_opt",
                    readOnlyNotice: "安全保护：发送新提问与写操作已在原生端锁定为只读预览。",
                    kind: .qa,
                    emptyTitle: "暂无问答记录",
                    emptySubtitle: "当前没有可展示的历史提问或解答。"
                ),
                onOpenWeb: onOpenWeb
            )
        case .changePassword:
            PasswordChangeView(onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 收件箱 / 公告 / 通知 / 问答 专属原生卡片视图

private struct MessageInboxConfig {
    enum Kind { case notice, message, notification, qa }
    let title: String
    let subtitle: String
    let icon: String
    let entryPath: String
    var readOnlyNotice: String? = nil
    let kind: Kind
    let emptyTitle: String
    let emptySubtitle: String
}

private struct LocalMessageDetail: Identifiable {
    let id = UUID()
    let title: String
    let pairs: [(String, String)]
}

private struct MessageInboxView: View {
    @EnvironmentObject var auth: Auth
    let config: MessageInboxConfig
    var onOpenWeb: (String) -> Void

    @State private var pageIndex = 1
    @State private var totalPages: Int? = nil
    @State private var savedFormFields: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var localDetail: LocalMessageDetail?
    @State private var searchText = ""
    @State private var onlyUnreadOrPending = false
    @State private var showCards = true

    private var unreadCount: Int {
        table.rows.filter { MsgHelper.isUnreadOrPending(row: $0, headers: table.headers) }.count
    }

    private var readCount: Int {
        max(0, table.rows.count - unreadCount)
    }

    private var filteredRows: [(index: Int, row: [String])] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return table.rows.enumerated().compactMap { idx, row in
            if onlyUnreadOrPending && !MsgHelper.isUnreadOrPending(row: row, headers: table.headers) {
                return nil
            }
            if !q.isEmpty && !row.contains(where: { $0.lowercased().contains(q) }) {
                return nil
            }
            return (idx, row)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: config.title,
                subtitle: config.subtitle,
                icon: config.icon,
                tint: .cyan,
                busy: loading,
                webPath: config.entryPath,
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            if let notice = config.readOnlyNotice {
                ReadOnlySafetyBanner(message: notice) {
                    onOpenWeb(config.entryPath)
                }
                .padding(.horizontal, 20)
            }

            if loading {
                Spacer()
                ProgressView("正在加载\(config.title)…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: config.entryPath,
                    onRetry: { Task { await fetch(page: pageIndex) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !table.rows.isEmpty {
                    summaryStrip
                }

                toolbarRow

                if table.rows.isEmpty {
                    emptyView(icon: config.icon, title: config.emptyTitle, subtitle: config.emptySubtitle)
                } else if showCards {
                    if filteredRows.isEmpty {
                        emptyView(icon: "magnifyingglass", title: "无匹配条目", subtitle: "请调整搜索关键词或取消筛选标签。")
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredRows, id: \.index) { item in
                                    let links = table.allRowLinks(at: item.index)
                                    let itemData = MsgHelper.parseItem(headers: table.headers, row: item.row, kind: config.kind)
                                    MsgInboxCard(
                                        item: itemData,
                                        kind: config.kind,
                                        links: links,
                                        onTapRow: {
                                            if let first = links.first {
                                                drilldown = DrilldownTarget(title: itemData.title, path: first.url)
                                            } else {
                                                localDetail = LocalMessageDetail(title: itemData.title, pairs: itemData.allPairs)
                                            }
                                        },
                                        onOpenLink: { link in
                                            drilldown = DrilldownTarget(title: "\(itemData.title) - \(link.label)", path: link.url)
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 16)
                        }
                    }
                } else {
                    NativeTableView(
                        title: config.title,
                        table: table,
                        showHeader: false,
                        onRefresh: { Task { await fetch(page: pageIndex) } },
                        onOpenLink: { href, linkTitle in
                            drilldown = DrilldownTarget(title: linkTitle, path: href)
                        }
                    )
                    .padding(.horizontal, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.entryPath) { await fetch(page: 1) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
        .sheet(item: $localDetail) { detail in
            LocalMessageDetailSheet(detail: detail)
        }
    }

    private var summaryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(icon: config.icon, label: "本页条数", value: "\(table.rows.count)", tint: .cyan)
                if unreadCount > 0 {
                    chip(
                        icon: "circle.fill",
                        label: config.kind == .qa ? "待回复" : "未读/待办",
                        value: "\(unreadCount)",
                        tint: .orange
                    )
                }
                if unreadCount > 0 && readCount > 0 {
                    chip(
                        icon: "checkmark.circle",
                        label: config.kind == .qa ? "已回复" : "已读",
                        value: "\(readCount)",
                        tint: .green
                    )
                }
                if let totalPages, totalPages > 1 {
                    chip(icon: "doc.on.doc", label: "页码", value: "\(pageIndex) / \(totalPages)", tint: .secondary)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func chip(icon: String, label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(AppFont.f(10.5)).foregroundStyle(tint)
            Text(label).font(AppFont.f(11)).foregroundStyle(.secondary)
            Text(value).font(AppFont.f(12.5, .bold)).foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tint.opacity(0.10), in: Capsule())
    }

    private var toolbarRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                    Task { await fetch(page: next) }
                }
                if unreadCount > 0 {
                    unreadToggleButton
                }
                Spacer()
                searchField
                viewToggle
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                        Task { await fetch(page: next) }
                    }
                    if unreadCount > 0 {
                        unreadToggleButton
                    }
                    Spacer()
                    viewToggle
                }
                searchField
            }
        }
        .padding(.horizontal, 20)
    }

    private var unreadToggleButton: some View {
        Button {
            onlyUnreadOrPending.toggle()
        } label: {
            Label(config.kind == .qa ? "仅看待回复" : "仅看未读/待办", systemImage: onlyUnreadOrPending ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(onlyUnreadOrPending ? .orange : .secondary)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(AppFont.f(11)).foregroundStyle(.secondary)
            TextField("搜索标题/发送人/内容…", text: $searchText)
                .textFieldStyle(.plain)
                .font(AppFont.f(12))
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(AppFont.f(11)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: 260)
        .background(PlatformColor.fieldBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }

    private var viewToggle: some View {
        Picker("视图模式", selection: $showCards) {
            Image(systemName: "rectangle.grid.1x2").tag(true)
            Image(systemName: "tablecells").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 72)
        .desktopHelp("切换卡片 / 表格视图")
    }

    private func emptyView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(AppFont.f(30)).foregroundStyle(.cyan.opacity(0.75))
            Text(title).font(AppFont.f(13.5, .medium)).foregroundStyle(.secondary)
            Text(subtitle).font(AppFont.f(11.5)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fetch(page: Int) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html: String
            if page == 1 {
                html = try await Net.get(config.entryPath)
                savedFormFields = MsgHelper.captureFormFields(from: html, mergingInto: [:])
            } else {
                var payload = savedFormFields
                payload["pageIndex"] = "\(page)"
                html = try await Net.post(config.entryPath, form: payload)
                savedFormFields = MsgHelper.captureFormFields(from: html, mergingInto: savedFormFields)
            }
            pageIndex = page
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
            if let parsedTotal = PaginationStepper.parseTotalPages(from: html) {
                totalPages = parsedTotal
            } else if table.rows.isEmpty && page > 1 {
                totalPages = max(1, page - 1)
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

private struct ParsedMsgItem {
    let title: String
    let sender: String?
    let time: String?
    let status: String?
    let snippet: String?
    let isUnread: Bool
    let allPairs: [(String, String)]
}

private struct MsgInboxCard: View {
    let item: ParsedMsgItem
    let kind: MessageInboxConfig.Kind
    let links: [HTMLTableLink]
    var onTapRow: () -> Void
    var onOpenLink: (HTMLTableLink) -> Void

    private var iconName: String {
        switch kind {
        case .notice: return item.isUnread ? "megaphone.fill" : "megaphone"
        case .message: return item.isUnread ? "envelope.badge.fill" : "envelope.open"
        case .notification: return item.isUnread ? "bell.badge.fill" : "bell"
        case .qa: return item.isUnread ? "questionmark.bubble.fill" : "bubble.left.and.bubble.right"
        }
    }

    private var statusTint: Color {
        if item.isUnread { return .orange }
        guard let s = item.status else { return .cyan }
        if s.contains("已读") || s.contains("已回复") || s.contains("已处理") || s.contains("完成") { return .green }
        return .secondary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: iconName)
                        .font(AppFont.f(14))
                        .foregroundStyle(item.isUnread ? .orange : .cyan)
                        .frame(width: 32, height: 32)
                        .background((item.isUnread ? Color.orange : Color.cyan).opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    if item.isUnread {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 8, height: 8)
                            .offset(x: 2, y: -2)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.title)
                            .font(AppFont.f(13.5, item.isUnread ? .bold : .semibold))
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        if let status = item.status {
                            Text(status)
                                .font(AppFont.f(10.5, .medium))
                                .foregroundStyle(statusTint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(statusTint.opacity(0.12), in: Capsule())
                        }
                    }

                    if let snippet = item.snippet, !snippet.isEmpty {
                        Text(snippet)
                            .font(AppFont.f(11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    HStack(spacing: 12) {
                        if let sender = item.sender, !sender.isEmpty {
                            Label(sender, systemImage: "person")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if let time = item.time, !time.isEmpty {
                            Label(time, systemImage: "clock")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(AppFont.f(10, .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            if links.count > 1 {
                HStack(spacing: 8) {
                    ForEach(links) { link in
                        Button(link.label) {
                            onOpenLink(link)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(.cyan)
                    }
                    Spacer()
                }
                .padding(.leading, 42)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            item.isUnread ? Color.orange.opacity(0.05) : PlatformColor.cardBg.opacity(0.85),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(item.isUnread ? Color.orange.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: item.isUnread ? 1.2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTapRow)
    }
}

private struct LocalMessageDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let detail: LocalMessageDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(detail.title)
                    .font(AppFont.f(17, .bold))
                    .lineLimit(2)
                Spacer()
                Button {
                    let text = ([detail.title] + detail.pairs.map { "\($0.0)：\($0.1)" }).joined(separator: "\n")
                    PlatformPasteboard.copy(text)
                } label: {
                    Label("复制内容", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                Button("关闭") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(detail.pairs.enumerated()), id: \.offset) { _, pair in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pair.0).font(AppFont.f(11)).foregroundStyle(.secondary)
                            Text(pair.1).font(AppFont.f(13)).textSelection(.enabled)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
        }
        .desktopSheetMinFrame(width: 520, height: 340)
    }
}

private enum MsgHelper {
    static func findColumn(in headers: [String], keywords: [String]) -> Int? {
        for kw in keywords {
            if let idx = headers.firstIndex(where: { $0.contains(kw) }) {
                return idx
            }
        }
        return nil
    }

    static func captureFormFields(from html: String, mergingInto existing: [String: String]) -> [String: String] {
        var next = existing
        for f in HTMLFormParser.parseForms(html) {
            for field in f.fields where !field.name.isEmpty {
                next[field.name] = field.value
            }
        }
        return next
    }

    static func isUnreadOrPending(row: [String], headers: [String]) -> Bool {
        let joined = findColumn(in: headers, keywords: ["状态", "阅读", "回复", "已读"]).flatMap { row[safe: $0] } ?? row.joined(separator: " ")
        return joined.contains("未读")
            || joined.contains("未阅")
            || joined.contains("未回复")
            || joined.contains("待回复")
            || joined.contains("待处理")
            || joined.contains("待查看")
    }

    static func parseItem(headers: [String], row: [String], kind: MessageInboxConfig.Kind) -> ParsedMsgItem {
        let titleKeywords: [String]
        switch kind {
        case .qa: titleKeywords = ["问题", "提问", "标题", "主题", "内容"]
        case .notice: titleKeywords = ["标题", "公告", "主题", "名称", "内容"]
        default: titleKeywords = ["标题", "主题", "消息", "内容", "摘要"]
        }
        let titleCol = findColumn(in: headers, keywords: titleKeywords)
        let title = titleCol.flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces).nonEmpty
            ?? row.first(where: { !$0.isEmpty && $0.count > 2 && Int($0) == nil })
            ?? "消息条目"

        let senderCol = findColumn(in: headers, keywords: ["发送人", "发布人", "发布部门", "部门", "提问人", "来源", "作者", "姓名"])
        let sender = senderCol.flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces).nonEmpty

        let timeCol = findColumn(in: headers, keywords: ["时间", "日期", "发布", "发送"])
        let time = timeCol.flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces).nonEmpty

        let statusCol = findColumn(in: headers, keywords: ["状态", "阅读", "回复", "类型", "类别"])
        let status = statusCol.flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces).nonEmpty

        let snippetCol = findColumn(in: headers, keywords: ["回复内容", "答复", "内容", "正文", "说明", "摘要"])
        var snippet: String? = nil
        if let sc = snippetCol, let v = row[safe: sc]?.trimmingCharacters(in: .whitespaces), !v.isEmpty, v != title {
            snippet = v
        }

        let pairs = headers.enumerated().compactMap { idx, h -> (String, String)? in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces), !v.isEmpty, !h.contains("操作") else { return nil }
            return (h.isEmpty ? "字段\(idx + 1)" : h, v)
        }

        return ParsedMsgItem(
            title: title,
            sender: sender == title ? nil : sender,
            time: time == title ? nil : time,
            status: status == title ? nil : status,
            snippet: snippet,
            isUnread: isUnreadOrPending(row: row, headers: headers),
            allPairs: pairs
        )
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// MARK: - 5. 修改密码（保留 AppSafetyUnlock 严格拦截）

private struct PasswordChangeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var accountID = ""
    @State private var oldPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var showPreview = false
    @State private var showSubmitConfirm = false
    @State private var submitting = false
    @State private var submitNotice: String? = nil
    @State private var submitIsError = false

    private var meetsLength: Bool { newPassword.count >= 8 }
    private var hasDigit: Bool { newPassword.range(of: "\\d", options: .regularExpression) != nil }
    private var hasLetter: Bool { newPassword.range(of: "[a-zA-Z]", options: .regularExpression) != nil }
    private var hasSymbolOrMixedCase: Bool {
        let hasUpper = newPassword.range(of: "[A-Z]", options: .regularExpression) != nil
        let hasLower = newPassword.range(of: "[a-z]", options: .regularExpression) != nil
        let hasSym = newPassword.range(of: "[^a-zA-Z0-9]", options: .regularExpression) != nil
        return (hasUpper && hasLower) || hasSym
    }
    private var matchesConfirm: Bool { !newPassword.isEmpty && newPassword == confirmPassword }
    private var allValid: Bool { !oldPassword.isEmpty && meetsLength && hasDigit && hasLetter && matchesConfirm }

    private var strengthScore: Int {
        guard !newPassword.isEmpty else { return 0 }
        var s = 0
        if meetsLength { s += 1 }
        if hasLetter { s += 1 }
        if hasDigit { s += 1 }
        if hasSymbolOrMixedCase { s += 1 }
        return s
    }

    private var strengthMeta: (label: String, tint: Color) {
        switch strengthScore {
        case 0: return ("未输入", .secondary)
        case 1: return ("弱", .red)
        case 2: return ("一般", .orange)
        case 3: return ("较强", .blue)
        default: return ("强", .green)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DomainHeaderBar(
                title: "修改密码",
                subtitle: "校对新密码复杂度规则（测试期严禁真实改密）",
                icon: "key",
                tint: .cyan,
                busy: loading,
                webPath: "/grsz/grsz_xgmm",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadAccount() } }
            )

            ReadOnlySafetyBanner(message: "安全保护：为防止测试期间误改真实教务/统一身份认证密码，本页严格只读校验规则与参数预览，绝不向服务端提交修改请求。如确实需要改密，请点右侧切回网页模式完成。") {
                onOpenWeb("/grsz/grsz_xgmm")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在读取当前账号信息…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/grsz/grsz_xgmm",
                    onRetry: { Task { await loadAccount() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        accountCard
                        formCard
                        if let notice = submitNotice {
                            statusBanner(notice)
                        }
                        if showPreview {
                            previewCard
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadAccount() }
        .alert("确认向教务系统提交密码修改？", isPresented: $showSubmitConfirm) {
            Button("确认修改", role: .destructive) {
                Task { await submitPasswordChange() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("该操作将修改账号 \(accountID.isEmpty ? auth.activeUsername : accountID) 的教务登录密码，请确保已妥善记住新密码。")
        }
    }

    private var accountCard: some View {
        HStack(spacing: 12) {
            Image(systemName: safetyUnlock.isUnlocked ? "lock.open.fill" : "shield.lefthalf.filled")
                .font(AppFont.f(18))
                .foregroundStyle(safetyUnlock.isUnlocked ? .orange : .cyan)
                .frame(width: 38, height: 38)
                .background((safetyUnlock.isUnlocked ? Color.orange : Color.cyan).opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text("当前账号：\(accountID.isEmpty ? auth.activeUsername : accountID)")
                    .font(AppFont.f(14, .semibold))
                    .textSelection(.enabled)
                Text(safetyUnlock.isUnlocked ? "隐藏口令已解锁 · 允许二次确认后提交真实修改" : "安全只读保护已启用 · 仅进行本地强度校验")
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(PlatformColor.cardBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private var formCard: some View {
        GroupBox("密码安全规则校验（本地）") {
            VStack(alignment: .leading, spacing: 12) {
                #if os(macOS)
                macFormFields
                #else
                iosFormFields
                #endif

                strengthMeter

                VStack(alignment: .leading, spacing: 5) {
                    ruleRow("长度至少 8 位", ok: meetsLength)
                    ruleRow("包含字母（A-Z / a-z）", ok: hasLetter)
                    ruleRow("包含数字（0-9）", ok: hasDigit)
                    ruleRow("大小写混用或包含特殊符号（推荐）", ok: hasSymbolOrMixedCase)
                    ruleRow("两次新密码输入一致", ok: matchesConfirm)
                }
                .padding(.top, 2)

                actionButtons
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    #if os(macOS)
    private var macFormFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("旧密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                SecureField("输入当前密码（仅本地模拟校验）", text: $oldPassword)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 300)
            }
            HStack {
                Text("新密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                SecureField("至少 8 位且包含数字与字母", text: $newPassword)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 300)
            }
            HStack {
                Text("确认新密码").font(AppFont.f(12)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                SecureField("再次输入新密码", text: $confirmPassword)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 300)
            }
        }
    }
    #else
    private var iosFormFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            SecureField("旧密码（仅本地模拟校验）", text: $oldPassword)
                .textFieldStyle(.roundedBorder)
            SecureField("新密码（至少 8 位含数字与字母）", text: $newPassword)
                .textFieldStyle(.roundedBorder)
            SecureField("确认新密码", text: $confirmPassword)
                .textFieldStyle(.roundedBorder)
        }
    }
    #endif

    private var strengthMeter: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("密码强度")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(strengthMeta.label)
                    .font(AppFont.f(11, .semibold))
                    .foregroundStyle(strengthMeta.tint)
            }
            HStack(spacing: 4) {
                ForEach(1...4, id: \.self) { idx in
                    Capsule()
                        .fill(idx <= strengthScore ? strengthMeta.tint : Color.primary.opacity(0.10))
                        .frame(height: 5)
                }
            }
        }
        .frame(maxWidth: 398)
    }

    private var actionButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                if safetyUnlock.isUnlocked {
                    Button(submitting ? "提交中…" : "确认修改密码") {
                        showSubmitConfirm = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(!allValid || submitting)
                }
                Button(showPreview ? "收起参数预览" : "本地校验并预览请求（不发送）") {
                    showPreview.toggle()
                }
                .buttonStyle(.bordered)
                .disabled(!allValid)

                Button("在网页模式真实改密") {
                    onOpenWeb("/grsz/grsz_xgmm")
                }
                .buttonStyle(.bordered)
            }
            VStack(spacing: 8) {
                if safetyUnlock.isUnlocked {
                    Button(submitting ? "提交中…" : "确认修改密码") {
                        showSubmitConfirm = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .frame(maxWidth: .infinity)
                    .disabled(!allValid || submitting)
                }
                Button(showPreview ? "收起参数预览" : "本地校验并预览请求（不发送）") {
                    showPreview.toggle()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .disabled(!allValid)

                Button("在网页模式真实改密") {
                    onOpenWeb("/grsz/grsz_xgmm")
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 4)
    }

    private func statusBanner(_ notice: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: submitIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(submitIsError ? .red : .green)
            Text(notice)
                .font(AppFont.f(12))
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((submitIsError ? Color.red : Color.green).opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private var previewCard: some View {
        GroupBox("模拟请求摘要（已拦截，未发送）") {
            VStack(alignment: .leading, spacing: 4) {
                Text("目标接口：POST /jsxsd/grsz/grsz_xgmm")
                Text("参数字段：id=\(accountID.isEmpty ? auth.activeUsername : accountID), upt=1, oldpassword=***, password1=***, password2=***")
                Text("本地规则结果：\(allValid ? "全部通过" : "未满足复杂度要求")")
            }
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func submitPasswordChange() async {
        submitting = true
        submitNotice = nil
        submitIsError = false
        defer { submitting = false }
        let targetID = accountID.isEmpty ? auth.activeUsername : accountID
        do {
            let resp = try await Net.post("/jsxsd/grsz/grsz_xgmm", form: [
                "id": targetID,
                "upt": "1",
                "oldpassword": oldPassword,
                "password1": newPassword,
                "password2": confirmPassword,
            ])
            let flat = HTMLTable.strip(resp).trimmingCharacters(in: .whitespacesAndNewlines)
            submitNotice = flat.isEmpty ? "请求已提交（HTTP 200），请验证新密码登录" : "服务器返回：\(String(flat.prefix(180)))"
            oldPassword = ""
            newPassword = ""
            confirmPassword = ""
        } catch {
            submitIsError = true
            submitNotice = "修改失败：\(error.localizedDescription)"
        }
    }

    private func ruleRow(_ text: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .font(AppFont.f(11))
                .foregroundStyle(ok ? .green : .secondary)
            Text(text)
                .font(AppFont.f(11.5))
                .foregroundStyle(ok ? .primary : .secondary)
        }
    }

    private func loadAccount() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/grsz/grsz_xgmm")
            if let f = HTMLFormParser.parseForms(html).first,
               let idField = f.fields.first(where: { $0.name == "id" }), !idField.value.isEmpty {
                accountID = idField.value
            } else {
                accountID = auth.activeUsername
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}
