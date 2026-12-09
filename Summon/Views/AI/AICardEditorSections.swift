import SwiftUI
import AppKit

/// Shared human-readable display name for an AI provider & model pair (used across AI windows & pickers).
@MainActor
func formatAIProviderDisplayName(providerId: String, modelId: String, registry: AIAgentRegistry) -> String {
    let canonical = canonicalizeAIProviderId(providerId)
    let providerName: String
    if let detected = registry.detectedCLIAgents.first(where: { $0.id == canonical }) {
        providerName = detected.name
    } else if canonical == "agent:claude-code" {
        providerName = "Claude Code"
    } else if canonical == "agent:codex" {
        providerName = "OpenAI Codex"
    } else if canonical == "agent:gemini" {
        providerName = "Gemini CLI"
    } else if canonical == "agent:grok" {
        providerName = "Grok CLI"
    } else if canonical == "apple:foundation" {
        providerName = "Apple Intelligence"
    } else if canonical.hasPrefix("ollama:") {
        providerName = "Ollama"
    } else if let byok = BYOKProviderKind(rawValue: canonical) {
        providerName = byok.displayName
    } else {
        providerName = canonical
    }
    if modelId.isEmpty || modelId == "default" {
        return providerName
    }
    return "\(providerName) · \(modelId)"
}

/// Reusable inline `@Card`-preserving prompt segment editor powered by `ReferenceTextEditorView` (TextKit 2).
/// Preserves exact interleaved text and `@Card` order across `AI Task` and `Launcher` Shortcut input editors
/// and supports live `@` typeahead autocomplete as well as the `+ Add @Card` menu.
struct SegmentPromptEditorView: View {
    let cardId: UUID
    let profileId: UUID
    let label: String
    let segments: [ContentSegment]
    let store: CanvasStore
    let onUpdateSegments: ([ContentSegment]) -> Void

    @State private var mentionSession = AtMentionSession()
    @State private var activeTextView: ReferenceNSTextView?
    @State private var localReloadVersion: Int = 0
    @Environment(\.resolvedTheme) private var theme

    private var linkableProseCards: [Card] {
        store.activeProfileCardsSorted.filter { candidate in
            CardBehaviorRegistry.descriptor(for: candidate.cardType).isProseReferenceTarget
                && ReferenceGraph.validateReference(
                    from: cardId,
                    to: candidate.id,
                    in: profileId,
                    cardsById: store.cardsById,
                    requireProseReferenceTarget: true
                ) == nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    if linkableProseCards.isEmpty {
                        Text("No referenceable cards in profile")
                    } else {
                        ForEach(linkableProseCards) { candidate in
                            Button("@\(candidate.displayTitle)") {
                                if let tv = activeTextView {
                                    tv.insertCardReferenceAtSelection(candidate)
                                } else {
                                    var next = segments
                                    next.append(.reference(CardReference(targetCardId: candidate.id)))
                                    onUpdateSegments(ContentSegment.normalized(next))
                                    localReloadVersion &+= 1
                                }
                            }
                        }
                    }
                } label: {
                    Label("Add @Card", systemImage: "at")
                        .font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            ZStack(alignment: .topLeading) {
                ReferenceTextEditorView(
                    cardId: cardId,
                    segments: segments,
                    reloadVersion: localReloadVersion &+ store.editorReloadVersion,
                    initialCaretLocation: 0,
                    readingTextScale: store.settings.readingTextScale,
                    resolvedTheme: theme,
                    store: store,
                    mentionSession: mentionSession,
                    onSegmentsChanged: { nextSegments, _ in
                        onUpdateSegments(ContentSegment.normalized(nextSegments))
                    },
                    onEditChildCard: { childId in
                        store.openEditor(for: childId, pushCurrentToBackStack: true)
                    },
                    onCaretChanged: { _ in },
                    onShowTransientError: { message in
                        store.errorBanner = message
                    },
                    onTextViewReady: { textView in
                        activeTextView = textView
                    }
                )
                .frame(minHeight: 92, maxHeight: 168)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )

                if mentionSession.isOpen {
                    let anchorX = min(max(8, mentionSession.caretAnchorRect.minX), 200)
                    let anchorY = min(mentionSession.caretAnchorRect.maxY + 4, 120)
                    AtMentionPickerView(
                        session: mentionSession,
                        store: store,
                        onSelectCard: { selectedCard in
                            activeTextView?.insertMentionReference(for: selectedCard)
                        },
                        onDismiss: {
                            activeTextView?.closeMentionPicker()
                        }
                    )
                    .offset(x: anchorX, y: anchorY)
                    .zIndex(50)
                }
            }
        }
        .zIndex(mentionSession.isOpen ? 50 : 0)
        .onDisappear {
            activeTextView?.closeMentionPicker()
        }
    }
}

/// Compact live Token / Word / Character footer pill with debounced off-main-actor computation (~180 ms),
/// clickable per-child `@Card` breakdown popover, and amber budget warning (`EXP09`, `OQ-COMP-03`).
struct TokenMetricsFooterView: View {
    let card: Card
    let store: CanvasStore
    @State private var showBreakdown: Bool = false
    @State private var budgetDraft: String = ""
    @State private var cachedReport: ComposedTokenReport = ComposedTokenReport(total: .zero, breakdown: [], budgetLimit: nil)
    @Environment(\.resolvedTheme) private var theme

    private var refreshKey: Int {
        var h = Hasher()
        h.combine(card.id)
        h.combine(card.updatedAt)
        h.combine(card.segments)
        h.combine(card.typePayload)
        h.combine(store.totalCardCount)
        for targetId in card.allOutgoingReferencedCardIds {
            h.combine(targetId)
            h.combine(store.cardsById[targetId]?.updatedAt)
        }
        return h.finalize()
    }

    var body: some View {
        let rep = cachedReport
        Button {
            budgetDraft = rep.budgetLimit.map(String.init) ?? ""
            showBreakdown.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: rep.isOverBudget ? "exclamationmark.triangle.fill" : "gauge.with.dots.needle.33percent")
                    .font(.system(size: 10.5))
                if let limit = rep.budgetLimit, rep.isOverBudget {
                    Text("~\(rep.total.estimatedTokens) / \(limit) tok")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                } else {
                    Text(rep.total.detailedFooterText)
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .foregroundStyle(rep.isOverBudget ? Color.orange : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(rep.isOverBudget ? Color.orange.opacity(0.14) : Color.primary.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
        .task(id: refreshKey) {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            let cardSnapshot = card
            let cardsSnapshot = store.cardsById
            let runtimeSnapshot = store.buildRuntimeOutputSnapshot()
            let report = await Task.detached(priority: .utility) {
                TokenEstimator.analyzeCard(
                    card: cardSnapshot,
                    snapshot: cardsSnapshot,
                    runtimeOutputs: runtimeSnapshot
                )
            }.value
            guard !Task.isCancelled else { return }
            cachedReport = report
        }
        .popover(isPresented: $showBreakdown, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Resolved Output Metrics")
                    .font(.system(size: 12.5, weight: .semibold))

                if rep.breakdown.isEmpty {
                    Text("Empty output")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rep.breakdown) { entry in
                        HStack {
                            Text(entry.label)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text("~\(entry.metrics.estimatedTokens) tok · \(entry.metrics.words)w")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Divider().opacity(0.4)

                HStack(spacing: 6) {
                    Text("Token warning limit:")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    TextField("None", text: $budgetDraft)
                        .summonInputWell(horizontalPadding: 7, verticalPadding: 4)
                        .frame(width: 78)
                    Button("Set") {
                        let parsed = Int(budgetDraft.trimmingCharacters(in: .whitespacesAndNewlines))
                        let limit = (parsed ?? 0) > 0 ? parsed : nil
                        store.setTokenBudgetWarning(cardId: card.id, limit: limit)
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }

                if rep.total.hasApproximatePlaceholders {
                    Text("~ Estimate includes default values for interactive {{placeholders}}.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .frame(width: 290)
        }
    }
}

/// Shared Card Editor configuration UI for `AI Task` cards (`EXP07`, `ai-task-cards.md` §2).
struct AITaskEditorSectionView: View {
    let card: Card
    let store: CanvasStore

    @State private var systemText: String = ""
    @State private var workingDirText: String = ""
    @State private var baseBranchText: String = ""
    @State private var branchPatternText: String = ""
    @State private var setupCommandText: String = ""
    @State private var isHydrating: Bool = false

    private var payload: AITaskPayload {
        card.typePayload.aiTaskPayload ?? AITaskPayload()
    }

    private var isCLIAgent: Bool {
        payload.providerId.hasPrefix("agent:")
    }

    var body: some View {
        let banner = store.aiAgentRegistry.availabilityBanner(for: payload.providerId)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("AI Task Configuration")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                ProviderBrandLabelView(
                    providerId: payload.providerId,
                    displayName: formatAIProviderDisplayName(providerId: payload.providerId, modelId: payload.modelId, registry: store.aiAgentRegistry),
                    logoSize: 15,
                    fontSize: 11
                )
            }

            // Unified Grouped Model & Agent Picker
            HStack(spacing: 8) {
                Text("Agent / Model")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 104, alignment: .leading)
                AIAgentModelPickerView(
                    cardType: .aiTask,
                    selectedProviderId: payload.providerId,
                    selectedModelId: payload.modelId,
                    store: store,
                    triggerStyle: .formField
                ) { nextProvider, nextModel in
                    store.updateCardAIOptions(cardId: card.id, providerId: nextProvider, modelId: nextModel)
                }
            }

            if let banner {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
            }

            // Task Prompt (preserves @Card reference segments & supports live {{placeholders}})
            SegmentPromptEditorView(
                cardId: card.id,
                profileId: card.profileId,
                label: "Task Prompt (supports {{placeholders}} & @ references)",
                segments: payload.promptSegments,
                store: store
            ) { nextSegments in
                mutatePayload { $0.promptSegments = nextSegments }
            }

            SummonCollapsibleSection("System / Role Instructions (Optional)") {
                TextEditor(text: $systemText)
                    .font(.system(size: 12))
                    .frame(minHeight: 54, maxHeight: 100)
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.04)))
                    .onChange(of: systemText) { _, newValue in
                        guard !isHydrating, newValue != payload.systemInstructions else { return }
                        mutatePayload { $0.systemInstructions = newValue }
                    }
            }
            .font(.system(size: 11.5, weight: .medium))

            // Completion & Notifications
            HStack(spacing: 12) {
                Picker("Delivery", selection: Binding(
                    get: { payload.deliveryMode },
                    set: { val in mutatePayload { $0.deliveryMode = val } }
                )) {
                    ForEach(AITaskDeliveryMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Picker("Notify", selection: Binding(
                    get: { payload.notifyMode },
                    set: { val in mutatePayload { $0.notifyMode = val } }
                )) {
                    ForEach(AITaskNotifyMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }

            if isCLIAgent && AIAgentRegistry.isDirectEdition {
                Divider().opacity(0.35)
                Text("Workspace, Branch & Git Worktree Isolation")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("Working directory (~)", text: $workingDirText)
                        .summonInputWell()
                        .onChange(of: workingDirText) { _, val in
                            let normalized = TerminalPathNormalizer.normalizeForStorage(val)
                            guard !isHydrating, normalized != payload.workingDirectory else { return }
                            mutatePayload { $0.workingDirectory = normalized }
                        }
                    Button("Choose…") {
                        pickFolder { path in
                            workingDirText = TerminalPathNormalizer.normalizeForStorage(path)
                            mutatePayload { $0.workingDirectory = workingDirText }
                        }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }

                Picker("Isolation", selection: Binding(
                    get: { payload.worktreeMode },
                    set: { val in mutatePayload { $0.worktreeMode = val } }
                )) {
                    ForEach(AITaskWorktreeMode.allCases, id: \.self) { m in
                        Text(m.displayName).tag(m)
                    }
                }

                if payload.worktreeMode == .isolatedWorktree {
                    HStack(spacing: 8) {
                        TextField("Base branch (main)", text: $baseBranchText)
                            .summonInputWell()
                            .onChange(of: baseBranchText) { _, val in
                                guard !isHydrating, val != payload.baseBranch else { return }
                                mutatePayload { $0.baseBranch = val }
                            }
                        TextField("Branch pattern", text: $branchPatternText)
                            .summonInputWell()
                            .onChange(of: branchPatternText) { _, val in
                                guard !isHydrating, val != payload.branchPattern else { return }
                                mutatePayload { $0.branchPattern = val }
                            }
                    }
                    Toggle("Copy untracked .env* files locally (0600, never staged)", isOn: Binding(
                        get: { payload.copyUntrackedEnv },
                        set: { val in mutatePayload { $0.copyUntrackedEnv = val } }
                    ))
                    .toggleStyle(.switch)
                    TextField("Optional post-worktree setup command (e.g. npm ci --prefer-offline)", text: $setupCommandText)
                        .summonInputWell()
                        .onChange(of: setupCommandText) { _, val in
                            guard !isHydrating, val != payload.setupCommand else { return }
                            mutatePayload { $0.setupCommand = val }
                        }
                }

                let taskCap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
                if !taskCap.supportedPermissionModes.isEmpty {
                    Picker("Permission Mode", selection: Binding(
                        get: { taskCap.clampPermissionMode(payload.permissionMode) },
                        set: { val in mutatePayload { $0.permissionMode = val } }
                    )) {
                        ForEach(taskCap.supportedPermissionModes, id: \.self) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                }
            }

            let cap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
            if !cap.supportedEffortLevels.isEmpty {
                Picker("Reasoning Effort", selection: Binding(
                    get: { cap.clampReasoningEffort(payload.reasoningEffort) },
                    set: { val in mutatePayload { $0.reasoningEffort = val } }
                )) {
                    ForEach(cap.supportedEffortLevels, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .onAppear { syncFields() }
        .onChange(of: card.id) { _, _ in syncFields() }
        .onChange(of: card.updatedAt) { _, _ in
            guard !isHydrating else { return }
            let p = payload
            if systemText != p.systemInstructions { systemText = p.systemInstructions }
            if workingDirText != p.workingDirectory { workingDirText = p.workingDirectory }
            if baseBranchText != p.baseBranch { baseBranchText = p.baseBranch }
            if branchPatternText != p.branchPattern { branchPatternText = p.branchPattern }
            if setupCommandText != p.setupCommand { setupCommandText = p.setupCommand }
        }
    }

    private func syncFields() {
        isHydrating = true
        let p = payload
        systemText = p.systemInstructions
        workingDirText = p.workingDirectory
        baseBranchText = p.baseBranch
        branchPatternText = p.branchPattern
        setupCommandText = p.setupCommand
        DispatchQueue.main.async { isHydrating = false }
        let registry = store.aiAgentRegistry
        let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
        if stale && !registry.isRefreshing {
            Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
        }
    }

    private func mutatePayload(_ update: (inout AITaskPayload) -> Void) {
        var next = payload
        update(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .aiTask(next))
    }

    private func pickFolder(completion: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.level = .floating
        if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
            completion(url.path)
        }
    }
}

/// Shared Card Editor configuration UI for `AI Quick Chat` cards (`EXP07`, `ai-quick-chat-cards.md`).
struct AIChatEditorSectionView: View {
    let card: Card
    let store: CanvasStore

    @State private var workingDirText: String = ""
    @State private var baseBranchText: String = ""
    @State private var initialPromptText: String = ""
    @State private var systemText: String = ""
    @State private var isHydrating: Bool = false

    private var payload: AIChatPayload {
        card.typePayload.aiChatPayload ?? AIChatPayload()
    }

    var body: some View {
        let banner = store.aiAgentRegistry.availabilityBanner(for: payload.providerId)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("AI Quick Chat Configuration")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                ProviderBrandLabelView(
                    providerId: payload.providerId,
                    displayName: formatAIProviderDisplayName(providerId: payload.providerId, modelId: payload.modelId, registry: store.aiAgentRegistry),
                    logoSize: 15,
                    fontSize: 11
                )
            }

            HStack(spacing: 8) {
                Text("Agent / Model")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 96, alignment: .leading)
                AIAgentModelPickerView(
                    cardType: .aiChat,
                    selectedProviderId: payload.providerId,
                    selectedModelId: payload.modelId,
                    store: store,
                    triggerStyle: .formField
                ) { nextProvider, nextModel in
                    store.updateCardAIOptions(cardId: card.id, providerId: nextProvider, modelId: nextModel)
                }
            }

            let chatCap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
            if AIAgentRegistry.isDirectEdition && !chatCap.supportedPermissionModes.isEmpty {
                Picker("Permission Mode", selection: Binding(
                    get: { chatCap.clampPermissionMode(payload.permissionMode) },
                    set: { val in mutatePayload { $0.permissionMode = val } }
                )) {
                    ForEach(chatCap.supportedPermissionModes, id: \.self) { m in
                        Text(m.displayName).tag(m)
                    }
                }
            }
            if !chatCap.supportedEffortLevels.isEmpty {
                Picker("Reasoning Effort", selection: Binding(
                    get: { chatCap.clampReasoningEffort(payload.reasoningEffort) },
                    set: { val in mutatePayload { $0.reasoningEffort = val } }
                )) {
                    ForEach(chatCap.supportedEffortLevels, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
            }

            if let banner {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                    Text(banner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
            }

            if chatCap.isCLIAgent && AIAgentRegistry.isDirectEdition {
                HStack(spacing: 8) {
                    TextField("Working directory (~)", text: $workingDirText)
                        .summonInputWell()
                        .onChange(of: workingDirText) { _, val in
                            let normalized = TerminalPathNormalizer.normalizeForStorage(val)
                            guard !isHydrating, normalized != payload.workingDirectory else { return }
                            mutatePayload { $0.workingDirectory = normalized }
                        }
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.level = .floating
                        if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
                            workingDirText = TerminalPathNormalizer.normalizeForStorage(url.path)
                            mutatePayload { $0.workingDirectory = workingDirText }
                        }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }

                Toggle("Start each session in an isolated Git worktree", isOn: Binding(
                    get: { payload.worktreeMode == .isolatedWorktree },
                    set: { on in mutatePayload { $0.worktreeMode = on ? .isolatedWorktree : .off } }
                ))
                .toggleStyle(.switch)

                if payload.worktreeMode == .isolatedWorktree {
                    TextField("Base branch (main)", text: $baseBranchText)
                        .summonInputWell()
                        .onChange(of: baseBranchText) { _, val in
                            guard !isHydrating, val != payload.baseBranch else { return }
                            mutatePayload { $0.baseBranch = val }
                        }
                    Toggle("Copy untracked .env* files (0600)", isOn: Binding(
                        get: { payload.copyUntrackedEnv },
                        set: { val in mutatePayload { $0.copyUntrackedEnv = val } }
                    ))
                    .toggleStyle(.switch)
                }
            }

            TextField("Optional initial kickoff prompt or /command", text: $initialPromptText)
                .summonInputWell()
                .onChange(of: initialPromptText) { _, val in
                    guard !isHydrating, val != payload.initialPrompt else { return }
                    mutatePayload { $0.initialPrompt = val }
                }

            SummonCollapsibleSection("System / Role Instructions (Optional)") {
                TextEditor(text: $systemText)
                    .font(.system(size: 12))
                    .frame(minHeight: 54, maxHeight: 100)
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.04)))
                    .onChange(of: systemText) { _, newValue in
                        guard !isHydrating, newValue != payload.systemInstructions else { return }
                        mutatePayload { $0.systemInstructions = newValue }
                    }
            }
            .font(.system(size: 11.5, weight: .medium))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .onAppear { syncChatFields() }
        .onChange(of: card.id) { _, _ in syncChatFields() }
        .onChange(of: card.updatedAt) { _, _ in
            guard !isHydrating else { return }
            if workingDirText != payload.workingDirectory { workingDirText = payload.workingDirectory }
            if baseBranchText != payload.baseBranch { baseBranchText = payload.baseBranch }
            if initialPromptText != payload.initialPrompt { initialPromptText = payload.initialPrompt }
            if systemText != payload.systemInstructions { systemText = payload.systemInstructions }
        }
    }

    private func syncChatFields() {
        isHydrating = true
        workingDirText = payload.workingDirectory
        baseBranchText = payload.baseBranch
        initialPromptText = payload.initialPrompt
        systemText = payload.systemInstructions
        DispatchQueue.main.async { isHydrating = false }
        let registry = store.aiAgentRegistry
        let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
        if stale && !registry.isRefreshing {
            Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
        }
    }

    private func mutatePayload(_ update: (inout AIChatPayload) -> Void) {
        var next = payload
        update(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .aiChat(next))
    }
}
