import CommonCrypto
import Foundation
import SwiftUI
import UserNotifications
#if os(macOS)
import AppKit
#endif

// MARK: - Apple 系统本地消息通知（macOS / iOS 通用；离线时受限于官方 APNs 服务端证书限制）

final class OANotificationHelper: NSObject, UNUserNotificationCenterDelegate {
    static let shared = OANotificationHelper()
    private static var configured = false

    private static var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func configure() {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = shared
        guard !configured else { return }
        configured = true
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func postIncomingNotification(title: String, body: String, peerId: String, badge: Int) {
        updateBadge(count: badge)
        let safeTitle = title.isEmpty ? "OA 新消息" : title
        #if os(macOS)
        DispatchQueue.main.async {
            if isAppBundle && !NSApplication.shared.isActive {
                NSApplication.shared.requestUserAttention(.informationalRequest)
            }
        }
        #endif
        guard isAppBundle else { return }
        configure()

        let center = UNUserNotificationCenter.current()
        center.delegate = shared
        center.getNotificationSettings { settings in
            let deliver: () -> Void = {
                let content = UNMutableNotificationContent()
                content.title = safeTitle
                content.body = body
                content.sound = .default
                content.userInfo = ["peerId": peerId]
                let req = UNNotificationRequest(
                    identifier: "oa-im-\(peerId)-\(UUID().uuidString.prefix(8))",
                    content: content,
                    trigger: nil
                )
                center.add(req) { err in
                    #if os(macOS)
                    if err != nil {
                        postMacFallbackNotification(title: safeTitle, body: body)
                    }
                    #else
                    _ = err
                    #endif
                }
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional:
                deliver()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
                    if ok {
                        deliver()
                    } else {
                        #if os(macOS)
                        postMacFallbackNotification(title: safeTitle, body: body)
                        #endif
                    }
                }
            default:
                #if os(macOS)
                postMacFallbackNotification(title: safeTitle, body: body)
                #endif
            }
        }
    }

    #if os(macOS)
    private static func postMacFallbackNotification(title: String, body: String) {
        DispatchQueue.main.async {
            if let cls = NSClassFromString("NSUserNotification") as? NSObject.Type,
               let centerCls = NSClassFromString("NSUserNotificationCenter") as? NSObject.Type {
                let note = cls.init()
                note.setValue(title, forKey: "title")
                note.setValue(body, forKey: "informativeText")
                note.setValue("NSUserNotificationDefaultSoundName", forKey: "soundName")
                let sel = NSSelectorFromString("defaultUserNotificationCenter")
                if centerCls.responds(to: sel),
                   let defCenter = centerCls.perform(sel)?.takeUnretainedValue() as? NSObject {
                    let deliverSel = NSSelectorFromString("deliverNotification:")
                    if defCenter.responds(to: deliverSel) {
                        _ = defCenter.perform(deliverSel, with: note)
                        return
                    }
                }
            }
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }
    #endif

    static func updateBadge(count: Int) {
        let safe = max(0, count)
        #if os(macOS)
        DispatchQueue.main.async {
            if isAppBundle {
                NSApplication.shared.dockTile.badgeLabel = safe > 0 ? "\(safe)" : nil
            }
        }
        #else
        if isAppBundle {
            if #available(iOS 16.0, *) {
                UNUserNotificationCenter.current().setBadgeCount(safe) { _ in }
            }
        }
        #endif
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge, .list])
    }
}

// MARK: - E-Mobile 7 / Openfire 即时消息模型

struct OAChatConversation: Identifiable, Hashable {
    let id: String              // 对端 userId 或群组 groupId
    let targetId: String        // 原始会话 key（如 "4518,42863"）
    let targetType: Int         // 0=单聊, 1=群聊
    var title: String
    var lastContent: String
    var lastTimeMs: Int64
    var lastSendId: String
    var lastMsgId: String
    var unreadCount: Int
    var avatarPath: String = ""
    var position: String = ""
    var workStatus: String = ""

    var isGroup: Bool { targetType == 1 }

    var shortTitle: String {
        let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count >= 2 ? String(s.suffix(2)) : (s.isEmpty ? "聊" : s)
    }

    var formattedTime: String {
        guard lastTimeMs > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(lastTimeMs) / 1000.0)
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = cal.isDateInToday(date) ? "HH:mm" : "M/d"
        return fmt.string(from: date)
    }
}

struct OAChatMessage: Identifiable, Hashable {
    let id: String
    let fromUserId: String
    let targetId: String
    let objectName: String
    let content: String
    let sendTimeMs: Int64
    var read: Bool
    var peerHasRead: Bool = false
    var isSending: Bool = false
    var sendError: String? = nil

    var formattedTime: String {
        guard sendTimeMs > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(sendTimeMs) / 1000.0)
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = cal.isDateInToday(date) ? "HH:mm" : "M/d HH:mm"
        return fmt.string(from: date)
    }
}

struct OAEmpIMSession {
    let empBaseURL: URL
    let accessToken: String
    let userId: String
    let userName: String
    let udid: String
    let msgToken: String
    let msgDomain: String
    let wsHost: String
    let wsPort: String
    let wsEncrypt: Bool

    static var clientResource: String {
        #if os(macOS)
        return "pc"
        #else
        return "mobile"
        #endif
    }

    static var presenceDevice: String {
        #if os(macOS)
        return "pc"
        #else
        return "mobile"
        #endif
    }

    var xmppNode: String {
        "\(userId)|\(udid.lowercased())"
    }

    var fullJID: String {
        "\(xmppNode)@\(msgDomain)/\(Self.clientResource)"
    }

    var wsURL: URL? {
        let scheme = wsEncrypt ? "wss" : "ws"
        return URL(string: "\(scheme)://\(wsHost):\(wsPort)/ws/")
    }
}

// MARK: - XML Stanza 轻量解析

private final class OAXMLNode {
    let name: String
    var attributes: [String: String]
    var text: String = ""
    var children: [OAXMLNode] = []

    init(name: String, attributes: [String: String] = [:]) {
        self.name = name
        self.attributes = attributes
    }

    func firstChild(named target: String) -> OAXMLNode? {
        if name == target || name.hasSuffix(":\(target)") { return self }
        for child in children {
            if let hit = child.firstChild(named: target) { return hit }
        }
        return nil
    }
}

private final class OAXMLStanzaParser: NSObject, XMLParserDelegate {
    private var stack: [OAXMLNode] = []
    private var root: OAXMLNode?

    static func parse(_ xml: String) -> OAXMLNode? {
        parseAll(xml).first
    }

    static func parseAll(_ xml: String) -> [OAXMLNode] {
        let cleaned = stripControlChars(xml)
        let wrapped = "<wrapper>\(cleaned)</wrapper>"
        guard let data = wrapped.data(using: .utf8) else { return [] }
        let parser = XMLParser(data: data)
        let delegate = OAXMLStanzaParser()
        parser.delegate = delegate
        guard parser.parse(), let root = delegate.root else { return [] }
        return root.children
    }

    private static func stripControlChars(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for scalar in s.unicodeScalars {
            let v = scalar.value
            if v == 0x09 || v == 0x0A || v == 0x0D || (v >= 0x20 && v != 0x7F && !(v >= 0x80 && v <= 0x9F)) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let node = OAXMLNode(name: elementName, attributes: attributeDict)
        if root == nil { root = node }
        stack.last?.children.append(node)
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        _ = stack.popLast()
    }
}

// MARK: - EMP SSO 换票 + Openfire XMPP over WebSocket 客户端

enum OAIMError: LocalizedError {
    case missingSSO(String)
    case authFailed(String)
    case disconnected
    case timeout

    var errorDescription: String? {
        switch self {
        case .missingSSO(let s): return s
        case .authFailed(let s): return "OA 即时通讯认证失败：\(s)"
        case .disconnected: return "OA 即时通讯连接已断开"
        case .timeout: return "OA 即时通讯请求超时"
        }
    }
}

@MainActor
final class OAChatStore: ObservableObject {
    @Published var conversations: [OAChatConversation] = []
    @Published var messagesByPeer: [String: [OAChatMessage]] = [:]
    @Published var isConnecting = false
    @Published var isConnected = false
    @Published var isLoadingConversations = false
    @Published var loadingHistoryPeerId: String?
    @Published var errorMessage: String?
    @Published var currentUserId = ""
    @Published var currentUserName = ""
    @Published var activePeerId: String? = nil
    @Published var sendReadReceipts: Bool = {
        let key = "oa_send_read_receipts"
        return UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }() {
        didSet {
            UserDefaults.standard.set(sendReadReceipts, forKey: "oa_send_read_receipts")
        }
    }

    init() {
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let val = UserDefaults.standard.object(forKey: "oa_send_read_receipts") as? Bool ?? true
                if self.sendReadReceipts != val {
                    self.sendReadReceipts = val
                }
            }
        }
    }

    var totalUnreadCount: Int {
        conversations.reduce(0) { $0 + max(0, $1.unreadCount) }
    }

    private var empSession: OAEmpIMSession?
    private var wsTask: URLSessionWebSocketTask?
    private var wsSession: URLSession?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var activeConnectTask: Task<Void, Error>?
    private var handshakeContinuation: CheckedContinuation<Void, Error>?
    private var pendingIQs: [String: CheckedContinuation<OAXMLNode, Error>] = [:]
    private var pendingOutgoing: [String: (peerId: String, timeoutTask: Task<Void, Never>)] = [:]
    private var handshakeStage: HandshakeStage = .idle
    private var reconnectAttempt = 0
    private var isManualDisconnect = false
    private var isConflictDisconnect = false
    private var pendingHeartbeatId: String?
    private var lastPongAt = Date()
    private var hasSyncedConversationsOnce = false
    private var notifiedMsgIds = Set<String>()

    private enum HandshakeStage {
        case idle
        case waitOpen1
        case waitFeatures1
        case waitChallenge
        case waitAuthResult
        case waitOpen2
        case waitFeatures2
        case waitBind
        case waitSession
        case ready
    }

    func reset() {
        disconnect()
        conversations = []
        messagesByPeer = [:]
        errorMessage = nil
        currentUserId = ""
        currentUserName = ""
        activePeerId = nil
        hasSyncedConversationsOnce = false
        notifiedMsgIds.removeAll()
        empSession = nil
        OANotificationHelper.updateBadge(count: 0)
    }

    func disconnect() {
        isManualDisconnect = true
        isConflictDisconnect = false
        reconnectTask?.cancel()
        reconnectTask = nil
        tearDownTransport()
        isConnecting = false
    }

    private func tearDownTransport() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        pendingHeartbeatId = nil
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
        wsSession?.invalidateAndCancel()
        wsSession = nil
        isConnected = false
        handshakeStage = .idle
        if let hc = handshakeContinuation {
            handshakeContinuation = nil
            hc.resume(throwing: OAIMError.disconnected)
        }
        let iqs = pendingIQs
        pendingIQs.removeAll()
        for (_, cont) in iqs {
            cont.resume(throwing: OAIMError.disconnected)
        }
        let outgoing = pendingOutgoing
        pendingOutgoing.removeAll()
        for (msgId, entry) in outgoing {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: "连接已断开，未确认送达")
        }
    }

    func ensureConnectedAndRefresh() async {
        isManualDisconnect = false
        isConflictDisconnect = false
        reconnectTask?.cancel()
        reconnectTask = nil
        do {
            try await connectIfNeeded()
            await refreshConversations()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleAppBecameActive() async {
        guard !isManualDisconnect, !isConflictDisconnect, empSession != nil || !conversations.isEmpty else { return }
        if !isConnected || wsTask == nil {
            await ensureConnectedAndRefresh()
        } else {
            let hbId = "hb_\(UUID().uuidString.prefix(8))"
            pendingHeartbeatId = hbId
            let ping = "<iq id='\(hbId)' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>"
            do {
                try await wsTask?.send(.string(ping))
            } catch {
                handleTransportFailure(error)
            }
        }
    }

    func connectIfNeeded() async throws {
        if isConnected, wsTask != nil { return }
        if let existing = activeConnectTask {
            return try await existing.value
        }
        let task = Task<Void, Error> {
            self.isConnecting = true
            self.errorMessage = nil
            defer { self.isConnecting = false }

            let session = try await self.authenticateEMPAndGetIMToken()
            self.empSession = session
            self.currentUserId = session.userId
            self.currentUserName = session.userName

            try await self.openWebSocketAndAuthenticate(session: session)
            self.isConnected = true
            self.isConflictDisconnect = false
            self.reconnectAttempt = 0
            self.lastPongAt = Date()
            self.startHeartbeat()
        }
        activeConnectTask = task
        defer { activeConnectTask = nil }
        try await task.value
    }

    func refreshConversations() async {
        isLoadingConversations = true
        defer { isLoadingConversations = false }
        do {
            try await connectIfNeeded()
            guard let session = empSession else { return }
            let iq = try await sendIQ(xmlns: "http://weaver.com.cn/getConversation", type: "get", jsonBody: "{}")
            let rawText = iq.firstChild(named: "query")?.text ?? "{}"
            guard let data = rawText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawList = obj["conversations"] as? [[String: Any]] else {
                return
            }

            let myId = session.userId
            var parsed: [OAChatConversation] = []
            var singlePeerIds: [String] = []

            for item in rawList {
                let targetId = Self.str(item["targetid"])
                let targetType = Int(Self.str(item["targettype"])) ?? 0
                if targetType == 8 || targetId.contains("private_") { continue }

                let parts = targetId.split(separator: ",").map(String.init)
                let peerId: String = {
                    if targetType == 1 { return targetId }
                    if parts.count >= 2 { return parts[0] == myId ? parts[1] : parts[0] }
                    return targetId
                }()
                guard !peerId.isEmpty else { continue }

                let objectName = Self.str(item["objectName"])
                let rawContent = Self.str(item["msgcontent"]).isEmpty
                    ? Self.str(item["content"])
                    : Self.str(item["msgcontent"])
                let displayContent = Self.formatPreview(content: rawContent, objectName: objectName)
                let title = Self.str(item["targetname"]).isEmpty ? "同事 \(peerId)" : Self.str(item["targetname"])
                let lastTimeMs = Int64(Self.str(item["lasttime"])) ?? 0
                let unread = Int(Self.str(item["unreadcount"])) ?? 0

                if targetType == 0 {
                    singlePeerIds.append(peerId)
                }

                parsed.append(OAChatConversation(
                    id: peerId,
                    targetId: targetId,
                    targetType: targetType,
                    title: title,
                    lastContent: displayContent,
                    lastTimeMs: lastTimeMs,
                    lastSendId: Self.str(item["sendId"]),
                    lastMsgId: Self.str(item["msgid"]),
                    unreadCount: unread
                ))
            }

            if !singlePeerIds.isEmpty,
               let profiles = await fetchSimpleUserProfiles(ids: singlePeerIds, session: session) {
                for idx in parsed.indices {
                    guard !parsed[idx].isGroup, let prof = profiles[parsed[idx].id] else { continue }
                    if !prof.name.isEmpty { parsed[idx].title = prof.name }
                    parsed[idx].avatarPath = prof.avatarPath
                    parsed[idx].position = prof.position
                    parsed[idx].workStatus = prof.workStatus
                }
            }

            // 保留已手动发起但服务端暂未建档的会话
            let remoteIds = Set(parsed.map(\.id))
            for existing in conversations where !remoteIds.contains(existing.id) && !(messagesByPeer[existing.id]?.isEmpty ?? true) {
                parsed.append(existing)
            }

            if let activePeerId {
                for idx in parsed.indices where parsed[idx].id == activePeerId {
                    parsed[idx].unreadCount = 0
                }
            }

            parsed.sort { $0.lastTimeMs > $1.lastTimeMs }
            let shouldNotify = hasSyncedConversationsOnce
            hasSyncedConversationsOnce = true
            self.conversations = parsed
            OANotificationHelper.updateBadge(count: totalUnreadCount)

            if shouldNotify {
                for conv in parsed where conv.unreadCount > 0 && conv.id != activePeerId && conv.lastSendId != myId && !conv.lastMsgId.isEmpty {
                    if notifiedMsgIds.insert(conv.lastMsgId).inserted {
                        OANotificationHelper.postIncomingNotification(
                            title: conv.title,
                            body: conv.lastContent,
                            peerId: conv.id,
                            badge: totalUnreadCount
                        )
                    }
                }
            } else {
                for conv in parsed where !conv.lastMsgId.isEmpty {
                    notifiedMsgIds.insert(conv.lastMsgId)
                }
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func enterConversation(_ conversation: OAChatConversation) {
        activePeerId = conversation.id
        let hadUnread = conversations.first(where: { $0.id == conversation.id })?.unreadCount ?? 0
        clearConversationUnreadLocal(peerId: conversation.id)
        if hadUnread > 0 {
            Task { await sendClearUnreadCount(peerId: conversation.id, isGroup: conversation.isGroup) }
        }
    }

    func leaveConversation(_ peerId: String) {
        if activePeerId == peerId {
            activePeerId = nil
        }
    }

    private func clearConversationUnreadLocal(peerId: String) {
        if let idx = conversations.firstIndex(where: { $0.id == peerId }), conversations[idx].unreadCount != 0 {
            conversations[idx].unreadCount = 0
        }
        OANotificationHelper.updateBadge(count: totalUnreadCount)
    }

    func loadHistory(for conversation: OAChatConversation) async {
        activePeerId = conversation.id
        let hadUnread = conversations.first(where: { $0.id == conversation.id })?.unreadCount ?? 0
        clearConversationUnreadLocal(peerId: conversation.id)
        loadingHistoryPeerId = conversation.id
        defer { if loadingHistoryPeerId == conversation.id { loadingHistoryPeerId = nil } }

        do {
            try await connectIfNeeded()
            guard let session = empSession else { return }
            if hadUnread > 0 {
                await sendClearUnreadCount(peerId: conversation.id, isGroup: conversation.isGroup)
            }

            let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0) * 2
            let queryObj: [String: Any] = [
                "targetId": conversation.id,
                "targetType": conversation.targetType,
                "fromUserId": session.userId,
                "lastTime": nowMs,
                "pageSize": 40,
                "isEM7": true,
            ]
            let qData = try JSONSerialization.data(withJSONObject: queryObj)
            let qStr = String(decoding: qData, as: UTF8.self)
            let iq = try await sendIQ(xmlns: "http://weaver.com.cn/history", type: "get", jsonBody: qStr)

            let rawText = iq.firstChild(named: "query")?.text ?? "{}"
            guard let data = rawText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let history = obj["history"] as? [[String: Any]] else {
                return
            }

            var loaded: [OAChatMessage] = []
            for item in history {
                if let msg = parseHistoryItem(item, peerId: conversation.id) {
                    loaded.append(msg)
                }
            }
            loaded.sort { $0.sendTimeMs < $1.sendTimeMs }
            if !conversation.isGroup {
                Self.applyReadCascade(messages: &loaded, myUserId: session.userId)
            }
            messagesByPeer[conversation.id] = loaded

            if let idx = conversations.firstIndex(where: { $0.id == conversation.id }) {
                conversations[idx].unreadCount = 0
                if let last = loaded.last {
                    conversations[idx].lastContent = last.content
                    conversations[idx].lastTimeMs = max(conversations[idx].lastTimeMs, last.sendTimeMs)
                }
                OANotificationHelper.updateBadge(count: totalUnreadCount)
            }

            // 向对方发送已读回执（仅在允许发送已读状态时）
            if sendReadReceipts && !conversation.isGroup {
                let unreadIncoming = loaded.filter { $0.fromUserId != session.userId && !$0.read }
                if !unreadIncoming.isEmpty {
                    let ids = unreadIncoming.map(\.id)
                    await sendBatchHasRead(msgIds: ids, peerId: conversation.id)
                    if var current = messagesByPeer[conversation.id] {
                        let idSet = Set(ids)
                        for i in current.indices where idSet.contains(current[i].id) {
                            current[i].read = true
                        }
                        messagesByPeer[conversation.id] = current
                    }
                    await sendClearUnreadCount(peerId: conversation.id, isGroup: false)
                }
            }

            // 查询我发出消息的对方已读状态
            if !conversation.isGroup {
                let myMsgIds = loaded.filter { $0.fromUserId == session.userId && !$0.peerHasRead }.suffix(30).map(\.id)
                if !myMsgIds.isEmpty {
                    await fetchMsgReadInfo(msgIds: myMsgIds, peerId: conversation.id)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 从通讯录对某个同事发起或定位聊天会话
    @discardableResult
    func openOrCreateConversation(with person: OAContactPerson) -> OAChatConversation {
        if let idx = conversations.firstIndex(where: { $0.id == person.id }) {
            if conversations[idx].avatarPath.isEmpty && !person.avatarPath.isEmpty {
                conversations[idx].avatarPath = person.avatarPath
            }
            return conversations[idx]
        }
        let myId = currentUserId
        let rawTarget = myId.isEmpty ? person.id : "\(person.id),\(myId)"
        let conv = OAChatConversation(
            id: person.id,
            targetId: rawTarget,
            targetType: 0,
            title: person.name,
            lastContent: "点击开始 OA 消息对话",
            lastTimeMs: Int64(Date().timeIntervalSince1970 * 1000.0),
            lastSendId: "",
            lastMsgId: "",
            unreadCount: 0,
            avatarPath: person.avatarPath,
            position: person.jobTitle
        )
        conversations.insert(conv, at: 0)
        return conv
    }

    /// 仅在用户主动点击「发送」时向学校 OA IM 服务器发送真实文本消息
    func sendTextMessage(to conversation: OAChatConversation, text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let msgId = UUID().uuidString.lowercased()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let pendingMsg = OAChatMessage(
            id: msgId,
            fromUserId: currentUserId,
            targetId: conversation.id,
            objectName: "RC:TxtMsg",
            content: trimmed,
            sendTimeMs: nowMs,
            read: false,
            isSending: true
        )

        var list = messagesByPeer[conversation.id] ?? []
        list.append(pendingMsg)
        messagesByPeer[conversation.id] = list
        updateConversationPreview(peerId: conversation.id, title: conversation.title, content: trimmed, timeMs: nowMs, senderId: currentUserId, msgId: msgId, incrementUnread: false)

        do {
            isManualDisconnect = false
            isConflictDisconnect = false
            try await connectIfNeeded()
            guard let session = empSession, let wsTask else { throw OAIMError.disconnected }

            let extraObj: [String: Any] = [
                "senderid": session.userId,
                "msg_id": msgId,
                "countids": "",
                "receiverids": conversation.id,
                "bubblecolor": "",
                "issetted": "",
                "msg_at_userid": "",
            ]
            let extraData = try JSONSerialization.data(withJSONObject: extraObj)
            let extraStr = String(decoding: extraData, as: UTF8.self)

            let bodyObj: [String: Any] = [
                "content": trimmed,
                "objectName": "RC:TxtMsg",
                "extra": extraStr,
            ]
            let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)
            let bodyStr = String(decoding: bodyData, as: UTF8.self)

            let toJID = conversation.isGroup
                ? "\(conversation.id)@group.\(session.msgDomain)"
                : "\(conversation.id)|\(session.udid.lowercased())@\(session.msgDomain)"
            let stanza = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(toJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"

            let timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled, let self else { return }
                if self.pendingOutgoing.removeValue(forKey: msgId) != nil {
                    self.markMessageSent(peerId: conversation.id, msgId: msgId, error: "发送超时，未收到服务器回执")
                    self.errorMessage = "消息未确认送达，请检查连接或重试"
                }
            }
            pendingOutgoing[msgId] = (peerId: conversation.id, timeoutTask: timeoutTask)

            try await wsTask.send(.string(stanza))
        } catch {
            pendingOutgoing.removeValue(forKey: msgId)?.timeoutTask.cancel()
            markMessageSent(peerId: conversation.id, msgId: msgId, error: error.localizedDescription)
            errorMessage = "发送失败：\(error.localizedDescription)"
        }
    }

    // MARK: - EMP 认证与令牌获取

    private func authenticateEMPAndGetIMToken() async throws -> OAEmpIMSession {
        let appTest = try await OANet.getOAJSON("/api/ec/dev/app/test")
        let ssoObj = try await OANet.getOAJSON("/api/ec/dev/app/getSSOCode")

        let ecId = Self.str(appTest["ec_id"])
        let keycode = Self.str(ssoObj["keycode"])
        let emURLStr = Self.str(appTest["em_url_open"]).isEmpty ? "http://oa.akszy.com:8999" : Self.str(appTest["em_url_open"])
        guard let empBase = URL(string: emURLStr), !ecId.isEmpty, !keycode.isEmpty else {
            throw OAIMError.missingSSO("无法从 OA 获取 E-Mobile 单点凭据（ec_id/keycode 为空）")
        }

        let loginURL = empBase.appendingPathComponent("emp/passport/eclogin")
        let loginPayload: [String: Any] = [
            "ec_auth_code": keycode,
            "ec_id": ecId,
            "login_type": 1,
            "client_type": 5,
            "lang_type": "zh",
            "os_version": "web",
            "user_agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
            "client_model": "iframe",
            "client_version": "20240822sp2",
            "account_type": 0,
        ]
        let loginJSON = try await postEMPJSON(url: loginURL, json: loginPayload, accessToken: nil)
        guard (loginJSON["errcode"] as? Int ?? -1) == 0,
              let accessToken = loginJSON["access_token"] as? String, !accessToken.isEmpty else {
            let msg = Self.str(loginJSON["errmsg"])
            throw OAIMError.authFailed(msg.isEmpty ? "eclogin 失败" : msg)
        }
        let userId = Self.str(loginJSON["base_user_id"])
        let userName = Self.str(loginJSON["base_user_name"])

        let tokenURL = empBase.appendingPathComponent("emp/api/msg/gettoken")
        let tokenJSON = try await getEMPJSON(url: tokenURL, accessToken: accessToken)
        guard (tokenJSON["errcode"] as? Int ?? -1) == 0,
              let msgToken = tokenJSON["msg_token"] as? String, !msgToken.isEmpty else {
            let msg = Self.str(tokenJSON["errmsg"])
            throw OAIMError.authFailed(msg.isEmpty ? "gettoken 失败" : msg)
        }

        let host = Self.str(tokenJSON["pc_api_ip"]).isEmpty ? Self.str(tokenJSON["api_ip"]) : Self.str(tokenJSON["pc_api_ip"])
        let port = Self.str(tokenJSON["pc_port"]).isEmpty ? "7070" : Self.str(tokenJSON["pc_port"])
        let domain = Self.str(tokenJSON["msg_domain"]).isEmpty ? "weaver" : Self.str(tokenJSON["msg_domain"])
        let msgUserId = Self.str(tokenJSON["msg_user_id"]).isEmpty ? userId : Self.str(tokenJSON["msg_user_id"])
        let udid = Self.str(tokenJSON["msg_udid"])
        let encrypt = (tokenJSON["pc_encrypt"] as? Int ?? 0) == 1

        return OAEmpIMSession(
            empBaseURL: empBase,
            accessToken: accessToken,
            userId: msgUserId,
            userName: userName,
            udid: udid,
            msgToken: msgToken,
            msgDomain: domain,
            wsHost: host.isEmpty ? "oa.akszy.com" : host,
            wsPort: port,
            wsEncrypt: encrypt
        )
    }

    private struct SimpleUserProfile {
        let name: String
        let avatarPath: String
        let position: String
        let workStatus: String
    }

    private func fetchSimpleUserProfiles(ids: [String], session: OAEmpIMSession) async -> [String: SimpleUserProfile]? {
        let unique = Array(Set(ids))
        guard !unique.isEmpty else { return [:] }
        let url = session.empBaseURL.appendingPathComponent("emp/api/msg/userinfo/simplelist")
        let body: [String: Any] = ["userlist": unique, "grouplist": [], "agentlist": [], "tenantlist": []]
        guard let res = try? await postEMPJSON(url: url, json: body, accessToken: session.accessToken),
              let arr = res["userlist"] as? [[String: Any]] else {
            return nil
        }
        var out: [String: SimpleUserProfile] = [:]
        for u in arr {
            let id = Self.str(u["base_user_id"]).isEmpty ? Self.str(u["id"]) : Self.str(u["base_user_id"])
            guard !id.isEmpty else { continue }
            let name = Self.str(u["base_user_name"]).isEmpty ? Self.str(u["name"]) : Self.str(u["base_user_name"])
            let avatarObj = u["avatar"] as? [String: Any]
            let avatar = Self.str(avatarObj?["media_id"])
            let pos = Self.str(u["position"])
            let ws = [Self.str(u["work_cond_icon"]), Self.str(u["work_cond_txt"])]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            out[id] = SimpleUserProfile(name: name, avatarPath: avatar, position: pos, workStatus: ws)
        }
        return out
    }

    // MARK: - WebSocket XMPP 握手与消息收发引擎

    private func openWebSocketAndAuthenticate(session: OAEmpIMSession) async throws {
        tearDownTransport()
        guard let url = session.wsURL else { throw OAIMError.authFailed("无效 WebSocket 地址") }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 300
        cfg.timeoutIntervalForResource = 0
        let urlSession = URLSession(configuration: cfg)
        self.wsSession = urlSession

        var req = URLRequest(url: url)
        req.setValue("xmpp", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        let task = urlSession.webSocketTask(with: req)
        self.wsTask = task
        self.handshakeStage = .waitOpen1
        task.resume()

        startReceiveLoop(task: task, session: session)

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.handshakeContinuation = cont
            Task {
                do {
                    try await task.send(.string("<open to='\(Self.escapeXMLAttr(session.msgDomain))' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>"))
                } catch {
                    if let pending = self.handshakeContinuation {
                        self.handshakeContinuation = nil
                        pending.resume(throwing: error)
                    }
                }
            }
        }
    }

    private func startReceiveLoop(task: URLSessionWebSocketTask, session: OAEmpIMSession) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let msg = try await task.receive()
                    let text: String
                    switch msg {
                    case .string(let s): text = s
                    case .data(let d): text = String(decoding: d, as: UTF8.self)
                    @unknown default: continue
                    }
                    await self.handleWebSocketFrame(text, session: session, task: task)
                } catch {
                    if !Task.isCancelled {
                        self.handleTransportFailure(error)
                    }
                    break
                }
            }
        }
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        lastPongAt = Date()
        pendingHeartbeatId = nil
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard !Task.isCancelled, let self, self.isConnected, let task = self.wsTask else { break }
                if self.pendingHeartbeatId != nil && Date().timeIntervalSince(self.lastPongAt) > 25 {
                    self.handleTransportFailure(OAIMError.disconnected)
                    break
                }
                let hbId = "hb_\(UUID().uuidString.prefix(8))"
                self.pendingHeartbeatId = hbId
                let ping = "<iq id='\(hbId)' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>"
                do {
                    try await task.send(.string(ping))
                } catch {
                    if !Task.isCancelled {
                        self.handleTransportFailure(error)
                    }
                    break
                }
            }
        }
    }

    private func scheduleReconnect() {
        guard !isManualDisconnect, !isConflictDisconnect else { return }
        reconnectTask?.cancel()
        reconnectAttempt += 1
        let delaySec = min(20, max(2, 1 << min(reconnectAttempt, 4)))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySec) * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            guard !self.isManualDisconnect, !self.isConflictDisconnect, !self.isConnected else { return }
            await self.ensureConnectedAndRefresh()
        }
    }

    private func handleTransportFailure(_ error: Error) {
        let wasReady = isConnected
        isConnected = false
        heartbeatTask?.cancel()
        heartbeatTask = nil
        pendingHeartbeatId = nil
        wsTask = nil
        if let hc = handshakeContinuation {
            handshakeContinuation = nil
            hc.resume(throwing: error)
        }
        let iqs = pendingIQs
        pendingIQs.removeAll()
        for (_, cont) in iqs {
            cont.resume(throwing: OAIMError.disconnected)
        }
        let outgoing = pendingOutgoing
        pendingOutgoing.removeAll()
        for (msgId, entry) in outgoing {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: "连接断开，未确认送达")
        }
        if isConflictDisconnect {
            errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
            return
        }
        if wasReady {
            errorMessage = "聊天连接已断开，正在自动重连…"
        }
        scheduleReconnect()
    }

    private func handleWebSocketFrame(_ xml: String, session: OAEmpIMSession, task: URLSessionWebSocketTask) async {
        if xml.contains("<conflict") {
            isConflictDisconnect = true
            errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
        }
        if xml.contains("<close ") && xml.contains("xmpp-framing") {
            handleTransportFailure(OAIMError.disconnected)
            return
        }
        let nodes = OAXMLStanzaParser.parseAll(xml)
        guard !nodes.isEmpty else { return }

        for node in nodes {
            if node.name == "error" || node.name == "stream:error" {
                if node.firstChild(named: "conflict") != nil {
                    isConflictDisconnect = true
                    errorMessage = "当前账号已在其他同类型设备登录，点击重连可重新上线"
                    handleTransportFailure(OAIMError.disconnected)
                    return
                }
                continue
            }

            switch handshakeStage {
            case .waitOpen1:
                if node.name == "open" {
                    handshakeStage = .waitFeatures1
                }
                continue
            case .waitFeatures1:
                handshakeStage = .waitChallenge
                try? await task.send(.string("<auth xmlns='urn:ietf:params:xml:ns:xmpp-sasl' mechanism='CRAM-MD5'/>"))
                continue
            case .waitChallenge:
                if node.name == "challenge",
                   let chalData = Data(base64Encoded: node.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    let hex = Self.hmacMD5Hex(key: session.msgToken, data: chalData)
                    let respPlain = "\(session.xmppNode) \(hex)"
                    let respB64 = Data(respPlain.utf8).base64EncodedString()
                    handshakeStage = .waitAuthResult
                    try? await task.send(.string("<response xmlns='urn:ietf:params:xml:ns:xmpp-sasl'>\(respB64)</response>"))
                } else {
                    completeHandshake(throwing: OAIMError.authFailed("未收到 SASL 质询"))
                }
                continue
            case .waitAuthResult:
                if node.name == "success" {
                    handshakeStage = .waitOpen2
                    try? await task.send(.string("<open to='\(Self.escapeXMLAttr(session.msgDomain))' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>"))
                } else {
                    completeHandshake(throwing: OAIMError.authFailed("XMPP CRAM-MD5 凭证无效"))
                }
                continue
            case .waitOpen2:
                if node.name == "open" { handshakeStage = .waitFeatures2 }
                continue
            case .waitFeatures2:
                handshakeStage = .waitBind
                let bindXML = "<iq type='set' id='bind_1' xmlns='jabber:client'><bind xmlns='urn:ietf:params:xml:ns:xmpp-bind'><resource>\(Self.escapeXMLText(OAEmpIMSession.clientResource))</resource></bind></iq>"
                try? await task.send(.string(bindXML))
                continue
            case .waitBind:
                handshakeStage = .waitSession
                try? await task.send(.string("<iq type='set' id='sess_1' xmlns='jabber:client'><session xmlns='urn:ietf:params:xml:ns:xmpp-session'/></iq>"))
                continue
            case .waitSession:
                handshakeStage = .ready
                let presId = "\(UUID().uuidString.lowercased()):sendPresence"
                let presXML = "<presence xmlns='jabber:client' id='\(presId)'><device>\(OAEmpIMSession.presenceDevice)</device><priority>1</priority></presence>"
                try? await task.send(.string(presXML))
                completeHandshake(throwing: nil)
                continue
            case .ready, .idle:
                break
            }

            if node.name == "iq", let id = node.attributes["id"] {
                if id.hasPrefix("hb_") {
                    lastPongAt = Date()
                    if pendingHeartbeatId == id { pendingHeartbeatId = nil }
                    continue
                }
                if let cont = pendingIQs.removeValue(forKey: id) {
                    cont.resume(returning: node)
                    continue
                }
            }

            if node.name == "message" {
                await handleIncomingMessageStanza(node, session: session, task: task)
            }
        }
    }

    private func completeHandshake(throwing error: Error?) {
        guard let cont = handshakeContinuation else { return }
        handshakeContinuation = nil
        if let error {
            cont.resume(throwing: error)
        } else {
            cont.resume(returning: ())
        }
    }

    private func sendIQ(xmlns: String, type: String, jsonBody: String) async throws -> OAXMLNode {
        guard isConnected, let task = wsTask, let session = empSession else {
            throw OAIMError.disconnected
        }
        let iqId = UUID().uuidString.lowercased()
        let xml = "<iq id='\(iqId)' xmlns='\(Self.escapeXMLAttr(xmlns))' type='\(type)' to='\(Self.escapeXMLAttr(session.msgDomain))'><query>\(Self.escapeXMLText(jsonBody))</query></iq>"

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<OAXMLNode, Error>) in
            pendingIQs[iqId] = cont
            Task {
                do {
                    try await task.send(.string(xml))
                } catch {
                    if let c = self.pendingIQs.removeValue(forKey: iqId) {
                        c.resume(throwing: error)
                    }
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if let c = self.pendingIQs.removeValue(forKey: iqId) {
                    c.resume(throwing: OAIMError.timeout)
                }
            }
        }
    }

    // MARK: - 实时消息解析与状态更新

    private func handleIncomingMessageStanza(_ node: OAXMLNode, session: OAEmpIMSession, task: URLSessionWebSocketTask) async {
        let msgType = node.attributes["type"] ?? "chat"
        let xmppId = node.attributes["id"] ?? UUID().uuidString.lowercased()
        let fromAttr = node.attributes["from"] ?? ""
        let toAttr = node.attributes["to"] ?? ""

        if msgType == "headline" {
            if let entry = pendingOutgoing.removeValue(forKey: xmppId) {
                entry.timeoutTask.cancel()
                markMessageSent(peerId: entry.peerId, msgId: xmppId, error: nil)
            }
            return
        }
        if msgType == "error" {
            if let entry = pendingOutgoing.removeValue(forKey: xmppId) {
                entry.timeoutTask.cancel()
                let errText = node.firstChild(named: "text")?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                markMessageSent(peerId: entry.peerId, msgId: xmppId, error: errText.isEmpty ? "服务端拒绝发送" : errText)
                errorMessage = "消息发送失败：\(errText.isEmpty ? "服务端拒绝" : errText)"
            }
            return
        }
        guard let bodyRaw = node.firstChild(named: "body")?.text,
              let bodyData = bodyRaw.data(using: .utf8),
              let bodyJSON = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] else {
            return
        }

        let objectName = Self.str(bodyJSON["objectName"])
        let senderId = Self.extractUserId(from: fromAttr)
        if objectName == "FW:ClearUnreadCount" {
            let raw = Self.str(bodyJSON["content"])
            let clearedPeer = raw.components(separatedBy: "|").first ?? raw
            if !clearedPeer.isEmpty && raw != "update" {
                if raw == "clearAll" {
                    for idx in conversations.indices { conversations[idx].unreadCount = 0 }
                    OANotificationHelper.updateBadge(count: 0)
                } else {
                    clearConversationUnreadLocal(peerId: clearedPeer)
                }
            }
            return
        }
        if objectName == "FW:CountMsg" {
            let rawIds = Self.str(bodyJSON["content"]).split(separator: ",").map(String.init).filter { !$0.isEmpty }
            if !rawIds.isEmpty {
                markPeerRead(msgIds: Set(rawIds), hintPeerId: senderId, myUserId: session.userId)
            }
            return
        }
        if objectName == "FW:CMDMsg" {
            return
        }

        let isGroup = fromAttr.contains("@group.") || fromAttr.contains("@confirm.group.")
        let isConfirmCopy = fromAttr.contains("@confirm.") || fromAttr.contains("@confirm.group.")
        let extra = Self.decodeJSONObject(bodyJSON["extra"])
        let realSender = Self.str(extra["senderid"]).isEmpty ? senderId : Self.str(extra["senderid"])

        let peerId: String = {
            if isGroup { return senderId }
            if isConfirmCopy, let slash = fromAttr.lastIndex(of: "/") {
                let targetPart = String(fromAttr[fromAttr.index(after: slash)...])
                let extracted = Self.extractUserId(from: targetPart)
                if !extracted.isEmpty { return extracted }
            }
            if realSender == session.userId {
                let rx = Self.str(extra["receiverids"])
                if !rx.isEmpty { return rx }
                return Self.extractUserId(from: toAttr)
            }
            return realSender
        }()
        guard !peerId.isEmpty else { return }

        // 回发已达回执，与官方 Web 端一致
        if !fromAttr.isEmpty && !isConfirmCopy && realSender != session.userId {
            let confirmNode = fromAttr.components(separatedBy: "@").first ?? fromAttr
            let receipt = "<message id='\(Self.escapeXMLAttr(xmppId))' to='\(Self.escapeXMLAttr(confirmNode))@confirm.\(Self.escapeXMLAttr(session.msgDomain))' from='\(Self.escapeXMLAttr(toAttr.isEmpty ? session.fullJID : toAttr))' type='headline'/>"
            try? await task.send(.string(receipt))
        }

        let msgId = Self.str(extra["msg_id"]).isEmpty ? xmppId : Self.str(extra["msg_id"])
        if let entry = pendingOutgoing.removeValue(forKey: msgId) {
            entry.timeoutTask.cancel()
            markMessageSent(peerId: entry.peerId, msgId: msgId, error: nil)
        }
        let content = Self.formatMessageBody(bodyJSON, objectName: objectName)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let isViewing = (activePeerId == peerId)

        var list = messagesByPeer[peerId] ?? []
        if !list.contains(where: { $0.id == msgId }) {
            list.append(OAChatMessage(
                id: msgId,
                fromUserId: realSender,
                targetId: peerId,
                objectName: objectName,
                content: content,
                sendTimeMs: nowMs,
                read: realSender == session.userId || (isViewing && sendReadReceipts)
            ))
            if !isGroup {
                Self.applyReadCascade(messages: &list, myUserId: session.userId)
            }
            messagesByPeer[peerId] = list
        }

        let existingTitle = conversations.first(where: { $0.id == peerId })?.title
        updateConversationPreview(
            peerId: peerId,
            title: existingTitle ?? "同事 \(peerId)",
            content: content,
            timeMs: nowMs,
            senderId: realSender,
            msgId: msgId,
            incrementUnread: realSender != session.userId && !isViewing
        )

        if existingTitle == nil, !isGroup,
           let profs = await fetchSimpleUserProfiles(ids: [peerId], session: session),
           let prof = profs[peerId],
           let idx = conversations.firstIndex(where: { $0.id == peerId }) {
            if !prof.name.isEmpty { conversations[idx].title = prof.name }
            conversations[idx].avatarPath = prof.avatarPath
            conversations[idx].position = prof.position
            conversations[idx].workStatus = prof.workStatus
        }

        if realSender != session.userId {
            notifiedMsgIds.insert(msgId)
            if isViewing {
                await sendClearUnreadCount(peerId: peerId, isGroup: isGroup)
                if sendReadReceipts && !isGroup {
                    await sendBatchHasRead(msgIds: [msgId], peerId: peerId)
                }
                OANotificationHelper.updateBadge(count: totalUnreadCount)
            } else {
                let senderTitle = conversations.first(where: { $0.id == peerId })?.title ?? "同事 \(peerId)"
                OANotificationHelper.postIncomingNotification(
                    title: senderTitle,
                    body: content,
                    peerId: peerId,
                    badge: totalUnreadCount
                )
            }
        }
    }

    private func sendClearUnreadCount(peerId: String, isGroup: Bool) async {
        guard isConnected, let task = wsTask, let session = empSession else { return }
        let msgId = UUID().uuidString.lowercased()
        let clearTarget = isGroup ? peerId : "\(peerId)|\(session.udid.lowercased())"
        let bodyObj: [String: Any] = [
            "objectName": "FW:ClearUnreadCount",
            "extra": "{}",
            "content": clearTarget,
        ]
        guard let bData = try? JSONSerialization.data(withJSONObject: bodyObj) else { return }
        let bodyStr = String(decoding: bData, as: UTF8.self)
        let myBare = "\(session.xmppNode)@\(session.msgDomain)"
        let xml = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(myBare))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"
        try? await task.send(.string(xml))
    }

    private func sendBatchHasRead(msgIds: [String], peerId: String) async {
        guard isConnected, let task = wsTask, let session = empSession, !msgIds.isEmpty else { return }
        let msgId = UUID().uuidString.lowercased()
        let bodyObj: [String: Any] = [
            "content": msgIds.joined(separator: ","),
            "objectName": "FW:CountMsg",
        ]
        guard let bData = try? JSONSerialization.data(withJSONObject: bodyObj) else { return }
        let bodyStr = String(decoding: bData, as: UTF8.self)
        let toJID = "\(peerId)|\(session.udid.lowercased())@\(session.msgDomain)"
        let xml = "<message id='\(msgId)' to='\(Self.escapeXMLAttr(toJID))' from='\(Self.escapeXMLAttr(session.fullJID))' type='chat' xmlns='jabber:client'><body>\(Self.escapeXMLText(bodyStr))</body></message>"
        try? await task.send(.string(xml))
    }

    private func fetchMsgReadInfo(msgIds: [String], peerId: String) async {
        guard !msgIds.isEmpty, let session = empSession else { return }
        let qObj: [String: Any] = ["msgids": msgIds.joined(separator: ",")]
        guard let qData = try? JSONSerialization.data(withJSONObject: qObj),
              let iq = try? await sendIQ(xmlns: "http://weaver.com.cn/getMsgReadInfo", type: "get", jsonBody: String(decoding: qData, as: UTF8.self)),
              let rawText = iq.firstChild(named: "query")?.text,
              let data = rawText.data(using: .utf8),
              let map = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        var readMsgIds = Set<String>()
        for (mid, val) in map {
            if let info = val as? [String: Any], let reads = info["read"] as? [Any] {
                let ids = reads.map { Self.str($0) }
                if ids.contains(peerId) {
                    readMsgIds.insert(mid)
                }
            }
        }
        guard !readMsgIds.isEmpty else { return }
        markPeerRead(msgIds: readMsgIds, hintPeerId: peerId, myUserId: session.userId)
    }

    private func markPeerRead(msgIds: Set<String>, hintPeerId: String, myUserId: String) {
        for (peerId, var list) in messagesByPeer {
            if !hintPeerId.isEmpty && peerId != hintPeerId && !list.contains(where: { msgIds.contains($0.id) }) {
                continue
            }
            var touched = false
            for idx in list.indices where msgIds.contains(list[idx].id) {
                if !list[idx].peerHasRead {
                    list[idx].peerHasRead = true
                    touched = true
                }
            }
            if touched {
                let isGroup = conversations.first(where: { $0.id == peerId })?.isGroup ?? false
                if !isGroup {
                    Self.applyReadCascade(messages: &list, myUserId: myUserId)
                }
                messagesByPeer[peerId] = list
            }
        }
    }

    private static func applyReadCascade(messages: inout [OAChatMessage], myUserId: String) {
        var seenPeerReadOrReply = false
        for idx in messages.indices.reversed() {
            if messages[idx].fromUserId == myUserId {
                if seenPeerReadOrReply && !messages[idx].peerHasRead {
                    messages[idx].peerHasRead = true
                } else if messages[idx].peerHasRead {
                    seenPeerReadOrReply = true
                }
            } else if !messages[idx].fromUserId.isEmpty {
                seenPeerReadOrReply = true
            }
        }
    }

    private func parseHistoryItem(_ item: [String: Any], peerId: String) -> OAChatMessage? {
        let fromId = Self.str(item["fromUserId"])
        let sendTimeMs = Int64(Self.str(item["sendTime"])) ?? 0
        let isRead = (item["read"] as? Int ?? Int(Self.str(item["read"])) ?? 0) == 1
        let opBodyStr = Self.str(item["opBody"])
        guard let data = opBodyStr.data(using: .utf8),
              let opBody = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let objectName = Self.str(opBody["objectName"])
        let extra = Self.decodeJSONObject(opBody["extra"])
        let msgId = Self.str(opBody["msgid"]).isEmpty ? Self.str(extra["msg_id"]) : Self.str(opBody["msgid"])
        let content = Self.formatMessageBody(opBody, objectName: objectName)
        return OAChatMessage(
            id: msgId.isEmpty ? UUID().uuidString : msgId,
            fromUserId: fromId,
            targetId: peerId,
            objectName: objectName,
            content: content,
            sendTimeMs: sendTimeMs,
            read: isRead,
            peerHasRead: (fromId == currentUserId) ? isRead : false
        )
    }

    private func markMessageSent(peerId: String, msgId: String, error: String?) {
        guard var list = messagesByPeer[peerId],
              let idx = list.firstIndex(where: { $0.id == msgId }) else { return }
        list[idx].isSending = false
        list[idx].sendError = error
        messagesByPeer[peerId] = list
    }

    private func updateConversationPreview(
        peerId: String,
        title: String,
        content: String,
        timeMs: Int64,
        senderId: String,
        msgId: String,
        incrementUnread: Bool
    ) {
        if let idx = conversations.firstIndex(where: { $0.id == peerId }) {
            conversations[idx].lastContent = content
            conversations[idx].lastTimeMs = max(conversations[idx].lastTimeMs, timeMs)
            conversations[idx].lastSendId = senderId
            conversations[idx].lastMsgId = msgId
            if incrementUnread {
                conversations[idx].unreadCount += 1
            }
            conversations.sort { $0.lastTimeMs > $1.lastTimeMs }
        } else {
            conversations.insert(OAChatConversation(
                id: peerId,
                targetId: currentUserId.isEmpty ? peerId : "\(peerId),\(currentUserId)",
                targetType: 0,
                title: title,
                lastContent: content,
                lastTimeMs: timeMs,
                lastSendId: senderId,
                lastMsgId: msgId,
                unreadCount: incrementUnread ? 1 : 0
            ), at: 0)
        }
    }

    // MARK: - HTTP 与编解码工具

    private func getEMPJSON(url: URL, accessToken: String) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(accessToken, forHTTPHeaderField: "emaccesstk")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, _) = try await URLSession.shared.data(for: req)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func postEMPJSON(url: URL, json: [String: Any], accessToken: String?) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let accessToken {
            req.setValue(accessToken, forHTTPHeaderField: "emaccesstk")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: json)
        let (data, _) = try await URLSession.shared.data(for: req)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private static func hmacMD5Hex(key: String, data: Data) -> String {
        let keyBytes = Array(key.utf8)
        let dataBytes = Array(data)
        var mac = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        CCHmac(CCHmacAlgorithm(kCCHmacAlgMD5), keyBytes, keyBytes.count, dataBytes, dataBytes.count, &mac)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    private static func extractUserId(from jid: String) -> String {
        let node = jid.components(separatedBy: "@").first ?? jid
        return node.components(separatedBy: "|").first ?? node
    }

    private static func decodeJSONObject(_ raw: Any?) -> [String: Any] {
        if let d = raw as? [String: Any] { return d }
        if let s = raw as? String,
           let data = s.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj
        }
        return [:]
    }

    private static func formatMessageBody(_ body: [String: Any], objectName: String) -> String {
        let raw = str(body["content"])
        return formatPreview(content: raw, objectName: objectName)
    }

    private static func formatPreview(content: String, objectName: String) -> String {
        switch objectName {
        case "RC:ImgMsg": return "[图片]"
        case "RC:VcMsg": return "[语音]"
        case "FW:attachmentMsg": return content.isEmpty ? "[文件]" : "[文件] \(content)"
        case "RC:LBSMsg": return "[位置]"
        case "FW:LinkMsg": return content.isEmpty ? "[链接]" : content
        case ":withdraw:": return "撤回了一条消息"
        default:
            return content.isEmpty ? "[消息]" : content
        }
    }

    private static func str(_ val: Any?) -> String {
        if let s = val as? String { return s }
        if let n = val as? NSNumber { return n.stringValue }
        return ""
    }

    private static func escapeXMLText(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func escapeXMLAttr(_ s: String) -> String {
        escapeXMLText(s)
            .replacingOccurrences(of: "'", with: "&apos;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
