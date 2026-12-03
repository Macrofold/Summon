import SwiftUI
import AppKit

/// Compact live Token / Word / Character footer pill with clickable per-child `@Card` breakdown popover
/// and optional amber budget warning (`EXP09`, `OQ-COMP-03`).
struct TokenMetricsFooterView: View {
    let card: Card
    let store: CanvasStore
    @State private var showBreakdown: Bool = false
    @State private var budgetDraft: String = ""
    @Environment(\.resolvedTheme) private var theme

    private var report: ComposedTokenReport {
        TokenEstimator.analyzeCard(
            card: card,
            snapshot: store.cardsById,
            runtimeOutputs: store.buildRuntimeOutputSnapshot()
        )
    }

    var body: some View {
        let rep = report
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
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 78)
                    Button("Set") {
                        let parsed = Int(budgetDraft.trimmingCharacters(in: .whitespacesAndNewlines))
                        var opts = card.typePayload.baseOptionsPayload
                        opts.tokenBudgetWarning = (parsed ?? 0) > 0 ? parsed : nil
                        if case .baseOptions = card.typePayload {
                            store.updateCardTypePayload(cardId: card.id, typePayload: .baseOptions(opts))
                        } else if case .none = card.typePayload {
                            store.updateCardTypePayload(cardId: card.id, typePayload: .baseOptions(opts))
                        }
                    }
                    .controlSize(.small)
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

    @State private var promptText: String = ""
    @State private var systemText: String = ""
    @State private var workingDirText: String = ""
    @State private var baseBranchText: String = ""
    @State private var branchPatternText: String = ""
    @State private var setupCommandText: String = ""

    private var payload: AITaskPayload {
        card.typePayload.aiTaskPayload ?? AITaskPayload()
    }

    private var isCLIAgent: Bool {
        payload.providerId.hasPrefix("agent:")
    }

    var body: some View {
        let groups = store.aiAgentRegistry.groupedOptions(for: .aiTask)
        let banner = store.aiAgentRegistry.availabilityBanner(for: payload.providerId)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI Task Configuration")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.activateCard(cardId: card.id, forceNewAITaskRun: true)
                } label: {
                    Label("Run Task", systemImage: "play.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            // Unified Grouped Model & Agent Picker
            HStack(spacing: 8) {
                Text("Agent / Model")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 104, alignment: .leading)
                Picker("", selection: Binding(
                    get: { "\(payload.providerId)|\(payload.modelId)" },
                    set: { combined in
                        let parts = combined.split(separator: "|", maxSplits: 1).map(String.init)
                        guard parts.count == 2 else { return }
                        mutatePayload { p in
                            p.providerId = parts[0]
                            p.modelId = parts[1]
                        }
                    }
                )) {
                    let currentKey = "\(payload.providerId)|\(payload.modelId)"
                    let allKeys = Set(groups.flatMap(\.options).map(\.id))
                    if !allKeys.contains(currentKey) {
                        Text("\(payload.providerId) · \(payload.modelId)").tag(currentKey)
                    }
                    ForEach(groups, id: \.category) { group in
                        Section(group.category.displayTitle) {
                            ForEach(group.options) { opt in
                                Text(opt.isReady ? opt.displayName : "\(opt.displayName) (Setup needed)")
                                    .tag(opt.id)
                            }
                        }
                    }
                }
                .labelsHidden()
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

            // Task Prompt (supports {{placeholders}} and @ refs)
            VStack(alignment: .leading, spacing: 4) {
                Text("Task Prompt (supports {{placeholders}} & @ references)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextEditor(text: $promptText)
                    .font(.system(size: 12.5))
                    .frame(minHeight: 88, maxHeight: 160)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                    .onChange(of: promptText) { _, newValue in
                        mutatePayload { p in
                            p.promptSegments = newValue.isEmpty ? [] : [.text(newValue)]
                        }
                    }
            }

            DisclosureGroup("System / Role Instructions (Optional)") {
                TextEditor(text: $systemText)
                    .font(.system(size: 12))
                    .frame(minHeight: 54, maxHeight: 100)
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.04)))
                    .onChange(of: systemText) { _, newValue in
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

            if isCLIAgent {
                Divider().opacity(0.35)
                Text("Workspace, Branch & Git Worktree Isolation")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("Working directory (~)", text: $workingDirText)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: workingDirText) { _, val in
                            mutatePayload { $0.workingDirectory = TerminalPathNormalizer.normalizeForStorage(val) }
                        }
                    Button("Choose…") {
                        pickFolder { path in
                            workingDirText = TerminalPathNormalizer.normalizeForStorage(path)
                            mutatePayload { $0.workingDirectory = workingDirText }
                        }
                    }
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
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: baseBranchText) { _, val in mutatePayload { $0.baseBranch = val } }
                        TextField("Branch pattern", text: $branchPatternText)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: branchPatternText) { _, val in mutatePayload { $0.branchPattern = val } }
                    }
                    Toggle("Copy untracked .env* files locally (0600, never staged)", isOn: Binding(
                        get: { payload.copyUntrackedEnv },
                        set: { val in mutatePayload { $0.copyUntrackedEnv = val } }
                    ))
                    .toggleStyle(.switch)
                    TextField("Optional post-worktree setup command (e.g. npm ci --prefer-offline)", text: $setupCommandText)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: setupCommandText) { _, val in mutatePayload { $0.setupCommand = val } }
                }

                Picker("Permission Mode", selection: Binding(
                    get: { payload.permissionMode },
                    set: { val in mutatePayload { $0.permissionMode = val } }
                )) {
                    ForEach(AITaskPermissionMode.allCases, id: \.self) { m in
                        Text(m.displayName).tag(m)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .onAppear { syncFields() }
        .onChange(of: card.id) { _, _ in syncFields() }
    }

    private func syncFields() {
        let p = payload
        promptText = p.promptSegments.compactMap { if case .text(let s) = $0 { return s } else { return nil } }.joined()
        systemText = p.systemInstructions
        workingDirText = p.workingDirectory
        baseBranchText = p.baseBranch
        branchPatternText = p.branchPattern
        setupCommandText = p.setupCommand
        Task { await store.aiAgentRegistry.refreshAll(customProfiles: store.customCLIAgents) }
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
        if panel.runModal() == .OK, let url = panel.url {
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

    private var payload: AIChatPayload {
        card.typePayload.aiChatPayload ?? AIChatPayload()
    }

    var body: some View {
        let groups = store.aiAgentRegistry.groupedOptions(for: .aiChat)
        let banner = store.aiAgentRegistry.availabilityBanner(for: payload.providerId)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI Quick Chat Configuration")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.activateCard(cardId: card.id)
                } label: {
                    Label("Open Chat", systemImage: "bubble.left.and.text.bubble.right")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text("CLI Agent")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 96, alignment: .leading)
                Picker("", selection: Binding(
                    get: { "\(payload.providerId)|\(payload.modelId)" },
                    set: { combined in
                        let parts = combined.split(separator: "|", maxSplits: 1).map(String.init)
                        guard parts.count == 2 else { return }
                        mutatePayload { p in
                            p.providerId = parts[0]
                            p.modelId = parts[1]
                        }
                    }
                )) {
                    let currentKey = "\(payload.providerId)|\(payload.modelId)"
                    let allKeys = Set(groups.flatMap(\.options).map(\.id))
                    if !allKeys.contains(currentKey) {
                        Text("\(payload.providerId) · \(payload.modelId)").tag(currentKey)
                    }
                    ForEach(groups, id: \.category) { group in
                        ForEach(group.options) { opt in
                            Text(opt.isReady ? opt.displayName : "\(opt.displayName) (Setup needed)")
                                .tag(opt.id)
                        }
                    }
                }
                .labelsHidden()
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

            HStack(spacing: 8) {
                TextField("Working directory (~)", text: $workingDirText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: workingDirText) { _, val in
                        mutatePayload { $0.workingDirectory = TerminalPathNormalizer.normalizeForStorage(val) }
                    }
                Button("Choose…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.level = .floating
                    if panel.runModal() == .OK, let url = panel.url {
                        workingDirText = TerminalPathNormalizer.normalizeForStorage(url.path)
                        mutatePayload { $0.workingDirectory = workingDirText }
                    }
                }
            }

            Toggle("Start each session in an isolated Git worktree", isOn: Binding(
                get: { payload.worktreeMode == .isolatedWorktree },
                set: { on in mutatePayload { $0.worktreeMode = on ? .isolatedWorktree : .off } }
            ))
            .toggleStyle(.switch)

            if payload.worktreeMode == .isolatedWorktree {
                TextField("Base branch (main)", text: $baseBranchText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: baseBranchText) { _, val in mutatePayload { $0.baseBranch = val } }
                Toggle("Copy untracked .env* files (0600)", isOn: Binding(
                    get: { payload.copyUntrackedEnv },
                    set: { val in mutatePayload { $0.copyUntrackedEnv = val } }
                ))
                .toggleStyle(.switch)
            }

            TextField("Optional initial kickoff prompt or /command", text: $initialPromptText)
                .textFieldStyle(.roundedBorder)
                .onChange(of: initialPromptText) { _, val in mutatePayload { $0.initialPrompt = val } }

            Toggle("Notify when minimized session waits for input", isOn: Binding(
                get: { payload.notifyOnIdlePrompt },
                set: { val in mutatePayload { $0.notifyOnIdlePrompt = val } }
            ))
            .toggleStyle(.switch)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .onAppear {
            workingDirText = payload.workingDirectory
            baseBranchText = payload.baseBranch
            initialPromptText = payload.initialPrompt
            Task { await store.aiAgentRegistry.refreshAll(customProfiles: store.customCLIAgents) }
        }
    }

    private func mutatePayload(_ update: (inout AIChatPayload) -> Void) {
        var next = payload
        update(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .aiChat(next))
    }
}
