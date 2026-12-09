import SwiftUI
import AppKit

/// Shared Card Editor configuration views for `Scratchpad`, `Checklist`, `File Board`, `Launcher`, and `Macro` (`EXP02`–`EXP06`).
struct WorkbenchCardEditorSectionView: View {
    let card: Card
    let store: CanvasStore

    var body: some View {
        switch card.cardType {
        case .scratchpad:
            ScratchpadEditorSection(card: card, store: store)
        case .checklist:
            ChecklistEditorSection(card: card, store: store)
        case .fileBoard:
            FileBoardEditorSection(card: card, store: store)
        case .launcher:
            LauncherEditorSection(card: card, store: store)
        case .macro:
            MacroEditorSection(card: card, store: store)
        default:
            EmptyView()
        }
    }
}

// MARK: - Scratchpad Settings (`EXP03` — settings only; live note editing stays on the canvas card)

private struct ScratchpadEditorSection: View {
    let card: Card
    let store: CanvasStore
    @State private var showRawSource: Bool = false

    private var payload: ScratchpadPayload {
        card.typePayload.scratchpadPayload ?? ScratchpadPayload()
    }

    var body: some View {
        let wordCount = payload.markdown.split { $0.isWhitespace || $0.isNewline }.count

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Scratchpad Settings")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(wordCount) \(wordCount == 1 ? "word" : "words") · \(payload.markdown.count) chars")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Toggle(isOn: Binding(
                get: { payload.isLocked },
                set: { locked in
                    var next = payload
                    next.isLocked = locked
                    store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read-Only Lock")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Renders formatted Markdown cleanly and prevents accidental edits on the card.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            Text("Edit rich text directly on the canvas card — use the M↓ button on the card bar anytime to switch to raw Markdown.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            SummonDisclosureSection("Raw Markdown Source", isExpanded: $showRawSource) {
                TextEditor(text: Binding(
                    get: { payload.markdown },
                    set: { val in
                        guard !payload.isLocked else { return }
                        var next = payload
                        next.markdown = val
                        store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                    }
                ))
                .disabled(payload.isLocked)
                .opacity(payload.isLocked ? 0.72 : 1.0)
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 110, maxHeight: 200)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            }
            .font(.system(size: 11.5, weight: .medium))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
    }
}

// MARK: - Checklist Editor (`EXP02`)

private struct ChecklistEditorRow: View {
    let card: Card
    let item: ChecklistItem
    let canMoveUp: Bool
    let canMoveDown: Bool
    let linkableCards: [Card]
    let store: CanvasStore
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onToggleChecked: () -> Void
    let onChangeText: (String) -> Void
    let onSetLinkedCard: (UUID?) -> Void
    let onToggleDefaultChecked: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let linkedTitle = item.linkedCardId.flatMap { store.cardsById[$0]?.displayTitle }
        HStack(spacing: 6) {
            Button(action: onToggleChecked) {
                Image(systemName: item.isChecked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(item.isChecked ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)

            TextField("Item text", text: Binding(get: { item.text }, set: { onChangeText($0) }))
                .summonInputWell(horizontalPadding: 8, verticalPadding: 4)

            Menu {
                Button("Plain Text (No @ Link)") {
                    onSetLinkedCard(nil)
                }
                Divider()
                ForEach(linkableCards) { candidate in
                    Button("@\(candidate.displayTitle)") {
                        if let rejection = ReferenceGraph.validateReference(
                            from: card.id,
                            to: candidate.id,
                            in: card.profileId,
                            cardsById: store.cardsById
                        ) {
                            store.errorBanner = rejection.localizedDescription
                        } else {
                            onSetLinkedCard(candidate.id)
                        }
                    }
                }
            } label: {
                Text(linkedTitle.map { "@\($0)" } ?? "@ Link")
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .frame(maxWidth: 110)
            }
            .menuStyle(.borderlessButton)

            Button(action: onMoveUp) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canMoveUp ? .secondary : .quaternary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canMoveUp)
            .summonTooltip("Move item up")

            Button(action: onMoveDown) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canMoveDown ? .secondary : .quaternary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canMoveDown)
            .summonTooltip("Move item down")

            Button(action: onToggleDefaultChecked) {
                Image(systemName: item.defaultChecked ? "star.fill" : "star")
                    .font(.system(size: 11))
                    .foregroundStyle(item.defaultChecked ? .orange : .secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .summonTooltip("Default checked on Reset")

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ChecklistEditorSection: View {
    let card: Card
    let store: CanvasStore
    @State private var newItemText: String = ""

    private var payload: ChecklistPayload {
        card.typePayload.checklistPayload ?? ChecklistPayload()
    }

    var body: some View {
        let linkableCards = store.activeProfileCardsSorted.filter { candidate in
            candidate.id != card.id && CardBehaviorRegistry.isProseReferenceTarget(candidate.cardType)
        }

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Checklist Items (\(payload.items.count)/\(ChecklistPayload.maxItems))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Check All") { setAllChecked(true) }.controlSize(.small)
                Button("Uncheck All") { setAllChecked(false) }.controlSize(.small)
                Button("Reset") { resetToDefaults() }.controlSize(.small)
            }

            Picker("Output Separator", selection: Binding(
                get: { payload.outputSeparator },
                set: { sep in mutate { $0.outputSeparator = sep } }
            )) {
                ForEach(ChecklistOutputSeparator.allCases, id: \.self) { sep in
                    Text(sep.displayName).tag(sep)
                }
            }

            HStack(spacing: 6) {
                TextField("Add checklist item…", text: $newItemText)
                    .summonInputWell(horizontalPadding: 9, verticalPadding: 5)
                    .onSubmit { appendItem() }
                Button("Add") { appendItem() }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .disabled(newItemText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || payload.items.count >= ChecklistPayload.maxItems)
            }

            LazyVStack(spacing: 6) {
                ForEach(Array(payload.items.enumerated()), id: \.element.id) { idx, item in
                    let itemId = item.id
                    ChecklistEditorRow(
                        card: card,
                        item: item,
                        canMoveUp: idx > 0,
                        canMoveDown: idx < payload.items.count - 1,
                        linkableCards: linkableCards,
                        store: store,
                        onMoveUp: {
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }), i > 0 else { return }
                                p.items.swapAt(i, i - 1)
                            }
                        },
                        onMoveDown: {
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }), i < p.items.count - 1 else { return }
                                p.items.swapAt(i, i + 1)
                            }
                        },
                        onToggleChecked: {
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }) else { return }
                                p.items[i].isChecked.toggle()
                                p.items[i].updatedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
                            }
                        },
                        onChangeText: { val in
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }) else { return }
                                p.items[i].text = val
                                p.items[i].updatedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
                            }
                        },
                        onSetLinkedCard: { targetId in
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }) else { return }
                                p.items[i].linkedCardId = targetId
                            }
                        },
                        onToggleDefaultChecked: {
                            mutate { p in
                                guard let i = p.items.firstIndex(where: { $0.id == itemId }) else { return }
                                p.items[i].defaultChecked.toggle()
                            }
                        },
                        onDelete: {
                            mutate { p in
                                p.items.removeAll { $0.id == itemId }
                            }
                        }
                    )
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
    }

    private func appendItem() {
        let trimmed = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, payload.items.count < ChecklistPayload.maxItems else { return }
        newItemText = ""
        mutate { $0.items.append(ChecklistItem(text: trimmed)) }
    }

    private func setAllChecked(_ checked: Bool) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        mutate {
            for i in $0.items.indices {
                $0.items[i].isChecked = checked
                $0.items[i].updatedAtMs = now
            }
        }
    }

    private func resetToDefaults() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        mutate {
            for i in $0.items.indices {
                $0.items[i].isChecked = $0.items[i].defaultChecked
                $0.items[i].updatedAtMs = now
            }
        }
    }

    private func mutate(_ fn: (inout ChecklistPayload) -> Void) {
        var next = payload
        fn(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
    }
}

// MARK: - File Board Settings (`EXP06` — settings only; staging/dragging stays directly on the canvas card)

private struct FileBoardEditorSection: View {
    let card: Card
    let store: CanvasStore

    private var payload: FileBoardPayload {
        card.typePayload.fileBoardPayload ?? FileBoardPayload()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("File Board Settings")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(payload.items.count) \(payload.items.count == 1 ? "item" : "items") · \(ByteCountFormatter.string(fromByteCount: payload.totalManagedBytes, countStyle: .file)) / 100 MB")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Picker("Default Storage", selection: Binding(
                get: { payload.defaultStorageMode },
                set: { m in
                    var next = payload
                    next.defaultStorageMode = m
                    store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                }
            )) {
                Text("Managed Vault Copy (≤ 25 MB)").tag(FileBoardStorageMode.managed)
                Text("Live Local Shortcut").tag(FileBoardStorageMode.shortcut)
            }

            HStack {
                Text("Layout")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Picker("View", selection: Binding(
                    get: { payload.viewMode },
                    set: { m in
                        var next = payload
                        next.viewMode = m
                        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                    }
                )) {
                    Text("Grid").tag(FileBoardViewMode.grid)
                    Text("List").tag(FileBoardViewMode.list)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
            }

            HStack(spacing: 8) {
                Text("Drag files onto or out of the File Board card directly on the canvas.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                if !payload.items.isEmpty {
                    Button("Clear All Files", role: .destructive) {
                        var next = payload
                        next.items.removeAll()
                        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                        store.pruneUnreferencedImageAssets()
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
    }
}

// MARK: - Launcher Editor (`EXP04`)

private struct LauncherEditorSection: View {
    let card: Card
    let store: CanvasStore

    private var payload: LauncherPayload {
        card.typePayload.launcherPayload ?? LauncherPayload()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Launcher Action")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Test Launch") {
                    store.activateCard(cardId: card.id)
                }
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            }

            Picker("Kind", selection: Binding(
                get: { payload.kind },
                set: { k in
                    mutate { p in
                        p.kind = k
                        if k == .systemPreset {
                            let validPresets: Set<String> = ["unpin_all", "clear_clipboard", "copy_datetime"]
                            let isValidProfileSwitch = p.target.hasPrefix("switch_profile:")
                                && store.profiles.contains(where: { "switch_profile:\($0.id.uuidString)" == p.target })
                            if !validPresets.contains(p.target) && !isValidProfileSwitch {
                                p.target = "unpin_all"
                            }
                        }
                    }
                }
            )) {
                ForEach(LauncherKind.allCases, id: \.self) { k in
                    Text(k.displayName).tag(k)
                }
            }

            if payload.kind == .systemPreset {
                Picker("Workspace Action", selection: Binding(
                    get: { payload.target.isEmpty ? "unpin_all" : payload.target },
                    set: { val in mutate { $0.target = val } }
                )) {
                    Text("Unpin All Floating Cards").tag("unpin_all")
                    Text("Clear Clipboard").tag("clear_clipboard")
                    Text("Copy ISO Date/Time").tag("copy_datetime")
                    ForEach(store.profiles) { p in
                        Text("Switch Profile → \(p.name)").tag("switch_profile:\(p.id.uuidString)")
                    }
                }
            } else {
                HStack(spacing: 6) {
                    TextField(targetPlaceholder, text: Binding(
                        get: { payload.target },
                        set: { val in mutate { $0.target = val } }
                    ))
                    .summonInputWell()

                    if payload.kind == .openTarget {
                        Button("Choose…") {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = true
                            panel.canChooseDirectories = true
                            panel.level = .floating
                            if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
                                mutate { $0.target = TerminalPathNormalizer.normalizeForStorage(url.path) }
                                #if DIRECT_DISTRIBUTION
                                let bookmarkOptions: URL.BookmarkCreationOptions = []
                                #else
                                let bookmarkOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
                                #endif
                                if let bookmarkData = try? url.bookmarkData(
                                    options: bookmarkOptions,
                                    includingResourceValuesForKeys: nil,
                                    relativeTo: nil
                                ) {
                                    store.setLocalBookmark(
                                        cardId: card.id,
                                        itemKey: "launcherTarget",
                                        bookmarkBase64: bookmarkData.base64EncodedString()
                                    )
                                }
                            }
                        }
                    }
                }
            }

            if payload.kind == .appleShortcut {
                SegmentPromptEditorView(
                    cardId: card.id,
                    profileId: card.profileId,
                    label: "Optional Shortcut text input (supports {{clipboard}} / {{vars}} & @ references)",
                    segments: payload.shortcutInputSegments,
                    store: store
                ) { nextSegments in
                    mutate { $0.shortcutInputSegments = nextSegments }
                }
            }

            Toggle("Confirm before launching", isOn: Binding(
                get: { payload.confirmBeforeLaunch },
                set: { val in mutate { $0.confirmBeforeLaunch = val } }
            ))
            .toggleStyle(.switch)

            Toggle("Dismiss Summon overlay after launching", isOn: Binding(
                get: { payload.dismissOverlayOnLaunch },
                set: { val in mutate { $0.dismissOverlayOnLaunch = val } }
            ))
            .toggleStyle(.switch)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
    }

    private var targetPlaceholder: String {
        switch payload.kind {
        case .url: return "https://linear.app/issue/{{Ticket}} or vscode://..."
        case .appleShortcut: return "Exact Apple Shortcut name"
        case .openTarget: return "~/Projects/app or /Applications/Xcode.app"
        case .systemPreset: return ""
        }
    }

    private func mutate(_ fn: (inout LauncherPayload) -> Void) {
        var next = payload
        fn(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .launcher(next))
    }
}

// MARK: - Macro Editor (`EXP04`)

private struct MacroEditorSection: View {
    let card: Card
    let store: CanvasStore

    private var payload: MacroPayload {
        card.typePayload.macroPayload ?? MacroPayload()
    }

    var body: some View {
        let sameProfileCards = store.activeProfileCardsSorted.filter { $0.id != card.id }
        let runnableStepCards = sameProfileCards.filter { c in
            c.cardType != .scratchpad && c.cardType != .fileBoard
        }

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Macro Sequence (\(payload.steps.count)/\(MacroExecutionEngine.maxFlattenedSteps) steps)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Run Macro") {
                    store.activateCard(cardId: card.id)
                }
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                .disabled(payload.steps.isEmpty)
            }

            let atStepLimit = payload.steps.count >= MacroExecutionEngine.maxFlattenedSteps
            HStack(spacing: 6) {
                Menu("+ Add Card Step") {
                    if runnableStepCards.isEmpty {
                        Text("No runnable cards in this profile")
                    } else {
                        ForEach(runnableStepCards) { c in
                            Button("\(c.title.isEmpty ? c.cardType.displayName : c.title) (\(c.cardType.displayName))") {
                                guard payload.steps.count < MacroExecutionEngine.maxFlattenedSteps else { return }
                                mutate { $0.steps.append(MacroStep(kind: .card, targetCardId: c.id)) }
                            }
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .disabled(atStepLimit)

                Button("+ Wait 2s") {
                    guard payload.steps.count < MacroExecutionEngine.maxFlattenedSteps else { return }
                    mutate { $0.steps.append(MacroStep(kind: .delay, delaySeconds: 2.0)) }
                }
                .controlSize(.small)
                .disabled(atStepLimit)

                Menu("+ Pin/Unpin") {
                    ForEach(sameProfileCards) { c in
                        Button("Pin \(c.displayTitle)") {
                            guard payload.steps.count < MacroExecutionEngine.maxFlattenedSteps else { return }
                            mutate { $0.steps.append(MacroStep(kind: .pinToggle, targetCardId: c.id, pinAction: .pin)) }
                        }
                        Button("Unpin \(c.displayTitle)") {
                            guard payload.steps.count < MacroExecutionEngine.maxFlattenedSteps else { return }
                            mutate { $0.steps.append(MacroStep(kind: .pinToggle, targetCardId: c.id, pinAction: .unpin)) }
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .disabled(atStepLimit)

                Menu("+ Switch Profile") {
                    ForEach(store.profiles) { p in
                        Button(p.name) {
                            guard payload.steps.count < MacroExecutionEngine.maxFlattenedSteps else { return }
                            mutate { $0.steps.append(MacroStep(kind: .switchProfile, targetProfileId: p.id)) }
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .disabled(atStepLimit)
            }

            if atStepLimit {
                Text("Reached maximum of \(MacroExecutionEngine.maxFlattenedSteps) macro steps.")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            VStack(spacing: 6) {
                ForEach(Array(payload.steps.enumerated()), id: \.element.id) { idx, step in
                    let stepId = step.id
                    HStack(spacing: 6) {
                        Text("\(idx + 1).")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Text(stepSummary(step))
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Spacer()

                        if step.kind == .card, let tid = step.targetCardId, store.cardsById[tid]?.cardType == .aiTask {
                            Picker("", selection: Binding(
                                get: { step.aiRunMode },
                                set: { m in
                                    mutate { p in
                                        if let i = p.steps.firstIndex(where: { $0.id == stepId }) { p.steps[i].aiRunMode = m }
                                    }
                                }
                            )) {
                                Text("Wait").tag(MacroAIRunMode.wait)
                                Text("Background").tag(MacroAIRunMode.background)
                            }
                            .labelsHidden()
                            .frame(width: 108)
                        }

                        if step.kind == .card, let tid = step.targetCardId, store.cardsById[tid]?.cardType == .browser {
                            Picker("", selection: Binding(
                                get: { step.browserAction },
                                set: { a in
                                    mutate { p in
                                        if let i = p.steps.firstIndex(where: { $0.id == stepId }) { p.steps[i].browserAction = a }
                                    }
                                }
                            )) {
                                Text("Open").tag(MacroBrowserAction.open)
                                Text("Minimize").tag(MacroBrowserAction.minimize)
                                Text("Close").tag(MacroBrowserAction.close)
                            }
                            .labelsHidden()
                            .frame(width: 96)
                        }

                        if step.kind == .pinToggle {
                            Picker("", selection: Binding(
                                get: { step.pinAction },
                                set: { a in
                                    mutate { p in
                                        if let i = p.steps.firstIndex(where: { $0.id == stepId }) { p.steps[i].pinAction = a }
                                    }
                                }
                            )) {
                                Text("Pin").tag(MacroPinAction.pin)
                                Text("Unpin").tag(MacroPinAction.unpin)
                            }
                            .labelsHidden()
                            .frame(width: 78)
                        }

                        if step.kind == .delay {
                            Stepper("\(String(format: "%.1fs", step.delaySeconds))", value: Binding(
                                get: { step.delaySeconds },
                                set: { v in
                                    mutate { p in
                                        if let i = p.steps.firstIndex(where: { $0.id == stepId }) {
                                            p.steps[i].delaySeconds = max(0.5, min(30, v))
                                        }
                                    }
                                }
                            ), in: 0.5...30, step: 0.5)
                            .controlSize(.small)
                        }

                        Button {
                            mutate { p in
                                guard let i = p.steps.firstIndex(where: { $0.id == stepId }), i > 0 else { return }
                                p.steps.swapAt(i, i - 1)
                            }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == 0)
                        .foregroundStyle(idx > 0 ? .secondary : .quaternary)
                        .summonTooltip("Move step up")

                        Button {
                            mutate { p in
                                guard let i = p.steps.firstIndex(where: { $0.id == stepId }), i < p.steps.count - 1 else { return }
                                p.steps.swapAt(i, i + 1)
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(idx >= payload.steps.count - 1)
                        .foregroundStyle(idx < payload.steps.count - 1 ? .secondary : .quaternary)
                        .summonTooltip("Move step down")

                        Button(role: .destructive) {
                            mutate { $0.steps.removeAll { $0.id == stepId } }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.04)))
                }
            }

            Toggle("Dismiss Summon overlay when Macro completes", isOn: Binding(
                get: { payload.dismissOverlayOnComplete },
                set: { on in mutate { $0.dismissOverlayOnComplete = on } }
            ))
            .toggleStyle(.switch)

            Picker("On Step Error", selection: Binding(
                get: { payload.errorPolicy },
                set: { pol in mutate { $0.errorPolicy = pol } }
            )) {
                Text("Stop on first error").tag(MacroErrorPolicy.stopOnError)
                Text("Continue remaining steps").tag(MacroErrorPolicy.continue)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.035)))
    }

    private func stepSummary(_ step: MacroStep) -> String {
        switch step.kind {
        case .card:
            let c = step.targetCardId.flatMap { store.cardsById[$0] }
            return c.map { "\($0.displayTitle) (\($0.cardType.displayName))" } ?? "Missing card"
        case .delay:
            return "Wait"
        case .pinToggle:
            let title = step.targetCardId.flatMap { store.cardsById[$0]?.displayTitle } ?? "Card"
            return "\(step.pinAction == .pin ? "Pin" : "Unpin") \(title)"
        case .switchProfile:
            let name = store.profiles.first(where: { $0.id == step.targetProfileId })?.name ?? "Profile"
            return "Switch Profile → \(name)"
        }
    }

    private func mutate(_ fn: (inout MacroPayload) -> Void) {
        var next = payload
        fn(&next)
        store.updateCardTypePayload(cardId: card.id, typePayload: .macro(next))
    }
}
