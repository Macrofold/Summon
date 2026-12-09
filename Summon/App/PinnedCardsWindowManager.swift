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
    public private(set) var focusedPinnedCardId: UUID? = nil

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
        // CRITICAL: Set `isFloatingPanel = true` BEFORE setting `panel.level` — in AppKit, assigning
        // `isFloatingPanel = true` resets `level` back to `.floating`, which would hide pinned cards behind OverlayPanel!
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .ignoresCycle]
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
        .applyAppTheme(store: store, cardId: cardId)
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
        panel.invalidateShadow()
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
        if focusedPinnedCardId == cardId {
            focusedPinnedCardId = nil
        }
        if let panel = panelsByCardId.removeValue(forKey: cardId) {
            let finalScreenFrame = panel.frame
            panel.orderOut(nil)
            panel.close()
            panel.delegate = nil
            panel.contentView = nil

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

    /// Re-asserts all visible pinned card panels cleanly above Summon's full-screen overlay whenever Summon opens
    /// (unless an overlay Card Editor or modal is currently in front, in which case pinned panels step behind it).
    public func bringPinnedPanelsToFront() {
        let shouldStepBehind = store.isOverlayVisible && (store.hasActiveEditor || store.hasActiveModalOrPopover)
        syncPinnedPanelLevels(overlayHasFrontModalOrEditor: shouldStepBehind)
    }

    /// Keeps pinned panels above the desktop & canvas (`floating + 2`) during normal use, and steps them cleanly
    /// behind `OverlayPanel` (`floating - 1`) while an overlay Card Editor or modal is open so nothing obscures it.
    public func syncPinnedPanelLevels(overlayHasFrontModalOrEditor: Bool) {
        let targetLevel = NSWindow.Level(
            rawValue: overlayHasFrontModalOrEditor
                ? NSWindow.Level.floating.rawValue - 1
                : NSWindow.Level.floating.rawValue + 2
        )
        for panel in panelsByCardId.values where panel.isVisible {
            if panel.level != targetLevel {
                panel.level = targetLevel
            }
            if !overlayHasFrontModalOrEditor {
                panel.orderFrontRegardless()
            }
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

    // MARK: - NSWindowDelegate (Persist Move, Resize & Focus State)

    public func windowDidBecomeKey(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        if focusedPinnedCardId != cardId {
            focusedPinnedCardId = cardId
        }
    }

    public func windowDidResignKey(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        if focusedPinnedCardId == cardId {
            focusedPinnedCardId = nil
        }
    }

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
                  (store.aiTaskManager.openResultWindowCardId == card.id || store.aiQuickChatManager.expandedCardId == card.id) {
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
            self.store.setPinnedCardLocalState(cardId: cardId, state: state)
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

// MARK: - Pinned Card Floating Panel SwiftUI Body (1:1 Visual Parity with DedicatedCardView)

/// Lightweight floating non-activating tooltip window so hover tooltips on pinned cards NEVER get clipped
/// by the pinned card's `NSPanel` frame!
@MainActor
private final class PinnedFloatingTooltipPanelController {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<AnyView>?
    private weak var hostWindow: NSWindow?

    func attach(to window: NSWindow?) {
        hostWindow = window
    }

    func update(payload: SummonTooltipPayload?, theme: ResolvedTheme) {
        guard let payload, let hostWindow, let contentView = hostWindow.contentView else {
            hide()
            return
        }
        // Convert top-left content coordinates into AppKit screen coordinates
        let contentHeight = contentView.bounds.height
        let anchorAppKitY = contentHeight - payload.anchorRect.maxY
        let anchorInWindow = NSRect(
            x: payload.anchorRect.minX,
            y: anchorAppKitY,
            width: payload.anchorRect.width,
            height: payload.anchorRect.height
        )
        let anchorOnScreen = hostWindow.convertToScreen(anchorInWindow)

        let tipRoot = AnyView(
            SummonTooltipBubbleContent(
                title: payload.title,
                subtitle: payload.subtitle,
                tags: payload.tags,
                maxWidth: 260,
                includeShadow: false
            )
            .environment(\.resolvedTheme, theme)
        )

        let hosting: NSHostingView<AnyView>
        if let existingHosting = hostingView {
            existingHosting.rootView = tipRoot
            hosting = existingHosting
        } else {
            let createdHosting = NSHostingView(rootView: tipRoot)
            hostingView = createdHosting
            hosting = createdHosting
        }
        let fitting = hosting.fittingSize
        let size = NSSize(width: min(270, max(64, ceil(fitting.width))), height: max(28, ceil(fitting.height)))
        let screenFrame = hostWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let gap: CGFloat = 6

        var originX = anchorOnScreen.midX - size.width / 2
        originX = max(screenFrame.minX + 8, min(screenFrame.maxX - size.width - 8, originX))
        var originY = anchorOnScreen.maxY + gap
        if originY + size.height > screenFrame.maxY - 8 {
            originY = max(screenFrame.minY + 8, anchorOnScreen.minY - size.height - gap)
        }

        let targetFrame = NSRect(origin: NSPoint(x: originX, y: originY), size: size)
        let tipPanel: NSPanel
        if let existing = panel {
            tipPanel = existing
        } else {
            let created = NSPanel(
                contentRect: targetFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            // Set `isFloatingPanel = true` BEFORE `level` so AppKit does not reset `level` back to `.floating`!
            created.isFloatingPanel = true
            created.level = NSWindow.Level(rawValue: hostWindow.level.rawValue + 2)
            created.hidesOnDeactivate = false
            created.ignoresMouseEvents = true
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = true
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            created.contentView = hosting
            panel = created
            tipPanel = created
        }

        hosting.frame = NSRect(origin: .zero, size: size)
        tipPanel.setFrame(targetFrame, display: true)
        tipPanel.invalidateShadow()
        tipPanel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    deinit {
        let p = panel
        Task { @MainActor in p?.close() }
    }
}

private struct PinnedHostWindowBridge: NSViewRepresentable {
    let onWindowAttached: (NSWindow?) -> Void

    func makeNSView(context: Context) -> BridgeNSView {
        let v = BridgeNSView()
        v.onWindowAttached = onWindowAttached
        return v
    }

    func updateNSView(_ nsView: BridgeNSView, context: Context) {
        nsView.onWindowAttached = onWindowAttached
        onWindowAttached(nsView.window)
    }

    final class BridgeNSView: NSView {
        var onWindowAttached: ((NSWindow?) -> Void)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindowAttached?(window)
        }
    }
}

private struct PinnedCardContentView: View {
    let cardId: UUID
    let store: CanvasStore
    let manager: PinnedCardsWindowManager
    @State private var isHovering = false
    @State private var isEditingTitle = false
    @State private var tooltipManager = SummonTooltipManager()
    @State private var tooltipWindow = PinnedFloatingTooltipPanelController()
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var card: Card? { store.cardsById[cardId] }
    private var pinState: PinnedCardLocalState {
        manager.statesByCardId[cardId] ?? PinnedCardLocalState(
            isPinned: true,
            frame: StoredRect(x: 120, y: 120, width: 340, height: 240)
        )
    }

    private func cardAIProviderId(for card: Card) -> String? {
        switch card.cardType {
        case .aiTask:
            return card.typePayload.aiTaskPayload?.providerId ?? "agent:claude-code"
        case .aiChat:
            return card.typePayload.aiChatPayload?.providerId ?? "agent:claude-code"
        default:
            return nil
        }
    }

    var body: some View {
        GeometryReader { geo in
            if let card {
                let cardAppearance = store.resolvedCardAppearance(for: card, colorScheme: theme.colorScheme)
                let fgColor = cardAppearance.foregroundColor
                let bgColor = cardAppearance.backgroundColor
                let cornerRadius = min(cardAppearance.cornerRadius, min(geo.size.width, geo.size.height) * 0.28)
                let isCompact = geo.size.width < 118 || geo.size.height < 78
                let isHeaderOnlyCard = card.cardType == .snippet || card.cardType == .launcher || card.cardType == .macro
                let isRunning = store.isCardRunning(card)
                let isPanelFocused = (manager.focusedPinnedCardId == card.id)
                let allowsBlankTitle = true

                ZStack(alignment: .topLeading) {
                    // 1. Exact 1:1 visual body matching DedicatedCardView inside Summon
                    Group {
                        if isHeaderOnlyCard {
                            pinnedHeaderOnlyCard(
                                card: card,
                                size: geo.size,
                                fgColor: fgColor,
                                bgColor: bgColor,
                                cornerRadius: cornerRadius,
                                isRunning: isRunning,
                                isCompact: isCompact
                            )
                        } else {
                            let hasTitle = !card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            VStack(alignment: .leading, spacing: 0) {
                                // Top Lumen drag bar clearing `[Icon] TYPE` & right controls (23pt + 8pt top padding)
                                PinnedWindowDragHeaderView()
                                    .frame(height: isCompact ? 28 : 34)

                                // Only show title row when a title exists or user is actively editing it (no hover layout shift!)
                                if hasTitle || isEditingTitle {
                                    InlineEditableCardTitleView(
                                        title: card.title,
                                        placeholder: "Add title…",
                                        foregroundColor: fgColor,
                                        font: LumenFontRegistry.displayFont(size: 14, traits: cardAppearance.typographyTraits),
                                        alignment: .leading,
                                        lineLimit: 1,
                                        maxFieldWidth: max(80, geo.size.width - 28),
                                        isParentHeaderHovered: isHovering,
                                        showEmptyHintOnHover: false,
                                        allowEmptyCommit: allowsBlankTitle,
                                        opacityWhenIdle: isPanelFocused ? 1.0 : 0.90,
                                        isEditing: $isEditingTitle,
                                        onCommit: { store.updateCardTitle(cardId: card.id, rawInput: $0) }
                                    )
                                    .padding(.horizontal, LumenTokens.spaceCard)
                                    .padding(.bottom, 5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                Divider().overlay(fgColor.opacity(0.10))

                                pinnedBody(for: card, fgColor: fgColor, bgColor: bgColor)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    // NSPanel provides the native WindowServer drop shadow; disable inner SwiftUI shadow so it never clips!
                    .themedCardSurface(
                        backgroundHex: cardAppearance.backgroundColorHex,
                        cornerRadius: cornerRadius,
                        isHovered: isHovering,
                        isDragging: false,
                        isFocused: isPanelFocused,
                        isJustCopied: store.flashedCardId == card.id,
                        includeShadow: false,
                        appearance: cardAppearance
                    )

                    // 2. Unified Top Header Strip: Left Type Badge + Pinned Tag + Hover "Add title" | Spacer | Right Controls
                    let showLumenTypeHeader = !isCompact && geo.size.width >= 158
                    let effectiveIconColor = cardAppearance.accentColor
                    HStack(spacing: 4) {
                        HStack(spacing: 5) {
                            CardTypeCornerBadgeView(
                                cardType: card.cardType,
                                foregroundColor: fgColor,
                                isRunning: isRunning,
                                runningGlowHex: store.themeSettings(forProfileId: card.profileId).runningGlowColorHex,
                                isFocused: isPanelFocused || isHovering,
                                compact: isCompact,
                                showTypeLabel: showLumenTypeHeader,
                                iconAccentColor: effectiveIconColor
                            )
                            if let aiProviderId = cardAIProviderId(for: card) {
                                PlatformBrandLogoView(providerId: aiProviderId, size: isCompact ? 14 : 15)
                                    .opacity((isPanelFocused || isHovering) ? 1.0 : 0.78)
                            }
                            if isHovering && !isEditingTitle && !isCompact
                                && card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                && geo.size.width >= 210 {
                                Button {
                                    isEditingTitle = true
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 8.5, weight: .semibold))
                                        Text("Add title")
                                            .font(LumenFontRegistry.uiFont(size: 10, weight: .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(fgColor.opacity(0.75))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(fgColor.opacity(0.08)))
                                    .overlay(Capsule().strokeBorder(fgColor.opacity(0.14), lineWidth: 0.75))
                                }
                                .buttonStyle(.plain)
                                .fixedSize(horizontal: true, vertical: false)
                                .summonTooltip("Add a title to this card")
                            }
                        }
                        .layoutPriority(0)

                        Spacer(minLength: 4)

                        if !isEditingTitle {
                            HStack(spacing: 5) {
                                pinnedHeaderControls(
                                    card: card,
                                    fgColor: fgColor,
                                    bgColor: bgColor,
                                    iconAccent: effectiveIconColor,
                                    showSecondaryControls: isHovering,
                                    isCompact: isCompact
                                )
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        }
                    }
                    .frame(minHeight: isCompact ? 20 : 23)
                    .padding(.top, isCompact ? 5 : 8)
                    .padding(.leading, isCompact ? 5 : LumenTokens.spaceCard)
                    .padding(.trailing, isCompact ? 5 : 8)
                    .frame(width: geo.size.width, alignment: .topLeading)
                }
                .background(PinnedHostWindowBridge { win in tooltipWindow.attach(to: win) })
                .frame(width: geo.size.width, height: geo.size.height)
                .environment(\.summonTooltipManager, tooltipManager)
                .onChange(of: tooltipManager.activeTooltip) { _, payload in
                    tooltipWindow.update(payload: payload, theme: theme)
                }
                .onDisappear {
                    tooltipWindow.hide()
                }
                .onHover { hovering in
                    isHovering = hovering
                    if !hovering {
                        tooltipManager.hideAll()
                    }
                }
                .contextMenu {
                    Button {
                        manager.unpinCard(cardId: cardId)
                    } label: {
                        Label("Unpin from Desktop", systemImage: "pin.slash")
                    }

                    Button {
                        isEditingTitle = true
                    } label: {
                        Label(
                            card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Add Title" : "Rename",
                            systemImage: "pencil"
                        )
                    }

                    Button {
                        store.onRequestShowOverlayInteractive?()
                        store.openEditor(for: card.id, pushCurrentToBackStack: false, allowProfileSwitch: true)
                    } label: {
                        Label("Edit Card…", systemImage: "slider.horizontal.3")
                    }

                    Divider()

                    Menu("Opacity (\(Int(round(pinState.opacity * 100)))%)") {
                        ForEach([1.0, 0.85, 0.70, 0.55, 0.40], id: \.self) { level in
                            Button {
                                manager.setOpacity(cardId: cardId, opacity: level)
                            } label: {
                                Text("\(Int(round(level * 100)))%")
                            }
                        }
                    }

                    Button {
                        manager.setHideFromCapture(cardId: cardId, hidden: !pinState.hideFromCapture)
                    } label: {
                        Label(
                            pinState.hideFromCapture ? "Show in Screen Sharing" : "Hide from Screen Sharing",
                            systemImage: pinState.hideFromCapture ? "eye" : "eye.slash"
                        )
                    }

                    Divider()

                    Button(role: .destructive) {
                        manager.unpinCard(cardId: cardId)
                        store.onRequestShowOverlayInteractive?()
                        store.requestDeleteCard(cardId: card.id)
                    } label: {
                        Label("Delete Card", systemImage: "trash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pinnedHeaderControls(
        card: Card,
        fgColor: Color,
        bgColor: Color,
        iconAccent: Color,
        showSecondaryControls: Bool,
        isCompact: Bool
    ) -> some View {
        let size: CGFloat = isCompact ? 20 : 23
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
        HStack(spacing: 5) {
            if showSecondaryControls {
                Button {
                    store.onRequestShowOverlayInteractive?()
                    store.openEditor(for: card.id, pushCurrentToBackStack: false, allowProfileSwitch: true)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                        .foregroundStyle(fgColor.opacity(0.88))
                        .frame(width: size, height: size)
                        .background(shape.fill(bgColor.opacity(0.94)))
                        .overlay(shape.strokeBorder(fgColor.opacity(0.18), lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .summonTooltip(
                    card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Edit \(card.cardType.displayName)"
                        : "Edit “\(card.title)”"
                )
            }

            // Always-visible activated pin icon indicating pinned state; click to unpin directly.
            Button {
                manager.unpinCard(cardId: cardId)
            } label: {
                Image(systemName: "pin.fill")
                    .font(.system(size: isCompact ? 9.5 : 10.5, weight: .semibold))
                    .foregroundStyle(iconAccent)
                    .frame(width: size, height: size)
                    .background(shape.fill(iconAccent.opacity(0.14)))
                    .overlay(shape.strokeBorder(iconAccent.opacity(0.45), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.06), radius: 2, y: 1)
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .summonTooltip("Pinned — click to unpin", subtitle: "Returns this card to the Summon canvas")
        }
    }

    @ViewBuilder
    private func pinnedHeaderOnlyCard(
        card: Card,
        size: CGSize,
        fgColor: Color,
        bgColor: Color,
        cornerRadius: CGFloat,
        isRunning: Bool,
        isCompact: Bool
    ) -> some View {
        let actionIcon: String = {
            switch card.cardType {
            case .snippet: return "doc.on.doc"
            case .launcher, .macro: return "play.fill"
            default: return "bolt.fill"
            }
        }()
        let actionLabel: String = {
            switch card.cardType {
            case .snippet: return "Copy"
            case .launcher: return "Launch"
            case .macro: return "Run"
            default: return "Activate"
            }
        }()
        let usesStructuredFace = CardHeaderOnlyContentView.usesStructuredFace(
            for: card,
            size: size,
            isCompact: isCompact,
            store: store
        )

        ZStack(alignment: .topLeading) {
            if usesStructuredFace {
                // Drag the pinned window from anywhere outside the interactive well/title
                PinnedWindowDragHeaderView()

                CardHeaderOnlyContentView(
                    card: card,
                    size: size,
                    fgColor: fgColor,
                    isCompact: isCompact,
                    store: store,
                    isParentCardHovered: isHovering,
                    isRunning: isRunning,
                    isJustCopied: store.flashedCardId == card.id,
                    useNativeWindowDrag: true,
                    isEditingTitle: $isEditingTitle,
                    onCommitTitle: { store.updateCardTitle(cardId: card.id, rawInput: $0) },
                    onPrimaryAction: {
                        store.activateCard(
                            cardId: card.id,
                            skipAutoPaste: NSEvent.modifierFlags.contains(.option),
                            allowInactiveProfile: true
                        )
                    },
                    onOpenEditor: {
                        store.onRequestShowOverlayInteractive?()
                        store.openEditor(for: card.id, pushCurrentToBackStack: false, allowProfileSwitch: true)
                    }
                )
            } else if isEditingTitle {
                VStack {
                    Spacer()
                    InlineEditableCardTitleView(
                        title: card.title,
                        placeholder: "Card title…",
                        foregroundColor: fgColor,
                        font: .system(size: isCompact ? 12.5 : 14.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign),
                        alignment: .center,
                        lineLimit: 1,
                        maxFieldWidth: max(80, size.width - 32),
                        isParentHeaderHovered: true,
                        showEmptyHintOnHover: false,
                        allowEmptyCommit: true,
                        isEditing: $isEditingTitle,
                        onCommit: { store.updateCardTitle(cardId: card.id, rawInput: $0) }
                    )
                    Spacer()
                }
                .frame(width: size.width, height: size.height)
            } else {
                PinnedWindowDragHeaderView {
                    store.activateCard(
                        cardId: card.id,
                        skipAutoPaste: NSEvent.modifierFlags.contains(.option),
                        allowInactiveProfile: true
                    )
                }

                CardHeaderOnlyContentView(
                    card: card,
                    size: size,
                    fgColor: fgColor,
                    isCompact: isCompact,
                    store: store
                )
                .frame(width: size.width, height: size.height, alignment: .center)
                .allowsHitTesting(false)

                CardHoverActionVeil(
                    symbol: actionIcon,
                    label: actionLabel,
                    foregroundColor: fgColor,
                    backgroundColor: bgColor,
                    cornerRadius: cornerRadius,
                    isCompact: true
                )
                .opacity(isHovering ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovering)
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
            let glowColor = ColorPalette.color(fromHex: store.themeSettings(forProfileId: card.profileId).runningGlowColorHex)
            EmbeddedTerminalView(
                session: session,
                workingDirectory: cfg.effectiveDirectory,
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
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Button { session.goBack() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!session.canGoBack)
                    .opacity(session.canGoBack ? 0.85 : 0.35)
                    .summonTooltip("Back")

                    Button { session.goForward() } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!session.canGoForward)
                    .opacity(session.canGoForward ? 0.85 : 0.35)
                    .summonTooltip("Forward")

                    Button { session.reloadOrStop() } label: {
                        Image(systemName: session.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(0.85)
                    .summonTooltip(session.isLoading ? "Stop" : "Reload")

                    Text(session.currentURLString.isEmpty ? card.browserURL : session.currentURLString)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(fgColor.opacity(0.68))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(fgColor.opacity(0.06)))

                    Button {
                        session.openCurrentURLInSystemBrowser(fallbackHomeURL: card.browserURL)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 20, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(0.8)
                    .summonTooltip("Open in default browser")
                }
                .foregroundStyle(fgColor)
                .padding(.horizontal, 8)
                .padding(.top, 2)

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
                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear {
                        session.ensureLive(homeURL: card.browserURL)
                    }
                }
            }

        case .scratchpad:
            ScratchpadCardBodyView(card: card, store: store, foregroundColor: fgColor, showPermanentToolbar: false)

        case .checklist:
            ChecklistCardBodyView(card: card, store: store, foregroundColor: fgColor)

        case .fileBoard:
            FileBoardCardBodyView(card: card, store: store, foregroundColor: fgColor, isHostedInPinnedPanel: true)

        case .aiTask, .aiChat:
            PinnedAIChatCardBodyView(card: card, store: store, foregroundColor: fgColor)

        default:
            EmptyView()
        }
    }
}

/// Compact pinned desktop body shared by both pinned `AI Task` and `AI Chat` cards.
private struct PinnedAIChatCardBodyView: View {
    let card: Card
    let store: CanvasStore
    let foregroundColor: Color

    @State private var quickReply: String = ""
    @Environment(\.resolvedTheme) private var theme

    private var payload: AITaskPayload {
        AITaskSessionManager.unifiedPayload(for: card)
    }

    private var runState: AITaskRunState {
        store.aiTaskManager.state(for: card.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(runState.statusSubtitle.isEmpty ? runState.status.rawValue.capitalized : runState.statusSubtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(foregroundColor.opacity(0.78))
                    .lineLimit(1)
                Spacer()
                if runState.status == .running || runState.status == .needsInput {
                    Button("Stop") {
                        store.aiTaskManager.stopRun(cardId: card.id)
                    }
                    .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                } else if card.cardType == .aiTask {
                    Button("Run") {
                        store.activateCard(cardId: card.id, forceNewAITaskRun: true, allowInactiveProfile: true)
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let errorText = runState.errorMessage, !errorText.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(errorText)
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(foregroundColor)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.orange.opacity(0.14)))
                    }

                    let latestText = runState.messages.last(where: { $0.role == "assistant" && !$0.markdown.isEmpty })?.markdown
                        ?? runState.lastCompletedMarkdown
                    if !latestText.isEmpty {
                        SummonMarkdownView(
                            markdown: latestText,
                            foregroundColor: foregroundColor,
                            accentColor: theme.iconAccent,
                            fontSize: 12,
                            showCodeBlockHeaders: false
                        )
                    } else if runState.errorMessage == nil {
                        Text(card.cardType == .aiChat ? "Type below to chat right from your desktop…" : "Click Run or ask a question below…")
                            .font(LumenFontRegistry.uiFont(size: 12))
                            .foregroundStyle(foregroundColor.opacity(0.58))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            // Bottom approval dock on pinned card too
            if let approval = runState.pendingApprovals.first {
                let pendingCount = runState.pendingApprovals.count
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                        Text(pendingCount > 1 ? "\(approval.toolName) (1 of \(pendingCount))" : approval.toolName)
                            .font(LumenFontRegistry.uiFont(size: 10.5, weight: .semibold))
                            .foregroundStyle(foregroundColor)
                            .lineLimit(1)
                        Spacer()
                        Button("Deny") {
                            store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: false)
                        }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        Button("Approve") {
                            store.aiTaskManager.respondToApproval(cardId: card.id, requestId: approval.id, allow: true)
                        }
                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                        if pendingCount > 1 {
                            Button("All (\(pendingCount))") {
                                store.aiTaskManager.respondToAllApprovals(cardId: card.id, allow: true)
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        }
                    }
                    Text(approval.formattedSummary)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                        .lineLimit(2)
                }
                .padding(7)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.orange.opacity(0.14)))
            }

            HStack(spacing: 6) {
                TextField("Message…", text: $quickReply)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(foregroundColor)
                    .disabled(runState.status == .running || runState.status == .needsInput)
                    .onSubmit { sendPinnedReply() }
                Button {
                    sendPinnedReply()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(quickReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? foregroundColor.opacity(0.35) : theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(quickReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || runState.status == .running || runState.status == .needsInput)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(foregroundColor.opacity(0.06)))
        }
        .padding(10)
    }

    private func sendPinnedReply() {
        let trimmed = quickReply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        quickReply = ""
        let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
        store.aiTaskManager.sendFollowUp(card: card, text: trimmed, workingDirectoryOverride: dirOverride)
    }
}

struct PinnedWindowDragHeaderView: NSViewRepresentable {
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
        // Use Auto Layout constraints consistently with `EmbeddedWebViewBridge` so pinning an already-expanded
        // Browser card never leaves `translatesAutoresizingMaskIntoConstraints = false` fighting `autoresizingMask`.
        child.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            child.topAnchor.constraint(equalTo: host.topAnchor),
            child.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
    }
}
