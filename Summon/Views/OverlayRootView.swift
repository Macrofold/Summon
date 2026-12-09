import SwiftUI
import AppKit

/// Root full-screen overlay compositor assembling isolated `@Observable` layers so 60/120 Hz Shift-drag guides,
/// hover descriptions, soft ambient highlights, and toasts never re-evaluate all dedicated canvas cards.
struct OverlayRootView: View {
    let store: CanvasStore
    let onDismissBackdrop: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        OverlayThemedCanvasView(
            store: store,
            onDismissBackdrop: onDismissBackdrop,
            onOpenSettings: onOpenSettings
        )
        .environment(\.summonTooltipManager, store.tooltipManager)
        .applyAppTheme(store: store)
    }
}

private struct OverlayThemedCanvasView: View {
    let store: CanvasStore
    let onDismissBackdrop: () -> Void
    let onOpenSettings: () -> Void

    @State private var hoverDelayTask: Task<Void, Never>?
    @State private var hoverCloseTask: Task<Void, Never>?
    @State private var isPointerInsideDescription: Bool = false

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let usableSize = store.usableCanvasSize
        let safeInsets = store.overlaySafeInsets
        let profileTheme = store.activeThemeSettings
        let hasActiveBackdropBlur = !reduceTransparency
            && profileTheme.backdropBlurStyle != .none
            && profileTheme.backdropBlurIntensity >= 0.01

        ZStack(alignment: .topLeading) {
            // 1. Live behind-window frosted-glass blur (respecting macOS Reduce Transparency) + Light/Dark backdrop tint
            // Always covers 100% edge-to-edge screen bounds (including behind auto-hiding Docks / menu bars / Stage Manager).
            ZStack {
                if !reduceTransparency {
                    BackdropBlurLayer(
                        style: profileTheme.backdropBlurStyle,
                        intensity: profileTheme.backdropBlurIntensity,
                        isDark: theme.isDark
                    )
                    .allowsHitTesting(false)
                }

                theme.backdropScrim(
                    lightIntensity: profileTheme.backdropTintLight,
                    darkIntensity: profileTheme.backdropTintDark
                )
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismissBackdrop)
                .accessibilityLabel("Dismiss Summon backdrop")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            // Interactive canvas layers positioned cleanly inside safe insets (below macOS menu bar & clear of Dock)
            ZStack(alignment: .topLeading) {
                // 2. Crisp 16-point Shift-to-grid visual guides — isolated so 60 Hz drag moves don't redraw cards
                ShiftGridOverlayLayer(store: store)
                    .allowsHitTesting(false)

                // 2.5 Dual-Shape Minimizable Spatial Zones (isolated ZStack strictly behind Dedicated Cards & all windows!)
                SpatialZonesLayerView(store: store)

                // 3. Dedicated Canvas Cards — positioned via .offset so hit-testing & focus never bleed outside card bounds
                DedicatedCardsLayer(
                    store: store,
                    onHoverCardChanged: handleCardHover,
                    onFocusCardChanged: handleCardFocus
                )

                // 4. Soft Ambient Glow Highlight — radiates cleanly around referenced/hovered target cards
                TargetHighlightLayer(store: store)
                    .allowsHitTesting(false)

                // 5. Floating Hover Description surface (below/above card; instant 0 ms appear/disappear)
                HoverDescriptionLayer(
                    store: store,
                    onHoverPopoverChanged: handleDescriptionHover
                )

                // 6. Floating Movable Card Windows (Expanded Browsers, Pop-Out Terminals, AI Quick Chat, AI Task Results)
                FloatingCardWindowsLayer(store: store)

                // 7. Floating Shared Card Editor (opens contextually right next to target card)
                EditorLayer(store: store)

                // 8. Movable Centered Top Control Bar (with Cards Dropdown button), Copy Confirmation & Status Banners
                OverlayTopChromeLayer(store: store, onOpenSettings: onOpenSettings)

                // 9. In-Overlay Anchored Dropdowns (Cards List, Profile Switcher & Theme Studio)
                MasterListDropdownOverlayLayer(store: store)
                ProfileSwitcherOverlayLayer(store: store)
                ThemePickerOverlayLayer(store: store, onOpenSettings: onOpenSettings)

                // 10. Floating Modals (Card Type Picker, New Profile, Manage Profiles, Delete, History, Trash, Sync)
                OverlayModalsLayer(store: store, onOpenSettings: onOpenSettings)
            }
            .frame(width: usableSize.width, height: usableSize.height, alignment: .topLeading)
            .offset(x: safeInsets.leading, y: safeInsets.top)
            .coordinateSpace(name: "canvasSpace")

            // 11. Universal Instant (0 ms) Styled Tooltip Host — MUST live in full-panel coordinates (NOT inside safeInsets offset)
            // because `TooltipAnchorViewBox.windowTopLeftRect()` already reports full OverlayPanel window coordinates.
            SummonTooltipOverlayHost(
                manager: store.tooltipManager,
                containerSize: CGSize(
                    width: usableSize.width + safeInsets.leading + safeInsets.trailing,
                    height: usableSize.height + safeInsets.top + safeInsets.bottom
                )
            )
        }
        .environment(\.hasActiveWindowBackdropBlur, hasActiveBackdropBlur)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: store.isOverlayVisible && (store.hasActiveEditor || store.hasActiveModalOrPopover)) { _, hasFrontOverlayUI in
            store.onSyncPinnedWindowLevel?(hasFrontOverlayUI)
        }
    }

    // MARK: - Hover Description Timing (§6.2, A08)

    private func shouldShowHoverTooltip(for card: Card) -> Bool {
        let hasNonEmptyTitle = !card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return card.hasDescription || (!card.showTitleOnCard && card.labelMode != .text && hasNonEmptyTitle)
    }

    private func handleCardHover(cardId: UUID, hovering: Bool) {
        if hovering {
            hoverCloseTask?.cancel()
            hoverDelayTask?.cancel()

            guard let card = store.card(by: cardId), shouldShowHoverTooltip(for: card) else {
                if store.activeDescriptionCardId != nil {
                    store.activeDescriptionCardId = nil
                }
                return
            }

            // Show immediately (0 ms, zero fade) — never lag behind the pointer.
            if store.activeDescriptionCardId != cardId {
                store.activeDescriptionCardId = cardId
            }
        } else {
            hoverDelayTask?.cancel()
            scheduleDescriptionDismiss(for: cardId)
        }
    }

    private func handleCardFocus(cardId: UUID, focused: Bool) {
        if focused, let card = store.card(by: cardId), shouldShowHoverTooltip(for: card) {
            hoverDelayTask?.cancel()
            hoverCloseTask?.cancel()
            if store.activeDescriptionCardId != cardId {
                store.activeDescriptionCardId = cardId
            }
        } else if !focused && store.activeDescriptionCardId == cardId && !isPointerInsideDescription {
            store.activeDescriptionCardId = nil
        }
    }

    private func handleDescriptionHover(hovering: Bool) {
        isPointerInsideDescription = hovering
        if hovering {
            hoverCloseTask?.cancel()
        } else if let activeId = store.activeDescriptionCardId {
            scheduleDescriptionDismiss(for: activeId)
        }
    }

    private func scheduleDescriptionDismiss(for cardId: UUID) {
        hoverCloseTask?.cancel()
        let isScrollable = (store.card(by: cardId)?.cardDescription.count ?? 0) > 220
        if !isScrollable {
            if !isPointerInsideDescription && store.activeDescriptionCardId == cardId {
                store.activeDescriptionCardId = nil
            }
            return
        }
        // Minimal pointer-bridge window strictly for long scrollable descriptions so users can scroll into the box
        hoverCloseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 40_000_000)
            guard !Task.isCancelled else { return }
            if !isPointerInsideDescription && store.activeDescriptionCardId == cardId {
                store.activeDescriptionCardId = nil
            }
        }
    }
}

// MARK: - Fine-Grained Isolated @Observable Layers

@MainActor
private enum ShiftGridTileCache {
    private static var tiles: [String: NSImage] = [:]

    /// Crisp 2× Retina architectural alignment grid tile (delicate 0.5 pt hairlines + subtle intersection dot)
    /// rendered once per spacing/scheme and GPU-tiled at 0.01 ms whenever Shift is held.
    static func gridTile(spacing: CGFloat, isDark: Bool) -> NSImage {
        let key = "\(Int(spacing))_\(isDark ? "d" : "l")"
        if let hit = tiles[key] { return hit }
        let scale: CGFloat = 2.0
        let pxSize = Int(spacing * scale)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: pxSize,
            height: pxSize,
            bitsPerComponent: 8,
            bytesPerRow: pxSize * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return NSImage(size: NSSize(width: spacing, height: spacing))
        }

        ctx.scaleBy(x: scale, y: scale)
        ctx.clear(CGRect(x: 0, y: 0, width: spacing, height: spacing))

        // Crisp 0.5 pt grid hairlines along x=0 and y=0 (clearly visible while holding Shift)
        let lineAlpha: CGFloat = isDark ? 0.12 : 0.10
        let rgb: CGFloat = isDark ? 1.0 : 0.0
        ctx.setFillColor(red: rgb, green: rgb, blue: rgb, alpha: lineAlpha)
        ctx.fill(CGRect(x: 0, y: 0, width: spacing, height: 0.5))
        ctx.fill(CGRect(x: 0, y: 0, width: 0.5, height: spacing))

        // Crisp 1.8 pt intersection dot centered cleanly at the (0.25, 0.25) hairline crossing
        let dotAlpha: CGFloat = isDark ? 0.30 : 0.25
        ctx.setFillColor(red: rgb, green: rgb, blue: rgb, alpha: dotAlpha)
        let r: CGFloat = 0.9
        for ox in [0.25, spacing + 0.25] {
            for oy in [0.25, spacing + 0.25] {
                ctx.fillEllipse(in: CGRect(x: ox - r, y: oy - r, width: r * 2, height: r * 2))
            }
        }

        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: spacing, height: spacing))
        }
        let img = NSImage(cgImage: cg, size: NSSize(width: spacing, height: spacing))
        tiles[key] = img
        return img
    }
}

private struct ShiftGridOverlayLayer: View {
    let store: CanvasStore
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        if store.isShiftSnappingActive {
            let usableSize = store.usableCanvasSize
            ZStack(alignment: .topLeading) {
                // Ultra-fast GPU-tiled 16-pt alignment grid shown immediately whenever Shift is held (0.01 ms vs 5,000 Canvas fills)
                Image(nsImage: ShiftGridTileCache.gridTile(spacing: GeometryAdapter.gridSpacing, isDark: theme.isDark))
                    .resizable(resizingMode: .tile)
                    .frame(width: usableSize.width, height: usableSize.height)

                if let snap = store.activeSnapPoint {
                    Canvas { context, size in
                        let guideColor = theme.accent.opacity(0.58)
                        var hLine = Path()
                        hLine.move(to: CGPoint(x: 0, y: snap.y))
                        hLine.addLine(to: CGPoint(x: size.width, y: snap.y))
                        context.stroke(hLine, with: .color(guideColor), style: StrokeStyle(lineWidth: 1.0, dash: [4, 4]))

                        var vLine = Path()
                        vLine.move(to: CGPoint(x: snap.x, y: 0))
                        vLine.addLine(to: CGPoint(x: snap.x, y: size.height))
                        context.stroke(vLine, with: .color(guideColor), style: StrokeStyle(lineWidth: 1.0, dash: [4, 4]))
                    }
                    .frame(width: usableSize.width, height: usableSize.height)
                }
            }
            .frame(width: usableSize.width, height: usableSize.height)
        }
    }
}

private struct DedicatedCardsLayer: View {
    let store: CanvasStore
    let onHoverCardChanged: (UUID, Bool) -> Void
    let onFocusCardChanged: (UUID, Bool) -> Void

    var body: some View {
        let usableSize = store.usableCanvasSize
        let activeDrag = store.activeZoneDrag
        let copiedCardId = store.copiedToast?.cardId
        let pinnedIds = store.pinnedCardIds
        let focusedCardId: UUID? = {
            if case .card(let id) = store.focusedSurface { return id }
            return nil
        }()
        ForEach(store.activeDedicatedCardsOrdered.filter { !pinnedIds.contains($0.id) }) { card in
            let displayFrame = GeometryAdapter.adaptedCardFrame(
                stored: card.frame.cgRect,
                usableSize: usableSize
            )
            let zoneDelta: CGSize = (activeDrag != nil && activeDrag!.memberCardIds.contains(card.id))
                ? activeDrag!.delta
                : .zero
            DedicatedCardView(
                card: card,
                displayFrame: displayFrame,
                zoneDragOffset: zoneDelta,
                isJustCopied: copiedCardId == card.id,
                isFocusedSurface: focusedCardId == card.id,
                store: store,
                onHoverCardChanged: onHoverCardChanged,
                onFocusCardChanged: onFocusCardChanged
            )
        }
    }
}

private struct HoverDescriptionLayer: View {
    let store: CanvasStore
    let onHoverPopoverChanged: (Bool) -> Void

    var body: some View {
        // Keyed by card.id with 0 ms instant appear/disappear (zero fade, zero slide across neighbor cards).
        let activeCards: [Card] = {
            guard let descCardId = store.activeDescriptionCardId,
                  let descCard = store.card(by: descCardId),
                  descCard.isDedicatedVisible,
                  !store.pinnedCardIds.contains(descCard.id),
                  (descCard.hasDescription || (!descCard.showTitleOnCard && descCard.labelMode != .text && !descCard.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)),
                  !store.hasActiveEditor else {
                return []
            }
            return [descCard]
        }()

        ZStack(alignment: .topLeading) {
            ForEach(activeCards) { descCard in
                let cardFrame = GeometryAdapter.adaptedCardFrame(
                    stored: descCard.frame.cgRect,
                    usableSize: store.usableCanvasSize
                )
                FloatingCardDescriptionView(
                    card: descCard,
                    cardFrame: cardFrame,
                    store: store,
                    onHoverPopoverChanged: onHoverPopoverChanged
                )
            }
        }
    }
}

private struct EditorLayer: View {
    let store: CanvasStore

    var body: some View {
        switch store.editingTarget {
        case .card(let cardId):
            if let editingCard = store.card(by: cardId) {
                CardEditorView(card: editingCard, store: store)
            }
        case .zone(let zoneId):
            if let editingZone = store.zone(by: zoneId) {
                ZoneEditorView(zone: editingZone, store: store)
            }
        case nil:
            EmptyView()
        }
    }
}

private struct FloatingCardWindowsLayer: View {
    let store: CanvasStore

    var body: some View {
        let pinnedIds = store.pinnedCardIds
        ZStack(alignment: .topLeading) {
            ForEach(store.activeExpandedBrowserCardsOrdered.filter { !pinnedIds.contains($0.id) }) { card in
                if let session = store.browserManager.session(for: card.id), session.isExpanded {
                    ExpandedBrowserCardView(card: card, session: session, store: store)
                        .zIndex(Double(store.floatingWindowZOrderIndex(for: .expandedBrowser(card.id))))
                }
            }

            ForEach(store.activePopoutTerminalCardsOrdered.filter { !pinnedIds.contains($0.id) }) { card in
                ExpandedTerminalCardView(card: card, store: store)
                    .zIndex(Double(store.floatingWindowZOrderIndex(for: .expandedTerminal(card.id))))
            }

            if let aiTaskId = store.aiTaskManager.openResultWindowCardId,
               !pinnedIds.contains(aiTaskId),
               let aiTaskCard = store.card(by: aiTaskId) {
                AITaskResultWindowView(
                    card: aiTaskCard,
                    store: store,
                    onPinCard: { id in store.onTogglePinCard?(id) },
                    onDismiss: {
                        store.aiTaskManager.closeResultWindow()
                        if case .aiTaskWindow(aiTaskCard.id) = store.focusedSurface {
                            store.clearFocusedSurface()
                        }
                    }
                )
                .zIndex(Double(store.floatingWindowZOrderIndex(for: .aiTaskWindow(aiTaskCard.id))))
            }
        }
    }
}

private struct TargetHighlightLayer: View {
    let store: CanvasStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let activeHighlightId = store.flashedCardId ?? store.highlightedCardId
        let isFlashing = (store.flashedCardId != nil && store.flashedCardId == activeHighlightId)
        let highlightedCards: [Card] = {
            guard let highlightId = activeHighlightId,
                  let targetCard = store.card(by: highlightId),
                  targetCard.isDedicatedVisible,
                  !store.pinnedCardIds.contains(targetCard.id) else {
                return []
            }
            return [targetCard]
        }()

        ZStack(alignment: .topLeading) {
            // Instant (0 ms, no fade) in-place target highlight keyed by card.id so hovering cards in the list feels immediate.
            ForEach(highlightedCards) { targetCard in
                let targetFrame = GeometryAdapter.adaptedCardFrame(
                    stored: targetCard.frame.cgRect,
                    usableSize: store.usableCanvasSize
                )
                TargetHighlightOverlayView(
                    frame: targetFrame,
                    glowColorHex: store.activeThemeSettings.runningGlowColorHex,
                    isFlashing: isFlashing,
                    flashPulseVersion: store.flashPulseVersion
                )
            }
        }
    }
}

/// Soft ambient halo glow fading in cleanly right around the highlighted card using the configured glow color,
/// plus a crisp luminous flash pulse when clicked in the Master List.
private struct TargetHighlightOverlayView: View {
    let frame: CGRect
    let glowColorHex: String
    let isFlashing: Bool
    let flashPulseVersion: Int
    @State private var pulseBoost: Bool = false
    @State private var pulseTask: Task<Void, Never>? = nil
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cornerRadius = min(theme.traits.cardCornerRadius, min(frame.width, frame.height) * 0.28)
        let glowColor = ColorPalette.color(fromHex: glowColorHex)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let boosted = isFlashing && pulseBoost

        ZStack {
            // Wide soft atmospheric bloom
            shape
                .stroke(glowColor.opacity(boosted ? (theme.isDark ? 0.92 : 0.78) : (theme.isDark ? 0.62 : 0.48)), lineWidth: boosted ? 12 : 7)
                .blur(radius: boosted ? 18 : 14)

            // Tighter inner halo glow
            shape
                .stroke(glowColor.opacity(boosted ? 1.0 : (theme.isDark ? 0.78 : 0.64)), lineWidth: boosted ? 4.2 : 2.6)
                .blur(radius: boosted ? 6 : 4)

            // Crisp luminous directional rim
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(boosted ? 0.95 : (theme.isDark ? 0.48 : 0.72)),
                            glowColor.opacity(boosted ? 1.0 : (theme.isDark ? 0.90 : 0.82)),
                            glowColor.opacity(boosted ? 0.88 : (theme.isDark ? 0.55 : 0.48))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: boosted ? 2.6 : 1.75
                )
        }
        .frame(width: frame.width, height: frame.height)
        .scaleEffect(boosted && !reduceMotion ? 1.024 : 1.0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: boosted)
        .offset(x: frame.minX, y: frame.minY)
        .onAppear {
            if isFlashing {
                triggerPulse()
            }
        }
        .onChange(of: flashPulseVersion) { _, _ in
            if isFlashing {
                triggerPulse()
            }
        }
        .onDisappear {
            pulseTask?.cancel()
            pulseTask = nil
        }
    }

    private func triggerPulse() {
        pulseTask?.cancel()
        pulseBoost = true
        pulseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            pulseBoost = false
        }
    }
}

// MARK: - Movable Top Control Bar, Progress, Toast & Error Banners

/// Computes the live on-screen frame of the top control bar (centered at top by default,
/// or clamped to the user's saved dragged origin).
@MainActor
private func resolvedHudBarFrame(store: CanvasStore, usableSize: CGSize) -> CGRect {
    let barSize = CGSize(
        width: max(220, min(store.hudBarMeasuredSize.width, max(220, usableSize.width - 24))),
        height: max(30, store.hudBarMeasuredSize.height)
    )
    if let saved = store.hudBarOrigin {
        let clamped = GeometryAdapter.clampedDragOrigin(saved, size: barSize, usableSize: usableSize)
        return CGRect(origin: clamped, size: barSize)
    }
    let centeredX = max(12, round((usableSize.width - barSize.width) / 2))
    return CGRect(x: centeredX, y: 12, width: barSize.width, height: barSize.height)
}

private struct OverlayTopChromeLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void
    @State private var dragState = LivePositionDragState()
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let usableSize = store.usableCanvasSize
        let baseBarFrame = resolvedHudBarFrame(store: store, usableSize: usableSize)

        ZStack(alignment: .topLeading) {
            // 1. Centered by default, freely draggable at 120 Hz via GPU-isolated PositionOffsetShell, Lumen HUD Bar (`.sm-hud`)
            PositionOffsetShell(baseOrigin: baseBarFrame.origin, dragState: dragState) {
                let controlRadius = LumenTokens.radiusControl
                let controlShape = RoundedRectangle(cornerRadius: controlRadius, style: .continuous)
                let controlHeight: CGFloat = 33
                let displayedProfileName = UnicodeDisplayLimiter.truncate(store.activeProfile.name, maxGraphemes: 28)
                let displayedThemeName = UnicodeDisplayLimiter.truncate(store.activeThemeDisplayName, maxGraphemes: 20)

                HStack(spacing: 8) {
                    // Native AppKit drag grip handle: WindowServer `.pointingHand` cursor + pixel-1 instant drag + double-click center
                    ZStack {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                            .allowsHitTesting(false)

                        ControlBarDragHandleView(
                            onDragStarted: {
                                dragState.isDragging = true
                                dragStartOrigin = baseBarFrame.origin
                                let shouldSnap = NSEvent.modifierFlags.contains(.shift)
                                store.isShiftSnappingActive = shouldSnap
                                let barSize = baseBarFrame.size
                                store.activeShiftDragHandler = { shiftHeld in
                                    guard dragState.isDragging, let raw = rawDragOrigin else { return }
                                    let nextSnapEnabled = shiftHeld
                                    if store.isShiftSnappingActive != nextSnapEnabled {
                                        store.isShiftSnappingActive = nextSnapEnabled
                                    }
                                    let clamped = GeometryAdapter.clampedSnappedOrigin(
                                        raw,
                                        size: barSize,
                                        usableSize: usableSize,
                                        snapToGrid: nextSnapEnabled
                                    )
                                    dragState.liveOrigin = clamped
                                    let nextSnap: CGPoint? = nextSnapEnabled ? clamped : nil
                                    if store.activeSnapPoint != nextSnap {
                                        store.activeSnapPoint = nextSnap
                                    }
                                }
                                if store.isProfileSwitcherOpen { store.isProfileSwitcherOpen = false }
                                if store.isThemePickerOpen { store.isThemePickerOpen = false }
                                if store.isMasterListDropdownOpen { store.isMasterListDropdownOpen = false }
                            },
                            onDragChanged: { delta in
                                guard let start = dragStartOrigin else { return }
                                let raw = CGPoint(x: start.x + delta.width, y: start.y + delta.height)
                                rawDragOrigin = raw
                                let shouldSnap = NSEvent.modifierFlags.contains(.shift)
                                if store.isShiftSnappingActive != shouldSnap {
                                    store.isShiftSnappingActive = shouldSnap
                                }
                                let clamped = GeometryAdapter.clampedSnappedOrigin(
                                    raw,
                                    size: baseBarFrame.size,
                                    usableSize: usableSize,
                                    snapToGrid: shouldSnap
                                )
                                dragState.liveOrigin = clamped
                                let nextSnap: CGPoint? = shouldSnap ? clamped : nil
                                if store.activeSnapPoint != nextSnap {
                                    store.activeSnapPoint = nextSnap
                                }
                            },
                            onDragEnded: { moved in
                                if moved, let finalOrigin = dragState.liveOrigin {
                                    store.commitHudBarOrigin(finalOrigin)
                                }
                                dragState.isDragging = false
                                dragState.liveOrigin = nil
                                dragStartOrigin = nil
                                rawDragOrigin = nil
                                store.activeShiftDragHandler = nil
                                if store.activeSnapPoint != nil { store.activeSnapPoint = nil }
                                if store.isShiftSnappingActive { store.isShiftSnappingActive = false }
                            },
                            onDoubleClick: {
                                store.commitHudBarOrigin(nil)
                            }
                        )
                    }
                    .frame(width: 24, height: controlHeight)
                    .summonTooltip("Drag to move control bar", subtitle: "Double-click to center · Hold Shift to snap to grid")
                    .accessibilityLabel("Move control bar")

                    // Role / Profile switcher pill (`.sm-hud-role`) with Summon foil-key logo mark
                    Button {
                        store.toggleProfileSwitcher(from: .topHudPill)
                    } label: {
                        let active = store.isProfileSwitcherOpen && store.profileSwitcherAnchor == .topHudPill
                        HStack(spacing: 7) {
                            SummonLogoKeyMark(size: 17, showFoilEdge: false)
                            Text(displayedProfileName)
                                .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: 196, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: controlHeight)
                        .background(
                            controlShape.fill(active ? theme.iconAccent.opacity(0.12) : theme.subtleFill)
                        )
                        .overlay(
                            controlShape.strokeBorder(active ? theme.iconAccent.opacity(0.42) : theme.border, lineWidth: 1)
                        )
                        .contentShape(controlShape)
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Switch or manage workspaces")
                    .accessibilityLabel("Workspace switcher, active workspace \(store.activeProfile.name)")

                    // Primary Lumen "+ New card" CTA (`.sm-hud-new`)
                    Button {
                        store.isMasterListDropdownOpen = false
                        store.isProfileSwitcherOpen = false
                        store.isThemePickerOpen = false
                        store.isNewCardTypePickerOpen = true
                    } label: {
                        HStack(spacing: 5.5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11.5, weight: .bold))
                            Text("New card")
                                .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(theme.accentText)
                        .padding(.horizontal, 13)
                        .frame(height: controlHeight)
                        .background(controlShape.fill(theme.accent))
                        .contentShape(controlShape)
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("New Card or Zone", subtitle: "Add a card or Spatial Zone to \(store.activeProfile.name)")
                    .accessibilityLabel("New Card")

                    // Attached Cards List dropdown toggle
                    Button {
                        store.toggleMasterListDropdown()
                    } label: {
                        let open = store.isMasterListDropdownOpen
                        HStack(spacing: 6) {
                            Image(systemName: "list.bullet.rectangle.portrait")
                                .font(.system(size: 11.5, weight: .medium))
                            Text("Cards")
                                .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Text("\(store.activeProfileCardsSorted.count)")
                                .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                                .foregroundStyle(open ? theme.iconAccent : theme.textSecondary)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .fill(open ? theme.iconAccent.opacity(0.14) : theme.panelSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .strokeBorder(open ? theme.iconAccent.opacity(0.30) : theme.border, lineWidth: 0.75)
                                )
                        }
                        .foregroundStyle(open ? theme.iconAccent : theme.textPrimary)
                        .padding(.horizontal, 10.5)
                        .frame(height: controlHeight)
                        .background(
                            controlShape.fill(open ? theme.iconAccent.opacity(0.10) : theme.subtleFill.opacity(0.70))
                        )
                        .overlay(
                            controlShape.strokeBorder(open ? theme.iconAccent.opacity(0.38) : theme.border, lineWidth: 1)
                        )
                        .contentShape(controlShape)
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Show all cards", subtitle: "Browse, filter, or show/hide cards on canvas")
                    .accessibilityLabel("Cards list dropdown, \(store.activeProfileCardsSorted.count) cards")

                    Rectangle()
                        .fill(theme.border)
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 2)

                    // Quick live Theme, Surface Effect & Light/Dark/System Switcher right on the floating canvas
                    Button {
                        store.toggleThemePicker()
                    } label: {
                        let open = store.isThemePickerOpen
                        HStack(spacing: 6) {
                            Circle()
                                .fill(theme.iconAccent)
                                .frame(width: 7, height: 7)
                            Text(displayedThemeName)
                                .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                .foregroundStyle(open ? theme.iconAccent : theme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: 132, alignment: .leading)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: controlHeight)
                        .background(
                            controlShape.fill(open ? theme.iconAccent.opacity(0.12) : theme.subtleFill.opacity(0.75))
                        )
                        .overlay(
                            controlShape.strokeBorder(open ? theme.iconAccent.opacity(0.40) : theme.border, lineWidth: 1)
                        )
                        .contentShape(controlShape)
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Change theme or Light/Dark mode")
                    .accessibilityLabel("Theme and appearance switcher, current theme \(theme.theme.name)")

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13.5, weight: .medium))
                    }
                    .buttonStyle(SummonGhostIconButtonStyle(size: controlHeight))
                    .summonTooltip("Open Settings")
                    .accessibilityLabel("Settings")

                    // Live multi-agent supervision pill (hidden when all AI cards are idle)
                    ActiveAIRunsHudPill(store: store)

                    // Direct build: quick 1-click Accessibility setup pill when Auto-Paste is enabled but not yet granted
                    if AutoPasteService.isSupportedInBuild && store.settings.autoPasteEnabled && !AutoPasteService.hasAccessibilityPermission {
                        Button {
                            AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "hand.raised.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("Enable Auto-Paste")
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 10)
                            .frame(height: controlHeight)
                            .background(controlShape.fill(Color.orange.opacity(0.12)))
                            .overlay(controlShape.strokeBorder(Color.orange.opacity(0.32), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip(
                            "Enable Auto-Paste (⌘V)",
                            subtitle: "Grant Accessibility permission so clicking a snippet pastes straight into your active app"
                        )
                    }

                    // Direct Quit / App menu right in the HUD bar (always reachable even on notched MacBooks)
                    Menu {
                        if store.accountUIState != .signedOut {
                            Text(store.syncStatus.statusLine)
                            if store.hasSyncAttentionIndicator {
                                Button("Review in Settings…", action: onOpenSettings)
                            } else if store.canRunCloudSync {
                                Button("Sync to the Cloud Now") {
                                    Task { await store.syncCoordinator.syncNow() }
                                }
                            }
                            Divider()
                        }
                        Button("History & Trash…") {
                            store.isWorkspaceTrashOpen = true
                        }
                        Button("Settings…", action: onOpenSettings)
                        if AutoPasteService.isSupportedInBuild {
                            Toggle("Auto-Paste into Active App", isOn: Binding(
                                get: { store.settings.autoPasteEnabled },
                                set: { store.updateAutoPasteEnabled($0) }
                            ))
                        }
                        Toggle("Show App in Dock", isOn: Binding(
                            get: { store.settings.showInDock },
                            set: { store.updateShowInDock($0) }
                        ))
                        Divider()
                        if store.hudBarOrigin != nil {
                            Button("Reset Control Bar Position") {
                                store.commitHudBarOrigin(nil)
                            }
                            Divider()
                        }
                        Button("Quit Summon", role: .destructive) {
                            NSApp.terminate(nil)
                        }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                                .frame(width: controlHeight, height: controlHeight)
                                .contentShape(controlShape)
                            if store.hasSyncAttentionIndicator {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 6, height: 6)
                                    .offset(x: -4, y: 5)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .summonTooltip(store.hasSyncAttentionIndicator ? "App menu (sync attention needed)" : "App menu")
                    .accessibilityLabel("Summon menu")
                    .accessibilityValue(store.hasSyncAttentionIndicator ? "Sync attention needed" : "")
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(minHeight: 45)
                .fixedSize(horizontal: true, vertical: false)
                .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear {
                                updateMeasuredBarSize(geo.size)
                            }
                            .onChange(of: geo.size) { _, newSize in
                                updateMeasuredBarSize(newSize)
                            }
                    }
                )
            } // PositionOffsetShell

            // 2. Centered Status Pills, Auto-Profile Badge, Toasts & Error Banners
            VStack(spacing: 8) {
                if store.isResolvingCopy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Preparing snippet text…")
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                }

                if store.isPeekingOverlay {
                    HStack(spacing: 6) {
                        Image(systemName: "eye")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.iconAccent)
                        Text("Peeking · release to hide")
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                }

                if store.isProfileLocked || !(store.autoSwitchedAppName ?? "").isEmpty {
                    HStack(spacing: 7) {
                        if store.isProfileLocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.orange)
                        } else {
                            InstalledAppIconView(
                                bundleId: store.autoSwitchedAppBundleId,
                                fallbackSymbol: "sparkles",
                                size: 15
                            )
                        }
                        Text(
                            store.isProfileLocked
                                ? "Profile Locked"
                                : "Auto · \(store.autoSwitchedAppName ?? "")"
                        )
                            .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                        Button {
                            store.isProfileLocked.toggle()
                        } label: {
                            Label(store.isProfileLocked ? "Unlock" : "Lock Profile", systemImage: store.isProfileLocked ? "lock.open" : "lock.fill")
                                .font(LumenFontRegistry.uiFont(size: 11, weight: .semibold))
                                .foregroundStyle(store.isProfileLocked ? .orange : theme.iconAccent)
                        }
                        .buttonStyle(.plain)
                        .summonTooltip(store.isProfileLocked ? "Resume automatic app profile switching" : "Keep this profile active while switching apps")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                }

                if let toast = store.copiedToast {
                    let willAutoPaste = AutoPasteService.isSupportedInBuild
                        && store.settings.autoPasteEnabled
                        && AutoPasteService.hasAccessibilityPermission
                    let displayMessage = toast.customMessage
                        ?? "\(willAutoPaste ? "Pasting" : "Copied") “\(UnicodeDisplayLimiter.truncate(toast.cardTitle, maxGraphemes: 32))”"
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(theme.iconAccent)
                        Text(displayMessage)
                            .font(LumenFontRegistry.uiFont(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                    .accessibilityLabel(toast.customMessage ?? "\(willAutoPaste ? "Pasting" : "Copied") \(toast.cardTitle)")
                }

                if let undoToast = store.undoRestoreToast {
                    HStack(spacing: 10) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(theme.iconAccent)
                        Text(undoToast.message)
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                        Button("Undo") {
                            store.undoLastRevisionRestore()
                        }
                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .adaptiveGlassControl(cornerRadius: LumenTokens.radiusHud)
                }

                if let errorBanner = store.errorBanner {
                    DismissibleNoticeBannerView(
                        message: errorBanner,
                        token: store.errorBannerToken,
                        durationSeconds: store.errorBannerDurationSeconds,
                        showRetrySave: store.persistenceError != nil,
                        onRetrySave: { store.retrySave() },
                        onDismiss: { store.errorBanner = nil }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.top, 56)
        }
        .frame(width: usableSize.width, height: usableSize.height, alignment: .topLeading)
        .onChange(of: store.isOverlayVisible) { _, visible in
            if !visible && dragState.isDragging {
                dragState.isDragging = false
                dragState.liveOrigin = nil
                dragStartOrigin = nil
                rawDragOrigin = nil
                store.activeShiftDragHandler = nil
                if store.activeSnapPoint != nil { store.activeSnapPoint = nil }
                if store.isShiftSnappingActive { store.isShiftSnappingActive = false }
            }
        }
    }

    private func updateMeasuredBarSize(_ size: CGSize) {
        guard size.width > 80, size.height > 20 else { return }
        if abs(store.hudBarMeasuredSize.width - size.width) > 1 || abs(store.hudBarMeasuredSize.height - size.height) > 1 {
            DispatchQueue.main.async {
                store.hudBarMeasuredSize = size
            }
        }
    }
}

/// Auto-dismissing notice banner featuring a smoothly shrinking countdown bar (10s default)
/// plus an immediate `×` close button so transient notices never linger indefinitely.
private struct DismissibleNoticeBannerView: View {
    let message: String
    let token: UUID
    let durationSeconds: Double?
    let showRetrySave: Bool
    let onRetrySave: () -> Void
    let onDismiss: () -> Void

    @State private var remainingFraction: CGFloat = 1.0
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            if showRetrySave {
                Button("Retry Save", action: onRetrySave)
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .summonTooltip("Close now")
            .accessibilityLabel("Dismiss notice")
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, durationSeconds != nil ? 12 : 9)
        .overlay(alignment: .bottom) {
            if durationSeconds != nil {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(theme.textTertiary.opacity(0.18))
                        Capsule()
                            .fill(Color.orange.opacity(0.78))
                            .frame(width: max(0, geo.size.width * remainingFraction))
                    }
                }
                .frame(height: 2.5)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: 580)
        .contentPanelSurface(cornerRadius: 12, elevation: 14)
        .onAppear {
            startCountdownIfNeeded()
        }
        .onChange(of: token) { _, _ in
            startCountdownIfNeeded()
        }
    }

    private func startCountdownIfNeeded() {
        remainingFraction = 1.0
        guard let durationSeconds, durationSeconds > 0 else { return }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: durationSeconds)) {
                remainingFraction = 0.0
            }
        }
    }
}

// MARK: - In-Overlay Anchored Dropdowns (Cards List, Profile Switcher & Theme Studio)

private struct MasterListDropdownOverlayLayer: View {
    let store: CanvasStore

    var body: some View {
        if store.isMasterListDropdownOpen {
            let usable = store.usableCanvasSize
            let bar = resolvedHudBarFrame(store: store, usableSize: usable)
            let panelWidth: CGFloat = 356
            let maxHeight = min(540, max(240, usable.height - 84))
            let x = max(12, min(usable.width - panelWidth - 12, bar.midX - panelWidth / 2))
            let belowY = bar.maxY + 8
            let fitsBelow = (belowY + min(maxHeight, 320) <= usable.height - 12)
            let y: CGFloat = fitsBelow
                ? belowY
                : max(12, bar.minY - min(maxHeight, 440) - 8)
            let availableHeight = fitsBelow
                ? min(maxHeight, max(200, usable.height - belowY - 12))
                : min(maxHeight, max(200, bar.minY - 20))

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .trackOverlayFocusSurface(.none, layerPriority: 52)
                    .onTapGesture {
                        store.isMasterListDropdownOpen = false
                        if store.focusedSurface == .masterList || store.focusedSurface == .modal {
                            store.clearFocusedSurface()
                        }
                    }

                MasterListDropdownView(store: store, maxHeight: availableHeight)
                    .trackOverlayFocusSurface(.masterList, layerPriority: 54)
                    .offset(x: x, y: y)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct ProfileSwitcherOverlayLayer: View {
    let store: CanvasStore

    var body: some View {
        if store.isProfileSwitcherOpen {
            let usable = store.usableCanvasSize
            let popoverWidth: CGFloat = 248
            let estimatedHeight: CGFloat = 310
            let anchorOrigin: CGPoint = {
                switch store.profileSwitcherAnchor {
                case .topHudPill:
                    let bar = resolvedHudBarFrame(store: store, usableSize: usable)
                    let x = max(12, min(usable.width - popoverWidth - 12, bar.minX + 20))
                    let belowY = bar.maxY + 8
                    let y = (belowY + estimatedHeight <= usable.height - 12)
                        ? belowY
                        : max(12, bar.minY - estimatedHeight - 8)
                    return CGPoint(x: x, y: y)
                case .masterList:
                    let masterFrame = GeometryAdapter.adaptedMasterListFrame(
                        stored: store.activeProfile.masterListFrame.cgRect,
                        usableSize: usable
                    )
                    let x = max(12, min(usable.width - popoverWidth - 12, masterFrame.minX + 12))
                    let belowY = masterFrame.minY + 48
                    let y = (belowY + estimatedHeight <= usable.height - 12)
                        ? belowY
                        : max(12, usable.height - estimatedHeight - 12)
                    return CGPoint(x: x, y: y)
                }
            }()

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .trackOverlayFocusSurface(.none, layerPriority: 52)
                    .onTapGesture {
                        store.isProfileSwitcherOpen = false
                        if store.focusedSurface == .modal {
                            store.clearFocusedSurface()
                        }
                    }

                ProfileSwitcherPopoverView(store: store)
                    .trackOverlayFocusSurface(.modal, layerPriority: 54)
                    .offset(x: anchorOrigin.x, y: anchorOrigin.y)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct ThemePickerOverlayLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void
    @State private var studioRoute: ThemeStudioRoute = .overview

    var body: some View {
        if store.isThemePickerOpen {
            let usable = store.usableCanvasSize
            let bar = resolvedHudBarFrame(store: store, usableSize: usable)
            let popoverWidth: CGFloat = {
                switch studioRoute {
                case .overview:
                    return min(520, max(400, usable.width - 36))
                case .edit:
                    return min(640, max(480, usable.width - 48))
                case .browse:
                    return min(840, max(560, usable.width - 48))
                }
            }()
            let maxHeight: CGFloat = {
                switch studioRoute {
                case .overview:
                    return min(560, max(320, usable.height - 96))
                case .edit:
                    return min(660, max(420, usable.height - 96))
                case .browse:
                    return min(720, max(460, usable.height - 96))
                }
            }()
            let estimatedHeight: CGFloat = {
                switch studioRoute {
                case .overview: return min(maxHeight, 430)
                case .edit: return min(maxHeight, 640)
                case .browse: return maxHeight
                }
            }()
            let x = max(16, min(usable.width - popoverWidth - 16, bar.midX - popoverWidth / 2))
            let belowY = bar.maxY + 8
            let y: CGFloat = {
                if belowY + estimatedHeight <= usable.height - 16 {
                    return belowY
                }
                let aboveY = bar.minY - estimatedHeight - 8
                if aboveY >= 16 {
                    return aboveY
                }
                return max(16, min(usable.height - estimatedHeight - 16, belowY))
            }()

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .trackOverlayFocusSurface(.none, layerPriority: 52)
                    .onTapGesture {
                        store.tooltipManager.hideAll()
                        store.isThemePickerOpen = false
                        if store.focusedSurface == .modal {
                            store.clearFocusedSurface()
                        }
                    }

                MaxHeightFittingLayout(maxHeight: maxHeight) {
                    OverlayThemeQuickPopoverView(
                        store: store,
                        route: $studioRoute,
                        availableSize: usable,
                        onOpenSettings: onOpenSettings
                    )
                    .frame(width: popoverWidth)
                }
                .contentPanelSurface(cornerRadius: 16, elevation: 24, isFocused: true)
                .trackOverlayFocusSurface(.modal, layerPriority: 54)
                .offset(x: x, y: y)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onAppear {
                studioRoute = .overview
            }
            .onDisappear {
                store.tooltipManager.hideAll()
                studioRoute = .overview
            }
        }
    }
}

// MARK: - Modals Layer

private struct OverlayModalsLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void

    var body: some View {
        Group {
            if store.isNewCardTypePickerOpen {
                modalScrim {
                    store.isNewCardTypePickerOpen = false
                } content: {
                    CardTypePickerModalView(
                        store: store,
                        onCreatedCard: { _ in
                            store.isNewCardTypePickerOpen = false
                        },
                        onDismiss: {
                            store.isNewCardTypePickerOpen = false
                        }
                    )
                }
            }

            if store.isNewProfilePromptOpen {
                modalScrim {
                    store.isNewProfilePromptOpen = false
                } content: {
                    NewProfileModalView(store: store) {
                        store.isNewProfilePromptOpen = false
                    }
                }
            }

            if store.isProfileManagementOpen {
                modalScrim {
                    store.isProfileManagementOpen = false
                } content: {
                    ManageProfilesModalView(store: store) {
                        store.isProfileManagementOpen = false
                    }
                }
            }

            if let blockedParents = store.deleteBlockedParents {
                let blockedId = store.deleteBlockedCardId ?? store.editingCardId
                let blockedTitle: String = {
                    if let blockedId, let card = store.card(by: blockedId) {
                        let trimmed = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? card.cardType.displayName : trimmed
                    }
                    return "this card"
                }()
                modalScrim(scrimOpacity: 0.58) {
                    store.deleteBlockedParents = nil
                    store.deleteBlockedCardId = nil
                } content: {
                    DeleteBlockedModalView(
                        cardTitle: blockedTitle,
                        parents: blockedParents,
                        onOpenParent: { parentId in
                            store.deleteBlockedParents = nil
                            store.deleteBlockedCardId = nil
                            store.openEditor(for: parentId, pushCurrentToBackStack: true)
                        },
                        onHideInstead: {
                            if let blockedId {
                                store.setDedicatedVisibility(cardId: blockedId, isVisible: false)
                            }
                            store.deleteBlockedParents = nil
                            store.deleteBlockedCardId = nil
                        },
                        onDismiss: {
                            store.deleteBlockedParents = nil
                            store.deleteBlockedCardId = nil
                        }
                    )
                }
            }

            if let confirmCardId = store.deleteConfirmationCardId,
               let targetCard = store.card(by: confirmCardId) {
                modalScrim(scrimOpacity: 0.58) {
                    store.deleteConfirmationCardId = nil
                } content: {
                    DeleteCardConfirmationModalView(
                        card: targetCard,
                        onConfirm: {
                            _ = store.deleteCard(cardId: targetCard.id)
                        },
                        onCancel: {
                            store.deleteConfirmationCardId = nil
                        }
                    )
                }
            }

            if store.isWorkspaceTrashOpen {
                modalScrim {
                    store.isWorkspaceTrashOpen = false
                } content: {
                    WorkspaceTrashModalView(
                        profileId: store.activeProfileId,
                        store: store,
                        onDismiss: { store.isWorkspaceTrashOpen = false }
                    )
                }
            }

            if let historyCardId = store.historyModalCardId {
                modalScrim {
                    store.historyModalCardId = nil
                } content: {
                    VersionHistoryModalView(
                        cardId: historyCardId,
                        store: store,
                        onDismiss: { store.historyModalCardId = nil }
                    )
                }
            }

            if let syncOffTarget = store.pendingSyncOffTarget {
                modalScrim {
                    store.pendingSyncOffTarget = nil
                } content: {
                    SyncOffConfirmationModalView(
                        target: syncOffTarget,
                        onConfirm: { choice in
                            store.confirmSyncOffChoice(choice)
                        },
                        onCancel: {
                            store.pendingSyncOffTarget = nil
                        }
                    )
                }
            }

            if store.isQuickJumpOpen {
                modalScrim {
                    store.isQuickJumpOpen = false
                } content: {
                    QuickJumpModalView(
                        store: store,
                        onPinCard: { cardId in
                            store.onTogglePinCard?(cardId)
                        },
                        onDismiss: {
                            store.isQuickJumpOpen = false
                        }
                    )
                }
            }

            if let filler = store.activeFillerSession {
                modalScrim {
                    store.activeFillerSession = nil
                } content: {
                    InlineMergeTagFillerPopover(session: filler, store: store)
                }
            }

            if let launcherCardId = store.pendingLauncherConfirmCardId,
               let launcherCard = store.card(by: launcherCardId) {
                modalScrim {
                    store.pendingLauncherConfirmCardId = nil
                } content: {
                    LauncherConfirmModalView(
                        card: launcherCard,
                        onLaunch: {
                            store.pendingLauncherConfirmCardId = nil
                            store.executeLauncherCard(cardId: launcherCard.id)
                        },
                        onCancel: {
                            store.pendingLauncherConfirmCardId = nil
                        }
                    )
                }
            }

            if let limitKind = store.activePlanLimitPrompt {
                modalScrim {
                    store.activePlanLimitPrompt = nil
                } content: {
                    PlanLimitModalView(
                        limitKind: limitKind,
                        onOpenAccount: {
                            store.activePlanLimitPrompt = nil
                            store.requestedSettingsTab = .account
                            onOpenSettings()
                        },
                        onUnlockProDirect: {
                            store.activePlanLimitPrompt = nil
                            #if DIRECT_DISTRIBUTION
                            store.hasPendingCheckoutInBrowser = true
                            if let url = URL(string: "https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop") {
                                NSWorkspace.shared.open(url)
                            }
                            #else
                            store.requestedSettingsTab = .account
                            onOpenSettings()
                            #endif
                        },
                        onDismiss: {
                            store.activePlanLimitPrompt = nil
                        }
                    )
                }
            }

            if store.isStarterBoardsGalleryOpen || store.shouldShowFirstRunOnboarding {
                modalScrim {
                    store.markOnboardingCompleted()
                    store.isStarterBoardsGalleryOpen = false
                } content: {
                    OnboardingStarterBoardView(
                        store: store,
                        isFirstRun: !store.isStarterBoardsGalleryOpen && store.shouldShowFirstRunOnboarding,
                        onOpenSettings: onOpenSettings,
                        onDismiss: {
                            store.markOnboardingCompleted()
                            store.isStarterBoardsGalleryOpen = false
                        }
                    )
                }
            }

            if let externalImport = store.pendingExternalImportPayload {
                modalScrim {
                    guard !store.isExchangeOperationBusy else { return }
                    store.pendingExternalImportPayload = nil
                } content: {
                    ImportPreviewSheet(
                        store: store,
                        payload: externalImport,
                        onCompleted: { res in
                            store.pendingExternalImportPayload = nil
                            store.showToast("Imported \(res.importedCardCount) cards")
                        },
                        onDismiss: {
                            store.pendingExternalImportPayload = nil
                        }
                    )
                }
            }

            if let billingToast = store.billingToastMessage {
                BillingToastOverlayView(message: billingToast)
            }

            if let firstSignIn = store.pendingFirstSignIn, !store.isSettingsWindowVisible {
                modalScrim {
                    store.cancelPendingFirstSignIn()
                } content: {
                    FirstSignInMergeModalView(
                        context: firstSignIn,
                        onMergeChoice: { choice in
                            Task { await store.applyFirstSignInMergeChoice(choice) }
                        },
                        onSwitchChoice: { choice in
                            Task { await store.applyAccountSwitchChoice(choice) }
                        },
                        onCancel: {
                            store.cancelPendingFirstSignIn()
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func modalScrim<Content: View>(
        surface: OverlayFocusedSurface = .modal,
        scrimOpacity: Double = 0.24,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            Color.black.opacity(scrimOpacity)
                .ignoresSafeArea()
                .trackOverlayFocusSurface(.none, layerPriority: 55)
                .onTapGesture(perform: onDismiss)
            content()
                .trackOverlayFocusSurface(surface, layerPriority: 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Delete Confirmation & Delete-Blocked Modals (§13.2, A28)

private struct DeleteCardConfirmationModalView: View {
    let card: Card
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let trimmed = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let headline = trimmed.isEmpty ? "Delete this \(card.cardType.displayName)?" : "Delete “\(trimmed)”?"
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                            .fill(Color.red.opacity(theme.isDark ? 0.18 : 0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                            .strokeBorder(Color.red.opacity(0.28), lineWidth: 1)
                    )
                Text(headline)
                    .font(LumenFontRegistry.displayFont(size: 15, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
            }
            Text("This removes the card and its canvas layout from this profile. Referenced child cards remain intact, and you can restore it from History & Trash.")
                .font(LumenFontRegistry.uiFont(size: 12.5))
                .foregroundStyle(theme.textSecondary)
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Delete Card", role: .destructive, action: onConfirm)
                    .buttonStyle(SummonDestructiveButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 380)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
    }
}

private struct DeleteBlockedModalView: View {
    let cardTitle: String
    let parents: [BacklinkEntry]
    let onOpenParent: (UUID) -> Void
    let onHideInstead: () -> Void
    let onDismiss: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("Cannot Delete Referenced Card")
                    .font(LumenFontRegistry.displayFont(size: 15, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }

            Text("“\(cardTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "This card" : cardTitle)” is referenced by \(parents.count) \(parents.count == 1 ? "card" : "cards"). Remove or replace those references first, or hide its dedicated card from the canvas instead.")
                .font(LumenFontRegistry.uiFont(size: 12.5))
                .foregroundStyle(theme.textSecondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(parents) { entry in
                        Button {
                            onOpenParent(entry.parentCard.id)
                        } label: {
                            HStack {
                                Text(entry.parentCard.displayTitle)
                                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                if entry.occurrenceCount > 1 {
                                    Text("×\(entry.occurrenceCount)")
                                        .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                                        .foregroundStyle(theme.iconAccent)
                                }
                                Spacer()
                                Text("Open")
                                    .font(LumenFontRegistry.monoFont(size: 11, weight: .medium))
                                    .foregroundStyle(theme.iconAccent)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .fill(theme.subtleFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .strokeBorder(theme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 160)

            HStack(spacing: 8) {
                Button("Hide Dedicated Card", action: onHideInstead)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Spacer()
                Button("Close", action: onDismiss)
                    .buttonStyle(SummonPrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 420)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
    }
}

private struct LauncherConfirmModalView: View {
    let card: Card
    let onLaunch: () -> Void
    let onCancel: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let target = card.typePayload.launcherPayload?.target ?? ""
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                LumenCardTypeIcon(cardType: .launcher, size: 15)
                Text("Launch “\(card.displayTitle)”?")
                    .font(LumenFontRegistry.displayFont(size: 15, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
            Text("This launcher will open:\n\(target)")
                .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(4)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(theme.subtleFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 1)
                )
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button("Launch", action: onLaunch)
                    .buttonStyle(SummonPrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 380)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
    }
}

private struct BillingToastOverlayView: View {
    let message: String
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentPanelSurface(cornerRadius: 10, elevation: 14)
            .padding(.bottom, 22)
        }
        .allowsHitTesting(false)
    }
}
