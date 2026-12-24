#if os(macOS)
import Foundation
import Combine

/// 可接入 DeepSeek（及任意 OpenAI-compatible 网关）的客户端接口。
/// 默认地址 `https://api.deepseek.com`、默认模型 `deepseek-chat`，API Key 安全保存于 macOS Keychain。
/// 支持 Function Calling 自动复用 `MCPServer` 提供的全部只读工具（教务 / OA / 学工 / 钉钉 dws）。
/// 支持 SSE 流式输出（`stream: true`），并在接口返回非 SSE JSON 或 HTTP 400 时自动回退非流式请求。
enum AIAssistantClient {
    struct Config: Equatable {
        var baseURL: String
        var model: String
        var apiKey: String
    }

    struct Response {
        let content: String
        let model: String
        let toolCallsUsed: [String]
        let totalTokens: Int
    }

    /// 供原生聊天界面订阅的实时流式状态（仅在 `publishLiveState: true` 时更新）
    @MainActor
    final class LiveStreamState: ObservableObject {
        @Published var isStreaming = false
        @Published var activeText = ""
        @Published var activeReasoning = ""
        @Published var activeTool = ""
        @Published var activeToolsUsed: [String] = []

        func beginRound() {
            isStreaming = true
            activeText = ""
            activeReasoning = ""
            activeTool = ""
        }

        func appendContent(_ delta: String) {
            guard !delta.isEmpty else { return }
            isStreaming = true
            activeText += delta
        }

        func appendReasoning(_ delta: String) {
            guard !delta.isEmpty else { return }
            isStreaming = true
            activeReasoning += delta
        }

        func beginTool(_ name: String) {
            isStreaming = true
            activeTool = name
            if !name.isEmpty {
                activeToolsUsed.append(name)
            }
        }

        func clearActiveTool() {
            activeTool = ""
        }

        func reset() {
            isStreaming = false
            activeText = ""
            activeReasoning = ""
            activeTool = ""
            activeToolsUsed = []
        }
    }

    @MainActor
    static let liveState = LiveStreamState()

    enum ClientError: LocalizedError {
        case missingAPIKey
        case invalidURL(String)
        case httpError(Int, String)
        case badResponse(String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey: return "尚未配置 DeepSeek API Key（请在「设置 → 账号与接口」填写，或设置环境变量 DEEPSEEK_API_KEY）"
            case .invalidURL(let s): return "无效的 API 地址：\(s)"
            case .httpError(let code, let msg): return "AI 接口请求失败 (HTTP \(code))：\(msg)"
            case .badResponse(let s): return "AI 接口返回异常：\(s)"
            }
        }
    }

    static let defaultBaseURL = "https://api.deepseek.com"
    static let defaultModel = "deepseek-chat"

    private static let baseURLKey = "ai_deepseek_base_url"
    private static let modelKey = "ai_deepseek_model"
    private static let keychainService = "com.akszy.jwgl.ai"
    private static let keychainAccount = "deepseek"

    static var baseURL: String {
        get {
            let v = (UserDefaults.standard.string(forKey: baseURLKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? defaultBaseURL : v
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            UserDefaults.standard.set(clean.isEmpty ? defaultBaseURL : clean, forKey: baseURLKey)
        }
    }

    static var model: String {
        get {
            let v = (UserDefaults.standard.string(forKey: modelKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? defaultModel : v
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(clean.isEmpty ? defaultModel : clean, forKey: modelKey)
        }
    }

    static func loadAPIKey() -> String {
        if let env = ProcessInfo.processInfo.environment["DEEPSEEK_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return env
        }
        guard let data = Credentials.loadSecretData(service: keychainService, account: keychainAccount),
              let key = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return ""
        }
        return key
    }

    static func saveAPIKey(_ key: String) {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            Credentials.deleteSecretData(service: keychainService, account: keychainAccount)
        } else {
            Credentials.saveSecretData(Data(clean.utf8), service: keychainService, account: keychainAccount)
        }
    }

    static func currentConfig() -> Config {
        Config(baseURL: baseURL, model: model, apiKey: loadAPIKey())
    }

    static func chatCompletionsURL(from base: String) throws -> URL {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { throw ClientError.invalidURL(base) }
        let full: String
        if trimmed.hasSuffix("/chat/completions") {
            full = trimmed
        } else {
            full = "\(trimmed)/chat/completions"
        }
        guard let url = URL(string: full), let scheme = url.scheme, scheme == "https" || scheme == "http" else {
            throw ClientError.invalidURL(full)
        }
        return url
    }

    static func testConnection(config: Config? = nil) async throws -> String {
        let resp = try await ask(
            prompt: "请仅回复：OK",
            systemPrompt: "你是连通性检测助手，只输出简短确认。",
            useTools: false,
            config: config,
            stream: false,
            publishLiveState: false
        )
        return resp.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 发起一次带只读 Tool Calling（教务 / OA / 学工 / 钉钉 dws）的 DeepSeek 对话
    static func ask(
        prompt: String,
        history: [[String: Any]] = [],
        systemPrompt: String? = nil,
        useTools: Bool = true,
        maxToolRounds: Int = 6,
        config: Config? = nil,
        stream: Bool = true,
        publishLiveState: Bool = true,
        onStreamDelta: (@Sendable (String) -> Void)? = nil,
        onToolProgress: (@Sendable (String) -> Void)? = nil
    ) async throws -> Response {
        let cfg = config ?? currentConfig()
        guard !cfg.apiKey.isEmpty else { throw ClientError.missingAPIKey }
        let endpoint = try chatCompletionsURL(from: cfg.baseURL)

        var messages: [[String: Any]] = []
        let sys = systemPrompt ?? "你是阿克苏职业技术学院教务助手 AI。你可以调用只读工具查询教务、办公 OA、智慧学工以及本机钉钉 dws CLI 数据。所有查询都是只读的，请准确基于工具返回的真实数据用简洁中文回答；不要编造数据。"
        messages.append(["role": "system", "content": sys])
        messages.append(contentsOf: history)
        messages.append(["role": "user", "content": prompt])

        let tools = useTools ? MCPServer.openAIToolDefinitions() : []
        var toolCallsUsed: [String] = []
        var totalTokens = 0
        var finalModel = cfg.model
        var useStreaming = stream

        if publishLiveState {
            await MainActor.run { liveState.reset() }
        }

        do {
            for _ in 0...max(0, maxToolRounds) {
                try Task.checkCancellation()
                if publishLiveState {
                    await MainActor.run { liveState.beginRound() }
                }

                var body: [String: Any] = [
                    "model": cfg.model,
                    "messages": messages,
                    "stream": useStreaming,
                ]
                if !tools.isEmpty {
                    body["tools"] = tools
                    body["tool_choice"] = "auto"
                }

                let roundResult: RoundResult
                if useStreaming {
                    do {
                        roundResult = try await postStream(
                            url: endpoint,
                            apiKey: cfg.apiKey,
                            body: body,
                            publishLiveState: publishLiveState,
                            onStreamDelta: onStreamDelta
                        )
                    } catch StreamFallbackError.retryNonStreaming {
                        // 网关不支持 stream: true（如 HTTP 400），本轮及后续轮次平滑回退至非流式请求
                        useStreaming = false
                        body["stream"] = false
                        let respJSON = try await postJSON(url: endpoint, apiKey: cfg.apiKey, body: body)
                        roundResult = try await parseNonStreamingResponse(
                            respJSON,
                            publishLiveState: publishLiveState,
                            onStreamDelta: onStreamDelta
                        )
                    }
                } else {
                    let respJSON = try await postJSON(url: endpoint, apiKey: cfg.apiKey, body: body)
                    roundResult = try await parseNonStreamingResponse(
                        respJSON,
                        publishLiveState: publishLiveState,
                        onStreamDelta: onStreamDelta
                    )
                }

                if let m = roundResult.model, !m.isEmpty { finalModel = m }
                totalTokens += roundResult.totalTokens

                let assistantMsg = roundResult.assistantMessage
                if useTools,
                   let toolCalls = assistantMsg["tool_calls"] as? [[String: Any]],
                   !toolCalls.isEmpty {
                    messages.append(assistantMsg)
                    for tc in toolCalls {
                        let callId = tc["id"] as? String ?? UUID().uuidString
                        let fn = tc["function"] as? [String: Any] ?? [:]
                        let fnName = fn["name"] as? String ?? ""
                        let argsStr = fn["arguments"] as? String ?? "{}"
                        let argsObj: [String: Any] = argsStr.data(using: .utf8)
                            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

                        toolCallsUsed.append(fnName)
                        let progressName = fnName.isEmpty ? "tool" : fnName
                        onToolProgress?(progressName)
                        if publishLiveState {
                            await MainActor.run { liveState.beginTool(progressName) }
                        }

                        try Task.checkCancellation()
                        let toolResult = await MCPServer.executeToolJSON(name: fnName, args: argsObj)
                        // 避免硬截断破坏 JSON 结构：超长时包装为合法 JSON 摘要对象
                        let finalToolContent: String
                        if toolResult.count > 16000 {
                            let wrapped: [String: Any] = [
                                "truncated": true,
                                "originalLength": toolResult.count,
                                "preview": String(toolResult.prefix(15000)),
                                "note": "工具返回过长已截取前 15000 字符，请缩小查询范围或提示用户。",
                            ]
                            finalToolContent = (try? JSONSerialization.data(withJSONObject: wrapped, options: [.withoutEscapingSlashes]))
                                .flatMap { String(data: $0, encoding: .utf8) }
                                ?? toolResult
                        } else {
                            finalToolContent = toolResult
                        }
                        messages.append([
                            "role": "tool",
                            "tool_call_id": callId,
                            "content": finalToolContent,
                        ])
                    }
                    if publishLiveState {
                        await MainActor.run { liveState.clearActiveTool() }
                    }
                    continue
                }

                let rawContent = (assistantMsg["content"] as? String) ?? ""
                let reasoning = (assistantMsg["reasoning_content"] as? String) ?? ""
                let content = rawContent.isEmpty ? reasoning : rawContent
                if publishLiveState {
                    await MainActor.run { liveState.reset() }
                }
                return Response(
                    content: content,
                    model: finalModel,
                    toolCallsUsed: toolCallsUsed,
                    totalTokens: totalTokens
                )
            }

            if publishLiveState {
                await MainActor.run { liveState.reset() }
            }
            throw ClientError.badResponse("工具调用轮次超过上限（\(maxToolRounds)）")
        } catch {
            if publishLiveState {
                await MainActor.run { liveState.reset() }
            }
            throw error
        }
    }

    /// 命令行模式：`AkszyJW --ai "你的问题"`
    static func runCLIBlocking(prompt: String) -> Never {
        Task.detached(priority: .userInitiated) {
            do {
                let res = try await ask(prompt: prompt, stream: false, publishLiveState: false)
                let out: [String: Any] = [
                    "model": res.model,
                    "toolCalls": res.toolCallsUsed,
                    "totalTokens": res.totalTokens,
                    "answer": res.content,
                ]
                if let data = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .withoutEscapingSlashes]) {
                    FileHandle.standardOutput.write(data)
                    FileHandle.standardOutput.write(Data("\n".utf8))
                } else {
                    print(res.content)
                }
                exit(0)
            } catch {
                let msg = "Error: \(error.localizedDescription)\n"
                FileHandle.standardError.write(Data(msg.utf8))
                exit(1)
            }
        }
        dispatchMain()
    }

    private enum StreamFallbackError: Error {
        case retryNonStreaming
    }

    private struct RoundResult {
        let assistantMessage: [String: Any]
        let model: String?
        let totalTokens: Int
    }

    private struct ToolCallAccumulator {
        var id: String = ""
        var type: String = "function"
        var name: String = ""
        var arguments: String = ""
    }

    private static func parseNonStreamingResponse(
        _ respJSON: [String: Any],
        publishLiveState: Bool,
        onStreamDelta: (@Sendable (String) -> Void)?
    ) async throws -> RoundResult {
        let model = respJSON["model"] as? String
        let totalTokens = ((respJSON["usage"] as? [String: Any])?["total_tokens"] as? Int) ?? 0
        guard let choices = respJSON["choices"] as? [[String: Any]],
              let first = choices.first,
              let assistantMsg = first["message"] as? [String: Any] else {
            throw ClientError.badResponse("响应缺少 choices[0].message")
        }
        let rawContent = (assistantMsg["content"] as? String) ?? ""
        if !rawContent.isEmpty {
            onStreamDelta?(rawContent)
            if publishLiveState {
                await MainActor.run { liveState.appendContent(rawContent) }
            }
        }
        return RoundResult(assistantMessage: assistantMsg, model: model, totalTokens: totalTokens)
    }

    private static func postStream(
        url: URL,
        apiKey: String,
        body: [String: Any],
        publishLiveState: Bool,
        onStreamDelta: (@Sendable (String) -> Void)?
    ) async throws -> RoundResult {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream, application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        let httpResp = resp as? HTTPURLResponse
        let status = httpResp?.statusCode ?? 0

        if status == 400 {
            throw StreamFallbackError.retryNonStreaming
        }
        guard (200...299).contains(status) else {
            var errData = Data()
            for try await b in bytes {
                if errData.count >= 64 * 1024 { break }
                errData.append(b)
            }
            throw makeHTTPError(status: status, data: errData)
        }

        let contentType = (httpResp?.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if contentType.contains("application/json") && !contentType.contains("text/event-stream") {
            var rawData = Data()
            for try await b in bytes {
                try Task.checkCancellation()
                rawData.append(b)
            }
            guard let json = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
                throw ClientError.badResponse("响应非合法 JSON")
            }
            return try await parseNonStreamingResponse(json, publishLiveState: publishLiveState, onStreamDelta: onStreamDelta)
        }

        var model: String? = nil
        var totalTokens = 0
        var accumContent = ""
        var accumReasoning = ""
        var toolAccum: [Int: ToolCallAccumulator] = [:]
        var sawSSEField = false
        var rawFallbackLines: [String] = []
        var receivedChoice = false

        for try await rawLine in bytes.lines {
            try Task.checkCancellation()
            let trimmed = rawLine.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            if trimmed.hasPrefix(":") {
                sawSSEField = true
                continue
            }
            if trimmed.hasPrefix("event:") || trimmed.hasPrefix("id:") || trimmed.hasPrefix("retry:") {
                sawSSEField = true
                continue
            }
            guard trimmed.hasPrefix("data:") else {
                if !sawSSEField {
                    rawFallbackLines.append(trimmed)
                }
                continue
            }

            sawSSEField = true
            let payload = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let payloadData = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
                continue
            }

            if let m = json["model"] as? String, !m.isEmpty { model = m }
            if let usage = json["usage"] as? [String: Any], let tt = usage["total_tokens"] as? Int {
                totalTokens = tt
            }

            guard let choices = json["choices"] as? [[String: Any]],
                  let first = choices.first else {
                continue
            }
            receivedChoice = true

            // 兼容某些网关在 SSE 流中直接回传 choices[0].message
            if let msg = first["message"] as? [String: Any], first["delta"] == nil {
                if let c = msg["content"] as? String, !c.isEmpty {
                    accumContent += c
                    onStreamDelta?(c)
                    if publishLiveState {
                        await MainActor.run { liveState.appendContent(c) }
                    }
                }
                if let r = msg["reasoning_content"] as? String, !r.isEmpty {
                    accumReasoning += r
                    if publishLiveState {
                        await MainActor.run { liveState.appendReasoning(r) }
                    }
                }
                if let tcs = msg["tool_calls"] as? [[String: Any]] {
                    for (offset, tc) in tcs.enumerated() {
                        let idx = (tc["index"] as? Int) ?? offset
                        var cur = toolAccum[idx] ?? ToolCallAccumulator()
                        if let id = tc["id"] as? String, !id.isEmpty { cur.id = id }
                        if let t = tc["type"] as? String, !t.isEmpty { cur.type = t }
                        if let fn = tc["function"] as? [String: Any] {
                            if let n = fn["name"] as? String, !n.isEmpty { cur.name = n }
                            if let a = fn["arguments"] as? String { cur.arguments += a }
                        }
                        toolAccum[idx] = cur
                    }
                }
                continue
            }

            guard let delta = first["delta"] as? [String: Any] else { continue }
            if let contentChunk = delta["content"] as? String, !contentChunk.isEmpty {
                accumContent += contentChunk
                onStreamDelta?(contentChunk)
                if publishLiveState {
                    await MainActor.run { liveState.appendContent(contentChunk) }
                }
            }
            if let reasoningChunk = delta["reasoning_content"] as? String, !reasoningChunk.isEmpty {
                accumReasoning += reasoningChunk
                if publishLiveState {
                    await MainActor.run { liveState.appendReasoning(reasoningChunk) }
                }
            }
            if let tcDeltas = delta["tool_calls"] as? [[String: Any]] {
                for (offset, tc) in tcDeltas.enumerated() {
                    let idx = (tc["index"] as? Int) ?? offset
                    var cur = toolAccum[idx] ?? ToolCallAccumulator()
                    if let id = tc["id"] as? String, !id.isEmpty { cur.id = id }
                    if let t = tc["type"] as? String, !t.isEmpty { cur.type = t }
                    if let fn = tc["function"] as? [String: Any] {
                        if let nameFrag = fn["name"] as? String, !nameFrag.isEmpty {
                            cur.name += nameFrag
                        }
                        if let argsFrag = fn["arguments"] as? String {
                            cur.arguments += argsFrag
                        }
                    }
                    toolAccum[idx] = cur
                }
            }
        }

        // 若服务端未返回 SSE（且未带 application/json 头），尝试按完整 JSON 解析兜底
        if !sawSSEField && !rawFallbackLines.isEmpty {
            let joined = rawFallbackLines.joined(separator: "\n")
            guard let data = joined.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ClientError.badResponse("响应非合法 SSE 或 JSON")
            }
            return try await parseNonStreamingResponse(json, publishLiveState: publishLiveState, onStreamDelta: onStreamDelta)
        }

        guard receivedChoice || !accumContent.isEmpty || !accumReasoning.isEmpty || !toolAccum.isEmpty else {
            throw ClientError.badResponse("SSE 流未返回有效内容")
        }

        var assistantMsg: [String: Any] = [
            "role": "assistant",
            "content": accumContent,
        ]
        if !accumReasoning.isEmpty {
            assistantMsg["reasoning_content"] = accumReasoning
        }
        if !toolAccum.isEmpty {
            let assembled: [[String: Any]] = toolAccum.keys.sorted().compactMap { idx in
                guard let acc = toolAccum[idx] else { return nil }
                var entry: [String: Any] = [
                    "type": acc.type.isEmpty ? "function" : acc.type,
                    "function": [
                        "name": acc.name,
                        "arguments": acc.arguments.isEmpty ? "{}" : acc.arguments,
                    ],
                ]
                if !acc.id.isEmpty {
                    entry["id"] = acc.id
                }
                return entry
            }
            if !assembled.isEmpty {
                assistantMsg["tool_calls"] = assembled
            }
        }

        return RoundResult(assistantMessage: assistantMsg, model: model, totalTokens: totalTokens)
    }

    private static func makeHTTPError(status: Int, data: Data) -> ClientError {
        let errObj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        let innerErr = errObj?["error"] as? [String: Any]
        let msg = (innerErr?["message"] as? String)
            ?? (errObj?["message"] as? String)
            ?? String(decoding: data.prefix(400), as: UTF8.self)
        return ClientError.httpError(status, msg)
    }

    private static func postJSON(url: URL, apiKey: String, body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw makeHTTPError(status: status, data: data)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClientError.badResponse("响应非合法 JSON")
        }
        return json
    }
}
#endif
