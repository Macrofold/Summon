import Foundation
import Observation

public enum AIQuickChatWindowState: Equatable, Sendable {
    case closed
    case expanded
    case minimized
}

/// Manages 3-state (`closed` / `expanded` / `minimized`) interactive `AI Quick Chat` sessions (`EXP07`, `OQ-AI-06`).
/// Reuses `TerminalSession` (`SwiftTerm.LocalProcessTerminalView`) strictly under `#if DIRECT_DISTRIBUTION`
/// without ever reassigning `terminalView.font` after launch!
@MainActor
@Observable
public final class AIQuickChatManager {
    public private(set) var windowStateByCardId: [UUID: AIQuickChatWindowState] = [:]
    public private(set) var activeWorktreeByCardId: [UUID: ManagedWorktreeInfo] = [:]
    public private(set) var statusErrorByCardId: [UUID: String] = [:]
    public private(set) var sessionsByCardId: [UUID: TerminalSession] = [:]
    public var expandedCardId: UUID? = nil

    @ObservationIgnored public let registry: AIAgentRegistry
    @ObservationIgnored public let worktreeManager: GitWorktreeManager
    @ObservationIgnored private weak var runtimeRegistry: ActiveCardRuntimeRegistry?
    @ObservationIgnored private var bootTasksByCardId: [UUID: Task<Void, Never>] = [:]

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

    public func session(for cardId: UUID) -> TerminalSession? {
        sessionsByCardId[cardId]
    }

    public func windowState(for cardId: UUID) -> AIQuickChatWindowState {
        windowStateByCardId[cardId] ?? .closed
    }

    public func expandOrLaunch(card: Card, workingDirectoryOverride: String? = nil) {
        statusErrorByCardId.removeValue(forKey: card.id)
        let current = windowState(for: card.id)
        if current == .minimized, sessionsByCardId[card.id]?.isStarted == true {
            windowStateByCardId[card.id] = .expanded
            expandedCardId = card.id
            return
        }
        if current == .expanded {
            expandedCardId = card.id
            return
        }

        windowStateByCardId[card.id] = .expanded
        expandedCardId = card.id
        bootSession(for: card, workingDirectoryOverride: workingDirectoryOverride)
    }

    public func minimize(cardId: UUID) {
        if windowStateByCardId[cardId] == .expanded {
            windowStateByCardId[cardId] = .minimized
        }
        if expandedCardId == cardId {
            expandedCardId = nil
        }
    }

    public func inspectWorktreeForCleanup(cardId: UUID) async -> (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus)? {
        guard let info = activeWorktreeByCardId[cardId] else { return nil }
        let status = await worktreeManager.inspectStatus(of: info)
        return (info, status)
    }

    /// Synchronously cancels any in-flight boot task, terminates the PTY, and clears card-scoped tracking (used when deleting cards).
    public func stopAndReset(cardId: UUID) {
        bootTasksByCardId.removeValue(forKey: cardId)?.cancel()
        sessionsByCardId[cardId]?.terminate()
        sessionsByCardId.removeValue(forKey: cardId)
        windowStateByCardId.removeValue(forKey: cardId)
        statusErrorByCardId.removeValue(forKey: cardId)
        activeWorktreeByCardId.removeValue(forKey: cardId)
        if expandedCardId == cardId {
            expandedCardId = nil
        }
        runtimeRegistry?.clearState(for: cardId)
    }

    public func endAndCleanUp(cardId: UUID, forceDeleteWorktree: Bool = false, keepBranch: Bool = false) async {
        let worktreeToRemove = activeWorktreeByCardId.removeValue(forKey: cardId)
        stopAndReset(cardId: cardId)
        if let info = worktreeToRemove {
            try? await worktreeManager.removeWorktree(info, force: forceDeleteWorktree, keepBranch: keepBranch)
        }
    }

    public func restartNewSession(card: Card, workingDirectoryOverride: String? = nil, forceDeleteWorktree: Bool = false, keepBranch: Bool = false) async {
        await endAndCleanUp(cardId: card.id, forceDeleteWorktree: forceDeleteWorktree, keepBranch: keepBranch)
        expandOrLaunch(card: card, workingDirectoryOverride: workingDirectoryOverride)
    }

    public func terminateAll() {
        for task in bootTasksByCardId.values {
            task.cancel()
        }
        bootTasksByCardId.removeAll()
        for session in sessionsByCardId.values {
            session.terminate()
        }
        sessionsByCardId.removeAll()
        windowStateByCardId.removeAll()
        statusErrorByCardId.removeAll()
        activeWorktreeByCardId.removeAll()
        expandedCardId = nil
    }

    // MARK: - Boot Interactive CLI Agent in TerminalSession (`#if DIRECT_DISTRIBUTION`)

    private func bootSession(for card: Card, workingDirectoryOverride: String?) {
        let payload = card.typePayload.aiChatPayload ?? AIChatPayload()
        let cardId = card.id
        let canonicalProvider = canonicalizeAIProviderId(payload.providerId)

        #if DIRECT_DISTRIBUTION
        bootTasksByCardId[cardId]?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.bootTasksByCardId.removeValue(forKey: cardId) }

            if self.registry.detectedCLIAgents.isEmpty {
                await self.registry.refreshAll()
            }
            guard !Task.isCancelled else { return }

            guard let exePath = self.registry.resolvedExecutablePath(for: canonicalProvider) else {
                self.statusErrorByCardId[cardId] = "CLI agent (\(canonicalProvider)) was not found in your PATH. Install or sign in via Settings → AI & Agents."
                return
            }

            let baseDir = workingDirectoryOverride ?? payload.workingDirectory
            var effectiveDir = baseDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSHomeDirectory() : baseDir

            if payload.worktreeMode == .off {
                self.activeWorktreeByCardId.removeValue(forKey: cardId)
            } else if payload.worktreeMode == .isolatedWorktree {
                if let existingWT = self.activeWorktreeByCardId[cardId],
                   FileManager.default.fileExists(atPath: existingWT.worktreePath) {
                    effectiveDir = existingWT.worktreePath
                } else {
                    self.activeWorktreeByCardId.removeValue(forKey: cardId)
                    do {
                        let wt = try await self.worktreeManager.createWorktree(
                            projectDirectory: effectiveDir,
                            cardId: cardId,
                            cardTitle: card.title,
                            baseBranch: payload.baseBranch,
                            branchPattern: "summon/chat-{slug}-{ts}",
                            copyUntrackedEnv: payload.copyUntrackedEnv
                        )
                        if Task.isCancelled {
                            try? await self.worktreeManager.removeWorktree(wt, force: true, keepBranch: false)
                            return
                        }
                        self.activeWorktreeByCardId[cardId] = wt
                        effectiveDir = wt.worktreePath
                    } catch {
                        if !Task.isCancelled {
                            self.statusErrorByCardId[cardId] = error.localizedDescription
                        }
                        return
                    }
                }
            }

            guard !Task.isCancelled else { return }
            let args = Self.interactiveArgs(
                providerId: canonicalProvider,
                modelId: payload.modelId,
                customProfile: self.registry.customProfile(for: canonicalProvider)
            )
            let session = self.sessionsByCardId[cardId] ?? TerminalSession(cardId: cardId, workingDirectory: effectiveDir)
            session.onProcessTerminated = { [weak self] _ in
                self?.runtimeRegistry?.clearState(for: cardId)
            }
            self.sessionsByCardId[cardId] = session
            session.startInteractiveExecutable(
                executable: exePath,
                args: args,
                directory: effectiveDir,
                extraPathEntries: self.registry.cachedLoginPathEntries
            )
            self.runtimeRegistry?.setState(.running, for: cardId)

            let kickoff = payload.initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !kickoff.isEmpty {
                try? await Task.sleep(nanoseconds: 800_000_000)
                if !Task.isCancelled && session.isStarted {
                    session.sendInput(kickoff + "\r")
                }
            }
        }
        bootTasksByCardId[cardId] = task
        #else
        statusErrorByCardId[cardId] = "Interactive AI Quick Chat cards run local CLI agents and require Summon Direct."
        #endif
    }

    public static func interactiveArgs(
        providerId: String,
        modelId: String,
        customProfile: CustomCLIAgentProfile?
    ) -> [String] {
        if let customProfile {
            return customProfile.interactiveArgs
        }
        if providerId == "agent:claude-code" {
            return (modelId != "default" && !modelId.isEmpty) ? ["--model", modelId] : []
        }
        if providerId == "agent:codex" {
            return (modelId != "default" && !modelId.isEmpty) ? ["-m", modelId] : []
        }
        if providerId == "agent:gemini" || providerId == "agent:grok" {
            return (modelId != "default" && !modelId.isEmpty) ? ["-m", modelId] : []
        }
        return []
    }
}
