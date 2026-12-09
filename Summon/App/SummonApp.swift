import Foundation
import AppKit
import Carbon
import SwiftUI
import ServiceManagement
import UserNotifications

@main
struct SummonMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    private var instanceLock: SingleInstanceLock?
    private var store: CanvasStore?
    private var hotKeyManager: GlobalHotKeyManager?
    private var overlayController: OverlayWindowController?
    private var pinnedManager: PinnedCardsWindowManager?
    private var statusBarController: StatusBarController?
    private var settingsWindow: NSWindow?
    /// Buffers URLs delivered via `application(_:open:)` before `applicationDidFinishLaunching` finishes initializing `store`.
    private var pendingOpenURLs: [URL] = []
    private var didHandleColdLaunchOpenURL: Bool = false

    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LumenFontRegistry.registerBundledFontsIfNeeded()
        // Keep app out of Dock so floating overlays layer over full-screen Spaces cleanly (§4.1, §4.3)
        NSApp.setActivationPolicy(.accessory)
        installStandardMainMenu()

        // Avoid spawning live global hotkeys or UI chrome during XCTest host runs
        guard !isRunningUnitTests else { return }

        // Resolve unified storage and acquire kernel-managed advisory lock before opening the workspace
        // so the Mac App Store and Direct editions never write concurrently to the same store.json.
        let persistence = CanvasStorePersistence()
        let lock = SingleInstanceLock(baseDirectory: persistence.baseDirectory)
        guard lock.tryAcquire() else {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "Summon is already running"
            alert.informativeText = "Another copy of Summon (for example, the App Store or Direct edition) is currently open and using the same workspace. Quit the other copy first to prevent conflicting edits."
            alert.addButton(withTitle: "Quit")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        self.instanceLock = lock

        let store = CanvasStore(persistence: persistence)
        let hotKeyManager = GlobalHotKeyManager()
        let overlayController = OverlayWindowController(store: store)
        let pinnedManager = PinnedCardsWindowManager(store: store)
        let statusBarController = StatusBarController(store: store, hotKeyManager: hotKeyManager)
        statusBarController.pinnedManager = pinnedManager

        self.store = store
        self.hotKeyManager = hotKeyManager
        self.overlayController = overlayController
        self.pinnedManager = pinnedManager
        self.statusBarController = statusBarController

        store.onTogglePinCard = { [weak pinnedManager] cardId in
            pinnedManager?.togglePin(cardId: cardId)
        }
        store.onPinCard = { [weak pinnedManager] cardId in
            pinnedManager?.pinCard(cardId: cardId)
        }
        store.onUnpinCard = { [weak pinnedManager] cardId in
            pinnedManager?.unpinCard(cardId: cardId)
        }
        store.onUnpinAllCards = { [weak pinnedManager] in
            pinnedManager?.unpinAll()
        }
        store.onSyncPinnedWindowLevel = { [weak pinnedManager] shouldStepBehind in
            pinnedManager?.syncPinnedPanelLevels(overlayHasFrontModalOrEditor: shouldStepBehind)
        }

        overlayController.onOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }
        overlayController.onOverlayDidShow = { [weak pinnedManager] in
            pinnedManager?.bringPinnedPanelsToFront()
        }
        store.onOpenSettings = { [weak self] initialTab in
            self?.openSettingsWindow(initialTab: initialTab)
        }

        statusBarController.onToggleOverlay = { [weak self] in
            self?.overlayController?.toggleOverlay()
        }
        statusBarController.onOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }
        statusBarController.onQuitRequested = {
            NSApp.terminate(nil)
        }

        store.onPersistenceHealthChanged = { [weak statusBarController] _ in
            statusBarController?.updateButtonAppearance()
        }
        store.onShortcutChanged = { [weak self] newShortcut in
            self?.registerShortcut(newShortcut)
        }
        store.onAppearanceChanged = { [weak self] preference in
            self?.applyAppAppearance(preference)
        }
        store.onShowInDockChanged = { [weak self] showInDock in
            self?.applyDockVisibility(showInDock)
        }
        SystemAppearanceObserver.shared.onSystemAppearanceChanged = { [weak self] _ in
            guard let self, let store = self.store, store.settings.appearancePreference == .system else { return }
            self.applyAppAppearance(.system)
        }

        applyDockVisibility(store.settings.showInDock)
        applyAppAppearance(store.settings.appearancePreference)
        registerShortcut(store.settings.shortcut)
        syncLoginItemStatusFromSystem()
        pinnedManager.restoreSavedPinsIfEnabled()

        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }

        // Replay any deep links or double-clicked `.summon.json` files that arrived before `store` existed.
        if !pendingOpenURLs.isEmpty {
            let queued = pendingOpenURLs
            pendingOpenURLs.removeAll()
            didHandleColdLaunchOpenURL = true
            handleOpenURLs(queued)
        }

        // Pre-warm the hidden NSPanel + SwiftUI root hierarchy so the first hotkey summon is instantaneous
        // even when launched quietly at macOS login or with `--no-initial-overlay`.
        overlayController.prewarmOverlayPanel()

        // Present the floating canvas immediately on manual launch (Finder / Spotlight / Applications)
        // so users and App Review see immediate feedback instead of a silent menu-bar-only launch.
        // Stay quiet when launched automatically at macOS login, suppressed for smoke tests, or opened via a `.summon.json` file.
        let launchedAsLoginItem = Self.wasLaunchedAsLoginItem()
        let suppressInitialOverlay = ProcessInfo.processInfo.arguments.contains("--no-initial-overlay")
        if !launchedAsLoginItem && !suppressInitialOverlay && !didHandleColdLaunchOpenURL {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, let overlay = self.overlayController else { return }
                if !overlay.isOverlayShown && !self.didHandleColdLaunchOpenURL {
                    overlay.showOverlay()
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Re-launching / double-clicking the app while already running always summons the canvas.
        if let overlayController, !overlayController.isOverlayShown {
            overlayController.showOverlay()
        }
        return true
    }

    private static func wasLaunchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication,
              let propData = event.paramDescriptor(forKeyword: keyAEPropData) else {
            return false
        }
        return propData.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }

        // Flush pending edits cleanly before termination (§7.2)
        let saved = store.flushPendingSave()
        if saved && store.persistenceError == nil && !store.hasUnsavedChanges {
            return .terminateNow
        }

        // Persistence failed: require an explicit Keep App Open vs Quit Without Saving decision (§7.2)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "You have unsaved changes"
        alert.informativeText = "Summon could not write your latest edits to disk (\(store.persistenceError ?? "unknown storage error")). Quitting now will discard those unsaved changes."
        alert.addButton(withTitle: "Keep App Open")
        alert.addButton(withTitle: "Quit Without Saving")

        let response = alert.runModal()
        return response == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager?.unregisterCurrentHotKey()
        store?.terminalManager.terminateAllSessions()
        store?.browserManager.closeAllSessions()
        store?.aiTaskManager.terminateAll()
        store?.aiQuickChatManager.terminateAll()
        store?.macroEngine.stopAll()
        _ = store?.flushPendingSave(checkpointForQuit: true)
        store?.persistence.closeForQuit()
        instanceLock?.release()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let store, store.hasPendingCheckoutInBrowser else { return }
        Task { @MainActor in
            await store.syncCoordinator.refreshEntitlementOnFocusIfPendingCheckout()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard store != nil else {
            pendingOpenURLs.append(contentsOf: urls)
            return
        }
        didHandleColdLaunchOpenURL = true
        handleOpenURLs(urls)
    }

    private func handleOpenURLs(_ urls: [URL]) {
        guard let store else { return }
        for url in urls {
            if url.scheme == "summon" {
                if url.host == "auth" && url.path.contains("verified") {
                    Task { @MainActor in
                        await store.syncCoordinator.bootstrapAccountAndSync(triggerFirstSignInChecks: true)
                    }
                } else if url.host == "billing" && url.path.contains("refresh") {
                    Task { @MainActor [weak self] in
                        await store.syncCoordinator.handleBillingRefreshDeepLink(
                            openSettingsAccountTab: { [weak self] in
                                self?.openSettingsWindow(initialTab: .account)
                                return self?.settingsWindow
                            },
                            revealSummonIfSignedIn: { [weak self] in
                                guard let self else { return }
                                if let existingSettings = self.settingsWindow, existingSettings.isVisible {
                                    self.openSettingsWindow(initialTab: .account)
                                } else if let overlay = self.overlayController, !overlay.isOverlayShown {
                                    overlay.showOverlay()
                                } else {
                                    NSApp.activate(ignoringOtherApps: true)
                                }
                            }
                        )
                    }
                }
                continue
            }

            // Double-click / Open With `.summon.json` or `.summon` file association (`OQ-FLOW-06`)
            let lowerName = url.lastPathComponent.lowercased()
            if url.isFileURL && (lowerName.hasSuffix(".summon.json") || lowerName.hasSuffix(".summon")) {
                let fileName = url.lastPathComponent
                Task.detached(priority: .userInitiated) {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let result = Result { try WorkspaceExchangeService.inspectImportFile(at: url) }
                    await MainActor.run { [weak self, weak store] in
                        guard let store else { return }
                        switch result {
                        case .success(let payload):
                            store.pendingExternalImportPayload = payload
                        case .failure(let error):
                            store.errorBanner = "Could not open “\(fileName)”: \(error.localizedDescription)"
                        }
                        if let overlayController = self?.overlayController {
                            if !overlayController.isOverlayShown {
                                overlayController.showOverlay(makeKeyImmediately: true, preserveActiveModal: true)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let cardIdString = response.notification.request.content.userInfo["cardId"] as? String
        await MainActor.run { [weak self] in
            guard let self, let store = self.store,
                  let cardIdString, let cardId = UUID(uuidString: cardIdString) else { return }
            if let card = store.cardsById[cardId], card.profileId != store.activeProfileId {
                store.switchProfile(to: card.profileId)
            }
            store.aiTaskManager.openResultWindow(for: cardId)
            if let overlay = self.overlayController {
                if overlay.isOverlayShown {
                    store.onRequestShowOverlayInteractive?()
                } else {
                    overlay.showOverlay(makeKeyImmediately: true, preserveActiveModal: true)
                }
            }
        }
    }

    // MARK: - Shortcut & Appearance

    private func registerShortcut(_ shortcut: GlobalShortcut) {
        hotKeyManager?.register(
            shortcut: shortcut,
            onPressed: { [weak self] in
                self?.overlayController?.handleMainHotKeyPressed()
            },
            onReleased: { [weak self] in
                self?.overlayController?.handleMainHotKeyReleased()
            }
        )
        if let peekShortcut = store?.settings.peekShortcut {
            hotKeyManager?.registerDedicatedPeek(
                shortcut: peekShortcut,
                onPressed: { [weak self] in
                    self?.overlayController?.handleDedicatedPeekPressed()
                },
                onReleased: { [weak self] in
                    self?.overlayController?.handleDedicatedPeekReleased()
                }
            )
        } else {
            hotKeyManager?.unregisterDedicatedPeek()
        }
        if case .failed(_, _, let explanation) = hotKeyManager?.status {
            store?.errorBanner = explanation
        }
        statusBarController?.updateButtonAppearance()
    }

    private func applyDockVisibility(_ showInDock: Bool) {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
    }

    private func applyAppAppearance(_ preference: AppearancePreference) {
        SystemAppearanceObserver.shared.refresh()
        let effectiveScheme = SystemAppearanceObserver.effectiveColorScheme(for: preference)
        let targetAppearance = NSAppearance(named: effectiveScheme == .dark ? .darkAqua : .aqua)
        // Always assign explicit aqua / darkAqua resolved from live macOS System preference so
        // switching Light -> Dark -> System updates overlay, settings, popovers, and AppKit views instantly.
        NSApp.appearance = targetAppearance
        overlayController?.applyAppearancePreference(preference)
        settingsWindow?.appearance = targetAppearance
    }

    private func syncLoginItemStatusFromSystem() {
        guard let store else { return }
        let enabled = SMAppService.mainApp.status == .enabled
        if store.settings.launchAtLogin != enabled {
            store.updateLaunchAtLogin(enabled)
        }
    }

    // MARK: - Settings Window

    func openSettingsWindow(initialTab: SettingsTab? = nil) {
        guard let store, let hotKeyManager else { return }
        if let initialTab {
            store.requestedSettingsTab = initialTab
        }

        if let existing = settingsWindow {
            store.isSettingsWindowVisible = true
            existing.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
            applyAppAppearance(store.settings.appearancePreference)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView(store: store, hotKeyManager: hotKeyManager)
        let hostingController = NSHostingController(rootView: settingsView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Summon Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.minSize = NSSize(width: 720, height: 600)
        window.setContentSize(NSSize(width: 860, height: 720))
        window.center()
        window.isReleasedWhenClosed = false
        // Float above both OverlayPanel (.floating) and PinnedCardPanels (.floating + 2) so Settings is never obscured.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
        window.delegate = self

        self.settingsWindow = window
        store.isSettingsWindowVisible = true
        applyAppAppearance(store.settings.appearancePreference)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if let closedWindow = notification.object as? NSWindow, closedWindow === settingsWindow {
            store?.isSettingsWindowVisible = false
        }
    }

    // MARK: - Standard Main Menu (Guarantees Cmd+C/V/X/Z/A work inside LSUIElement nonactivatingPanel!)

    private func installStandardMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Summon", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit Summon", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let pastePlain = NSMenuItem(
            title: "Paste as Plain Text",
            action: #selector(NSTextView.pasteAsPlainText(_:)),
            keyEquivalent: "V"
        )
        pastePlain.keyEquivalentModifierMask = [.command, .option, .shift]
        editMenu.addItem(pastePlain)
        editMenu.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

// MARK: - Modern Mac App Store Launch at Login Helper (SMAppService)

@MainActor
public enum LoginItemManager {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    public static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Enabled — starts automatically when you log in."
        case .notRegistered:
            return "Off"
        case .requiresApproval:
            return "Requires approval in System Settings → General → Login Items."
        case .notFound:
            return "Unavailable in this build environment."
        @unknown default:
            return "Unknown status"
        }
    }

    public static func setEnabled(_ enabled: Bool) -> Result<Void, Error> {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return .success(())
        } catch {
            return .failure(error)
        }
    }
}
