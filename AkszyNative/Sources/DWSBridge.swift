#if os(macOS)
import Foundation

/// 钉钉官方工作台 CLI (`dws` / DingTalk-Real-AI/dingtalk-workspace-cli) 的安全只读桥接层。
/// 仅通过 Process 传递参数数组（绝不经过 shell），并严格拦截所有写/修改/删除/发送类子命令。
enum DWSBridge {
    struct CommandResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
        let timedOut: Bool
    }

    private static let allowedDomains: Set<String> = [
        "auth", "calendar", "todo", "doc", "docs", "drive", "contact", "contacts",
        "chat", "im", "approval", "oa", "mail", "sheet", "ai-table", "aitable",
        "base", "attendance", "meeting", "report", "task", "note", "version", "help",
    ]

    private static let blockedVerbs: Set<String> = [
        "send", "post", "reply", "forward", "create", "add", "new", "insert",
        "update", "edit", "modify", "set", "put", "patch", "write", "append",
        "delete", "del", "rm", "remove", "clear", "drop", "purge", "archive",
        "submit", "approve", "reject", "cancel", "revoke", "recall", "withdraw",
        "login", "logout", "token", "refresh", "install", "uninstall", "upgrade",
        "upload", "move", "mv", "rename", "copy", "cp", "share", "grant",
        "invite", "kick", "ban", "mute", "exec", "eval", "run", "raw",
    ]

    private static let allowedReadHints: Set<String> = [
        "list", "get", "search", "find", "query", "info", "me", "status",
        "whoami", "count", "summary", "unread", "help", "version", "events",
        "members", "departments", "depts", "detail", "read", "fetch", "show",
    ]

    private static let maxOutputBytes = 256 * 1024

    static var bundledExecutablePath: String? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("dws"),
              FileManager.default.isExecutableFile(atPath: url.path) else {
            return nil
        }
        return url.path
    }

    private static var runtimeDirectory: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSup.appendingPathComponent("AkszyJW/dws", isDirectory: true)
    }

    /// 将只读内置二进制同步至可写目录 `~/Library/Application Support/AkszyJW/dws/dws`，
    /// 避免 dws 首次运行时在 `.app/Contents/Resources/` 内解压动态库破坏应用签名。
    static func ensureRuntimeExecutable() -> String? {
        guard let bundled = bundledExecutablePath else { return nil }
        let fm = FileManager.default
        let dir = runtimeDirectory
        let dest = dir.appendingPathComponent("dws")
        let stamp = dir.appendingPathComponent(".bundled-stamp")

        let bAttrs = try? fm.attributesOfItem(atPath: bundled)
        let bSize = (bAttrs?[.size] as? NSNumber)?.int64Value ?? 0
        let bMtime = (bAttrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let curStamp = "\(bSize)-\(Int64(bMtime))"

        if fm.isExecutableFile(atPath: dest.path),
           let saved = try? String(contentsOf: stamp, encoding: .utf8),
           saved == curStamp {
            return dest.path
        }

        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let tmp = dir.appendingPathComponent("dws.tmp")
            if fm.fileExists(atPath: tmp.path) { try? fm.removeItem(at: tmp) }
            try fm.copyItem(at: URL(fileURLWithPath: bundled), to: tmp)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmp.path)
            if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
            try fm.moveItem(at: tmp, to: dest)
            try curStamp.write(to: stamp, atomically: true, encoding: .utf8)
            return dest.path
        } catch {
            return nil
        }
    }

    static func findExecutable() -> String? {
        let fm = FileManager.default
        // 1) 优先使用内置于 .app/Contents/Resources/dws 的二进制（同步至可写运行目录）
        if let runtime = ensureRuntimeExecutable() {
            return runtime
        }

        // 2) 回退常见安装路径
        var candidates: [String] = []
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                candidates.append(String(dir) + "/dws")
            }
        }
        let home = fm.homeDirectoryForCurrentUser.path
        candidates.append(contentsOf: [
            "/opt/homebrew/bin/dws",
            "/usr/local/bin/dws",
            "\(home)/.local/bin/dws",
            "\(home)/go/bin/dws",
            "\(home)/.dws/bin/dws",
        ])

        for p in candidates where fm.isExecutableFile(atPath: p) {
            return p
        }
        return nil
    }

    static func loginCommand() -> String? {
        guard let exe = findExecutable() else { return nil }
        let escaped = exe.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)' auth login"
    }

    static func openLoginInTerminal() {
        guard let cmd = loginCommand() else { return }
        let safeCmd = cmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "tell application \"Terminal\"\nactivate\ndo script \"\(safeCmd)\"\nend tell"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }

    static func status() async -> [String: Any] {
        guard let exe = findExecutable() else {
            return [
                "installed": false,
                "path": "",
                "version": "",
                "loggedIn": false,
                "installHint": "curl -fsSL https://raw.githubusercontent.com/DingTalk-Real-AI/dingtalk-workspace-cli/main/scripts/install.sh | sh",
                "note": "未在本机检测到钉钉 dws CLI；且企业/高校组织数据需学校钉钉管理员在后台开启 DWS CLI 开关后方可使用。",
            ]
        }

        let verRes = await runProcess(executable: exe, arguments: ["--version"], timeoutSec: 8)
        let version = verRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines).first ?? ""

        let authRes = await runProcess(executable: exe, arguments: ["auth", "status"], timeoutSec: 12)
        let authRaw = authRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let authErr = authRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedAuth: Any = authRaw.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? authRaw
        let combinedLower = (authRaw + " " + authErr).lowercased()
        let loggedIn = authRes.exitCode == 0
            && !combinedLower.contains("not logged")
            && !combinedLower.contains("unauthenticated")
            && !combinedLower.contains("未登录")

        let isBundled = (bundledExecutablePath != nil)
        return [
            "installed": true,
            "bundled": isBundled,
            "path": exe,
            "version": version,
            "loggedIn": loggedIn,
            "authStatus": parsedAuth,
            "authExitCode": authRes.exitCode,
            "authStderr": String(authErr.prefix(400)),
        ]
    }

    static func help(topic: String?) async -> [String: Any] {
        guard let exe = findExecutable() else {
            return ["error": "未在本机检测到 dws CLI", "installed": false]
        }
        var args: [String] = []
        if let topic = topic?.trimmingCharacters(in: .whitespacesAndNewlines), !topic.isEmpty {
            let clean = topic.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard let first = clean.first, allowedDomains.contains(first.lowercased()) else {
                return ["error": "不支持的帮助主题：\(topic)"]
            }
            args.append(contentsOf: clean)
        }
        args.append("--help")
        let res = await runProcess(executable: exe, arguments: args, timeoutSec: 10)
        return [
            "exitCode": res.exitCode,
            "help": res.stdout.isEmpty ? res.stderr : res.stdout,
        ]
    }

    static func runReadOnly(args: [String]) async -> [String: Any] {
        guard let exe = findExecutable() else {
            return [
                "error": "未在本机检测到钉钉 dws CLI，请先安装并确认学校钉钉管理员已开启 DWS CLI 权限。",
                "installed": false,
            ]
        }

        let cleaned = args.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard let domain = cleaned.first?.lowercased() else {
            return ["error": "参数不能为空，示例：[\"todo\", \"list\"] 或 [\"calendar\", \"events\"]"]
        }
        guard allowedDomains.contains(domain) else {
            return ["error": "拒绝执行：不支持的业务域 '\(domain)'"]
        }
        if domain == "auth" {
            let sub = cleaned.dropFirst().first?.lowercased() ?? ""
            guard sub == "status" || sub == "whoami" || sub == "--help" || sub == "-h" else {
                return ["error": "拒绝执行：auth 仅允许 status/whoami 只读子命令"]
            }
        }

        var hasReadVerb = (domain == "version" || domain == "help")
        for token in cleaned {
            let low = token.lowercased()
            if low == "--help" || low == "-h" || low == "--version" {
                hasReadVerb = true
                continue
            }
            if low.hasPrefix("--dangerously") || low == "--force" || low == "--yes" || low == "-y" {
                return ["error": "拒绝执行：禁止参数 '\(token)'"]
            }
            if !low.hasPrefix("-") {
                // 检查子命令段是否命中写动词黑名单（支持 foo-bar / foo_bar）
                let parts = low.split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == ":" }).map(String.init)
                for p in parts {
                    if blockedVerbs.contains(p) {
                        return ["error": "安全拦截：禁止通过只读工具执行写/变更操作 '\(token)'"]
                    }
                    if allowedReadHints.contains(p) {
                        hasReadVerb = true
                    }
                }
            }
        }
        guard hasReadVerb else {
            return ["error": "安全拦截：仅允许包含只读查询动作（如 list/get/search/query/status/me/events）的 dws 命令"]
        }

        var finalArgs = cleaned
        if !finalArgs.contains("--help") && !finalArgs.contains("-h") && domain != "version" && domain != "help"
            && !finalArgs.contains("--format") && !finalArgs.contains("-o") {
            finalArgs.append(contentsOf: ["--format", "json"])
        }

        let res = await runProcess(executable: exe, arguments: finalArgs, timeoutSec: 20)
        if res.timedOut {
            return ["error": "dws 命令执行超时（20s）", "args": finalArgs]
        }

        let rawOut = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: Any
        if let data = rawOut.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) {
            parsed = obj
        } else {
            parsed = rawOut
        }
        return [
            "exitCode": res.exitCode,
            "args": finalArgs,
            "data": parsed,
            "stderr": res.stderr.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
    }

    static func runProcess(
        executable: String,
        arguments: [String],
        timeoutSec: TimeInterval,
        workingDirectory: URL? = nil,
        maxBytes: Int = maxOutputBytes
    ) async -> CommandResult {
        final class ProcBox: @unchecked Sendable {
            let lock = NSLock()
            var proc: Process?
            var cancelled = false
            func cancel() {
                lock.lock()
                cancelled = true
                let p = proc
                lock.unlock()
                if let p, p.isRunning { p.terminate() }
            }
        }
        let box = ProcBox()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async {
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: executable)
                    proc.arguments = arguments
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
                        let already = finished
                        lock.unlock()
                        if !already && proc.isRunning {
                            timedOut = true
                            proc.terminate()
                        }
                    }
                    DispatchQueue.global().asyncAfter(deadline: .now() + timeoutSec, execute: killer)

                    box.lock.lock()
                    box.proc = proc
                    let alreadyCancelled = box.cancelled
                    box.lock.unlock()
                    if alreadyCancelled {
                        killer.cancel()
                        cont.resume(returning: CommandResult(exitCode: -1, stdout: "", stderr: "已取消", timedOut: false))
                        return
                    }

                    do {
                        try proc.run()
                    } catch {
                        killer.cancel()
                        cont.resume(returning: CommandResult(exitCode: -1, stdout: "", stderr: error.localizedDescription, timedOut: false))
                        return
                    }

                    // 并发排空 stdout/stderr，防止任一管道缓冲区写满导致死锁
                    let group = DispatchGroup()
                    var outData = Data()
                    var errData = Data()
                    group.enter()
                    DispatchQueue.global(qos: .utility).async {
                        outData = Self.readLimited(outPipe.fileHandleForReading, limit: maxBytes)
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .utility).async {
                        errData = Self.readLimited(errPipe.fileHandleForReading, limit: 64 * 1024)
                        group.leave()
                    }
                    group.wait()
                    proc.waitUntilExit()

                    lock.lock()
                    finished = true
                    lock.unlock()
                    killer.cancel()

                    cont.resume(returning: CommandResult(
                        exitCode: proc.terminationStatus,
                        stdout: String(decoding: outData, as: UTF8.self),
                        stderr: String(decoding: errData, as: UTF8.self),
                        timedOut: timedOut
                    ))
                }
            }
        } onCancel: {
            box.cancel()
        }
    }

    private static func readLimited(_ handle: FileHandle, limit: Int) -> Data {
        var buffer = Data()
        while buffer.count < limit {
            let chunk = handle.readData(ofLength: min(16 * 1024, limit - buffer.count))
            if chunk.isEmpty { break }
            buffer.append(chunk)
        }
        return buffer
    }

    // MARK: - 钉钉聊天 UI 专用接口（仅供用户在原生聊天界面直接触发，不暴露给 MCP / AI 只读工具）

    enum Chat {
        struct SelfProfile: Equatable, Codable {
            let name: String
            let userId: String
            let openDingTalkId: String
            let dept: String
            let org: String
        }

        struct ContactUser: Identifiable, Hashable {
            var id: String { openDingTalkId.isEmpty ? userId : openDingTalkId }
            let name: String
            let userId: String
            let openDingTalkId: String
        }

        struct Conversation: Identifiable, Hashable, Codable {
            let id: String
            var name: String
            var type: String // "direct" | "group"
            var latestTime: String
            var memberCount: Int
            var isUnread: Bool
            var peerOpenDingTalkId: String = ""
            var lastPreview: String = ""

            var isGroup: Bool { type == "group" }
        }

        struct Message: Identifiable, Hashable, Codable {
            let id: String
            let conversationId: String
            let text: String
            let sender: String
            let senderOpenDingTalkId: String
            let createTime: String
            let messageType: String
            let quotedSender: String
            let quotedContent: String
            let attachments: [String]
            var resources: [ResourceRef] = []
            var isSending: Bool = false
            var sendError: String? = nil
        }

        struct SendOutcome {
            let ok: Bool
            let openTaskId: String
            let message: String
        }

        private static func runJSON(_ args: [String], timeoutSec: TimeInterval = 25) async throws -> [String: Any] {
            guard let exe = DWSBridge.findExecutable() else {
                throw NSError(domain: "DWSChat", code: -1, userInfo: [NSLocalizedDescriptionKey: "未在本机检测到内置钉钉 dws CLI"])
            }
            let res = await DWSBridge.runProcess(executable: exe, arguments: args, timeoutSec: timeoutSec)
            if res.timedOut {
                throw NSError(domain: "DWSChat", code: -2, userInfo: [NSLocalizedDescriptionKey: "钉钉 dws 请求超时"])
            }
            let raw = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if let data = raw.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if res.exitCode != 0 {
                    let errMsg = extractErrorMessage(from: obj, stderr: res.stderr)
                    throw NSError(domain: "DWSChat", code: Int(res.exitCode), userInfo: [NSLocalizedDescriptionKey: errMsg])
                }
                return obj
            }
            if res.exitCode != 0 {
                let err = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                let fallback = err.isEmpty ? (raw.isEmpty ? "exit \(res.exitCode)" : String(raw.prefix(240))) : String(err.prefix(240))
                throw NSError(domain: "DWSChat", code: Int(res.exitCode), userInfo: [NSLocalizedDescriptionKey: fallback])
            }
            return ["raw": raw]
        }

        private static func extractErrorMessage(from obj: [String: Any], stderr: String) -> String {
            if let err = obj["error"] as? [String: Any], let m = err["message"] as? String, !m.isEmpty { return m }
            if let m = obj["errorMsg"] as? String, !m.isEmpty { return m }
            if let m = obj["message"] as? String, !m.isEmpty { return m }
            if let m = obj["msg"] as? String, !m.isEmpty { return m }
            let s = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? "钉钉接口调用失败" : String(s.prefix(240))
        }

        static func fetchSelf() async throws -> SelfProfile {
            let obj = try await runJSON(["contact", "+me", "-f", "json"], timeoutSec: 15)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let name = (data["name"] as? String) ?? ""
            let userId = (data["userId"] as? String) ?? ""
            let dept = (data["dept"] as? String) ?? ""
            let org = (data["org"] as? String) ?? ""
            var openId = (data["openDingTalkId"] as? String) ?? ""
            if openId.isEmpty && !name.isEmpty {
                let matched = (try? await searchUsers(query: name)) ?? []
                if let hit = matched.first(where: { (!userId.isEmpty && $0.userId == userId) || $0.name == name }) {
                    openId = hit.openDingTalkId
                }
            }
            return SelfProfile(name: name, userId: userId, openDingTalkId: openId, dept: dept, org: org)
        }

        static func searchUsers(query: String) async throws -> [ContactUser] {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !q.isEmpty else { return [] }
            let obj = try await runJSON(["contact", "+search-user", "--query", q, "-f", "json"], timeoutSec: 15)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let list = (data["users"] as? [[String: Any]]) ?? []
            return list.compactMap { row in
                let name = (row["name"] as? String) ?? ""
                let uid = (row["userId"] as? String) ?? ""
                let oid = (row["openDingTalkId"] as? String) ?? ""
                guard !name.isEmpty, !(uid.isEmpty && oid.isEmpty) else { return nil }
                return ContactUser(name: name, userId: uid, openDingTalkId: oid)
            }
        }

        static func fetchConversations() async throws -> [Conversation] {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
            let start = fmt.string(from: Date().addingTimeInterval(-30 * 24 * 3600))

            async let recentRes: [String: Any]? = try? runJSON(
                ["chat", "+recent-conversations", "--start", start, "--limit", "50", "--page-limit", "3", "-f", "json"],
                timeoutSec: 25
            )
            async let unreadRes: [String: Any]? = try? runJSON(
                ["chat", "+unread-chats", "-f", "json"],
                timeoutSec: 15
            )
            async let groupsRes: [String: Any]? = try? runJSON(
                ["chat", "+my-groups", "-f", "json"],
                timeoutSec: 15
            )

            let (recent, unread, groups) = await (recentRes, unreadRes, groupsRes)
            if recent == nil && unread == nil && groups == nil {
                // 全部失败时再抛一次具体错误（便于区分未登录 vs 网络异常）
                _ = try await runJSON(["chat", "+unread-chats", "-f", "json"], timeoutSec: 15)
            }

            var map: [String: Conversation] = [:]

            if let unreadList = (unread?["conversations"] as? [[String: Any]])
                ?? ((unread?["data"] as? [String: Any])?["conversations"] as? [[String: Any]]) {
                for row in unreadList {
                    guard let cid = row["conversationId"] as? String, !cid.isEmpty else { continue }
                    let name = (row["name"] as? String) ?? ""
                    map[cid] = Conversation(
                        id: cid,
                        name: name.isEmpty ? "会话" : name,
                        type: "group",
                        latestTime: "",
                        memberCount: 0,
                        isUnread: true
                    )
                }
            }

            if let data = recent?["data"] as? [String: Any],
               let list = data["conversations"] as? [[String: Any]] {
                for row in list {
                    guard let cid = row["conversationId"] as? String, !cid.isEmpty else { continue }
                    let name = (row["name"] as? String) ?? ""
                    let type = (row["type"] as? String) ?? "group"
                    let time = (row["latestMessageTime"] as? String) ?? ""
                    if var existing = map[cid] {
                        if !name.isEmpty { existing.name = name }
                        existing.type = type
                        if !time.isEmpty { existing.latestTime = time }
                        map[cid] = existing
                    } else {
                        map[cid] = Conversation(
                            id: cid,
                            name: name.isEmpty ? (type == "direct" ? "单聊" : "群聊") : name,
                            type: type,
                            latestTime: time,
                            memberCount: 0,
                            isUnread: false
                        )
                    }
                }
            }

            if let gList = (groups?["groups"] as? [[String: Any]])
                ?? ((groups?["data"] as? [String: Any])?["groups"] as? [[String: Any]]) {
                for row in gList {
                    guard let cid = row["conversationId"] as? String, !cid.isEmpty else { continue }
                    let name = (row["name"] as? String) ?? ""
                    let members = (row["memberCount"] as? Int) ?? 0
                    if var existing = map[cid] {
                        if existing.name.isEmpty || existing.name == "会话" || existing.name == "群聊" {
                            existing.name = name.isEmpty ? existing.name : name
                        }
                        if members > 0 { existing.memberCount = members }
                        existing.type = "group"
                        map[cid] = existing
                    } else {
                        map[cid] = Conversation(
                            id: cid,
                            name: name.isEmpty ? "群聊" : name,
                            type: "group",
                            latestTime: "",
                            memberCount: members,
                            isUnread: false
                        )
                    }
                }
            }

            return map.values.sorted { lhs, rhs in
                if lhs.isUnread != rhs.isUnread { return lhs.isUnread && !rhs.isUnread }
                if lhs.latestTime != rhs.latestTime { return lhs.latestTime > rhs.latestTime }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }

        static func fetchMessages(conversationId: String, limit: Int = 40) async throws -> [Message] {
            let obj = try await runJSON(
                ["chat", "message", "list", "--conversation-id", conversationId, "--limit", "\(limit)", "-f", "json"],
                timeoutSec: 25
            )
            let list = (obj["messages"] as? [[String: Any]])
                ?? ((obj["data"] as? [String: Any])?["messages"] as? [[String: Any]])
                ?? []

            var parsed: [Message] = list.compactMap { row in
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
                if let refs = row["resourceRefs"] as? [[String: Any]] {
                    for r in refs {
                        let name = (r["name"] as? String) ?? (r["contentType"] as? String) ?? "附件"
                        if !name.isEmpty { atts.append(name) }
                    }
                }

                return Message(
                    id: mid,
                    conversationId: conversationId,
                    text: text,
                    sender: sender,
                    senderOpenDingTalkId: senderOid,
                    createTime: createTime,
                    messageType: mType,
                    quotedSender: qSender,
                    quotedContent: qContent,
                    attachments: atts
                )
            }
            // 按时间正序展示（旧消息在上、新消息在下）
            parsed.sort { $0.createTime < $1.createTime }
            return parsed
        }

        static func sendMessage(conversationId: String, content: String, peerOpenDingTalkId: String? = nil) async throws -> SendOutcome {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw NSError(domain: "DWSChat", code: -3, userInfo: [NSLocalizedDescriptionKey: "消息内容不能为空"])
            }
            var args = ["chat", "message", "send"]
            if let oid = peerOpenDingTalkId, !oid.isEmpty, conversationId.isEmpty {
                args.append(contentsOf: ["--open-dingtalk-id", oid])
            } else {
                args.append(contentsOf: ["--conversation-id", conversationId])
            }
            args.append(contentsOf: [
                "--content", trimmed,
                "--ai-tag=false",
                "--idempotency-key", UUID().uuidString,
                "-f", "json",
            ])
            let obj = try await runJSON(args, timeoutSec: 25)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let taskId = (data["openTaskId"] as? String) ?? (obj["openTaskId"] as? String) ?? ""
            return SendOutcome(ok: true, openTaskId: taskId, message: "已发送")
        }

        static func sendDirectMessage(userId: String, openDingTalkId: String, content: String) async throws -> SendOutcome {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw NSError(domain: "DWSChat", code: -3, userInfo: [NSLocalizedDescriptionKey: "消息内容不能为空"])
            }
            var args = ["chat", "message", "send"]
            if !openDingTalkId.isEmpty {
                args.append(contentsOf: ["--open-dingtalk-id", openDingTalkId])
            } else {
                args.append(contentsOf: ["--user", userId])
            }
            args.append(contentsOf: [
                "--content", trimmed,
                "--ai-tag=false",
                "--idempotency-key", UUID().uuidString,
                "-f", "json",
            ])
            let obj = try await runJSON(args, timeoutSec: 25)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let taskId = (data["openTaskId"] as? String) ?? (obj["openTaskId"] as? String) ?? ""
            return SendOutcome(ok: true, openTaskId: taskId, message: "已发送")
        }

        static func sendFile(conversationId: String, fileURL: URL) async throws -> SendOutcome {
            let args = [
                "chat", "message", "send",
                "--conversation-id", conversationId,
                "--msg-type", "file",
                "--file", fileURL.path,
                "--ai-tag=false",
                "--idempotency-key", UUID().uuidString,
                "-f", "json",
            ]
            let obj = try await runJSON(args, timeoutSec: 120)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let taskId = (data["openTaskId"] as? String) ?? (obj["openTaskId"] as? String) ?? ""
            return SendOutcome(ok: true, openTaskId: taskId, message: "文件已发送")
        }

        static func replyMessage(conversationId: String, refMsgId: String, refSenderId: String, content: String) async throws -> SendOutcome {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw NSError(domain: "DWSChat", code: -3, userInfo: [NSLocalizedDescriptionKey: "回复内容不能为空"])
            }
            let args = [
                "chat", "message", "reply",
                "--group", conversationId,
                "--ref-msg-id", refMsgId,
                "--ref-sender", refSenderId,
                "--content", trimmed,
                "--ai-tag=false",
                "--uuid", UUID().uuidString,
                "-f", "json",
            ]
            let obj = try await runJSON(args, timeoutSec: 25)
            let data = (obj["data"] as? [String: Any]) ?? obj
            let taskId = (data["openTaskId"] as? String) ?? ""
            return SendOutcome(ok: true, openTaskId: taskId, message: "已回复")
        }

        static func recallMessage(conversationId: String, messageId: String) async throws {
            _ = try await runJSON(
                ["chat", "message", "recall", "--conversation-id", conversationId, "--message-id", messageId, "-f", "json"],
                timeoutSec: 20
            )
        }
    }
}
#endif
