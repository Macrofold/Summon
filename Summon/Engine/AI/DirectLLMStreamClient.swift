import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public struct DirectChatTurn: Equatable, Sendable {
    public let role: String // "user" | "assistant"
    public let content: String
    public let attachedFilePaths: [String]

    public init(role: String, content: String, attachedFilePaths: [String] = []) {
        self.role = role
        self.content = content
        self.attachedFilePaths = attachedFilePaths
    }
}

public struct PreparedDirectTurnPayloads: Sendable {
    public let text: String
    public let images: [(mimeType: String, base64: String)]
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
        reasoningEffort: AIReasoningEffort = .default,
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
                        reasoningEffort: reasoningEffort,
                        onEvent: onEvent
                    )
                case "byok:openai":
                    try await streamOpenAICompatible(
                        endpointURL: "https://api.openai.com/v1/chat/completions",
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        reasoningEffort: reasoningEffort,
                        onEvent: onEvent
                    )
                case "byok:grok":
                    try await streamOpenAICompatible(
                        endpointURL: "https://api.x.ai/v1/chat/completions",
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        reasoningEffort: reasoningEffort,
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
                        reasoningEffort: reasoningEffort,
                        onEvent: onEvent
                    )
                case "byok:gemini":
                    try await streamGemini(
                        apiKey: key,
                        modelId: modelId,
                        systemInstructions: systemInstructions,
                        history: history,
                        reasoningEffort: reasoningEffort,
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
        if type == "message_start",
           let msg = obj["message"] as? [String: Any],
           let usage = msg["usage"] as? [String: Any] {
            let input = (usage["input_tokens"] as? Int) ?? 0
            let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0
            let cacheCreate = (usage["cache_creation_input_tokens"] as? Int) ?? 0
            let output = (usage["output_tokens"] as? Int) ?? 0
            if input + cacheRead + cacheCreate + output > 0 {
                return [.usageUpdated(AIContextUsage(inputTokens: input + cacheCreate, cachedInputTokens: cacheRead, outputTokens: output))]
            }
        }
        if type == "message_delta",
           let usage = obj["usage"] as? [String: Any],
           let output = usage["output_tokens"] as? Int, output > 0 {
            return [.usageUpdated(AIContextUsage(inputTokens: 0, cachedInputTokens: 0, outputTokens: output))]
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
        var events: [AIStreamEvent] = []
        if let choices = obj["choices"] as? [[String: Any]],
           let first = choices.first,
           let delta = first["delta"] as? [String: Any] {
            if let reasoning = delta["reasoning_content"] as? String, !reasoning.isEmpty {
                events.append(.thinkingDelta(reasoning))
            }
            if let content = delta["content"] as? String, !content.isEmpty {
                events.append(.assistantTextDelta(content))
            }
        }
        if let usage = obj["usage"] as? [String: Any] {
            let promptTokens = (usage["prompt_tokens"] as? Int) ?? 0
            let completionTokens = (usage["completion_tokens"] as? Int) ?? 0
            let cached = ((usage["prompt_tokens_details"] as? [String: Any])?["cached_tokens"] as? Int) ?? 0
            if promptTokens + completionTokens > 0 {
                events.append(.usageUpdated(AIContextUsage(
                    inputTokens: max(0, promptTokens - cached),
                    cachedInputTokens: cached,
                    outputTokens: completionTokens
                )))
            }
        }
        return events
    }

    public static func parseGeminiSSEData(_ jsonLine: String) -> [AIStreamEvent] {
        guard let data = jsonLine.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if let errObj = obj["error"] as? [String: Any],
           let message = errObj["message"] as? String {
            return [.turnFailed(errorMessage: message)]
        }
        var events: [AIStreamEvent] = []
        if let candidates = obj["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            for part in parts {
                if let text = part["text"] as? String, !text.isEmpty {
                    if (part["thought"] as? Bool) == true {
                        events.append(.thinkingDelta(text))
                    } else {
                        events.append(.assistantTextDelta(text))
                    }
                }
            }
        }
        if let usage = obj["usageMetadata"] as? [String: Any] {
            let prompt = (usage["promptTokenCount"] as? Int) ?? 0
            let cached = (usage["cachedContentTokenCount"] as? Int) ?? 0
            let output = (usage["candidatesTokenCount"] as? Int) ?? 0
            if prompt + output > 0 {
                events.append(.usageUpdated(AIContextUsage(
                    inputTokens: max(0, prompt - cached),
                    cachedInputTokens: cached,
                    outputTokens: output
                )))
            }
        }
        return events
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
        var events: [AIStreamEvent] = []
        if let msg = obj["message"] as? [String: Any],
           let content = msg["content"] as? String, !content.isEmpty {
            events.append(.assistantTextDelta(content))
        }
        if done {
            let prompt = (obj["prompt_eval_count"] as? Int) ?? 0
            let output = (obj["eval_count"] as? Int) ?? 0
            if prompt + output > 0 {
                events.append(.usageUpdated(AIContextUsage(inputTokens: prompt, cachedInputTokens: 0, outputTokens: output)))
            }
        }
        return (events, done)
    }

    // MARK: - Provider Streaming Implementations

    private static func prepareHistoryPayloads(_ history: [DirectChatTurn]) async -> [PreparedDirectTurnPayloads] {
        guard history.contains(where: { !$0.attachedFilePaths.isEmpty }) else {
            return history.map { PreparedDirectTurnPayloads(text: $0.content, images: []) }
        }
        return await Task.detached(priority: .userInitiated) {
            history.map(prepareTurnPayloads(for:))
        }.value
    }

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
            let preparedHistory = await prepareHistoryPayloads(history)
            let combinedPrompt = zip(history, preparedHistory).map { turn, prepared in
                "\(turn.role == "assistant" ? "Assistant" : "User"): \(prepared.text)"
            }.joined(separator: "\n\n")
            var emitted = ""
            var latestContent = ""
            for try await partial in session.streamResponse(to: combinedPrompt) {
                try Task.checkCancellation()
                let content = partial.content
                latestContent = content
                if content.hasPrefix(emitted) {
                    let delta = String(content.dropFirst(emitted.count))
                    if !delta.isEmpty {
                        onEvent(.assistantTextDelta(delta))
                    }
                    emitted = content
                } else if content.count > emitted.count {
                    // Partial snapshot revised earlier text: emit remaining suffix cleanly and deliver exact `latestContent` on completion.
                    let delta = String(content.dropFirst(emitted.count))
                    if !delta.isEmpty {
                        onEvent(.assistantTextDelta(delta))
                    }
                    emitted = content
                }
            }
            onEvent(.turnCompleted(finalMarkdown: latestContent.isEmpty ? emitted : latestContent))
            return
        }
        #endif
        onEvent(.turnFailed(errorMessage: "Apple Intelligence requires macOS 26+ on Apple Silicon."))
    }

    /// Prepares multimodal images (base64, <= 10 MB, up to 4 per turn) and bounded UTF-8 text attachments (<= 64 KB each)
    /// for Direct HTTPS APIs and Ollama. Exposed `public` for deterministic unit testing.
    public static func prepareTurnPayloads(for turn: DirectChatTurn) -> PreparedDirectTurnPayloads {
        guard !turn.attachedFilePaths.isEmpty else {
            return PreparedDirectTurnPayloads(text: turn.content, images: [])
        }
        let imageMimes: [String: String] = [
            "png": "image/png",
            "jpg": "image/jpeg",
            "jpeg": "image/jpeg",
            "gif": "image/gif",
            "webp": "image/webp"
        ]
        let textExts: Set<String> = [
            "txt", "md", "markdown", "json", "yaml", "yml", "toml", "xml", "csv", "tsv", "log",
            "swift", "ts", "tsx", "js", "jsx", "py", "rb", "rs", "go", "java", "kt", "c", "h", "cpp",
            "cs", "sh", "zsh", "bash", "sql", "html", "css", "scss"
        ]
        var images: [(mimeType: String, base64: String)] = []
        var inlinedTextBlocks: [String] = []
        let maxImageBytes = 10 * 1024 * 1024
        let maxTextBytes = 64 * 1024

        for rawPath in turn.attachedFilePaths {
            let path = (rawPath as NSString).expandingTildeInPath
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                  let fileSize = attrs[.size] as? Int,
                  fileSize > 0 else { continue }
            let url = URL(fileURLWithPath: path)
            let ext = url.pathExtension.lowercased()
            if let mime = imageMimes[ext], images.count < 4, fileSize <= maxImageBytes,
               let data = try? Data(contentsOf: url) {
                images.append((mimeType: mime, base64: data.base64EncodedString()))
            } else if textExts.contains(ext), fileSize <= maxTextBytes,
                      let data = try? Data(contentsOf: url),
                      let text = String(data: data, encoding: .utf8) {
                let name = url.lastPathComponent
                inlinedTextBlocks.append("Attached file `\(name)`:\n```\(ext)\n\(text)\n```")
            }
        }

        let finalText = inlinedTextBlocks.isEmpty
            ? turn.content
            : (turn.content.isEmpty ? inlinedTextBlocks.joined(separator: "\n\n") : "\(turn.content)\n\n\(inlinedTextBlocks.joined(separator: "\n\n"))")
        return PreparedDirectTurnPayloads(text: finalText, images: images)
    }

    public static func supportsAnthropicThinking(modelId: String) -> Bool {
        let low = modelId.lowercased()
        // Claude Haiku 3 and 3.5 do not support extended thinking budgets.
        return !(low.contains("haiku-3") || low.contains("3-haiku") || low.contains("3-5-haiku") || low.contains("3.5-haiku"))
    }

    public static func anthropicThinkingBudget(for effort: AIReasoningEffort, modelId: String) -> Int? {
        guard effort != .default, supportsAnthropicThinking(modelId: modelId) else { return nil }
        switch effort {
        case .default: return nil
        case .low: return 2_048
        case .medium: return 8_192
        case .high: return 16_384
        case .max: return 32_768
        }
    }

    public static func geminiThinkingBudget(for effort: AIReasoningEffort, modelId: String) -> Int? {
        guard effort != .default else { return nil }
        let low = modelId.lowercased()
        guard low.contains("2.5") || low.contains("3") || low.contains("thinking") else { return nil }
        switch effort {
        case .default: return nil
        case .low: return 1_024
        case .medium: return 8_192
        case .high: return 16_384
        case .max: return 24_576
        }
    }

    public static func supportsOpenAIReasoningEffort(modelId: String) -> Bool {
        let low = modelId.lowercased()
        let base = low.split(separator: "/").last.map(String.init) ?? low
        return base.hasPrefix("o3") || base.hasPrefix("o4") || base.contains("gpt-5") || base.contains("grok-3-mini")
    }

    public static func resolvedOpenAIReasoningEffort(for effort: AIReasoningEffort, modelId: String) -> String? {
        guard effort != .default, supportsOpenAIReasoningEffort(modelId: modelId) else { return nil }
        if modelId.lowercased().contains("grok-3-mini") {
            return effort == .low ? "low" : "high"
        }
        return effort == .max ? "high" : effort.rawValue
    }

    private static func streamAnthropic(
        apiKey: String,
        modelId: String,
        systemInstructions: String,
        history: [DirectChatTurn],
        reasoningEffort: AIReasoningEffort = .default,
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void
    ) async throws {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 300
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")

        let preparedHistory = await prepareHistoryPayloads(history)
        let messagesPayload: [[String: Any]] = zip(history, preparedHistory).map { turn, prepared in
            if prepared.images.isEmpty {
                return ["role": turn.role, "content": prepared.text]
            }
            var blocks: [[String: Any]] = prepared.images.map { img in
                [
                    "type": "image",
                    "source": [
                        "type": "base64",
                        "media_type": img.mimeType,
                        "data": img.base64
                    ]
                ]
            }
            if !prepared.text.isEmpty {
                blocks.append(["type": "text", "text": prepared.text])
            }
            return ["role": turn.role, "content": blocks]
        }

        var maxTokens = 8192
        var body: [String: Any] = [
            "model": modelId,
            "stream": true,
            "messages": messagesPayload
        ]
        if let budget = anthropicThinkingBudget(for: reasoningEffort, modelId: modelId) {
            maxTokens = max(maxTokens, budget + 4096)
            body["thinking"] = ["type": "enabled", "budget_tokens": budget]
        }
        body["max_tokens"] = maxTokens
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
        reasoningEffort: AIReasoningEffort = .default,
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

        var messages: [[String: Any]] = []
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(["role": "system", "content": systemInstructions])
        }
        let preparedHistory = await prepareHistoryPayloads(history)
        for (turn, prepared) in zip(history, preparedHistory) {
            if prepared.images.isEmpty {
                messages.append(["role": turn.role, "content": prepared.text])
            } else {
                var parts: [[String: Any]] = []
                if !prepared.text.isEmpty {
                    parts.append(["type": "text", "text": prepared.text])
                }
                for img in prepared.images {
                    parts.append([
                        "type": "image_url",
                        "image_url": ["url": "data:\(img.mimeType);base64,\(img.base64)"]
                    ])
                }
                messages.append(["role": turn.role, "content": parts])
            }
        }

        var body: [String: Any] = [
            "model": modelId,
            "stream": true,
            "messages": messages
        ]
        if host.contains("openai.com") || host.contains("openrouter.ai") || host.contains("x.ai") {
            body["stream_options"] = ["include_usage": true]
        }
        if let resolvedEffort = resolvedOpenAIReasoningEffort(for: reasoningEffort, modelId: modelId) {
            body["reasoning_effort"] = resolvedEffort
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
        reasoningEffort: AIReasoningEffort = .default,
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

        let preparedHistory = await prepareHistoryPayloads(history)
        let contents: [[String: Any]] = zip(history, preparedHistory).map { turn, prepared in
            var parts: [[String: Any]] = []
            if !prepared.text.isEmpty || prepared.images.isEmpty {
                parts.append(["text": prepared.text])
            }
            for img in prepared.images {
                parts.append([
                    "inlineData": [
                        "mimeType": img.mimeType,
                        "data": img.base64
                    ]
                ])
            }
            return [
                "role": turn.role == "assistant" ? "model" : "user",
                "parts": parts
            ]
        }

        var body: [String: Any] = ["contents": contents]
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemInstructions]]]
        }
        if let budget = geminiThinkingBudget(for: reasoningEffort, modelId: trimmedModel) {
            body["generationConfig"] = ["thinkingConfig": ["thinkingBudget": budget]]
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

        var messages: [[String: Any]] = []
        if !systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(["role": "system", "content": systemInstructions])
        }
        let preparedHistory = await prepareHistoryPayloads(history)
        for (turn, prepared) in zip(history, preparedHistory) {
            var msg: [String: Any] = ["role": turn.role, "content": prepared.text]
            if !prepared.images.isEmpty {
                msg["images"] = prepared.images.map(\.base64)
            }
            messages.append(msg)
        }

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
