#if os(macOS)
import Foundation

/// 可接入 DeepSeek（及任意 OpenAI-compatible 网关）的客户端接口。
/// 默认地址 `https://api.deepseek.com`、默认模型 `deepseek-chat`，API Key 安全保存于 macOS Keychain。
/// 支持 Function Calling 自动复用 `MCPServer` 提供的全部只读工具（教务 / OA / 学工 / 钉钉 dws）。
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
        } else if trimmed.hasSuffix("/v1") {
            full = "\(trimmed)/chat/completions"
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
            config: config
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
        config: Config? = nil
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

        for _ in 0...max(0, maxToolRounds) {
            var body: [String: Any] = [
                "model": cfg.model,
                "messages": messages,
                "stream": false,
            ]
            if !tools.isEmpty {
                body["tools"] = tools
                body["tool_choice"] = "auto"
            }

            let respJSON = try await postJSON(url: endpoint, apiKey: cfg.apiKey, body: body)
            if let m = respJSON["model"] as? String, !m.isEmpty { finalModel = m }
            if let usage = respJSON["usage"] as? [String: Any], let tt = usage["total_tokens"] as? Int {
                totalTokens += tt
            }

            guard let choices = respJSON["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let assistantMsg = first["message"] as? [String: Any] else {
                throw ClientError.badResponse("响应缺少 choices[0].message")
            }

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
                    let toolResult = await MCPServer.executeToolJSON(name: fnName, args: argsObj)
                    // 控制单次工具返回值长度，避免意外撑爆 token
                    let trimmedResult = toolResult.count > 16000
                        ? String(toolResult.prefix(16000)) + "\n...(内容过长已截断)"
                        : toolResult
                    messages.append([
                        "role": "tool",
                        "tool_call_id": callId,
                        "content": trimmedResult,
                    ])
                }
                continue
            }

            let content = (assistantMsg["content"] as? String) ?? ""
            return Response(
                content: content,
                model: finalModel,
                toolCallsUsed: toolCallsUsed,
                totalTokens: totalTokens
            )
        }

        throw ClientError.badResponse("工具调用轮次超过上限（\(maxToolRounds)）")
    }

    /// 命令行模式：`AkszyJW --ai "你的问题"`
    static func runCLIBlocking(prompt: String) -> Never {
        Task.detached(priority: .userInitiated) {
            do {
                let res = try await ask(prompt: prompt)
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
            let errObj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
            let innerErr = errObj?["error"] as? [String: Any]
            let msg = (innerErr?["message"] as? String)
                ?? (errObj?["message"] as? String)
                ?? String(decoding: data.prefix(400), as: UTF8.self)
            throw ClientError.httpError(status, msg)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClientError.badResponse("响应非合法 JSON")
        }
        return json
    }
}
#endif
