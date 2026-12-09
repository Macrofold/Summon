import SwiftUI
import AppKit

/// Resizable split-pane Card Version History modal (`760 × 520 pt` centered over overlay, innermost `Esc` dismissible)
/// implementing `docs/projects/personal-cloud-sync-ui-design.md` §4.1.
struct VersionHistoryModalView: View {
    private static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private enum NamingSheetMode: Identifiable {
        case newCurrentVersion
        case existing(CardRevisionRecord)

        var id: String {
            switch self {
            case .newCurrentVersion: return "new-current-version"
            case .existing(let rev): return rev.id.uuidString
            }
        }
    }

    let cardId: UUID
    let store: CanvasStore
    let onDismiss: () -> Void

    @Environment(\.resolvedTheme) private var theme
    @State private var filterPinnedOnly: Bool = false
    @State private var showChangesDiff: Bool = true
    @State private var revisions: [CardRevisionRecord] = []
    @State private var selectedRevisionId: UUID?
    @State private var diffResult: CardDiffResult?
    @State private var diffTask: Task<Void, Never>?
    @State private var reloadTask: Task<Void, Never>?
    @State private var namingSheetMode: NamingSheetMode?
    @State private var customVersionName: String = ""
    @State private var cycleAlertMessage: String?
    @State private var pendingCyclicRevision: CardRevisionRecord?
    @State private var trashedReferencesBanner: [TrashItemRecord] = []
    @State private var copyFeedback: String?
    @FocusState private var isTimelineFocused: Bool

    private var currentCard: Card? { store.card(by: cardId) }

    private var selectedRevision: CardRevisionRecord? {
        guard let selectedRevisionId else { return revisions.first }
        return revisions.first(where: { $0.id == selectedRevisionId }) ?? revisions.first
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.6)

            if !trashedReferencesBanner.isEmpty {
                smartTrashHealingBanner
                Divider().opacity(0.5)
            }

            HStack(spacing: 0) {
                leftTimelinePane
                    .frame(width: 248)
                Divider().opacity(0.6)
                rightPreviewPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider().opacity(0.6)
            footerActionBar
        }
        .frame(minWidth: 680, idealWidth: 760, maxWidth: 960, minHeight: 460, idealHeight: 520, maxHeight: 680)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 24, isFocused: true)
        .onAppear {
            store.sealActiveEditingRevisionIfNeeded(for: cardId)
            reloadRevisions()
            isTimelineFocused = true
        }
        .onChange(of: filterPinnedOnly) { _, _ in
            reloadRevisions()
        }
        .onChange(of: selectedRevisionId) { _, _ in
            copyFeedback = nil
            recomputeDiffAsync()
        }
        .onDisappear {
            diffTask?.cancel()
            reloadTask?.cancel()
        }
        .overlay {
            if let mode = namingSheetMode {
                let sheetTitle: String = {
                    switch mode {
                    case .newCurrentVersion: return "Name Current Version"
                    case .existing(let rev): return rev.isPinned ? "Rename Pinned Version" : "Name & Pin Version"
                    }
                }()
                ZStack {
                    Color.black.opacity(0.32)
                        .clipShape(RoundedRectangle(cornerRadius: max(10, theme.traits.panelCornerRadius), style: .continuous))
                        .onTapGesture { namingSheetMode = nil }
                    VStack(alignment: .leading, spacing: 12) {
                        Text(sheetTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text("Pinned Named Versions are preserved forever (never pruned by 90-day or 30-revision retention).")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                        TextField("e.g. v1 — Production Baseline", text: $customVersionName)
                            .summonInputWell()
                            .onSubmit {
                                if !customVersionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    commitNamingSheet(mode)
                                }
                            }
                        HStack {
                            Spacer()
                            Button("Cancel") { namingSheetMode = nil }
                                .buttonStyle(SummonSecondaryButtonStyle())
                            Button("Save") { commitNamingSheet(mode) }
                                .buttonStyle(SummonPrimaryButtonStyle())
                                .disabled(customVersionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(18)
                    .frame(width: 360)
                    .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 24, isFocused: true)
                }
            }
        }
        .alert("Circular @ Reference Detected", isPresented: Binding(
            get: { cycleAlertMessage != nil },
            set: { if !$0 { cycleAlertMessage = nil; pendingCyclicRevision = nil } }
        )) {
            Button("Duplicate as New Card") {
                if let rev = pendingCyclicRevision {
                    _ = store.duplicateRevisionAsNewCard(rev)
                    onDismiss()
                }
            }
            Button("Restore Without Cyclic Reference") {
                if let rev = pendingCyclicRevision {
                    performRestore(rev, stripCycles: true)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(cycleAlertMessage ?? "Restoring this historical version would create a circular reference loop.")
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundStyle(theme.textSecondary)
            Text("Version History · \(currentCard?.displayTitle ?? "Card")")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer()

            Picker("", selection: $showChangesDiff) {
                Text("Show Changes").tag(true)
                Text("Clean Preview").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 210)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(theme.subtleFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Version History")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    // MARK: - Left Timeline Pane

    private var leftTimelinePane: some View {
        VStack(spacing: 0) {
            Picker("", selection: $filterPinnedOnly) {
                Text("All Versions").tag(false)
                Text("Named Only").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)

            Divider().opacity(0.4)

            if revisions.isEmpty {
                VStack(spacing: 8) {
                    Text(filterPinnedOnly ? "No Named Versions yet" : "No saved versions yet")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Text(filterPinnedOnly ? "Pin any version in the timeline to keep it permanently." : "Edits to this card are captured automatically as you work.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(revisions) { rev in
                            timelineRow(rev)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isTimelineFocused)
        .onKeyPress(.downArrow) {
            moveSelection(delta: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveSelection(delta: -1)
            return .handled
        }
    }

    private func timelineRow(_ rev: CardRevisionRecord) -> some View {
        let isSelected = (rev.id == selectedRevision?.id)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: rev.isPinned ? "star.fill" : (rev.revisionKind == .conflictBackup ? "exclamationmark.triangle.fill" : "circle.fill"))
                .font(.system(size: rev.isPinned || rev.revisionKind == .conflictBackup ? 10 : 6))
                .foregroundStyle(rev.revisionKind == .conflictBackup ? .orange : (rev.isPinned ? theme.accent : theme.textTertiary))
                .padding(.top, rev.isPinned || rev.revisionKind == .conflictBackup ? 3 : 5)

            VStack(alignment: .leading, spacing: 2) {
                Text(rev.label ?? formattedTimestamp(rev.createdAt))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text("\(rev.actorDeviceName) · \(rev.summary)")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 2)

            Menu {
                Button(rev.isPinned ? "Rename Version…" : "Name & Pin Version…") {
                    customVersionName = rev.label ?? ""
                    namingSheetMode = .existing(rev)
                }
                if rev.isPinned {
                    Button("Unpin Version") {
                        store.setRevisionPinned(rev, isPinned: false, label: nil)
                        reloadRevisions()
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textTertiary)
                    .frame(width: 20, height: 20)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? theme.accent.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedRevisionId = rev.id
        }
    }

    // MARK: - Right Diff / Preview Pane

    private var rightPreviewPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let rev = selectedRevision {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(formattedTimestamp(rev.createdAt))
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            Text("· \(rev.actorDeviceName)")
                                .font(.system(size: 12.5))
                                .foregroundStyle(theme.textSecondary)
                            if rev.revisionKind == .conflictBackup {
                                Text("Conflict Backup")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.14)))
                            }
                        }
                        Text(rev.summary)
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                    }

                    if showChangesDiff, let diff = diffResult {
                        diffContentView(diff: diff, snapshot: rev.snapshot)
                    } else {
                        cleanPreviewView(snapshot: rev.snapshot)
                    }
                } else {
                    Text("Select a version from the timeline to preview changes.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func diffContentView(diff: CardDiffResult, snapshot: CardRevisionSnapshot) -> some View {
        if !diff.fieldChanges.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(diff.fieldChanges) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.fieldName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                        HStack(alignment: .top, spacing: 8) {
                            Text(row.oldValue.isEmpty ? "—" : row.oldValue)
                                .font(.system(size: 12, design: .monospaced))
                                .strikethrough()
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.red.opacity(0.12)))
                            Text(row.newValue.isEmpty ? "—" : row.newValue)
                                .font(.system(size: 12, design: .monospaced))
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.green.opacity(0.14)))
                        }
                    }
                }
            }
        }

        if !diff.snippetChunks.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if diff.usedLineFallback {
                    Text("Large card content — showing line-level diff")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textTertiary)
                }
                renderedDiffText(chunks: diff.snippetChunks)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(theme.subtleFill.opacity(0.55))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.border, lineWidth: 1))
                    )
            }
        }

        if !diff.appearanceChanges.isEmpty {
            Label("Appearance changed: \(diff.appearanceChanges.joined(separator: ", "))", systemImage: "info.circle")
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
        }

        if diff.fieldChanges.isEmpty && diff.snippetChunks.isEmpty && diff.appearanceChanges.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Identical to the current version of this card", systemImage: "checkmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                cleanPreviewView(snapshot: snapshot)
            }
        }
    }

    /// Linear O(N) coalesced `AttributedString` renderer (avoids SwiftUI `Text + Text` quadratic tree depth on 100 KB snippets).
    private func renderedDiffText(chunks: [DiffChunk]) -> Text {
        var result = AttributedString()
        var runBuffer = ""
        var runKind: DiffChangeKind?
        var runIsRef = false

        func flushRun() {
            guard !runBuffer.isEmpty, let kind = runKind else { return }
            var attr = AttributedString(runBuffer)
            attr.font = .system(size: 12.5, weight: runIsRef ? .semibold : .regular)
            switch kind {
            case .unchanged:
                attr.foregroundColor = runIsRef ? theme.accent : theme.textPrimary
            case .added:
                attr.foregroundColor = theme.isDark
                    ? Color(red: 0.32, green: 0.88, blue: 0.60)
                    : Color(red: 0.06, green: 0.55, blue: 0.36)
                attr.underlineStyle = .single
            case .removed:
                attr.foregroundColor = theme.isDark
                    ? Color(red: 0.98, green: 0.45, blue: 0.45)
                    : Color(red: 0.85, green: 0.22, blue: 0.22)
                attr.strikethroughStyle = .single
            }
            result.append(attr)
            runBuffer = ""
        }

        for chunk in chunks {
            let label: String
            let isRef: Bool
            switch chunk.token {
            case .word(let str):
                label = str
                isRef = false
            case .reference(_, let title):
                label = " @\(title) "
                isRef = true
            }
            if runKind != chunk.kind || runIsRef != isRef {
                flushRun()
                runKind = chunk.kind
                runIsRef = isRef
            }
            runBuffer.append(label)
        }
        flushRun()
        return Text(result)
    }

    private func cleanPreviewView(snapshot: CardRevisionSnapshot) -> some View {
        let snapTitle = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 10) {
            Text(snapTitle.isEmpty ? snapshot.cardType.displayName : snapTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            if !snapshot.cardDescription.isEmpty {
                Text(snapshot.cardDescription)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
            }
            switch snapshot.cardType {
            case .snippet:
                let plain = plainTextRepresentation(of: snapshot.segments)
                Text(plain.isEmpty ? "(Empty snippet)" : plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .terminal:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Directory: \(snapshot.terminalDirectory)")
                    Text("Command: \(snapshot.terminalCommand)")
                    if let shell = snapshot.terminalShell { Text("Shell: \(shell)") }
                }
                .font(.system(size: 12, design: .monospaced))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .browser:
                Text("Home URL: \(snapshot.browserURL)")
                    .font(.system(size: 12, design: .monospaced))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .scratchpad:
                let md = snapshot.typePayload.scratchpadPayload?.markdown ?? ""
                Text(md.isEmpty ? "(Empty scratchpad)" : md)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .checklist:
                let items = snapshot.typePayload.checklistPayload?.items ?? []
                VStack(alignment: .leading, spacing: 4) {
                    if items.isEmpty {
                        Text("(Empty checklist)")
                    } else {
                        ForEach(items) { item in
                            Text("\(item.isChecked ? "☑" : "☐") \(item.text)")
                        }
                    }
                }
                .font(.system(size: 12))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .aiTask:
                let prompt = plainTextRepresentation(of: snapshot.typePayload.aiTaskPayload?.promptSegments ?? snapshot.segments)
                Text(prompt.isEmpty ? "(Empty AI Task prompt)" : prompt)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            case .fileBoard, .launcher, .macro, .aiChat:
                let summaryText = CardBehaviorRegistry.revisionDiffText(
                    for: snapshot,
                    titleLookup: titleLookup(for: [snapshot])
                )
                Text(summaryText.isEmpty ? "(\(snapshot.cardType.displayName) empty)" : summaryText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(theme.subtleFill.opacity(0.55)))
            }
        }
    }

    // MARK: - Smart Trash Healing Banner & Footer

    private var smartTrashHealingBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .foregroundStyle(theme.accent)
            if let first = trashedReferencesBanner.first {
                let firstLabel = first.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (first.cardType?.displayName ?? "Card")
                    : first.title
                Text("@\(firstLabel) is in 30-day Trash.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button("Restore @\(firstLabel) Too") {
                    _ = store.restoreTrashItem(first)
                    trashedReferencesBanner.removeAll { $0.id == first.id }
                }
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(theme.accent.opacity(0.10))
    }

    private var footerActionBar: some View {
        HStack(spacing: 10) {
            Button("Copy Version Text") {
                if let rev = selectedRevision {
                    let text: String
                    switch rev.snapshot.cardType {
                    case .snippet:
                        text = plainTextRepresentation(of: rev.snapshot.segments)
                    case .terminal:
                        text = rev.snapshot.terminalCommand
                    case .browser:
                        text = rev.snapshot.browserURL
                    case .scratchpad:
                        text = rev.snapshot.typePayload.scratchpadPayload?.markdown ?? ""
                    case .checklist, .aiTask, .launcher, .fileBoard, .macro, .aiChat:
                        text = CardBehaviorRegistry.revisionDiffText(
                            for: rev.snapshot,
                            titleLookup: titleLookup(for: [rev.snapshot])
                        )
                    }
                    _ = store.clipboard.publishPlainText(text)
                    copyFeedback = "Copied version text"
                }
            }
            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
            .disabled(selectedRevision == nil)

            Button("Duplicate as New Card") {
                if let rev = selectedRevision {
                    _ = store.duplicateRevisionAsNewCard(rev)
                    onDismiss()
                }
            }
            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
            .disabled(selectedRevision == nil)

            if let copyFeedback {
                Text(copyFeedback)
                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                    .foregroundStyle(.green)
            }

            Spacer()

            Button("Name Current Version") {
                customVersionName = ""
                namingSheetMode = .newCurrentVersion
            }
            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
            .disabled(currentCard == nil)

            Button("Restore This Version") {
                if let rev = selectedRevision {
                    performRestore(rev, stripCycles: false)
                }
            }
            .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            .disabled(selectedRevision == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    // MARK: - Actions & Diff Task

    private func reloadRevisions() {
        reloadTask?.cancel()
        // Enqueue any pending dirty batch first so the serial writeQueue read sees the latest committed state off-main-actor.
        store.commitPendingSaveAsyncIfDirty()
        let pinnedOnly = filterPinnedOnly
        let targetCardId = cardId
        reloadTask = Task { @MainActor in
            let fetched = await store.persistence.fetchRevisionsAsync(for: targetCardId, pinnedOnly: pinnedOnly)
            guard !Task.isCancelled else { return }
            self.revisions = fetched
            if self.selectedRevisionId == nil || !fetched.contains(where: { $0.id == self.selectedRevisionId }) {
                self.selectedRevisionId = fetched.first?.id
            }
            self.recomputeDiffAsync()
        }
    }

    private func moveSelection(delta: Int) {
        guard !revisions.isEmpty else { return }
        let idx = revisions.firstIndex(where: { $0.id == selectedRevision?.id }) ?? 0
        let next = max(0, min(revisions.count - 1, idx + delta))
        selectedRevisionId = revisions[next].id
    }

    private func titleLookup(for snapshots: [CardRevisionSnapshot]) -> [UUID: String] {
        var lookup: [UUID: String] = [:]
        for snap in snapshots {
            for targetId in CardBehaviorRegistry.outgoingReferencedCardIds(in: snap) where lookup[targetId] == nil {
                if let target = store.cardsById[targetId] {
                    lookup[targetId] = target.displayTitle
                }
            }
        }
        return lookup
    }

    private func recomputeDiffAsync() {
        diffTask?.cancel()
        guard let selected = selectedRevision, let card = currentCard else {
            diffResult = nil
            return
        }
        let currentSnapshot = CardRevisionSnapshot(card: card)
        // Build O(referenced cards) title lookup instead of copying all 3,000+ cards on every keypress.
        let lookup = titleLookup(for: [selected.snapshot, currentSnapshot])
        diffTask = Task {
            let computed = await SnippetDiffEngine.diffAsync(
                older: selected.snapshot,
                newer: currentSnapshot,
                titleLookup: lookup
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.diffResult = computed
            }
        }
    }

    private func performRestore(_ rev: CardRevisionRecord, stripCycles: Bool) {
        switch store.restoreRevision(rev, stripCyclicReferences: stripCycles) {
        case .restored(_, let trashedRefs):
            if trashedRefs.isEmpty {
                onDismiss()
            } else {
                trashedReferencesBanner = trashedRefs
                reloadRevisions()
            }
        case .blockedByCycle(let reason):
            pendingCyclicRevision = rev
            cycleAlertMessage = reason
        case .cardNotFound:
            break
        }
    }

    private func commitNamingSheet(_ mode: NamingSheetMode) {
        let label = customVersionName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty else { return }
        switch mode {
        case .newCurrentVersion:
            if let created = store.saveNamedVersion(for: cardId, label: label) {
                selectedRevisionId = created.id
            }
        case .existing(let rev):
            store.setRevisionPinned(rev, isPinned: true, label: label)
        }
        namingSheetMode = nil
        reloadRevisions()
    }

    private func plainTextRepresentation(of segments: [ContentSegment]) -> String {
        segments.map { seg in
            switch seg {
            case .text(let s): return s
            case .reference(let ref): return "@\(store.card(by: ref.targetCardId)?.displayTitle ?? "Card")"
            }
        }.joined()
    }

    private func formattedTimestamp(_ date: Date) -> String {
        Self.timestampFormatter.string(from: date)
    }
}
