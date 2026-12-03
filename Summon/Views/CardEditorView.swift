import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// One shared movable, resizable floating card editor for every entry point (§7, §8, §9, §10, §13.2).
struct CardEditorView: View {
    let card: Card
    let store: CanvasStore

    @State private var mentionSession = AtMentionSession()
    @State private var activeTextView: ReferenceNSTextView?
    @State private var titleInput: String = ""
    @State private var descriptionInput: String = ""
    @State private var terminalDirectoryInput: String = ""
    @State private var terminalCommandInput: String = ""
    @State private var browserURLInput: String = ""
    @State private var isAppearanceExpanded: Bool = true
    @State private var imageErrorBanner: String?
    @State private var isDropTargeted: Bool = false

    // Movable / resizable floating panel state
    @State private var isDragging = false
    @State private var dragStartOrigin: CGPoint?
    @State private var liveOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?
    @Environment(\.resolvedTheme) private var theme

    private var baseFrame: CGRect {
        GeometryAdapter.adaptedEditorFrame(
            stored: store.settings.editorFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    private var currentFrame: CGRect {
        if let liveFrame { return liveFrame }
        return CGRect(
            origin: liveOrigin ?? baseFrame.origin,
            size: baseFrame.size
        )
    }

    var body: some View {
        let frame = currentFrame
        let scale = store.settings.readingTextScale
        let parents = store.directParents(of: card.id)

        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                // Header: Back, status, History, Sync pill, Copy card, Close (§7.1)
                editorHeader(scale: scale)

                Divider()
                    .opacity(theme.isDark ? 0.5 : 0.7)

                // Dismissible Conflict Backup banner when an unreviewed offline conflict exists on this card
                if store.unreviewedConflictCardIds.contains(card.id) {
                    CardConflictBannerView(
                        deviceName: store.conflictDeviceNameByCardId[card.id] ?? "another computer",
                        onCompare: {
                            store.historyModalCardId = card.id
                        },
                        onDismiss: {
                            store.dismissConflictBanner(for: card.id)
                        }
                    )
                    Divider().opacity(0.4)
                }

                // Compact Local-Only cross-boundary reference strip when a synced Snippet references a Local-Only card on another machine
                let missingLocalHints = (store.crossBoundaryHintsByCardId[card.id] ?? []).filter {
                    store.card(by: $0.targetCardId) == nil
                }
                if !missingLocalHints.isEmpty {
                    CrossBoundaryHintsStripView(hints: missingLocalHints)
                    Divider().opacity(0.4)
                }

                // Scrollable editor body
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // 1. Canonical Title field (present in every label mode §7.1, §7.2)
                        titleFieldSection(scale: scale)

                        // 2. Optional multiline description field (§7.1)
                        descriptionFieldSection(scale: scale)

                        // 3. Card-Type-Specific Body (Immutable once created)
                        switch card.cardType {
                        case .snippet:
                            contentEditorSection(scale: scale)
                            usedBySection(parents: parents, scale: scale)

                        case .terminal:
                            terminalConfigurationSection(scale: scale)

                        case .browser:
                            browserConfigurationSection(scale: scale)

                        case .aiTask:
                            AITaskEditorSectionView(card: card, store: store)
                            usedBySection(parents: parents, scale: scale)

                        case .aiChat:
                            AIChatEditorSectionView(card: card, store: store)

                        case .checklist, .scratchpad, .fileBoard, .launcher, .macro:
                            WorkbenchCardEditorSectionView(card: card, store: store)
                            if CardBehaviorRegistry.isProseReferenceTarget(card.cardType) {
                                usedBySection(parents: parents, scale: scale)
                            }
                        }

                        // 5. Appearance controls (§6.2, §6.3, §6.4, §6.5, §7.1)
                        appearanceSection(scale: scale)

                        // 5.5 Dynamic Placeholders & Presets controls (`EXP01`)
                        if card.cardType == .snippet || card.cardType == .terminal || card.cardType == .browser || card.cardType == .launcher || card.cardType == .aiTask || card.cardType == .macro {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Placeholders & Presets")
                                        .font(.system(size: 11.5 * scale.multiplier, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if !card.presets.isEmpty {
                                        Text("\(card.presets.count) saved")
                                            .font(.system(size: 11 * scale.multiplier))
                                            .foregroundStyle(.secondary)
                                    }
                                    if card.cardType != .macro {
                                        Menu("Insert {{…}}") {
                                            Button("Text Variable  {{Field}}") { insertPlaceholderSyntax("{{Field}}") }
                                            Button("Default Value  {{Field=value}}") { insertPlaceholderSyntax("{{Field=default}}") }
                                            Button("Multi-Line Block  {{multiline: Notes}}") { insertPlaceholderSyntax("{{multiline: Notes}}") }
                                            Button("Dropdown  {{select: Tone | *Warm, Direct}}") { insertPlaceholderSyntax("{{select: Tone | *Warm, Direct}}") }
                                            Button("Toggle Clause  {{toggle+: Tests | Include tests.}}") { insertPlaceholderSyntax("{{toggle+: Tests | Include tests.}}") }
                                            Button("Optional  {{optional: Reviewer}}") { insertPlaceholderSyntax("{{optional: Reviewer}}") }
                                            Divider()
                                            Button("Clipboard  {{clipboard}}") { insertPlaceholderSyntax("{{clipboard}}") }
                                            Button("Today's Date  {{date}}") { insertPlaceholderSyntax("{{date}}") }
                                            Button("Relative Date  {{date:+3 business days | MMM D}}") { insertPlaceholderSyntax("{{date:+3 business days | MMM D}}") }
                                            Button("Active App  {{active_app}}") { insertPlaceholderSyntax("{{active_app}}") }
                                            if card.cardType == .terminal {
                                                Divider()
                                                Button("Shell-Safe Quote  {{shellquote: Arg}}") { insertPlaceholderSyntax("{{shellquote: Arg}}") }
                                            }
                                            if card.cardType == .browser || card.cardType == .launcher {
                                                Divider()
                                                Button("URL Encode  {{urlencode: Query}}") { insertPlaceholderSyntax("{{urlencode: Query}}") }
                                            }
                                        }
                                        .menuStyle(.borderlessButton)
                                        .fixedSize()
                                    }
                                }

                                Toggle(isOn: Binding(
                                    get: { store.isRememberLastUsedEnabled(for: card) },
                                    set: { store.setRememberLastUsedInputs(cardId: card.id, enabled: $0) }
                                )) {
                                    Text("Remember last used placeholder values on this Mac")
                                        .font(AppTypography.bodyMedium(scale))
                                }
                                .toggleStyle(.switch)

                                Toggle(isOn: Binding(
                                    get: { store.isPlaceholdersDisabled(for: card) },
                                    set: { store.setDisablePlaceholders(cardId: card.id, disabled: $0) }
                                )) {
                                    Text("Disable {{…}} placeholders on this card")
                                        .font(AppTypography.bodyMedium(scale))
                                }
                                .toggleStyle(.switch)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.primary.opacity(0.035))
                            )
                        }

                        // 6. Show dedicated card & Sync card toggles (§7.1, UI Blueprint §3.1)
                        VStack(spacing: 8) {
                            Toggle(isOn: Binding(
                                get: { card.isDedicatedVisible },
                                set: { store.setDedicatedVisibility(cardId: card.id, isVisible: $0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Show dedicated card on canvas")
                                        .font(AppTypography.bodyMedium(scale))
                                    Text("Hiding keeps the card usable in the master list, search, and references.")
                                        .font(.system(size: 11.5 * scale.multiplier))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.switch)

                            let workspaceSynced = store.isProfileSyncEnabled(card.profileId)
                            Divider().opacity(0.4)
                            Toggle(isOn: Binding(
                                get: { workspaceSynced && store.isCardSyncEnabled(card.id) },
                                set: { store.requestToggleCardSync(cardId: card.id, enabled: $0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Sync this card")
                                        .font(AppTypography.bodyMedium(scale))
                                    Text(workspaceSynced
                                         ? "Included in Pro Cloud Sync across your computers."
                                         : "Sync is off for this workspace.")
                                        .font(.system(size: 11.5 * scale.multiplier))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.switch)
                            .disabled(!workspaceSynced)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.035))
                        )

                        Divider()

                        // 7. Delete card action (§7.1, §13.2)
                        HStack {
                            Button(role: .destructive) {
                                store.requestDeleteCard(cardId: card.id)
                            } label: {
                                Label("Delete Card", systemImage: "trash")
                                    .font(.system(size: 12.5, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)

                            Spacer()

                            if card.cardType == .snippet || card.cardType == .scratchpad || card.cardType == .aiTask {
                                TokenMetricsFooterView(card: card, store: store)
                            }

                            Text("Changes save automatically")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(16)
                }
            }
            .frame(width: frame.width, height: frame.height)
            .contentPanelSurface(elevation: 24, isFocused: store.focusedSurface == .cardEditor(card.id))

            // Native macOS 8-edge & corner window resize perimeter (with Shift-to-grid snap)
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if !isResizing {
                        isResizing = true
                        resizeStartFrame = frame
                        activeResizeEdge = edge
                    }
                    lastResizeDelta = delta
                    applyEditorResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveFrame {
                        store.commitEditorFrame(finalFrame)
                    }
                    isResizing = false
                    resizeStartFrame = nil
                    activeResizeEdge = nil
                    liveFrame = nil
                    store.activeSnapPoint = nil
                    store.isShiftSnappingActive = false
                }
            )
        }
        .frame(width: frame.width, height: frame.height)
        .trackOverlayFocusSurface(.cardEditor(card.id), layerPriority: 40)
        .onAppear {
            syncLocalFieldsFromStore()
        }
        .onChange(of: card.id) { _, _ in
            mentionSession.reset()
            store.isAtPickerOpen = false
            imageErrorBanner = nil
            syncLocalFieldsFromStore()
        }
        .onChange(of: store.isShiftSnappingActive) { _, shiftHeld in
            if isResizing, let edge = activeResizeEdge {
                applyEditorResize(edge: edge, delta: lastResizeDelta, shiftHeld: shiftHeld)
            }
        }
        .onChange(of: store.isAtPickerOpen) { _, isOpen in
            if !isOpen && mentionSession.isOpen {
                activeTextView?.closeMentionPicker()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card editor for \(card.title)")
        .offset(x: frame.minX, y: frame.minY)
    }

    // MARK: - Header

    @ViewBuilder
    private func editorHeader(scale: ReadingTextScale) -> some View {
        HStack(spacing: 8) {
            if let lastHistory = store.editorBackStack.last,
               let prevCard = store.card(by: lastHistory.cardId) {
                Button {
                    store.navigateEditorBack()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Back")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .adaptiveGlassControl(cornerRadius: 7)
                }
                .buttonStyle(.plain)
                .help("Return to “\(prevCard.title)”")
                .accessibilityLabel("Back to \(prevCard.title)")
            }

            // Draggable header label + immutable Card Type pill
            HStack(spacing: 7) {
                Text("Edit Card")
                    .font(AppTypography.title(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)

                HStack(spacing: 4) {
                    Image(systemName: card.cardType.badgeIconName)
                        .font(.system(size: 10, weight: .semibold))
                    Text(card.cardType.displayName)
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(theme.accent.opacity(0.13)))
                .help("Card type is locked after creation")

                // Honest persistence status indicator (§7.2: never claims saved when persistence failed!)
                if store.persistenceError != nil {
                    Button {
                        store.retrySave()
                    } label: {
                        Label("Unsaved — Retry", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.orange.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                } else if store.isSaving || store.hasUnsavedChanges {
                    Text("Saving…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Saved")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }

                Spacer()
            }
            .contentShape(Rectangle())
            .gesture(editorDragGesture(baseFrame: currentFrame))

            // History icon button (with amber conflict badge when unreviewed conflict backup exists) + Sync pill
            Button {
                store.historyModalCardId = card.id
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 26, height: 26)
                        .adaptiveGlassControl(cornerRadius: 7)
                    if store.unreviewedConflictCardIds.contains(card.id) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6, height: 6)
                            .offset(x: -1, y: 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Version History")
            .accessibilityLabel("Version History for \(card.title)")

            if store.accountUIState != .signedOut {
                let isSynced = store.isCardEffectivelySynced(card)
                HStack(spacing: 4) {
                    Image(systemName: isSynced ? "icloud" : "icloud.slash")
                        .font(.system(size: 10, weight: .medium))
                    Text(isSynced ? "Synced" : "Local Only")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(isSynced ? theme.textSecondary : .orange)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(theme.subtleFill))
            }

            // Primary header action by Card Type
            switch card.cardType {
            case .snippet:
                Button {
                    store.copyWholeCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                } label: {
                    Label("Copy Card", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .adaptiveGlassControl(cornerRadius: 8)
                }
                .buttonStyle(.plain)
                .help("Copy complete resolved text and dismiss overlay")

            case .terminal:
                #if DIRECT_DISTRIBUTION
                let isRunning = store.terminalManager.isProcessRunning(for: card.id)
                Button {
                    store.activateCard(cardId: card.id)
                } label: {
                    Label(isRunning ? "Running" : "Run", systemImage: isRunning ? "waveform" : "play.fill")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .adaptiveGlassControl(cornerRadius: 8)
                }
                .buttonStyle(.plain)
                .disabled(isRunning || card.terminalCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help(isRunning ? "A process is currently running in this terminal" : "Run configured command")
                #else
                EmptyView()
                #endif

            case .browser:
                Button {
                    store.activateCard(cardId: card.id)
                } label: {
                    Label("Open Browser", systemImage: "globe")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .adaptiveGlassControl(cornerRadius: 8)
                }
                .buttonStyle(.plain)
                .help("Expand browser card on canvas")

            case .checklist, .scratchpad:
                Button {
                    store.copyWholeCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .adaptiveGlassControl(cornerRadius: 8)
                }
                .buttonStyle(.plain)

            case .fileBoard:
                EmptyView()

            case .launcher, .macro, .aiTask, .aiChat:
                Button {
                    store.activateCard(cardId: card.id)
                } label: {
                    Label("Run", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .adaptiveGlassControl(cornerRadius: 8)
                }
                .buttonStyle(.plain)
            }

            Button {
                store.closeEditor()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .help("Close editor (Escape)")
            .accessibilityLabel("Close editor")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.panelHeader.opacity(theme.effectiveMaterialStyle.usesFrostedBackdrop ? 0.42 : 0.96))
    }

    // MARK: - Title & Description

    @ViewBuilder
    private func titleFieldSection(scale: ReadingTextScale) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Title")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)
                Spacer()
                if card.labelMode == .text && card.title.count > 32 {
                    Text("Canvas shows first 32 characters; full title is searchable")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }

            TextField("Card title", text: $titleInput)
                .textFieldStyle(.plain)
                .font(AppTypography.title(scale, traits: theme.traits))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .strokeBorder(
                            store.hasUnfinishedTitleDraft(for: card.id)
                                ? Color.orange.opacity(0.75)
                                : theme.border,
                            lineWidth: 1
                        )
                )
                .onChange(of: titleInput) { _, newValue in
                    store.updateCardTitle(cardId: card.id, rawInput: newValue)
                }

            if store.hasUnfinishedTitleDraft(for: card.id) {
                Label(
                    "Title is currently blank. Keeping “\(card.title)” until you enter a nonblank title.",
                    systemImage: "info.circle"
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder
    private func descriptionFieldSection(scale: ReadingTextScale) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Description (optional)")
                .font(AppTypography.caption(scale))
                .foregroundStyle(.secondary)

            TextField("Shown on card hover, master list, and embedded references…", text: $descriptionInput, axis: .vertical)
                .textFieldStyle(.plain)
                .font(AppTypography.body(scale, traits: theme.traits))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2...4)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )
                .onChange(of: descriptionInput) { _, newValue in
                    store.updateCardDescription(cardId: card.id, description: newValue)
                }
        }
    }

    // MARK: - Multiline Content & Live Reference Editor (§7.3, §8, §9)

    @ViewBuilder
    private func contentEditorSection(scale: ReadingTextScale) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Content")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Type @ to embed another card")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            ZStack(alignment: .topLeading) {
                ReferenceTextEditorView(
                    cardId: card.id,
                    segments: card.segments,
                    reloadVersion: store.editorReloadVersion,
                    initialCaretLocation: store.currentEditorCaretLocation,
                    readingTextScale: scale,
                    resolvedTheme: theme,
                    store: store,
                    mentionSession: mentionSession,
                    onSegmentsChanged: { newSegments, caret in
                        store.currentEditorCaretLocation = caret
                        store.updateCardSegments(cardId: card.id, segments: newSegments)
                    },
                    onEditChildCard: { childId in
                        store.openEditor(for: childId, pushCurrentToBackStack: true)
                    },
                    onCaretChanged: { caret in
                        store.currentEditorCaretLocation = caret
                    },
                    onShowTransientError: { message in
                        store.errorBanner = message
                    },
                    onTextViewReady: { textView in
                        activeTextView = textView
                    }
                )
                .frame(minHeight: 136, maxHeight: 220)
                .background(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )

                // Anchored scrollable `@` typeahead picker (§8.1, §8.2)
                if mentionSession.isOpen {
                    let anchorX = min(max(8, mentionSession.caretAnchorRect.minX), max(8, currentFrame.width - 376))
                    let anchorY = min(mentionSession.caretAnchorRect.maxY + 4, 150)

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
    }

    // MARK: - Terminal Card Configuration & Embedded Interactive Terminal

    @ViewBuilder
    private func terminalConfigurationSection(scale: ReadingTextScale) -> some View {
        let effective = store.effectiveTerminalConfig(for: card)
        let session = store.terminalManager.getOrCreateSession(for: card, workingDirectoryOverride: effective.effectiveDirectory)
        let glowColor = ColorPalette.color(fromHex: store.settings.runningGlowColorHex)

        VStack(alignment: .leading, spacing: 12) {
            // Working directory picker (portable ~/ normalized + optional per-device local override)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Working Directory")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if effective.hasLocalDirectoryOverride {
                        Text("Using local override on this Mac")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.accent)
                    }
                }

                HStack(spacing: 8) {
                    TextField("~/Projects/my-app", text: $terminalDirectoryInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                                .fill(theme.inputBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                                .strokeBorder(theme.border, lineWidth: 1)
                        )
                        .onChange(of: terminalDirectoryInput) { _, newValue in
                            store.updateTerminalDirectory(cardId: card.id, directory: newValue)
                        }

                    Button("Choose…") {
                        presentDirectoryChooser(asLocalOverride: false)
                    }
                    .controlSize(.small)
                }

                if effective.hasLocalDirectoryOverride, let overridePath = store.localCardOverrides[card.id]?.terminalDirectoryOverride {
                    HStack(spacing: 8) {
                        Image(systemName: "desktopcomputer")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.accent)
                        Text("This Mac: \(overridePath)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Change…") {
                            presentDirectoryChooser(asLocalOverride: true)
                        }
                        .controlSize(.mini)
                        Button("Reset") {
                            store.setLocalTerminalDirectoryOverride(cardId: card.id, directory: nil)
                            let nextEffective = store.effectiveTerminalConfig(for: card).effectiveDirectory
                            if let session = store.terminalManager.session(for: card.id), !session.isProcessRunning {
                                session.restartShell(directory: nextEffective)
                            }
                        }
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(theme.accent.opacity(0.09))
                    )
                }

                if effective.isFallbackToHome {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                        Text("Path not found on this Mac — using Home folder")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(2)
                        Spacer()
                        Button("Choose local folder…") {
                            presentDirectoryChooser(asLocalOverride: true)
                        }
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.orange.opacity(0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.30), lineWidth: 0.75)
                    )
                }

                if effective.isUnsupportedOnCurrentOS, let shellName = effective.effectiveShell {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                        Text("Shell “\(shellName)” is Windows-only — using macOS default shell here (setting preserved for Windows).")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            // Command to execute when main card is clicked
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Command on Card Click")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Ignored if a process is already running")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }

                TextField("e.g. npm run dev, python3 -m http.server, claude", text: $terminalCommandInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                            .fill(theme.inputBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                    .onChange(of: terminalCommandInput) { _, newValue in
                        store.updateTerminalCommand(cardId: card.id, command: newValue)
                    }
            }

            Toggle(isOn: Binding(
                get: { card.showMiniTerminalOnCard },
                set: { store.setShowMiniTerminalOnCard(cardId: card.id, show: $0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Show interactive terminal on canvas card")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Embeds the live interactive terminal directly on the main card tile.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            // Embedded Interactive Terminal Window (all keys including Ctrl+C go directly to the PTY when focused)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(session.isProcessRunning ? glowColor : Color.secondary.opacity(0.45))
                            .frame(width: 7, height: 7)
                            .shadow(color: session.isProcessRunning ? glowColor.opacity(0.85) : .clear, radius: 4)
                        Text(session.isProcessRunning
                             ? "Running\(session.runningProcessName.map { ": \($0)" } ?? "")"
                             : "Interactive Terminal (idle)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(session.isProcessRunning ? glowColor : theme.textSecondary)
                    }

                    Spacer()

                    Button {
                        store.activateCard(cardId: card.id)
                    } label: {
                        Label("Run", systemImage: "play.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .disabled(session.isProcessRunning || card.terminalCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        session.sendInterrupt()
                    } label: {
                        Label("^C", systemImage: "stop.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Send Ctrl+C interrupt to terminal")

                    Button {
                        session.clearScreen()
                    } label: {
                        Image(systemName: "eraser")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Clear terminal screen")

                    Button {
                        session.restartShell(directory: effective.effectiveDirectory)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Restart shell in working directory")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(theme.panelHeader.opacity(0.85))

                Divider().opacity(0.45)

                if let blocked = session.sandboxBlockedMessage {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Direct Build Required for Live Shell PTY", systemImage: "terminal")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(blocked)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.12))
                } else {
                    EmbeddedTerminalView(
                        session: session,
                        workingDirectory: effective.effectiveDirectory,
                        isDark: true,
                        insetX: 10,
                        insetY: 8
                    )
                    .frame(minHeight: 240, maxHeight: 300)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(session.isProcessRunning ? glowColor.opacity(0.55) : theme.border, lineWidth: 1)
            )
        }
    }

    // MARK: - Browser Card Configuration

    @ViewBuilder
    private func browserConfigurationSection(scale: ReadingTextScale) -> some View {
        let isRunning = store.browserManager.isSessionRunning(for: card.id)
        let isExpanded = store.browserManager.isExpanded(for: card.id)
        let glowColor = ColorPalette.color(fromHex: store.settings.runningGlowColorHex)

        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Home URL")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                TextField("https://google.com", text: $browserURLInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                            .fill(theme.inputBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                    .onChange(of: browserURLInput) { _, newValue in
                        store.updateBrowserURL(cardId: card.id, url: newValue)
                    }
            }

            HStack(spacing: 8) {
                Button {
                    store.activateCard(cardId: card.id)
                } label: {
                    Label(isExpanded ? "Browser Open" : (isRunning ? "Resume Browser" : "Open Browser"), systemImage: "globe")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    store.browserManager.openInSystemBrowser(card: card)
                } label: {
                    Label("Open in System Browser", systemImage: "arrow.up.right")
                        .font(.system(size: 12, weight: .medium))
                }
                .controlSize(.small)

                if isRunning {
                    Button("Close Session") {
                        store.closeBrowser(cardId: card.id)
                    }
                    .controlSize(.small)
                }
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(isRunning ? glowColor : theme.textTertiary.opacity(0.4))
                    .frame(width: 7, height: 7)
                Text(isRunning
                     ? "Live session active (cookies & sign-ins persist automatically)"
                     : "Click the card on the canvas to expand and load this URL. Cookies persist across sessions.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    private func presentDirectoryChooser(asLocalOverride: Bool = false) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = asLocalOverride
            ? "Choose a working directory override for this Mac only."
            : "Choose working directory for this terminal card."
        let startDir = store.effectiveTerminalConfig(for: card).effectiveDirectory
        panel.directoryURL = URL(fileURLWithPath: startDir, isDirectory: true)

        let response = NativePanelPresenter.runModal(panel, store: store)

        if response == .OK, let url = panel.url {
            if asLocalOverride {
                store.setLocalTerminalDirectoryOverride(cardId: card.id, directory: url.path)
            } else {
                let portable = TerminalPathNormalizer.normalizeForStorage(url.path)
                terminalDirectoryInput = portable
                store.updateTerminalDirectory(cardId: card.id, directory: portable)
            }
            if let session = store.terminalManager.session(for: card.id), !session.isProcessRunning {
                session.restartShell(directory: url.path)
            }
        }
    }

    // MARK: - Appearance Section (§6.2, §6.3, §6.4, §6.5)

    @ViewBuilder
    private func appearanceSection(scale: ReadingTextScale) -> some View {
        let fgColor = ColorPalette.color(fromHex: card.foregroundColorHex)
        let bgColor = ColorPalette.color(fromHex: card.backgroundColorHex)
        let contrastRatio = ColorPalette.contrastRatio(
            foregroundHex: card.foregroundColorHex,
            backgroundHex: card.backgroundColorHex
        )

        DisclosureGroup(isExpanded: $isAppearanceExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                // Visual media selector (Title + optional Icon or Image) + Show Title toggle + live tile preview
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Card Visual")
                                .font(AppTypography.caption(scale))
                                .foregroundStyle(.secondary)

                            Picker("Card Visual", selection: Binding(
                                get: { card.labelMode },
                                set: { handleLabelModeSelected($0) }
                            )) {
                                Text("Title Only").tag(LabelMode.text)
                                Text("Icon").tag(LabelMode.icon)
                                Text("Image").tag(LabelMode.image)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 230)
                        }

                        if card.labelMode != .text {
                            Toggle(isOn: Binding(
                                get: { card.showTitleOnCard },
                                set: { store.setCardShowTitleOnCard(cardId: card.id, showTitle: $0) }
                            )) {
                                Text("Show title with \(card.labelMode == .icon ? "icon" : "image")")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                            }
                            .toggleStyle(.checkbox)
                            .help("Uncheck to display a larger \(card.labelMode == .icon ? "icon" : "image") alone on the card.")
                        }
                    }

                    Spacer()

                    // Live label preview tile
                    liveLabelPreview(bgColor: bgColor, fgColor: fgColor)
                }

                // Mode-specific controls
                if card.labelMode == .icon {
                    iconControlsSection()
                } else if card.labelMode == .image {
                    imageControlsSection()
                }

                Divider()

                // Curated named color presets (§6.4)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Color Presets")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ForEach(ColorPalette.presets) { preset in
                            let isSelected = (card.colorPresetId == preset.id)
                            Button {
                                store.applyColorPreset(cardId: card.id, preset: preset)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(preset.foregroundColor)
                                        .frame(width: 9, height: 9)
                                    Text(preset.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(preset.foregroundColor)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(preset.backgroundColor)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? theme.accent : Color.primary.opacity(0.14),
                                            lineWidth: isSelected ? 2 : 0.8
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(preset.name) color preset")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    // Active Theme's curated 4-card palette for optional harmony
                    if theme.theme.id != ThemeCatalog.defaultThemeId {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(theme.theme.name) Palette")
                                .font(AppTypography.caption(scale))
                                .foregroundStyle(theme.textSecondary)

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                                ForEach(theme.theme.cardPresets) { preset in
                                    let isSelected = ColorPalette.normalizeHex(card.backgroundColorHex) == ColorPalette.normalizeHex(preset.backgroundHex)
                                        && ColorPalette.normalizeHex(card.foregroundColorHex) == ColorPalette.normalizeHex(preset.foregroundHex)
                                    Button {
                                        store.applyColorPreset(cardId: card.id, preset: preset)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(preset.foregroundColor)
                                                .frame(width: 9, height: 9)
                                            Text(preset.name)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(preset.foregroundColor)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(preset.backgroundColor)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(
                                                    isSelected ? theme.accent : Color.primary.opacity(0.14),
                                                    lineWidth: isSelected ? 2 : 0.8
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(theme.theme.name) \(preset.name) color preset")
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }

                // Independent Background & Foreground swatches + native custom-color pickers (§6.4)
                VStack(alignment: .leading, spacing: 8) {
                    ColorSwatchRowView(
                        label: "Background",
                        swatches: ColorPalette.backgroundSwatches,
                        selectedHex: card.backgroundColorHex,
                        onSelectHex: { store.setCardBackgroundColor(cardId: card.id, hex: $0) }
                    )

                    ColorSwatchRowView(
                        label: "Foreground",
                        swatches: ColorPalette.foregroundSwatches,
                        selectedHex: card.foregroundColorHex,
                        onSelectHex: { store.setCardForegroundColor(cardId: card.id, hex: $0) }
                    )

                    // Subtle contrast indication without silently overriding (§6.4)
                    if contrastRatio < 4.5 {
                        Label(
                            String(format: "Low contrast (%.1f:1) — text and monochrome icons may be harder to read", contrastRatio),
                            systemImage: "circle.lefthalf.filled"
                        )
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange)
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Text("Appearance")
                .font(AppTypography.bodyMedium(scale))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    @ViewBuilder
    private func liveLabelPreview(bgColor: Color, fgColor: Color) -> some View {
        ZStack {
            switch card.labelMode {
            case .text:
                Text(card.displayShortTitle)
                    .font(.system(size: 12, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                    .foregroundStyle(fgColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            case .icon:
                if let sym = card.symbolName, SymbolCatalog.isSymbolAvailable(sym) {
                    if card.showTitleOnCard {
                        VStack(spacing: 3) {
                            Image(systemName: sym)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(fgColor)
                            Text(card.displayShortTitle)
                                .font(.system(size: 10.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                                .foregroundStyle(fgColor)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                        }
                    } else {
                        Image(systemName: sym)
                            .font(.system(size: 26, weight: .regular))
                            .foregroundStyle(fgColor)
                    }
                } else {
                    Text(card.displayShortTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(fgColor)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
            case .image:
                if let assetId = card.imageAssetId,
                   let img = store.imageStore.thumbnail(for: assetId, maxPixelSize: 128) {
                    if card.showTitleOnCard {
                        VStack(spacing: 3) {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 24)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            Text(card.displayShortTitle)
                                .font(.system(size: 10, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                                .foregroundStyle(fgColor)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                        }
                    } else {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(5)
                    }
                } else {
                    Text(card.displayShortTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(fgColor)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
            }
        }
        .frame(width: 112, height: 56)
        .background(bgColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ColorPalette.subtleBorderColor(forBackgroundHex: card.backgroundColorHex, increasedContrast: false), lineWidth: 1)
        )
        .accessibilityLabel("Live visual label preview")
    }

    @ViewBuilder
    private func iconControlsSection() -> some View {
        let savedSymbol = card.symbolName
        let isUnavailable = savedSymbol != nil && !SymbolCatalog.isSymbolAvailable(savedSymbol!)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    store.isIconPickerOpen = true
                } label: {
                    Label("Choose Icon…", systemImage: savedSymbol.flatMap { SymbolCatalog.isSymbolAvailable($0) ? $0 : nil } ?? "square.grid.2x2")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .popover(isPresented: Binding(
                    get: { store.isIconPickerOpen },
                    set: { store.isIconPickerOpen = $0 }
                ), arrowEdge: .bottom) {
                    IconPickerPopoverView(
                        selectedSymbolName: card.symbolName,
                        foregroundHex: card.foregroundColorHex,
                        backgroundHex: card.backgroundColorHex,
                        onSelect: { symbolName in
                            store.setCardSymbol(cardId: card.id, symbolName: symbolName)
                            store.isIconPickerOpen = false
                        },
                        onCancel: {
                            store.isIconPickerOpen = false
                        }
                    )
                    .applyAppTheme(store: store)
                }

                if let sym = savedSymbol, let item = SymbolCatalog.item(for: sym) {
                    Text(item.label)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            if isUnavailable, let sym = savedSymbol {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Saved icon “\(sym)” is unavailable on this macOS version. Showing short title fallback.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder
    private func imageControlsSection() -> some View {
        let assetId = card.imageAssetId
        let hasValidImage = assetId.flatMap { store.imageStore.thumbnail(for: $0, maxPixelSize: 256) } != nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button("Choose Image…") {
                    presentImageFileChooser(fallbackModeOnCancel: nil)
                }
                .controlSize(.small)

                Button("Paste Image") {
                    importImageFromClipboard()
                }
                .controlSize(.small)

                if assetId != nil {
                    Button("Remove Image", role: .destructive) {
                        store.removeCardImageAsset(cardId: card.id)
                        imageErrorBanner = nil
                    }
                    .controlSize(.small)
                }
            }

            // Explicit drag/drop target for label-image import (§6.5)
            HStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                Text("Drop a PNG, JPEG, or still image here to use as visual label")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isDropTargeted ? theme.accent : Color.primary.opacity(0.18),
                        style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1, dash: [5, 4])
                    )
            )
            .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
                handleDroppedImage(providers: providers)
            }

            if let assetId, !hasValidImage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Saved label image (\(assetId.prefix(8))…) is missing or unreadable. Showing short text title; copying text is unaffected.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.orange)
                }
            }

            if let imageErrorBanner {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(imageErrorBanner)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.red)
                    Spacer()
                    Button("Retry") {
                        presentImageFileChooser(fallbackModeOnCancel: nil)
                    }
                    .controlSize(.mini)
                }
            }
        }
    }

    // MARK: - Used By Backlinks Section (§10, A21-A24)

    @ViewBuilder
    private func usedBySection(parents: [BacklinkEntry], scale: ReadingTextScale) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Used by")
                    .font(AppTypography.bodyMedium(scale))
                if !parents.isEmpty {
                    Text("\(parents.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                Spacer()
            }

            if parents.isEmpty {
                Text("Not used by another card")
                    .font(AppTypography.secondary(scale))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(parents) { entry in
                            BacklinkRowView(entry: entry, store: store) {
                                store.openEditor(for: entry.parentCard.id, pushCurrentToBackStack: true)
                            }
                        }
                    }
                }
                .frame(maxHeight: 140)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    // MARK: - Label Mode & Image Import Helpers (§6.5)

    private func handleLabelModeSelected(_ newMode: LabelMode) {
        let previousMode = card.labelMode
        if newMode == .image && card.imageAssetId == nil {
            // Choosing Image mode without an asset opens the chooser; cancelling preserves previous mode (§6.5)
            presentImageFileChooser(fallbackModeOnCancel: previousMode)
        } else {
            store.setCardLabelMode(cardId: card.id, mode: newMode)
        }
    }

    private func presentImageFileChooser(fallbackModeOnCancel: LabelMode?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .gif, .bmp, .webP]
        panel.message = "Choose a still image for this card's visual label."
        let response = NativePanelPresenter.runModal(panel, store: store)

        guard response == .OK, let url = panel.url else {
            if let fallback = fallbackModeOnCancel {
                store.setCardLabelMode(cardId: card.id, mode: fallback)
            }
            return
        }

        do {
            let assetId = try store.imageStore.importImage(from: url)
            imageErrorBanner = nil
            store.setCardImageAsset(cardId: card.id, assetId: assetId)
        } catch {
            imageErrorBanner = error.localizedDescription
            if let fallback = fallbackModeOnCancel {
                store.setCardLabelMode(cardId: card.id, mode: fallback)
            }
        }
    }

    private func importImageFromClipboard() {
        do {
            let assetId = try store.imageStore.importImage(from: .general)
            imageErrorBanner = nil
            store.setCardImageAsset(cardId: card.id, assetId: assetId)
        } catch {
            imageErrorBanner = error.localizedDescription
        }
    }

    private func handleDroppedImage(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url else { return }
                Task { @MainActor in
                    do {
                        let assetId = try store.imageStore.importImage(from: url)
                        imageErrorBanner = nil
                        store.setCardImageAsset(cardId: card.id, assetId: assetId)
                    } catch {
                        imageErrorBanner = error.localizedDescription
                    }
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task { @MainActor in
                    do {
                        let assetId = try store.imageStore.importImage(data: data)
                        imageErrorBanner = nil
                        store.setCardImageAsset(cardId: card.id, assetId: assetId)
                    } catch {
                        imageErrorBanner = error.localizedDescription
                    }
                }
            }
            return true
        }
        return false
    }

    private func syncLocalFieldsFromStore() {
        titleInput = store.editorTitleInput(for: card.id)
        descriptionInput = card.cardDescription
        terminalDirectoryInput = card.terminalDirectory
        terminalCommandInput = card.terminalCommand
        browserURLInput = card.browserURL
    }

    private func insertPlaceholderSyntax(_ token: String) {
        switch card.cardType {
        case .snippet:
            if let tv = activeTextView {
                tv.insertText(token, replacementRange: tv.selectedRange())
            } else {
                var next = card.segments
                next.append(.text(token))
                if store.updateCardSegments(cardId: card.id, segments: next) == nil {
                    store.editorReloadVersion &+= 1
                }
            }
        case .terminal:
            let updated = terminalCommandInput + token
            terminalCommandInput = updated
            store.updateTerminalCommand(cardId: card.id, command: updated)
        case .browser:
            let updated = browserURLInput + token
            browserURLInput = updated
            store.updateBrowserURL(cardId: card.id, url: updated)
        case .launcher:
            var p = card.typePayload.launcherPayload ?? LauncherPayload()
            p.target += token
            store.updateCardTypePayload(cardId: card.id, typePayload: .launcher(p))
        case .aiTask:
            var p = card.typePayload.aiTaskPayload ?? AITaskPayload()
            p.promptSegments.append(.text(token))
            store.updateCardTypePayload(cardId: card.id, typePayload: .aiTask(p))
            store.editorReloadVersion &+= 1
        default:
            break
        }
    }

    private func applyEditorResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        if store.isShiftSnappingActive != shiftHeld {
            store.isShiftSnappingActive = shiftHeld
        }
        let minSize = CGSize(
            width: min(420, max(320, store.usableCanvasSize.width - 24)),
            height: min(440, max(320, store.usableCanvasSize.height - 24))
        )
        let resized = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: minSize,
            usableSize: store.usableCanvasSize,
            margin: 12,
            snapToGrid: shiftHeld
        )
        liveFrame = resized
        store.activeSnapPoint = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
    }

    // MARK: - Move & Resize Gestures

    private func editorDragGesture(baseFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartOrigin = baseFrame.origin
                }
                if let start = dragStartOrigin {
                    let proposed = CGPoint(
                        x: start.x + value.translation.width,
                        y: start.y + value.translation.height
                    )
                    let clamped = GeometryAdapter.clampedDragOrigin(
                        proposed,
                        size: baseFrame.size,
                        usableSize: store.usableCanvasSize
                    )
                    liveOrigin = clamped
                }
            }
            .onEnded { _ in
                if let finalOrigin = liveOrigin {
                    store.commitEditorFrame(CGRect(origin: finalOrigin, size: baseFrame.size))
                }
                isDragging = false
                dragStartOrigin = nil
                liveOrigin = nil
            }
    }
}

private struct BacklinkRowView: View {
    let entry: BacklinkEntry
    let store: CanvasStore
    let onOpenParent: () -> Void

    @State private var isHovering = false
    @FocusState private var isFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let parent = entry.parentCard
        let scale = store.settings.readingTextScale

        Button(action: onOpenParent) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(parent.title)
                            .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)

                        if entry.occurrenceCount > 1 {
                            Text("×\(entry.occurrenceCount)")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(theme.accent.opacity(0.14)))
                        }

                        if !parent.isDedicatedVisible {
                            Text("List only")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(theme.subtleFill))
                        }
                    }

                    if parent.hasDescription {
                        Text(parent.cardDescription)
                            .font(AppTypography.secondary(scale, traits: theme.traits))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovering || isFocused ? theme.accent.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .onHover { hovering in
            isHovering = hovering
            updateHighlight(active: hovering || isFocused)
        }
        .onChange(of: isFocused) { _, focused in
            updateHighlight(active: isHovering || focused)
        }
        .accessibilityLabel(accessibleBacklinkLabel)
    }

    private func updateHighlight(active: Bool) {
        // Highlight ONLY displayed dedicated parents; never unhide list-only parents (§10, A22, A23)
        if active && entry.parentCard.isDedicatedVisible {
            store.highlightedCardId = entry.parentCard.id
        } else if !active && store.highlightedCardId == entry.parentCard.id {
            store.highlightedCardId = nil
        }
    }

    private var accessibleBacklinkLabel: String {
        var parts = [entry.parentCard.title]
        if entry.occurrenceCount > 1 { parts.append("referenced \(entry.occurrenceCount) times") }
        if !entry.parentCard.isDedicatedVisible { parts.append("list only") }
        if entry.parentCard.hasDescription { parts.append(entry.parentCard.cardDescription) }
        return parts.joined(separator: ", ")
    }
}
