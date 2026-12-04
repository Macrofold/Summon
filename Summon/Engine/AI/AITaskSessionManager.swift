import Foundation
import AppKit
import Observation
import UserNotifications

// MARK: - AI Task Live State Models (`EXP07`, `OQ-AI-03`, `OQ-AI-05`)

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
    public var messages: [AITaskMessage] = []
    public var pendingApproval: PendingApprovalRequest? = nil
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
        // Only auto-paste if the user is STILL in the exact same originating external app!
        return current == origin
    }
}

/// Owns live execution, streaming output, permission stalls, OS notifications, Git worktree cleanup,
/// and `@AITask` output snapshots for all `AI Task` cards (`EXP07`).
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
    @ObservationIgnored private var runGenerationByCardId: [UUID: UInt64] = [:]
    @ObservationIgnored private var needsParagraphBreakByCardId: Set<UUID> = []
    @ObservationIgnored private var thinkingStartedAtByCardId: [UUID: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var pendingDeltasByCardId: [UUID: (text: String, thinking: String, rawLines: [String], title: String, payload: AITaskPayload)] = [:]
    @ObservationIgnored private var deltaFlushTask: Task<Void, Never>?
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

    public func closeResultWindow() {
        openResultWindowCardId = nil
    }

    /// Starts a fresh AI Task run with the fully resolved prompt (post `@` reference & `{{placeholder}}` resolution).
    public func startRun(
        card: Card,
        resolvedPrompt: String,
        workingDirectoryOverride: String? = nil,
        originatingExternalPid: pid_t? = nil
    ) {
        let payload = card.typePayload.aiTaskPayload ?? AITaskPayload()

        // Never accidentally spawn a duplicate concurrent run on the same card
        if let existing = statesByCardId[card.id], existing.status == .running || existing.status == .needsInput {
            openResultWindow(for: card.id)
            return
        }

        var st = statesByCardId[card.id] ?? AITaskRunState()
        let nextGen = (runGenerationByCardId[card.id] ?? 0) &+ 1
        runGenerationByCardId[card.id] = nextGen
        needsParagraphBreakByCardId.remove(card.id)
        thinkingStartedAtByCardId.removeValue(forKey: card.id)
        pendingDeltasByCardId.removeValue(forKey: card.id)
        if payload.worktreeMode == .direct {
            st.worktree = nil
        } else if let existingWT = st.worktree, !FileManager.default.fileExists(atPath: existingWT.worktreePath) {
            st.worktree = nil
        }
        let baseDir = workingDirectoryOverride ?? payload.workingDirectory
        st.effectiveWorkingDirectory = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (baseDir as NSString).expandingTildeInPath
        st.status = .running
        st.pendingApproval = nil
        st.errorMessage = nil
        st.hasUnreadResult = false
        st.statusSubtitle = payload.worktreeMode == .isolatedWorktree ? "Preparing worktree…" : "Running…"
        st.originatingExternalPid = originatingExternalPid
        st.startedAt = Date()
        st.completedAt = nil
        st.sessionId = nil
        st.messages = [
            AITaskMessage(role: "user", markdown: resolvedPrompt),
            AITaskMessage(role: "assistant", markdown: "")
        ]
        st.rawLines = []
        st.rawLineBaseOffset = 0
        statesByCardId[card.id] = st
        syncRuntimeBadge(for: card.id, state: st)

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

    /// Sends a follow-up turn resuming the exact same live session / worktree!
    public func sendFollowUp(
        card: Card,
        text: String,
        attachedFilePaths: [String] = [],
        workingDirectoryOverride: String? = nil
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachedFilePaths.isEmpty else { return }
        let payload = card.typePayload.aiTaskPayload ?? AITaskPayload()
        var st = statesByCardId[card.id] ?? AITaskRunState()
        guard st.status != .running && st.status != .needsInput else { return }

        let nextGen = (runGenerationByCardId[card.id] ?? 0) &+ 1
        runGenerationByCardId[card.id] = nextGen
        needsParagraphBreakByCardId.remove(card.id)
        thinkingStartedAtByCardId.removeValue(forKey: card.id)
        pendingDeltasByCardId.removeValue(forKey: card.id)
        if payload.worktreeMode == .direct {
            st.worktree = nil
        } else if let existingWT = st.worktree, !FileManager.default.fileExists(atPath: existingWT.worktreePath) {
            st.worktree = nil
        }
        let baseDir = st.worktree?.worktreePath ?? (workingDirectoryOverride ?? payload.workingDirectory)
        st.effectiveWorkingDirectory = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (baseDir as NSString).expandingTildeInPath
        let promptForModel: String = {
            guard !attachedFilePaths.isEmpty else { return trimmed }
            let fileSection = attachedFilePaths.map { "- \($0)" }.joined(separator: "\n")
            if trimmed.isEmpty {
                return "Attached files:\n\(fileSection)"
            }
            return "\(trimmed)\n\nAttached files:\n\(fileSection)"
        }()
        st.status = .running
        st.pendingApproval = nil
        st.errorMessage = nil
        st.hasUnreadResult = false
        st.statusSubtitle = "Continuing…"
        st.messages.append(AITaskMessage(role: "user", markdown: trimmed, attachedFilePaths: attachedFilePaths))
        st.messages.append(AITaskMessage(role: "assistant", markdown: ""))
        statesByCardId[card.id] = st
        syncRuntimeBadge(for: card.id, state: st)

        launchExecution(
            card: card,
            payload: payload,
            promptText: promptForModel,
            workingDirectoryOverride: workingDirectoryOverride,
            isFollowUp: true,
            runGeneration: nextGen
        )
    }

    public func respondToApproval(cardId: UUID, requestId: String, allow: Bool) {
        guard var st = statesByCardId[cardId] else { return }
        let rawInputJSON = (st.pendingApproval?.id == requestId) ? st.pendingApproval?.rawInputJSON : nil
        st.pendingApproval = nil
        st.status = .running
        st.statusSubtitle = allow ? "Approved — running…" : "Denied — continuing…"
        statesByCardId[cardId] = st
        syncRuntimeBadge(for: cardId, state: st)

        if let handle = activeHandlesByCardId[cardId] {
            Task {
                await handle.sendApprovalResponse(requestId: requestId, allow: allow, rawInputJSON: rawInputJSON)
            }
        }
    }

    public func stopRun(cardId: UUID) {
        runGenerationByCardId[cardId] = (runGenerationByCardId[cardId] ?? 0) &+ 1
        needsParagraphBreakByCardId.remove(cardId)
        launchTasksByCardId.removeValue(forKey: cardId)?.cancel()
        pendingDeltasByCardId.removeValue(forKey: cardId)
        if let handle = activeHandlesByCardId.removeValue(forKey: cardId) {
            Task { await handle.cancel() }
        }
        if var st = statesByCardId[cardId] {
            st.status = .idle
            st.pendingApproval = nil
            st.statusSubtitle = "Stopped"
            statesByCardId[cardId] = st
            syncRuntimeBadge(for: cardId, state: st)
        }
    }

    public func inspectWorktreeForCleanup(cardId: UUID) async -> (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus)? {
        guard let info = statesByCardId[cardId]?.worktree else { return nil }
        let status = await worktreeManager.inspectStatus(of: info)
        return (info, status)
    }

    public func cleanUp(cardId: UUID, forceDeleteWorktree: Bool = false, keepBranch: Bool = false) async {
        stopRun(cardId: cardId)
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
        deltaFlushTask?.cancel()
        deltaFlushTask = nil
        pendingDeltasByCardId.removeAll()
        needsParagraphBreakByCardId.removeAll()
        for cardId in runGenerationByCardId.keys {
            runGenerationByCardId[cardId] = (runGenerationByCardId[cardId] ?? 0) &+ 1
        }
        for task in launchTasksByCardId.values {
            task.cancel()
        }
        launchTasksByCardId.removeAll()
        // Synchronously tear down active CLI process groups so quitting Summon leaves zero orphaned agent trees.
        for handle in activeHandlesByCardId.values {
            handle.terminateImmediately()
        }
        activeHandlesByCardId.removeAll()
    }

    /// Buffers high-frequency streaming deltas (~40 ms) so `@Observable` and SwiftUI Markdown views never re-render O(N^2) per token.
    private func enqueueCoalescedEvent(
        _ event: AIStreamEvent,
        for cardId: UUID,
        cardTitle: String,
        payload: AITaskPayload
    ) {
        switch event {
        case .assistantTextDelta(let delta):
            var entry = pendingDeltasByCardId[cardId] ?? ("", "", [], cardTitle, payload)
            entry.text += delta
            pendingDeltasByCardId[cardId] = entry
            scheduleDeltaFlushIfNeeded()
        case .thinkingDelta(let delta):
            var entry = pendingDeltasByCardId[cardId] ?? ("", "", [], cardTitle, payload)
            entry.thinking += delta
            pendingDeltasByCardId[cardId] = entry
            scheduleDeltaFlushIfNeeded()
        case .rawLine(let line):
            var entry = pendingDeltasByCardId[cardId] ?? ("", "", [], cardTitle, payload)
            entry.rawLines.append(line)
            pendingDeltasByCardId[cardId] = entry
            scheduleDeltaFlushIfNeeded()
        default:
            flushPendingDeltas(for: cardId)
            applyStreamEvent(event, for: cardId, cardTitle: cardTitle, payload: payload)
        }
    }

    private func scheduleDeltaFlushIfNeeded() {
        guard deltaFlushTask == nil else { return }
        deltaFlushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 25_000_000)
            guard let self, !Task.isCancelled else { return }
            self.deltaFlushTask = nil
            let cardIds = Array(self.pendingDeltasByCardId.keys)
            for cid in cardIds {
                self.flushPendingDeltas(for: cid)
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

    private func flushPendingDeltas(for cardId: UUID) {
        guard let pending = pendingDeltasByCardId.removeValue(forKey: cardId),
              var st = statesByCardId[cardId] else { return }
        if !pending.rawLines.isEmpty {
            st.rawLines.append(contentsOf: pending.rawLines)
            if st.rawLines.count > AITaskRunState.maxRawLines {
                let overflow = st.rawLines.count - AITaskRunState.maxRawLines
                st.rawLines.removeFirst(overflow)
                st.rawLineBaseOffset += overflow
            }
        }
        if !pending.thinking.isEmpty {
            ensureAssistantMessageExists(&st)
            markThinkingStartedIfNeeded(for: cardId)
            st.messages[st.messages.count - 1].thinkingText += pending.thinking
            st.messages[st.messages.count - 1].isThinkingComplete = false
            st.statusSubtitle = "Thinking…"
        }
        if !pending.text.isEmpty {
            ensureAssistantMessageExists(&st)
            finalizeThinkingIfActive(for: cardId, state: &st)
            let lastIdx = st.messages.count - 1
            if needsParagraphBreakByCardId.remove(cardId) != nil,
               !st.messages[lastIdx].markdown.isEmpty,
               !st.messages[lastIdx].markdown.hasSuffix("\n"),
               !pending.text.hasPrefix("\n") {
                st.messages[lastIdx].markdown += "\n\n"
            }
            st.messages[lastIdx].markdown += pending.text
            st.statusSubtitle = "Writing answer…"
        }
        statesByCardId[cardId] = st
    }

    /// Directly applies a normalized stream event (public for unit tests `EXP-AI-STREAM-ADAPTER`).
    public func applyStreamEvent(
        _ event: AIStreamEvent,
        for cardId: UUID,
        cardTitle: String,
        payload: AITaskPayload
    ) {
        guard var st = statesByCardId[cardId] else { return }

        switch event {
        case .sessionStarted(let sid):
            st.sessionId = sid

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
            st.messages[st.messages.count - 1].toolCalls.append(
                AIToolTraceItem(id: id, name: name, summary: summary)
            )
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
            st.status = .needsInput
            st.pendingApproval = req
            st.statusSubtitle = "Needs approval: \(req.toolName)"
            if payload.notifyMode == .finishedOrInput || payload.notifyMode == .inputOnly {
                postNotification(
                    cardId: cardId,
                    title: "“\(cardTitle)” needs your approval",
                    body: "Tool: \(req.toolName) — \(String(req.details.prefix(120)))"
                )
            }

        case .turnCompleted(let finalMarkdown):
            if let handle = activeHandlesByCardId.removeValue(forKey: cardId) {
                Task { await handle.cancel() }
            }
            ensureAssistantMessageExists(&st)
            finalizeThinkingIfActive(for: cardId, state: &st)
            if !finalMarkdown.isEmpty && st.messages[st.messages.count - 1].markdown.isEmpty {
                st.messages[st.messages.count - 1].markdown = finalMarkdown
            }
            let answer = st.messages[st.messages.count - 1].markdown
            st.lastCompletedMarkdown = answer
            st.status = .completed
            st.pendingApproval = nil
            st.completedAt = Date()
            st.statusSubtitle = "Ready"
            st.hasUnreadResult = (openResultWindowCardId != cardId)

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
            st.status = .failed
            st.pendingApproval = nil
            st.errorMessage = err
            st.completedAt = Date()
            st.statusSubtitle = "Failed"
            st.hasUnreadResult = (openResultWindowCardId != cardId)
            if payload.notifyMode == .finishedOrInput {
                postNotification(
                    cardId: cardId,
                    title: "“\(cardTitle)” failed",
                    body: String(err.prefix(140))
                )
            }
        }

        statesByCardId[cardId] = st
        syncRuntimeBadge(for: cardId, state: st)
    }

    // MARK: - Private Execution Pipeline

    private func launchExecution(
        card: Card,
        payload: AITaskPayload,
        promptText: String,
        workingDirectoryOverride: String?,
        isFollowUp: Bool,
        runGeneration: UInt64
    ) {
        let cardId = card.id
        let cardTitle = card.title
        let providerId = canonicalizeAIProviderId(payload.providerId)

        if providerId.hasPrefix("agent:") {
            #if DIRECT_DISTRIBUTION
            launchTasksByCardId[cardId]?.cancel()
            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.launchTasksByCardId.removeValue(forKey: cardId) }

                // Verify CLI executable exists BEFORE creating a Git worktree so missing CLIs never leak worktrees.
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

                // Create isolated Git worktree off-main-actor if configured and not already created for this session
                if payload.worktreeMode == .isolatedWorktree && self.statesByCardId[cardId]?.worktree == nil {
                    do {
                        let wt = try await self.worktreeManager.createWorktree(
                            projectDirectory: effectiveDir,
                            cardId: cardId,
                            cardTitle: cardTitle,
                            baseBranch: payload.baseBranch,
                            branchPattern: payload.branchPattern,
                            copyUntrackedEnv: payload.copyUntrackedEnv,
                            setupCommand: payload.setupCommand
                        )
                        if Task.isCancelled || self.runGenerationByCardId[cardId] != runGeneration || self.statesByCardId[cardId]?.status != .running {
                            try? await self.worktreeManager.removeWorktree(wt, force: true, keepBranch: false)
                            return
                        }
                        if var st = self.statesByCardId[cardId] {
                            st.worktree = wt
                            st.effectiveWorkingDirectory = wt.worktreePath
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
                let resumeId = isFollowUp ? self.statesByCardId[cardId]?.sessionId : nil
                let pathEntries = self.registry.cachedLoginPathEntries
                let customProfile = self.registry.customProfile(for: providerId)

                do {
                    let handle = try AgentHarnessLauncher.launchCLITask(
                        providerId: providerId,
                        modelId: payload.modelId,
                        executablePath: exePath,
                        workingDirectory: effectiveDir,
                        prompt: promptText,
                        systemInstructions: isFollowUp ? "" : payload.systemInstructions,
                        permissionMode: payload.permissionMode,
                        resumeSessionId: resumeId,
                        pathEntries: pathEntries,
                        customProfile: customProfile,
                        onEvent: { [weak self] ev in
                            Task { @MainActor [weak self] in
                                guard let self, self.runGenerationByCardId[cardId] == runGeneration else { return }
                                self.enqueueCoalescedEvent(ev, for: cardId, cardTitle: cardTitle, payload: payload)
                            }
                        },
                        onExit: { [weak self] code, stderr in
                            Task { @MainActor [weak self] in
                                guard let self, self.runGenerationByCardId[cardId] == runGeneration else { return }
                                self.flushPendingDeltas(for: cardId)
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
        let historyTurns: [DirectChatTurn] = (statesByCardId[cardId]?.messages ?? [])
            .dropLast() // exclude trailing empty assistant placeholder
            .map { DirectChatTurn(role: $0.role, content: $0.markdown) }

        let apiKey = registry.apiKey(for: providerId)
        let handle = DirectLLMStreamClient.startStream(
            providerId: providerId,
            modelId: payload.modelId,
            systemInstructions: payload.systemInstructions,
            history: historyTurns,
            apiKey: apiKey,
            ollamaBaseURL: registry.ollamaBaseURL,
            customOpenAIBaseURL: registry.customOpenAIBaseURL,
            onEvent: { [weak self] ev in
                Task { @MainActor [weak self] in
                    guard let self, self.runGenerationByCardId[cardId] == runGeneration else { return }
                    self.enqueueCoalescedEvent(ev, for: cardId, cardTitle: cardTitle, payload: payload)
                }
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
