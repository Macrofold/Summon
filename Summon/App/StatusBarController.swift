import Foundation
import AppKit

/// Menu bar status item controller with Show Canvas, Settings, Quit, and Unsaved warning indicator (§4.1, §7.2).
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let store: CanvasStore
    private let hotKeyManager: GlobalHotKeyManager
    private let statusItem: NSStatusItem
    private let menu: NSMenu

    var onToggleOverlay: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onQuitRequested: (() -> Void)?

    init(store: CanvasStore, hotKeyManager: GlobalHotKeyManager) {
        self.store = store
        self.hotKeyManager = hotKeyManager
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem.autosaveName = "SummonStatusItem"
        self.statusItem.isVisible = true
        self.menu = NSMenu()
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        updateButtonAppearance()
    }

    func updateButtonAppearance() {
        guard let button = statusItem.button else { return }

        let hasPersistenceFailure = (store.persistenceError != nil)
        let symbolName = hasPersistenceFailure
            ? "exclamationmark.triangle.fill"
            : "square.on.square"

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Summon") {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            let configured = image.withSymbolConfiguration(config) ?? image
            configured.isTemplate = !hasPersistenceFailure
            button.image = configured
            button.contentTintColor = hasPersistenceFailure ? .systemOrange : nil
        }

        if hasPersistenceFailure {
            button.toolTip = "Summon — Unsaved changes (storage error)"
        } else {
            let shortcutText = KeyCodeTranslator.displayString(for: store.settings.shortcut)
            button.toolTip = "Summon (\(shortcutText))"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        updateButtonAppearance()

        let shortcutDisplay = KeyCodeTranslator.displayString(for: store.settings.shortcut)
        let showTitle = store.isOverlayVisible
            ? "Hide Canvas  (\(shortcutDisplay))"
            : "Show Canvas  (\(shortcutDisplay))"
        let showItem = NSMenuItem(title: showTitle, action: #selector(handleToggleOverlay), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        // Active profile summary
        let profileInfo = NSMenuItem(
            title: "Profile: \(store.activeProfile.name) (\(store.activeProfileCardsSorted.count))",
            action: nil,
            keyEquivalent: ""
        )
        profileInfo.isEnabled = false
        menu.addItem(profileInfo)

        // Surface unmistakable Unsaved indicator & retry action when persistence failed (§7.2)
        if let err = store.persistenceError {
            menu.addItem(.separator())
            let unsavedHeader = NSMenuItem(title: "⚠︎ Unsaved Changes — Storage Error", action: nil, keyEquivalent: "")
            unsavedHeader.isEnabled = false
            menu.addItem(unsavedHeader)

            let retryItem = NSMenuItem(title: "Retry Save Now", action: #selector(handleRetrySave), keyEquivalent: "")
            retryItem.target = self
            retryItem.toolTip = err
            menu.addItem(retryItem)
        }

        // Surface global shortcut registration failure clearly (§4.1)
        if case .failed = hotKeyManager.status {
            menu.addItem(.separator())
            let warningItem = NSMenuItem(title: "⚠︎ Shortcut Conflict — Open Settings", action: #selector(handleOpenSettings), keyEquivalent: "")
            warningItem.target = self
            menu.addItem(warningItem)
        }

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let dockItem = NSMenuItem(title: "Show App in Dock", action: #selector(handleToggleDock), keyEquivalent: "")
        dockItem.target = self
        dockItem.state = store.settings.showInDock ? .on : .off
        menu.addItem(dockItem)

        let aboutItem = NSMenuItem(title: "About Summon", action: #selector(handleAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Summon", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func handleToggleOverlay() {
        onToggleOverlay?()
    }

    @objc private func handleRetrySave() {
        store.retrySave()
        updateButtonAppearance()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleToggleDock() {
        store.updateShowInDock(!store.settings.showInDock)
    }

    @objc private func handleAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func handleQuit() {
        onQuitRequested?()
    }
}
