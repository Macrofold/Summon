import Foundation
import Darwin

// MARK: - Canonical Normalized Stream Events (`EXP07`, `OQ-AI-03`)

public struct PendingApprovalRequest: Identifiable, Equatable, Sendable {
    public let id: String // request_id
    public let toolName: String
    public let details: String

    public init(id: String, toolName: String, details: String) {
        self.id = id
        self.toolName = toolName
        self.details = details
    }
}

public enum AIStreamEvent: Equatable, Sendable {
    case sessionStarted(sessionId: String)
    case thinkingDelta(String)
    case toolCallStarted(id: String, name: String, summary: String)
    case toolCallFinished(id: String, outputPreview: String, isError: Bool)
    case assistantTextDelta(String)
    case permissionRequested(PendingApprovalRequest)
    case rawLine(String)
    case turnCompleted(finalMarkdown: String)
    case turnFailed(errorMessage: String)
}

// MARK: - Pure Testable CLI Stream Parsers (Compiled in BOTH App Store & Direct for `EXP-AI-STREAM-ADAPTER`)

/// Parses newline-delimited JSON emitted by `claude --input-format stream-json --output-format stream-json --verbose`.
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
        case "control_request":
            let reqId = (json["request_id"] as? String) ?? UUID().uuidString
            let request = json["request"] as? [String: Any] ?? [:]
            let toolName = (request["tool_name"] as? String) ?? (request["subtype"] as? String) ?? "Tool"
            let details: String
            if let input = request["input"],
               let raw = try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys]),
               let str = String(data: raw, encoding: .utf8) {
                details = str
            } else {
                details = (request["description"] as? String) ?? "Permission requested"
            }
            events.append(.permissionRequested(PendingApprovalRequest(id: reqId, toolName: toolName, details: details)))

        case "assistant":
            if let message = json["message"] as? [String: Any],
               let content = message["content"] as? [[String: Any]] {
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

        case "user":
            if let message = json["message"] as? [String: Any],
               let content = message["content"] as? [[String: Any]] {
                for block in content where (block["type"] as? String) == "tool_result" {
                    let id = (block["tool_use_id"] as? String) ?? ""
                    let isError = (block["is_error"] as? Bool) ?? false
                    let preview: String
                    if let s = block["content"] as? String {
                        preview = String(s.prefix(400))
                    } else {
                        preview = isError ? "Tool error" : "Completed"
                    }
                    events.append(.toolCallFinished(id: id, outputPreview: preview, isError: isError))
                }
            }

        case "result":
            let isError = (json["is_error"] as? Bool) ?? false
            let resultText = (json["result"] as? String) ?? ""
            if isError {
                events.append(.turnFailed(errorMessage: resultText.isEmpty ? "Claude Code reported an error." : resultText))
            } else {
                events.append(.turnCompleted(finalMarkdown: resultText))
            }

        case "stream_event":
            if let ev = json["event"] as? [String: Any],
               let delta = ev["delta"] as? [String: Any] {
                if let text = delta["text"] as? String {
                    events.append(.assistantTextDelta(text))
                } else if let thinking = delta["thinking"] as? String {
                    events.append(.thinkingDelta(thinking))
                }
            }

        default:
            break
        }

        return events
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

    public static func buildControlResponseFrame(requestId: String, allow: Bool, message: String? = nil) -> String {
        var decision: [String: Any] = ["behavior": allow ? "allow" : "deny"]
        if !allow, let message {
            decision["message"] = message
        }
        let payload: [String: Any] = [
            "type": "control_response",
            "response": [
                "subtype": "success",
                "request_id": requestId,
                "decision": decision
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
        if let raw = try? JSONSerialization.data(withJSONObject: dict),
           let str = String(data: raw, encoding: .utf8) {
            return String(str.prefix(120))
        }
        return ""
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
            return [.turnCompleted(finalMarkdown: "")]

        case "turn.failed", "error":
            let msg = (json["message"] as? String) ?? ((json["error"] as? [String: Any])?["message"] as? String) ?? "Codex turn failed."
            return [.turnFailed(errorMessage: msg)]

        default:
            return []
        }
    }
}

// MARK: - Live Process-Group CLI Adapters (`#if DIRECT_DISTRIBUTION`)

public protocol ActiveAITaskHandle: AnyObject, Sendable {
    func sendApprovalResponse(requestId: String, allow: Bool) async
    func cancel() async
}

#if DIRECT_DISTRIBUTION
/// Executes a CLI agent subprocess inside its own process group (`setpgid`) so `cancel()` kills the
/// entire process tree (`kill(-pgid, SIGTERM)` -> `SIGKILL`) leaving zero orphaned child tools/servers.
public final class ProcessGroupCLIRunner: ActiveAITaskHandle, @unchecked Sendable {
    private let process: Process
    private let stdinPipe: Pipe
    private let lock = NSLock()
    private var pgid: pid_t = 0
    private var isCancelled = false

    public init(
        executablePath: String,
        arguments: [String],
        workingDirectory: String,
        pathEntries: [String],
        initialStdinPayload: String? = nil,
        lineParser: @escaping @Sendable (String) -> [AIStreamEvent],
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void,
        onExit: @escaping @Sendable (Int32, String) -> Void
    ) throws {
        self.process = Process()
        self.stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        // Launch through a tiny `/bin/sh -c 'exec "$@"'` wrapper or direct process with own process group via setsid/setpgid
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: (workingDirectory as NSString).expandingTildeInPath)

        var env = ProcessInfo.processInfo.environment
        if !pathEntries.isEmpty {
            env["PATH"] = pathEntries.joined(separator: ":")
        }
        env["NO_COLOR"] = "1"
        process.environment = env

        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stderrBuffer = LockedByteBuffer()
        let stdoutRemainder = LockedByteBuffer()

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let lines = stdoutRemainder.appendAndDrainLines(data)
            for line in lines {
                onEvent(.rawLine(line))
                for ev in lineParser(line) {
                    onEvent(ev)
                }
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let lines = stderrBuffer.appendAndDrainLines(data, keepSnapshot: true)
            for line in lines where !line.isEmpty {
                onEvent(.rawLine("[stderr] \(line)"))
            }
        }

        process.terminationHandler = { [weak self] proc in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            // Drain any remaining unread bytes before closing so final result/turn.completed frames are never dropped.
            let remainingStdout = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            if !remainingStdout.isEmpty {
                for line in stdoutRemainder.appendAndDrainLines(remainingStdout) {
                    onEvent(.rawLine(line))
                    for ev in lineParser(line) {
                        onEvent(ev)
                    }
                }
            }
            let tail = stdoutRemainder.drainRemaining()
            if !tail.isEmpty {
                onEvent(.rawLine(tail))
                for ev in lineParser(tail) {
                    onEvent(ev)
                }
            }
            let remainingStderr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            if !remainingStderr.isEmpty {
                for line in stderrBuffer.appendAndDrainLines(remainingStderr, keepSnapshot: true) where !line.isEmpty {
                    onEvent(.rawLine("[stderr] \(line)"))
                }
            }
            let errTail = stderrBuffer.drainRemaining()
            if !errTail.isEmpty {
                onEvent(.rawLine("[stderr] \(errTail)"))
            }
            let cancelled = self?.readCancelled() ?? false
            if !cancelled {
                onExit(proc.terminationStatus, stderrBuffer.snapshot())
            }
        }

        try process.run()
        let pid = process.processIdentifier
        _ = setpgid(pid, pid)
        self.pgid = pid

        if let initialStdinPayload, let data = initialStdinPayload.data(using: .utf8) {
            try? stdinPipe.fileHandleForWriting.write(contentsOf: data)
        }
    }

    public func writeStdin(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        try? stdinPipe.fileHandleForWriting.write(contentsOf: data)
    }

    public func sendApprovalResponse(requestId: String, allow: Bool) async {
        let frame = ClaudeCodeStreamParser.buildControlResponseFrame(requestId: requestId, allow: allow)
        writeStdin(frame)
    }

    private func markCancelledAndSnapshotPids() -> (group: pid_t, pid: pid_t) {
        lock.lock()
        defer { lock.unlock() }
        isCancelled = true
        return (pgid, process.processIdentifier)
    }

    public func cancel() async {
        let (group, pid) = markCancelledAndSnapshotPids()

        try? stdinPipe.fileHandleForWriting.close()
        if group > 0 {
            kill(-group, SIGTERM)
        }
        if pid > 0 {
            kill(pid, SIGTERM)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        if process.isRunning {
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

    func drainRemaining() -> String {
        lock.lock()
        defer { lock.unlock() }
        guard !lineBuffer.isEmpty else { return "" }
        let rem = String(decoding: lineBuffer, as: UTF8.self)
        lineBuffer.removeAll(keepingCapacity: false)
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
        resumeSessionId: String?,
        pathEntries: [String],
        customProfile: CustomCLIAgentProfile?,
        onEvent: @escaping @Sendable (AIStreamEvent) -> Void,
        onExit: @escaping @Sendable (Int32, String) -> Void
    ) throws -> ActiveAITaskHandle {
        let fullPrompt = systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? prompt
            : "\(systemInstructions)\n\n\(prompt)"
        let canonicalProvider = canonicalizeAIProviderId(providerId)

        if canonicalProvider == "agent:claude-code" {
            var args = [
                "-p",
                "--input-format", "stream-json",
                "--output-format", "stream-json",
                "--verbose"
            ]
            if modelId != "default" && !modelId.isEmpty {
                args += ["--model", modelId]
            }
            let permFlag: String = switch permissionMode {
            case .interactive: "default"
            case .autoEdit: "acceptEdits"
            case .autonomousInWorktree: "bypassPermissions"
            }
            args += ["--permission-mode", permFlag]
            if permissionMode == .interactive {
                args += ["--permission-prompt-tool", "stdio"]
            }
            if let resumeSessionId, !resumeSessionId.isEmpty {
                args += ["--resume", resumeSessionId]
            }
            let initialFrame = ClaudeCodeStreamParser.buildUserMessageFrame(text: fullPrompt)
            return try ProcessGroupCLIRunner(
                executablePath: executablePath,
                arguments: args,
                workingDirectory: workingDirectory,
                pathEntries: pathEntries,
                initialStdinPayload: initialFrame,
                lineParser: { ClaudeCodeStreamParser.parse(line: $0) },
                onEvent: onEvent,
                onExit: onExit
            )
        }

        if canonicalProvider == "agent:codex" {
            var args: [String]
            if let resumeSessionId, !resumeSessionId.isEmpty {
                args = ["exec", "resume", resumeSessionId, "--json", "--", fullPrompt]
            } else {
                args = ["exec", "--json", "-C", (workingDirectory as NSString).expandingTildeInPath]
                switch permissionMode {
                case .interactive:
                    args += ["--sandbox", "read-only"]
                case .autoEdit:
                    args += ["--sandbox", "workspace-write"]
                case .autonomousInWorktree:
                    args += ["--full-auto"]
                }
                if modelId != "default" && !modelId.isEmpty {
                    args += ["-m", modelId]
                }
                args += ["--", fullPrompt]
            }
            return try ProcessGroupCLIRunner(
                executablePath: executablePath,
                arguments: args,
                workingDirectory: workingDirectory,
                pathEntries: pathEntries,
                initialStdinPayload: nil,
                lineParser: { CodexStreamParser.parse(line: $0) },
                onEvent: onEvent,
                onExit: onExit
            )
        }

        if canonicalProvider == "agent:gemini" {
            var args: [String] = []
            if modelId != "default" && !modelId.isEmpty {
                args += ["-m", modelId]
            }
            if permissionMode == .autonomousInWorktree || permissionMode == .autoEdit {
                args += ["--yolo"]
            }
            args += ["-p", fullPrompt]
            return try ProcessGroupCLIRunner(
                executablePath: executablePath,
                arguments: args,
                workingDirectory: workingDirectory,
                pathEntries: pathEntries,
                initialStdinPayload: nil,
                lineParser: { line in [.assistantTextDelta(line + "\n")] },
                onEvent: onEvent,
                onExit: onExit
            )
        }

        // Custom CLI adapter
        let templateArgs = customProfile?.headlessTemplateArgs ?? ["-p", "{prompt}"]
        let resolvedArgs = templateArgs.map { arg in
            arg
                .replacingOccurrences(of: "{prompt}", with: fullPrompt)
                .replacingOccurrences(of: "{cwd}", with: (workingDirectory as NSString).expandingTildeInPath)
        }
        return try ProcessGroupCLIRunner(
            executablePath: executablePath,
            arguments: resolvedArgs,
            workingDirectory: workingDirectory,
            pathEntries: pathEntries,
            initialStdinPayload: nil,
            lineParser: { line in [.assistantTextDelta(line + "\n")] },
            onEvent: onEvent,
            onExit: onExit
        )
    }
}
#endif
