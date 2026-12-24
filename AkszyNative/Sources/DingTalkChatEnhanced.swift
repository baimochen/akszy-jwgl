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
            let mid = (row["messageId"] as? String) ?? (row["openMessageId"] as? String) ?? UUID().uuidString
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
                conversationId: conversationId,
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
        parsed.sort { $0.createTime < $1.createTime }
        return MessagePage(messages: parsed, hasMore: hasMore, nextCursor: nextCursor)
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

        let obj = try await runJSONCompat(args, timeoutSec: 90, workingDirectory: dir)
        let data = (obj["data"] as? [String: Any]) ?? obj
        if let saved = (data["path"] as? String) ?? (data["filePath"] as? String) ?? (data["output"] as? String),
           !saved.isEmpty {
            let candidate = saved.hasPrefix("/") ? URL(fileURLWithPath: saved) : dir.appendingPathComponent(saved)
            if fm.fileExists(atPath: candidate.path) { return candidate }
        }
        let fallback = dir.appendingPathComponent(resource.name)
        if fm.fileExists(atPath: fallback.path) { return fallback }
        return dir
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
        let res = await withCheckedContinuation { (cont: CheckedContinuation<DWSBridge.CommandResult, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: exe)
                proc.arguments = args
                if let wd = workingDirectory {
                    proc.currentDirectoryURL = wd
                }
                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                proc.standardInput = FileHandle.nullDevice

                var timedOut = false
                let lock = NSLock()
                var finished = false
                let killer = DispatchWorkItem {
                    lock.lock()
                    let done = finished
                    lock.unlock()
                    if !done && proc.isRunning {
                        timedOut = true
                        proc.terminate()
                    }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeoutSec, execute: killer)
                do {
                    try proc.run()
                } catch {
                    killer.cancel()
                    cont.resume(returning: DWSBridge.CommandResult(exitCode: -1, stdout: "", stderr: error.localizedDescription, timedOut: false))
                    return
                }
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                lock.lock(); finished = true; lock.unlock()
                killer.cancel()
                cont.resume(returning: DWSBridge.CommandResult(
                    exitCode: proc.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self),
                    timedOut: timedOut
                ))
            }
        }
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
