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
    @State private var editingColorMode: ColorScheme? = nil
    @State private var imageErrorBanner: String?
    @State private var isDropTargeted: Bool = false
    @State private var isHydrating: Bool = false

    @Environment(\.resolvedTheme) private var theme

    private var baseFrame: CGRect {
        if let contextual = store.activeEditorAnchorFrame {
            return GeometryAdapter.adaptedEditorFrame(
                stored: contextual,
                usableSize: store.usableCanvasSize
            )
        }
        return GeometryAdapter.adaptedEditorFrame(
            stored: store.settings.editorFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    var body: some View {
        let scale = store.settings.readingTextScale
        let parents = store.directParents(of: card.id)

        FloatingOverlayWindow(
            store: store,
            surface: .cardEditor(card.id),
            layerPriority: 40,
            subOrder: store.floatingWindowZOrderIndex(for: .cardEditor(card.id)),
            baseFrame: baseFrame,
            minSize: CGSize(width: 420, height: 440),
            elevation: 24,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitEditorFrame(finalFrame)
            },
            header: {
                // Header: Back, status, History, Sync pill, Close (§7.1) — entire bar is draggable!
                editorHeader(scale: scale)
            },
            content: {
                VStack(spacing: 0) {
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

                            // 5.5 Dynamic Placeholders & Presets + Cloud Sync in Lumen hairline / dashed advanced well
                            if card.cardType == .snippet || card.cardType == .terminal || card.cardType == .browser || card.cardType == .launcher || card.cardType == .aiTask || card.cardType == .macro {
                                if card.cardType != .macro {
                                    HStack {
                                        SummonMonoEyebrow(text: "Dynamic Variables & Presets")
                                        Spacer()
                                        if !card.presets.isEmpty {
                                            SummonTagPill(text: "\(card.presets.count) presets")
                                        }
                                        Menu {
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
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text("Insert {{…}}")
                                                    .font(LumenFontRegistry.monoFont(size: 11, weight: .medium))
                                                Image(systemName: "chevron.down")
                                                    .font(.system(size: 8.5, weight: .semibold))
                                            }
                                            .foregroundStyle(theme.iconAccent)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(
                                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                                    .fill(theme.panelSurface)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                                    .stroke(theme.iconAccent.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
                                            )
                                        }
                                        .menuStyle(.borderlessButton)
                                        .menuIndicator(.hidden)
                                        .fixedSize()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                                            .fill(theme.subtleFill)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                                            .strokeBorder(theme.border, lineWidth: 1)
                                    )
                                }
                            }

                            // 6. Advanced Options (Placeholders behavior & Cloud Sync) in Lumen dashed well (collapsed by default)
                            let workspaceSynced = store.isProfileSyncEnabled(card.profileId)
                            let supportsPlaceholders = card.cardType == .snippet || card.cardType == .terminal || card.cardType == .browser || card.cardType == .launcher || card.cardType == .aiTask || card.cardType == .macro
                            SummonAdvancedDisclosureWell(
                                title: "Advanced · Placeholders & Cloud Sync",
                                subtitle: workspaceSynced
                                    ? (store.isCardSyncEnabled(card.id) ? "Cloud Sync on" : "Local only")
                                    : "Cloud Sync off for profile",
                                initiallyExpanded: false
                            ) {
                                VStack(alignment: .leading, spacing: 9) {
                                    if supportsPlaceholders {
                                        Toggle(isOn: Binding(
                                            get: { store.isRememberLastUsedEnabled(for: card) },
                                            set: { store.setRememberLastUsedInputs(cardId: card.id, enabled: $0) }
                                        )) {
                                            Text("Remember last used placeholder values on this Mac")
                                                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                                        }
                                        .toggleStyle(.switch)

                                        Toggle(isOn: Binding(
                                            get: { store.isPlaceholdersDisabled(for: card) },
                                            set: { store.setDisablePlaceholders(cardId: card.id, disabled: $0) }
                                        )) {
                                            Text("Disable {{…}} placeholders on this card")
                                                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                                        }
                                        .toggleStyle(.switch)

                                        Divider().overlay(theme.border)
                                    }

                                    Toggle(isOn: Binding(
                                        get: { workspaceSynced && store.isCardSyncEnabled(card.id) },
                                        set: { store.requestToggleCardSync(cardId: card.id, enabled: $0) }
                                    )) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Sync this card to the cloud")
                                                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                                            Text(workspaceSynced
                                                 ? "Included in Cloud Sync across your devices."
                                                 : "Cloud sync is off for this profile.")
                                                .font(LumenFontRegistry.uiFont(size: 11 * scale.multiplier))
                                                .foregroundStyle(theme.textSecondary)
                                        }
                                    }
                                    .toggleStyle(.switch)
                                    .disabled(!workspaceSynced)
                                }
                            }

                            Divider().overlay(theme.border)

                            // 7. Delete card action (§7.1, §13.2)
                            HStack {
                                Button(role: .destructive) {
                                    store.requestDeleteCard(cardId: card.id)
                                } label: {
                                    Label("Delete Card", systemImage: "trash")
                                }
                                .buttonStyle(SummonDestructiveButtonStyle(compact: true))

                                Spacer()

                                if card.cardType == .snippet || card.cardType == .scratchpad || card.cardType == .aiTask {
                                    TokenMetricsFooterView(card: card, store: store)
                                }

                                Text("SAVES AUTOMATICALLY")
                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                    .tracking(0.5)
                                    .foregroundStyle(theme.textTertiary)
                            }
                        }
                        .padding(16)
                    }
                }
            }
        )
        .onAppear {
            syncLocalFieldsFromStore()
        }
        .onChange(of: card.id) { _, _ in
            mentionSession.reset()
            store.isAtPickerOpen = false
            imageErrorBanner = nil
            syncLocalFieldsFromStore()
        }
        .onChange(of: card.updatedAt) { _, _ in
            syncExternalCardMutationsIfNeeded()
        }
        .onChange(of: store.isAtPickerOpen) { _, isOpen in
            if !isOpen && mentionSession.isOpen {
                activeTextView?.closeMentionPicker()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card editor for \(card.title)")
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
            .summonTooltip("Return to “\(prevCard.title)”")
            .accessibilityLabel("Back to \(prevCard.title)")
            }

            // Draggable header label + immutable Lumen Card Type tag (entire header bar is draggable via FloatingOverlayWindow!)
            HStack(spacing: 8) {
                Text("Edit Card")
                    .font(AppTypography.title(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)

                HStack(spacing: 4) {
                    LumenCardTypeIcon(cardType: card.cardType, size: 11.5)
                    Text(card.cardType.displayName.uppercased())
                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                        .tracking(0.5)
                }
                .foregroundStyle(theme.iconAccent)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                        .fill(theme.iconAccent.opacity(theme.isDark ? 0.16 : 0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                        .strokeBorder(theme.iconAccent.opacity(0.32), lineWidth: 1)
                )
                .summonTooltip("Card type is fixed", subtitle: "Create a new card to choose a different type")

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
            .summonTooltip("Version History", subtitle: "Compare or restore previous versions of this card")
            .accessibilityLabel("Version History for \(card.title)")

            if store.accountUIState != .signedOut {
                let isSynced = store.isCardEffectivelySynced(card)
                HStack(spacing: 4) {
                    Image(systemName: isSynced ? "icloud" : "icloud.slash")
                        .font(.system(size: 10, weight: .medium))
                    Text(isSynced ? "Cloud Sync" : "Local Only")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(isSynced ? theme.textSecondary : .orange)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(theme.subtleFill))
                .summonTooltip(
                    isSynced ? "Sync to the cloud (On)" : "Sync to the cloud (Off)",
                    subtitle: isSynced ? "Changes sync across your signed-in devices" : "Stored locally on this Mac only"
                )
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
            .summonTooltip("Close editor (Esc or ⌘W)")
            .accessibilityLabel("Close editor")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Title & Description

    @ViewBuilder
    private func titleFieldSection(scale: ReadingTextScale) -> some View {
        let allowsBlank = (card.cardType == .scratchpad || card.cardType == .checklist || card.cardType == .fileBoard)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(allowsBlank ? "Title (optional)" : "Title")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)
                Spacer()
                if card.labelMode == .text && card.title.count > 32 {
                    Text("Canvas shows first 32 characters; full title is searchable")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }

            TextField(allowsBlank ? "Optional card title" : "Card title", text: $titleInput)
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
                            (!allowsBlank && store.hasUnfinishedTitleDraft(for: card.id))
                                ? Color.orange.opacity(0.75)
                                : theme.border,
                            lineWidth: 1
                        )
                )
                .onChange(of: titleInput) { _, newValue in
                    guard !isHydrating else { return }
                    store.updateCardTitle(cardId: card.id, rawInput: newValue)
                }

            if !allowsBlank && store.hasUnfinishedTitleDraft(for: card.id) {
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
                    guard !isHydrating else { return }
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
                    let editorW = GeometryAdapter.adaptedEditorFrame(
                        stored: store.settings.editorFrame?.cgRect,
                        usableSize: store.usableCanvasSize
                    ).width
                    let anchorX = min(max(8, mentionSession.caretAnchorRect.minX), max(8, editorW - 376))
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

    // MARK: - Terminal Card Configuration (No embedded live terminal inside Edit Card)

    @ViewBuilder
    private func terminalConfigurationSection(scale: ReadingTextScale) -> some View {
        let effective = store.effectiveTerminalConfig(for: card)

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
                            guard !isHydrating else { return }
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
                        guard !isHydrating else { return }
                        store.updateTerminalCommand(cardId: card.id, command: newValue)
                    }
            }

            // Preferred Display Mode (Mini inside card vs. Pop-Out floating window; remembered automatically)
            VStack(alignment: .leading, spacing: 6) {
                Text("Default Terminal View")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                Picker("", selection: Binding(
                    get: { card.showMiniTerminalOnCard },
                    set: { preferMini in
                        // Persist preference without stealing `.cardEditor` focus or spawning a hidden PTY.
                        store.setShowMiniTerminalOnCard(cardId: card.id, show: preferMini)
                        let currentView = store.terminalViewState(for: card)
                        if preferMini && currentView == .popout {
                            store.terminalViewStateByCardId[card.id] = .mini
                        } else if !preferMini && currentView == .mini {
                            store.terminalViewStateByCardId[card.id] = .hidden
                        }
                    }
                )) {
                    Text("Mini on Card").tag(true)
                    Text("Pop-Out Window").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text("You can also pop out or dock back to the card directly from the terminal header — Summon remembers your last choice.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Browser Card Configuration

    @ViewBuilder
    private func browserConfigurationSection(scale: ReadingTextScale) -> some View {
        let isRunning = store.browserManager.isSessionRunning(for: card.id)
        let glowColor = ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex)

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
                        guard !isHydrating else { return }
                        store.updateBrowserURL(cardId: card.id, url: newValue)
                    }
            }

            if isRunning {
                HStack(spacing: 8) {
                    Button("Close Active Session") {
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
        let isEditingDark = (editingColorMode ?? (theme.isDark ? .dark : .light)) == .dark
        let lightColors = card.effectiveLightColors(for: theme)
        let darkColors = card.effectiveDarkColors(for: theme)
        let activeBgHex = isEditingDark ? darkColors.backgroundHex : lightColors.backgroundHex
        let activeFgHex = isEditingDark ? darkColors.foregroundHex : lightColors.foregroundHex
        let fgColor = ColorPalette.color(fromHex: activeFgHex)
        let bgColor = ColorPalette.color(fromHex: activeBgHex)
        let contrastRatio = ColorPalette.contrastRatio(
            foregroundHex: activeFgHex,
            backgroundHex: activeBgHex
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
                            .summonTooltip("Uncheck to display a larger \(card.labelMode == .icon ? "icon" : "image") alone on the card")
                        }
                    }

                    Spacer()

                    // Live label preview tile (reflects whichever Light/Dark mode is currently selected below)
                    liveLabelPreview(bgColor: bgColor, fgColor: fgColor, bgHex: activeBgHex)
                }

                // Mode-specific controls
                if card.labelMode == .icon {
                    iconControlsSection(bgHex: activeBgHex, fgHex: activeFgHex)
                } else if card.labelMode == .image {
                    imageControlsSection()
                }

                Divider()

                // Curated named color presets (each preset pairs tuned Light + Dark colors) (§6.4)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Color Presets")
                            .font(AppTypography.caption(scale))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Color Mode", selection: Binding(
                            get: { editingColorMode ?? (theme.isDark ? .dark : .light) },
                            set: { editingColorMode = $0 }
                        )) {
                            Label("Light", systemImage: "sun.max").tag(ColorScheme.light)
                            Label("Dark", systemImage: "moon").tag(ColorScheme.dark)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 146)
                        .summonTooltip(
                            "Customize Light & Dark colors",
                            subtitle: "Presets set both modes automatically; toggle here to fine-tune each mode"
                        )
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(ColorPalette.allPresetsWithDefault) { preset in
                            let isSelected = (card.colorPresetId == preset.id)
                            let chipBgHex: String = {
                                if preset.id == ColorPalette.themeDefault.id {
                                    return isEditingDark ? theme.defaultDarkCardBackgroundHex : theme.defaultLightCardBackgroundHex
                                }
                                return preset.backgroundHex(isDark: isEditingDark)
                            }()
                            let chipFgHex: String = {
                                if preset.id == ColorPalette.themeDefault.id {
                                    return isEditingDark ? theme.defaultDarkCardForegroundHex : theme.defaultLightCardForegroundHex
                                }
                                return preset.foregroundHex(isDark: isEditingDark)
                            }()
                            let chipBg = ColorPalette.color(fromHex: chipBgHex)
                            let chipFg = ColorPalette.color(fromHex: chipFgHex)

                            Button {
                                store.applyColorPreset(cardId: card.id, preset: preset)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(chipFg)
                                        .frame(width: 8, height: 8)
                                    Text(preset.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(chipFg)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(chipBg)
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
                                    let isSelected = card.colorPresetId != ColorPalette.themeDefault.id
                                        && ColorPalette.normalizeHex(card.backgroundColorHex) == ColorPalette.normalizeHex(preset.backgroundHex)
                                        && ColorPalette.normalizeHex(card.foregroundColorHex) == ColorPalette.normalizeHex(preset.foregroundHex)
                                    let chipBg = preset.backgroundColor(isDark: isEditingDark)
                                    let chipFg = preset.foregroundColor(isDark: isEditingDark)
                                    Button {
                                        store.applyColorPreset(cardId: card.id, preset: preset)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(chipFg)
                                                .frame(width: 9, height: 9)
                                            Text(preset.name)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(chipFg)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(chipBg)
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

                // Independent Background & Foreground swatches + native custom-color pickers for Light & Dark modes (§6.4)
                VStack(alignment: .leading, spacing: 8) {
                    ColorSwatchRowView(
                        label: isEditingDark ? "Dark Background" : "Light Background",
                        swatches: isEditingDark ? ColorPalette.darkBackgroundSwatches : ColorPalette.backgroundSwatches,
                        selectedHex: activeBgHex,
                        onSelectHex: { hex in
                            if isEditingDark {
                                store.setCardDarkBackgroundColor(cardId: card.id, hex: hex)
                            } else {
                                store.setCardBackgroundColor(cardId: card.id, hex: hex)
                            }
                        }
                    )

                    ColorSwatchRowView(
                        label: isEditingDark ? "Dark Text" : "Light Text",
                        swatches: ColorPalette.foregroundSwatches,
                        selectedHex: activeFgHex,
                        onSelectHex: { hex in
                            if isEditingDark {
                                store.setCardDarkForegroundColor(cardId: card.id, hex: hex)
                            } else {
                                store.setCardForegroundColor(cardId: card.id, hex: hex)
                            }
                        }
                    )

                    // Subtle contrast indication without silently overriding (§6.4)
                    if contrastRatio < 4.5 {
                        Label(
                            String(format: "Low contrast in %@ mode (%.1f:1) — text and monochrome icons may be harder to read", isEditingDark ? "Dark" : "Light", contrastRatio),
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
    private func liveLabelPreview(bgColor: Color, fgColor: Color, bgHex: String) -> some View {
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
                   let img = store.cachedThumbnailOrLoadAsync(for: assetId, maxPixelSize: 128) {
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
                .strokeBorder(ColorPalette.subtleBorderColor(forBackgroundHex: bgHex, increasedContrast: false), lineWidth: 1)
        )
        .accessibilityLabel("Live visual label preview")
    }

    @ViewBuilder
    private func iconControlsSection(bgHex: String, fgHex: String) -> some View {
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
                        foregroundHex: fgHex,
                        backgroundHex: bgHex,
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
        let _ = assetId.flatMap { store.cachedThumbnailOrLoadAsync(for: $0, maxPixelSize: 256) }
        let isKnownMissing = assetId.map { store.imageStore.isThumbnailKnownMissingOrUnreadable(for: $0, maxPixelSize: 256) } ?? false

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

            if let assetId, isKnownMissing {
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

        let targetCardId = card.id
        let imageStore = store.imageStore
        Task.detached(priority: .userInitiated) {
            let result = Result { try imageStore.importImage(from: url) }
            await MainActor.run {
                switch result {
                case .success(let assetId):
                    imageErrorBanner = nil
                    store.setCardImageAsset(cardId: targetCardId, assetId: assetId)
                case .failure(let error):
                    imageErrorBanner = error.localizedDescription
                    if let fallback = fallbackModeOnCancel {
                        store.setCardLabelMode(cardId: targetCardId, mode: fallback)
                    }
                }
            }
        }
    }

    private func importImageFromClipboard() {
        let pb = NSPasteboard.general
        let rawData: Data? = pb.data(forType: .png) ?? pb.data(forType: .tiff)
        let fileURL: URL? = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first
        let targetCardId = card.id
        let imageStore = store.imageStore

        Task.detached(priority: .userInitiated) {
            let result: Result<String, Error>
            if let rawData {
                result = Result { try imageStore.importImage(data: rawData) }
            } else if let fileURL {
                result = Result { try imageStore.importImage(from: fileURL) }
            } else {
                result = .failure(ImageImportError.unsupportedFormat)
            }
            await MainActor.run {
                switch result {
                case .success(let assetId):
                    imageErrorBanner = nil
                    store.setCardImageAsset(cardId: targetCardId, assetId: assetId)
                case .failure(let error):
                    imageErrorBanner = error.localizedDescription
                }
            }
        }
    }

    private func handleDroppedImage(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        let targetCardId = card.id
        let imageStore = store.imageStore

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url else { return }
                Task.detached(priority: .userInitiated) {
                    let result = Result { try imageStore.importImage(from: url) }
                    await MainActor.run {
                        switch result {
                        case .success(let assetId):
                            imageErrorBanner = nil
                            store.setCardImageAsset(cardId: targetCardId, assetId: assetId)
                        case .failure(let error):
                            imageErrorBanner = error.localizedDescription
                        }
                    }
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task.detached(priority: .userInitiated) {
                    let result = Result { try imageStore.importImage(data: data) }
                    await MainActor.run {
                        switch result {
                        case .success(let assetId):
                            imageErrorBanner = nil
                            store.setCardImageAsset(cardId: targetCardId, assetId: assetId)
                        case .failure(let error):
                            imageErrorBanner = error.localizedDescription
                        }
                    }
                }
            }
            return true
        }
        return false
    }

    private func syncLocalFieldsFromStore() {
        isHydrating = true
        titleInput = store.editorTitleInput(for: card.id)
        descriptionInput = card.cardDescription
        terminalDirectoryInput = card.terminalDirectory
        terminalCommandInput = card.terminalCommand
        browserURLInput = card.browserURL
        DispatchQueue.main.async {
            isHydrating = false
        }
    }

    private func syncExternalCardMutationsIfNeeded() {
        guard !isHydrating else { return }
        let storeTitle = store.editorTitleInput(for: card.id)
        if titleInput != storeTitle && store.draftsByCardId[card.id]?.unfinishedTitle == nil {
            titleInput = storeTitle
        }
        if descriptionInput != card.cardDescription {
            descriptionInput = card.cardDescription
        }
        if terminalDirectoryInput != card.terminalDirectory {
            terminalDirectoryInput = card.terminalDirectory
        }
        if terminalCommandInput != card.terminalCommand {
            terminalCommandInput = card.terminalCommand
        }
        if browserURLInput != card.browserURL {
            browserURLInput = card.browserURL
        }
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
            switch p.kind {
            case .systemPreset:
                store.showToast("Workspace Actions don't take {{placeholders}}.")
                return
            case .appleShortcut:
                p.shortcutInputSegments.append(.text(token))
                store.updateCardTypePayload(cardId: card.id, typePayload: .launcher(p))
                store.editorReloadVersion &+= 1
            case .url, .openTarget:
                p.target += token
                store.updateCardTypePayload(cardId: card.id, typePayload: .launcher(p))
            }
        case .aiTask:
            var p = card.typePayload.aiTaskPayload ?? AITaskPayload()
            p.promptSegments.append(.text(token))
            store.updateCardTypePayload(cardId: card.id, typePayload: .aiTask(p))
            store.editorReloadVersion &+= 1
        default:
            break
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
