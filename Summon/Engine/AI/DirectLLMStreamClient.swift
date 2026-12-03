import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public struct DirectChatTurn: Equatable, Sendable {
    public let role: String // "user" | "assistant"
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

/// Zero-dependency HTTPS SSE / NDJSON streaming client for BYOK APIs (Anthropic, OpenAI/OpenRouter, Gemini),
/// localhost Ollama, and macOS 26+ On-Device Apple Intelligence (`FoundationModels`).
/// Works identically in BOTH Mac App Store (`Summon`) and `SummonDirect`!
public enum DirectLLMStreamClient {

    public final class TaskStreamHandle: ActiveAITaskHandle, @unchecked Sendable {
        private let task: Task<Void, Never>
        public init(task: Task<Void, Never>) {
            self.task = task
        }
        public func sendApprovalResponse(requestId: String, allow: Bool, rawInputJSON: String?) async {}
        public func cancel() async {
            task.cancel()
        }
        public func terminateImmediately() {
            task.cancel()
        }
    }

    public static func startStream(
        providerId: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        apiKey: String?,
        ollamaBaseURL: String,
        customOpenAIBaseURL: String,
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) -> ActiveAITaskHandle {
        let task = Task {
            do {
                if providerId == "apple:foundation" {
                    try await streamAppleFoundation(
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                    return
                }

                if providerId == "ollama:local" {
                    try await streamOllama(
                        baseURL: ollamaBaseURL,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                    return
                }

                guard let key = apiKey, !key.isEmpty else {
                    let friendlyName = BYOKProviderKind(rawValue: providerId)?.displayName ?? providerId
                    onEvent(.turnFailed(errorMessage: "Missing API key for \(friendlyName). Configure it in Settings → AI & Agents."))
                    return
                }

                switch providerId {
                case "byok:anthropic":
                    try await streamAnthropic(
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                case "byok:openai":
                    try await streamOpenAICompatible(
                        endpointURL: "https://api.openai.com/v1/chat/completions",
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                case "byok:openrouter":
                    let base = customOpenAIBaseURL.hasSuffix("/") ? String(customOpenAIBaseURL.dropLast()) : customOpenAIBaseURL
                    try await streamOpenAICompatible(
                        endpointURL: "\(base)/chat/completions",
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                case "byok:gemini":
                    try await streamGemini(
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        onEvent: onEvent
                    )
                default:
                    onEvent(.turnFailed(errorMessage: "Unsupported provider: \(providerId)"))
                }
            } catch is CancellationError {
                // Silent cancellation
            } catch {
                onEvent(.turnFailed(errorMessage: error.localizedDescription))
            }
        }
        return TaskStreamHandle(task: task)
    }

    // MARK: - Pure Testable SSE / NDJSON Line Parsers

    public static func parseAnthropicSSEData(_ jsonLine: String) -> [AIStreamEvent] {
        guard let data = jsonLine.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let type = obj["type"] as? String ?? ""
        if type == "content_block_delta", let delta = obj["delta"] as? [String: Any] {
            if let text = delta["text"] as? String { return [.assistantTextDelta(text)] }
            if let thinking = delta["thinking"] as? String { return [.thinkingDelta(thinking)] }
        }
        if type == "error", let err = obj["error"] as? [String: Any], let msg = err["message"] as? String {
            return [.turnFailed(errorMessage: msg)]
        }
        return []
    }

    public static func parseOpenAISSEData(_ jsonLine: String) -> [AIStreamEvent] {
        let trimmed = jsonLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "[DONE]" { return [] }
        guard let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String {
            return [.turnFailed(errorMessage: msg)]
        }
        if let choices = obj["choices"] as? [[String: Any]],
           let first = choices.first,
           let delta = first["delta"] as? [String: Any] {
            var events: [AIStreamEvent] = []
            if let reasoning = delta["reasoning_content"] as? String, !reasoning.isEmpty {
                events.append(.thinkingDelta(reasoning))
            }
            if let content = delta["content"] as? String, !content.isEmpty {
                events.append(.assistantTextDelta(content))
            }
            return events
        }
        return []
    }

    public static func parseGeminiSSEData(_ jsonLine: String) -> [AIStreamEvent] {
        guard let data = jsonLine.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if let errObj = obj["error"] as? [String: Any],
           let message = errObj["message"] as? String {
            return [.turnFailed(errorMessage: message)]
        }
        if let candidates = obj["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            var events: [AIStreamEvent] = []
            for part in parts {
                if let text = part["text"] as? String, !text.isEmpty {
                    events.append(.assistantTextDelta(text))
                }
            }
            return events
        }
        return []
    }

    public static func parseOllamaNDJSONLine(_ jsonLine: String) -> (events: [AIStreamEvent], done: Bool) {
        guard let data = jsonLine.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ([], false)
        }
        let done = (obj["done"] as? Bool) ?? false
        if let err = obj["error"] as? String {
            return ([.turnFailed(errorMessage: err)], true)
        }
        if let msg = obj["message"] as? [String: Any],
           let content = msg["content"] as? String, !content.isEmpty {
            return ([.assistantTextDelta(content)], done)
        }
        return ([], done)
    }

    // MARK: - Provider Streaming Implementations

    private static func streamAppleFoundation(
        systemInstructions: String,
        history: [DirectChatTurn],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let instructions = systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
            let session = instructions.isEmpty
                ? LanguageModelSession()
                : LanguageModelSession(instructions: instructions)
            let combinedPrompt = history.map { "\($0.role == "assistant" ? "Assistant" : "User"): \($0.content)" }.joined(separator: "\n\n")
            var emitted = ""
            for try await partial in session.streamResponse(to: combinedPrompt) {
                try Task.checkCancellation()
                let content = partial.content
                if content.hasPrefix(emitted) {
                    let delta = String(content.dropFirst(emitted.count))
                    if !delta.isEmpty {
                        onEvent(.assistantTextDelta(delta))
                    }
                    emitted = content
                }
            }
            onEvent(.turnCompleted(finalMarkdown: emitted))
            return
        }
        #endif
        onEvent(.turnFailed(errorMessage: "Apple Intelligence requires macOS 26+ on Apple Silicon."))
    }

    private static func streamAnthropic(
        apiKey: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")

        var body: [String: Any] = [
            "model": modelId,
            "max_tokens": 4096,
            "stream": true,
            "messages": history.map { ["role": $0.role, "content": $0.content] }
        ]
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["system"] = systemInstructions
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        try await validateHTTP(bytes: bytes, response: response)
        var accumulated = ""
        var failed = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            for ev in parseAnthropicSSEData(payload) {
                if case .assistantTextDelta(let d) = ev { accumulated += d }
                if case .turnFailed = ev { failed = true }
                onEvent(ev)
            }
            if failed { return }
        }
        onEvent(.turnCompleted(finalMarkdown: accumulated))
    }

    private static func streamOpenAICompatible(
        endpointURL: String,
        apiKey: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        guard let url = URL(string: endpointURL), let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else {
            onEvent(.turnFailed(errorMessage: "Invalid OpenAI-compatible endpoint URL: \(endpointURL)"))
            return
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
        guard scheme == "https" || (scheme == "http" && isLoopback) else {
            onEvent(.turnFailed(errorMessage: "Custom API endpoints must use https:// (http:// is allowed only for localhost)."))
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var messages: [[String: String]] = []
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(["role": "system", "content": systemInstructions])
        }
        messages.append(contentsOf: history.map { ["role": $0.role, "content": $0.content] })

        let body: [String: Any] = [
            "model": modelId,
            "stream": true,
            "messages": messages
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        try await validateHTTP(bytes: bytes, response: response)
        var accumulated = ""
        var failed = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            for ev in parseOpenAISSEData(payload) {
                if case .assistantTextDelta(let d) = ev { accumulated += d }
                if case .turnFailed = ev { failed = true }
                onEvent(ev)
            }
            if failed { return }
        }
        onEvent(.turnCompleted(finalMarkdown: accumulated))
    }

    private static func streamGemini(
        apiKey: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        let trimmedModel = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedSegment = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
        guard !trimmedModel.isEmpty,
              !trimmedModel.contains(".."),
              let encodedModel = trimmedModel.addingPercentEncoding(withAllowedCharacters: allowedSegment),
              let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):streamGenerateContent?alt=sse") else {
            onEvent(.turnFailed(errorMessage: "Invalid Gemini model identifier: \(modelId)"))
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "contents": history.map { turn in
                [
                    "role": turn.role == "assistant" ? "model" : "user",
                    "parts": [["text": turn.content]]
                ]
            }
        ]
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemInstructions]]]
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        try await validateHTTP(bytes: bytes, response: response)
        var accumulated = ""
        var failed = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            for ev in parseGeminiSSEData(payload) {
                if case .assistantTextDelta(let d) = ev { accumulated += d }
                if case .turnFailed = ev { failed = true }
                onEvent(ev)
            }
            if failed { return }
        }
        onEvent(.turnCompleted(finalMarkdown: accumulated))
    }

    private static func streamOllama(
        baseURL: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        guard let url = URL(string: "\(baseURL)/api/chat") else {
            onEvent(.turnFailed(errorMessage: "Invalid Ollama base URL: \(baseURL)"))
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var messages: [[String: String]] = []
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(["role": "system", "content": systemInstructions])
        }
        messages.append(contentsOf: history.map { ["role": $0.role, "content": $0.content] })

        let body: [String: Any] = [
            "model": modelId,
            "stream": true,
            "messages": messages
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        try await validateHTTP(bytes: bytes, response: response)
        var accumulated = ""
        var failed = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let (events, done) = parseOllamaNDJSONLine(line)
            for ev in events {
                if case .assistantTextDelta(let d) = ev { accumulated += d }
                if case .turnFailed = ev { failed = true }
                onEvent(ev)
            }
            if failed { return }
            if done { break }
        }
        onEvent(.turnCompleted(finalMarkdown: accumulated))
    }

    private static func validateHTTP(bytes: URLSession.AsyncBytes, response: URLResponse) async throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            var snippet = Data()
            do {
                for try await b in bytes {
                    snippet.append(b)
                    if snippet.count >= 4096 { break }
                }
            } catch {
                // Best effort reading error body
            }
            let detail = extractProviderErrorDetail(from: snippet)
            let message = detail.isEmpty
                ? "Provider returned HTTP \(http.statusCode). Verify your API key and model name."
                : "Provider returned HTTP \(http.statusCode): \(detail)"
            throw NSError(
                domain: "DirectLLMStreamClient",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }
    }

    private static func extractProviderErrorDetail(from data: Data) -> String {
        guard !data.isEmpty else { return "" }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let errObj = obj["error"] as? [String: Any], let msg = errObj["message"] as? String {
                return msg
            }
            if let errStr = obj["error"] as? String {
                return errStr
            }
            if let msg = obj["message"] as? String {
                return msg
            }
        }
        return String(decoding: data.prefix(240), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
