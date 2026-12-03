import Foundation
import AppKit
import SwiftUI
import Observation

/// Pure testable state machine for Click-Through `Option`-hover temporary unlock (`EXP-W1-PIN-PASS`).
public struct ClickThroughUnlockEvaluator: Sendable {
    public static func shouldTemporarilyUnlock(
        isClickThroughEnabled: Bool,
        isOptionModifierDown: Bool,
        mouseLocation: CGPoint,
        panelFrame: CGRect
    ) -> Bool {
        guard isClickThroughEnabled else { return false }
        guard isOptionModifierDown else { return false }
        return panelFrame.contains(mouseLocation)
    }

    public static func effectiveOpacity(
        requested: Double,
        reduceTransparency: Bool
    ) -> Double {
        let clamped = max(0.30, min(1.0, requested))
        return reduceTransparency ? max(0.85, clamped) : clamped
    }
}

/// Lightweight borderless floating `NSPanel` for Tear-Off Pinned Cards (`EXP08a`).
final class PinnedCardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Manages up to `6` simultaneously pinned Tear-Off Card floating windows (`EXP08a`),
/// supporting Opacity slider (`30–100%`, `≥ 85%` under Reduce Transparency), Click-Through Ghost Lock
/// with `Option`-hover unlock (`OQ-FLOW-01`), screen-sharing privacy (`panel.sharingType = .none`, `OQ-FLOW-02`),
/// zero-frame-1-blur-flash pre-layout + `CATransaction.flush()`, and zero-restart live `TerminalSession`/`WKWebView` embedding.
@MainActor
@Observable
public final class PinnedCardsWindowManager: NSObject, NSWindowDelegate {
    public static let maxPinnedCards = 6

    private unowned let store: CanvasStore
    private var panelsByCardId: [UUID: PinnedCardPanel] = [:]
    private var pinnedFromExpandedWindow: Set<UUID> = []
    public private(set) var statesByCardId: [UUID: PinnedCardLocalState] = [:]
    public private(set) var temporarilyUnlockedCardIds: Set<UUID> = []

    @ObservationIgnored nonisolated(unsafe) private var globalFlagsMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var localFlagsMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var globalMouseMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var localMouseMonitor: Any?
    @ObservationIgnored private var debouncedPersistTasks: [UUID: Task<Void, Never>] = [:]

    public var pinnedCardIds: [UUID] {
        Array(panelsByCardId.keys)
    }

    public init(store: CanvasStore) {
        self.store = store
        super.init()
    }

    deinit {
        if let globalFlagsMonitor { NSEvent.removeMonitor(globalFlagsMonitor) }
        if let localFlagsMonitor { NSEvent.removeMonitor(localFlagsMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
    }

    public func isPinned(_ cardId: UUID) -> Bool {
        panelsByCardId[cardId] != nil
    }

    /// Restores any previously pinned cards on app launch when `settings.restorePinsOnLaunch == true`.
    public func restoreSavedPinsIfEnabled() {
        guard store.settings.restorePinsOnLaunch else { return }
        var restoredCount = 0
        for (cardId, override) in store.localCardOverrides {
            guard restoredCount < Self.maxPinnedCards,
                  let saved = override.pinnedState,
                  saved.isPinned,
                  store.cardsById[cardId] != nil else { continue }
            pinCard(cardId: cardId, initialState: saved)
            restoredCount += 1
        }
    }

    @discardableResult
    public func pinCard(cardId: UUID, initialState: PinnedCardLocalState? = nil) -> Bool {
        guard let card = store.cardsById[cardId] else { return false }
        if let existing = panelsByCardId[cardId] {
            existing.orderFrontRegardless()
            return true
        }
        guard panelsByCardId.count < Self.maxPinnedCards else {
            store.errorBanner = "You can pin up to \(Self.maxPinnedCards) cards at a time. Unpin one first."
            return false
        }

        let (matchedFrame, wasExpandedWindow) = exactPinFrameMatchingCard(card)
        let savedOverride = store.localCardOverrides[cardId]?.pinnedState
        var state: PinnedCardLocalState
        if let initialState {
            state = initialState
        } else {
            state = PinnedCardLocalState(
                isPinned: true,
                frame: matchedFrame,
                opacity: savedOverride?.opacity ?? 1.0,
                clickThrough: false,
                hideFromCapture: savedOverride?.hideFromCapture ?? false
            )
        }
        state.isPinned = true
        // Never trap pinned cards in click-through ghost lock from the UI; pinned cards stay directly interactive.
        state.clickThrough = false
        state.frame = StoredRect(clampedPinFrame(state.frame.cgRect))
        statesByCardId[cardId] = state
        if wasExpandedWindow && initialState == nil {
            pinnedFromExpandedWindow.insert(cardId)
        } else {
            pinnedFromExpandedWindow.remove(cardId)
        }

        let rect = state.frame.cgRect
        let panel = PinnedCardPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        // Float cleanly 1 level above Summon's `.floating` OverlayPanel so pinning transitions in place without disappearing behind the canvas.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.minSize = NSSize(width: Card.minimumSize.width, height: Card.minimumSize.height)
        panel.isMovableByWindowBackground = false
        panel.delegate = self
        panel.identifier = NSUserInterfaceItemIdentifier("summon-pinned-\(cardId.uuidString)")

        // Update store.pinnedCardIds BEFORE creating SwiftUI content so canvas views release shared NSViews immediately.
        store.pinnedCardIds.insert(cardId)

        let contentView = PinnedCardContentView(
            cardId: cardId,
            store: store,
            manager: self
        )
        .applyAppTheme(store: store)
        let hosting = NSHostingView(rootView: contentView)
        hosting.frame = NSRect(origin: .zero, size: rect.size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting

        // Apply privacy state (click-through disabled for direct interactive pinned cards)
        panel.sharingType = state.hideFromCapture ? .none : .readOnly
        panel.ignoresMouseEvents = false

        // Zero frame-1 blur flash invariant: pre-layout & flush before showing cleanly in place
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let targetAlpha = ClickThroughUnlockEvaluator.effectiveOpacity(
            requested: state.opacity,
            reduceTransparency: reduceTransparency
        )
        panel.alphaValue = targetAlpha
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        CATransaction.flush()
        panel.orderFrontRegardless()

        panelsByCardId[cardId] = panel
        persistPinnedState(cardId: cardId, state: state, debounced: false)
        refreshClickThroughMonitors()
        return true
    }

    public func unpinCard(cardId: UUID) {
        debouncedPersistTasks.removeValue(forKey: cardId)?.cancel()
        let wasExpanded = pinnedFromExpandedWindow.remove(cardId) != nil
        if let panel = panelsByCardId.removeValue(forKey: cardId) {
            let finalScreenFrame = panel.frame
            panel.orderOut(nil)
            panel.close()

            if let card = store.cardsById[cardId] {
                let canvasFrame = canvasRectFromScreenFrame(finalScreenFrame)
                if wasExpanded {
                    switch card.cardType {
                    case .browser:
                        store.commitBrowserExpandedFrame(cardId: cardId, frame: canvasFrame)
                    case .terminal:
                        store.commitTerminalExpandedFrame(cardId: cardId, frame: canvasFrame)
                    case .aiChat:
                        store.commitAIChatExpandedFrame(cardId: cardId, frame: canvasFrame)
                    case .aiTask:
                        store.commitAITaskExpandedFrame(cardId: cardId, frame: canvasFrame)
                    default:
                        store.commitCardFrame(cardId: cardId, frame: canvasFrame)
                    }
                } else {
                    store.commitCardFrame(cardId: cardId, frame: canvasFrame)
                }
            }
        }
        store.pinnedCardIds.remove(cardId)
        temporarilyUnlockedCardIds.remove(cardId)
        if var state = statesByCardId[cardId] {
            state.isPinned = false
            statesByCardId.removeValue(forKey: cardId)
            persistPinnedState(cardId: cardId, state: state, debounced: false)
        } else {
            persistPinnedState(cardId: cardId, state: nil, debounced: false)
        }
        refreshClickThroughMonitors()
    }

    public func unpinAll() {
        for id in Array(panelsByCardId.keys) {
            unpinCard(cardId: id)
        }
    }

    public func togglePin(cardId: UUID) {
        if isPinned(cardId) {
            unpinCard(cardId: cardId)
        } else {
            pinCard(cardId: cardId)
        }
    }

    public func setOpacity(cardId: UUID, opacity: Double) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        let clamped = max(0.30, min(1.0, opacity))
        state.opacity = clamped
        statesByCardId[cardId] = state
        let effective = ClickThroughUnlockEvaluator.effectiveOpacity(
            requested: clamped,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        panel.alphaValue = effective
        persistPinnedState(cardId: cardId, state: state, debounced: true)
    }

    public func setClickThrough(cardId: UUID, enabled: Bool) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        state.clickThrough = enabled
        statesByCardId[cardId] = state
        temporarilyUnlockedCardIds.remove(cardId)
        panel.ignoresMouseEvents = enabled
        persistPinnedState(cardId: cardId, state: state, debounced: false)
        refreshClickThroughMonitors()
    }

    public func setHideFromCapture(cardId: UUID, hidden: Bool) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        state.hideFromCapture = hidden
        statesByCardId[cardId] = state
        panel.sharingType = hidden ? .none : .readOnly
        persistPinnedState(cardId: cardId, state: state, debounced: false)
    }

    public func bringToCenter(cardId: UUID) {
        guard let panel = panelsByCardId[cardId] else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: vf.midX - panel.frame.width / 2,
            y: vf.midY - panel.frame.height / 2
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        saveFrame(for: cardId, frame: panel.frame)
    }

    // MARK: - NSWindowDelegate (Persist Move & Resize)

    public func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        saveFrame(for: cardId, frame: panel.frame)
    }

    public func windowDidResize(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        saveFrame(for: cardId, frame: panel.frame)
    }

    private func cardId(for panel: PinnedCardPanel) -> UUID? {
        panelsByCardId.first(where: { $0.value === panel })?.key
    }

    private func saveFrame(for cardId: UUID, frame: NSRect) {
        guard var state = statesByCardId[cardId] else { return }
        state.frame = StoredRect(frame)
        statesByCardId[cardId] = state
        persistPinnedState(cardId: cardId, state: state, debounced: true)
    }

    /// Clamps a saved pin frame onto connected displays so disconnecting an external monitor never leaves a pinned card off-screen.
    private func clampedPinFrame(_ rect: CGRect) -> CGRect {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return rect }
        let width = max(Card.minimumSize.width, rect.width)
        let height = max(Card.minimumSize.height, rect.height)
        let candidate = CGRect(x: rect.origin.x, y: rect.origin.y, width: width, height: height)
        if let containing = screens.first(where: { $0.visibleFrame.intersects(candidate) }) {
            let vf = containing.visibleFrame
            let clampedW = min(width, vf.width - 16)
            let clampedH = min(height, vf.height - 16)
            let x = max(vf.minX + 8, min(candidate.origin.x, vf.maxX - clampedW - 8))
            let y = max(vf.minY + 8, min(candidate.origin.y, vf.maxY - clampedH - 8))
            return CGRect(x: x, y: y, width: clampedW, height: clampedH)
        }
        let fallbackVF = (NSScreen.main ?? screens[0]).visibleFrame
        let clampedW = min(width, fallbackVF.width - 16)
        let clampedH = min(height, fallbackVF.height - 16)
        return CGRect(
            x: fallbackVF.midX - clampedW / 2,
            y: fallbackVF.midY - clampedH / 2,
            width: clampedW,
            height: clampedH
        )
    }

    private func overlayScreenFrame() -> NSRect {
        if let frame = store.overlayScreenFrameProvider?(), frame.width > 100, frame.height > 100 {
            return frame
        }
        return (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// Converts the exact live SwiftUI canvas frame (or expanded floating window frame) of `card`
    /// into AppKit screen coordinates so pinning keeps the card at the exact same place & size on screen.
    private func exactPinFrameMatchingCard(_ card: Card) -> (frame: StoredRect, wasExpandedWindow: Bool) {
        let usable = store.usableCanvasSize
        let screenFrame = overlayScreenFrame()
        let canvasFrame: CGRect
        let wasExpandedWindow: Bool

        if card.cardType == .browser,
           store.browserManager.session(for: card.id)?.isExpanded == true {
            canvasFrame = GeometryAdapter.adaptedBrowserExpandedFrame(
                stored: card.browserExpandedFrame?.cgRect,
                usableSize: usable
            )
            wasExpandedWindow = true
        } else if card.cardType == .terminal,
                  store.terminalViewState(for: card) == .popout {
            let stored = card.browserExpandedFrame?.cgRect
            canvasFrame = stored ?? CGRect(
                x: max(16, (usable.width - 680) / 2),
                y: max(56, (usable.height - 440) / 2),
                width: min(680, usable.width - 32),
                height: min(440, usable.height - 80)
            )
            wasExpandedWindow = true
        } else if card.cardType == .aiChat,
                  store.aiQuickChatManager.expandedCardId == card.id {
            let stored = card.typePayload.aiChatPayload?.expandedFrame?.cgRect
            let def = AIChatPayload.defaultExpandedSize
            canvasFrame = stored ?? CGRect(
                x: max(16, (usable.width - def.width) / 2),
                y: max(56, (usable.height - def.height) / 2),
                width: min(def.width, usable.width - 32),
                height: min(def.height, usable.height - 80)
            )
            wasExpandedWindow = true
        } else if card.cardType == .aiTask,
                  store.aiTaskManager.openResultWindowCardId == card.id {
            let stored = card.typePayload.aiTaskPayload?.expandedFrame?.cgRect
            let def = AITaskPayload.defaultExpandedSize
            canvasFrame = stored ?? CGRect(
                x: max(16, (usable.width - def.width) / 2),
                y: max(56, (usable.height - def.height) / 2),
                width: min(def.width, usable.width - 32),
                height: min(def.height, usable.height - 80)
            )
            wasExpandedWindow = true
        } else {
            canvasFrame = GeometryAdapter.adaptedCardFrame(stored: card.frame.cgRect, usableSize: usable)
            wasExpandedWindow = false
        }

        let appKitX = screenFrame.minX + canvasFrame.minX
        let appKitY = screenFrame.maxY - (canvasFrame.minY + canvasFrame.height)
        return (
            StoredRect(x: appKitX, y: appKitY, width: canvasFrame.width, height: canvasFrame.height),
            wasExpandedWindow
        )
    }

    private func canvasRectFromScreenFrame(_ screenRect: NSRect) -> CGRect {
        let screenFrame = overlayScreenFrame()
        let canvasX = screenRect.minX - screenFrame.minX
        let canvasY = screenFrame.maxY - (screenRect.minY + screenRect.height)
        return CGRect(x: canvasX, y: canvasY, width: screenRect.width, height: screenRect.height)
    }

    private func persistPinnedState(cardId: UUID, state: PinnedCardLocalState?, debounced: Bool = false) {
        let applyNow: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            var override = self.store.localCardOverrides[cardId] ?? CardLocalOverride()
            override.pinnedState = state
            if override.isEmpty {
                self.store.localCardOverrides.removeValue(forKey: cardId)
                self.store.dirtyOverrideCardIds.remove(cardId)
                self.store.deletedOverrideCardIds.insert(cardId)
            } else {
                self.store.localCardOverrides[cardId] = override
                self.store.deletedOverrideCardIds.remove(cardId)
                self.store.dirtyOverrideCardIds.insert(cardId)
            }
            self.store.markDirtyAndScheduleSave(portable: false, local: true)
        }
        debouncedPersistTasks.removeValue(forKey: cardId)?.cancel()
        if debounced {
            debouncedPersistTasks[cardId] = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
                self?.debouncedPersistTasks.removeValue(forKey: cardId)
                applyNow()
            }
        } else {
            applyNow()
        }
    }

    // MARK: - Option-Hover Click-Through Temporary Unlock Monitors (`OQ-FLOW-01`)

    private func refreshClickThroughMonitors() {
        let hasAnyClickThrough = statesByCardId.values.contains(where: \.clickThrough)
        if !hasAnyClickThrough {
            removeFlagsMonitors()
            removeMouseMonitors()
            temporarilyUnlockedCardIds.removeAll()
            return
        }

        guard globalFlagsMonitor == nil else { return }
        // Monitor ONLY `.flagsChanged` persistently; install `.mouseMoved` dynamically ONLY while Option is held!
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleModifierFlagsChanged()
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleModifierFlagsChanged()
            }
            return event
        }
        handleModifierFlagsChanged()
    }

    private func handleModifierFlagsChanged() {
        let optionDown = NSEvent.modifierFlags.contains(.option)
        if optionDown {
            installMouseMonitorsIfNeeded()
        } else {
            removeMouseMonitors()
        }
        evaluateClickThroughUnlock()
    }

    private func installMouseMonitorsIfNeeded() {
        guard globalMouseMonitor == nil else { return }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateClickThroughUnlock()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.evaluateClickThroughUnlock()
            }
            return event
        }
    }

    private func removeFlagsMonitors() {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
    }

    private func removeMouseMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    private func evaluateClickThroughUnlock() {
        let optionDown = NSEvent.modifierFlags.contains(.option)
        let mouse = NSEvent.mouseLocation
        for (cardId, state) in statesByCardId where state.clickThrough {
            guard let panel = panelsByCardId[cardId] else { continue }
            let unlock = ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
                isClickThroughEnabled: true,
                isOptionModifierDown: optionDown,
                mouseLocation: mouse,
                panelFrame: panel.frame
            )
            if unlock {
                if !temporarilyUnlockedCardIds.contains(cardId) {
                    temporarilyUnlockedCardIds.insert(cardId)
                    panel.ignoresMouseEvents = false
                }
            } else {
                if temporarilyUnlockedCardIds.contains(cardId) {
                    temporarilyUnlockedCardIds.remove(cardId)
                    panel.ignoresMouseEvents = true
                }
            }
        }
    }
}

// MARK: - Pinned Card Floating Panel SwiftUI Body

private struct PinnedCardContentView: View {
    let cardId: UUID
    let store: CanvasStore
    let manager: PinnedCardsWindowManager
    @State private var isHovering = false
    @State private var tooltipManager = SummonTooltipManager()
    @Environment(\.resolvedTheme) private var theme

    private var card: Card? { store.cardsById[cardId] }
    private var pinState: PinnedCardLocalState {
        manager.statesByCardId[cardId] ?? PinnedCardLocalState(
            isPinned: true,
            frame: StoredRect(x: 120, y: 120, width: 340, height: 240)
        )
    }

    var body: some View {
        GeometryReader { geo in
            if let card {
                let fgColor = ColorPalette.color(fromHex: card.foregroundColorHex)
                let bgColor = ColorPalette.color(fromHex: card.backgroundColorHex)
                let cornerRadius = min(theme.traits.cardCornerRadius, min(geo.size.width, geo.size.height) * 0.28)
                let isCompact = geo.size.width < 130 || geo.size.height < 82
                let isHeaderOnlyCard = card.cardType == .snippet || card.cardType == .launcher || card.cardType == .macro

                ZStack(alignment: .topLeading) {
                    if isHeaderOnlyCard {
                        pinnedHeaderOnlyCard(
                            card: card,
                            size: geo.size,
                            fgColor: fgColor,
                            bgColor: bgColor,
                            isCompact: isCompact
                        )
                    } else {
                        VStack(spacing: 0) {
                            // Drag header matching the card's own color palette
                            HStack(spacing: 6) {
                                CardTypeCornerBadgeView(
                                    cardType: card.cardType,
                                    foregroundColor: fgColor,
                                    isRunning: store.isCardRunning(card),
                                    runningGlowHex: store.settings.runningGlowColorHex,
                                    compact: true
                                )
                                Text(card.displayShortTitle)
                                    .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                                    .foregroundStyle(fgColor)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                pinnedHeaderControls(card: card, fgColor: fgColor, bgColor: bgColor, compact: isCompact)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(PinnedWindowDragHeaderView())

                            // Live Card Body (zero-restart live TerminalView / BrowserWebView / notes / AI)
                            pinnedBody(for: card, fgColor: fgColor, bgColor: bgColor)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }

                    // Top-right hover controls on header-only pinned cards
                    if isHeaderOnlyCard {
                        HStack(spacing: 4) {
                            CardTypeCornerBadgeView(
                                cardType: card.cardType,
                                foregroundColor: fgColor,
                                isRunning: store.isCardRunning(card),
                                runningGlowHex: store.settings.runningGlowColorHex,
                                compact: isCompact
                            )
                            Spacer(minLength: 4)
                            pinnedHeaderControls(card: card, fgColor: fgColor, bgColor: bgColor, compact: isCompact)
                        }
                        .padding(isCompact ? 5 : 8)
                    }

                    SummonTooltipOverlayHost(manager: tooltipManager, containerSize: geo.size)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .themedCardSurface(
                    backgroundHex: card.backgroundColorHex,
                    cornerRadius: cornerRadius,
                    isHovered: isHovering,
                    isDragging: false,
                    isFocused: false,
                    isJustCopied: false
                )
                .environment(\.summonTooltipManager, tooltipManager)
                .onHover { hovering in
                    isHovering = hovering
                }
            }
        }
    }

    @ViewBuilder
    private func pinnedHeaderControls(card: Card, fgColor: Color, bgColor: Color, compact: Bool) -> some View {
        HStack(spacing: 5) {
            if isHovering && !compact {
                Slider(
                    value: Binding(
                        get: { pinState.opacity },
                        set: { manager.setOpacity(cardId: cardId, opacity: $0) }
                    ),
                    in: 0.30...1.0
                )
                .controlSize(.mini)
                .frame(width: 52)
                .summonTooltip("Card opacity (30–100%)")

                Button {
                    manager.setHideFromCapture(cardId: cardId, hidden: !pinState.hideFromCapture)
                } label: {
                    Image(systemName: pinState.hideFromCapture ? "eye.slash.fill" : "eye")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(pinState.hideFromCapture ? theme.accent : fgColor.opacity(0.85))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(bgColor.opacity(0.82)))
                        .overlay(Circle().strokeBorder(fgColor.opacity(0.20), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .summonTooltip(pinState.hideFromCapture ? "Hidden from screen sharing" : "Hide from screen sharing")

                Button {
                    store.onRequestShowOverlayInteractive?()
                    store.openEditor(for: card.id, pushCurrentToBackStack: false)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(fgColor.opacity(0.90))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(bgColor.opacity(0.82)))
                        .overlay(Circle().strokeBorder(fgColor.opacity(0.20), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .summonTooltip("Edit card")
            }

            Button {
                manager.unpinCard(cardId: cardId)
            } label: {
                Image(systemName: "pin.slash.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fgColor.opacity(0.92))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(bgColor.opacity(0.86)))
                    .overlay(Circle().strokeBorder(fgColor.opacity(0.22), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .summonTooltip("Unpin card", subtitle: "Returns this card to the Summon canvas")
        }
    }

    @ViewBuilder
    private func pinnedHeaderOnlyCard(
        card: Card,
        size: CGSize,
        fgColor: Color,
        bgColor: Color,
        isCompact: Bool
    ) -> some View {
        let actionIcon: String = {
            switch card.cardType {
            case .snippet: return "doc.on.doc.fill"
            case .launcher, .macro: return "play.fill"
            default: return "bolt.fill"
            }
        }()
        let actionLabel: String = {
            switch card.cardType {
            case .snippet: return store.settings.autoPasteEnabled ? "Copy & Paste" : "Copy"
            case .launcher: return "Launch"
            case .macro: return "Run"
            default: return "Activate"
            }
        }()

        ZStack {
            PinnedWindowDragHeaderView {
                store.activateCard(cardId: card.id, allowInactiveProfile: true)
            }

            VStack(spacing: 6) {
                if card.labelMode == .icon, let sym = card.symbolName, SymbolCatalog.isSymbolAvailable(sym) {
                    Image(systemName: sym)
                        .font(.system(size: isCompact ? 18 : 24, weight: .medium))
                        .foregroundStyle(fgColor)
                }
                if card.showTitleOnCard || card.labelMode == .text {
                    Text(card.displayShortTitle)
                        .font(.system(size: isCompact ? 12.5 : 15, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(fgColor)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
            }
            .padding(isCompact ? 10 : 16)
            .allowsHitTesting(false)

            if isHovering {
                ZStack {
                    bgColor.opacity(0.58)
                    HStack(spacing: 6) {
                        Image(systemName: actionIcon)
                            .font(.system(size: isCompact ? 12 : 14, weight: .semibold))
                        if !isCompact {
                            Text(actionLabel)
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .foregroundStyle(fgColor)
                    .padding(.horizontal, isCompact ? 9 : 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(bgColor.opacity(0.92)))
                    .overlay(Capsule().strokeBorder(fgColor.opacity(0.28), lineWidth: 1))
                }
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func pinnedBody(for card: Card, fgColor: Color, bgColor: Color) -> some View {
        switch card.cardType {
        case .terminal:
            #if DIRECT_DISTRIBUTION
            let cfg = store.effectiveTerminalConfig(for: card)
            let session = store.terminalManager.getOrCreateSession(
                for: card,
                workingDirectoryOverride: cfg.effectiveDirectory
            )
            let isRunning = store.isCardRunning(card)
            let glowColor = ColorPalette.color(fromHex: store.settings.runningGlowColorHex)
            EmbeddedTerminalView(
                session: session,
                workingDirectory: cfg.effectiveDirectory,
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
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            #else
            VStack(spacing: 6) {
                Image(systemName: "terminal")
                    .font(.system(size: 18))
                    .foregroundStyle(fgColor.opacity(0.7))
                Text("Live Terminal cards run in Summon Direct.")
                    .font(.system(size: 12))
                    .foregroundStyle(fgColor.opacity(0.75))
            }
            .padding(12)
            #endif

        case .browser:
            let session = store.browserManager.getOrCreateSession(for: card)
            Group {
                if let webView = session.webView {
                    BrowserWebViewContainer(webView: webView)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding([.horizontal, .bottom], 6)
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(card.browserURL)
                            .font(.system(size: 11))
                            .foregroundStyle(fgColor.opacity(0.75))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Load Page") {
                            session.ensureLive(homeURL: card.browserURL)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear {
                        session.ensureLive(homeURL: card.browserURL)
                    }
                }
            }

        case .scratchpad:
            ScratchpadCardBodyView(card: card, store: store, foregroundColor: fgColor)
                .padding(6)

        case .checklist:
            ChecklistCardBodyView(card: card, store: store, foregroundColor: fgColor)
                .padding(6)

        case .fileBoard:
            FileBoardCardBodyView(card: card, store: store, foregroundColor: fgColor, isHostedInPinnedPanel: true)
                .padding(6)

        case .aiTask:
            let runState = store.aiTaskManager.state(for: card.id)
            let payload = card.typePayload.aiTaskPayload ?? AITaskPayload()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    PlatformBrandLogoView(providerId: payload.providerId, size: 15)
                    Text(runState.status.rawValue.capitalized)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(fgColor.opacity(0.78))
                    Spacer()
                    Button("Run") {
                        store.activateCard(cardId: card.id, forceNewAITaskRun: true, allowInactiveProfile: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                ScrollView {
                    Text(runState.lastCompletedMarkdown.isEmpty ? (runState.statusSubtitle.isEmpty ? "Click Run to execute AI Task" : runState.statusSubtitle) : runState.lastCompletedMarkdown)
                        .font(.system(size: 12.5))
                        .foregroundStyle(fgColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(10)

        case .aiChat:
            #if DIRECT_DISTRIBUTION
            let payload = card.typePayload.aiChatPayload ?? AIChatPayload()
            if let session = store.aiQuickChatManager.session(for: card.id) {
                EmbeddedTerminalView(
                    session: session,
                    workingDirectory: payload.workingDirectory,
                    isDark: true,
                    insetX: 8,
                    insetY: 6,
                    autoStartShellIfStopped: false
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            } else {
                VStack(spacing: 8) {
                    PlatformBrandLogoView(providerId: payload.providerId, size: 22)
                    Text("AI Quick Chat is closed.")
                        .font(.system(size: 12))
                        .foregroundStyle(fgColor.opacity(0.78))
                    Button("Start Chat") {
                        store.activateCard(cardId: card.id, allowInactiveProfile: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
            }
            #else
            Text("Interactive AI Quick Chat requires Summon Direct.")
                .font(.system(size: 12))
                .foregroundStyle(fgColor.opacity(0.78))
                .padding(12)
            #endif

        default:
            EmptyView()
        }
    }
}

private struct PinnedWindowDragHeaderView: NSViewRepresentable {
    var onClick: (() -> Void)? = nil

    final class DragNSView: NSView {
        var onClick: (() -> Void)?

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if onClick == nil {
                window.performDrag(with: event)
                return
            }
            let start = NSEvent.mouseLocation
            var didDrag = false
            while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                if next.type == .leftMouseUp {
                    break
                }
                let cur = NSEvent.mouseLocation
                if hypot(cur.x - start.x, cur.y - start.y) >= 4 {
                    didDrag = true
                    window.performDrag(with: next)
                    break
                }
            }
            if !didDrag {
                onClick?()
            }
        }
    }

    func makeNSView(context: Context) -> DragNSView {
        let view = DragNSView()
        view.onClick = onClick
        return view
    }

    func updateNSView(_ nsView: DragNSView, context: Context) {
        nsView.onClick = onClick
    }
}

private struct BrowserWebViewContainer: NSViewRepresentable {
    let webView: NSView
    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        attach(webView, to: host)
        return host
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        if webView.superview !== nsView {
            attach(webView, to: nsView)
        }
    }
    private func attach(_ child: NSView, to host: NSView) {
        child.removeFromSuperview()
        child.frame = host.bounds
        child.autoresizingMask = [.width, .height]
        host.addSubview(child)
    }
}
