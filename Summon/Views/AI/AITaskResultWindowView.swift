import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Unified, movable, 8-edge-resizable Native AI Chat & Task Window (`EXP07`, `ai-task-cards.md` §4).
/// Shared 1:1 by BOTH `AI Chat` and `AI Task` cards with Claude / Codex / Gemini / Grok parity:
/// - Rich GitHub-Flavored Markdown (`MarkdownUI`), collapsible Thinking & Tool timelines, inline images & chips
/// - Bottom FIFO Pending Approval Dock directly above the input box (`1 of N`, `Deny`, `Approve`, `Approve All`)
/// - Full-window file/image drag-and-drop + paperclip picker
/// - Live Provider & Model switcher, Permission Mode selector, Reasoning Effort selector, and Working Folder switcher
/// - Local Project + Global `/` slash commands & skills autocomplete AND `@file` workspace autocomplete
/// - Live Git branch / worktree indicator & Context Window usage meter
/// - Native on-device Apple Speech voice dictation button
/// - Developer Mode-gated Raw Log view (hidden by default for clean everyday usage)
private enum AtReferenceSuggestion: Identifiable, Equatable {
    case card(id: UUID, title: String, cardType: CardType)
    case file(String)

    var id: String {
        switch self {
        case .card(let id, _, _): return "card:\(id.uuidString)"
        case .file(let path): return "file:\(path)"
        }
    }
}

private struct AttachedCardContextChip: Identifiable, Equatable {
    let id: UUID
    let title: String
    let cardType: CardType
}

struct AITaskResultWindowView: View {
    let card: Card
    let store: CanvasStore
    let onPinCard: (UUID) -> Void
    let onDismiss: () -> Void

    @State private var showRawLog: Bool = false
    @State private var replyDraft: String = ""
    @State private var pendingAttachmentPaths: [String] = []
    @State private var pendingAttachedCards: [AttachedCardContextChip] = []
    @State private var pendingClipboardText: String? = nil
    @State private var isDropTargeted: Bool = false
    @State private var discoveredSlashCommands: [AISlashCommandItem] = AIWorkspaceCommandDiscovery.builtInCommands
    @State private var discoveredWorkspaceFiles: [String] = []
    @State private var selectedAutocompleteIndex: Int = 0
    @State private var dismissedAutocompleteDraft: String? = nil
    @State private var dictation = SpeechDictationController()
    @State private var showApprovalRawDetails: Bool = false
    @State private var dirtyCleanupPrompt: (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus)? = nil
    @State private var gitDiffSnapshot: AIGitDiffSnapshot? = nil
    @State private var isRefreshingDiff: Bool = false
    @State private var showGitDiffPopover: Bool = false
    @FocusState private var isComposerFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var payload: AITaskPayload {
        AITaskSessionManager.unifiedPayload(for: card)
    }

    private var runState: AITaskRunState {
        store.aiTaskManager.state(for: card.id)
    }

    private var capability: AIProviderCapability {
        AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
    }

    private var activeWorkingDir: String {
        if !runState.effectiveWorkingDirectory.isEmpty {
            return runState.effectiveWorkingDirectory
        }
        let overrideDir = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        let raw = overrideDir ?? payload.workingDirectory
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (raw as NSString).expandingTildeInPath
    }

    private var adaptedFrame: CGRect {
        let usable = store.usableCanvasSize
        let defaultSize = card.cardType == .aiChat
            ? AIChatPayload.defaultExpandedSize
            : AITaskPayload.defaultExpandedSize
        let storedFrame = card.cardType == .aiChat
            ? card.typePayload.aiChatPayload?.expandedFrame?.cgRect
            : payload.expandedFrame?.cgRect
        let minW = min(540.0, max(360, usable.width - 24))
        let minH = min(400.0, max(280, usable.height - 24))
        let maxW = max(minW, usable.width - 24)
        let maxH = max(minH, usable.height - 24)
        let base = storedFrame ?? CGRect(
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

    // MARK: - Live Autocomplete Parsing (`/` commands & `@files`)

    private var activeSlashQuery: String? {
        guard isComposerFocused, dismissedAutocompleteDraft != replyDraft else { return nil }
        let trimmedLeft = replyDraft.drop(while: { $0 == " " })
        guard trimmedLeft.hasPrefix("/") else { return nil }
        let afterSlash = String(trimmedLeft.dropFirst())
        // Close slash menu once user inserts whitespace (typing command arguments)
        guard !afterSlash.contains(" ") && !afterSlash.contains("\n") else { return nil }
        return afterSlash
    }

    private var activeAtFileQuery: String? {
        guard isComposerFocused, dismissedAutocompleteDraft != replyDraft else { return nil }
        guard activeSlashQuery == nil else { return nil }
        guard let atIdx = replyDraft.lastIndex(of: "@") else { return nil }
        // Require start of string or whitespace before `@` so email addresses don't trigger
        if atIdx > replyDraft.startIndex {
            let prev = replyDraft[replyDraft.index(before: atIdx)]
            guard prev.isWhitespace || prev == "(" || prev == "[" else { return nil }
        }
        let afterAt = String(replyDraft[replyDraft.index(after: atIdx)...])
        guard !afterAt.contains(" ") && !afterAt.contains("\n") else { return nil }
        return afterAt
    }

    private var matchingSlashCommands: [AISlashCommandItem] {
        guard let q = activeSlashQuery else { return [] }
        return AIWorkspaceCommandDiscovery.filterCommands(discoveredSlashCommands, query: q, limit: 12)
    }

    private var matchingWorkspaceFiles: [String] {
        guard let q = activeAtFileQuery else { return [] }
        return AIWorkspaceCommandDiscovery.filterFiles(discoveredWorkspaceFiles, query: q, limit: 8)
    }

    private var matchingAtSuggestions: [AtReferenceSuggestion] {
        guard let q = activeAtFileQuery else { return [] }
        let lower = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let linkableCards = store.activeProfileCardsSorted.filter { candidate in
            candidate.id != card.id
                && CardBehaviorRegistry.descriptor(for: candidate.cardType).isProseReferenceTarget
        }
        let matchedCards: [AtReferenceSuggestion] = linkableCards
            .filter { lower.isEmpty || $0.displayTitle.lowercased().contains(lower) }
            .prefix(6)
            .map { .card(id: $0.id, title: $0.displayTitle, cardType: $0.cardType) }
        let matchedFiles: [AtReferenceSuggestion] = matchingWorkspaceFiles.map { .file($0) }
        return matchedCards + matchedFiles
    }

    var body: some View {
        let providerLabel = formatAIProviderDisplayName(
            providerId: payload.providerId,
            modelId: payload.modelId,
            registry: store.aiAgentRegistry
        )
        let effectiveShowRawLog = store.settings.developerMode && showRawLog
        let isBusy = runState.status == .running || runState.status == .needsInput

        FloatingOverlayWindow(
            store: store,
            surface: .aiTaskWindow(card.id),
            layerPriority: 30,
            subOrder: store.floatingWindowZOrderIndex(for: .aiTaskWindow(card.id)),
            baseFrame: adaptedFrame,
            minSize: CGSize(width: 540, height: 400),
            cornerRadius: max(10, theme.traits.panelCornerRadius),
            elevation: 26,
            margin: 12,
            onCommitFrame: { finalFrame in
                if card.cardType == .aiChat {
                    store.commitAIChatExpandedFrame(cardId: card.id, frame: finalFrame)
                } else {
                    store.commitAITaskExpandedFrame(cardId: card.id, frame: finalFrame)
                }
            },
            header: {
                headerChrome(providerLabel: providerLabel, isBusy: isBusy)
            },
            content: {
                ZStack {
                    VStack(spacing: 0) {
                        Divider().opacity(0.4)

                        // Main Body: Clean Structured Chat Timeline OR Developer-Mode Raw Log
                        if effectiveShowRawLog {
                            rawLogView
                        } else {
                            chatTimelineView(providerLabel: providerLabel)
                        }

                        // Bottom Pending Approval Dock — DIRECTLY ABOVE the chat input box (FIFO parallel queue!)
                        if !runState.pendingApprovals.isEmpty {
                            Divider().opacity(0.45)
                            bottomApprovalDock
                        }

                        // Autocomplete Popovers (`/` slash commands & `@Card` / `@files`) docked directly above the input box
                        if !matchingSlashCommands.isEmpty {
                            Divider().opacity(0.35)
                            slashCommandPopover(items: matchingSlashCommands)
                        } else if !matchingAtSuggestions.isEmpty {
                            Divider().opacity(0.35)
                            atReferencePopover(items: matchingAtSuggestions)
                        }

                        Divider().opacity(0.4)

                        // Native Multi-Turn Composer + Provider / Permission / Effort Controls Bar
                        composerSection(isBusy: isBusy)
                    }

                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(theme.accent.opacity(0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(theme.accent, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                            )
                            .overlay {
                                VStack(spacing: 8) {
                                    Image(systemName: "arrow.down.doc.fill")
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(theme.accent)
                                    Text("Drop files or screenshots to attach")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(theme.textPrimary)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(theme.panelSurface.opacity(0.95))
                                )
                            }
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }
                .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
                    handleDroppedItems(providers)
                }
            }
        )
        .onAppear {
            refreshWorkspaceDiscovery()
            if card.cardType == .aiChat || runState.messages.isEmpty {
                DispatchQueue.main.async {
                    isComposerFocused = true
                }
            }
            let registry = store.aiAgentRegistry
            let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
            if stale && !registry.isRefreshing {
                Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
            }
        }
        .onDisappear {
            dictation.stop()
        }
        .onChange(of: store.settings.developerMode) { _, enabled in
            if !enabled { showRawLog = false }
        }
        .onChange(of: activeWorkingDir) { _, _ in
            refreshWorkspaceDiscovery()
        }
        .onChange(of: runState.sessionSlashCommands) { _, _ in
            refreshWorkspaceDiscovery()
        }
        .onChange(of: runState.status) { _, nextStatus in
            if nextStatus == .completed || nextStatus == .idle {
                refreshGitDiff()
            }
        }
        .onChange(of: replyDraft) { _, _ in
            selectedAutocompleteIndex = 0
        }
        .alert(
            "Worktree Has Unsaved Changes",
            isPresented: Binding(
                get: { dirtyCleanupPrompt != nil },
                set: { if !$0 { dirtyCleanupPrompt = nil } }
            )
        ) {
            if let prompt = dirtyCleanupPrompt {
                Button(prompt.status.dirtyFiles.isEmpty ? "Keep Branch & Remove Worktree" : "Keep Branch (Discard Unstaged)") {
                    Task { await store.aiTaskManager.cleanUp(cardId: card.id, forceDeleteWorktree: true, keepBranch: true) }
                    dirtyCleanupPrompt = nil
                }
            }
            Button("Discard Everything & Delete Branch", role: .destructive) {
                Task { await store.aiTaskManager.cleanUp(cardId: card.id, forceDeleteWorktree: true, keepBranch: false) }
                dirtyCleanupPrompt = nil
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

    // MARK: - Header Chrome

    @ViewBuilder
    private func headerChrome(providerLabel: String, isBusy: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                dictation.stop()
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.65))
                    .frame(width: 15, height: 15)
                    .background(Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)))
            }
            .buttonStyle(.plain)
            .summonTooltip("Close window (⌘W)", subtitle: "Keeps your conversation & session active")

            statusIndicator

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(card.title.isEmpty ? (card.cardType == .aiChat ? "AI Chat" : "AI Task") : card.title)
                        .font(.system(size: 13.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if let wt = runState.worktree {
                        Button {
                            NSWorkspace.shared.open(URL(fileURLWithPath: wt.worktreePath))
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(wt.branchName)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(theme.accent.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Isolated Git worktree", subtitle: "Click to open \(wt.worktreePath) in Finder")
                    } else if let branch = runState.currentGitBranch {
                        Button {
                            NSWorkspace.shared.open(URL(fileURLWithPath: activeWorkingDir))
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.system(size: 9, weight: .medium))
                                Text(branch)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Git branch in \(TerminalPathNormalizer.normalizeForStorage(activeWorkingDir))", subtitle: "Click to reveal folder in Finder")
                    }

                    #if DIRECT_DISTRIBUTION
                    if let diffSnap = gitDiffSnapshot, diffSnap.hasChanges {
                        Button {
                            showGitDiffPopover.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.system(size: 9, weight: .semibold))
                                Text("\(diffSnap.files.count)")
                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                if diffSnap.totalAdditions > 0 {
                                    Text("+\(diffSnap.totalAdditions)")
                                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                        .foregroundStyle(Color.green)
                                }
                                if diffSnap.totalDeletions > 0 {
                                    Text("-\(diffSnap.totalDeletions)")
                                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                        .foregroundStyle(Color.red)
                                }
                            }
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(theme.subtleFill))
                            .overlay(Capsule().strokeBorder(theme.border.opacity(0.65), lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Review workspace diff (\(diffSnap.files.count) changed)", subtitle: "Inspect changes or send a review note to this agent")
                        .popover(isPresented: $showGitDiffPopover, arrowEdge: .bottom) {
                            AIGitDiffSheetView(
                                snapshot: diffSnap,
                                isRefreshing: isRefreshingDiff,
                                isAgentBusy: isBusy,
                                onRefresh: { refreshGitDiff() },
                                onCopyDiff: { text, toast in
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(text, forType: .string)
                                    store.showToast(toast)
                                },
                                onSendReviewNote: { filePath, lineNum, note in
                                    sendGitReviewNote(filePath: filePath, lineNumber: lineNum, note: note)
                                },
                                onDraftCommitOrPR: {
                                    draftCommitOrPRFromDiff(diffSnap)
                                },
                                onDiscardFile: { file in
                                    Task {
                                        let ok = await AIGitDiffReviewService.discardFileChanges(
                                            relativePath: file.path,
                                            isUntracked: file.isUntracked,
                                            in: diffSnap.directory
                                        )
                                        if ok {
                                            store.showToast("Reverted \(file.fileName)")
                                            refreshGitDiff()
                                        } else {
                                            store.showToast("Could not revert \(file.fileName)")
                                        }
                                    }
                                },
                                onDismiss: {
                                    showGitDiffPopover = false
                                }
                            )
                            .applyAppTheme(store: store)
                        }
                    }
                    #endif
                }

                HStack(spacing: 7) {
                    ProviderBrandLabelView(
                        providerId: payload.providerId,
                        displayName: providerLabel,
                        logoSize: 12.5,
                        fontSize: 10.5
                    )

                    if runState.contextUsage.totalTokens > 0 {
                        contextUsagePill
                    }
                }
            }

            Spacer(minLength: 6)

            // Developer Mode ONLY: Raw Log toggle (completely hidden for non-developer users)
            if store.settings.developerMode {
                Picker("", selection: $showRawLog) {
                    Text("Clean UI").tag(false)
                    Text("Raw Log").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 142)
                .summonTooltip("Developer Mode", subtitle: "Inspect raw JSON/CLI stdout stream")
            }

            if isBusy {
                Button {
                    store.aiTaskManager.stopRun(cardId: card.id)
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .controlSize(.small)
            } else {
                if card.cardType == .aiTask && !payload.promptSegments.isEmpty {
                    Button {
                        store.activateCard(cardId: card.id, forceNewAITaskRun: true)
                    } label: {
                        Label("Run Again", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .controlSize(.small)
                }
                if !runState.messages.isEmpty {
                    Button {
                        store.aiTaskManager.resetSession(for: card.id, workingDirectory: activeWorkingDir)
                    } label: {
                        Label("New Chat", systemImage: "square.and.pencil")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .controlSize(.small)
                    .summonTooltip("Start fresh session", subtitle: "Clears history & context window")
                }
            }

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
            .summonTooltip("Pin to desktop", subtitle: "Keep this chat floating over other apps")

            Button {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(theme.subtleFill.opacity(0.8)))
            }
            .buttonStyle(.plain)
            .summonTooltip("Edit card settings")

            if runState.worktree != nil || !runState.messages.isEmpty {
                Button {
                    Task { await requestCleanUp() }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(theme.subtleFill.opacity(0.8)))
                }
                .buttonStyle(.plain)
                .summonTooltip("Clean up session & worktree")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private var contextUsagePill: some View {
        let usage = runState.contextUsage
        let maxWin = usage.effectiveContextWindow(defaultWindow: capability.defaultContextWindowTokens)
        let fraction = usage.usageFraction(defaultWindow: maxWin)
        let pct = Int((fraction * 100).rounded())
        let barColor: Color = fraction >= 0.90 ? .red : (fraction >= 0.72 ? .orange : theme.accent)

        HStack(spacing: 5) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(theme.textTertiary.opacity(0.24))
                    .frame(width: 26, height: 4)
                Capsule()
                    .fill(barColor)
                    .frame(width: max(3, 26 * fraction), height: 4)
            }
            Text("\(AIContextUsage.formatCompactTokens(usage.totalTokens)) / \(AIContextUsage.formatCompactTokens(maxWin)) · \(pct)%")
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1.5)
        .background(Capsule().fill(theme.subtleFill))
        .summonTooltip(
            "Context Window (\(pct)%)",
            subtitle: "Input: \(AIContextUsage.formatCompactTokens(usage.inputTokens)) · Cached: \(AIContextUsage.formatCompactTokens(usage.cachedInputTokens)) · Output: \(AIContextUsage.formatCompactTokens(usage.outputTokens))"
        )
    }

    // MARK: - Chat Timeline & Developer Raw Log

    @ViewBuilder
    private func chatTimelineView(providerLabel: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let err = runState.errorMessage {
                        HStack(alignment: .center, spacing: 8) {
                            Image(systemName: "xmark.octagon.fill")
                                .foregroundStyle(.red)
                            Text(err)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if runState.status != .running && runState.status != .needsInput && runState.messages.contains(where: { $0.role == "user" }) {
                                Button("Retry") {
                                    let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
                                    store.aiTaskManager.retryLastTurn(card: card, workingDirectoryOverride: dirOverride)
                                }
                                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.red.opacity(0.10)))
                    }

                    if runState.messages.isEmpty {
                        emptyChatHero(providerLabel: providerLabel)
                    } else {
                        let messages = runState.messages
                        ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                            AIChatMessageRowView(
                                message: msg,
                                providerId: payload.providerId,
                                providerDisplayName: providerLabel,
                                workingDirectory: activeWorkingDir,
                                isLatestMessage: idx == messages.count - 1,
                                runStatus: runState.status,
                                statusSubtitle: runState.statusSubtitle,
                                onCopyText: { text, toastMessage in
                                    if !text.isEmpty {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(text, forType: .string)
                                    }
                                    store.showToast(toastMessage)
                                },
                                onPasteIntoApp: {
                                    #if DIRECT_DISTRIBUTION
                                    return { answerText in
                                        pasteAnswerIntoPreviousApp(answerText)
                                    }
                                    #else
                                    return nil
                                    #endif
                                }(),
                                onSaveAsSnippet: { answerText in
                                    saveAnswerAsSnippetCard(answerText)
                                },
                                onSaveAsScratchpad: { answerText in
                                    saveAnswerAsScratchpadCard(answerText)
                                },
                                onCreateChecklist: { answerText in
                                    saveAnswerAsChecklistCard(answerText)
                                }
                            )
                            .id(msg.id)
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("ai-task-bottom-anchor")
                }
                .padding(14)
            }
            .onChange(of: runState.messages.count) { _, _ in
                proxy.scrollTo("ai-task-bottom-anchor", anchor: .bottom)
            }
            .onChange(of: runState.status) { _, _ in
                proxy.scrollTo("ai-task-bottom-anchor", anchor: .bottom)
            }
            .onChange(of: runState.pendingApprovals.count) { _, _ in
                proxy.scrollTo("ai-task-bottom-anchor", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func emptyChatHero(providerLabel: String) -> some View {
        let profileName = store.activeProfile.name
        let isGitRepo = (runState.currentGitBranch != nil) || (runState.worktree != nil) || (gitDiffSnapshot != nil)
        let starters = AIOutputCanvasActions.starterPrompts(profileName: profileName, isGitRepo: isGitRepo)

        VStack(spacing: 12) {
            Spacer(minLength: 24)
            PlatformBrandLogoView(providerId: payload.providerId, size: 34)
            Text(providerLabel)
                .font(.system(size: 15, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                .foregroundStyle(theme.textPrimary)
            Text("Type below to chat, `/` for commands & skills, `@` to pull in Summon cards or workspace files, or attach your clipboard.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 410)

            FlowWrapLayout(horizontalSpacing: 7, verticalSpacing: 7) {
                ForEach(starters) { starter in
                    quickStarterChip(starter.title, icon: starter.iconName, prompt: starter.prompt)
                }
            }
            .frame(maxWidth: 460)
            .padding(.top, 4)

            if let banner = store.aiAgentRegistry.availabilityBanner(for: payload.providerId) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.orange)
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.orange.opacity(0.10)))
            }
            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, minHeight: 210)
    }

    @ViewBuilder
    private func quickStarterChip(_ title: String, icon: String, prompt: String) -> some View {
        Button {
            replyDraft = prompt
            isComposerFocused = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.iconAccent)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(Capsule().fill(theme.subtleFill))
            .overlay(Capsule().strokeBorder(theme.border.opacity(0.65), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var rawLogView: some View {
        ScrollView {
            let baseOffset = runState.rawLineBaseOffset
            let indexedLines = runState.rawLines.indices.map { (id: baseOffset + $0, text: runState.rawLines[$0]) }
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(indexedLines, id: \.id) { row in
                    Text(row.text)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(12)
        }
        .background(Color.black.opacity(0.24))
    }

    // MARK: - Bottom FIFO Parallel Approval Dock (Directly Above Chat Input)

    @ViewBuilder
    private var bottomApprovalDock: some View {
        if let approval = runState.pendingApprovals.first {
            let totalPending = runState.pendingApprovals.count
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)

                    Text("Approval Required: \(approval.toolName)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)

                    if totalPending > 1 {
                        Text("1 of \(totalPending) queued")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.orange.opacity(0.18)))
                    }

                    Spacer(minLength: 6)

                    Button("Deny") {
                        store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: false)
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))

                    Button("Approve") {
                        store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: true)
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))

                    if totalPending > 1 {
                        Button("Approve All (\(totalPending))") {
                            store.aiTaskManager.respondToAllApprovals(cardId: card.id, allow: true)
                        }
                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                    }
                }

                Text(approval.formattedSummary)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(3)
                    .textSelection(.enabled)

                if totalPending > 1 {
                    let queuedNames = runState.pendingApprovals.dropFirst().prefix(3).map { "\($0.toolName): \($0.formattedSummary)" }
                    Text("Next in queue: \(queuedNames.joined(separator: "  ·  "))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if store.settings.developerMode && approval.rawInputJSON != nil {
                    SummonDisclosureSection("Raw Request Payload", isExpanded: $showApprovalRawDetails) {
                        Text(approval.details)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(theme.textTertiary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.orange.opacity(theme.isDark ? 0.14 : 0.10))
        }
    }

    // MARK: - `/` Slash Command & `@` File Autocomplete Popovers

    @ViewBuilder
    private func slashCommandPopover(items: [AISlashCommandItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = idx == min(selectedAutocompleteIndex, items.count - 1)
                    Button {
                        applySlashCommandSelection(item)
                    } label: {
                        HStack(spacing: 8) {
                            Text("/\(item.name)")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.accent)
                            Text(item.description)
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 6)
                            Text(item.source.rawValue)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(theme.textTertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(theme.subtleFill))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? theme.accent.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
        }
        .frame(maxHeight: 196)
        .background(theme.panelSurface.opacity(0.96))
    }

    @ViewBuilder
    private func atReferencePopover(items: [AtReferenceSuggestion]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, suggestion in
                    let isSelected = idx == min(selectedAutocompleteIndex, items.count - 1)
                    Button {
                        applyAtSuggestion(suggestion)
                    } label: {
                        HStack(spacing: 7) {
                            switch suggestion {
                            case .card(_, let title, let cardType):
                                Image(systemName: cardType.badgeIconName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(theme.iconAccent)
                                Text(title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(cardType.displayName)
                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                    .foregroundStyle(theme.iconAccent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(theme.iconAccent.opacity(theme.isDark ? 0.16 : 0.10)))
                            case .file(let path):
                                let fileName = (path as NSString).lastPathComponent
                                let dirName = (path as NSString).deletingLastPathComponent
                                Image(systemName: AIMessageContentParser.isImagePath(path) ? "photo" : "doc.text")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.accent)
                                Text(fileName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                if !dirName.isEmpty && dirName != "." {
                                    Text(dirName)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(theme.textTertiary)
                                        .lineLimit(1)
                                        .truncationMode(.head)
                                }
                                Spacer()
                                Text("File")
                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                    .foregroundStyle(theme.textTertiary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(theme.subtleFill))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? theme.accent.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
        }
        .frame(maxHeight: 204)
        .background(theme.panelSurface.opacity(0.96))
    }

    // MARK: - Composer & Live Provider Controls Strip

    @ViewBuilder
    private func composerSection(isBusy: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if let dictationError = dictation.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "mic.slash.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                    Text(dictationError)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Spacer()
                }
            }

            if !pendingAttachmentPaths.isEmpty || !pendingAttachedCards.isEmpty || pendingClipboardText != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if let clip = pendingClipboardText {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.iconAccent)
                                Text("Clipboard (\(clip.count) chars)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Button {
                                    pendingClipboardText = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(theme.textTertiary)
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Remove clipboard context")
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(theme.iconAccent.opacity(theme.isDark ? 0.16 : 0.10)))
                            .overlay(Capsule().strokeBorder(theme.iconAccent.opacity(0.35), lineWidth: 0.7))
                        }

                        ForEach(pendingAttachedCards) { chip in
                            HStack(spacing: 4) {
                                Image(systemName: chip.cardType.badgeIconName)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.iconAccent)
                                Text("@\(chip.title)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Button {
                                    pendingAttachedCards.removeAll { $0.id == chip.id }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(theme.textTertiary)
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Remove card context")
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(theme.subtleFill))
                            .overlay(Capsule().strokeBorder(theme.iconAccent.opacity(0.45), lineWidth: 0.7))
                        }

                        ForEach(pendingAttachmentPaths, id: \.self) { path in
                            HStack(spacing: 4) {
                                Button {
                                    let url = URL(fileURLWithPath: path)
                                    if FileManager.default.fileExists(atPath: path) {
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: AIMessageContentParser.isImagePath(path) ? "photo" : "paperclip")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(theme.accent)
                                        Text(URL(fileURLWithPath: path).lastPathComponent)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Reveal in Finder", subtitle: path)
                                Button {
                                    pendingAttachmentPaths.removeAll { $0 == path }
                                    if URL(fileURLWithPath: path).lastPathComponent.hasPrefix("summon-drop-") {
                                        try? FileManager.default.removeItem(atPath: path)
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(theme.textTertiary)
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Remove attachment")
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(theme.subtleFill))
                            .overlay(Capsule().strokeBorder(theme.border.opacity(0.6), lineWidth: 0.7))
                        }
                    }
                }
            }

            // Input Field + Attach + Voice Mic + Send
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    pickFollowUpAttachments()
                } label: {
                    Image(systemName: "paperclip")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.subtleFill.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .summonTooltip("Attach files or images", subtitle: "Or drag & drop anywhere into this window")

                Button {
                    attachClipboardContext()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(pendingClipboardText != nil ? theme.iconAccent : theme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(pendingClipboardText != nil ? theme.iconAccent.opacity(0.14) : theme.subtleFill.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .summonTooltip("Attach clipboard", subtitle: "Pulls clipboard text or screenshot directly into this turn")

                TextField(
                    runState.messages.isEmpty
                        ? "Ask anything… (/ commands, @ cards or files, drop files)"
                        : "Send a follow-up… (/ commands, @ cards or files)",
                    text: $replyDraft,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...6)
                .focused($isComposerFocused)
                .disabled(isBusy)
                .padding(.vertical, 4)
                .onSubmit {
                    if !matchingSlashCommands.isEmpty {
                        let idx = min(selectedAutocompleteIndex, matchingSlashCommands.count - 1)
                        applySlashCommandSelection(matchingSlashCommands[idx])
                    } else if !matchingAtSuggestions.isEmpty {
                        let idx = min(selectedAutocompleteIndex, matchingAtSuggestions.count - 1)
                        applyAtSuggestion(matchingAtSuggestions[idx])
                    } else {
                        submitFollowUp()
                    }
                }
                .onKeyPress(.downArrow) {
                    let count = !matchingSlashCommands.isEmpty ? matchingSlashCommands.count : matchingAtSuggestions.count
                    guard count > 0 else { return .ignored }
                    selectedAutocompleteIndex = (selectedAutocompleteIndex + 1) % count
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    let count = !matchingSlashCommands.isEmpty ? matchingSlashCommands.count : matchingAtSuggestions.count
                    guard count > 0 else { return .ignored }
                    selectedAutocompleteIndex = (selectedAutocompleteIndex - 1 + count) % count
                    return .handled
                }
                .onKeyPress(.tab) {
                    if !matchingSlashCommands.isEmpty {
                        let idx = min(selectedAutocompleteIndex, matchingSlashCommands.count - 1)
                        applySlashCommandSelection(matchingSlashCommands[idx])
                        return .handled
                    }
                    if !matchingAtSuggestions.isEmpty {
                        let idx = min(selectedAutocompleteIndex, matchingAtSuggestions.count - 1)
                        applyAtSuggestion(matchingAtSuggestions[idx])
                        return .handled
                    }
                    return .ignored
                }
                .onExitCommand {
                    if !matchingSlashCommands.isEmpty || !matchingAtSuggestions.isEmpty {
                        // First Escape dismisses only the autocomplete popover while keeping the cursor in the composer.
                        dismissedAutocompleteDraft = replyDraft
                    } else {
                        isComposerFocused = false
                        if let panel = NSApp.keyWindow as? OverlayPanel {
                            panel.resetFocusToCanvasSink()
                        }
                        dictation.stop()
                        onDismiss()
                    }
                }

                // Voice Dictation Mic Button (Apple On-Device Speech)
                Button {
                    dictation.toggle(currentText: replyDraft) { updated in
                        replyDraft = updated
                    }
                } label: {
                    Image(systemName: dictation.isListening ? "waveform.circle.fill" : "mic")
                        .font(.system(size: dictation.isListening ? 17 : 13, weight: .semibold))
                        .foregroundStyle(dictation.isListening ? Color.red : theme.textSecondary)
                        .symbolEffect(.pulse, isActive: dictation.isListening)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle().fill(dictation.isListening ? Color.red.opacity(0.16) : theme.subtleFill.opacity(0.7))
                        )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .summonTooltip(
                    dictation.isListening ? "Stop voice dictation" : "Voice dictation",
                    subtitle: dictation.isListening ? "Listening on-device…" : "Speak your message hands-free"
                )

                let canSend = (
                    !replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !pendingAttachmentPaths.isEmpty
                    || !pendingAttachedCards.isEmpty
                    || pendingClipboardText != nil
                ) && !isBusy
                Button {
                    submitFollowUp()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(canSend ? theme.accent : theme.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .summonTooltip("Send message (↵)")
            }

            // Compact Native Provider Controls Bar (Model, Permission Mode, Reasoning Effort, Folder)
            providerControlsBar(isBusy: isBusy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func providerControlsBar(isBusy: Bool) -> some View {
        let cap = capability

        HStack(spacing: 6) {
            // 1. Live Provider & Model Picker Popover
            AIAgentModelPickerView(
                cardType: card.cardType,
                selectedProviderId: payload.providerId,
                selectedModelId: payload.modelId,
                store: store,
                triggerStyle: .compactPill,
                isDisabled: isBusy
            ) { nextProvider, nextModel in
                store.updateCardAIOptions(
                    cardId: card.id,
                    providerId: nextProvider,
                    modelId: nextModel
                )
            }

            // 2. Permission / Access Mode Selector (for CLI Agents)
            if !cap.supportedPermissionModes.isEmpty {
                Menu {
                    ForEach(cap.supportedPermissionModes, id: \.self) { mode in
                        Button {
                            store.updateCardAIOptions(cardId: card.id, permissionMode: mode)
                        } label: {
                            HStack {
                                Image(systemName: mode.iconName)
                                Text(mode.displayName)
                                if payload.permissionMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: payload.permissionMode.iconName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(payload.permissionMode == .autonomousInWorktree ? .orange : theme.textSecondary)
                        Text(payload.permissionMode.shortLabel)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(theme.subtleFill))
                    .overlay(Capsule().strokeBorder(theme.border.opacity(0.5), lineWidth: 0.7))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(isBusy)
                .summonTooltip("Permission Mode: \(payload.permissionMode.displayName)")
            }

            // 3. Reasoning Effort Selector (Claude, Codex, Grok, OpenAI o3/GPT-5)
            if !cap.supportedEffortLevels.isEmpty {
                Menu {
                    ForEach(cap.supportedEffortLevels, id: \.self) { effort in
                        Button {
                            store.updateCardAIOptions(cardId: card.id, reasoningEffort: effort)
                        } label: {
                            HStack {
                                Text(effort.displayName)
                                if payload.reasoningEffort == effort {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "brain")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(payload.reasoningEffort == .default ? theme.textSecondary : theme.accent)
                        Text("Effort: \(payload.reasoningEffort.shortLabel)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(theme.subtleFill))
                    .overlay(Capsule().strokeBorder(theme.border.opacity(0.5), lineWidth: 0.7))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(isBusy)
                .summonTooltip("Reasoning Effort", subtitle: "Controls thinking depth on supported models")
            }

            Spacer(minLength: 4)

            // 3.5 Live Composer Token Estimate Pill (when user has draft or attached context)
            let draftTokenEstimate = estimatedComposerTokens
            if draftTokenEstimate > 0 {
                Text("~\(draftTokenEstimate) tok")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .foregroundStyle(draftTokenEstimate > 12_000 ? .orange : theme.textTertiary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(theme.subtleFill.opacity(0.75)))
                    .summonTooltip("Estimated prompt size", subtitle: "Includes your message, @Card context, and clipboard snippet")
            }

            // 4. Compact Working Folder Picker Pill (locked while an isolated Git worktree is active)
            let isWorktreeLocked = (runState.worktree != nil)
            Button {
                pickWorkingDirectory()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isWorktreeLocked ? "arrow.triangle.branch" : "folder")
                        .font(.system(size: 10, weight: .medium))
                    Text(URL(fileURLWithPath: activeWorkingDir).lastPathComponent)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(isWorktreeLocked ? theme.textTertiary : theme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(theme.subtleFill))
            }
            .buttonStyle(.plain)
            .disabled(isBusy || isWorktreeLocked)
            .summonTooltip(
                isWorktreeLocked
                    ? "Isolated worktree: \(runState.worktree?.branchName ?? "active")"
                    : "Working folder: \(TerminalPathNormalizer.normalizeForStorage(activeWorkingDir))",
                subtitle: isWorktreeLocked ? "Clean up the worktree to switch folders" : "Click to change folder"
            )
        }
    }

    // MARK: - Status Indicator & Helpers

    @ViewBuilder
    private var statusIndicator: some View {
        switch runState.status {
        case .running:
            ProgressView().controlSize(.small)
        case .needsInput:
            Circle().fill(Color.orange).frame(width: 9, height: 9)
        case .completed:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
        case .idle:
            Image(systemName: "sparkles").foregroundStyle(theme.accent)
        }
    }

    private func refreshWorkspaceDiscovery() {
        let dir = activeWorkingDir
        let sessionCmds = runState.sessionSlashCommands
        store.aiTaskManager.refreshGitBranch(for: card.id, directory: dir)
        refreshGitDiff()
        Task {
            async let cmds = AIWorkspaceCommandDiscovery.discoverSlashCommands(
                workingDirectory: dir,
                sessionCommands: sessionCmds
            )
            async let files = AIWorkspaceCommandDiscovery.discoverWorkspaceFiles(workingDirectory: dir)
            let (resolvedCmds, resolvedFiles) = await (cmds, files)
            discoveredSlashCommands = resolvedCmds
            discoveredWorkspaceFiles = resolvedFiles
        }
    }

    private func refreshGitDiff() {
        #if DIRECT_DISTRIBUTION
        let dir = activeWorkingDir
        isRefreshingDiff = true
        Task {
            let snap = await AIGitDiffReviewService.inspectChanges(in: dir)
            isRefreshingDiff = false
            gitDiffSnapshot = snap
        }
        #endif
    }

    private var estimatedComposerTokens: Int {
        var total = TokenEstimator.estimate(replyDraft).estimatedTokens
        if let clip = pendingClipboardText {
            total += TokenEstimator.estimate(clip).estimatedTokens
        }
        for chip in pendingAttachedCards {
            if let c = store.card(by: chip.id) {
                total += max(12, TokenEstimator.estimate(c.title).estimatedTokens + TokenEstimator.estimate(c.segments.map {
                    if case .text(let t) = $0 { return t }
                    return ""
                }.joined()).estimatedTokens)
            }
        }
        return total
    }

    private func sendGitReviewNote(filePath: String?, lineNumber: Int?, note: String) {
        let prefix: String = {
            if let filePath, let lineNumber {
                return "Review note on `\(filePath):\(lineNumber)`:\n"
            }
            if let filePath {
                return "Review note on `\(filePath)`:\n"
            }
            return "Review note on workspace changes:\n"
        }()
        let fullMessage = "\(prefix)\(note)"
        let attachments: [String] = {
            guard let filePath else { return [] }
            let resolved = AIMessageContentParser.resolveFilePath(filePath, workingDirectory: activeWorkingDir)
            return FileManager.default.fileExists(atPath: resolved) ? [resolved] : []
        }()
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        store.aiTaskManager.sendFollowUp(
            card: card,
            text: fullMessage,
            attachedFilePaths: attachments,
            workingDirectoryOverride: dirOverride
        )
    }

    private func draftCommitOrPRFromDiff(_ diff: AIGitDiffSnapshot) {
        let fileList = diff.files.prefix(25).map { "\($0.statusCode) \($0.path) (+\($0.additions) -\($0.deletions))" }.joined(separator: "\n")
        let boundedDiff = String(diff.rawDiff.prefix(28_000))
        let expanded = """
        Write a crisp conventional commit message (subject + concise bulleted body) and a short PR summary based on these current workspace changes on branch `\(diff.branchName ?? "HEAD")`:

        ### Changed Files
        \(fileList)

        ### Diff
        ```diff
        \(boundedDiff)
        ```
        """
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        store.aiTaskManager.sendFollowUp(
            card: card,
            text: "Draft commit message & PR summary for \(diff.files.count) changed \(diff.files.count == 1 ? "file" : "files")",
            attachedFilePaths: [],
            workingDirectoryOverride: dirOverride,
            expandedSlashPrompt: expanded
        )
    }

    private func saveAnswerAsSnippetCard(_ markdown: String) {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preferred = store.preferredNewCardColor(for: .snippet)
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: .snippet,
            title: AIOutputCanvasActions.suggestedCardTitle(from: trimmed, fallback: "AI Snippet"),
            cardDescription: "Saved from \(card.title.isEmpty ? "AI Chat" : card.title)",
            backgroundColorHex: preferred.backgroundHex,
            foregroundColorHex: preferred.foregroundHex,
            darkBackgroundColorHex: preferred.darkBackgroundHex,
            darkForegroundColorHex: preferred.darkForegroundHex,
            colorPresetId: preferred.colorPresetId,
            segments: [.text(trimmed)],
            terminalDirectory: "",
            terminalCommand: "",
            showMiniTerminalOnCard: false,
            browserURL: "https://google.com",
            typePayload: nil
        )
        switch store.tryCreateConfiguredCard(draft: draft) {
        case .success(let created):
            store.showToast("Saved Snippet “\(created.title)”")
        case .failure:
            break
        }
    }

    #if DIRECT_DISTRIBUTION
    private func pasteAnswerIntoPreviousApp(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = store.clipboard.publishPlainText(trimmed)
        guard AutoPasteService.canAutoPasteNow else {
            store.showToast("Copied to clipboard (grant Accessibility in Settings to auto-paste)")
            return
        }
        if let dismissAndPaste = store.onDismissAndAutoPaste {
            dismissAndPaste()
        } else {
            AutoPasteService.pasteIntoPreviousApp(store.previousFrontmostAppProvider?())
        }
        store.showToast("Pasted into previous app")
    }
    #endif

    private func saveAnswerAsScratchpadCard(_ markdown: String) {
        let preferred = store.preferredNewCardColor(for: .scratchpad)
        var payload = ScratchpadPayload()
        payload.markdown = markdown
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: .scratchpad,
            title: AIOutputCanvasActions.suggestedCardTitle(from: markdown, fallback: "AI Note"),
            cardDescription: "Saved from \(card.title.isEmpty ? "AI Chat" : card.title)",
            backgroundColorHex: preferred.backgroundHex,
            foregroundColorHex: preferred.foregroundHex,
            darkBackgroundColorHex: preferred.darkBackgroundHex,
            darkForegroundColorHex: preferred.darkForegroundHex,
            colorPresetId: preferred.colorPresetId,
            segments: [],
            terminalDirectory: "",
            terminalCommand: "",
            showMiniTerminalOnCard: false,
            browserURL: "https://google.com",
            typePayload: .scratchpad(payload)
        )
        switch store.tryCreateConfiguredCard(draft: draft) {
        case .success(let created):
            store.showToast("Saved Scratchpad “\(created.title)”")
        case .failure:
            break
        }
    }

    private func saveAnswerAsChecklistCard(_ markdown: String) {
        let extracted = AIOutputCanvasActions.extractChecklistItems(from: markdown)
        guard !extracted.isEmpty else {
            store.showToast("No checklist items found in response")
            return
        }
        let preferred = store.preferredNewCardColor(for: .checklist)
        var payload = ChecklistPayload()
        payload.items = extracted.map { ChecklistItem(text: $0) }
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: .checklist,
            title: AIOutputCanvasActions.suggestedCardTitle(from: markdown, fallback: "AI Checklist"),
            cardDescription: "Extracted from \(card.title.isEmpty ? "AI Chat" : card.title)",
            backgroundColorHex: preferred.backgroundHex,
            foregroundColorHex: preferred.foregroundHex,
            darkBackgroundColorHex: preferred.darkBackgroundHex,
            darkForegroundColorHex: preferred.darkForegroundHex,
            colorPresetId: preferred.colorPresetId,
            segments: [],
            terminalDirectory: "",
            terminalCommand: "",
            showMiniTerminalOnCard: false,
            browserURL: "https://google.com",
            typePayload: .checklist(payload)
        )
        switch store.tryCreateConfiguredCard(draft: draft) {
        case .success(let created):
            store.showToast("Created Checklist “\(created.title)” (\(extracted.count) items)")
        case .failure:
            break
        }
    }

    private func attachClipboardContext() {
        let pb = NSPasteboard.general
        // If clipboard holds a screenshot/image, save to a temporary PNG attachment
        if let imageData = pb.data(forType: .png) ?? pb.data(forType: .tiff),
           let image = NSImage(data: imageData),
           let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("summon-drop-clip-\(UUID().uuidString.prefix(8)).png")
            if (try? png.write(to: tempURL, options: .atomic)) != nil {
                if !pendingAttachmentPaths.contains(tempURL.path) {
                    pendingAttachmentPaths.append(tempURL.path)
                }
                store.showToast("Attached clipboard image")
                return
            }
        }
        if let text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            pendingClipboardText = String(text.prefix(40_000))
            isComposerFocused = true
            store.showToast("Attached clipboard text")
        } else {
            store.showToast("Clipboard is empty")
        }
    }

    private func applySlashCommandSelection(_ item: AISlashCommandItem) {
        if item.name == "clear" || item.name == "cost" {
            replyDraft = "/\(item.name)"
            submitFollowUp()
        } else if item.name == "clipboard" {
            replyDraft = ""
            attachClipboardContext()
        } else if item.name == "diff" {
            #if DIRECT_DISTRIBUTION
            if let snap = gitDiffSnapshot, snap.hasChanges {
                let summary = snap.files.prefix(20).map { "\($0.statusCode) \($0.path) (+\($0.additions) -\($0.deletions))" }.joined(separator: "\n")
                pendingClipboardText = String("### Git Diff (\(snap.branchName ?? "HEAD"))\n\(summary)\n\n```diff\n\(snap.rawDiff.prefix(30_000))\n```".prefix(40_000))
                replyDraft = ""
                isComposerFocused = true
                store.showToast("Attached workspace git diff (\(snap.files.count) files)")
            } else {
                replyDraft = ""
                refreshGitDiff()
                store.showToast("No uncommitted Git changes found in \(URL(fileURLWithPath: activeWorkingDir).lastPathComponent)")
            }
            #else
            replyDraft = ""
            store.showToast("Git diff inspection requires Summon Direct")
            #endif
        } else {
            replyDraft = "/\(item.name) "
            isComposerFocused = true
        }
    }

    private func applyAtSuggestion(_ suggestion: AtReferenceSuggestion) {
        switch suggestion {
        case .card(let id, let title, let cardType):
            if let atIdx = replyDraft.lastIndex(of: "@") {
                replyDraft = String(replyDraft[..<atIdx]) + "@\(title) "
            } else {
                replyDraft += "@\(title) "
            }
            if !pendingAttachedCards.contains(where: { $0.id == id }) {
                pendingAttachedCards.append(AttachedCardContextChip(id: id, title: title, cardType: cardType))
            }
            isComposerFocused = true
        case .file(let relativePath):
            applyAtFileSelection(relativePath)
        }
    }

    private func applyAtFileSelection(_ relativePath: String) {
        if let atIdx = replyDraft.lastIndex(of: "@") {
            replyDraft = String(replyDraft[..<atIdx]) + "@\(relativePath) "
        } else {
            replyDraft += "@\(relativePath) "
        }
        let fullPath = AIMessageContentParser.resolveFilePath(relativePath, workingDirectory: activeWorkingDir)
        if FileManager.default.fileExists(atPath: fullPath), !pendingAttachmentPaths.contains(fullPath) {
            pendingAttachmentPaths.append(fullPath)
        }
        isComposerFocused = true
    }

    private func pickWorkingDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.level = .floating
        if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
            store.setLocalTerminalDirectoryOverride(cardId: card.id, directory: nil)
            store.updateCardAIOptions(cardId: card.id, workingDirectory: url.path)
            store.aiTaskManager.updateEffectiveWorkingDirectory(for: card.id, directory: url.path)
            refreshWorkspaceDiscovery()
            refreshGitDiff()
        }
    }

    private func pickFollowUpAttachments() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.level = .floating
        if NativePanelPresenter.runModal(panel, store: store) == .OK {
            for url in panel.urls {
                let p = url.path
                if !pendingAttachmentPaths.contains(p) {
                    pendingAttachmentPaths.append(p)
                }
            }
        }
    }

    private func handleDroppedItems(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else {
                        url = item as? URL
                    }
                    guard let path = url?.path, !path.isEmpty else { return }
                    Task { @MainActor in
                        if !pendingAttachmentPaths.contains(path) {
                            pendingAttachmentPaths.append(path)
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data, let image = NSImage(data: data),
                          let tiff = image.tiffRepresentation,
                          let rep = NSBitmapImageRep(data: tiff),
                          let png = rep.representation(using: .png, properties: [:]) else { return }
                    let tempURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("summon-drop-\(UUID().uuidString.prefix(8)).png")
                    if (try? png.write(to: tempURL, options: .atomic)) != nil {
                        Task { @MainActor in
                            if !pendingAttachmentPaths.contains(tempURL.path) {
                                pendingAttachmentPaths.append(tempURL.path)
                            }
                        }
                    }
                }
            }
        }
        return accepted
    }

    private func submitFollowUp() {
        dictation.stop()
        let text = replyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let attachments = pendingAttachmentPaths
        let attachedCards = pendingAttachedCards
        let attachedClipboard = pendingClipboardText
        guard !text.isEmpty || !attachments.isEmpty || !attachedCards.isEmpty || attachedClipboard != nil else { return }

        // Expand built-in Summon slash prompts (`/checklist`, `/summarize`, `/snippet`) on ALL providers,
        // and expand discovered local `.md` slash commands/skills on non-Claude providers while keeping `/command` native for Claude Code.
        var expandedPrompt: String? = nil
        let canonicalProvider = canonicalizeAIProviderId(payload.providerId)
        if text.hasPrefix("/") {
            let parts = text.dropFirst().split(separator: " ", maxSplits: 1).map(String.init)
            if let cmdName = parts.first?.lowercased(),
               let matched = discoveredSlashCommands.first(where: { $0.name.lowercased() == cmdName }),
               let body = matched.promptBody, !body.isEmpty,
               (matched.source == .builtIn || canonicalProvider != "agent:claude-code") {
                let extraArgs = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                expandedPrompt = extraArgs.isEmpty ? body : "\(body)\n\nUser input:\n\(extraArgs)"
            }
        }

        // Inject attached Summon `@Card` context and/or Clipboard snippet cleanly into the model prompt
        // while keeping the user's visible chat bubble concise.
        var contextBlocks: [String] = []
        if !attachedCards.isEmpty {
            let runtimeSnapshot = store.buildRuntimeOutputSnapshot()
            for chip in attachedCards {
                if case .success(let resolved) = ReferenceResolver.resolveCard(
                    cardId: chip.id,
                    ownerProfileId: card.profileId,
                    snapshot: store.cardsById,
                    runtimeOutputs: runtimeSnapshot,
                    escapeUntrustedPlaceholders: false
                ), !resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    contextBlocks.append("### Context from Summon Card “\(chip.title)” (\(chip.cardType.displayName))\n\(resolved)")
                }
            }
        }
        if let clip = attachedClipboard, !clip.isEmpty {
            contextBlocks.append("### Attached Clipboard Context\n\(clip)")
        }
        if !contextBlocks.isEmpty {
            let base = expandedPrompt ?? text
            let joined = contextBlocks.joined(separator: "\n\n")
            expandedPrompt = base.isEmpty ? joined : "\(base)\n\n\(joined)"
        }

        let displayBubbleText: String = {
            if !text.isEmpty { return text }
            if !attachedCards.isEmpty {
                return attachedCards.map { "@\($0.title)" }.joined(separator: " ")
            }
            if attachedClipboard != nil { return "(Attached clipboard)" }
            return ""
        }()

        replyDraft = ""
        pendingAttachmentPaths = []
        pendingAttachedCards = []
        pendingClipboardText = nil
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        store.aiTaskManager.sendFollowUp(
            card: card,
            text: displayBubbleText,
            attachedFilePaths: attachments,
            workingDirectoryOverride: dirOverride,
            expandedSlashPrompt: expandedPrompt
        )
    }

    private func requestCleanUp() async {
        if let inspection = await store.aiTaskManager.inspectWorktreeForCleanup(cardId: card.id),
           !inspection.status.isClean {
            dirtyCleanupPrompt = inspection
        } else {
            await store.aiTaskManager.cleanUp(cardId: card.id)
        }
    }
}
