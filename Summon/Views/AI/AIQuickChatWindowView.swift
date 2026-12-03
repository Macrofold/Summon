import SwiftUI
import AppKit

/// Self-contained resizable interactive `AI Quick Chat` floating terminal window (`EXP07`, `OQ-AI-06`).
/// Reuses `EmbeddedTerminalView` without ever mutating `terminalView.font` after PTY launch.
struct AIQuickChatWindowView: View {
    let card: Card
    let store: CanvasStore
    let onPinCard: (UUID) -> Void

    @State private var dirtyCleanupPrompt: (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus, restartAfter: Bool)? = nil
    @Environment(\.resolvedTheme) private var theme

    private var payload: AIChatPayload {
        card.typePayload.aiChatPayload ?? AIChatPayload()
    }

    private var worktree: ManagedWorktreeInfo? {
        store.aiQuickChatManager.activeWorktreeByCardId[card.id]
    }

    private var errorText: String? {
        store.aiQuickChatManager.statusErrorByCardId[card.id]
    }

    var body: some View {
        VStack(spacing: 0) {
            // Window Chrome Header
            HStack(spacing: 8) {
                Button {
                    Task { await requestEndOrRestart(restartAfter: false) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("End & Clean Up session")

                Button {
                    store.aiQuickChatManager.minimize(cardId: card.id)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Minimize (keeps agent running)")

                Text(card.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)

                Text(formatAIProviderDisplayName(providerId: payload.providerId, modelId: payload.modelId, registry: store.aiAgentRegistry))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))

                if let wt = worktree {
                    Label(wt.branchName, systemImage: "arrow.triangle.branch")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                }

                Spacer()

                Button {
                    Task { await requestEndOrRestart(restartAfter: true) }
                } label: {
                    Label("New Session", systemImage: "arrow.clockwise")
                        .font(.system(size: 11.5))
                }
                .controlSize(.small)

                Button {
                    onPinCard(card.id)
                } label: {
                    Image(systemName: "pin")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("Pin Quick Chat to desktop")

                Button {
                    store.openEditor(for: card.id, pushCurrentToBackStack: false)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("Edit Quick Chat settings")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.05))

            Divider().opacity(0.35)

            // Interactive CLI Terminal Surface
            if let errorText {
                VStack(spacing: 10) {
                    Image(systemName: "terminal")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text(errorText)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else if let session = store.aiQuickChatManager.session(for: card.id) {
                if session.isStarted {
                    EmbeddedTerminalView(
                        session: session,
                        workingDirectory: worktree?.worktreePath ?? payload.workingDirectory,
                        isDark: theme.isDark,
                        insetX: 10,
                        insetY: 8,
                        autoStartShellIfStopped: false
                    )
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "terminal")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                        Text("Session ended")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Start a fresh \(formatAIProviderDisplayName(providerId: payload.providerId, modelId: payload.modelId, registry: store.aiAgentRegistry)) session whenever you're ready.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Start New Session") {
                            Task { await requestEndOrRestart(restartAfter: true) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(24)
                }
            } else {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Launching \(formatAIProviderDisplayName(providerId: payload.providerId, modelId: payload.modelId, registry: store.aiAgentRegistry))…")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(
            width: max(AIChatPayload.minimumExpandedSize.width, payload.expandedFrame?.width ?? AIChatPayload.defaultExpandedSize.width),
            height: max(AIChatPayload.minimumExpandedSize.height, payload.expandedFrame?.height ?? AIChatPayload.defaultExpandedSize.height)
        )
        .contentPanelSurface(cornerRadius: 15, elevation: 26, isFocused: store.focusedSurface == .aiChatWindow(card.id))
        .alert(
            "Worktree Has Unsaved Changes",
            isPresented: Binding(
                get: { dirtyCleanupPrompt != nil },
                set: { if !$0 { dirtyCleanupPrompt = nil } }
            )
        ) {
            if let prompt = dirtyCleanupPrompt {
                Button(prompt.status.dirtyFiles.isEmpty ? "Keep Branch & Remove Worktree" : "Keep Branch (Discard Unstaged)") {
                    let restart = prompt.restartAfter
                    dirtyCleanupPrompt = nil
                    Task { await finishCleanup(restartAfter: restart, force: true, keepBranch: true) }
                }
            }
            Button("Discard Everything & Delete Branch", role: .destructive) {
                let restart = dirtyCleanupPrompt?.restartAfter ?? false
                dirtyCleanupPrompt = nil
                Task { await finishCleanup(restartAfter: restart, force: true, keepBranch: false) }
            }
            Button("Cancel", role: .cancel) {
                dirtyCleanupPrompt = nil
            }
        } message: {
            if let prompt = dirtyCleanupPrompt {
                Text("Worktree ‘\(prompt.info.branchName)’ has \(prompt.status.dirtyFiles.count) modified file(s) and \(prompt.status.unmergedCommits.count) unmerged commit(s).")
            }
        }
    }

    private func requestEndOrRestart(restartAfter: Bool) async {
        if let inspection = await store.aiQuickChatManager.inspectWorktreeForCleanup(cardId: card.id),
           !inspection.status.isClean {
            dirtyCleanupPrompt = (inspection.info, inspection.status, restartAfter)
        } else {
            await finishCleanup(restartAfter: restartAfter, force: false, keepBranch: false)
        }
    }

    private func finishCleanup(restartAfter: Bool, force: Bool, keepBranch: Bool) async {
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        if restartAfter {
            await store.aiQuickChatManager.restartNewSession(
                card: card,
                workingDirectoryOverride: dirOverride,
                forceDeleteWorktree: force,
                keepBranch: keepBranch
            )
        } else {
            await store.aiQuickChatManager.endAndCleanUp(
                cardId: card.id,
                forceDeleteWorktree: force,
                keepBranch: keepBranch
            )
        }
    }
}
