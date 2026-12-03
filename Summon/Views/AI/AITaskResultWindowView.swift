import SwiftUI
import AppKit

/// Movable, 8-edge-resizable AI Task Result & Follow-Up Chat Window (`EXP07`, `ai-task-cards.md` §4).
/// Displays clean UI-fied Markdown answers, collapsible Thinking & Tool Activity traces,
/// instant inline Approve/Deny banners for `control_request` stalls, 1-click Raw Log toggle,
/// Worktree inspection & dirty-worktree Clean Up confirmation, and multi-turn Reply input.
struct AITaskResultWindowView: View {
    let card: Card
    let store: CanvasStore
    let onPinCard: (UUID) -> Void
    let onDismiss: () -> Void

    @State private var showRawLog: Bool = false
    @State private var expandedTraceMessageIds: Set<UUID> = []
    @State private var replyDraft: String = ""
    @State private var dirtyCleanupPrompt: (info: ManagedWorktreeInfo, status: WorktreeDirtyStatus)? = nil
    @Environment(\.resolvedTheme) private var theme

    private var payload: AITaskPayload {
        card.typePayload.aiTaskPayload ?? AITaskPayload()
    }

    private var runState: AITaskRunState {
        store.aiTaskManager.state(for: card.id)
    }

    private var adaptedFrame: CGRect {
        let usable = store.usableCanvasSize
        let defaultSize = AITaskPayload.defaultExpandedSize
        let minW = min(520.0, max(340, usable.width - 24))
        let minH = min(380.0, max(260, usable.height - 24))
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
            surface: .aiTaskWindow(card.id),
            layerPriority: 30,
            subOrder: store.floatingWindowZOrderIndex(for: .aiTaskWindow(card.id)),
            baseFrame: adaptedFrame,
            minSize: CGSize(width: 520, height: 380),
            cornerRadius: 15,
            elevation: 26,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitAITaskExpandedFrame(cardId: card.id, frame: finalFrame)
            },
            header: {
                // Header Chrome
                HStack(spacing: 8) {
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.65))
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Close window (⌘W)", subtitle: "Keeps your task output and session history")

                    statusIndicator

                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title)
                            .font(.system(size: 13.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            ProviderBrandLabelView(
                                providerId: payload.providerId,
                                displayName: providerLabel,
                                logoSize: 13,
                                fontSize: 10.5
                            )
                            if let wt = runState.worktree {
                                Button {
                                    NSWorkspace.shared.open(URL(fileURLWithPath: wt.worktreePath))
                                } label: {
                                    Label(wt.branchName, systemImage: "arrow.triangle.branch")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(theme.accent.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Reveal Git worktree folder")
                            }
                        }
                    }

                    Spacer(minLength: 6)

                    Picker("", selection: $showRawLog) {
                        Text("Clean UI").tag(false)
                        Text("Raw Log").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 148)

                    if runState.status == .running || runState.status == .needsInput {
                        Button {
                            store.aiTaskManager.stopRun(cardId: card.id)
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .controlSize(.small)
                    } else {
                        Button {
                            store.activateCard(cardId: card.id, forceNewAITaskRun: true)
                        } label: {
                            Label("Run Again", systemImage: "arrow.clockwise")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .controlSize(.small)
                    }

                    Button {
                        onPinCard(card.id)
                    } label: {
                        Image(systemName: "pin")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Pin to desktop", subtitle: "Float this task output over other apps")

                    Button {
                        Task { await requestCleanUp() }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Clean up session & worktree")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            },
            content: {
                VStack(spacing: 0) {
                    Divider().opacity(0.4)

            // Pending Approval Banner (`Needs Input / Approval`)
            if let approval = runState.pendingApproval {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Approval Required: \(approval.toolName)")
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Button("Deny") {
                            store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: false)
                        }
                        .controlSize(.small)
                        Button("Approve") {
                            store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: true)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.small)
                    }
                    Text(approval.details)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .textSelection(.enabled)
                }
                .padding(12)
                .background(Color.orange.opacity(0.12))
                Divider().opacity(0.4)
            }

            // Main Body: Clean Structured Timeline OR Instant Raw Log View
            if showRawLog {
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
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if let err = runState.errorMessage {
                                HStack(spacing: 8) {
                                    Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                                    Text(err)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.red)
                                        .textSelection(.enabled)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 9).fill(Color.red.opacity(0.1)))
                            }

                            ForEach(runState.messages) { msg in
                                messageBubble(for: msg)
                                    .id(msg.id)
                            }
                            Color.clear
                                .frame(height: 1)
                                .id("ai-task-bottom-anchor")
                        }
                        .padding(14)
                    }
                    .onChange(of: runState.messages.count) { _, _ in
                        withAnimation(.easeOut(duration: 0.14)) {
                            proxy.scrollTo("ai-task-bottom-anchor", anchor: .bottom)
                        }
                    }
                    .onChange(of: runState.status) { _, _ in
                        withAnimation(.easeOut(duration: 0.14)) {
                            proxy.scrollTo("ai-task-bottom-anchor", anchor: .bottom)
                        }
                    }
                }
            }

            Divider().opacity(0.4)

            // Multi-Turn Reply / Follow-Up Bar
            HStack(spacing: 8) {
                TextField("Send a follow-up message in this session…", text: $replyDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .disabled(runState.status == .running || runState.status == .needsInput)
                    .onSubmit {
                        submitFollowUp()
                    }
                Button {
                    submitFollowUp()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .secondary : theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || runState.status == .running || runState.status == .needsInput)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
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

    @ViewBuilder
    private func messageBubble(for msg: AITaskMessage) -> some View {
        let isUser = msg.role == "user"
        let hasTrace = !msg.thinkingText.isEmpty || !msg.toolCalls.isEmpty
        let traceExpanded = expandedTraceMessageIds.contains(msg.id)

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(isUser ? "You" : "Assistant")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isUser ? theme.accent : .secondary)
                Spacer()
                if !isUser && !msg.markdown.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(msg.markdown, forType: .string)
                        store.showToast("Copied answer")
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }

            if hasTrace {
                Button {
                    if traceExpanded {
                        expandedTraceMessageIds.remove(msg.id)
                    } else {
                        expandedTraceMessageIds.insert(msg.id)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: traceExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                        Text(traceSummary(for: msg))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)

                if traceExpanded {
                    VStack(alignment: .leading, spacing: 6) {
                        if !msg.thinkingText.isEmpty {
                            Text(msg.thinkingText)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        ForEach(msg.toolCalls) { tool in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Image(systemName: tool.isFinished ? (tool.isError ? "xmark.circle" : "checkmark.circle") : "gearshape")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(tool.isError ? .red : .secondary)
                                    Text("\(tool.name): \(tool.summary)")
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                }
                                if !tool.outputPreview.isEmpty {
                                    Text(tool.outputPreview)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(4)
                                }
                            }
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                }
            }

            if !msg.markdown.isEmpty {
                BlockMarkdownView(markdown: msg.markdown, foregroundColor: .primary, fontSize: 13)
            } else if !isUser && runState.status == .running {
                Text(runState.statusSubtitle.isEmpty ? "Working…" : runState.statusSubtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isUser ? theme.accent.opacity(0.10) : Color.primary.opacity(0.04))
        )
    }

    private func traceSummary(for msg: AITaskMessage) -> String {
        var parts: [String] = []
        if !msg.thinkingText.isEmpty { parts.append("Thinking") }
        if !msg.toolCalls.isEmpty { parts.append("\(msg.toolCalls.count) tool step\(msg.toolCalls.count == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    private func submitFollowUp() {
        let text = replyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        replyDraft = ""
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        store.aiTaskManager.sendFollowUp(card: card, text: text, workingDirectoryOverride: dirOverride)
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
