import SwiftUI
import AppKit

/// Isolated GPU-only drag coordinate box so 120 Hz pointer movement ONLY updates the outer `.offset(x:y:)`
/// without re-evaluating `DedicatedCardView.body` or calling `updateNSView` on child AppKit views!
@MainActor
@Observable
private final class CardLiveDragState {
    var liveOrigin: CGPoint? = nil
    var isDragging: Bool = false
}

private struct CardPositionOffsetShell<Content: View>: View {
    let baseOrigin: CGPoint
    let zoneDragOffset: CGSize
    let dragState: CardLiveDragState
    let liveResizeOrigin: CGPoint?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let base = liveResizeOrigin ?? dragState.liveOrigin ?? baseOrigin
        content()
            .offset(x: base.x + zoneDragOffset.width, y: base.y + zoneDragOffset.height)
    }
}

/// Freeform movable, 8-edge Shift-snappable dedicated canvas card supporting Snippet, Terminal, and Browser card types.
/// Displays a clean header (Title + optional Icon/Image, with hero-scaled Icon/Image when title is hidden),
/// top-left Card Type badge (with pulsating running glow for active Terminal / Browser cards),
/// optional live mini terminal window on Terminal cards, and Open-in-Browser (↗) on Browser cards.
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
    @State private var dragState = CardLiveDragState()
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

    var body: some View {
        let size = activeSize
        let isDragging = dragState.isDragging
        let cornerRadius = min(theme.traits.cardCornerRadius, min(size.width, size.height) * 0.28)
        let isCompact = size.width < 118 || size.height < 78
        let showEditControl = (isHovering || isCardFocused) && !isDragging && !isResizing
        let isRunning = store.isCardRunning(card)
        let terminalState = card.cardType == .terminal ? store.terminalViewState(for: card) : .hidden
        let showMiniTerm = card.cardType == .terminal && terminalState == .mini && size.height >= 100 && size.width >= 150
        let showInlineScratchpad = card.cardType == .scratchpad && size.width >= 160 && size.height >= 100
        let showInlineChecklist = card.cardType == .checklist && size.width >= 170 && size.height >= 110
        let showInlineFileBoard = card.cardType == .fileBoard && size.width >= 170 && size.height >= 110
        let isActionableHeaderCard = !showMiniTerm && !showInlineScratchpad && !showInlineChecklist && !showInlineFileBoard
        // Only show hover action pill when hovering the interior body (below top focus bar & inside 6 pt resize rim)
        // so moving the cursor across edges toward the top handlebar never flashes the overlay.
        let showHoverActionOverlay = isActionableHeaderCard && isHoveringActionBody && !isHoveringFocusBar && !isDragging && !isResizing && !isJustCopied
        let isFocused = isCardFocused || isFocusedSurface
        let topFocusBarHeight: CGFloat = isCompact ? 18 : 24
        let currentBaseFrame = CGRect(origin: liveFrame?.origin ?? displayFrame.origin, size: size)

        CardPositionOffsetShell(
            baseOrigin: displayFrame.origin,
            zoneDragOffset: zoneDragOffset,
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
                            isRunning: isRunning
                        )
                    } else if showInlineScratchpad || showInlineChecklist || showInlineFileBoard {
                        VStack(spacing: 0) {
                            // Centered title header with generous clearance so top-left icon & top-right buttons never overlap.
                            // Empty-title Scratchpad stays cleanly uncluttered.
                            ZStack {
                                cardDragHitOverlay(activateOnClick: false)

                                let trimmedTitle = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !(showInlineScratchpad && trimmedTitle.isEmpty) {
                                    Text(trimmedTitle)
                                        .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                                        .foregroundStyle(fgColor)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .padding(.horizontal, 42)
                                        .allowsHitTesting(false)
                                }
                            }
                            .frame(height: isCompact ? 30 : 34)
                            .contentShape(Rectangle())
                            .onHover { isHoveringFocusBar = $0 }

                            Divider().opacity(0.22)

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
                            cardHeaderSurface(size: size, isCompact: isCompact)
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
                                cardHoverActionOverlay(
                                    isCompact: isCompact,
                                    isRunning: isRunning,
                                    cornerRadius: cornerRadius
                                )
                            }
                        }
                        // Full-width top focus/drag bar: clicking focuses/selects WITHOUT activating/copying; dragging moves card.
                        .overlay(alignment: .top) {
                            cardDragHitOverlay(activateOnClick: false)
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
                if isActionableHeaderCard && isHovering && !isDragging && !isResizing {
                    let lineWidth = min(54, max(28, size.width * 0.28))
                    let peakOpacity = isHoveringFocusBar ? 0.36 : 0.22
                    let midOpacity = isHoveringFocusBar ? 0.16 : 0.09
                    Rectangle()
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: Color.gray.opacity(midOpacity), location: 0.28),
                                    .init(color: Color.gray.opacity(peakOpacity), location: 0.50),
                                    .init(color: Color.gray.opacity(midOpacity), location: 0.72),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: lineWidth, height: 1)
                        .frame(width: size.width, alignment: .center)
                        .offset(y: topFocusBarHeight)
                        .allowsHitTesting(false)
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

                // 3. Top-left Card Type corner badge + AI platform logo (brighter when focused, subtly faded when unfocused)
                let runtimeBadge = store.runtimeBadgeState(for: card)
                HStack(spacing: 4) {
                    CardTypeCornerBadgeView(
                        cardType: card.cardType,
                        foregroundColor: fgColor,
                        isRunning: isRunning,
                        runningGlowHex: runtimeBadge == .needsInput ? "#F59E0B" : store.settings.runningGlowColorHex,
                        isFocused: isFocused,
                        compact: isCompact
                    )
                    if let aiProviderId = cardAIProviderId {
                        PlatformBrandLogoView(providerId: aiProviderId, size: isCompact ? 15 : 18)
                            .opacity(isFocused ? 1.0 : 0.68)
                    }
                    if runtimeBadge == .needsInput && !isCompact {
                        Text("Needs input")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.orange))
                    } else if runtimeBadge == .finishedUnread && !isCompact {
                        Text("✓ Ready")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(theme.accent))
                    }
                }
                .padding(isCompact ? 5 : 8)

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
    private func cardHoverActionOverlay(isCompact: Bool, isRunning: Bool, cornerRadius: CGFloat) -> some View {
        let meta = hoverActionMeta(isRunning: isRunning)
        ZStack {
            // Subtle translucent veil clipped cleanly to card cornerRadius so corners never show square artifacts!
            bgColor.opacity(0.62)

            HStack(spacing: 6) {
                Image(systemName: meta.symbol)
                    .font(.system(size: isCompact ? 13 : 15, weight: .semibold))
                if !isCompact {
                    Text(meta.label)
                        .font(.system(size: 12, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(fgColor)
            .padding(.horizontal, isCompact ? 9 : 13)
            .padding(.vertical, isCompact ? 6 : 7)
            .background(
                Capsule()
                    .fill(bgColor.opacity(0.92))
                    .shadow(color: Color.black.opacity(0.18), radius: 8, y: 2)
            )
            .overlay(
                Capsule()
                    .strokeBorder(fgColor.opacity(0.28), lineWidth: 1)
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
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
        let size: CGFloat = isCompact ? 20 : 23
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: isCompact ? 9 : 10, weight: .semibold))
                .foregroundStyle(isDestructive ? Color.red.opacity(0.92) : fgColor.opacity(0.90))
                .frame(width: size, height: size)
                .background(Circle().fill(bgColor.opacity(0.88)))
                .overlay(Circle().strokeBorder((isDestructive ? Color.red : fgColor).opacity(0.24), lineWidth: 0.9))
                .shadow(color: Color.black.opacity(0.12), radius: 3, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded(action))
        .summonTooltip(tooltip, subtitle: subtitle)
        .accessibilityLabel(tooltip)
    }

    @ViewBuilder
    private func openInSystemBrowserButton(isCompact: Bool) -> some View {
        let size: CGFloat = isCompact ? 21 : 25
        Button {
            store.browserManager.openInSystemBrowser(card: card)
        } label: {
            Image(systemName: "arrow.up.right")
                .font(.system(size: isCompact ? 9.5 : 11, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.85))
                .frame(width: size, height: size)
                .background(Circle().fill(bgColor.opacity(0.86)))
                .overlay(Circle().strokeBorder(fgColor.opacity(0.20), lineWidth: 0.9))
                .shadow(color: Color.black.opacity(0.10), radius: 3, y: 1)
                .contentShape(Circle())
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
        let size: CGFloat = isCompact ? 21 : 25
        Button {
            store.onTogglePinCard?(card.id)
        } label: {
            Image(systemName: "pin")
                .font(.system(size: isCompact ? 9.5 : 11, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.92))
                .frame(width: size, height: size)
                .background(Circle().fill(bgColor.opacity(0.88)))
                .overlay(Circle().strokeBorder(fgColor.opacity(0.22), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 4, y: 1.5)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded {
            store.onTogglePinCard?(card.id)
        })
        .summonTooltip("Pin “\(card.title)” to desktop", subtitle: "Keeps this card floating above other apps")
        .accessibilityLabel("Pin \(card.title)")
    }

    @ViewBuilder
    private func editButton(isCompact: Bool) -> some View {
        let size: CGFloat = isCompact ? 21 : 25
        Button {
            store.openEditor(for: card.id, pushCurrentToBackStack: false)
        } label: {
            Image(systemName: "pencil")
                .font(.system(size: isCompact ? 9.5 : 11, weight: .semibold))
                .foregroundStyle(fgColor.opacity(0.92))
                .frame(width: size, height: size)
                .background(Circle().fill(bgColor.opacity(0.88)))
                .overlay(Circle().strokeBorder(fgColor.opacity(0.22), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 4, y: 1.5)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded {
            store.openEditor(for: card.id, pushCurrentToBackStack: false)
        })
        .summonTooltip("Edit “\(card.title)”")
        .accessibilityLabel("Edit \(card.title)")
    }

    // MARK: - Live Interactive Mini Terminal Card Layout

    @ViewBuilder
    private func miniTerminalCardBody(
        size: CGSize,
        displayFrame: CGRect,
        isCompact: Bool,
        isRunning: Bool
    ) -> some View {
        let effectiveDir = store.effectiveTerminalConfig(for: card).effectiveDirectory
        let session = store.terminalManager.getOrCreateSession(for: card, workingDirectoryOverride: effectiveDir)
        let glowColor = ColorPalette.color(fromHex: store.settings.runningGlowColorHex)

        VStack(alignment: .leading, spacing: 6) {
            // Draggable & clickable top header strip (centered title with safe clearance from corner badge & right buttons)
            ZStack {
                cardDragHitOverlay(activateOnClick: false)

                HStack(spacing: 6) {
                    Text(card.displayShortTitle)
                        .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(fgColor)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if isRunning, let proc = session.runningProcessName {
                        Text(proc)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(glowColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(glowColor.opacity(0.16)))
                            .lineLimit(1)
                    }
                }
                .padding(.leading, isCompact ? 30 : 38)
                .padding(.trailing, isCompact ? 74 : 112)
                .allowsHitTesting(false)
            }
            .frame(height: isCompact ? 28 : 32)
            .contentShape(Rectangle())
            .onHover { isHoveringFocusBar = $0 }

            // Real interactive SwiftTerm PTY directly inside the card (exclusive: never simultaneously in Pop-Out or Editor)
            if session.sandboxBlockedMessage != nil {
                MiniTerminalPreviewView(
                    session: session,
                    commandHint: card.terminalCommand,
                    isRunning: isRunning,
                    runningGlowHex: store.settings.runningGlowColorHex,
                    hostedInEditor: false
                )
            } else {
                EmbeddedTerminalView(
                    session: session,
                    workingDirectory: effectiveDir,
                    isDark: true,
                    insetX: 8,
                    insetY: 6
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isRunning ? glowColor.opacity(0.60) : Color.white.opacity(0.14),
                            lineWidth: isRunning ? 1.15 : 0.75
                        )
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Pure Header-Only Card Layout (Title + Optional Icon/Image; Hero Icon/Image When Title Hidden)

    @ViewBuilder
    private func cardHeaderSurface(size: CGSize, isCompact: Bool) -> some View {
        let padding: CGFloat = isCompact ? 10 : 18
        let innerW = max(24, size.width - padding * 2)
        let innerH = max(24, size.height - padding * 2)
        let isWideStrip = size.width > size.height * 1.65 || size.height < 86
        let hasValidSymbol = card.labelMode == .icon && card.symbolName.map(SymbolCatalog.isSymbolAvailable) == true
        let resolvedImage: NSImage? = {
            guard card.labelMode == .image else { return nil }
            return card.imageAssetId.flatMap { store.cachedThumbnailOrLoadAsync(for: $0, maxPixelSize: 512) }
        }()
        let showTitle = card.showTitleOnCard || (!hasValidSymbol && resolvedImage == nil)

        Group {
            if hasValidSymbol, let sym = card.symbolName {
                if showTitle {
                    if isWideStrip {
                        HStack(spacing: isCompact ? 7 : 11) {
                            iconGlyph(sym, size: min(26, max(16, innerH * 0.48)), withBadge: !isCompact)
                            titleText(innerW: innerW - 36, innerH: innerH, isCompact: isCompact, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        let iconSize = min(36, max(20, innerH * 0.30))
                        VStack(spacing: isCompact ? 5 : 9) {
                            iconGlyph(sym, size: iconSize, withBadge: innerH >= 100)
                            titleText(innerW: innerW, innerH: innerH * 0.45, isCompact: isCompact, alignment: .center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                } else {
                    let heroSize = min(78, max(26, min(innerW, innerH) * 0.56))
                    Image(systemName: sym)
                        .font(.system(size: heroSize, weight: .regular))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(fgColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else if let nsImg = resolvedImage {
                if showTitle {
                    if isWideStrip {
                        let thumbSide = min(48, max(22, innerH * 0.78))
                        HStack(spacing: 10) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: thumbSide, height: thumbSide)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            titleText(innerW: innerW - thumbSide - 10, innerH: innerH, isCompact: isCompact, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        let maxImgH = max(28, innerH * 0.56)
                        VStack(spacing: isCompact ? 5 : 8) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: innerW * 0.85, maxHeight: maxImgH)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            titleText(innerW: innerW, innerH: innerH * 0.36, isCompact: isCompact, alignment: .center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                } else {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: innerW * 0.90, maxHeight: innerH * 0.88)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else {
                titleText(
                    innerW: innerW,
                    innerH: innerH,
                    isCompact: isCompact,
                    alignment: .center,
                    emphasized: true
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(padding)
    }

    @ViewBuilder
    private func iconGlyph(_ symbolName: String, size: CGFloat, withBadge: Bool) -> some View {
        if withBadge {
            let boxSize = size + 16
            Image(systemName: symbolName)
                .font(.system(size: size, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(fgColor)
                .frame(width: boxSize, height: boxSize)
                .background(
                    RoundedRectangle(cornerRadius: min(12, boxSize * 0.28), style: .continuous)
                        .fill(fgColor.opacity(0.09))
                )
        } else {
            Image(systemName: symbolName)
                .font(.system(size: size, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(fgColor)
        }
    }

    @ViewBuilder
    private func titleText(
        innerW: CGFloat,
        innerH: CGFloat,
        isCompact: Bool,
        alignment: TextAlignment,
        emphasized: Bool = false
    ) -> some View {
        let baseSize: CGFloat = {
            if isCompact { return 12.5 }
            if emphasized { return min(18, max(14.5, innerW * 0.072)) }
            return min(15.5, max(13, innerW * 0.065))
        }()

        Text(card.displayShortTitle)
            .font(.system(size: baseSize, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
            .foregroundStyle(fgColor)
            .multilineTextAlignment(alignment)
            .lineLimit(innerH < 44 ? 1 : (emphasized ? 3 : 2))
            .truncationMode(.tail)
            .minimumScaleFactor(0.85)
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

        let corner = max(10, theme.traits.controlCornerRadius + 2)
        VStack(alignment: .leading, spacing: 4) {
            if showTitleHeader {
                Text(card.title)
                    .font(.system(size: 12 * scale.multiplier, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                    .foregroundStyle(theme.textPrimary)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(width: popoverRect.width, height: popoverRect.height, alignment: .topLeading)
        // Lightweight GPU surface + path shadow (avoids allocating a fresh NSVisualEffectView blur layer on every card hover!)
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(theme.panelSurface.opacity(0.96))
                .shadow(color: Color.black.opacity(theme.isDark ? 0.38 : 0.14), radius: 12, y: 5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(theme.border.opacity(0.85), lineWidth: 1)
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
            .font(AppTypography.secondary(scale, traits: theme.traits))
            .foregroundStyle(theme.textSecondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
