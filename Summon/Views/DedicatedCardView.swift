import SwiftUI
import AppKit

/// Freeform movable, 8-edge Shift-snappable dedicated canvas card supporting Snippet, Terminal, Browser,
/// Scratchpad, Checklist, File Board, Launcher, Macro, AI Task, and AI Chat card types.
struct DedicatedCardView: View {
    let card: Card
    let displayFrame: CGRect
    var zoneDragOffset: CGSize = .zero
    var isJustCopied: Bool = false
    var isFocusedSurface: Bool = false
    let store: CanvasStore
    let onHoverCardChanged: (UUID, Bool) -> Void
    let onFocusCardChanged: (UUID, Bool) -> Void

    @State private var isHovering = false
    @State private var isHoveringActionBody = false
    @State private var isHoveringFocusBar = false
    @State private var isEditingTitle = false
    @State private var dragState = LivePositionDragState()
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?
    @State private var shiftMonitor: Any? = nil

    @FocusState private var isCardFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var activeSize: CGSize {
        liveFrame?.size ?? displayFrame.size
    }

    private var resolvedCardColors: (backgroundHex: String, foregroundHex: String) {
        card.resolvedColors(for: theme)
    }
    private var fgColor: Color { ColorPalette.color(fromHex: resolvedCardColors.foregroundHex) }
    private var bgColor: Color { ColorPalette.color(fromHex: resolvedCardColors.backgroundHex) }

    private var allowsBlankTitle: Bool {
        card.cardType == .scratchpad || card.cardType == .checklist || card.cardType == .fileBoard
    }

    var body: some View {
        let size = activeSize
        let isDragging = dragState.isDragging
        let cornerRadius = min(theme.traits.cardCornerRadius, min(size.width, size.height) * 0.28)
        let isCompact = size.width < 118 || size.height < 78
        let showEditControl = (isHovering || isCardFocused) && !isDragging && !isResizing && !isEditingTitle
        let isRunning = store.isCardRunning(card)
        let terminalState = card.cardType == .terminal ? store.terminalViewState(for: card) : .hidden
        let showMiniTerm = card.cardType == .terminal && terminalState == .mini && size.height >= 100 && size.width >= 150
        let showInlineScratchpad = card.cardType == .scratchpad && size.width >= 160 && size.height >= 100
        let showInlineChecklist = card.cardType == .checklist && size.width >= 170 && size.height >= 110
        let showInlineFileBoard = card.cardType == .fileBoard && size.width >= 170 && size.height >= 110
        let isActionableHeaderCard = !showMiniTerm && !showInlineScratchpad && !showInlineChecklist && !showInlineFileBoard
        // Only show hover action pill when hovering the interior body (below top focus bar & inside 7 pt resize rim)
        // so moving the cursor across edges toward the top handlebar or editing the title inline never flashes the overlay.
        let showHoverActionOverlay = isActionableHeaderCard && isHoveringActionBody && !isHoveringFocusBar && !isEditingTitle && !isDragging && !isResizing && !isJustCopied
        let isFocused = isCardFocused || isFocusedSurface
        let topFocusBarHeight: CGFloat = isCompact ? 18 : 24
        let currentBaseFrame = CGRect(origin: liveFrame?.origin ?? displayFrame.origin, size: size)

        PositionOffsetShell(
            baseOrigin: displayFrame.origin,
            extraOffset: zoneDragOffset,
            dragState: dragState,
            liveResizeOrigin: liveFrame?.origin
        ) {
            ZStack(alignment: .topLeading) {
                // 1. Tactile card surface + interactive body (Mini-Terminal / Scratchpad / Checklist / File Board / Header-Only)
                Group {
                    if showMiniTerm {
                        miniTerminalCardBody(
                            size: size,
                            displayFrame: currentBaseFrame,
                            isCompact: isCompact,
                            isRunning: isRunning,
                            isFocused: isFocused
                        )
                    } else if showInlineScratchpad || showInlineChecklist || showInlineFileBoard {
                        let hasTitle = !card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        VStack(alignment: .leading, spacing: 0) {
                            // Top Lumen header drag bar (clears top-left `[Icon] TYPE` badge & top-right Pin/Edit controls)
                            cardDragHitOverlay(activateOnClick: false)
                                .frame(height: isCompact ? 24 : 28)
                                .contentShape(Rectangle())
                                .onHover { isHoveringFocusBar = $0 }

                            // Crisp left-aligned inline-editable title in theme's display font
                            // (hides cleanly when blank & unhovered so blank-title notes stay clutter-free)
                            if hasTitle || isHoveringFocusBar || isEditingTitle {
                                InlineEditableCardTitleView(
                                    title: card.title,
                                    placeholder: "Add title…",
                                    foregroundColor: fgColor,
                                    font: LumenFontRegistry.displayFont(size: 14, traits: theme.traits),
                                    alignment: .leading,
                                    lineLimit: 1,
                                    maxFieldWidth: max(80, size.width - 28),
                                    isParentHeaderHovered: isHoveringFocusBar,
                                    showEmptyHintOnHover: true,
                                    allowEmptyCommit: allowsBlankTitle,
                                    opacityWhenIdle: isFocused ? 1.0 : 0.92,
                                    isEditing: $isEditingTitle,
                                    onCommit: { store.updateCardTitle(cardId: card.id, rawInput: $0) }
                                )
                                .padding(.horizontal, LumenTokens.spaceCard)
                                .padding(.bottom, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onHover { isHoveringFocusBar = $0 }
                            }

                            Divider().overlay(fgColor.opacity(0.10))

                            if showInlineScratchpad {
                                ScratchpadCardBodyView(card: card, store: store, foregroundColor: fgColor, showPermanentToolbar: false)
                            } else if showInlineChecklist {
                                ChecklistCardBodyView(card: card, store: store, foregroundColor: fgColor)
                            } else {
                                FileBoardCardBodyView(card: card, store: store, foregroundColor: fgColor)
                            }
                        }
                    } else {
                        ZStack(alignment: .top) {
                            if isEditingTitle {
                                VStack {
                                    Spacer()
                                    InlineEditableCardTitleView(
                                        title: card.title,
                                        placeholder: "Card title…",
                                        foregroundColor: fgColor,
                                        font: LumenFontRegistry.displayFont(size: isCompact ? 13 : 15, traits: theme.traits),
                                        alignment: .center,
                                        lineLimit: 1,
                                        maxFieldWidth: max(80, size.width - 32),
                                        isParentHeaderHovered: true,
                                        showEmptyHintOnHover: false,
                                        allowEmptyCommit: allowsBlankTitle,
                                        isEditing: $isEditingTitle,
                                        onCommit: { store.updateCardTitle(cardId: card.id, rawInput: $0) }
                                    )
                                    Spacer()
                                }
                                .frame(width: size.width, height: size.height)
                            } else {
                                CardHeaderOnlyContentView(
                                    card: card,
                                    size: size,
                                    fgColor: fgColor,
                                    isCompact: isCompact,
                                    store: store
                                )
                                .allowsHitTesting(false)

                                // Clickable/draggable body below the top focus bar with interior-only hover tracking
                                // (insets 7 pt from left/right/bottom resize edges so edge hover never flashes the overlay!)
                                cardDragHitOverlay(
                                    activateOnClick: true,
                                    hoverEdgeInset: 7,
                                    onHoverInteriorChanged: { inside in
                                        isHoveringActionBody = inside
                                    }
                                )
                                .padding(.top, topFocusBarHeight)

                                if showHoverActionOverlay {
                                    let meta = hoverActionMeta(isRunning: isRunning)
                                    CardHoverActionVeil(
                                        symbol: meta.symbol,
                                        label: meta.label,
                                        foregroundColor: fgColor,
                                        backgroundColor: bgColor,
                                        cornerRadius: cornerRadius,
                                        isCompact: isCompact
                                    )
                                }
                            }
                        }
                        // Full-width top focus/drag bar: clicking focuses/selects WITHOUT activating/copying; dragging moves card.
                        // Hovering reveals a quick inline rename pen right in the top bar for instant 1-click title editing.
                        .overlay(alignment: .top) {
                            if !isEditingTitle {
                                ZStack {
                                    cardDragHitOverlay(activateOnClick: false)

                                    if isHoveringFocusBar && !isDragging && !isResizing && !isCompact {
                                        Button {
                                            isHoveringActionBody = false
                                            isEditingTitle = true
                                        } label: {
                                            HStack(spacing: 3) {
                                                Image(systemName: "pencil")
                                                    .font(.system(size: 8.5, weight: .semibold))
                                                Text("Rename")
                                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                            }
                                            .foregroundStyle(fgColor.opacity(0.84))
                                            .padding(.horizontal, 6.5)
                                            .padding(.vertical, 2)
                                            .background(
                                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                                    .fill(fgColor.opacity(0.08))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                                    .strokeBorder(fgColor.opacity(0.14), lineWidth: 0.8)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .highPriorityGesture(TapGesture().onEnded {
                                            isHoveringActionBody = false
                                            isEditingTitle = true
                                        })
                                        .summonTooltip("Rename title inline")
                                    }
                                }
                                .frame(width: size.width, height: topFocusBarHeight)
                                .onHover { hovering in
                                    isHoveringFocusBar = hovering
                                    if hovering {
                                        isHoveringActionBody = false
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .themedCardSurface(
                    backgroundHex: resolvedCardColors.backgroundHex,
                    cornerRadius: cornerRadius,
                    isHovered: isHovering,
                    isDragging: isDragging,
                    isFocused: isFocused,
                    isJustCopied: isJustCopied
                )

                // 1.5 Hover-revealed subtle short fading 1px gray top focus-bar hairline
                //     ONLY on header-only cards (never on Mini-Terminal, Scratchpad, Checklist, or File Board;
                //     automatically reappears on Terminal cards when the mini-terminal is hidden/closed).
                if isActionableHeaderCard && isHovering && !isDragging && !isResizing && !isEditingTitle {
                    CardTopFocusHairline(
                        cardWidth: size.width,
                        topFocusBarHeight: topFocusBarHeight,
                        isHoveringFocusBar: isHoveringFocusBar
                    )
                }

                // 2. Native macOS 8-edge & corner invisible resize perimeter (disabled while dragging for 120 Hz smoothness)
                if !isDragging {
                    EdgeResizeOverlay(
                        onResizeChanged: { edge, delta in
                            if !isResizing {
                                isResizing = true
                                resizeStartFrame = currentBaseFrame
                                activeResizeEdge = edge
                                store.activeDescriptionCardId = nil
                                store.bringCardToFront(cardId: card.id)
                                installShiftMonitorIfNeeded()
                            }
                            lastResizeDelta = delta
                            applyResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                        },
                        onResizeEnded: { _ in
                            removeShiftMonitor()
                            if let finalFrame = liveFrame {
                                store.commitCardFrame(cardId: card.id, frame: finalFrame)
                            }
                            isResizing = false
                            resizeStartFrame = nil
                            activeResizeEdge = nil
                            liveFrame = nil
                            store.activeSnapPoint = nil
                            if !NSEvent.modifierFlags.contains(.shift) {
                                store.isShiftSnappingActive = false
                            }
                        }
                    )
                }

                // 3. Top-left Lumen Card Type header (`[Icon] UPPERCASE TYPE`) + AI platform logo & status tags
                let runtimeBadge = store.runtimeBadgeState(for: card)
                let showLumenTypeHeader = !isCompact && size.width >= 158
                let effectiveIconColor = cardEffectiveIconAccent(for: card, theme: theme, foregroundColor: fgColor)
                HStack(spacing: 5) {
                    CardTypeCornerBadgeView(
                        cardType: card.cardType,
                        foregroundColor: fgColor,
                        isRunning: isRunning,
                        runningGlowHex: runtimeBadge == .needsInput ? "#F59E0B" : store.activeThemeSettings.runningGlowColorHex,
                        isFocused: isFocused,
                        compact: isCompact,
                        showTypeLabel: showLumenTypeHeader,
                        iconAccentColor: effectiveIconColor,
                        isAnimationActive: isRunning && store.isOverlayVisible
                    )
                    if let aiProviderId = cardAIProviderId {
                        PlatformBrandLogoView(providerId: aiProviderId, size: isCompact ? 14 : 15)
                            .opacity(isFocused ? 1.0 : 0.78)
                    }
                    if runtimeBadge == .needsInput && !isCompact {
                        SummonTagPill(text: "Needs input", tintColor: .orange)
                    } else if runtimeBadge == .finishedUnread && !isCompact {
                        SummonTagPill(text: "Ready", icon: "checkmark", tintColor: effectiveIconColor)
                    } else if card.cardType == .scratchpad && card.typePayload.scratchpadPayload?.isLocked == true && !isCompact {
                        SummonTagPill(text: "Locked")
                    }
                }
                .padding(.top, isCompact ? 5 : 8)
                .padding(.leading, isCompact ? 5 : LumenTokens.spaceCard)

                // 4. Top-right controls: Mini-Terminal actions (Pop-Out / Hide / Stop), Browser (↗), Pin & Edit buttons
                HStack(spacing: 5) {
                    Spacer()
                    if showMiniTerm && !isDragging && !isResizing {
                        miniTerminalHeaderButton(
                            symbol: "arrow.up.left.and.arrow.down.right",
                            tooltip: "Pop out terminal",
                            subtitle: "Open in a movable floating window",
                            isCompact: isCompact
                        ) {
                            store.popOutTerminal(cardId: card.id)
                        }
                        miniTerminalHeaderButton(
                            symbol: "minus",
                            tooltip: "Hide terminal view",
                            subtitle: "Keeps the process running in the background",
                            isCompact: isCompact
                        ) {
                            store.hideTerminalView(cardId: card.id)
                        }
                        miniTerminalHeaderButton(
                            symbol: "xmark",
                            tooltip: "Close & stop terminal",
                            subtitle: "Stops the shell process to save memory",
                            isCompact: isCompact,
                            isDestructive: true
                        ) {
                            store.closeAndStopTerminal(cardId: card.id)
                        }
                    }
                    if card.cardType == .browser && !isDragging && !isResizing {
                        openInSystemBrowserButton(isCompact: isCompact)
                    }
                    if showEditControl {
                        pinButton(isCompact: isCompact)
                        editButton(isCompact: isCompact)
                    }
                }
                .padding(isCompact ? 5 : 8)

                // 5. Copied/Pasting confirmation badge
                if isJustCopied {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Copied")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(theme.accentText)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(theme.accent))
                    .shadow(color: Color.black.opacity(0.24), radius: 8, y: 2)
                    .frame(width: size.width, height: size.height, alignment: .center)
                    .allowsHitTesting(false)
                }
            }
            // Strictly bound size, focus, and hover BEFORE offsetting so hit-testing & focus NEVER leak onto the canvas!
            .frame(width: size.width, height: size.height)
            .trackOverlayFocusSurface(.card(card.id), layerPriority: 10, subOrder: card.zIndex)
            .onHover { hovering in
                isHovering = hovering
                if !hovering {
                    isHoveringFocusBar = false
                    isHoveringActionBody = false
                }
                if !dragState.isDragging && !isResizing {
                    onHoverCardChanged(card.id, hovering)
                }
            }
            .contextMenu {
                Button {
                    store.openEditor(for: card.id, pushCurrentToBackStack: false)
                } label: {
                    Label("Edit Card…", systemImage: "pencil")
                }

                Button {
                    store.onTogglePinCard?(card.id)
                } label: {
                    Label(
                        store.pinnedCardIds.contains(card.id) ? "Unpin from Desktop" : "Pin to Desktop",
                        systemImage: store.pinnedCardIds.contains(card.id) ? "pin.slash" : "pin"
                    )
                }

                if card.cardType == .terminal {
                    Divider()
                    if terminalState == .mini {
                        Button {
                            store.popOutTerminal(cardId: card.id)
                        } label: {
                            Label("Pop Out Terminal", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        Button {
                            store.hideTerminalView(cardId: card.id)
                        } label: {
                            Label("Hide Terminal View", systemImage: "minus")
                        }
                    }
                    if isRunning || terminalState != .hidden {
                        Button {
                            store.closeAndStopTerminal(cardId: card.id)
                        } label: {
                            Label("Close & Stop Terminal", systemImage: "stop.circle")
                        }
                    }
                }

                Divider()

                Button(role: .destructive) {
                    store.requestDeleteCard(cardId: card.id)
                } label: {
                    Label("Delete Card", systemImage: "trash")
                }
            }
            .focusable(true)
            .focusEffectDisabled()
            .focused($isCardFocused)
            .onChange(of: isCardFocused) { _, focused in
                onFocusCardChanged(card.id, focused)
            }
            .onChange(of: store.currentInvocationToken) { _, _ in
                isHovering = false
                isHoveringActionBody = false
                isHoveringFocusBar = false
                isEditingTitle = false
                isCardFocused = false
            }
            .onDisappear {
                removeShiftMonitor()
            }
            .onKeyPress(.return) {
                if shouldIgnoreCardActivationKey(inlineBodyActive: showInlineScratchpad || showInlineChecklist || showInlineFileBoard) {
                    return .ignored
                }
                store.activateCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                return .handled
            }
            .onKeyPress(.space) {
                if shouldIgnoreCardActivationKey(inlineBodyActive: showInlineScratchpad || showInlineChecklist || showInlineFileBoard) {
                    return .ignored
                }
                store.activateCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                return .handled
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(accessibleCardLabel)
            .accessibilityHint(accessibleHint)
            .accessibilityAction(named: CardBehaviorRegistry.primaryActionAccessibilityLabel(for: card.cardType)) {
                store.activateCard(cardId: card.id)
            }
            .accessibilityAction(named: "Edit card") {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            }
            .accessibilityAction(named: "Hide dedicated card") {
                store.setDedicatedVisibility(cardId: card.id, isVisible: false)
            }
        }
    }

    // MARK: - Top-Right Action Controls & Hover Action Overlay

    private var cardAIProviderId: String? {
        switch card.cardType {
        case .aiTask:
            return card.typePayload.aiTaskPayload?.providerId ?? "agent:claude-code"
        case .aiChat:
            return card.typePayload.aiChatPayload?.providerId ?? "agent:claude-code"
        default:
            return nil
        }
    }

    private func hoverActionMeta(isRunning: Bool) -> (symbol: String, label: String) {
        switch card.cardType {
        case .snippet:
            return ("doc.on.doc.fill", store.settings.autoPasteEnabled ? "Copy & Paste" : "Copy")
        case .browser:
            return ("safari.fill", "Open")
        case .terminal:
            return (isRunning ? "terminal.fill" : "play.fill", isRunning ? "Open" : "Run")
        case .aiTask:
            return ("play.fill", "Run")
        case .aiChat:
            return ("bubble.left.and.text.bubble.right.fill", "Chat")
        case .launcher:
            return ("play.fill", "Launch")
        case .macro:
            return ("play.fill", "Run")
        case .scratchpad, .checklist, .fileBoard:
            return ("arrow.up.left.and.arrow.down.right", "Open")
        }
    }

    @ViewBuilder
    private func miniTerminalHeaderButton(
        symbol: String,
        tooltip: String,
        subtitle: String,
        isCompact: Bool,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let size: CGFloat = isCompact ? 20 : 22
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: isCompact ? 9 : 10, weight: .semibold))
                .foregroundStyle(isDestructive ? Color.red.opacity(0.92) : fgColor.opacity(0.86))
                .frame(width: size, height: size)
                .background(shape.fill(bgColor.opacity(0.94)))
                .overlay(shape.strokeBorder((isDestructive ? Color.red : fgColor).opacity(0.20), lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded(action))
        .summonTooltip(tooltip, subtitle: subtitle)
        .accessibilityLabel(tooltip)
    }

    @ViewBuilder
    private func openInSystemBrowserButton(isCompact: Bool) -> some View {
        let size: CGFloat = isCompact ? 20 : 23
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
        Button {
            store.browserManager.openInSystemBrowser(card: card)
        } label: {
            Image(systemName: "arrow.up.right")
                .font(.system(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.84))
                .frame(width: size, height: size)
                .background(shape.fill(bgColor.opacity(0.94)))
                .overlay(shape.strokeBorder(fgColor.opacity(0.18), lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded {
            store.browserManager.openInSystemBrowser(card: card)
        })
        .summonTooltip("Open in default system browser")
        .accessibilityLabel("Open \(card.title) in default system browser")
    }

    @ViewBuilder
    private func pinButton(isCompact: Bool) -> some View {
        let size: CGFloat = isCompact ? 20 : 23
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
        let trimmedTitle = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let labelTitle = trimmedTitle.isEmpty ? card.cardType.displayName : "“\(trimmedTitle)”"
        let accessibleName = trimmedTitle.isEmpty ? card.cardType.displayName : trimmedTitle
        Button {
            store.onTogglePinCard?(card.id)
        } label: {
            Image(systemName: "pin")
                .font(.system(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.88))
                .frame(width: size, height: size)
                .background(shape.fill(bgColor.opacity(0.94)))
                .overlay(shape.strokeBorder(fgColor.opacity(0.18), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded {
            store.onTogglePinCard?(card.id)
        })
        .summonTooltip("Pin \(labelTitle) to desktop", subtitle: "Keeps this card floating above other apps")
        .accessibilityLabel("Pin \(accessibleName)")
    }

    @ViewBuilder
    private func editButton(isCompact: Bool) -> some View {
        let size: CGFloat = isCompact ? 20 : 23
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
        let trimmedTitle = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let labelTitle = trimmedTitle.isEmpty ? card.cardType.displayName : "“\(trimmedTitle)”"
        let accessibleName = trimmedTitle.isEmpty ? card.cardType.displayName : trimmedTitle
        Button {
            store.openEditor(for: card.id, pushCurrentToBackStack: false)
        } label: {
            Image(systemName: "pencil")
                .font(.system(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.88))
                .frame(width: size, height: size)
                .background(shape.fill(bgColor.opacity(0.94)))
                .overlay(shape.strokeBorder(fgColor.opacity(0.18), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded {
            store.openEditor(for: card.id, pushCurrentToBackStack: false)
        })
        .summonTooltip("Edit \(labelTitle)")
        .accessibilityLabel("Edit \(accessibleName)")
    }

    // MARK: - Live Interactive Mini Terminal Card Layout

    @ViewBuilder
    private func miniTerminalCardBody(
        size: CGSize,
        displayFrame: CGRect,
        isCompact: Bool,
        isRunning: Bool,
        isFocused: Bool
    ) -> some View {
        let effectiveDir = store.effectiveTerminalConfig(for: card).effectiveDirectory
        let session = store.terminalManager.getOrCreateSession(for: card, workingDirectoryOverride: effectiveDir)
        let glowColor = ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex)

        VStack(alignment: .leading, spacing: 6) {
            // Draggable top bar clearing top-left type badge & top-right mini-terminal buttons
            cardDragHitOverlay(activateOnClick: false)
                .frame(height: isCompact ? 20 : 24)
                .contentShape(Rectangle())
                .onHover { isHoveringFocusBar = $0 }

            HStack(spacing: 6) {
                InlineEditableCardTitleView(
                    title: card.title,
                    placeholder: card.cardType.defaultTitle,
                    foregroundColor: fgColor,
                    font: LumenFontRegistry.displayFont(size: 13.5, traits: theme.traits),
                    alignment: .leading,
                    lineLimit: 1,
                    maxFieldWidth: max(70, size.width - 64),
                    isParentHeaderHovered: isHoveringFocusBar,
                    showEmptyHintOnHover: false,
                    allowEmptyCommit: false,
                    opacityWhenIdle: isFocused ? 1.0 : 0.88,
                    isEditing: $isEditingTitle,
                    onCommit: { store.updateCardTitle(cardId: card.id, rawInput: $0) }
                )

                Spacer(minLength: 4)

                if isRunning, let proc = session.runningProcessName {
                    Text(proc)
                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                        .foregroundStyle(glowColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(glowColor.opacity(0.16)))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onHover { isHoveringFocusBar = $0 }

            // Real interactive SwiftTerm PTY directly inside the card (exclusive: never simultaneously in Pop-Out or Editor)
            if session.sandboxBlockedMessage != nil {
                MiniTerminalPreviewView(
                    session: session,
                    commandHint: card.terminalCommand,
                    isRunning: isRunning,
                    runningGlowHex: store.activeThemeSettings.runningGlowColorHex,
                    hostedInEditor: false
                )
            } else {
                EmbeddedTerminalView(
                    session: session,
                    workingDirectory: effectiveDir,
                    isDark: true,
                    insetX: 8,
                    insetY: 6,
                    cornerRadius: 8
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isRunning ? glowColor.opacity(0.60) : Color.white.opacity(0.14),
                            lineWidth: isRunning ? 1.15 : 0.75
                        )
                        .allowsHitTesting(false)
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Shift-Snap Resize & Drag/Click Gestures

    private func shouldIgnoreCardActivationKey(inlineBodyActive: Bool) -> Bool {
        if TerminalSession.isAnyTerminalFocused || inlineBodyActive {
            return true
        }
        if let responder = NSApp.keyWindow?.firstResponder {
            if responder is NSTextView || responder is NSTextField {
                return true
            }
        }
        return false
    }

    private func installShiftMonitorIfNeeded() {
        guard shiftMonitor == nil else { return }
        shiftMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            let shiftHeld = event.modifierFlags.contains(.shift)
            Task { @MainActor in
                if dragState.isDragging, let raw = rawDragOrigin {
                    if store.isShiftSnappingActive != shiftHeld {
                        store.isShiftSnappingActive = shiftHeld
                    }
                    let clamped = GeometryAdapter.clampedSnappedOrigin(
                        raw,
                        size: displayFrame.size,
                        usableSize: store.usableCanvasSize,
                        snapToGrid: shiftHeld
                    )
                    dragState.liveOrigin = clamped
                    let nextSnap: CGPoint? = shiftHeld ? clamped : nil
                    if store.activeSnapPoint != nextSnap {
                        store.activeSnapPoint = nextSnap
                    }
                } else if isResizing, let edge = activeResizeEdge {
                    applyResize(edge: edge, delta: lastResizeDelta, shiftHeld: shiftHeld)
                }
            }
            return event
        }
    }

    private func removeShiftMonitor() {
        if let monitor = shiftMonitor {
            NSEvent.removeMonitor(monitor)
            shiftMonitor = nil
        }
    }

    private func applyResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        if store.isShiftSnappingActive != shiftHeld {
            store.isShiftSnappingActive = shiftHeld
        }
        let resized = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: Card.minimumSize,
            usableSize: store.usableCanvasSize,
            snapToGrid: shiftHeld
        )
        liveFrame = resized
        let nextSnap: CGPoint? = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
        if store.activeSnapPoint != nextSnap {
            store.activeSnapPoint = nextSnap
        }
    }

    @ViewBuilder
    private func cardDragHitOverlay(
        activateOnClick: Bool,
        hoverEdgeInset: CGFloat = 0,
        onHoverInteriorChanged: ((Bool) -> Void)? = nil
    ) -> some View {
        NativeCardDragHitView(
            activateOnClick: activateOnClick,
            hoverEdgeInset: hoverEdgeInset,
            onHoverInteriorChanged: onHoverInteriorChanged,
            onDragStarted: {
                dragState.isDragging = true
                dragStartOrigin = displayFrame.origin
                store.activeDescriptionCardId = nil
                store.bringCardToFront(cardId: card.id)
                installShiftMonitorIfNeeded()
            },
            onDragChanged: { delta in
                guard let start = dragStartOrigin else { return }
                let rawOrigin = CGPoint(x: start.x + delta.width, y: start.y + delta.height)
                rawDragOrigin = rawOrigin
                let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                if store.isShiftSnappingActive != shiftHeld {
                    store.isShiftSnappingActive = shiftHeld
                }
                let clamped = GeometryAdapter.clampedSnappedOrigin(
                    rawOrigin,
                    size: displayFrame.size,
                    usableSize: store.usableCanvasSize,
                    snapToGrid: shiftHeld
                )
                dragState.liveOrigin = clamped
                let nextSnap: CGPoint? = shiftHeld ? clamped : nil
                if store.activeSnapPoint != nextSnap {
                    store.activeSnapPoint = nextSnap
                }
            },
            onDragEnded: { _ in
                removeShiftMonitor()
                if let finalOrigin = dragState.liveOrigin {
                    let finalFrame = CGRect(origin: finalOrigin, size: displayFrame.size)
                    store.commitCardFrame(cardId: card.id, frame: finalFrame)
                }
                dragState.isDragging = false
                dragState.liveOrigin = nil
                dragStartOrigin = nil
                rawDragOrigin = nil
                store.activeSnapPoint = nil
                if !NSEvent.modifierFlags.contains(.shift) {
                    store.isShiftSnappingActive = false
                }
            },
            onClick: {
                if activateOnClick {
                    store.activateCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                } else {
                    store.bringCardToFront(cardId: card.id)
                    _ = store.focusSurface(.card(card.id))
                }
            }
        )
    }

    private var accessibleCardLabel: String {
        if card.hasDescription {
            return "\(card.title) (\(card.cardType.displayName)). \(card.cardDescription)"
        }
        return "\(card.title) (\(card.cardType.displayName))"
    }

    private var accessibleHint: String {
        switch card.cardType {
        case .snippet: return "Click or press Return to copy full resolved text"
        case .terminal: return "Click or press Return to run configured terminal command"
        case .browser: return "Click or press Return to expand web browser"
        case .checklist: return "Click to interact with checklist items or copy checked clauses"
        case .scratchpad: return "Click to edit scratchpad notes or copy Markdown"
        case .fileBoard: return "Click to open file board or drag staged files"
        case .launcher: return "Click to launch app, URL, folder, or shortcut"
        case .macro: return "Click to run macro sequence"
        case .aiTask: return "Click to run AI task or inspect last output"
        case .aiChat: return "Click to open AI quick chat session"
        }
    }
}

/// Floating hover description popover placed cleanly below (or above near bottom screen edge) a hovered card.
/// Non-interactive for compact descriptions so it NEVER steals hover or blocks the card's Edit button!
struct FloatingCardDescriptionView: View {
    let card: Card
    let cardFrame: CGRect
    let store: CanvasStore
    let onHoverPopoverChanged: (Bool) -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let scale = store.settings.readingTextScale
        let showTitleHeader = !card.showTitleOnCard && card.labelMode != .text
        let hasDesc = card.hasDescription
        let isLongScrollable = card.cardDescription.count > 220

        let preferredWidth = min(max(cardFrame.width, 200), 320)
        let approxLines = hasDesc
            ? max(1, Int(ceil(Double(card.cardDescription.count) / 36.0)) + card.cardDescription.filter(\.isNewline).count)
            : 0
        let headerH: CGFloat = showTitleHeader ? 20 * CGFloat(scale.multiplier) : 0
        let descH: CGFloat = hasDesc ? CGFloat(approxLines) * 18 * CGFloat(scale.multiplier) : 0
        let preferredHeight = min(180, max(38, headerH + descH + (showTitleHeader && hasDesc ? 26 : 20)))

        let popoverRect = GeometryAdapter.floatingDescriptionFrame(
            cardFrame: cardFrame,
            preferredSize: CGSize(width: preferredWidth, height: preferredHeight),
            usableSize: store.usableCanvasSize,
            gap: 10
        )

        let corner: CGFloat = 7
        let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#20242D") : LumenTokens.tipBgLight
        let tipBorder = theme.isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.08)

        VStack(alignment: .leading, spacing: 3) {
            if showTitleHeader {
                Text(card.title)
                    .font(LumenFontRegistry.uiFont(size: 12 * scale.multiplier, weight: .semibold))
                    .foregroundStyle(LumenTokens.tipInkLight)
                    .lineLimit(1)
            }
            if hasDesc {
                if isLongScrollable {
                    ScrollView {
                        descriptionText(scale: scale)
                    }
                } else {
                    descriptionText(scale: scale)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(width: popoverRect.width, height: popoverRect.height, alignment: .topLeading)
        // Lumen dark hover caption callout (`--tip-bg: #0E0F12`, `--tip-ink: #FFFFFF`, `7 px` radius)
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(tipBg)
                .shadow(color: Color.black.opacity(theme.isDark ? 0.44 : 0.24), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(tipBorder, lineWidth: 1)
                .allowsHitTesting(false)
        )
        .allowsHitTesting(isLongScrollable)
        .onHover { hovering in
            if isLongScrollable {
                onHoverPopoverChanged(hovering)
            }
        }
        .offset(x: popoverRect.minX, y: popoverRect.minY)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Description for \(card.title): \(card.cardDescription)")
    }

    @ViewBuilder
    private func descriptionText(scale: ReadingTextScale) -> some View {
        Text(card.cardDescription)
            .font(LumenFontRegistry.uiFont(size: 12 * scale.multiplier, weight: .regular))
            .foregroundStyle(LumenTokens.tipInkLight.opacity(0.92))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
