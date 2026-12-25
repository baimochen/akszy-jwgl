#if os(macOS)
import Foundation
import SwiftUI
import AppKit

@MainActor
final class DingTalkChatStore: ObservableObject {
    private struct DiskCache: Codable {
        let selfProfile: DWSBridge.Chat.SelfProfile?
        let conversations: [DWSBridge.Chat.Conversation]
        let messagesByConv: [String: [DWSBridge.Chat.Message]]
        let lastReadTimeByConv: [String: String]?
        let lastReadMsgIdByConv: [String: String]?
    }

    @Published var selfProfile: DWSBridge.Chat.SelfProfile? = nil
    @Published var conversations: [DWSBridge.Chat.Conversation] = []
    @Published var selectedConversationId: String? = nil
    @Published var messagesByConv: [String: [DWSBridge.Chat.Message]] = [:]
    @Published var hasMoreByConv: [String: Bool] = [:]
    @Published var nextCursorByConv: [String: String] = [:]

    @Published var loadingList = false
    @Published var loadingMessages = false
    @Published var loadingOlder = false
    @Published var sending = false
    @Published var downloadingResourceId: String? = nil
    @Published var activeImageDownloads: Set<String> = []
    @Published var failedImageDownloads: Set<String> = []
    @Published var cachedMediaRevision = 0
    @Published var dwsInstalled = false
    @Published var loggedIn = false
    @Published var statusChecked = false
    @Published var errorMessage = ""
    @Published var toastMessage = ""

    @Published var replyTarget: DWSBridge.Chat.Message? = nil
    @Published var readStatusDialog: DWSBridge.Chat.ReadStatusSummary? = nil

    private var pollTask: Task<Void, Never>? = nil
    private var didInitialLoad = false
    private var didRestoreCache = false
    private var lastReadTimeByConv: [String: String] = [:]
    private var lastReadMsgIdByConv: [String: String] = [:]

    var unreadCount: Int {
        conversations.filter(\.isUnread).count
    }

    var selectedConversation: DWSBridge.Chat.Conversation? {
        guard let id = selectedConversationId else { return nil }
        return conversations.first { $0.id == id }
    }

    var currentMessages: [DWSBridge.Chat.Message] {
        guard let id = selectedConversationId else { return [] }
        return messagesByConv[id] ?? []
    }

    var canLoadOlderForSelected: Bool {
        guard let id = selectedConversationId else { return false }
        return (hasMoreByConv[id] ?? false) && !(nextCursorByConv[id]?.isEmpty ?? true)
    }

    init() {
        restoreCache()
    }

    func isSelfMessage(_ msg: DWSBridge.Chat.Message) -> Bool {
        if msg.isSending { return true }
        if let me = selfProfile {
            if !me.openDingTalkId.isEmpty && msg.senderOpenDingTalkId == me.openDingTalkId {
                return true
            }
            if !me.name.isEmpty && msg.sender == me.name {
                return true
            }
        }
        return false
    }

    func loadIfNeeded() async {
        guard !didInitialLoad else { return }
        didInitialLoad = true
        await refreshAll()
    }

    func refreshUnreadSilently() async {
        let st = await DWSBridge.status()
        dwsInstalled = (st["installed"] as? Bool) ?? false
        loggedIn = (st["loggedIn"] as? Bool) ?? false
        statusChecked = true
        guard loggedIn else { return }
        if selfProfile == nil {
            selfProfile = try? await DWSBridge.Chat.fetchSelf()
        }
        if let list = try? await DWSBridge.Chat.fetchConversations() {
            conversations = applyLocalReadState(to: mergePreviews(into: list))
            saveCache()
        }
    }

    func refreshAll() async {
        loadingList = true
        errorMessage = ""
        defer { loadingList = false }

        let st = await DWSBridge.status()
        dwsInstalled = (st["installed"] as? Bool) ?? false
        loggedIn = (st["loggedIn"] as? Bool) ?? false
        statusChecked = true

        guard dwsInstalled else {
            errorMessage = "未检测到内置钉钉 dws CLI"
            return
        }
        guard loggedIn else {
            errorMessage = "钉钉 dws 尚未登录，请先在终端完成一次授权"
            return
        }

        if selfProfile == nil {
            selfProfile = try? await DWSBridge.Chat.fetchSelf()
        }

        do {
            let list = try await DWSBridge.Chat.fetchConversations()
            conversations = applyLocalReadState(to: mergePreviews(into: list))
            if selectedConversationId == nil, let first = conversations.first {
                selectedConversationId = first.id
            }
            if let cur = selectedConversationId {
                markConversationRead(cur, persist: false)
                await loadMessages(for: cur, showSpinner: messagesByConv[cur] == nil)
            }
            saveCache()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectConversation(_ id: String) {
        selectedConversationId = id
        replyTarget = nil
        errorMessage = ""
        markConversationRead(id, persist: true)
        Task {
            await loadMessages(for: id, showSpinner: messagesByConv[id] == nil)
        }
    }

    func loadMessages(for conversationId: String, showSpinner: Bool = true) async {
        if showSpinner { loadingMessages = true }
        defer { if showSpinner { loadingMessages = false } }
        do {
            let page = try await DWSBridge.Chat.fetchMessagePage(conversationId: conversationId, limit: 35)
            // 保留仍处于发送中/失败态的本地乐观气泡，避免被刷新瞬间覆盖
            let localPending = (messagesByConv[conversationId] ?? []).filter { $0.isSending || $0.sendError != nil }
            let merged = mergeMessages(existing: localPending, incoming: page.messages)
            messagesByConv[conversationId] = merged
            hasMoreByConv[conversationId] = page.hasMore
            nextCursorByConv[conversationId] = page.nextCursor
            updatePreview(for: conversationId, messages: merged)
            if selectedConversationId == conversationId {
                markConversationRead(conversationId, persist: false)
            }
            saveCache()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 增量轮询：使用 `--direction newer` 只拉取最新消息，降低 dws 调用开销
    func pollIncremental(for conversationId: String) async {
        let existing = messagesByConv[conversationId] ?? []
        guard let lastTime = existing.last(where: { !$0.isSending && !$0.createTime.isEmpty })?.createTime else {
            await loadMessages(for: conversationId, showSpinner: false)
            return
        }
        do {
            let page = try await DWSBridge.Chat.fetchMessagePage(
                conversationId: conversationId,
                limit: 30,
                time: lastTime,
                direction: "newer"
            )
            guard !page.messages.isEmpty else { return }
            let merged = mergeMessages(existing: existing, incoming: page.messages)
            messagesByConv[conversationId] = merged
            updatePreview(for: conversationId, messages: merged)
            if selectedConversationId == conversationId {
                markConversationRead(conversationId, persist: false)
            }
            saveCache()
        } catch {
            // 静默增量失败时不打扰用户
        }
    }

    /// 向上分页拉取更早历史消息
    func loadOlderMessages() async {
        guard let cid = selectedConversationId,
              !loadingOlder,
              let cursor = nextCursorByConv[cid],
              !cursor.isEmpty else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        do {
            let page = try await DWSBridge.Chat.fetchMessagePage(
                conversationId: cid,
                limit: 35,
                time: cursor,
                direction: "older"
            )
            let existing = messagesByConv[cid] ?? []
            let merged = mergeMessages(existing: existing, incoming: page.messages)
            messagesByConv[cid] = merged
            hasMoreByConv[cid] = page.hasMore
            nextCursorByConv[cid] = page.nextCursor
            saveCache()
        } catch {
            errorMessage = "加载历史消息失败：\(error.localizedDescription)"
        }
    }

    func sendText(_ rawText: String) async -> Bool {
        guard let cid = selectedConversationId else { return false }
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return false }
        sending = true
        errorMessage = ""

        let tempId = "pending_\(UUID().uuidString)"
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let replySnapshot = replyTarget.flatMap { target in
            (!target.id.hasPrefix("pending_") && !target.senderOpenDingTalkId.isEmpty) ? target : nil
        }
        let optimistic = DWSBridge.Chat.Message(
            id: tempId,
            conversationId: cid,
            text: text,
            sender: selfProfile?.name ?? "我",
            senderOpenDingTalkId: selfProfile?.openDingTalkId ?? "",
            createTime: fmt.string(from: Date()),
            messageType: replySnapshot != nil ? "reply" : "text",
            quotedSender: replySnapshot?.sender ?? "",
            quotedContent: replySnapshot?.text ?? "",
            attachments: [],
            isSending: true
        )
        var cur = messagesByConv[cid] ?? []
        cur.append(optimistic)
        messagesByConv[cid] = cur
        replyTarget = nil

        defer { sending = false }

        do {
            let outcome: DWSBridge.Chat.SendOutcome
            if let target = replySnapshot {
                outcome = try await DWSBridge.Chat.replyMessage(
                    conversationId: cid,
                    refMsgId: target.id,
                    refSenderId: target.senderOpenDingTalkId,
                    content: text
                )
            } else {
                outcome = try await DWSBridge.Chat.sendMessage(conversationId: cid, content: text)
            }

            // 对齐官方 dws 链路：立即用 query-send-status 换取真实 openMessageId，方便立刻撤回/查已读
            let realId = await DWSBridge.Chat.resolveSentMessageId(openTaskId: outcome.openTaskId)
            if var list = messagesByConv[cid], let idx = list.firstIndex(where: { $0.id == tempId }) {
                if let realId, !realId.isEmpty {
                    list[idx] = DWSBridge.Chat.Message(
                        id: realId,
                        conversationId: cid,
                        text: text,
                        sender: optimistic.sender,
                        senderOpenDingTalkId: optimistic.senderOpenDingTalkId,
                        createTime: optimistic.createTime,
                        messageType: optimistic.messageType,
                        quotedSender: optimistic.quotedSender,
                        quotedContent: optimistic.quotedContent,
                        attachments: [],
                        isSending: false
                    )
                } else {
                    // 暂未拿到真实 ID 时保留气泡（标记已完成），等重拉成功后自然对齐，避免闪烁或消息消失
                    list[idx].isSending = false
                }
                messagesByConv[cid] = list
                updatePreview(for: cid, messages: list)
                saveCache()
            }
            if realId == nil {
                try? await Task.sleep(nanoseconds: 500_000_000)
                await loadMessages(for: cid, showSpinner: false)
            }
            return true
        } catch {
            if var list = messagesByConv[cid], let idx = list.firstIndex(where: { $0.id == tempId }) {
                list[idx].isSending = false
                list[idx].sendError = error.localizedDescription
                messagesByConv[cid] = list
            }
            errorMessage = "发送失败：\(error.localizedDescription)"
            return false
        }
    }

    func sendFile(_ url: URL) async {
        guard let cid = selectedConversationId, !sending else { return }
        sending = true
        errorMessage = ""
        defer { sending = false }

        do {
            _ = try await DWSBridge.Chat.sendFile(conversationId: cid, fileURL: url)
            showToast("已发送文件：\(url.lastPathComponent)")
            try? await Task.sleep(nanoseconds: 700_000_000)
            await loadMessages(for: cid, showSpinner: false)
        } catch {
            errorMessage = "文件发送失败：\(error.localizedDescription)"
        }
    }

    func recall(_ msg: DWSBridge.Chat.Message) async {
        guard !msg.id.hasPrefix("pending_"), !sending else { return }
        errorMessage = ""
        do {
            try await DWSBridge.Chat.recallMessage(conversationId: msg.conversationId, messageId: msg.id)
            if var list = messagesByConv[msg.conversationId] {
                list.removeAll { $0.id == msg.id }
                messagesByConv[msg.conversationId] = list
                updatePreview(for: msg.conversationId, messages: list)
                saveCache()
            }
            showToast("已撤回消息")
        } catch {
            errorMessage = "撤回失败：\(error.localizedDescription)"
        }
    }

    func checkReadStatus(_ msg: DWSBridge.Chat.Message) async {
        guard !msg.id.hasPrefix("pending_") else { return }
        errorMessage = ""
        do {
            readStatusDialog = try await DWSBridge.Chat.fetchReadStatus(
                conversationId: msg.conversationId,
                messageId: msg.id
            )
        } catch {
            errorMessage = "查询已读状态失败：\(error.localizedDescription)"
        }
    }

    /// 自动在后台静默下载图片资源用于气泡内直接预览（并发去重，失败记录防止死循环重试）
    func ensureImageCached(_ resource: DWSBridge.Chat.ResourceRef, message: DWSBridge.Chat.Message, forceRetry: Bool = false) async {
        let rid = resource.resourceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rid.isEmpty else { return }
        if DWSBridge.Chat.cachedResourceURL(for: resource) != nil { return }
        if activeImageDownloads.contains(rid) { return }
        if !forceRetry && failedImageDownloads.contains(rid) { return }
        // 控制后台并发上限，防止进群瞬间同时起几十个 dws 进程
        if !forceRetry && activeImageDownloads.count >= 2 {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            if DWSBridge.Chat.cachedResourceURL(for: resource) != nil || activeImageDownloads.contains(rid) { return }
            if activeImageDownloads.count >= 3 { return }
        }
        activeImageDownloads.insert(rid)
        failedImageDownloads.remove(rid)
        defer { activeImageDownloads.remove(rid) }

        do {
            _ = try await DWSBridge.Chat.downloadResource(
                resource: resource,
                messageId: message.id,
                conversationId: message.conversationId
            )
            cachedMediaRevision += 1
        } catch {
            failedImageDownloads.insert(rid)
        }
    }

    func downloadAndOpenResource(_ resource: DWSBridge.Chat.ResourceRef, message: DWSBridge.Chat.Message, openExternally: Bool = true) async {
        guard downloadingResourceId == nil else { return }
        downloadingResourceId = resource.resourceId
        errorMessage = ""
        defer { downloadingResourceId = nil }
        do {
            let localURL = try await DWSBridge.Chat.downloadResource(
                resource: resource,
                messageId: message.id,
                conversationId: message.conversationId
            )
            failedImageDownloads.remove(resource.resourceId)
            cachedMediaRevision += 1
            showToast("已下载：\(localURL.lastPathComponent)")
            if openExternally {
                NSWorkspace.shared.open(localURL)
            }
        } catch {
            errorMessage = "下载附件失败：\(error.localizedDescription)"
        }
    }

    func startDirectMessage(to user: DWSBridge.Chat.ContactUser, text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !sending else { return false }
        sending = true
        errorMessage = ""
        defer { sending = false }

        do {
            _ = try await DWSBridge.Chat.sendDirectMessage(
                userId: user.userId,
                openDingTalkId: user.openDingTalkId,
                content: trimmed
            )
            showToast("已发送给 \(user.name)")
            try? await Task.sleep(nanoseconds: 900_000_000)
            await refreshAll()
            if let hit = conversations.first(where: { $0.type == "direct" && $0.name == user.name }) {
                selectConversation(hit.id)
            }
            return true
        } catch {
            errorMessage = "发起单聊失败：\(error.localizedDescription)"
            return false
        }
    }

    func startPolling() {
        stopPolling()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard !Task.isCancelled, let self, self.loggedIn else { continue }
                if let list = try? await DWSBridge.Chat.fetchConversations() {
                    self.conversations = self.applyLocalReadState(to: self.mergePreviews(into: list))
                    self.saveCache()
                }
                if let cid = self.selectedConversationId {
                    await self.pollIncremental(for: cid)
                }
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: - 合并与本地缓存（0600 权限）

    private func mergeMessages(
        existing: [DWSBridge.Chat.Message],
        incoming: [DWSBridge.Chat.Message]
    ) -> [DWSBridge.Chat.Message] {
        var byId: [String: DWSBridge.Chat.Message] = [:]
        for m in existing { byId[m.id] = m }
        for m in incoming { byId[m.id] = m }
        return byId.values.sorted { lhs, rhs in
            if lhs.createTime != rhs.createTime { return lhs.createTime < rhs.createTime }
            return lhs.id < rhs.id
        }
    }

    private func mergePreviews(into list: [DWSBridge.Chat.Conversation]) -> [DWSBridge.Chat.Conversation] {
        list.map { item in
            var copy = item
            if let last = messagesByConv[item.id]?.last {
                let rawTxt = last.text.isEmpty ? "[\(last.messageType)]" : last.text
                let txt = DingTalkMessageFormatter.previewSummary(rawTxt)
                copy.lastPreview = copy.isGroup ? "\(last.sender)：\(txt)" : txt
                if copy.latestTime.isEmpty { copy.latestTime = last.createTime }
            }
            return copy
        }
    }

    private func updatePreview(for conversationId: String, messages: [DWSBridge.Chat.Message]) {
        guard let last = messages.last,
              let idx = conversations.firstIndex(where: { $0.id == conversationId }) else { return }
        let rawTxt = last.text.isEmpty ? "[\(last.messageType)]" : last.text
        let txt = DingTalkMessageFormatter.previewSummary(rawTxt)
        conversations[idx].lastPreview = conversations[idx].isGroup ? "\(last.sender)：\(txt)" : txt
        if last.createTime > conversations[idx].latestTime {
            conversations[idx].latestTime = last.createTime
        }
    }

    // MARK: - 持久化本地已读水位（弥补钉钉 dws CLI 无 mark-read 接口导致服务端反复推未读）

    private func markConversationRead(_ id: String, persist: Bool) {
        if let idx = conversations.firstIndex(where: { $0.id == id }) {
            conversations[idx].isUnread = false
            let latestConvTime = conversations[idx].latestTime
            if !latestConvTime.isEmpty {
                let prev = lastReadTimeByConv[id] ?? ""
                if latestConvTime > prev {
                    lastReadTimeByConv[id] = latestConvTime
                }
            }
        }
        if let lastMsg = messagesByConv[id]?.last(where: { !$0.isSending }) {
            if !lastMsg.createTime.isEmpty {
                let prev = lastReadTimeByConv[id] ?? ""
                if lastMsg.createTime > prev {
                    lastReadTimeByConv[id] = lastMsg.createTime
                }
            }
            if !lastMsg.id.isEmpty && !lastMsg.id.hasPrefix("pending_") {
                lastReadMsgIdByConv[id] = lastMsg.id
            }
        }
        if lastReadTimeByConv[id] == nil {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
            lastReadTimeByConv[id] = fmt.string(from: Date())
        }
        if persist {
            saveCache()
        }
    }

    private func applyLocalReadState(to list: [DWSBridge.Chat.Conversation]) -> [DWSBridge.Chat.Conversation] {
        list.map { item in
            var copy = item
            if copy.id == selectedConversationId {
                copy.isUnread = false
                return copy
            }
            if copy.isUnread, let readTime = lastReadTimeByConv[copy.id] {
                let lastMsg = messagesByConv[copy.id]?.last(where: { !$0.isSending })
                let sameLastMsg = (lastMsg != nil && lastMsg?.id == lastReadMsgIdByConv[copy.id])
                let convTime = copy.latestTime
                if !convTime.isEmpty {
                    if convTime <= readTime { copy.isUnread = false }
                } else if sameLastMsg || lastMsg == nil {
                    copy.isUnread = false
                }
            }
            return copy
        }
    }

    private func restoreCache() {
        guard !didRestoreCache else { return }
        didRestoreCache = true
        let url = DWSBridge.Chat.cacheFileURL
        guard let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(DiskCache.self, from: data) else { return }
        selfProfile = cached.selfProfile
        messagesByConv = cached.messagesByConv
        lastReadTimeByConv = cached.lastReadTimeByConv ?? [:]
        lastReadMsgIdByConv = cached.lastReadMsgIdByConv ?? [:]
        conversations = applyLocalReadState(to: cached.conversations)
        if selectedConversationId == nil {
            selectedConversationId = conversations.first?.id
        }
    }

    private func saveCache() {
        let trimmedMsgs = messagesByConv.mapValues { Array($0.suffix(60)) }
        let payload = DiskCache(
            selfProfile: selfProfile,
            conversations: conversations,
            messagesByConv: trimmedMsgs,
            lastReadTimeByConv: lastReadTimeByConv,
            lastReadMsgIdByConv: lastReadMsgIdByConv
        )
        guard let data = try? JSONEncoder().encode(payload) else { return }
        let url = DWSBridge.Chat.cacheFileURL
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func showToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self.toastMessage == msg { self.toastMessage = "" }
        }
    }
}
#endif
