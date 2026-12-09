import Foundation
import Darwin

// MARK: - Canonical Normalized Stream Events (`EXP07`, `OQ-AI-03`)

/// Live token & context-window usage reported by CLI harnesses and direct APIs.
public struct AIContextUsage: Equatable, Sendable {
    public var inputTokens: Int
    public var cachedInputTokens: Int
    public var outputTokens: Int
    public var contextWindowTokens: Int

    public init(
        inputTokens: Int = 0,
        cachedInputTokens: Int = 0,
        outputTokens: Int = 0,
        contextWindowTokens: Int = 0
    ) {
        self.inputTokens = max(0, inputTokens)
        self.cachedInputTokens = max(0, cachedInputTokens)
        self.outputTokens = max(0, outputTokens)
        self.contextWindowTokens = max(0, contextWindowTokens)
    }

    public var totalTokens: Int {
        inputTokens + cachedInputTokens + outputTokens
    }

    public func effectiveContextWindow(defaultWindow: Int) -> Int {
        contextWindowTokens > 0 ? contextWindowTokens : max(1, defaultWindow)
    }

    public func usageFraction(defaultWindow: Int) -> Double {
        let denom = Double(effectiveContextWindow(defaultWindow: defaultWindow))
        return min(1.0, max(0.0, Double(totalTokens) / denom))
    }

    public static func formatCompactTokens(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0)
        }
        if count >= 1_000 {
            return String(format: "%.1fk", Double(count) / 1_000.0)
        }
        return "\(count)"
    }
}

public struct PendingApprovalRequest: Identifiable, Equatable, Sendable {
    public let id: String // request_id
    public let toolName: String
    public let details: String
    /// Raw JSON representation of `request.input` echoed back as `updatedInput` when approving Claude Code control requests.
    public let rawInputJSON: String?

    public init(id: String, toolName: String, details: String, rawInputJSON: String? = nil) {
        self.id = id
        self.toolName = toolName
        self.details = details
        self.rawInputJSON = rawInputJSON
    }

    /// Clean, human-readable one-line summary for the bottom approval dock (avoids raw JSON noise).
    public var formattedSummary: String {
        if let rawInputJSON,
           let data = rawInputJSON.data(using: .utf8),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let cmd = dict["command"] as? String, !cmd.isEmpty {
                return String(cmd.prefix(160))
            }
            if let query = dict["query"] as? String, !query.isEmpty {
                return "“\(String(query.prefix(150)))”"
            }
            if let url = dict["url"] as? String, !url.isEmpty {
                return String(url.prefix(160))
            }
            if let path = (dict["file_path"] as? String) ?? (dict["path"] as? String), !path.isEmpty {
                return path
            }
            if let pattern = dict["pattern"] as? String, !pattern.isEmpty {
                return pattern
            }
            if let desc = dict["description"] as? String, !desc.isEmpty {
                return String(desc.prefix(160))
            }
        }
        return String(details.prefix(160))
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case sessionStarted(sessionId: String)
    case sessionCapabilities(slashCommands: [String], model: String?)
    case usageUpdated(AIContextUsage)
    case thinkingDelta(String)
    case toolCallStarted(id: String, name: String, summary: String)
    case toolCallFinished(id: String, outputPreview: String, isError: Bool)
    case assistantTextDelta(String)
    case permissionRequested(PendingApprovalRequest)
    case rawLine(String)
    case turnCompleted(finalMarkdown: String)
    case turnFailed(errorMessage: String)
}

// MARK: - Pure Testable CLI Argument Builder (Compiled in BOTH App Store & Direct)

public struct CLIAgentLaunchPlan: Equatable, Sendable {
    public let arguments: [String]
    public let keepStdinOpen: Bool
    public let initialStdinPayload: String?
    public let usesClaudeStreamProtocol: Bool
    public let usesCodexStreamProtocol: Bool
    public let usesGeminiStreamProtocol: Bool

    public init(
        arguments: [String],
        keepStdinOpen: Bool,
        initialStdinPayload: String?,
        usesClaudeStreamProtocol: Bool = false,
        usesCodexStreamProtocol: Bool = false,
        usesGeminiStreamProtocol: Bool = false
    ) {
        self.arguments = arguments
        self.keepStdinOpen = keepStdinOpen
        self.initialStdinPayload = initialStdinPayload
        self.usesClaudeStreamProtocol = usesClaudeStreamProtocol
        self.usesCodexStreamProtocol = usesCodexStreamProtocol
        self.usesGeminiStreamProtocol = usesGeminiStreamProtocol
    }
}

public enum CLIAgentCommandBuilder {
    public static func buildPlan(
        providerId: String,
        modelId: String,
        workingDirectory: String,
        prompt: String,
        systemInstructions: String,
        permissionMode: AITaskPermissionMode,
        reasoningEffort: AIReasoningEffort = .default,
        resumeSessionId: String? = nil,
        imagePaths: [String] = [],
        customProfile: CustomCLIAgentProfile? = nil
    ) -> CLIAgentLaunchPlan {
        let trimmedSystem = systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        let isResuming = !(resumeSessionId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let effectiveSystem = isResuming ? "" : trimmedSystem
        let fullPrompt = effectiveSystem.isEmpty
            ? prompt
            : "\(effectiveSystem)\n\n\(prompt)"
        let canonicalProvider = canonicalizeAIProviderId(providerId)
        let expandedDir = (workingDirectory as NSString).expandingTildeInPath

        if canonicalProvider == "agent:claude-code" {
            var args = [
                "-p",
                "--input-format", "stream-json",
                "--output-format", "stream-json",
                "--verbose",
                "--include-partial-messages"
            ]
            if modelId != "default" && !modelId.isEmpty {
                args += ["--model", modelId]
            }
            if reasoningEffort != .default {
                args += ["--effort", reasoningEffort.rawValue]
            }
            if !effectiveSystem.isEmpty {
                args += ["--append-system-prompt", effectiveSystem]
            }
            switch permissionMode {
            case .interactive:
                // Omit `--permission-mode default` so Claude CLI uses its native interactive approval flow.
                args += ["--permission-prompt-tool", "stdio"]
            case .autoEdit:
                args += ["--permission-mode", "acceptEdits", "--permission-prompt-tool", "stdio"]
            case .auto:
                args += ["--permission-mode", "auto", "--permission-prompt-tool", "stdio"]
            case .plan:
                args += ["--permission-mode", "plan", "--permission-prompt-tool", "stdio"]
            case .autonomousInWorktree:
                args += ["--permission-mode", "bypassPermissions"]
            }
            if let resumeSessionId, !resumeSessionId.isEmpty {
                args += ["--resume", resumeSessionId]
            }
            let initialFrame = ClaudeCodeStreamParser.buildUserMessageFrame(text: prompt)
            return CLIAgentLaunchPlan(
                arguments: args,
                keepStdinOpen: true,
                initialStdinPayload: initialFrame,
                usesClaudeStreamProtocol: true
            )
        }

        if canonicalProvider == "agent:codex" {
            var args: [String]
            if let resumeSessionId, !resumeSessionId.isEmpty {
                // `codex exec resume` rejects `--sandbox` and `--full-auto`; configure sandbox via `-c sandbox_mode=...`.
                args = ["exec", "resume", resumeSessionId, "--json"]
                switch permissionMode {
                case .interactive, .plan:
                    args += ["-c", "sandbox_mode=\"read-only\""]
                case .autoEdit, .auto:
                    args += ["-c", "sandbox_mode=\"workspace-write\""]
                case .autonomousInWorktree:
                    args += ["--dangerously-bypass-approvals-and-sandbox"]
                }
            } else {
                args = ["exec", "--json", "-C", expandedDir]
                switch permissionMode {
                case .interactive, .plan:
                    args += ["--sandbox", "read-only"]
                case .autoEdit:
                    args += ["--sandbox", "workspace-write"]
                case .auto:
                    args += ["--approve-for-me"]
                case .autonomousInWorktree:
                    args += ["--dangerously-bypass-approvals-and-sandbox"]
                }
            }
            if modelId != "default" && !modelId.isEmpty {
                args += ["-m", modelId]
            }
            if reasoningEffort != .default {
                let mappedEffort = reasoningEffort == .max ? "high" : reasoningEffort.rawValue
                args += ["-c", "model_reasoning_effort=\(mappedEffort)"]
            }
            for imagePath in imagePaths where !imagePath.isEmpty {
                args += ["-i", imagePath]
            }
            args += ["--", fullPrompt]
            return CLIAgentLaunchPlan(
                arguments: args,
                keepStdinOpen: false,
                initialStdinPayload: nil,
                usesCodexStreamProtocol: true
            )
        }

        if canonicalProvider == "agent:grok" {
            var args = [
                "-p",
                "--output-format", "stream-json",
                "--include-partial-messages",
                "--cwd", expandedDir
            ]
            if modelId != "default" && !modelId.isEmpty {
                args += ["-m", modelId]
            }
            if reasoningEffort != .default {
                let mappedEffort = reasoningEffort == .max ? "high" : reasoningEffort.rawValue
                args += ["--reasoning-effort", mappedEffort]
            }
            if !effectiveSystem.isEmpty {
                args += ["--rules", effectiveSystem]
            }
            let permFlag: String = switch permissionMode {
            case .interactive: "default"
            case .autoEdit: "acceptEdits"
            case .auto: "auto"
            case .plan: "plan"
            case .autonomousInWorktree: "bypassPermissions"
            }
            args += ["--permission-mode", permFlag]
            if let resumeSessionId, !resumeSessionId.isEmpty {
                args += ["-r", resumeSessionId]
            }
            args += ["--", prompt]
            return CLIAgentLaunchPlan(
                arguments: args,
                keepStdinOpen: false,
                initialStdinPayload: nil,
                usesClaudeStreamProtocol: true
            )
        }

        if canonicalProvider == "agent:gemini" {
            var args = ["-o", "stream-json"]
            if modelId != "default" && !modelId.isEmpty {
                args += ["-m", modelId]
            }
            let approvalMode: String = switch permissionMode {
            case .interactive: "default"
            case .autoEdit, .auto: "auto_edit"
            case .plan: "plan"
            case .autonomousInWorktree: "yolo"
            }
            args += ["--approval-mode", approvalMode]
            if let resumeSessionId, !resumeSessionId.isEmpty {
                args += ["-r", resumeSessionId]
            }
            args += ["-p", fullPrompt]
            return CLIAgentLaunchPlan(
                arguments: args,
                keepStdinOpen: false,
                initialStdinPayload: nil,
                usesGeminiStreamProtocol: true
            )
        }

        let templateArgs = customProfile?.headlessTemplateArgs ?? ["-p", "{prompt}"]
        let resolvedArgs = templateArgs.map { arg in
            arg
                .replacingOccurrences(of: "{prompt}", with: fullPrompt)
                .replacingOccurrences(of: "{cwd}", with: expandedDir)
        }
        return CLIAgentLaunchPlan(
            arguments: resolvedArgs,
            keepStdinOpen: false,
            initialStdinPayload: nil
        )
    }
}

// MARK: - Pure Testable CLI Stream Parsers (Compiled in BOTH App Store & Direct for `EXP-AI-STREAM-ADAPTER`)

/// Parses newline-delimited JSON emitted by `claude --input-format stream-json --output-format stream-json --verbose`
/// and compatible `grok --output-format stream-json` streams.
public enum ClaudeCodeStreamParser {
    public static func parse(line: String) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        var events: [AIStreamEvent] = []
        let type = json["type"] as? String ?? ""

        if let sessionId = json["session_id"] as? String, !sessionId.isEmpty {
            events.append(.sessionStarted(sessionId: sessionId))
        }

        switch type {
        case "system":
            let slashCmds = (json["slash_commands"] as? [String]) ?? []
            let model = json["model"] as? String
            if !slashCmds.isEmpty || (model != nil && !(model?.isEmpty ?? true)) {
                events.append(.sessionCapabilities(slashCommands: slashCmds, model: model))
            }

        case "control_request":
            let reqId = (json["request_id"] as? String) ?? UUID().uuidString
            let request = json["request"] as? [String: Any] ?? [:]
            let toolName = (request["tool_name"] as? String) ?? (request["subtype"] as? String) ?? "Tool"
            let rawInputJSON: String?
            let details: String
            if let input = request["input"],
               let raw = try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys]),
               let str = String(data: raw, encoding: .utf8) {
                rawInputJSON = str
                details = str
            } else {
                rawInputJSON = nil
                details = (request["description"] as? String) ?? "Permission requested"
            }
            events.append(.permissionRequested(PendingApprovalRequest(
                id: reqId,
                toolName: toolName,
                details: details,
                rawInputJSON: rawInputJSON
            )))

        case "assistant":
            if let message = json["message"] as? [String: Any] {
                if let content = message["content"] as? [[String: Any]] {
                    for block in content {
                        let bType = block["type"] as? String ?? ""
                        if bType == "thinking", let text = block["thinking"] as? String {
                            events.append(.thinkingDelta(text))
                        } else if bType == "text", let text = block["text"] as? String {
                            events.append(.assistantTextDelta(text))
                        } else if bType == "tool_use" {
                            let id = (block["id"] as? String) ?? UUID().uuidString
                            let name = (block["name"] as? String) ?? "Tool"
                            let summary = Self.summarizeInput(block["input"])
                            events.append(.toolCallStarted(id: id, name: name, summary: summary))
                        }
                    }
                }
                if let usage = extractUsage(from: message["usage"] as? [String: Any], modelUsage: nil) {
                    events.append(.usageUpdated(usage))
                }
            }

        case "user":
            if let message = json["message"] as? [String: Any],
               let content = message["content"] as? [[String: Any]] {
                for block in content where (block["type"] as? String) == "tool_result" {
                    let id = (block["tool_use_id"] as? String) ?? ""
                    let isError = (block["is_error"] as? Bool) ?? false
                    let preview = Self.extractToolResultPreview(block["content"], isError: isError)
                    events.append(.toolCallFinished(id: id, outputPreview: preview, isError: isError))
                }
            }

        case "result":
            if let usage = extractUsage(
                from: json["usage"] as? [String: Any],
                modelUsage: json["modelUsage"] as? [String: Any]
            ) {
                events.append(.usageUpdated(usage))
            }
            let isError = (json["is_error"] as? Bool) ?? false
            let resultText = (json["result"] as? String) ?? ""
            if isError {
                events.append(.turnFailed(errorMessage: resultText.isEmpty ? "Agent reported an error." : resultText))
            } else {
                events.append(.turnCompleted(finalMarkdown: resultText))
            }

        case "stream_event":
            if let ev = json["event"] as? [String: Any] {
                if let delta = ev["delta"] as? [String: Any] {
                    if let text = delta["text"] as? String {
                        events.append(.assistantTextDelta(text))
                    } else if let thinking = delta["thinking"] as? String {
                        events.append(.thinkingDelta(thinking))
                    }
                }
                if let msg = ev["message"] as? [String: Any],
                   let usage = extractUsage(from: msg["usage"] as? [String: Any], modelUsage: nil) {
                    events.append(.usageUpdated(usage))
                } else if let usage = extractUsage(from: ev["usage"] as? [String: Any], modelUsage: nil) {
                    events.append(.usageUpdated(usage))
                }
            }

        default:
            break
        }

        return events
    }

    private static func extractUsage(from usage: [String: Any]?, modelUsage: [String: Any]?) -> AIContextUsage? {
        var contextWindow = 0
        if let modelUsage {
            for value in modelUsage.values {
                if let entry = value as? [String: Any],
                   let cw = entry["contextWindow"] as? Int, cw > contextWindow {
                    contextWindow = cw
                }
            }
        }
        guard let usage else {
            return contextWindow > 0 ? AIContextUsage(contextWindowTokens: contextWindow) : nil
        }
        let input = (usage["input_tokens"] as? Int) ?? 0
        let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0
        let cacheCreate = (usage["cache_creation_input_tokens"] as? Int) ?? 0
        let output = (usage["output_tokens"] as? Int) ?? 0
        guard input + cacheRead + cacheCreate + output > 0 || contextWindow > 0 else { return nil }
        return AIContextUsage(
            inputTokens: input + cacheCreate,
            cachedInputTokens: cacheRead,
            outputTokens: output,
            contextWindowTokens: contextWindow
        )
    }

    private static func extractToolResultPreview(_ content: Any?, isError: Bool) -> String {
        if let s = content as? String {
            return String(s.prefix(600))
        }
        if let blocks = content as? [[String: Any]] {
            let texts = blocks.compactMap { b -> String? in
                if let t = b["text"] as? String { return t }
                return nil
            }
            let joined = texts.joined(separator: "\n")
            if !joined.isEmpty {
                return String(joined.prefix(600))
            }
        }
        return isError ? "Tool error" : "Completed"
    }

    public static func buildUserMessageFrame(text: String) -> String {
        let payload: [String: Any] = [
            "type": "user",
            "message": [
                "role": "user",
                "content": [["type": "text", "text": text]]
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let str = String(data: data, encoding: .utf8) {
            return str + "\n"
        }
        return "\n"
    }

    public static func buildControlResponseFrame(
        requestId: String,
        allow: Bool,
        updatedInputJSON: String? = nil,
        message: String? = nil
    ) -> String {
        var innerResponse: [String: Any] = ["behavior": allow ? "allow" : "deny"]
        if allow {
            if let updatedInputJSON,
               let data = updatedInputJSON.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: data) {
                innerResponse["updatedInput"] = parsed
            } else {
                innerResponse["updatedInput"] = [String: Any]()
            }
        } else {
            innerResponse["message"] = message ?? "Denied by user in Summon"
        }
        let payload: [String: Any] = [
            "type": "control_response",
            "response": [
                "subtype": "success",
                "request_id": requestId,
                "response": innerResponse
            ]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let str = String(data: data, encoding: .utf8) {
            return str + "\n"
        }
        return "\n"
    }

    private static func summarizeInput(_ input: Any?) -> String {
        guard let dict = input as? [String: Any] else { return "" }
        if let cmd = dict["command"] as? String { return String(cmd.prefix(120)) }
        if let path = dict["file_path"] as? String ?? dict["path"] as? String { return path }
        if let query = dict["pattern"] as? String ?? dict["query"] as? String { return query }
        if let url = dict["url"] as? String { return String(url.prefix(120)) }
        if let raw = try? JSONSerialization.data(withJSONObject: dict),
           let str = String(data: raw, encoding: .utf8) {
            return String(str.prefix(120))
        }
        return ""
    }
}

/// Stateful per-run Claude Code / Grok stream-json parser that pairs `--include-partial-messages` live deltas
/// with full `assistant` frames without duplicating already-streamed text, thinking, or tool calls.
public final class ClaudeCodeStreamSessionParser: @unchecked Sendable {
    private let lock = NSLock()
    private var streamedTextInCurrentMessage = false
    private var streamedThinkingInCurrentMessage = false
    private var seenToolCallIds: Set<String> = []

    public init() {}

    public func parse(line: String) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        let type = json["type"] as? String ?? ""
        let rawEvents = ClaudeCodeStreamParser.parse(line: trimmed)

        lock.lock()
        defer { lock.unlock() }

        if type == "stream_event" {
            if let ev = json["event"] as? [String: Any],
               let evType = ev["type"] as? String,
               evType == "message_start" {
                streamedTextInCurrentMessage = false
                streamedThinkingInCurrentMessage = false
            }
            for event in rawEvents {
                if case .assistantTextDelta = event {
                    streamedTextInCurrentMessage = true
                } else if case .thinkingDelta = event {
                    streamedThinkingInCurrentMessage = true
                }
            }
            return rawEvents
        }

        if type == "assistant" {
            var filtered: [AIStreamEvent] = []
            for event in rawEvents {
                switch event {
                case .assistantTextDelta:
                    if !streamedTextInCurrentMessage {
                        filtered.append(event)
                    }
                case .thinkingDelta:
                    if !streamedThinkingInCurrentMessage {
                        filtered.append(event)
                    }
                case .toolCallStarted(let id, _, _):
                    if seenToolCallIds.insert(id).inserted {
                        filtered.append(event)
                    }
                default:
                    filtered.append(event)
                }
            }
            streamedTextInCurrentMessage = false
            streamedThinkingInCurrentMessage = false
            return filtered
        }

        if type == "result" {
            streamedTextInCurrentMessage = false
            streamedThinkingInCurrentMessage = false
        }

        return rawEvents
    }
}

/// Parses JSONL lines emitted by `codex exec --json` and `codex exec resume <threadId> --json`.
public enum CodexStreamParser {
    public static func parse(line: String) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        let type = json["type"] as? String ?? ""
        switch type {
        case "thread.started":
            if let tid = json["thread_id"] as? String, !tid.isEmpty {
                return [.sessionStarted(sessionId: tid)]
            }
            return []

        case "item.started":
            guard let item = json["item"] as? [String: Any] else { return [] }
            let itemType = item["type"] as? String ?? ""
            let id = (item["id"] as? String) ?? UUID().uuidString
            if itemType == "command_execution" {
                let cmd = (item["command"] as? String) ?? "Shell command"
                return [.toolCallStarted(id: id, name: "Shell", summary: String(cmd.prefix(120)))]
            } else if itemType == "file_change" {
                let summary = (item["path"] as? String) ?? "File edit"
                return [.toolCallStarted(id: id, name: "File Edit", summary: summary)]
            }
            return []

        case "item.completed":
            guard let item = json["item"] as? [String: Any] else { return [] }
            let itemType = item["type"] as? String ?? ""
            let id = (item["id"] as? String) ?? UUID().uuidString
            switch itemType {
            case "reasoning":
                if let text = item["text"] as? String {
                    return [.thinkingDelta(text + "\n")]
                }
            case "agent_message":
                if let text = item["text"] as? String {
                    return [.assistantTextDelta(text)]
                }
            case "command_execution":
                let out = (item["aggregated_output"] as? String) ?? ""
                let exitCode = (item["exit_code"] as? Int) ?? 0
                return [.toolCallFinished(id: id, outputPreview: String(out.prefix(400)), isError: exitCode != 0)]
            case "file_change":
                let summary = (item["status"] as? String) ?? "Updated"
                return [.toolCallFinished(id: id, outputPreview: summary, isError: false)]
            default:
                break
            }
            return []

        case "turn.completed":
            var events: [AIStreamEvent] = []
            if let usage = json["usage"] as? [String: Any] {
                let input = (usage["input_tokens"] as? Int) ?? 0
                let cached = (usage["cached_input_tokens"] as? Int) ?? 0
                let output = (usage["output_tokens"] as? Int) ?? 0
                if input + cached + output > 0 {
                    events.append(.usageUpdated(AIContextUsage(
                        inputTokens: input,
                        cachedInputTokens: cached,
                        outputTokens: output
                    )))
                }
            }
            events.append(.turnCompleted(finalMarkdown: ""))
            return events

        case "turn.failed", "error":
            let msg = (json["message"] as? String) ?? ((json["error"] as? [String: Any])?["message"] as? String) ?? "Codex turn failed."
            return [.turnFailed(errorMessage: msg)]

        default:
            return []
        }
    }
}

/// Parses newline-delimited JSON emitted by `gemini -o stream-json`, gracefully falling back to plain text.
public enum GeminiStreamParser {
    public static func parse(line: String) -> [AIStreamEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [.assistantTextDelta(line + "\n")]
        }
        var events: [AIStreamEvent] = []
        if let sid = json["session_id"] as? String, !sid.isEmpty {
            events.append(.sessionStarted(sessionId: sid))
        }
        let type = json["type"] as? String ?? ""
        switch type {
        case "init":
            if let model = json["model"] as? String, !model.isEmpty {
                events.append(.sessionCapabilities(slashCommands: [], model: model))
            }
        case "message":
            let role = (json["role"] as? String) ?? "assistant"
            if role == "assistant" || role == "model", let content = json["content"] as? String, !content.isEmpty {
                events.append(.assistantTextDelta(content))
            }
        case "tool_use":
            let id = (json["tool_id"] as? String) ?? UUID().uuidString
            let name = (json["tool_name"] as? String) ?? "Tool"
            let summary: String = {
                if let params = json["parameters"] as? [String: Any],
                   let raw = try? JSONSerialization.data(withJSONObject: params),
                   let str = String(data: raw, encoding: .utf8) {
                    return String(str.prefix(120))
                }
                return ""
            }()
            events.append(.toolCallStarted(id: id, name: name, summary: summary))
        case "tool_result":
            let id = (json["tool_id"] as? String) ?? ""
            let status = (json["status"] as? String) ?? "success"
            let output = (json["output"] as? String) ?? ""
            events.append(.toolCallFinished(id: id, outputPreview: String(output.prefix(400)), isError: status == "error"))
        case "result":
            if let stats = json["stats"] as? [String: Any] {
                let input = (stats["input_tokens"] as? Int) ?? 0
                let cached = (stats["cached"] as? Int) ?? 0
                let output = (stats["output_tokens"] as? Int) ?? 0
                if input + cached + output > 0 {
                    events.append(.usageUpdated(AIContextUsage(inputTokens: input, cachedInputTokens: cached, outputTokens: output)))
                }
            }
            let status = (json["status"] as? String) ?? "success"
            if status == "error" {
                let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? "Gemini CLI turn failed."
                events.append(.turnFailed(errorMessage: msg))
            } else {
                let finalText = (json["response"] as? String) ?? (json["result"] as? String) ?? ""
                events.append(.turnCompleted(finalMarkdown: finalText))
            }
        case "error":
            let msg = (json["message"] as? String) ?? "Gemini CLI error."
            events.append(.turnFailed(errorMessage: msg))
        default:
            break
        }
        return events
    }
}

// MARK: - Live Process-Group CLI Adapters (`#if DIRECT_DISTRIBUTION`)

public protocol ActiveAITaskHandle: AnyObject, Sendable {
    func sendApprovalResponse(requestId: String, allow: Bool, rawInputJSON: String?) async
    func cancel() async
    /// Synchronous teardown used during `applicationWillTerminate` so child process trees are killed before exit.
    func terminateImmediately()
}

#if DIRECT_DISTRIBUTION
/// Executes a CLI agent subprocess inside its own kernel-assigned process group (`POSIX_SPAWN_SETPGROUP`)
/// so `cancel()` / `terminateImmediately()` kills the entire process tree (`kill(-pgid, SIGTERM)` -> `SIGKILL`)
/// leaving zero orphaned child tools/servers, drains stdout/stderr completely to EOF before `onExit`,
/// and serializes all stdin control frames over a dedicated non-blocking POSIX writer queue.
public final class ProcessGroupCLIRunner: ActiveAITaskHandle, @unchecked Sendable {
    private let stdinPipe: Pipe?
    private let stdinQueue: DispatchQueue
    private let lock = NSLock()
    private let pid: pid_t
    private let pgid: pid_t
    private var isCancelled = false
    private var hasExited = false
    private var stdinClosed = false

    public init(
        executablePath: String,
        arguments: [String],
        workingDirectory: String,
        pathEntries: [String],
        keepStdinOpen: Bool = false,
        initialStdinPayload: String? = nil,
        lineParser: @escaping @Sendable (String) -> [AIStreamEvent],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void,
        onExit: @escaping @Sendable (Int32, String) -> Void
    ) throws {
        let stdinPipe: Pipe? = keepStdinOpen ? Pipe() : nil
        self.stdinPipe = stdinPipe
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        let expandedDir = (workingDirectory as NSString).expandingTildeInPath
        var env = ProcessInfo.processInfo.environment
        if !pathEntries.isEmpty {
            env["PATH"] = pathEntries.joined(separator: ":")
        }
        env["NO_COLOR"] = "1"

        var fileActions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fileActions)
        defer { posix_spawn_file_actions_destroy(&fileActions) }

        if let stdinPipe {
            posix_spawn_file_actions_adddup2(&fileActions, stdinPipe.fileHandleForReading.fileDescriptor, STDIN_FILENO)
        } else {
            posix_spawn_file_actions_addopen(&fileActions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        }
        posix_spawn_file_actions_adddup2(&fileActions, stdoutPipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&fileActions, stderrPipe.fileHandleForWriting.fileDescriptor, STDERR_FILENO)
        if !expandedDir.isEmpty {
            posix_spawn_file_actions_addchdir_np(&fileActions, expandedDir)
        }

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attr, 0)

        let argvStrings = [executablePath] + arguments
        let envStrings = env.map { "\($0.key)=\($0.value)" }
        var cArgv: [UnsafeMutablePointer<CChar>?] = argvStrings.map { strdup($0) } + [nil]
        defer { for ptr in cArgv { free(ptr) } }
        var cEnvp: [UnsafeMutablePointer<CChar>?] = envStrings.map { strdup($0) } + [nil]
        defer { for ptr in cEnvp { free(ptr) } }

        var spawnedPid: pid_t = 0
        let spawnErr = posix_spawn(&spawnedPid, executablePath, &fileActions, &attr, &cArgv, &cEnvp)

        // Close child-side descriptors in parent immediately so EOF propagates cleanly when child exits.
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()
        try? stdinPipe?.fileHandleForReading.close()

        guard spawnErr == 0, spawnedPid > 0 else {
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
            try? stdinPipe?.fileHandleForWriting.close()
            let errText = String(cString: strerror(spawnErr))
            throw NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(spawnErr),
                userInfo: [NSLocalizedDescriptionKey: "Failed to start CLI agent (\(executablePath)): \(errText)"]
            )
        }

        self.pid = spawnedPid
        self.pgid = spawnedPid
        self.stdinQueue = DispatchQueue(label: "com.summon.ai.cli.stdin.\(spawnedPid)", qos: .userInitiated)

        if let stdinPipe {
            // Prevent SIGPIPE termination if child closes stdin early before a control_response finishes writing.
            _ = fcntl(stdinPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        }

        if let initialStdinPayload {
            writeStdin(initialStdinPayload)
        }

        let stderrBuffer = LockedByteBuffer()
        let stdoutRemainder = LockedByteBuffer()
        let eventQueue = DispatchQueue(label: "com.summon.ai.cli.events.\(spawnedPid)", qos: .userInitiated)
        let pipeGroup = DispatchGroup()

        let outRead = stdoutPipe.fileHandleForReading
        let outFD = outRead.fileDescriptor
        pipeGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                try? outRead.close()
                pipeGroup.leave()
            }
            // CRITICAL: Use raw POSIX Darwin.read() instead of FileHandle.read(upToCount:).
            // Foundation's FileHandle.read(upToCount: 8192) loops until it accumulates the full 8,192 bytes
            // or EOF, which hangs forever on interactive stream-json CLIs (like Claude Code) that keep
            // stdout open between turns after emitting a < 8 KB assistant + result payload!
            var rawBuf = [UInt8](repeating: 0, count: 8192)
            while true {
                let bytesRead = Darwin.read(outFD, &rawBuf, rawBuf.count)
                if bytesRead < 0 {
                    if errno == EINTR { continue }
                    break
                }
                if bytesRead == 0 { break }
                let chunk = Data(rawBuf[0..<bytesRead])
                let lines = stdoutRemainder.appendAndDrainLines(chunk)
                if !lines.isEmpty {
                    eventQueue.sync {
                        for line in lines {
                            onEvent(.rawLine(line))
                            for ev in lineParser(line) {
                                onEvent(ev)
                            }
                        }
                    }
                }
            }
            let tail = stdoutRemainder.drainRemaining()
            if !tail.isEmpty {
                eventQueue.sync {
                    onEvent(.rawLine(tail))
                    for ev in lineParser(tail) {
                        onEvent(ev)
                    }
                }
            }
        }

        let errRead = stderrPipe.fileHandleForReading
        let errFD = errRead.fileDescriptor
        pipeGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                try? errRead.close()
                pipeGroup.leave()
            }
            var rawBuf = [UInt8](repeating: 0, count: 8192)
            while true {
                let bytesRead = Darwin.read(errFD, &rawBuf, rawBuf.count)
                if bytesRead < 0 {
                    if errno == EINTR { continue }
                    break
                }
                if bytesRead == 0 { break }
                let chunk = Data(rawBuf[0..<bytesRead])
                let lines = stderrBuffer.appendAndDrainLines(chunk, keepSnapshot: true)
                if !lines.isEmpty {
                    eventQueue.sync {
                        for line in lines where !line.isEmpty {
                            onEvent(.rawLine("[stderr] \(line)"))
                        }
                    }
                }
            }
            let errTail = stderrBuffer.drainRemaining(keepSnapshot: true)
            if !errTail.isEmpty {
                eventQueue.sync {
                    onEvent(.rawLine("[stderr] \(errTail)"))
                }
            }
        }

        let childPid = spawnedPid
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var rawStatus: Int32 = 0
            while true {
                let res = waitpid(childPid, &rawStatus, 0)
                if res == -1 && errno == EINTR {
                    continue
                }
                break
            }
            self?.markExited()
            pipeGroup.wait()
            let exitCode: Int32
            if (rawStatus & 0x7f) == 0 {
                exitCode = (rawStatus >> 8) & 0xff
            } else {
                exitCode = 128 + (rawStatus & 0x7f)
            }
            let cancelled = self?.readCancelled() ?? false
            if !cancelled {
                eventQueue.sync {
                    onExit(exitCode, stderrBuffer.snapshot())
                }
            }
        }
    }

    /// Serializes UTF-8 control frames to stdin off `@MainActor` via raw POSIX `write()` (retrying EINTR/partial writes).
    public func writeStdin(_ text: String) {
        guard let stdinPipe, let data = text.data(using: .utf8), !data.isEmpty else { return }
        stdinQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let closed = self.stdinClosed || self.hasExited || self.isCancelled
            self.lock.unlock()
            guard !closed else { return }

            let fd = stdinPipe.fileHandleForWriting.fileDescriptor
            guard fd >= 0 else { return }
            data.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return }
                var written = 0
                while written < rawBuf.count {
                    let n = Darwin.write(fd, base.advanced(by: written), rawBuf.count - written)
                    if n < 0 {
                        if errno == EINTR { continue }
                        break
                    }
                    if n == 0 { break }
                    written += n
                }
            }
        }
    }

    public func sendApprovalResponse(requestId: String, allow: Bool, rawInputJSON: String?) async {
        let frame = ClaudeCodeStreamParser.buildControlResponseFrame(
            requestId: requestId,
            allow: allow,
            updatedInputJSON: rawInputJSON
        )
        writeStdin(frame)
    }

    private func closeStdinSafely() {
        stdinQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let alreadyClosed = self.stdinClosed
            self.stdinClosed = true
            self.lock.unlock()
            if !alreadyClosed {
                try? self.stdinPipe?.fileHandleForWriting.close()
            }
        }
    }

    private func markCancelledAndSnapshot() -> (group: pid_t, pid: pid_t, exited: Bool) {
        lock.lock()
        defer { lock.unlock() }
        isCancelled = true
        return (pgid, pid, hasExited)
    }

    private func markExited() {
        lock.lock()
        hasExited = true
        lock.unlock()
        closeStdinSafely()
    }

    private func isStillAlive() -> Bool {
        lock.lock()
        let exited = hasExited
        lock.unlock()
        guard !exited else { return false }
        return kill(pid, 0) == 0
    }

    public func cancel() async {
        let (group, pid, exited) = markCancelledAndSnapshot()
        closeStdinSafely()
        guard !exited else { return }

        if group > 0 { kill(-group, SIGTERM) }
        if pid > 0 { kill(pid, SIGTERM) }
        try? await Task.sleep(nanoseconds: 250_000_000)
        if isStillAlive() {
            if group > 0 { kill(-group, SIGKILL) }
            if pid > 0 { kill(pid, SIGKILL) }
        }
    }

    public func terminateImmediately() {
        let (group, pid, exited) = markCancelledAndSnapshot()
        // Serialize stdinPipe close onto stdinQueue so concurrent Darwin.write calls never race on a closed FD.
        stdinQueue.sync {
            lock.lock()
            let shouldClose = !stdinClosed
            stdinClosed = true
            lock.unlock()
            if shouldClose {
                try? stdinPipe?.fileHandleForWriting.close()
            }
        }
        guard !exited else { return }

        if group > 0 { kill(-group, SIGTERM) }
        if pid > 0 { kill(pid, SIGTERM) }
        for _ in 0..<8 {
            if !isStillAlive() { return }
            usleep(10_000)
        }
        if isStillAlive() {
            if group > 0 { kill(-group, SIGKILL) }
            if pid > 0 { kill(pid, SIGKILL) }
        }
    }

    private func readCancelled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isCancelled
    }
}

/// Byte-accurate line accumulator that buffers raw UTF-8 bytes up to `0x0A` (`\n`) before decoding,
/// preventing silent data loss when a pipe read splits a multibyte UTF-8 sequence (emoji, CJK, em-dash).
private final class LockedByteBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var lineBuffer = Data()
    private var snapshotText = ""

    func appendAndDrainLines(_ chunk: Data, keepSnapshot: Bool = false) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        lineBuffer.append(chunk)
        var lines: [String] = []
        while let nlIndex = lineBuffer.firstIndex(of: 0x0A) {
            var lineData = lineBuffer.subdata(in: lineBuffer.startIndex..<nlIndex)
            if lineData.last == 0x0D {
                lineData.removeLast()
            }
            lineBuffer.removeSubrange(lineBuffer.startIndex...nlIndex)
            let decoded = String(decoding: lineData, as: UTF8.self)
            lines.append(decoded)
            if keepSnapshot {
                appendSnapshotLocked(decoded + "\n")
            }
        }
        return lines
    }

    func drainRemaining(keepSnapshot: Bool = false) -> String {
        lock.lock()
        defer { lock.unlock() }
        guard !lineBuffer.isEmpty else { return "" }
        let rem = String(decoding: lineBuffer, as: UTF8.self)
        lineBuffer.removeAll(keepingCapacity: false)
        if keepSnapshot {
            appendSnapshotLocked(rem + "\n")
        }
        return rem
    }

    func snapshot() -> String {
        lock.lock()
        defer { lock.unlock() }
        return snapshotText
    }

    private func appendSnapshotLocked(_ str: String) {
        snapshotText.append(str)
        if snapshotText.count > 64_000 {
            snapshotText = String(snapshotText.suffix(32_000))
        }
    }
}

public enum AgentHarnessLauncher {
    public static func launchCLITask(
        providerId: String,
        modelId: String,
        executablePath: String,
        workingDirectory: String,
        prompt: String,
        systemInstructions: String,
        permissionMode: AITaskPermissionMode,
        reasoningEffort: AIReasoningEffort = .default,
        resumeSessionId: String?,
        imagePaths: [String] = [],
        pathEntries: [String],
        customProfile: CustomCLIAgentProfile?,
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void,
        onExit: @escaping @Sendable (Int32, String) -> Void
    ) throws -> ActiveAITaskHandle {
        let plan = CLIAgentCommandBuilder.buildPlan(
            providerId: providerId,
            modelId: modelId,
            workingDirectory: workingDirectory,
            prompt: prompt,
            systemInstructions: systemInstructions,
            permissionMode: permissionMode,
            reasoningEffort: reasoningEffort,
            resumeSessionId: resumeSessionId,
            imagePaths: imagePaths,
            customProfile: customProfile
        )

        let parser: @Sendable (String) -> [AIStreamEvent]
        if plan.usesClaudeStreamProtocol {
            let sessionParser = ClaudeCodeStreamSessionParser()
            parser = { sessionParser.parse(line: $0) }
        } else if plan.usesCodexStreamProtocol {
            parser = { CodexStreamParser.parse(line: $0) }
        } else if plan.usesGeminiStreamProtocol {
            parser = { GeminiStreamParser.parse(line: $0) }
        } else {
            parser = { line in [.assistantTextDelta(line + "\n")] }
        }

        return try ProcessGroupCLIRunner(
            executablePath: executablePath,
            arguments: plan.arguments,
            workingDirectory: workingDirectory,
            pathEntries: pathEntries,
            keepStdinOpen: plan.keepStdinOpen,
            initialStdinPayload: plan.initialStdinPayload,
            lineParser: parser,
            onEvent: onEvent,
            onExit: onExit
        )
    }
}
#endif
