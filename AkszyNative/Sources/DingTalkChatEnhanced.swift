#if os(macOS)
import Foundation

/// 钉钉聊天 UI 专用接口升级（对齐开源 `DingTalk-Real-AI/dingtalk-workspace-cli` 最佳实践）：
/// - 支持增量拉取（`--direction newer`）与历史分页（`--direction older` + `nextCursor`）
/// - 发送后通过 `query-send-status` 自动换取真实 `openMessageId`（支持立即撤回 / 引用 / 查已读）
/// - 支持 `+messages-resource-download` 安全下载附件/图片并本地打开
/// - 支持 `read-status` 查询消息已读/未读状态
/// - 全部通过 `Process.arguments` 数组传参，不暴露给 MCP / AI 只读工具
extension DWSBridge.Chat {
    struct ResourceRef: Identifiable, Hashable, Codable {
        var id: String { resourceId.isEmpty ? name : resourceId }
        let name: String
        let contentType: String
        let resourceId: String
        let resourceIdType: String
    }

    struct MessagePage {
        let messages: [DWSBridge.Chat.Message]
        let hasMore: Bool
        let nextCursor: String
    }

    struct ReadStatusSummary: Identifiable {
        var id: String { messageId }
        let messageId: String
        let readCount: Int
        let unreadCount: Int
        let readUsers: [String]
        let unreadUsers: [String]
        let rawText: String
    }

    struct GroupMember: Identifiable, Hashable {
        var id: String {
            if !openDingTalkId.isEmpty { return openDingTalkId }
            if !userId.isEmpty { return userId }
            return "\(isBot ? "bot" : "user"):\(name)"
        }
        let name: String
        let userId: String
        let openDingTalkId: String
        let role: String
        let isBot: Bool
        let title: String

        var roleBadge: String {
            if isBot { return "机器人" }
            let low = role.lowercased()
            if low.contains("owner") || role.contains("群主") { return "群主" }
            if low.contains("admin") || role.contains("管理员") { return "管理员" }
            return ""
        }
    }

    static var cacheFileURL: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSup.appendingPathComponent("AkszyJW/dws", isDirectory: true)
        return dir.appendingPathComponent("chat_cache.json")
    }

    static var downloadsDirectory: URL {
        let dl = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        return dl.appendingPathComponent("AkszyDingTalk", isDirectory: true)
    }

    private static let mediaIndexLock = NSLock()
    private static var mediaIndexCache: [String: String]? = nil

    static var mediaIndexFileURL: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSup.appendingPathComponent("AkszyJW/dws", isDirectory: true)
        return dir.appendingPathComponent("media_index.json")
    }

    private static func loadMediaIndexLocked() -> [String: String] {
        if let cached = mediaIndexCache { return cached }
        let url = mediaIndexFileURL
        guard let data = try? Data(contentsOf: url),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            mediaIndexCache = [:]
            return [:]
        }
        mediaIndexCache = dict
        return dict
    }

    static func recordCachedResource(resourceId: String, url: URL) {
        let rid = resourceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rid.isEmpty else { return }
        mediaIndexLock.lock()
        var idx = loadMediaIndexLocked()
        idx[rid] = url.path
        mediaIndexCache = idx
        let snapshot = idx
        mediaIndexLock.unlock()

        let fileURL = mediaIndexFileURL
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        if let data = try? JSONSerialization.data(withJSONObject: snapshot, options: []) {
            try? data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        }
    }

    /// 检查资源是否已缓存（优先查 `resourceId -> localPath` 索引，其次按文件名匹配 `~/Downloads/AkszyDingTalk/`）
    static func cachedResourceURL(for resource: ResourceRef) -> URL? {
        let fm = FileManager.default
        let rid = resource.resourceId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rid.isEmpty {
            mediaIndexLock.lock()
            let mappedPath = loadMediaIndexLocked()[rid]
            mediaIndexLock.unlock()
            if let mappedPath, !mappedPath.isEmpty, fm.fileExists(atPath: mappedPath) {
                return URL(fileURLWithPath: mappedPath)
            }
        }
        if let byName = cachedResourceURL(named: resource.name) {
            return byName
        }
        let cleaned = cleanAttachmentName(resource.name)
        if !cleaned.isEmpty, cleaned != resource.name, let byClean = cachedResourceURL(named: cleaned) {
            return byClean
        }
        return nil
    }

    /// 检查附件是否已下载至 `~/Downloads/AkszyDingTalk/`（防路径穿越）
    static func cachedResourceURL(named rawName: String) -> URL? {
        let clean = URL(fileURLWithPath: rawName).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean != ".", clean != ".." else { return nil }
        let dir = downloadsDirectory.standardizedFileURL
        let candidate = dir.appendingPathComponent(clean).standardizedFileURL
        guard candidate.path.hasPrefix(dir.path + "/"),
              FileManager.default.fileExists(atPath: candidate.path) else {
            return nil
        }
        return candidate
    }

    /// 清理钉钉附件文件名中的奇怪后缀（如 `?x-oss-process=...`、`_720x720q90.jpg`、`url: url`、`[文件]` 前缀）
    static func cleanAttachmentName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        s = s.replacingOccurrences(of: #"^\[(文件|图片|视频|语音|附件)\]\s*"#, with: "", options: .regularExpression)
        if let qIdx = s.firstIndex(of: "?") {
            s = String(s[..<qIdx])
        }
        s = s.replacingOccurrences(of: #"\s+fileId\s*[:=]\s*\S+.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"\s+url\s*[:=]\s*\S+.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"(?i)(\.(?:png|jpe?g|gif|webp|heic|bmp|tiff?))_\d+x\d+[^/\s]*$"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)(\.(?:png|jpe?g|gif|webp|heic|bmp|tiff?))_(?:thumb|small|middle|large|origin|q\d+)[^/\s]*$"#, with: "$1", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 判断 `ResourceRef` 是否本质为图片（修正 `dws` 将 `@lQLP`/`@lQDP` 图片错标为 `contentType: "file", name: "附件"` 的情况）
    static func isLikelyImageResource(_ ref: ResourceRef, messageType: String = "") -> Bool {
        let ct = ref.contentType.lowercased()
        if ct.contains("image") || ct.contains("photo") || ct == "pic" { return true }
        let cleaned = cleanAttachmentName(ref.name)
        let ext = URL(fileURLWithPath: cleaned).pathExtension.lowercased()
        let imgExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff", "tif"]
        if imgExts.contains(ext) { return true }
        let rid = ref.resourceId
        if ref.resourceIdType.lowercased() == "mediaid" {
            let genericNames: Set<String> = ["", "附件", "image", "图片", "photo", "pic"]
            if genericNames.contains(cleaned.lowercased()) || messageType.lowercased() == "image" {
                if rid.hasPrefix("@lQLP") || rid.hasPrefix("@lQDP") || rid.hasPrefix("@lALP") || rid.hasPrefix("@lADP") || rid.hasPrefix("$iwE") {
                    return true
                }
                if messageType.lowercased() == "image" || messageType.lowercased() == "richtext" {
                    return true
                }
            }
        }
        return false
    }

    /// 对 `image` / `richText` 消息中重复的 `$iwEc...(附件)` 与 `@lQLP...(image)` 引用去重，优先保留 `@lQLP`/`@lQDP` 图片引用
    static func normalizedResources(_ refs: [ResourceRef], messageType: String) -> [ResourceRef] {
        guard !refs.isEmpty else { return [] }
        let hasProperImageMedia = refs.contains {
            ($0.contentType.lowercased().contains("image") || $0.resourceId.hasPrefix("@lQLP") || $0.resourceId.hasPrefix("@lQDP"))
        }
        var out: [ResourceRef] = []
        var seen = Set<String>()
        for r in refs {
            let isShadowDollarRef = hasProperImageMedia
                && r.resourceId.hasPrefix("$iwE")
                && (r.name == "附件" || r.name.isEmpty)
                && r.contentType.lowercased() == "file"
            if isShadowDollarRef { continue }
            guard seen.insert(r.resourceId.isEmpty ? r.name : r.resourceId).inserted else { continue }
            let cleanName = cleanAttachmentName(r.name)
            let isImg = isLikelyImageResource(r, messageType: messageType)
            let normalizedName: String = {
                if isImg && (cleanName.isEmpty || cleanName == "附件" || cleanName.lowercased() == "image") {
                    return "图片"
                }
                return cleanName.isEmpty ? (isImg ? "图片" : "附件") : cleanName
            }()
            let normalizedType = isImg ? "image" : r.contentType
            out.append(ResourceRef(
                name: normalizedName,
                contentType: normalizedType,
                resourceId: r.resourceId,
                resourceIdType: r.resourceIdType
            ))
        }
        return out
    }

    /// 精确调用 `dws chat message list`（支持 older/newer 增量与游标分页）
    static func fetchMessagePage(
        conversationId: String,
        limit: Int = 35,
        time: String? = nil,
        direction: String? = nil
    ) async throws -> MessagePage {
        var args = ["chat", "message", "list", "--conversation-id", conversationId, "--limit", "\(limit)"]
        if let time, !time.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            args.append(contentsOf: ["--time", time])
        }
        if let direction, !direction.isEmpty {
            args.append(contentsOf: ["--direction", direction])
        }
        args.append(contentsOf: ["-f", "json"])

        let obj = try await runJSONCompat(args, timeoutSec: 25)
        let root = (obj["data"] as? [String: Any]) ?? obj
        let list = (obj["messages"] as? [[String: Any]])
            ?? (root["messages"] as? [[String: Any]])
            ?? []
        let hasMore = (obj["hasMore"] as? Bool) ?? (root["hasMore"] as? Bool) ?? false
        let nextCursor = Self.parseCursor(obj["nextCursor"] ?? root["nextCursor"])

        var parsed: [DWSBridge.Chat.Message] = list.compactMap { row in
            parseMessageRow(row, conversationId: conversationId)
        }
        parsed.sort { $0.createTime < $1.createTime }
        return MessagePage(messages: parsed, hasMore: hasMore, nextCursor: nextCursor)
    }

    /// 会话内搜索消息：先瞬时过滤已加载消息，再按需尝试 `dws chat +search-msg`，失败时平滑回退本地结果
    static func searchMessages(
        conversationId: String,
        keyword: String,
        limit: Int = 50,
        loadedMessages: [DWSBridge.Chat.Message] = [],
        tryRemote: Bool = true
    ) async -> [DWSBridge.Chat.Message] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let lowered = q.lowercased()
        let cappedLimit = max(1, min(limit, 100))

        var byId: [String: DWSBridge.Chat.Message] = [:]
        for msg in loadedMessages {
            let hitText = msg.text.lowercased().contains(lowered)
            let hitSender = msg.sender.lowercased().contains(lowered)
            let hitQuote = msg.quotedContent.lowercased().contains(lowered)
            let hitAtt = msg.attachments.contains { $0.lowercased().contains(lowered) }
            if hitText || hitSender || hitQuote || hitAtt {
                byId[msg.id] = msg
            }
        }

        if tryRemote && !conversationId.isEmpty {
            let args = [
                "chat", "+search-msg",
                "--group", conversationId,
                "--query", q,
                "--limit", "\(cappedLimit)",
                "--no-enrich",
                "-f", "json",
            ]
            if let obj = try? await runJSONCompat(args, timeoutSec: 15) {
                let root = (obj["data"] as? [String: Any]) ?? obj
                let list = (obj["messages"] as? [[String: Any]])
                    ?? (root["messages"] as? [[String: Any]])
                    ?? (root["items"] as? [[String: Any]])
                    ?? (root["records"] as? [[String: Any]])
                    ?? []
                for row in list {
                    if let parsed = parseMessageRow(row, conversationId: conversationId) {
                        byId[parsed.id] = parsed
                    }
                }
            }
        }

        var merged = Array(byId.values)
        merged.sort { lhs, rhs in
            if lhs.createTime != rhs.createTime { return lhs.createTime < rhs.createTime }
            return lhs.id < rhs.id
        }
        if merged.count > cappedLimit {
            merged = Array(merged.suffix(cappedLimit))
        }
        return merged
    }

    /// 获取群成员列表（复用 `dws chat +chat-members-list` 与 `DWSBridge.runProcess`）
    static func fetchGroupMembers(conversationId: String) async throws -> [GroupMember] {
        guard !conversationId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        let args = [
            "chat", "+chat-members-list",
            "--conversation-id", conversationId,
            "--member-types", "user,bot",
            "--page-all",
            "--page-limit", "3",
            "-f", "json",
        ]
        let obj = try await runJSONCompat(args, timeoutSec: 20)
        let data = (obj["data"] as? [String: Any]) ?? obj
        let buckets = (data["buckets"] as? [String: Any]) ?? (obj["buckets"] as? [String: Any]) ?? [:]

        let userRows = (buckets["users"] as? [[String: Any]])
            ?? (data["users"] as? [[String: Any]])
            ?? (data["members"] as? [[String: Any]])
            ?? (data["items"] as? [[String: Any]])
            ?? []
        let botRows = (buckets["bots"] as? [[String: Any]])
            ?? (data["bots"] as? [[String: Any]])
            ?? []

        func parseMember(_ row: [String: Any], isBotDefault: Bool) -> GroupMember? {
            let name = (row["name"] as? String)
                ?? (row["nick"] as? String)
                ?? (row["userName"] as? String)
                ?? (row["displayName"] as? String)
                ?? (row["robotName"] as? String)
                ?? ""
            let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanName.isEmpty else { return nil }
            let userId = (row["userId"] as? String) ?? (row["staffId"] as? String) ?? ""
            let openId = (row["openDingTalkId"] as? String)
                ?? (row["senderOpenDingTalkId"] as? String)
                ?? (row["openId"] as? String)
                ?? (row["id"] as? String)
                ?? ""
            let isBot = (row["isBot"] as? Bool) ?? (row["memberType"] as? String == "bot") || isBotDefault
            let role: String
            if let r = row["role"] as? String, !r.isEmpty {
                role = r
            } else if let r = row["groupRole"] as? String, !r.isEmpty {
                role = r
            } else if (row["isOwner"] as? Bool) == true {
                role = "owner"
            } else if (row["isAdmin"] as? Bool) == true || (row["admin"] as? Bool) == true {
                role = "admin"
            } else {
                role = ""
            }
            let title = (row["title"] as? String)
                ?? (row["position"] as? String)
                ?? (row["dept"] as? String)
                ?? ""
            return GroupMember(
                name: cleanName,
                userId: userId,
                openDingTalkId: openId,
                role: role,
                isBot: isBot,
                title: title
            )
        }

        var byId: [String: GroupMember] = [:]
        for row in userRows {
            if let m = parseMember(row, isBotDefault: false) { byId[m.id] = m }
        }
        for row in botRows {
            if let m = parseMember(row, isBotDefault: true) { byId[m.id] = m }
        }

        func sortRank(_ m: GroupMember) -> Int {
            if m.isBot { return 3 }
            let b = m.roleBadge
            if b == "群主" { return 0 }
            if b == "管理员" { return 1 }
            return 2
        }

        return byId.values.sorted { lhs, rhs in
            let rl = sortRank(lhs)
            let rr = sortRank(rhs)
            if rl != rr { return rl < rr }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func parseMessageRow(_ row: [String: Any], conversationId: String) -> DWSBridge.Chat.Message? {
        guard let mid = (row["messageId"] as? String) ?? (row["openMessageId"] as? String),
              !mid.isEmpty else {
            return nil
        }
        let text = (row["text"] as? String) ?? (row["content"] as? String) ?? ""
        let sender = (row["sender"] as? String) ?? (row["sendType"] as? String) ?? "未知"
        let senderOid = (row["senderOpenDingTalkId"] as? String) ?? (row["senderId"] as? String) ?? ""
        let createTime = (row["createTime"] as? String) ?? ""
        let mType = (row["messageType"] as? String) ?? "text"

        var qSender = ""
        var qContent = ""
        if let q = row["quotedMessage"] as? [String: Any] {
            qSender = (q["sender"] as? String) ?? ""
            qContent = (q["content"] as? String) ?? (q["text"] as? String) ?? ""
        }

        var atts: [String] = []
        var rRefs: [ResourceRef] = []
        if let refs = row["resourceRefs"] as? [[String: Any]] {
            for r in refs {
                let name = (r["name"] as? String) ?? (r["contentType"] as? String) ?? "附件"
                let cType = (r["contentType"] as? String) ?? "file"
                let rid = (r["resourceId"] as? String) ?? ""
                let ridType = (r["resourceIdType"] as? String) ?? (r["type"] as? String) ?? "fileId"
                if !name.isEmpty { atts.append(name) }
                if !rid.isEmpty {
                    rRefs.append(ResourceRef(name: name, contentType: cType, resourceId: rid, resourceIdType: ridType))
                }
            }
        }

        return DWSBridge.Chat.Message(
            id: mid,
            conversationId: (row["conversationId"] as? String) ?? (row["openConversationId"] as? String) ?? conversationId,
            text: text,
            sender: sender,
            senderOpenDingTalkId: senderOid,
            createTime: createTime,
            messageType: mType,
            quotedSender: qSender,
            quotedContent: qContent,
            attachments: atts,
            resources: rRefs
        )
    }

    /// 发送后用 `query-send-status` 反查真实 `openMessageId`（对齐官方 dws send → query-send-status → recall 链路）
    static func resolveSentMessageId(openTaskId: String) async -> String? {
        guard !openTaskId.isEmpty else { return nil }
        for attempt in 0..<2 {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            if let obj = try? await runJSONCompat(
                ["chat", "message", "query-send-status", "--open-task-id", openTaskId, "-f", "json"],
                timeoutSec: 12
            ) {
                let data = (obj["data"] as? [String: Any]) ?? obj
                if let mid = (data["openMessageId"] as? String) ?? (data["messageId"] as? String),
                   !mid.isEmpty {
                    return mid
                }
            }
        }
        return nil
    }

    /// 查询单条自己发送的消息已读/未读状态
    static func fetchReadStatus(conversationId: String, messageId: String) async throws -> ReadStatusSummary {
        let obj = try await runJSONCompat(
            ["chat", "message", "read-status", "--conversation-id", conversationId, "--message-id", messageId, "-f", "json"],
            timeoutSec: 15
        )
        let data = (obj["data"] as? [String: Any]) ?? obj
        let readArr = (data["readUsers"] as? [[String: Any]])
            ?? (data["readList"] as? [[String: Any]])
            ?? []
        let unreadArr = (data["unreadUsers"] as? [[String: Any]])
            ?? (data["unreadList"] as? [[String: Any]])
            ?? []
        let readNames = readArr.compactMap { ($0["name"] as? String) ?? ($0["userName"] as? String) ?? ($0["nick"] as? String) }
        let unreadNames = unreadArr.compactMap { ($0["name"] as? String) ?? ($0["userName"] as? String) ?? ($0["nick"] as? String) }
        let readCount = (data["readCount"] as? Int) ?? readArr.count
        let unreadCount = (data["unreadCount"] as? Int) ?? unreadArr.count
        let pretty = (try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .withoutEscapingSlashes]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? ""
        return ReadStatusSummary(
            messageId: messageId,
            readCount: readCount,
            unreadCount: unreadCount,
            readUsers: readNames,
            unreadUsers: unreadNames,
            rawText: pretty
        )
    }

    /// 安全下载消息附件/图片至 `~/Downloads/AkszyDingTalk/`
    static func downloadResource(
        resource: ResourceRef,
        messageId: String,
        conversationId: String
    ) async throws -> URL {
        let fm = FileManager.default
        let dir = downloadsDirectory
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        var args = [
            "chat", "+messages-resource-download",
            "--resource-id", resource.resourceId,
            "--type", resource.resourceIdType.isEmpty ? "fileId" : resource.resourceIdType,
            "--output", "./",
            "--overwrite",
            "-f", "json",
        ]
        if resource.resourceIdType != "fileId" {
            args.append(contentsOf: ["--message-id", messageId, "--open-conversation-id", conversationId])
        }

        // 记录下载前目录快照（文件名 -> 修改时间），以定位 dws 写入的实际文件（兼容随机命名或无后缀文件）
        let beforeMap: [String: Date] = {
            var map: [String: Date] = [:]
            if let urls = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
                for u in urls {
                    let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    map[u.lastPathComponent] = mod
                }
            }
            return map
        }()

        let obj = try await runJSONCompat(args, timeoutSec: 90, workingDirectory: dir)
        let data = (obj["data"] as? [String: Any]) ?? obj
        if let saved = (data["path"] as? String) ?? (data["filePath"] as? String) ?? (data["output"] as? String),
           !saved.isEmpty {
            let candidate = saved.hasPrefix("/") ? URL(fileURLWithPath: saved) : dir.appendingPathComponent(saved)
            if fm.fileExists(atPath: candidate.path) {
                recordCachedResource(resourceId: resource.resourceId, url: candidate)
                return candidate
            }
        }
        let cleanedName = cleanAttachmentName(resource.name)
        for nameCandidate in [resource.name, cleanedName] where !nameCandidate.isEmpty && nameCandidate != "附件" && nameCandidate != "图片" {
            let candidate = dir.appendingPathComponent(nameCandidate)
            if fm.fileExists(atPath: candidate.path) {
                recordCachedResource(resourceId: resource.resourceId, url: candidate)
                return candidate
            }
        }
        // 查找新写入或刚更新的文件
        if let urls = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey], options: [.skipsHiddenFiles]) {
            let changed = urls.compactMap { u -> (URL, Date)? in
                let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
                guard vals?.isRegularFile == true else { return nil }
                let mod = vals?.contentModificationDate ?? .distantPast
                if let prevMod = beforeMap[u.lastPathComponent], mod <= prevMod {
                    return nil
                }
                return (u, mod)
            }.sorted { $0.1 > $1.1 }
            if let newest = changed.first?.0 {
                recordCachedResource(resourceId: resource.resourceId, url: newest)
                return newest
            }
        }
        throw NSError(domain: "DWSChat", code: -4, userInfo: [NSLocalizedDescriptionKey: "下载完成但未找到本地文件（请检查 dws 资源权限）"])
    }

    private static func parseCursor(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }

    private static func runJSONCompat(
        _ args: [String],
        timeoutSec: TimeInterval,
        workingDirectory: URL? = nil
    ) async throws -> [String: Any] {
        guard let exe = DWSBridge.findExecutable() else {
            throw NSError(domain: "DWSChat", code: -1, userInfo: [NSLocalizedDescriptionKey: "未在本机检测到内置钉钉 dws CLI"])
        }
        // 复用 DWSBridge.runProcess（并发排空管道、限流、支持任务取消）
        let res = await DWSBridge.runProcess(
            executable: exe,
            arguments: args,
            timeoutSec: timeoutSec,
            workingDirectory: workingDirectory,
            maxBytes: 512 * 1024
        )
        if res.timedOut {
            throw NSError(domain: "DWSChat", code: -2, userInfo: [NSLocalizedDescriptionKey: "钉钉 dws 请求超时"])
        }
        let raw = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if res.exitCode != 0 {
                let err = (obj["error"] as? [String: Any])?["message"] as? String
                    ?? (obj["errorMsg"] as? String)
                    ?? (obj["message"] as? String)
                    ?? res.stderr
                throw NSError(domain: "DWSChat", code: Int(res.exitCode), userInfo: [NSLocalizedDescriptionKey: String(err.prefix(240))])
            }
            return obj
        }
        if res.exitCode != 0 {
            let err = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "DWSChat", code: Int(res.exitCode), userInfo: [NSLocalizedDescriptionKey: err.isEmpty ? "exit \(res.exitCode)" : String(err.prefix(240))])
        }
        return ["raw": raw]
    }
}
#endif
