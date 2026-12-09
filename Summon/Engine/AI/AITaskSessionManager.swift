import Foundation
import AppKit
import Observation
import UserNotifications

// MARK: - AI Task & Chat Live State Models (`EXP07`, `OQ-AI-03`, `OQ-AI-05`)

public enum AITaskExecutionStatus: String, Equatable, Sendable {
    case idle
    case running
    case needsInput
    case completed
    case failed
}

public struct AIToolTraceItem: Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var summary: String
    public var outputPreview: String
    public var isFinished: Bool
    public var isError: Bool

    public init(
        id: String,
        name: String,
        summary: String,
        outputPreview: String = "",
        isFinished: Bool = false,
        isError: Bool = false
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.outputPreview = outputPreview
        self.isFinished = isFinished
        self.isError = isError
    }
}

public struct AITaskMessage: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let role: String // "user" | "assistant"
    public var markdown: String
    /// Full expanded prompt sent to the model (including `@Card` / clipboard / `/slash` context) so Turn 2+
    /// Direct API replay preserves Turn 1 context while `markdown` stays clean in the chat UI.
    public var modelPrompt: String?
    public var thinkingText: String
    public var thinkingDurationSeconds: Double?
    public var isThinkingComplete: Bool
    public var toolCalls: [AIToolTraceItem]
    public var attachedFilePaths: [String]
    public var timestamp: Date

    public init(
        id: UUID = UUID(),
        role: String,
        markdown: String,
        modelPrompt: String? = nil,
        thinkingText: String = "",
        thinkingDurationSeconds: Double? = nil,
        isThinkingComplete: Bool = false,
        toolCalls: [AIToolTraceItem] = [],
        attachedFilePaths: [String] = [],
        timestamp: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.markdown = markdown
        self.modelPrompt = modelPrompt
        self.thinkingText = thinkingText
        self.thinkingDurationSeconds = thinkingDurationSeconds
        self.isThinkingComplete = isThinkingComplete
        self.toolCalls = toolCalls
        self.attachedFilePaths = attachedFilePaths
        self.timestamp = timestamp
    }
}

public struct AITaskRunState: Equatable, Sendable {
    public var status: AITaskExecutionStatus = .idle
    public var sessionId: String? = nil
    /// Canonical provider ID that created `sessionId` so switching providers mid-thread never passes a foreign session ID.
    public var sessionProviderId: String? = nil
    public var messages: [AITaskMessage] = []
    /// FIFO queue of pending tool-permission approval requests so parallel tool calls (e.g. multiple WebSearches)
    /// NEVER overwrite earlier pending requests.
    public var pendingApprovals: [PendingApprovalRequest] = []
    /// Convenience view of the oldest pending approval request at the front of `pendingApprovals`.
    public var pendingApproval: PendingApprovalRequest? {
        get { pendingApprovals.first }
        set {
            if let req = newValue {
                pendingApprovals = [req]
            } else {
                pendingApprovals.removeAll()
            }
        }
    }
    public var contextUsage: AIContextUsage = AIContextUsage()
    public var currentGitBranch: String? = nil
    public var sessionSlashCommands: [String] = []
    public var resolvedModelName: String? = nil
    public var rawLines: [String] = []
    /// Monotonic index of `rawLines[0]` so SwiftUI log lists keep stable row IDs after ring-buffer trimming.
    public var rawLineBaseOffset: Int = 0
    public var worktree: ManagedWorktreeInfo? = nil
    public var effectiveWorkingDirectory: String = ""
    public var errorMessage: String? = nil
    public var hasUnreadResult: Bool = false
    public var statusSubtitle: String = ""
    public var lastCompletedMarkdown: String = ""
    public var originatingExternalPid: pid_t? = nil
    public var startedAt: Date? = nil
    public var completedAt: Date? = nil

    public static let maxRawLines = 4_000
}

/// Evaluates the `OQ-AI-05` strict app-switch Auto-Paste abort guard.
public enum AITaskAutoPasteGuard {
    public static func shouldPerformSyntheticAutoPaste(
        originatingExternalPid: pid_t?,
        currentFrontmostPid: pid_t?,
        ownProcessPid: pid_t = ProcessInfo.processInfo.processIdentifier
    ) -> Bool {
        guard let origin = originatingExternalPid, origin > 0, origin != ownProcessPid else {
            return false
        }
        guard let current = currentFrontmostPid, current > 0 else {
            return false
        }
        return current == origin
    }
}

/// Lock-protected FIFO mailbox bridging off-main-actor stream threads to `@MainActor` in exact arrival order.
/// Coalesces high-frequency text/thinking/raw deltas at 60 Hz (`16 ms`) while immediately waking `@MainActor`
/// for structural events (approvals, tool calls, usage updates, completion/failure) — eliminating Task storms
/// and guaranteeing events never overtake one another.
private final class AIStreamEventMailbox: @unchecked Sendable {
    struct Envelope: Sendable {
        let cardId: UUID
        let runGeneration: UInt64
        let cardTitle: String
        let payload: AITaskPayload
        let event: AIStreamEvent
    }

    private let lock = NSLock()
    private var queue: [Envelope] = []
    private var drainScheduled = false
    private var urgentScheduled = false

    enum ScheduleKind {
        case none
        case coalesced
        case immediate
    }

    func push(_ envelope: Envelope, isUrgent: Bool) -> ScheduleKind {
        lock.lock()
        defer { lock.unlock() }
        queue.append(envelope)
        if isUrgent {
            if urgentScheduled { return .none }
            urgentScheduled = true
            drainScheduled = true
            return .immediate
        }
        if drainScheduled { return .none }
        drainScheduled = true
        return .coalesced
    }

    func drainAll() -> [Envelope] {
        lock.lock()
        defer { lock.unlock() }
        drainScheduled = false
        urgentScheduled = false
        guard !queue.isEmpty else { return [] }
        let drained = queue
        queue.removeAll(keepingCapacity: true)
        return drained
    }

    func removeAll(for cardId: UUID) {
        lock.lock()
        defer { lock.unlock() }
        queue.removeAll { $0.cardId == cardId }
    }

    func removeAll() {
        lock.lock()
        defer { lock.unlock() }
        queue.removeAll(keepingCapacity: false)
        drainScheduled = false
        urgentScheduled = false
    }
}

/// Owns live execution, streaming output, FIFO parallel permission approvals, OS notifications,
/// Git worktree/branch tracking, and `@AITask` output snapshots for ALL unified `AI Task` and `AI Chat` cards (`EXP07`).
@MainActor
@Observable
public final class AITaskSessionManager {
    public private(set) var statesByCardId: [UUID: AITaskRunState] = [:]
    public var openResultWindowCardId: UUID? = nil

    @ObservationIgnored public let registry: AIAgentRegistry
    @ObservationIgnored public let worktreeManager: GitWorktreeManager
    @ObservationIgnored private weak var runtimeRegistry: ActiveCardRuntimeRegistry?
    @ObservationIgnored private var activeHandlesByCardId: [UUID: ActiveAITaskHandle] = [:]
    @ObservationIgnored private var launchTasksByCardId: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var branchTasksByCardId: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var runGenerationByCardId: [UUID: UInt64] = [:]
    @ObservationIgnored private var needsParagraphBreakByCardId: Set<UUID> = []
    @ObservationIgnored private var userResetCardIds: Set<UUID> = []
    @ObservationIgnored private var thinkingStartedAtByCardId: [UUID: ContinuousClock.Instant] = [:]
    @ObservationIgnored private let eventMailbox = AIStreamEventMailbox()
    @ObservationIgnored private var coalescedDrainTask: Task<Void, Never>?
    @ObservationIgnored public var onAutoCopyOrPasteResult: ((_ cardTitle: String, _ finalMarkdown: String, _ shouldAutoPaste: Bool) -> Void)?
    @ObservationIgnored public var onShowToast: ((_ message: String) -> Void)?
    @ObservationIgnored public var onNotificationOpenCard: ((_ cardId: UUID) -> Void)?

    public init(
        registry: AIAgentRegistry,
        worktreeManager: GitWorktreeManager = GitWorktreeManager(),
        runtimeRegistry: ActiveCardRuntimeRegistry? = nil
    ) {
        self.registry = registry
        self.worktreeManager = worktreeManager
        self.runtimeRegistry = runtimeRegistry
    }

    public func bindRuntimeRegistry(_ registry: ActiveCardRuntimeRegistry) {
        self.runtimeRegistry = registry
    }

    public func state(for cardId: UUID) -> AITaskRunState {
        statesByCardId[cardId] ?? AITaskRunState()
    }

    /// Resolves either an `AI Task` or `AI Chat` card into one canonical `AITaskPayload`.
    public static func unifiedPayload(for card: Card) -> AITaskPayload {
        if let task = card.typePayload.aiTaskPayload {
            return task
        }
        if let chat = card.typePayload.aiChatPayload {
            return chat.asUnifiedTaskPayload()
        }
        return AITaskPayload()
    }

    /// Snapshot of latest completed clean Markdown answers for downstream `@AITask` references (`EXP09`).
    public func snapshotCompletedOutputs() -> [UUID: String] {
        var out: [UUID: String] = [:]
        for (id, st) in statesByCardId where !st.lastCompletedMarkdown.isEmpty {
            out[id] = st.lastCompletedMarkdown
        }
        return out
    }

    public func openResultWindow(for cardId: UUID) {
        openResultWindowCardId = cardId
        if var st = statesByCardId[cardId], st.hasUnreadResult {
            st.hasUnreadResult = false
            statesByCardId[cardId] = st
            syncRuntimeBadge(for: cardId, state: st)
        }
    }

    /// True when opening an `AI Chat` card should auto-send its configured `initialPrompt`
    /// (empty idle thread that was NOT explicitly cleared via "New Chat" in this session).
    public func shouldAutoSendInitialPrompt(for cardId: UUID) -> Bool {
        let st = statesByCardId[cardId] ?? AITaskRunState()
        return st.messages.isEmpty && st.status == .idle && !userResetCardIds.contains(cardId)
    }

    /// Opens an interactive `AI Chat` (or ready-to-chat `AI Task`) card directly inside the unified Native AI Chat window.
    public func openChatSession(
        for card: Card,
        workingDirectoryOverride: String? = nil,
        renderedInitialPrompt: String? = nil
    ) {
        let payload = Self.unifiedPayload(for: card)
        var st = statesByCardId[card.id] ?? AITaskRunState()
        let baseDir = st.worktree?.worktreePath ?? (workingDirectoryOverride ?? payload.workingDirectory)
        let expanded = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (baseDir as NSString).expandingTildeInPath
        st.effectiveWorkingDirectory = expanded
        st.hasUnreadResult = false
        statesByCardId[card.id] = st
        openResultWindowCardId = card.id
        syncRuntimeBadge(for: card.id, state: st)
        refreshGitBranch(for: card.id, directory: expanded)

        // If this is a fresh AI Chat card with a configured initial prompt, start it automatically
        // (unless the user explicitly clicked "New Chat" to clear the thread in this session).
        if card.cardType == .aiChat, shouldAutoSendInitialPrompt(for: card.id) {
            let initial = (renderedInitialPrompt ?? card.typePayload.aiChatPayload?.initialPrompt ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !initial.isEmpty {
                sendFollowUp(card: card, text: initial, workingDirectoryOverride: workingDirectoryOverride)
            }
        }
    }

    public func closeResultWindow() {
        openResultWindowCardId = nil
    }

    /// Clears any cached CLI session ID for `cardId` (called when switching AI provider mid-conversation
    /// so we never pass e.g. a Claude Code session UUID to Codex or Gemini CLI).
    public func clearSessionId(for cardId: UUID) {
        if var st = statesByCardId[cardId], st.sessionId != nil || st.sessionProviderId != nil {
            st.sessionId = nil
            st.sessionProviderId = nil
            statesByCardId[cardId] = st
        }
    }

    /// Immediately reflects a user's folder switch in the live AI window when no isolated worktree is active.
    public func updateEffectiveWorkingDirectory(for cardId: UUID, directory: String) {
        let expanded = directory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (directory as NSString).expandingTildeInPath
        if var st = statesByCardId[cardId] {
            guard st.worktree == nil else { return }
            if st.effectiveWorkingDirectory != expanded {
                st.effectiveWorkingDirectory = expanded
                // Never resume a CLI session scoped to a different project directory.
                st.sessionId = nil
                st.sessionProviderId = nil
                statesByCardId[cardId] = st
            }
        } else {
            var fresh = AITaskRunState()
            fresh.effectiveWorkingDirectory = expanded
            statesByCardId[cardId] = fresh
        }
        refreshGitBranch(for: cardId, directory: expanded)
    }

    /// Resets the conversation history and context usage for `cardId` while keeping the chat window open.
    public func resetSession(for cardId: UUID, workingDirectory: String? = nil) {
        stopRun(cardId: cardId)
        userResetCardIds.insert(cardId)
        var fresh = AITaskRunState()
        if let dir = workingDirectory ?? statesByCardId[cardId]?.effectiveWorkingDirectory, !dir.isEmpty {
            fresh.effectiveWorkingDirectory = (dir as NSString).expandingTildeInPath
            fresh.currentGitBranch = statesByCardId[cardId]?.currentGitBranch
        }
        fresh.worktree = statesByCardId[cardId]?.worktree
        statesByCardId[cardId] = fresh
        syncRuntimeBadge(for: cardId, state: fresh)
    }

    /// Retries the most recent user turn after a failed or stopped run without duplicating the user bubble or attachments.
    public func retryLastTurn(card: Card, workingDirectoryOverride: String? = nil) {
        guard var st = statesByCardId[card.id], st.status != .running && st.status != .needsInput else { return }
        guard let lastUserIdx = st.messages.lastIndex(where: { $0.role == "user" }) else { return }
        let lastUser = st.messages[lastUserIdx]
        // Drop the failed user message (and any empty assistant stub after it) so sendFollowUp re-adds cleanly.
        st.messages.removeSubrange(lastUserIdx..<st.messages.count)
        st.errorMessage = nil
        st.status = .idle
        statesByCardId[card.id] = st
        sendFollowUp(
            card: card,
            text: lastUser.markdown,
            attachedFilePaths: lastUser.attachedFilePaths,
            workingDirectoryOverride: workingDirectoryOverride,
            expandedSlashPrompt: lastUser.modelPrompt,
            promptAlreadyIncludesAttachments: lastUser.modelPrompt != nil
        )
    }

    /// Filters empty assistant/user turns and coalesces consecutive same-role turns before calling Direct LLM APIs
    /// (prevents Anthropic HTTP 400 errors after a failed/stopped turn left an empty assistant placeholder).
    public static func sanitizeDirectHistory(_ turns: [DirectChatTurn]) -> [DirectChatTurn] {
        var cleaned: [DirectChatTurn] = []
        for turn in turns {
            let trimmed = turn.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty || !turn.attachedFilePaths.isEmpty else { continue }
            if let last = cleaned.last, last.role == turn.role {
                let mergedText = [last.content, turn.content]
                    .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    .joined(separator: "\n\n")
                cleaned[cleaned.count - 1] = DirectChatTurn(
                    role: last.role,
                    content: mergedText,
                    attachedFilePaths: last.attachedFilePaths + turn.attachedFilePaths
                )
            } else {
                cleaned.append(turn)
            }
        }
        return cleaned
    }

    private func pruneTrailingEmptyAssistantMessage(in state: inout AITaskRunState) {
        if let last = state.messages.last,
           last.role == "assistant",
           last.markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           last.thinkingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           last.toolCalls.isEmpty {
            state.messages.removeLast()
        }
    }

    public func refreshGitBranch(for cardId: UUID, directory: String) {
        branchTasksByCardId[cardId]?.cancel()
        let expanded = directory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (directory as NSString).expandingTildeInPath
        branchTasksByCardId[cardId] = Task { @MainActor [weak self] in
            guard let self else { return }
            let branch = await self.worktreeManager.currentBranch(in: expanded)
            guard !Task.isCancelled else { return }
            if var st = self.statesByCardId[cardId] {
                if st.currentGitBranch != branch {
                    st.currentGitBranch = branch
                    self.statesByCardId[cardId] = st
                }
            }
        }
    }

    /// Starts a fresh AI Task run with the fully resolved prompt (post `@` reference & `{{placeholder}}` resolution).
    public func startRun(
        card: Card,
        resolvedPrompt: String,
        workingDirectoryOverride: String? = nil,
        originatingExternalPid: pid_t? = nil
    ) {
        let payload = Self.unifiedPayload(for: card)

        if let existing = statesByCardId[card.id], existing.status == .running || existing.status == .needsInput {
            openResultWindow(for: card.id)
            return
        }

        var st = statesByCardId[card.id] ?? AITaskRunState()
        userResetCardIds.remove(card.id)
        let nextGen = (runGenerationByCardId[card.id] ?? 0) &+ 1
        runGenerationByCardId[card.id] = nextGen
        needsParagraphBreakByCardId.remove(card.id)
        thinkingStartedAtByCardId.removeValue(forKey: card.id)
        eventMailbox.removeAll(for: card.id)
        if payload.worktreeMode == .direct {
            st.worktree = nil
        }
        let baseDir = workingDirectoryOverride ?? payload.workingDirectory
        st.effectiveWorkingDirectory = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (baseDir as NSString).expandingTildeInPath
        st.status = .running
        st.pendingApprovals = []
        st.contextUsage = AIContextUsage()
        st.errorMessage = nil
        st.hasUnreadResult = false
        st.statusSubtitle = payload.worktreeMode == .isolatedWorktree ? "Preparing worktree…" : "Running…"
        st.originatingExternalPid = originatingExternalPid
        st.startedAt = Date()
        st.completedAt = nil
        st.sessionId = nil
        st.sessionProviderId = nil
        st.messages = [
            AITaskMessage(role: "user", markdown: resolvedPrompt, modelPrompt: resolvedPrompt),
            AITaskMessage(role: "assistant", markdown: "")
        ]
        st.rawLines = []
        st.rawLineBaseOffset = 0
        statesByCardId[card.id] = st
        syncRuntimeBadge(for: card.id, state: st)
        refreshGitBranch(for: card.id, directory: st.effectiveWorkingDirectory)

        if payload.deliveryMode == .openWindowLive {
            openResultWindowCardId = card.id
        }

        if payload.notifyMode != .off {
            requestNotificationAuthorizationIfAvailable()
        }

        launchExecution(
            card: card,
            payload: payload,
            promptText: resolvedPrompt,
            workingDirectoryOverride: workingDirectoryOverride,
            isFollowUp: false,
            runGeneration: nextGen
        )
    }

    /// Sends a follow-up (or initial chat) turn resuming the exact same live session / worktree!
    public func sendFollowUp(
        card: Card,
        text: String,
        attachedFilePaths: [String] = [],
        workingDirectoryOverride: String? = nil,
        expandedSlashPrompt: String? = nil,
        promptAlreadyIncludesAttachments: Bool = false
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachedFilePaths.isEmpty else { return }

        // Handle universal instant client-side slash commands before launching a subprocess
        let lowerTrimmed = trimmed.lowercased()
        if lowerTrimmed == "/clear" || lowerTrimmed == "/new" {
            resetSession(for: card.id, workingDirectory: workingDirectoryOverride)
            onShowToast?("Started a fresh session")
            return
        }

        let payload = Self.unifiedPayload(for: card)
        var st = statesByCardId[card.id] ?? AITaskRunState()
        guard st.status != .running && st.status != .needsInput else { return }

        if lowerTrimmed == "/cost" || lowerTrimmed == "/context" {
            let cap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
            let usage = st.contextUsage
            let maxWin = usage.effectiveContextWindow(defaultWindow: cap.defaultContextWindowTokens)
            let pct = Int((usage.usageFraction(defaultWindow: maxWin) * 100).rounded())
            let summary = """
            **Context Window Usage**
            - Input tokens: `\(usage.inputTokens)` (cached: `\(usage.cachedInputTokens)`)
            - Output tokens: `\(usage.outputTokens)`
            - Total: `\(AIContextUsage.formatCompactTokens(usage.totalTokens))` / `\(AIContextUsage.formatCompactTokens(maxWin))` (`\(pct)%`)
            """
            st.messages.append(AITaskMessage(role: "user", markdown: trimmed))
            st.messages.append(AITaskMessage(role: "assistant", markdown: summary))
            statesByCardId[card.id] = st
            return
        }

        userResetCardIds.remove(card.id)
        let nextGen = (runGenerationByCardId[card.id] ?? 0) &+ 1
        runGenerationByCardId[card.id] = nextGen
        needsParagraphBreakByCardId.remove(card.id)
        thinkingStartedAtByCardId.removeValue(forKey: card.id)
        eventMailbox.removeAll(for: card.id)
        if payload.worktreeMode == .direct {
            st.worktree = nil
        }
        let baseDir = st.worktree?.worktreePath ?? (workingDirectoryOverride ?? payload.workingDirectory)
        st.effectiveWorkingDirectory = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (baseDir as NSString).expandingTildeInPath
        let effectiveText = expandedSlashPrompt ?? trimmed
        let promptForModel: String = {
            guard !attachedFilePaths.isEmpty, !promptAlreadyIncludesAttachments else { return effectiveText }
            let fileSection = attachedFilePaths.map { "- \($0)" }.joined(separator: "\n")
            if effectiveText.isEmpty {
                return "Attached files:\n\(fileSection)"
            }
            return "\(effectiveText)\n\nAttached files:\n\(fileSection)"
        }()
        let hasPriorTurns = !st.messages.isEmpty
        st.status = .running
        st.pendingApprovals = []
        st.errorMessage = nil
        st.hasUnreadResult = false
        // Follow-up turns inside the chat window must never auto-paste back into a previous external app.
        st.originatingExternalPid = nil
        st.contextUsage.outputTokens = 0
        st.statusSubtitle = hasPriorTurns ? "Continuing…" : "Running…"
        st.messages.append(AITaskMessage(
            role: "user",
            markdown: trimmed,
            modelPrompt: promptForModel,
            attachedFilePaths: attachedFilePaths
        ))
        st.messages.append(AITaskMessage(role: "assistant", markdown: ""))
        statesByCardId[card.id] = st
        syncRuntimeBadge(for: card.id, state: st)
        refreshGitBranch(for: card.id, directory: st.effectiveWorkingDirectory)

        launchExecution(
            card: card,
            payload: payload,
            promptText: promptForModel,
            attachedFilePaths: attachedFilePaths,
            workingDirectoryOverride: workingDirectoryOverride,
            isFollowUp: hasPriorTurns,
            runGeneration: nextGen
        )
    }

    /// Approves or denies one queued permission request while preserving all other parallel pending requests in FIFO order.
    public func respondToApproval(cardId: UUID, requestId: String, allow: Bool) {
        guard var st = statesByCardId[cardId] else { return }
        guard let idx = st.pendingApprovals.firstIndex(where: { $0.id == requestId }) else { return }
        let removed = st.pendingApprovals.remove(at: idx)

        if st.pendingApprovals.isEmpty {
            st.status = .running
            st.statusSubtitle = allow ? "Approved — running…" : "Denied — continuing…"
        } else {
            st.status = .needsInput
            let nextReq = st.pendingApprovals[0]
            st.statusSubtitle = "Needs approval (\(st.pendingApprovals.count) pending): \(nextReq.toolName)"
        }
        statesByCardId[cardId] = st
        syncRuntimeBadge(for: cardId, state: st)

        if let handle = activeHandlesByCardId[cardId] {
            Task {
                await handle.sendApprovalResponse(
                    requestId: removed.id,
                    allow: allow,
                    rawInputJSON: removed.rawInputJSON
                )
            }
        }
    }

    /// Approves or denies EVERY currently queued parallel permission request in exact FIFO order.
    public func respondToAllApprovals(cardId: UUID, allow: Bool) {
        guard var st = statesByCardId[cardId], !st.pendingApprovals.isEmpty else { return }
        let queued = st.pendingApprovals
        st.pendingApprovals = []
        st.status = .running
        st.statusSubtitle = allow
            ? "Approved \(queued.count) \(queued.count == 1 ? "request" : "requests") — running…"
            : "Denied \(queued.count) \(queued.count == 1 ? "request" : "requests") — continuing…"
        statesByCardId[cardId] = st
        syncRuntimeBadge(for: cardId, state: st)

        if let handle = activeHandlesByCardId[cardId] {
            Task {
                for req in queued {
                    await handle.sendApprovalResponse(
                        requestId: req.id,
                        allow: allow,
                        rawInputJSON: req.rawInputJSON
                    )
                }
            }
        }
    }

    public func stopRun(cardId: UUID) {
        runGenerationByCardId[cardId] = (runGenerationByCardId[cardId] ?? 0) &+ 1
        needsParagraphBreakByCardId.remove(cardId)
        launchTasksByCardId.removeValue(forKey: cardId)?.cancel()
        eventMailbox.removeAll(for: cardId)
        if let handle = activeHandlesByCardId.removeValue(forKey: cardId) {
            Task { await handle.cancel() }
        }
        if var st = statesByCardId[cardId] {
            finalizeThinkingIfActive(for: cardId, state: &st)
            reconcileUnfinishedToolCalls(in: &st, markAsError: false, defaultNote: "Stopped")
            pruneTrailingEmptyAssistantMessage(in: &st)
            st.status = .idle
            st.pendingApprovals = []
            st.statusSubtitle = "Stopped"
            statesByCardId[cardId] = st
            syncRuntimeBadge(for: cardId, state: st)
        }
    }

    /// Stops any active run and evicts all in-memory state, logs, branch tasks, and open windows for a deleted card.
    public func evictCardState(for cardId: UUID) {
        stopRun(cardId: cardId)
        branchTasksByCardId.removeValue(forKey: cardId)?.cancel()
        statesByCardId.removeValue(forKey: cardId)
        runGenerationByCardId.removeValue(forKey: cardId)
        runtimeRegistry?.clearState(for: cardId)
        if openResultWindowCardId == cardId {
            openResultWindowCardId = nil
        }
    }

    public func inspectWorktreeForCleanup(cardId: UUID) async -> (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus)? {
        guard let info = statesByCardId[cardId]?.worktree else { return nil }
        let status = await worktreeManager.inspectStatus(of: info)
        return (info, status)
    }

    public func cleanUp(cardId: UUID, forceDeleteWorktree: Bool = false, keepBranch: Bool = false) async {
        stopRun(cardId: cardId)
        branchTasksByCardId.removeValue(forKey: cardId)?.cancel()
        if let info = statesByCardId[cardId]?.worktree {
            do {
                try await worktreeManager.removeWorktree(info, force: forceDeleteWorktree, keepBranch: keepBranch)
            } catch {
                onShowToast?("Could not remove worktree: \(error.localizedDescription)")
            }
        }
        statesByCardId.removeValue(forKey: cardId)
        runtimeRegistry?.clearState(for: cardId)
        if openResultWindowCardId == cardId {
            openResultWindowCardId = nil
        }
    }

    public func terminateAll() {
        coalescedDrainTask?.cancel()
        coalescedDrainTask = nil
        eventMailbox.removeAll()
        needsParagraphBreakByCardId.removeAll()
        for cardId in runGenerationByCardId.keys {
            runGenerationByCardId[cardId] = (runGenerationByCardId[cardId] ?? 0) &+ 1
        }
        for task in launchTasksByCardId.values { task.cancel() }
        launchTasksByCardId.removeAll()
        for task in branchTasksByCardId.values { task.cancel() }
        branchTasksByCardId.removeAll()
        for handle in activeHandlesByCardId.values {
            handle.terminateImmediately()
        }
        activeHandlesByCardId.removeAll()
    }

    // MARK: - Single-FIFO Lock-Protected Stream Dispatcher (60 Hz Coalescing + Zero Reordering)

    nonisolated private func receiveBackgroundEvent(
        _ event: AIStreamEvent,
        cardId: UUID,
        runGeneration: UInt64,
        cardTitle: String,
        payload: AITaskPayload
    ) {
        let isUrgent: Bool
        switch event {
        case .assistantTextDelta, .thinkingDelta, .rawLine:
            isUrgent = false
        default:
            isUrgent = true
        }
        let schedule = eventMailbox.push(
            AIStreamEventMailbox.Envelope(
                cardId: cardId,
                runGeneration: runGeneration,
                cardTitle: cardTitle,
                payload: payload,
                event: event
            ),
            isUrgent: isUrgent
        )
        switch schedule {
        case .none:
            return
        case .immediate:
            Task { @MainActor [weak self] in
                self?.drainMailboxOnMainActor()
            }
        case .coalesced:
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedMailboxDrain()
            }
        }
    }

    private func scheduleCoalescedMailboxDrain() {
        guard coalescedDrainTask == nil else { return }
        coalescedDrainTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 16_000_000) // ~60 Hz UI cadence
            guard let self, !Task.isCancelled else { return }
            self.coalescedDrainTask = nil
            self.drainMailboxOnMainActor()
        }
    }

    private func drainMailboxOnMainActor() {
        coalescedDrainTask?.cancel()
        coalescedDrainTask = nil
        let batch = eventMailbox.drainAll()
        guard !batch.isEmpty else { return }

        // Apply in strict FIFO arrival order while coalescing ALL events per card into ONE
        // `statesByCardId[cardId]` write per 60 Hz tick (preventing O(events) `@Observable` copies).
        var workingStates: [UUID: AITaskRunState] = [:]
        var touchedCardIds: [UUID] = []
        var touchedSet = Set<UUID>()
        var dirtyBadgeCardIds = Set<UUID>()

        for env in batch {
            guard runGenerationByCardId[env.cardId] == env.runGeneration else { continue }
            if workingStates[env.cardId] == nil {
                guard let existing = statesByCardId[env.cardId] else { continue }
                workingStates[env.cardId] = existing
                if touchedSet.insert(env.cardId).inserted {
                    touchedCardIds.append(env.cardId)
                }
            }
            guard var st = workingStates[env.cardId] else { continue }
            let changedStatus = applyStreamEventMutating(
                env.event,
                state: &st,
                for: env.cardId,
                cardTitle: env.cardTitle,
                payload: env.payload
            )
            workingStates[env.cardId] = st
            if changedStatus {
                dirtyBadgeCardIds.insert(env.cardId)
            }
        }
        for cid in touchedCardIds {
            if let finalState = workingStates[cid] {
                statesByCardId[cid] = finalState
            }
        }
        for cid in dirtyBadgeCardIds {
            if let st = statesByCardId[cid] {
                syncRuntimeBadge(for: cid, state: st)
            }
        }
    }

    private func markThinkingStartedIfNeeded(for cardId: UUID) {
        if thinkingStartedAtByCardId[cardId] == nil {
            thinkingStartedAtByCardId[cardId] = ContinuousClock.now
        }
    }

    private func finalizeThinkingIfActive(for cardId: UUID, state: inout AITaskRunState) {
        guard !state.messages.isEmpty else { return }
        let lastIdx = state.messages.count - 1
        guard state.messages[lastIdx].role == "assistant", !state.messages[lastIdx].thinkingText.isEmpty else {
            thinkingStartedAtByCardId.removeValue(forKey: cardId)
            return
        }
        if !state.messages[lastIdx].isThinkingComplete {
            if let started = thinkingStartedAtByCardId.removeValue(forKey: cardId) {
                let elapsed = started.duration(to: ContinuousClock.now)
                let secs = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                state.messages[lastIdx].thinkingDurationSeconds = max(0.1, secs)
            }
            state.messages[lastIdx].isThinkingComplete = true
        }
    }

    private func reconcileUnfinishedToolCalls(in state: inout AITaskRunState, markAsError: Bool, defaultNote: String) {
        for mIdx in state.messages.indices where state.messages[mIdx].role == "assistant" {
            for tIdx in state.messages[mIdx].toolCalls.indices where !state.messages[mIdx].toolCalls[tIdx].isFinished {
                state.messages[mIdx].toolCalls[tIdx].isFinished = true
                if markAsError {
                    state.messages[mIdx].toolCalls[tIdx].isError = true
                }
                if state.messages[mIdx].toolCalls[tIdx].outputPreview.isEmpty {
                    state.messages[mIdx].toolCalls[tIdx].outputPreview = defaultNote
                }
            }
        }
    }

    /// Directly applies a normalized stream event (public for unit tests `EXP-AI-STREAM-ADAPTER`).
    public func applyStreamEvent(
        _ event: AIStreamEvent,
        for cardId: UUID,
        cardTitle: String,
        payload: AITaskPayload
    ) {
        guard var st = statesByCardId[cardId] else { return }
        let changedStatus = applyStreamEventMutating(event, state: &st, for: cardId, cardTitle: cardTitle, payload: payload)
        statesByCardId[cardId] = st
        if changedStatus {
            syncRuntimeBadge(for: cardId, state: st)
        }
    }

    /// Mutates a local `AITaskRunState` copy in place so batch drains only publish to `@Observable` once per card.
    /// Returns `true` when runtime badge status may have changed.
    private func applyStreamEventMutating(
        _ event: AIStreamEvent,
        state st: inout AITaskRunState,
        for cardId: UUID,
        cardTitle: String,
        payload: AITaskPayload
    ) -> Bool {
        var badgeMayChange = false

        switch event {
        case .sessionStarted(let sid):
            st.sessionId = sid
            st.sessionProviderId = canonicalizeAIProviderId(payload.providerId)

        case .sessionCapabilities(let slashCommands, let model):
            if !slashCommands.isEmpty {
                st.sessionSlashCommands = slashCommands
            }
            if let model, !model.isEmpty {
                st.resolvedModelName = model
            }

        case .usageUpdated(let deltaUsage):
            if deltaUsage.inputTokens > 0 || deltaUsage.cachedInputTokens > 0 {
                st.contextUsage.inputTokens = deltaUsage.inputTokens
                st.contextUsage.cachedInputTokens = deltaUsage.cachedInputTokens
            }
            if deltaUsage.outputTokens > 0 {
                st.contextUsage.outputTokens = max(st.contextUsage.outputTokens, deltaUsage.outputTokens)
            }
            if deltaUsage.contextWindowTokens > 0 {
                st.contextUsage.contextWindowTokens = deltaUsage.contextWindowTokens
            }

        case .rawLine(let line):
            st.rawLines.append(line)
            if st.rawLines.count > AITaskRunState.maxRawLines {
                let overflow = st.rawLines.count - AITaskRunState.maxRawLines
                st.rawLines.removeFirst(overflow)
                st.rawLineBaseOffset += overflow
            }

        case .thinkingDelta(let delta):
            ensureAssistantMessageExists(&st)
            markThinkingStartedIfNeeded(for: cardId)
            st.messages[st.messages.count - 1].thinkingText += delta
            st.messages[st.messages.count - 1].isThinkingComplete = false
            st.statusSubtitle = "Thinking…"

        case .toolCallStarted(let id, let name, let summary):
            ensureAssistantMessageExists(&st)
            finalizeThinkingIfActive(for: cardId, state: &st)
            if !st.messages[st.messages.count - 1].markdown.isEmpty {
                needsParagraphBreakByCardId.insert(cardId)
            }
            if !st.messages[st.messages.count - 1].toolCalls.contains(where: { $0.id == id }) {
                st.messages[st.messages.count - 1].toolCalls.append(
                    AIToolTraceItem(id: id, name: name, summary: summary)
                )
            }
            st.statusSubtitle = "Using \(name)…"

        case .toolCallFinished(let id, let outputPreview, let isError):
            ensureAssistantMessageExists(&st)
            let lastIdx = st.messages.count - 1
            if !st.messages[lastIdx].markdown.isEmpty {
                needsParagraphBreakByCardId.insert(cardId)
            }
            if let tIdx = st.messages[lastIdx].toolCalls.firstIndex(where: { $0.id == id }) {
                st.messages[lastIdx].toolCalls[tIdx].outputPreview = outputPreview
                st.messages[lastIdx].toolCalls[tIdx].isFinished = true
                st.messages[lastIdx].toolCalls[tIdx].isError = isError
            }

        case .assistantTextDelta(let delta):
            ensureAssistantMessageExists(&st)
            finalizeThinkingIfActive(for: cardId, state: &st)
            let lastIdx = st.messages.count - 1
            if needsParagraphBreakByCardId.remove(cardId) != nil,
               !st.messages[lastIdx].markdown.isEmpty,
               !st.messages[lastIdx].markdown.hasSuffix("\n"),
               !delta.hasPrefix("\n") {
                st.messages[lastIdx].markdown += "\n\n"
            }
            st.messages[lastIdx].markdown += delta
            st.statusSubtitle = "Writing answer…"

        case .permissionRequested(let req):
            // Append to FIFO queue (dedup by requestId) so simultaneous parallel tool calls NEVER overwrite one another!
            if !st.pendingApprovals.contains(where: { $0.id == req.id }) {
                st.pendingApprovals.append(req)
            }
            let wasAlreadyNeedsInput = (st.status == .needsInput)
            st.status = .needsInput
            badgeMayChange = true
            let pendingCount = st.pendingApprovals.count
            st.statusSubtitle = pendingCount > 1
                ? "Needs approval (\(pendingCount) pending): \(st.pendingApprovals[0].toolName)"
                : "Needs approval: \(req.toolName)"
            if !wasAlreadyNeedsInput && (payload.notifyMode == .finishedOrInput || payload.notifyMode == .inputOnly) {
                postNotification(
                    cardId: cardId,
                    title: "“\(cardTitle)” needs your approval",
                    body: "Tool: \(req.toolName) — \(req.formattedSummary)"
                )
            }

        case .turnCompleted(let finalMarkdown):
            if let handle = activeHandlesByCardId.removeValue(forKey: cardId) {
                Task { await handle.cancel() }
            }
            ensureAssistantMessageExists(&st)
            finalizeThinkingIfActive(for: cardId, state: &st)
            reconcileUnfinishedToolCalls(in: &st, markAsError: false, defaultNote: "Completed")
            if !finalMarkdown.isEmpty && st.messages[st.messages.count - 1].markdown.isEmpty {
                st.messages[st.messages.count - 1].markdown = finalMarkdown
            }
            let answer = st.messages[st.messages.count - 1].markdown
            st.lastCompletedMarkdown = answer
            st.status = .completed
            st.pendingApprovals = []
            st.completedAt = Date()
            st.statusSubtitle = "Ready"
            st.hasUnreadResult = (openResultWindowCardId != cardId)
            badgeMayChange = true

            if payload.notifyMode == .finishedOrInput {
                let firstLine = answer.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Task completed."
                postNotification(
                    cardId: cardId,
                    title: "“\(cardTitle)” finished",
                    body: String(firstLine.prefix(140))
                )
            }

            if payload.deliveryMode == .autoCopyPaste && !answer.isEmpty {
                let currentPid = NSWorkspace.shared.frontmostApplication?.processIdentifier
                let safeToAutoPaste = AITaskAutoPasteGuard.shouldPerformSyntheticAutoPaste(
                    originatingExternalPid: st.originatingExternalPid,
                    currentFrontmostPid: currentPid
                )
                onAutoCopyOrPasteResult?(cardTitle, answer, safeToAutoPaste)
            }

        case .turnFailed(let err):
            if let handle = activeHandlesByCardId.removeValue(forKey: cardId) {
                Task { await handle.cancel() }
            }
            needsParagraphBreakByCardId.remove(cardId)
            finalizeThinkingIfActive(for: cardId, state: &st)
            reconcileUnfinishedToolCalls(in: &st, markAsError: true, defaultNote: "Interrupted")
            pruneTrailingEmptyAssistantMessage(in: &st)
            st.status = .failed
            st.pendingApprovals = []
            st.errorMessage = err
            st.completedAt = Date()
            st.statusSubtitle = "Failed"
            st.hasUnreadResult = (openResultWindowCardId != cardId)
            badgeMayChange = true
            if payload.notifyMode == .finishedOrInput {
                postNotification(
                    cardId: cardId,
                    title: "“\(cardTitle)” failed",
                    body: String(err.prefix(140))
                )
            }
        }

        return badgeMayChange
    }

    // MARK: - Private Execution Pipeline

    private func launchExecution(
        card: Card,
        payload: AITaskPayload,
        promptText: String,
        attachedFilePaths: [String] = [],
        workingDirectoryOverride: String?,
        isFollowUp: Bool,
        runGeneration: UInt64
    ) {
        let cardId = card.id
        let cardTitle = card.displayTitle
        let providerId = canonicalizeAIProviderId(payload.providerId)

        if providerId.hasPrefix("agent:") {
            #if DIRECT_DISTRIBUTION
            launchTasksByCardId[cardId]?.cancel()
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.launchTasksByCardId.removeValue(forKey: cardId) }

                if self.registry.detectedCLIAgents.isEmpty {
                    await self.registry.refreshAll()
                }
                guard !Task.isCancelled,
                      self.runGenerationByCardId[cardId] == runGeneration,
                      self.statesByCardId[cardId]?.status == .running else { return }
                guard let exePath = self.registry.resolvedExecutablePath(for: providerId) else {
                    self.applyStreamEvent(
                        .turnFailed(errorMessage: "CLI agent for \(providerId) is not installed. Check Settings → AI & Agents."),
                        for: cardId,
                        cardTitle: cardTitle,
                        payload: payload
                    )
                    return
                }

                let baseDir = workingDirectoryOverride ?? payload.workingDirectory
                var effectiveDir = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSHomeDirectory() : baseDir

                // Verify any previously tracked worktree still exists off `@MainActor` before reusing it.
                if payload.worktreeMode == .isolatedWorktree,
                   let existingWT = self.statesByCardId[cardId]?.worktree {
                    let wtPath = existingWT.worktreePath
                    let wtExists = await Task.detached(priority: .utility) {
                        FileManager.default.fileExists(atPath: wtPath)
                    }.value
                    guard !Task.isCancelled,
                          self.runGenerationByCardId[cardId] == runGeneration,
                          self.statesByCardId[cardId]?.status == .running else { return }
                    if !wtExists, var st = self.statesByCardId[cardId] {
                        st.worktree = nil
                        st.sessionId = nil
                        st.sessionProviderId = nil
                        self.statesByCardId[cardId] = st
                    }
                }

                if payload.worktreeMode == .isolatedWorktree && self.statesByCardId[cardId]?.worktree == nil {
                    do {
                        let wt = try await self.worktreeManager.createWorktree(
                            projectDirectory: effectiveDir,
                            cardId: cardId,
                            cardTitle: cardTitle,
                            baseBranch: payload.baseBranch,
                            branchPattern: payload.branchPattern,
                            copyUntrackedEnv: payload.copyUntrackedEnv,
                            setupCommand: payload.setupCommand,
                            pathEntries: self.registry.cachedLoginPathEntries
                        )
                        if Task.isCancelled || self.runGenerationByCardId[cardId] != runGeneration || self.statesByCardId[cardId]?.status != .running {
                            try? await self.worktreeManager.removeWorktree(wt, force: true, keepBranch: false)
                            return
                        }
                        if var st = self.statesByCardId[cardId] {
                            st.worktree = wt
                            st.effectiveWorkingDirectory = wt.worktreePath
                            st.currentGitBranch = wt.branchName
                            st.statusSubtitle = "Running in \(wt.branchName)…"
                            self.statesByCardId[cardId] = st
                        }
                        effectiveDir = wt.worktreePath
                    } catch {
                        if !Task.isCancelled && self.runGenerationByCardId[cardId] == runGeneration {
                            self.applyStreamEvent(.turnFailed(errorMessage: error.localizedDescription), for: cardId, cardTitle: cardTitle, payload: payload)
                        }
                        return
                    }
                } else if payload.worktreeMode == .isolatedWorktree, let existingWT = self.statesByCardId[cardId]?.worktree {
                    effectiveDir = existingWT.worktreePath
                }

                guard !Task.isCancelled,
                      self.runGenerationByCardId[cardId] == runGeneration,
                      self.statesByCardId[cardId]?.status == .running else { return }
                let cachedState = self.statesByCardId[cardId]
                let canResume = isFollowUp
                    && cachedState?.sessionProviderId == providerId
                    && !(cachedState?.sessionId?.isEmpty ?? true)
                let resumeId = canResume ? cachedState?.sessionId : nil
                let pathEntries = self.registry.cachedLoginPathEntries
                let customProfile = self.registry.customProfile(for: providerId)
                let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "webp"]
                let imagePaths = attachedFilePaths.filter { p in
                    imageExts.contains(URL(fileURLWithPath: p).pathExtension.lowercased())
                }

                do {
                    let handle = try AgentHarnessLauncher.launchCLITask(
                        providerId: providerId,
                        modelId: payload.modelId,
                        executablePath: exePath,
                        workingDirectory: effectiveDir,
                        prompt: promptText,
                        systemInstructions: resumeId == nil ? payload.systemInstructions : "",
                        permissionMode: payload.permissionMode,
                        reasoningEffort: payload.reasoningEffort,
                        resumeSessionId: resumeId,
                        imagePaths: imagePaths,
                        pathEntries: pathEntries,
                        customProfile: customProfile,
                        onEvent: { [weak self] ev in
                            self?.receiveBackgroundEvent(
                                ev,
                                cardId: cardId,
                                runGeneration: runGeneration,
                                cardTitle: cardTitle,
                                payload: payload
                            )
                        },
                        onExit: { [weak self] code, stderr in
                            Task { @MainActor [weak self] in
                                guard let self, self.runGenerationByCardId[cardId] == runGeneration else { return }
                                self.drainMailboxOnMainActor()
                                guard let current = self.statesByCardId[cardId] else { return }
                                if current.status == .running || current.status == .needsInput {
                                    if code == 0 {
                                        self.applyStreamEvent(.turnCompleted(finalMarkdown: ""), for: cardId, cardTitle: cardTitle, payload: payload)
                                    } else {
                                        let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                                        self.applyStreamEvent(
                                            .turnFailed(errorMessage: detail.isEmpty ? "Agent exited with code \(code)." : String(detail.prefix(300))),
                                            for: cardId,
                                            cardTitle: cardTitle,
                                            payload: payload
                                        )
                                    }
                                }
                            }
                        }
                    )
                    self.activeHandlesByCardId[cardId] = handle
                } catch {
                    if self.runGenerationByCardId[cardId] == runGeneration {
                        self.applyStreamEvent(.turnFailed(errorMessage: error.localizedDescription), for: cardId, cardTitle: cardTitle, payload: payload)
                    }
                }
            }
            launchTasksByCardId[cardId] = task
            #else
            applyStreamEvent(
                .turnFailed(errorMessage: "CLI subscription agents require Summon Direct. Switch this card to an API Key, Ollama, or Apple Intelligence model to run in the Mac App Store edition."),
                for: cardId,
                cardTitle: cardTitle,
                payload: payload
            )
            #endif
            return
        }

        // Direct API BYOK / Local Ollama / On-Device Apple Intelligence (works in BOTH Mac App Store & Direct!)
        var historyTurns: [DirectChatTurn] = (statesByCardId[cardId]?.messages ?? [])
            .dropLast() // exclude trailing empty assistant placeholder
            .map { msg in
                DirectChatTurn(
                    role: msg.role,
                    content: msg.role == "user" ? (msg.modelPrompt ?? msg.markdown) : msg.markdown,
                    attachedFilePaths: msg.role == "user" ? msg.attachedFilePaths : []
                )
            }
        // Ensure expanded slash-command prompts and attached file paths reach Direct API / Ollama / Apple models
        // instead of only the raw user display text stored in `st.messages`.
        if !promptText.isEmpty || !attachedFilePaths.isEmpty {
            if let lastUserIdx = historyTurns.lastIndex(where: { $0.role == "user" }) {
                historyTurns[lastUserIdx] = DirectChatTurn(
                    role: "user",
                    content: promptText,
                    attachedFilePaths: attachedFilePaths.isEmpty ? historyTurns[lastUserIdx].attachedFilePaths : attachedFilePaths
                )
            } else {
                historyTurns.append(DirectChatTurn(role: "user", content: promptText, attachedFilePaths: attachedFilePaths))
            }
        }
        historyTurns = Self.sanitizeDirectHistory(historyTurns)

        let apiKey = registry.apiKey(for: providerId)
        let handle = DirectLLMStreamClient.startStream(
            providerId: providerId,
            modelId: payload.modelId,
            systemInstructions: payload.systemInstructions,
            history: historyTurns,
            reasoningEffort: payload.reasoningEffort,
            apiKey: apiKey,
            ollamaBaseURL: registry.ollamaBaseURL,
            customOpenAIBaseURL: registry.customOpenAIBaseURL,
            onEvent: { [weak self] ev in
                self?.receiveBackgroundEvent(
                    ev,
                    cardId: cardId,
                    runGeneration: runGeneration,
                    cardTitle: cardTitle,
                    payload: payload
                )
            }
        )
        activeHandlesByCardId[cardId] = handle
    }

    private func ensureAssistantMessageExists(_ state: inout AITaskRunState) {
        if state.messages.last?.role != "assistant" {
            state.messages.append(AITaskMessage(role: "assistant", markdown: ""))
        }
    }

    private func syncRuntimeBadge(for cardId: UUID, state: AITaskRunState) {
        let badge: CardRuntimeBadgeState
        switch state.status {
        case .idle:
            badge = .idle
        case .running:
            badge = .running
        case .needsInput:
            badge = .needsInput
        case .completed, .failed:
            badge = state.hasUnreadResult ? .finishedUnread : .idle
        }
        runtimeRegistry?.setState(badge, for: cardId)
    }

    private func requestNotificationAuthorizationIfAvailable() {
        guard Bundle.main.bundleIdentifier != nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func postNotification(cardId: UUID, title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["cardId": cardId.uuidString]
        let req = UNNotificationRequest(identifier: "summon-ai-\(cardId.uuidString)-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }
}
