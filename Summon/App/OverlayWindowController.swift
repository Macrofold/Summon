import Foundation
import AppKit
import SwiftUI
import SwiftTerm

/// Borderless non-activating floating NSPanel configured to appear over full-screen Spaces and Stage Manager
/// without switching Spaces or stealing activation from the underlying app (§4.1, §4.3).
final class OverlayPanel: NSPanel {
    var onEscapePressed: (() -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        // When focused inside an embedded terminal, let the terminal handle Escape (e.g. vim, claude)
        if firstResponder is TerminalView {
            return
        }
        if let onEscapePressed, onEscapePressed() {
            return
        }
        super.cancelOperation(sender)
    }
}

/// Manages overlay presentation, display selection, symmetrical Reduce-Motion-aware micro-fading (40 ms show / 40 ms hide),
/// Shift-modifier tracking, deliberate app-switch dismissal, and focus restoration (§4).
@MainActor
final class OverlayWindowController: NSObject, NSWindowDelegate {
    /// Symmetrical ultra-short 40 ms fade-in and fade-out keep summon and dismissal crisp and instantaneous.
    static let summonFadeInDuration: TimeInterval = 0.04
    static let summonFadeOutDuration: TimeInterval = 0.04

    private let store: CanvasStore
    private var panel: OverlayPanel?
    private var previousFrontmostApp: NSRunningApplication?
    nonisolated(unsafe) private var workspaceObserver: NSObjectProtocol?
    nonisolated(unsafe) private var flagsMonitor: Any?
    nonisolated(unsafe) private var keyMonitor: Any?
    private var isAnimatingOut = false
    private var isVisibleInternal = false
    private var lastShownAt: ContinuousClock.Instant?
    private var hasPromptedAccessibilityThisSession = false

    /// Called when the user invokes Settings from inside the overlay or menu.
    var onOpenSettings: (() -> Void)?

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
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    var isOverlayShown: Bool {
        isVisibleInternal && !isAnimatingOut
    }

    func toggleOverlay() {
        if isOverlayShown {
            hideOverlay(restorePreviousApp: true)
        } else {
            showOverlay()
        }
    }

    /// Pre-allocates the floating `OverlayPanel` and lays out its root SwiftUI hierarchy while hidden at launch
    /// so even the very first global-shortcut summon (including `--no-initial-overlay` / Login Item launches)
    /// avoids cold `NSPanel` and `NSHostingView` view-tree construction.
    func prewarmOverlayPanel() {
        guard panel == nil else { return }
        let targetScreen = screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if store.usableCanvasSize != visibleFrame.size {
            store.usableCanvasSize = visibleFrame.size
        }
        let prepared = ensurePanel(frame: visibleFrame)
        applyAppearancePreference(to: prepared)
        prepared.contentView?.layoutSubtreeIfNeeded()
    }

    func showOverlay() {
        // 1. Capture previously active app before showing (excluding ourselves) (§4.1)
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousFrontmostApp = frontmost
        }

        // 2. Select the display containing the mouse pointer; fixed for this invocation (§3.2)
        let targetScreen = screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let panel = ensurePanel(frame: visibleFrame)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // Prepare window frame, appearance, and SwiftUI layout while hidden at alpha 0 so the behind-window
        // blur and tint commit cleanly before the panel ever appears (eliminates the 1-frame open flash
        // without forcing synchronous CPU backing-store rasterization when frame/appearance are unchanged).
        // If re-summoned mid-dismiss while still visible, resume smoothly from current opacity instead of dipping to 0.
        let resumingMidFadeOut = panel.isVisible && isAnimatingOut
        if reduceMotion {
            panel.alphaValue = 1.0
        } else if !resumingMidFadeOut {
            panel.alphaValue = 0.0
        }
        applyAppearancePreference(to: panel)
        if panel.frame != visibleFrame {
            panel.setFrame(visibleFrame, display: false)
        }

        // 3. Begin store invocation on the selected screen's usable bounds
        isAnimatingOut = false
        isVisibleInternal = true
        lastShownAt = ContinuousClock.now
        store.beginOverlayInvocation(usableSize: visibleFrame.size)

        installLocalEventMonitors()

        panel.contentView?.layoutSubtreeIfNeeded()
        store.terminalManager.flushDisplayIfNeeded()
        CATransaction.flush()

        // 4. Present with crisp 40 ms micro-fade (or instant 0 ms under Reduce Motion) (§2.4)
        panel.orderFrontRegardless()
        panel.makeKey()
        if !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.summonFadeInDuration
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
                panel.animator().alphaValue = 1.0
            }
        }
        // Prevent macOS from auto-focusing an arbitrary canvas card on summon; Tab still navigates all cards normally.
        panel.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak panel, weak store] in
            guard let panel, let store, store.editingCardId == nil else { return }
            panel.makeFirstResponder(nil)
            store.activeDescriptionCardId = nil
        }
    }

    func dismissOverlayIfMatching(
        invocationToken: UUID,
        profileId: UUID,
        restorePreviousApp: Bool,
        autoPasteAfterRestore: Bool = false
    ) {
        guard isVisibleInternal,
              store.currentInvocationToken == invocationToken,
              store.activeProfileId == profileId else {
            return
        }
        hideOverlay(restorePreviousApp: restorePreviousApp, autoPasteAfterRestore: autoPasteAfterRestore)
    }

    func hideOverlay(restorePreviousApp: Bool, autoPasteAfterRestore: Bool = false) {
        guard isVisibleInternal else { return }

        // Flush pending edits & cancel unpublished copy requests immediately (§4.2, §7.2)
        let appToRestore = restorePreviousApp ? previousFrontmostApp : nil
        previousFrontmostApp = nil
        isAnimatingOut = true
        isVisibleInternal = false

        removeLocalEventMonitors()
        store.endOverlayInvocation()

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
            finalizeRestoreAndPaste()
            return
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            panel.alphaValue = 0.0
            panel.orderOut(nil)
            isAnimatingOut = false
            finalizeRestoreAndPaste()
        } else {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.summonFadeOutDuration
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 1.0, 1.0)
                panel.animator().alphaValue = 0.0
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    // Guard against rapid re-show during fade-out
                    if !self.isVisibleInternal {
                        panel.orderOut(nil)
                    }
                    self.isAnimatingOut = false
                    finalizeRestoreAndPaste()
                }
            })
        }
    }

    func applyAppearancePreference(_ preference: AppearancePreference) {
        guard let panel else { return }
        applyAppearancePreference(to: panel, preference: preference)
    }

    private func applyAppearancePreference(to panel: NSPanel, preference: AppearancePreference? = nil) {
        let pref = preference ?? store.settings.appearancePreference
        let effective = SystemAppearanceObserver.effectiveColorScheme(for: pref)
        let targetName: NSAppearance.Name = effective == .dark ? .darkAqua : .aqua
        if panel.appearance?.name != targetName {
            panel.appearance = NSAppearance(named: targetName)
        }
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
        // Float across all Spaces, full-screen apps, and Stage Manager without Space switching (§4.3, [S2])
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
        hostingView.frame = NSRect(origin: .zero, size: frame.size)
        hostingView.autoresizingMask = [.width, .height]
        newPanel.contentView = hostingView

        self.panel = newPanel
        return newPanel
    }

    private func handleEscapeCommand() -> Bool {
        guard isOverlayShown else { return false }
        // Let native NSOpenPanel / NSColorPanel handle their own Escape cancellation (§4.2)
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
        guard isOverlayShown else { return }
        guard !isWithinShowGracePeriod() else { return }
        guard !store.isPresentingAuxiliaryModal else { return }
        if bundleIdentifier == Bundle.main.bundleIdentifier {
            return
        }
        // User deliberately switched to another app -> hide and respect destination, never pull focus back (A03, §4.2)
        hideOverlay(restorePreviousApp: false)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isOverlayShown else { return }
        guard !isWithinShowGracePeriod() else { return }
        guard !store.isPresentingAuxiliaryModal else { return }

        // Defer one turn on MainActor because AppKit fires `windowDidResignKey` before the incoming auxiliary
        // window (`NSColorPanel`, `NSOpenPanel`, `NSSavePanel`, or child popover) finishes becoming `NSApp.keyWindow`.
        Task { @MainActor [weak self] in
            guard let self, self.isOverlayShown, !self.isWithinShowGracePeriod(), !self.store.isPresentingAuxiliaryModal else {
                return
            }
            if let panel = self.panel, panel.isKeyWindow {
                return
            }
            let hasActiveOwnAuxiliaryWindow = NSApp.windows.contains { win in
                guard win.isVisible else { return false }
                if win === self.panel { return false }
                if win is NSColorPanel || win is NSOpenPanel || win is NSSavePanel {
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
        // Never reactivate ourselves; never relaunch a terminated app (§4.2)
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        // Only activate if our overlay is still hidden (don't steal focus from a newly reopened invocation!)
        guard !isVisibleInternal else { return }
        app.activate()
    }

    private func screenContainingPointer() -> NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
    }

    private func installLocalEventMonitors() {
        removeLocalEventMonitors()

        // Track live Shift modifier state synchronously on MainActor for instant mid-drag 16 pt grid snapping (§5.2, A06)
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            let shiftDown = event.modifierFlags.contains(.shift)
            MainActor.assumeIsolated {
                guard let self, self.isOverlayShown else { return }
                if self.store.isShiftSnappingActive != shiftDown {
                    self.store.isShiftSnappingActive = shiftDown
                }
            }
            return event
        }

        // Intercept Escape cleanly when overlay panel (or its non-modal child) is key (§4.2)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isOverlayShown else { return event }
            // When focused inside an embedded TerminalView, pass ALL keystrokes (Ctrl+C, Esc, arrows, etc.) straight to the PTY!
            if self.panel?.firstResponder is TerminalView {
                return event
            }
            // KeyCode 53 = Escape
            if event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
                // Escape inside a linked Browser OAuth popup closes ONLY that popup window, never the overlay underneath
                if let eventWindow = event.window, eventWindow.identifier == BrowserSession.oauthPopupWindowIdentifier {
                    eventWindow.close()
                    return nil
                }
                // Allow native NSOpenPanel / NSColorPanel or IME composition to handle Escape normally
                if self.store.isPresentingAuxiliaryModal {
                    return event
                }
                if let textView = self.panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
                    return event
                }
                if self.handleEscapeCommand() {
                    return nil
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
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}
