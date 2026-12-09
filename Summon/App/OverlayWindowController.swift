import Foundation
import AppKit
import SwiftUI
import WebKit
import QuickLookUI

/// Explicit 4-state Hold-to-Peek overlay interaction state machine (`EXP08a`, `EXP-W1-PEEK-FOCUS`).
/// Purely testable without live WindowServer focus events so zero-focus-theft invariants are unit-verified.
public enum OverlayInteractionState: Equatable, Sendable {
    case hidden
    case pendingTapOrPeek
    case peeking
    case interactive

    public var isVisible: Bool { self != .hidden }
}

public enum OverlayStateTransitionAction: Equatable, Sendable {
    case showNonKey(peekingImmediately: Bool)
    case showInteractiveKey
    case promoteToInteractiveKey
    case enterPeekingHUD
    case hideOverlay(restorePreviousApp: Bool, fastPeekFade: Bool)
    case ignore
}

public struct OverlayPeekStateMachine: Sendable {
    public private(set) var state: OverlayInteractionState = .hidden

    public init() {}

    public mutating func handleMainHotKeyPressed(holdToPeekEnabled: Bool) -> OverlayStateTransitionAction {
        switch state {
        case .hidden:
            if holdToPeekEnabled {
                state = .pendingTapOrPeek
                return .showNonKey(peekingImmediately: false)
            } else {
                state = .interactive
                return .showInteractiveKey
            }
        case .interactive:
            state = .hidden
            return .hideOverlay(restorePreviousApp: true, fastPeekFade: false)
        case .peeking, .pendingTapOrPeek:
            state = .hidden
            return .hideOverlay(restorePreviousApp: false, fastPeekFade: true)
        }
    }

    public mutating func handleHoldThresholdElapsed() -> OverlayStateTransitionAction {
        guard state == .pendingTapOrPeek else { return .ignore }
        state = .peeking
        return .enterPeekingHUD
    }

    public mutating func handleMainHotKeyReleased() -> OverlayStateTransitionAction {
        switch state {
        case .pendingTapOrPeek:
            state = .interactive
            return .promoteToInteractiveKey
        case .peeking:
            state = .hidden
            return .hideOverlay(restorePreviousApp: false, fastPeekFade: true)
        case .hidden, .interactive:
            return .ignore
        }
    }

    public mutating func handleDedicatedPeekPressed() -> OverlayStateTransitionAction {
        guard state == .hidden else { return .ignore }
        state = .peeking
        return .showNonKey(peekingImmediately: true)
    }

    public mutating func handleDedicatedPeekReleased() -> OverlayStateTransitionAction {
        guard state == .peeking else { return .ignore }
        state = .hidden
        return .hideOverlay(restorePreviousApp: false, fastPeekFade: true)
    }

    public mutating func handleUserInteractionPromotion() -> OverlayStateTransitionAction {
        guard state == .peeking || state == .pendingTapOrPeek else { return .ignore }
        state = .interactive
        return .promoteToInteractiveKey
    }

    public mutating func forceInteractiveShown() {
        state = .interactive
    }

    public mutating func forceHidden() {
        state = .hidden
    }
}

/// Passive zero-hit-test first-responder sink mounted inside `OverlayPanel`.
/// Prevents AppKit / SwiftUI from auto-focusing the first `.focusable` card whenever the panel becomes key,
/// eliminating the brief auto-selection & hover-description flash on Summon open.
private final class CanvasFocusSinkNSView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Borderless non-activating floating NSPanel configured to appear over full-screen Spaces and Stage Manager
/// without switching Spaces or stealing activation from the underlying app (§4.1, §4.3).
final class OverlayPanel: NSPanel {
    private struct FocusRegionEntry {
        weak var view: NSView?
        var surface: OverlayFocusedSurface
        var layerPriority: Int
        var subOrder: Int
    }

    var onEscapePressed: (() -> Bool)?
    var onMouseDownInsidePanel: (() -> Void)?
    /// Called on every mouse-down inside the panel with the topmost hit surface; returns `true` if focus changed.
    var onMouseDownSurfaceDetected: ((OverlayFocusedSurface) -> Bool)?

    private var focusRegions: [UUID: FocusRegionEntry] = [:]
    private weak var focusSinkView: CanvasFocusSinkNSView?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Prevent AppKit from silently clamping or shrinking the full-screen overlay when moving across displays,
    // full-screen Spaces, Stage Manager strips, or auto-hiding menu bars/Docks.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func installCanvasFocusSink() {
        guard let host = contentView else { return }
        if let existing = focusSinkView, existing.superview === host {
            initialFirstResponder = existing
            return
        }
        let sink = CanvasFocusSinkNSView(frame: .zero)
        host.addSubview(sink)
        focusSinkView = sink
        autorecalculatesKeyViewLoop = false
        initialFirstResponder = sink
    }

    func resetFocusToCanvasSink() {
        if let sink = focusSinkView, sink.window === self {
            makeFirstResponder(sink)
        } else {
            makeFirstResponder(nil)
        }
    }

    func registerFocusRegion(
        id: UUID,
        view: NSView,
        surface: OverlayFocusedSurface,
        layerPriority: Int,
        subOrder: Int
    ) {
        focusRegions[id] = FocusRegionEntry(
            view: view,
            surface: surface,
            layerPriority: layerPriority,
            subOrder: subOrder
        )
    }

    func unregisterFocusRegion(id: UUID) {
        focusRegions.removeValue(forKey: id)
    }

    func resolveTopmostSurface(atWindowPoint point: NSPoint) -> OverlayFocusedSurface {
        var best: (surface: OverlayFocusedSurface, layer: Int, sub: Int)?
        var deadIds: [UUID] = []

        for (id, entry) in focusRegions {
            guard let view = entry.view else {
                deadIds.append(id)
                continue
            }
            guard view.window === self,
                  !view.isHiddenOrHasHiddenAncestor,
                  view.bounds.width > 0,
                  view.bounds.height > 0 else {
                continue
            }
            let localPoint = view.convert(point, from: nil)
            if view.bounds.contains(localPoint) {
                if let current = best {
                    if entry.layerPriority > current.layer
                        || (entry.layerPriority == current.layer && entry.subOrder > current.sub) {
                        best = (entry.surface, entry.layerPriority, entry.subOrder)
                    }
                } else {
                    best = (entry.surface, entry.layerPriority, entry.subOrder)
                }
            }
        }

        for id in deadIds {
            focusRegions.removeValue(forKey: id)
        }
        return best?.surface ?? .none
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            onMouseDownInsidePanel?()
            let hitSurface = resolveTopmostSurface(atWindowPoint: event.locationInWindow)
            if onMouseDownSurfaceDetected?(hitSurface) == true {
                // Resign embedded first responder (e.g. WKWebView / NSTextField / SwiftTerm) from the
                // previous surface onto the passive canvas sink; if the click targets a control in the new surface, super.sendEvent promotes it.
                resetFocusToCanvasSink()
            }
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) {
        // When focused inside an embedded terminal, let the terminal handle Escape (e.g. vim, claude)
        if TerminalSession.isTerminalView(firstResponder) {
            return
        }
        if let onEscapePressed, onEscapePressed() {
            return
        }
        super.cancelOperation(sender)
    }
}

/// Manages overlay presentation, `550 ms` zero-focus-theft Hold-to-Peek, pre-paint App Auto-Profile Switching,
/// `⌘K` Quick-Jump & `⌘1`–`⌘9` profile hotkeys, instant 0 ms show/dismiss, Shift tracking, and focus restoration (§4, `EXP08a`).
@MainActor
final class OverlayWindowController: NSObject, NSWindowDelegate {
    private let store: CanvasStore
    private var panel: OverlayPanel?
    private var previousFrontmostApp: NSRunningApplication?
    nonisolated(unsafe) private var workspaceObserver: NSObjectProtocol?
    nonisolated(unsafe) private var screenParamsObserver: NSObjectProtocol?
    nonisolated(unsafe) private var spaceChangeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var flagsMonitor: Any?
    nonisolated(unsafe) private var globalFlagsMonitor: Any?
    nonisolated(unsafe) private var keyMonitor: Any?
    private var isAnimatingOut = false
    private var isOutwardFileDragActive = false
    private var hasCompletedInitialPaint = false
    private var stateMachine = OverlayPeekStateMachine()
    private var holdTimerTask: Task<Void, Never>?
    private var lastShownAt: ContinuousClock.Instant?
    private var hasPromptedAccessibilityThisSession = false

    /// Called when the user invokes Settings from inside the overlay or menu.
    var onOpenSettings: (() -> Void)?
    /// Called immediately after the overlay panel is shown so pinned card panels stay ordered above it.
    var onOverlayDidShow: (() -> Void)?

    init(store: CanvasStore) {
        self.store = store
        super.init()

        // Bind context-guarded copy confirmation dismissal (§12.2, A41)
        store.onCopyConfirmedShouldDismiss = { [weak self] originatingToken, originatingProfileId, skipAutoPaste in
            guard let self else { return }
            let shouldAutoPaste = !skipAutoPaste && AutoPasteService.isSupportedInBuild && self.store.settings.autoPasteEnabled
            self.dismissOverlayIfMatching(
                invocationToken: originatingToken,
                profileId: originatingProfileId,
                restorePreviousApp: true,
                autoPasteAfterRestore: shouldAutoPaste
            )
        }

        // Safe outward File Board drag (`EXP04`, `EXP-W3-FILE-DRAG`): hide immediately (alpha 0 + click-through)
        // while keeping panel ordered-in until OS drag finishes so the underlying drop target accepts the file!
        store.onFadeOverlayForFileDrag = { [weak self] in
            guard let self, let panel = self.panel else { return }
            self.isOutwardFileDragActive = true
            panel.ignoresMouseEvents = true
            panel.alphaValue = 0.0
        }

        store.onFinishOverlayFileDrag = { [weak self] shouldHideOverlay in
            guard let self else { return }
            self.isOutwardFileDragActive = false
            self.panel?.ignoresMouseEvents = false
            if shouldHideOverlay {
                self.hideOverlay(restorePreviousApp: false)
            } else if let panel = self.panel, self.stateMachine.state.isVisible {
                panel.alphaValue = 1.0
            }
        }

        store.onDismissOverlayForLaunch = { [weak self] in
            self?.hideOverlay(restorePreviousApp: false)
        }

        store.onRequestShowOverlayInteractive = { [weak self] in
            guard let self else { return }
            if self.isOverlayShown {
                self.promotePeekToInteractiveIfNeeded()
                self.panel?.makeKey()
            } else {
                self.showOverlay(makeKeyImmediately: true, preserveActiveModal: true)
            }
        }

        store.previousFrontmostAppProvider = { [weak self] in
            self?.previousFrontmostApp
        }

        store.overlayScreenFrameProvider = { [weak self] in
            guard let self, let frame = self.panel?.frame else { return nil }
            let insets = self.store.overlaySafeInsets
            return NSRect(
                x: frame.minX + insets.leading,
                y: frame.minY + insets.bottom,
                width: max(320, frame.width - insets.leading - insets.trailing),
                height: max(240, frame.height - insets.top - insets.bottom)
            )
        }

        store.onDismissAndAutoPaste = { [weak self] in
            guard let self else { return }
            let targetApp = self.previousFrontmostApp
            if self.isOverlayShown {
                self.hideOverlay(
                    restorePreviousApp: true,
                    autoPasteAfterRestore: AutoPasteService.isSupportedInBuild
                )
            } else if AutoPasteService.isSupportedInBuild {
                let fallback = NSWorkspace.shared.frontmostApplication
                let effectiveTarget = (fallback?.bundleIdentifier != Bundle.main.bundleIdentifier) ? fallback : targetApp
                AutoPasteService.pasteIntoPreviousApp(effectiveTarget)
            }
        }

        // Listen for deliberate user switching to another application (§4.2, A03)
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let activatedBundleId = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            Task { @MainActor [weak self] in
                self?.handleExternalAppActivated(bundleIdentifier: activatedBundleId)
            }
        }

        // Keep an already-visible overlay strictly full-screen if monitor parameters, Dock, or Space change.
        screenParamsObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncVisiblePanelToFullScreenIfNeeded()
            }
        }
        spaceChangeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncVisiblePanelToFullScreenIfNeeded()
            }
        }
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if let screenParamsObserver {
            NotificationCenter.default.removeObserver(screenParamsObserver)
        }
        if let spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceChangeObserver)
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    var isOverlayShown: Bool {
        stateMachine.state.isVisible && !isAnimatingOut
    }

    func toggleOverlay() {
        if isOverlayShown {
            hideOverlay(restorePreviousApp: stateMachine.state == .interactive)
        } else {
            showOverlay(makeKeyImmediately: true)
        }
    }

    /// Computes the exact 100% edge-to-edge full-screen panel frame and safe canvas insets (menu bar / Dock)
    /// without letting Stage Manager side strips shrink the overlay backdrop or canvas.
    private func resolveFullScreenMetrics(for screen: NSScreen?) -> (panelFrame: NSRect, safeInsets: OverlaySafeInsets, usableSize: CGSize) {
        let fullFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let vf = screen?.visibleFrame ?? fullFrame
        let topInset = max(0, fullFrame.maxY - vf.maxY)
        let bottomInset = max(0, vf.minY - fullFrame.minY)
        let rawLeft = max(0, vf.minX - fullFrame.minX)
        let rawRight = max(0, fullFrame.maxX - vf.maxX)
        // Honor left/right Docks (<= 120 pt) without allowing wide Stage Manager strips to crush the canvas.
        let leadingInset: CGFloat = rawLeft <= 120 ? rawLeft : 0
        let trailingInset: CGFloat = rawRight <= 120 ? rawRight : 0
        let insets = OverlaySafeInsets(top: topInset, leading: leadingInset, bottom: bottomInset, trailing: trailingInset)
        let usable = CGSize(
            width: max(320, fullFrame.width - leadingInset - trailingInset),
            height: max(240, fullFrame.height - topInset - bottomInset)
        )
        return (fullFrame, insets, usable)
    }

    private func syncVisiblePanelToFullScreenIfNeeded() {
        guard isOverlayShown, let panel else { return }
        let targetScreen = panel.screen ?? screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let metrics = resolveFullScreenMetrics(for: targetScreen)
        if panel.frame != metrics.panelFrame {
            panel.setFrame(metrics.panelFrame, display: true)
            panel.contentView?.frame = NSRect(origin: .zero, size: metrics.panelFrame.size)
        }
        if store.overlaySafeInsets != metrics.safeInsets {
            store.overlaySafeInsets = metrics.safeInsets
        }
        if store.usableCanvasSize != metrics.usableSize {
            store.usableCanvasSize = metrics.usableSize
        }
    }

    /// Pre-allocates the floating `OverlayPanel` and lays out its root SwiftUI hierarchy while hidden at launch
    /// so even the very first global-shortcut summon (including `--no-initial-overlay` / Login Item launches)
    /// avoids cold `NSPanel` and `NSHostingView` view-tree construction.
    func prewarmOverlayPanel() {
        guard panel == nil else { return }
        let targetScreen = screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let metrics = resolveFullScreenMetrics(for: targetScreen)
        if store.overlaySafeInsets != metrics.safeInsets {
            store.overlaySafeInsets = metrics.safeInsets
        }
        if store.usableCanvasSize != metrics.usableSize {
            store.usableCanvasSize = metrics.usableSize
        }
        let prepared = ensurePanel(frame: metrics.panelFrame)
        _ = applyAppearancePreference(to: prepared)
        prepared.contentView?.layoutSubtreeIfNeeded()
    }

    // MARK: - Hold-to-Peek Hotkey Entry Points (`EXP08a`)

    func handleMainHotKeyPressed() {
        let action = stateMachine.handleMainHotKeyPressed(holdToPeekEnabled: store.settings.holdToPeekEnabled)
        executeStateAction(action)
    }

    func handleMainHotKeyReleased() {
        holdTimerTask?.cancel()
        holdTimerTask = nil
        let action = stateMachine.handleMainHotKeyReleased()
        executeStateAction(action)
    }

    func handleDedicatedPeekPressed() {
        let action = stateMachine.handleDedicatedPeekPressed()
        executeStateAction(action)
    }

    func handleDedicatedPeekReleased() {
        let action = stateMachine.handleDedicatedPeekReleased()
        executeStateAction(action)
    }

    func promotePeekToInteractiveIfNeeded() {
        let action = stateMachine.handleUserInteractionPromotion()
        executeStateAction(action)
    }

    private func executeStateAction(_ action: OverlayStateTransitionAction) {
        switch action {
        case .ignore:
            return
        case .showNonKey(let peekingImmediately):
            presentOverlayInternal(makeKeyImmediately: false, peekingImmediately: peekingImmediately)
            if !peekingImmediately {
                scheduleHoldToPeekTimer()
            }
        case .showInteractiveKey:
            presentOverlayInternal(makeKeyImmediately: true, peekingImmediately: false)
        case .enterPeekingHUD:
            store.isPeekingOverlay = true
        case .promoteToInteractiveKey:
            holdTimerTask?.cancel()
            holdTimerTask = nil
            store.isPeekingOverlay = false
            panel?.resetFocusToCanvasSink()
            panel?.makeKey()
            panel?.resetFocusToCanvasSink()
        case .hideOverlay(let restorePreviousApp, let fastPeekFade):
            holdTimerTask?.cancel()
            holdTimerTask = nil
            hideOverlayInternal(
                restorePreviousApp: restorePreviousApp,
                autoPasteAfterRestore: false,
                fastFadeOverride: fastPeekFade ? 0.09 : nil
            )
        }
    }

    private func scheduleHoldToPeekTimer() {
        holdTimerTask?.cancel()
        let thresholdMs = max(350, min(1000, store.settings.holdToPeekMs))
        holdTimerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(thresholdMs) * 1_000_000)
            guard !Task.isCancelled, let self else { return }
            let action = self.stateMachine.handleHoldThresholdElapsed()
            self.executeStateAction(action)
        }
    }

    func showOverlay(makeKeyImmediately: Bool = true, preserveActiveModal: Bool = false) {
        holdTimerTask?.cancel()
        holdTimerTask = nil
        if makeKeyImmediately {
            stateMachine.forceInteractiveShown()
        }
        presentOverlayInternal(
            makeKeyImmediately: makeKeyImmediately,
            peekingImmediately: false,
            preserveActiveModal: preserveActiveModal
        )
    }

    private func presentOverlayInternal(
        makeKeyImmediately: Bool,
        peekingImmediately: Bool,
        preserveActiveModal: Bool = false
    ) {
        // 1. Capture previously active app before showing (excluding ourselves) (§4.1)
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousFrontmostApp = frontmost
        }

        // 1.5 Pre-paint App-Aware Auto-Profile Switching synchronously BEFORE layout & flush (`< 0.2 ms`, `EXP08a`).
        // Never switch profiles out from under an open Card Editor or active modal/popover.
        let hasOpenInteractiveUI = preserveActiveModal || store.hasActiveEditor || store.hasActiveModalOrPopover
        let previousProfileId = store.activeProfileId
        if !hasOpenInteractiveUI {
            store.applyAutoProfileSwitchIfNeeded(
                bundleId: previousFrontmostApp?.bundleIdentifier,
                appName: previousFrontmostApp?.localizedName
            )
        }
        let profileChanged = (store.activeProfileId != previousProfileId)

        // 2. Select the display containing the mouse pointer; always fill 100% of that screen edge-to-edge (§3.2).
        let targetScreen = screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let metrics = resolveFullScreenMetrics(for: targetScreen)

        let panel = ensurePanel(frame: metrics.panelFrame)

        let frameChanged = (panel.frame != metrics.panelFrame)
        let appearanceChanged = applyAppearancePreference(to: panel)

        if frameChanged {
            panel.setFrame(metrics.panelFrame, display: false)
            panel.contentView?.frame = NSRect(origin: .zero, size: metrics.panelFrame.size)
        }

        // 3. Begin store invocation on the selected screen's usable bounds (preserving any open editor/modal!)
        isAnimatingOut = false
        lastShownAt = ContinuousClock.now
        if store.isPeekingOverlay != peekingImmediately {
            store.isPeekingOverlay = peekingImmediately
        }
        store.beginOverlayInvocation(
            usableSize: metrics.usableSize,
            safeInsets: metrics.safeInsets,
            preserveActiveModal: hasOpenInteractiveUI
        )

        installLocalEventMonitors()

        // Pre-layout & flush strictly on initial paint or display/appearance/profile change while hidden,
        // then reveal instantaneously (0 ms) — skipping 12+ WindowServer full-screen backdrop-blur alpha-fade frames!
        if !hasCompletedInitialPaint || frameChanged || appearanceChanged || profileChanged {
            panel.alphaValue = 0.0
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            CATransaction.flush()
            hasCompletedInitialPaint = true
        } else {
            store.terminalManager.flushDisplayIfNeeded()
        }

        // 4. Instant (0 ms) reveal (§4.3) — zero lingering blur fade frames.
        // CRITICAL: In Hold-to-Peek (makeKeyImmediately == false), NEVER call panel.makeKey() so underlying app keeps focus!
        // Resetting focus to the passive CanvasFocusSinkNSView when no editor/modal is open guarantees AppKit/SwiftUI
        // never auto-selects the first card or flashes its hover description on open.
        if !hasOpenInteractiveUI {
            panel.resetFocusToCanvasSink()
        }
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()
        // Re-assert exact full-screen bounds AFTER ordering front so WindowServer Space/display moves never shrink the overlay.
        if panel.frame != metrics.panelFrame {
            panel.setFrame(metrics.panelFrame, display: true)
            panel.contentView?.frame = NSRect(origin: .zero, size: metrics.panelFrame.size)
        }
        if makeKeyImmediately {
            panel.makeKey()
            if !hasOpenInteractiveUI {
                panel.resetFocusToCanvasSink()
            }
        }
        onOverlayDidShow?()
    }

    func dismissOverlayIfMatching(
        invocationToken: UUID,
        profileId: UUID,
        restorePreviousApp: Bool,
        autoPasteAfterRestore: Bool = false
    ) {
        guard stateMachine.state.isVisible,
              store.currentInvocationToken == invocationToken,
              store.activeProfileId == profileId else {
            return
        }
        hideOverlay(restorePreviousApp: restorePreviousApp, autoPasteAfterRestore: autoPasteAfterRestore)
    }

    func hideOverlay(restorePreviousApp: Bool, autoPasteAfterRestore: Bool = false) {
        guard stateMachine.state.isVisible else { return }
        let wasInteractive = (stateMachine.state == .interactive)
        stateMachine.forceHidden()
        holdTimerTask?.cancel()
        holdTimerTask = nil
        hideOverlayInternal(
            restorePreviousApp: autoPasteAfterRestore || (restorePreviousApp && wasInteractive),
            autoPasteAfterRestore: autoPasteAfterRestore,
            fastFadeOverride: nil
        )
    }

    private func hideOverlayInternal(
        restorePreviousApp: Bool,
        autoPasteAfterRestore: Bool,
        fastFadeOverride: Double?
    ) {
        // Cancel any pending copy immediately without mutating visual SwiftUI state mid-fade
        let appToRestore = restorePreviousApp ? previousFrontmostApp : nil
        previousFrontmostApp = nil
        isAnimatingOut = true
        if store.isPeekingOverlay {
            store.isPeekingOverlay = false
        }

        removeLocalEventMonitors()
        store.prepareOverlayDismiss()

        let finalizeRestoreAndPaste: @MainActor @Sendable () -> Void = { [weak self] in
            guard let self else { return }
            self.restoreFocusIfPermitted(to: appToRestore)
            if autoPasteAfterRestore {
                if AutoPasteService.hasAccessibilityPermission {
                    AutoPasteService.pasteIntoPreviousApp(appToRestore)
                } else if !self.hasPromptedAccessibilityThisSession {
                    self.hasPromptedAccessibilityThisSession = true
                    AutoPasteService.requestAccessibilityPermission(openSystemSettings: false)
                }
            }
        }

        guard let panel else {
            isAnimatingOut = false
            store.finalizeOverlayDismiss()
            finalizeRestoreAndPaste()
            return
        }

        // Instant (0 ms) dismiss: order out cleanly while keeping any open Card Editor/modals intact for the next open.
        if !store.hasActiveEditor && !store.hasActiveModalOrPopover {
            panel.resetFocusToCanvasSink()
        }
        panel.resignKey()
        panel.alphaValue = 0.0
        panel.orderOut(nil)
        isAnimatingOut = false
        store.finalizeOverlayDismiss()
        finalizeRestoreAndPaste()
    }

    func applyAppearancePreference(_ preference: AppearancePreference) {
        guard let panel else { return }
        _ = applyAppearancePreference(to: panel, preference: preference)
    }

    @discardableResult
    private func applyAppearancePreference(to panel: NSPanel, preference: AppearancePreference? = nil) -> Bool {
        let pref = preference ?? store.settings.appearancePreference
        let effective = SystemAppearanceObserver.effectiveColorScheme(for: pref)
        let desiredName: NSAppearance.Name = (effective == .dark) ? .darkAqua : .aqua
        if panel.appearance?.name == desiredName {
            return false
        }
        panel.appearance = NSAppearance(named: desiredName)
        return true
    }

    private func ensurePanel(frame: NSRect) -> OverlayPanel {
        if let existing = panel {
            return existing
        }

        let newPanel = OverlayPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .canJoinAllApplications,
            .ignoresCycle
        ]
        newPanel.level = .floating
        newPanel.isFloatingPanel = true
        newPanel.hidesOnDeactivate = false
        newPanel.becomesKeyOnlyIfNeeded = false
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.alphaValue = 0.0
        newPanel.hasShadow = false
        newPanel.animationBehavior = .none
        newPanel.isMovable = false
        newPanel.delegate = self

        newPanel.onEscapePressed = { [weak self] in
            self?.handleEscapeCommand() ?? false
        }
        newPanel.onMouseDownInsidePanel = { [weak self] in
            self?.promotePeekToInteractiveIfNeeded()
        }
        newPanel.onMouseDownSurfaceDetected = { [weak self] surface in
            guard let self else { return false }
            return self.store.focusSurface(surface)
        }

        let rootView = OverlayRootView(
            store: store,
            onDismissBackdrop: { [weak self] in
                self?.hideOverlay(restorePreviousApp: true)
            },
            onOpenSettings: { [weak self] in
                self?.onOpenSettings?()
            }
        )
        let hostingView = NSHostingView(rootView: rootView)
        // Never allow SwiftUI's intrinsic sizing constraints to shrink or resize the full-screen overlay NSPanel.
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: frame.size)
        hostingView.autoresizingMask = [.width, .height]
        newPanel.contentView = hostingView
        newPanel.installCanvasFocusSink()

        self.panel = newPanel
        return newPanel
    }

    private func handleEscapeCommand() -> Bool {
        guard isOverlayShown else { return false }
        if store.isPresentingAuxiliaryModal {
            return false
        }
        let consumedInternally = store.handleEscapeKey()
        if !consumedInternally {
            hideOverlay(restorePreviousApp: true)
        }
        return true
    }

    private func isWithinShowGracePeriod() -> Bool {
        guard let lastShownAt else { return false }
        return lastShownAt.duration(to: ContinuousClock.now) < .milliseconds(300)
    }

    private func handleExternalAppActivated(bundleIdentifier: String?) {
        guard stateMachine.state == .interactive, !isAnimatingOut, !isOutwardFileDragActive else { return }
        guard !isWithinShowGracePeriod() else { return }
        guard !store.isPresentingAuxiliaryModal else { return }
        if bundleIdentifier == Bundle.main.bundleIdentifier {
            return
        }
        hideOverlay(restorePreviousApp: false)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard stateMachine.state == .interactive, !isAnimatingOut, !isOutwardFileDragActive else { return }
        guard !isWithinShowGracePeriod() else { return }
        guard !store.isPresentingAuxiliaryModal else { return }
        // Defer one turn on MainActor because AppKit fires `windowDidResignKey` before the incoming auxiliary
        // window (`NSColorPanel`, `NSOpenPanel`, `NSSavePanel`, `PinnedCardPanel`, or child popover) becomes key.
        Task { @MainActor [weak self] in
            guard let self,
                  self.stateMachine.state == .interactive,
                  !self.isAnimatingOut,
                  !self.isOutwardFileDragActive,
                  !self.isWithinShowGracePeriod(),
                  !self.store.isPresentingAuxiliaryModal else {
                return
            }
            if let panel = self.panel, panel.isKeyWindow {
                return
            }
            let hasActiveOwnAuxiliaryWindow = NSApp.windows.contains { win in
                guard win.isVisible else { return false }
                if win === self.panel { return false }
                if win is NSColorPanel || win is NSOpenPanel || win is NSSavePanel || win is PinnedCardPanel || win is QLPreviewPanel {
                    return true
                }
                if win.isKeyWindow && (win.className.contains("Popover") || win.parent === self.panel || win.sheetParent === self.panel) {
                    return true
                }
                return false
            }
            if hasActiveOwnAuxiliaryWindow {
                return
            }
            // If another app's window took focus, respect user's click and hide without stealing focus back
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != Bundle.main.bundleIdentifier {
                self.hideOverlay(restorePreviousApp: false)
            }
        }
    }

    private func restoreFocusIfPermitted(to app: NSRunningApplication?) {
        guard let app, !app.isTerminated else { return }
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        guard !stateMachine.state.isVisible else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }

    private func screenContainingPointer() -> NSScreen? {
        let pointer = NSEvent.mouseLocation
        // Inclusive bounds check handles pointers resting on top/right screen edges where NSMouseInRect returns false.
        if let exact = NSScreen.screens.first(where: { screen in
            let f = screen.frame
            return pointer.x >= f.minX && pointer.x <= f.maxX && pointer.y >= f.minY && pointer.y <= f.maxY
        }) {
            return exact
        }
        // Fallback to the nearest display by clamped distance rather than `NSScreen.main` (which may hold Settings on another monitor).
        return NSScreen.screens.min { lhs, rhs in
            let lf = lhs.frame
            let rf = rhs.frame
            let lx = max(lf.minX, min(pointer.x, lf.maxX)) - pointer.x
            let ly = max(lf.minY, min(pointer.y, lf.maxY)) - pointer.y
            let rx = max(rf.minX, min(pointer.x, rf.maxX)) - pointer.x
            let ry = max(rf.minY, min(pointer.y, rf.maxY)) - pointer.y
            return (lx * lx + ly * ly) < (rx * rx + ry * ry)
        }
    }

    private func isTextOrEmbeddedSurfaceFocused() -> Bool {
        guard let responder = panel?.firstResponder else { return false }
        if TerminalSession.isTerminalView(responder) || responder is NSTextView || responder is NSTextField || responder is WKWebView {
            return true
        }
        if let view = responder as? NSView {
            var cursor: NSView? = view
            while let v = cursor {
                if TerminalSession.isTerminalView(v) || v is WKWebView { return true }
                cursor = v.superview
            }
        }
        return false
    }

    private func updateShiftGridState(shiftDown: Bool) {
        guard isOverlayShown else { return }
        // Only the active drag/resize surface registers `activeShiftDragHandler` (0 card re-renders while idle),
        // while the isolated `ShiftGridOverlayLayer` previews the 16-pt grid when holding Shift on the canvas.
        if let handler = store.activeShiftDragHandler {
            handler(shiftDown)
        } else if !isTextOrEmbeddedSurfaceFocused() {
            if store.isShiftSnappingActive != shiftDown {
                store.isShiftSnappingActive = shiftDown
            }
            if !shiftDown && store.activeSnapPoint != nil {
                store.activeSnapPoint = nil
            }
        } else if !shiftDown && store.isShiftSnappingActive {
            store.isShiftSnappingActive = false
            if store.activeSnapPoint != nil {
                store.activeSnapPoint = nil
            }
        }
    }

    private func installLocalEventMonitors() {
        removeLocalEventMonitors()

        // Sync initial Shift state right away in case Shift is already held when Summon opens.
        updateShiftGridState(shiftDown: NSEvent.modifierFlags.contains(.shift))

        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            let shiftDown = event.modifierFlags.contains(.shift)
            MainActor.assumeIsolated {
                self?.updateShiftGridState(shiftDown: shiftDown)
            }
            return event
        }

        // Because Summon runs as an `.accessory` app with a `.nonactivatingPanel`, `NSApp.isActive` is often false
        // and standalone modifier presses (like holding Shift on the canvas) arrive on the global event stream.
        // Passive `.flagsChanged` global monitoring is 100% App Store Sandbox-safe and uses zero Accessibility APIs.
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            let shiftDown = event.modifierFlags.contains(.shift)
            Task { @MainActor [weak self] in
                self?.updateShiftGridState(shiftDown: shiftDown)
            }
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isOverlayShown else { return event }

            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])

            // Close linked OAuth popup on Escape or ⌘W regardless of which panel is key
            if let eventWindow = event.window,
               eventWindow.identifier == BrowserSession.oauthPopupWindowIdentifier {
                if event.keyCode == 53, mods.intersection([.command, .option, .control]).isEmpty {
                    eventWindow.close()
                    return nil
                }
                if mods == [.command], event.charactersIgnoringModifiers?.lowercased() == "w" {
                    eventWindow.close()
                    return nil
                }
            }

            // Never hijack keystrokes destined for Settings, Pinned Card windows, or native sheets
            guard event.window === self.panel else { return event }

            // Focused-only Close Window (`⌘W`): closes ONLY the currently focused closable window
            // (Expanded Browser, Card Editor, AI window, or active modal). Works inside WKWebView / text inputs
            // and never closes an unfocused browser or the overlay panel itself.
            if mods == [.command], event.charactersIgnoringModifiers?.lowercased() == "w" {
                self.promotePeekToInteractiveIfNeeded()
                _ = self.store.closeFocusedWindow()
                return nil
            }

            if TerminalSession.isTerminalView(self.panel?.firstResponder) {
                // Support standard macOS terminal Command shortcuts (⌘K clear, ⌘C copy, ⌘V paste, ⌘A select all)
                // inside non-activating NSPanel where macOS's menu bar belongs to the background app.
                if mods == [.command],
                   let chars = event.charactersIgnoringModifiers?.lowercased(),
                   TerminalSession.handleCommandShortcut(chars: chars, responder: self.panel?.firstResponder) {
                    return nil
                }
                return event
            }

            // Delete / Forward-Delete deletes the currently focused canvas card (with confirmation) or focused zone (keeping cards)
            if (event.keyCode == 51 || event.keyCode == 117),
               mods.intersection([.command, .option, .control]).isEmpty,
               !self.isTextOrEmbeddedSurfaceFocused(),
               !self.store.hasActiveModalOrPopover {
                switch self.store.focusedSurface {
                case .card(let focusedCardId):
                    self.promotePeekToInteractiveIfNeeded()
                    self.store.requestDeleteCard(cardId: focusedCardId)
                    return nil
                case .zone(let focusedZoneId):
                    self.promotePeekToInteractiveIfNeeded()
                    self.store.deleteZone(zoneId: focusedZoneId, deleteContainedCards: false)
                    self.store.clearFocusedSurface()
                    return nil
                default:
                    break
                }
            }

            // KeyCode 53 = Escape
            if event.keyCode == 53, mods.intersection([.command, .option, .control]).isEmpty {
                if self.store.isPresentingAuxiliaryModal {
                    return event
                }
                if let textView = self.panel?.firstResponder as? NSTextView {
                    if textView.hasMarkedText() {
                        return event
                    }
                    // Innermost-first Escape for inline Scratchpad editor (Raw mode): let it release focus / dismiss link bar first
                    if textView is MarkdownNSTextView {
                        return event
                    }
                    // Innermost-first Escape for inline card/zone title editing on the canvas (when no modal/editor is open)
                    if textView.isFieldEditor && !self.store.hasActiveModalOrPopover && !self.store.hasActiveEditor {
                        return event
                    }
                }
                // Innermost-first Escape for inline Notion-style Scratchpad TipTap editor: let JS blur & release focus first
                if ScratchpadRichWebView.isFirstResponderInsideScratchpadWebView(self.panel?.firstResponder) {
                    return event
                }
                if self.handleEscapeCommand() {
                    return nil
                }
            }

            // Quick-Jump toggle (`⌘K`) works to CLOSE Quick Jump even while its own search field is focused.
            if mods == [.command],
               let chars = event.charactersIgnoringModifiers?.lowercased() {
                if chars == "k" && self.store.isQuickJumpOpen {
                    self.store.isQuickJumpOpen = false
                    return nil
                }
                // `⌘F` opens the inline Find Bar when an expanded Browser card is focused (including inside its WKWebView).
                if chars == "f",
                   case .expandedBrowser(let browserCardId) = self.store.focusedSurface,
                   let session = self.store.browserManager.session(for: browserCardId) {
                    self.promotePeekToInteractiveIfNeeded()
                    session.isFindBarVisible = true
                    return nil
                }
            }

            // Overlay Quick-Jump (`⌘K`) & Profile Hotkeys (`⌘1`–`⌘9`, `⌘[`, `⌘]`) when not inside text/terminal/browser
            if mods == [.command], !self.isTextOrEmbeddedSurfaceFocused() {
                if let chars = event.charactersIgnoringModifiers?.lowercased() {
                    if chars == "k" {
                        self.promotePeekToInteractiveIfNeeded()
                        self.store.isQuickJumpOpen.toggle()
                        return nil
                    }
                    if chars == "[" {
                        self.store.cycleProfile(delta: -1)
                        return nil
                    }
                    if chars == "]" {
                        self.store.cycleProfile(delta: 1)
                        return nil
                    }
                    if let digit = Int(chars), digit >= 1, digit <= 9 {
                        self.store.switchProfileByIndex(digit - 1)
                        return nil
                    }
                }
            }

            return event
        }
    }

    private func removeLocalEventMonitors() {
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}
