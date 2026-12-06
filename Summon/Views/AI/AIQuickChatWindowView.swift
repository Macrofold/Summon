import SwiftUI
import AppKit

/// Self-contained movable, 8-edge-resizable, persistent `AI Quick Chat` floating terminal window (`EXP07`, `OQ-AI-06`).
/// Uses the shared `FloatingOverlayWindow` chrome so it behaves identically to Expanded Browser & Pop-Out Terminal windows,
/// stays open side-by-side with other Summon cards, and displays the provider brand logo next to its name.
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

    private var adaptedFrame: CGRect {
        let usable = store.usableCanvasSize
        let defaultSize = AIChatPayload.defaultExpandedSize
        let minW = min(AIChatPayload.minimumExpandedSize.width, max(320, usable.width - 24))
        let minH = min(AIChatPayload.minimumExpandedSize.height, max(240, usable.height - 24))
        let maxW = max(minW, usable.width - 24)
        let maxH = max(minH, usable.height - 24)
        let base = payload.expandedFrame?.cgRect ?? CGRect(
            x: (usable.width - min(defaultSize.width, maxW)) / 2,
            y: max(56, (usable.height - min(defaultSize.height, maxH)) / 2),
            width: min(defaultSize.width, maxW),
            height: min(defaultSize.height, maxH)
        )
        let w = min(max(base.width, minW), maxW)
        let h = min(max(base.height, minH), maxH)
        let x = min(max(base.origin.x, 12), max(12, usable.width - w - 12))
        let y = min(max(base.origin.y, 12), max(12, usable.height - h - 12))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    var body: some View {
        let providerLabel = formatAIProviderDisplayName(
            providerId: payload.providerId,
            modelId: payload.modelId,
            registry: store.aiAgentRegistry
        )

        FloatingOverlayWindow(
            store: store,
            surface: .aiChatWindow(card.id),
            layerPriority: 30,
            subOrder: store.floatingWindowZOrderIndex(for: .aiChatWindow(card.id)),
            baseFrame: adaptedFrame,
            minSize: AIChatPayload.minimumExpandedSize,
            cornerRadius: max(10, theme.traits.panelCornerRadius),
            elevation: 26,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitAIChatExpandedFrame(cardId: card.id, frame: finalFrame)
            },
            header: {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Button {
                            Task { await requestEndOrRestart(restartAfter: false) }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.65))
                                .frame(width: 15, height: 15)
                                .background(Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("End & clean up chat session", subtitle: "Stops the agent process and closes this window")

                        Button {
                            store.aiQuickChatManager.minimize(cardId: card.id)
                            if case .aiChatWindow(card.id) = store.focusedSurface {
                                _ = store.focusSurface(.card(card.id))
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.65))
                                .frame(width: 15, height: 15)
                                .background(Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.18)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Hide chat window", subtitle: "Keeps your live agent session running in the background")
                    }

                    Text(card.title)
                        .font(.system(size: 13, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    ProviderBrandLabelView(
                        providerId: payload.providerId,
                        displayName: providerLabel,
                        logoSize: 15,
                        fontSize: 11
                    )

                    if let wt = worktree {
                        Label(wt.branchName, systemImage: "arrow.triangle.branch")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.accent)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Button {
                        Task { await requestEndOrRestart(restartAfter: true) }
                    } label: {
                        Label("New Session", systemImage: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .controlSize(.small)
                    .summonTooltip("Start fresh chat session", subtitle: "Restarts the CLI agent in a clean session")

                    Button {
                        onPinCard(card.id)
                    } label: {
                        Image(systemName: "pin")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(theme.subtleFill.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Pin to desktop", subtitle: "Keep this chat floating above other apps")

                    Button {
                        store.openEditor(for: card.id, pushCurrentToBackStack: false)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(theme.subtleFill.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Edit Quick Chat settings")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            },
            content: {
                VStack(spacing: 0) {
                    Divider().opacity(0.35)

                    // Interactive CLI Terminal Surface
                    if let errorText {
                        VStack(spacing: 10) {
                            PlatformBrandLogoView(providerId: payload.providerId, size: 32)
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
                                PlatformBrandLogoView(providerId: payload.providerId, size: 30)
                                Text("Session ended")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Start a fresh \(providerLabel) session whenever you're ready.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                Button("Start New Session") {
                                    Task { await requestEndOrRestart(restartAfter: true) }
                                }
                                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(24)
                        }
                    } else {
                        VStack(spacing: 8) {
                            ProgressView()
                            HStack(spacing: 6) {
                                Text("Launching \(providerLabel)…")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                PlatformBrandLogoView(providerId: payload.providerId, size: 16)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        )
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
            if case .aiChatWindow(card.id) = store.focusedSurface {
                store.clearFocusedSurface()
            }
        }
    }
}
