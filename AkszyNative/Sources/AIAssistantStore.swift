#if os(macOS)
import Foundation
import SwiftUI

/// macOS AI 助手持久化会话管理（切换侧栏不丢记录，自动落盘 0600 文件）
@MainActor
final class AIAssistantStore: ObservableObject {
    struct ChatBubble: Identifiable, Codable, Equatable {
        let id: UUID
        let isUser: Bool
        let text: String
        let toolCalls: [String]
        let meta: String
        let isError: Bool
        let createdAt: Date

        init(
            id: UUID = UUID(),
            isUser: Bool,
            text: String,
            toolCalls: [String] = [],
            meta: String = "",
            isError: Bool = false,
            createdAt: Date = Date()
        ) {
            self.id = id
            self.isUser = isUser
            self.text = text
            self.toolCalls = toolCalls
            self.meta = meta
            self.isError = isError
            self.createdAt = createdAt
        }
    }

    struct Session: Identifiable, Codable, Equatable {
        let id: UUID
        var title: String
        var createdAt: Date
        var updatedAt: Date
        var messages: [ChatBubble]

        init(
            id: UUID = UUID(),
            title: String = "新对话",
            createdAt: Date = Date(),
            updatedAt: Date = Date(),
            messages: [ChatBubble] = []
        ) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.messages = messages
        }
    }

    private static var storeURL: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSup.appendingPathComponent("AkszyJW/ai_sessions.json")
    }

    @Published var sessions: [Session] = []
    @Published var activeSessionId: UUID? = nil
    @Published var isSending = false
    @Published var hasAPIKey = false

    private var activeTask: Task<Void, Never>? = nil

    var activeSession: Session? {
        guard let id = activeSessionId else { return nil }
        return sessions.first { $0.id == id }
    }

    var currentMessages: [ChatBubble] {
        activeSession?.messages ?? []
    }

    init() {
        loadFromDisk()
        refreshAPIKeyState()
        if activeSessionId == nil {
            activeSessionId = sessions.first?.id
        }
    }

    func refreshAPIKeyState() {
        hasAPIKey = !AIAssistantClient.loadAPIKey().isEmpty
    }

    func createNewSession() {
        cancelSending()
        // 若当前会话已经是空的，直接复用
        if let cur = activeSession, cur.messages.isEmpty { return }
        let s = Session()
        sessions.insert(s, at: 0)
        activeSessionId = s.id
        saveToDisk()
    }

    func selectSession(_ id: UUID) {
        guard activeSessionId != id else { return }
        cancelSending()
        activeSessionId = id
    }

    func deleteSession(_ id: UUID) {
        if activeSessionId == id { cancelSending() }
        sessions.removeAll { $0.id == id }
        if activeSessionId == id {
            activeSessionId = sessions.first?.id
        }
        saveToDisk()
    }

    func clearCurrentSession() {
        cancelSending()
        guard let id = activeSessionId,
              let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[idx].messages.removeAll()
        sessions[idx].title = "新对话"
        sessions[idx].updatedAt = Date()
        saveToDisk()
    }

    func cancelSending() {
        activeTask?.cancel()
        activeTask = nil
        isSending = false
    }

    func send(_ rawPrompt: String) {
        let prompt = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isSending else { return }

        if activeSessionId == nil || !sessions.contains(where: { $0.id == activeSessionId }) {
            let s = Session()
            sessions.insert(s, at: 0)
            activeSessionId = s.id
        }
        guard let targetId = activeSessionId,
              let sIdx = sessions.firstIndex(where: { $0.id == targetId }) else { return }

        let priorHistory: [[String: Any]] = sessions[sIdx].messages.suffix(10).compactMap { b in
            if b.isError { return nil }
            return ["role": b.isUser ? "user" : "assistant", "content": b.text]
        }

        if sessions[sIdx].messages.isEmpty || sessions[sIdx].title == "新对话" {
            let singleLine = prompt.replacingOccurrences(of: "\n", with: " ")
            sessions[sIdx].title = singleLine.count > 18 ? String(singleLine.prefix(18)) + "…" : singleLine
        }

        sessions[sIdx].messages.append(ChatBubble(isUser: true, text: prompt))
        sessions[sIdx].updatedAt = Date()
        // 把活跃会话置顶
        let moved = sessions.remove(at: sIdx)
        sessions.insert(moved, at: 0)
        saveToDisk()

        isSending = true
        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let resp = try await AIAssistantClient.ask(prompt: prompt, history: priorHistory)
                guard !Task.isCancelled else { return }
                let meta = resp.totalTokens > 0
                    ? "\(resp.model) · \(resp.totalTokens) tokens"
                    : resp.model
                self.appendMessage(
                    ChatBubble(
                        isUser: false,
                        text: resp.content,
                        toolCalls: resp.toolCallsUsed,
                        meta: meta,
                        isError: false
                    ),
                    to: targetId
                )
            } catch {
                guard !Task.isCancelled else { return }
                self.appendMessage(
                    ChatBubble(
                        isUser: false,
                        text: error.localizedDescription,
                        meta: "DeepSeek API",
                        isError: true
                    ),
                    to: targetId
                )
            }
            self.isSending = false
            self.activeTask = nil
        }
    }

    private func appendMessage(_ bubble: ChatBubble, to sessionId: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        sessions[idx].messages.append(bubble)
        sessions[idx].updatedAt = Date()
        saveToDisk()
    }

    private func loadFromDisk() {
        let url = Self.storeURL
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Session].self, from: data) else {
            return
        }
        sessions = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func saveToDisk() {
        let trimmed = Array(sessions.prefix(40))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        let url = Self.storeURL
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? data.write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
#endif
