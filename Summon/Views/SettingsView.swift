import SwiftUI
import AppKit

/// Native macOS Settings window featuring the full 18-theme Visual Gallery, System/Light/Dark mode selector,
/// Global Shortcut Recorder, Launch at Login, Reading Text Scale, and Local Storage & Privacy overview.
struct SettingsView: View {
    let store: CanvasStore
    let hotKeyManager: GlobalHotKeyManager

    @State private var loginItemError: String?
    @State private var hasAccessibilityAccess: Bool = AutoPasteService.hasAccessibilityPermission
    @State private var tooltipManager = SummonTooltipManager()

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                SettingsThemedContent(
                    store: store,
                    hotKeyManager: hotKeyManager,
                    loginItemError: $loginItemError,
                    hasAccessibilityAccess: $hasAccessibilityAccess
                )
                .frame(width: geo.size.width, height: geo.size.height)

                SummonTooltipOverlayHost(manager: tooltipManager, containerSize: geo.size)
            }
        }
        .environment(\.summonTooltipManager, tooltipManager)
        .applyAppTheme(store: store)
        .onAppear {
            hasAccessibilityAccess = AutoPasteService.hasAccessibilityPermission
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            hasAccessibilityAccess = AutoPasteService.hasAccessibilityPermission
        }
    }
}

private struct SettingsThemedContent: View {
    let store: CanvasStore
    let hotKeyManager: GlobalHotKeyManager
    @Binding var loginItemError: String?
    @Binding var hasAccessibilityAccess: Bool
    @State private var selectedTab: SettingsTab = .appearance
    @State private var isExportSheetOpen = false
    @State private var isInspectingImport = false
    @State private var pendingImportPayload: ValidatedImportPayload?
    @State private var exchangeStatusMessage: String?
    @State private var exchangeErrorMessage: String?
    @State private var isConfirmingClearBrowserData = false
    @State private var browserDataStatusMessage: String?
    @Environment(\.resolvedTheme) private var resolvedTheme

    var body: some View {
        VStack(spacing: 0) {
            // Lumen Settings Navigation Header: Summon Foil-Key Lockup + Crisp Hairline Tab Bar
            HStack(spacing: 12) {
                SummonBrandLockupView(markSize: 20, wordmarkSize: 15.5)

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    ForEach(SettingsTab.allCases) { tab in
                        let active = (selectedTab == tab)
                        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                        Button {
                            selectedTab = tab
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 11, weight: .medium))
                                Text(tab.rawValue)
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: active ? .semibold : .medium))
                            }
                            .foregroundStyle(active ? resolvedTheme.textPrimary : resolvedTheme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(shape.fill(active ? resolvedTheme.panelSurface : Color.clear))
                            .overlay(shape.strokeBorder(active ? resolvedTheme.border : Color.clear, lineWidth: 1))
                            .shadow(color: active ? Color.black.opacity(resolvedTheme.isDark ? 0.20 : 0.05) : .clear, radius: 2, y: 1)
                            .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl + 2, style: .continuous)
                        .fill(resolvedTheme.subtleFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl + 2, style: .continuous)
                        .strokeBorder(resolvedTheme.border, lineWidth: 1)
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(resolvedTheme.panelHeader)

            Divider().overlay(resolvedTheme.border)

            // Active Tab Body
            Group {
                switch selectedTab {
                case .appearance:
                    ThemeStudioView(store: store)
                case .shortcut:
                    shortcutTab
                case .general:
                    generalTab
                case .ai:
                    AISettingsTabView(store: store)
                case .storage:
                    privacyTab
                case .account:
                    AccountSettingsTabView(store: store)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onAppear {
            if let requested = store.requestedSettingsTab {
                selectedTab = requested
                store.requestedSettingsTab = nil
            }
        }
        .onChange(of: store.requestedSettingsTab) { _, nextTab in
            if let nextTab {
                selectedTab = nextTab
                store.requestedSettingsTab = nil
            }
        }
        .frame(minWidth: 720, idealWidth: 860, minHeight: 600, idealHeight: 720)
        .background(resolvedTheme.panelSurface)
        .sheet(isPresented: $isExportSheetOpen) {
            ExportWorkspaceSheet(
                store: store,
                scope: .workspace,
                profileName: nil,
                onCompleted: { msg in
                    exchangeStatusMessage = msg
                    exchangeErrorMessage = nil
                },
                onDismiss: {
                    isExportSheetOpen = false
                }
            )
            .applyAppTheme(store: store)
        }
        .sheet(isPresented: Binding(
            get: { pendingImportPayload != nil },
            set: { if !$0 && !store.isExchangeOperationBusy { pendingImportPayload = nil } }
        )) {
            if let payload = pendingImportPayload {
                ImportPreviewSheet(
                    store: store,
                    payload: payload,
                    onCompleted: { result in
                        let cardWord = result.importedCardCount == 1 ? "card" : "cards"
                        let imagePart = result.importedImageCount > 0
                            ? " and \(result.importedImageCount) \(result.importedImageCount == 1 ? "image" : "images")"
                            : ""
                        exchangeStatusMessage = "Imported \(result.importedCardCount) \(cardWord)\(imagePart)."
                        exchangeErrorMessage = nil
                    },
                    onDismiss: {
                        pendingImportPayload = nil
                    }
                )
                .applyAppTheme(store: store)
            }
        }
    }

    // MARK: - Shortcut Tab (§4.1)

    private var shortcutTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SummonSectionCard(
                    eyebrow: "Global Shortcut",
                    title: "Summon Overlay Hotkey",
                    subtitle: "Press this shortcut from any app to show or hide your floating board."
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            SummonKeycapView(
                                label: KeyCodeTranslator.displayString(for: store.settings.shortcut),
                                height: 28,
                                showFoilEdge: true
                            )

                            ShortcutRecorderControl(
                                shortcut: store.settings.shortcut,
                                hotKeyManager: hotKeyManager,
                                onRecorded: { newShortcut in
                                    store.updateShortcut(newShortcut)
                                }
                            )

                            Spacer()

                            Button("Reset to ⌃Space") {
                                store.updateShortcut(.defaultShortcut)
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            .disabled(store.settings.shortcut == .defaultShortcut)
                        }

                        statusBanner

                        if let advisory = hotKeyManager.conflictAdvisory {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "info.circle")
                                    .foregroundStyle(resolvedTheme.textSecondary)
                                    .padding(.top, 2)
                                Text(advisory)
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .fill(resolvedTheme.subtleFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .strokeBorder(resolvedTheme.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch hotKeyManager.status {
        case .registered(let shortcut):
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Registered globally as \(KeyCodeTranslator.displayString(for: shortcut))")
                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                    .foregroundStyle(resolvedTheme.textPrimary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .fill(Color.green.opacity(resolvedTheme.isDark ? 0.14 : 0.09))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .strokeBorder(Color.green.opacity(0.28), lineWidth: 1)
            )

        case .failed(_, _, let explanation):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                Text(explanation)
                    .font(LumenFontRegistry.uiFont(size: 12))
                    .foregroundStyle(resolvedTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .fill(Color.orange.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.30), lineWidth: 1)
            )

        case .unregistered:
            Text("No shortcut registered.")
                .font(LumenFontRegistry.uiFont(size: 12))
                .foregroundStyle(resolvedTheme.textSecondary)
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SummonSectionCard(eyebrow: "Startup", title: "Launch & Menu Bar") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: Binding(
                            get: { store.settings.launchAtLogin },
                            set: { newValue in
                                switch LoginItemManager.setEnabled(newValue) {
                                case .success:
                                    loginItemError = nil
                                    store.updateLaunchAtLogin(newValue)
                                case .failure(let error):
                                    loginItemError = error.localizedDescription
                                }
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Launch Summon at login")
                                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                Text(LoginItemManager.statusDescription)
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            }
                        }
                        .toggleStyle(.switch)

                        if let loginItemError {
                            Text(loginItemError)
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(.orange)
                        }

                        Divider().overlay(resolvedTheme.border)

                        Toggle(isOn: Binding(
                            get: { store.settings.showInDock },
                            set: { store.updateShowInDock($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show app icon in Dock")
                                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                Text("Helpful if your MacBook menu bar is crowded near the notch. Off keeps the app menu-bar only.")
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            }
                        }
                        .toggleStyle(.switch)
                    }
                }

                SummonSectionCard(eyebrow: "Behavior", title: "Hold-to-Peek, Pinning & Context Switching") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: Binding(
                            get: { store.settings.holdToPeekEnabled },
                            set: { store.updateHoldToPeek(enabled: $0, thresholdMs: store.settings.holdToPeekMs) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hold global shortcut to Peek without stealing focus")
                                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                Text("Quick tap opens Summon interactively; holding past the threshold shows the board non-key and hides on release.")
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            }
                        }
                        .toggleStyle(.switch)

                        if store.settings.holdToPeekEnabled {
                            HStack(spacing: 10) {
                                Text("Hold threshold")
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                                Spacer()
                                Slider(
                                    value: Binding(
                                        get: { Double(store.settings.holdToPeekMs) },
                                        set: { store.updateHoldToPeek(enabled: true, thresholdMs: Int($0)) }
                                    ),
                                    in: 350...1000,
                                    step: 50
                                )
                                .frame(width: 160)
                                Text("\(store.settings.holdToPeekMs) ms")
                                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .medium))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                    .frame(width: 56, alignment: .trailing)
                            }
                            .padding(.top, 2)
                        }

                        Divider().overlay(resolvedTheme.border)

                        Toggle("Auto-switch profile for linked frontmost apps", isOn: Binding(
                            get: { store.settings.autoSwitchProfiles },
                            set: { store.updateAutoSwitchProfiles($0) }
                        ))
                        .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                        .toggleStyle(.switch)

                        Toggle("Restore pinned cards on relaunch", isOn: Binding(
                            get: { store.settings.restorePinsOnLaunch },
                            set: { store.updateRestorePinsOnLaunch($0) }
                        ))
                        .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                        .toggleStyle(.switch)

                        Text("Canvas tip: Cards, zones, and floating panels move freely by default. Hold Shift while dragging or resizing to snap to the 16-pt alignment grid.")
                            .font(LumenFontRegistry.uiFont(size: 11.5))
                            .foregroundStyle(resolvedTheme.textSecondary)
                            .padding(.top, 2)
                    }
                }

                if AutoPasteService.isSupportedInBuild {
                    SummonSectionCard(
                        eyebrow: "Direct Build",
                        title: "Auto-Paste (⌘V)",
                        subtitle: "Clicking a snippet copies its resolved text, restores focus to your previous app, and presses ⌘V automatically. Hold ⌥+Click anytime to copy without pasting."
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Paste automatically into active app", isOn: Binding(
                                get: { store.settings.autoPasteEnabled },
                                set: { store.updateAutoPasteEnabled($0) }
                            ))
                            .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                            .toggleStyle(.switch)

                            if hasAccessibilityAccess {
                                Label("Accessibility granted — Auto-Paste active", systemImage: "checkmark.circle.fill")
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                    .foregroundStyle(.green)
                            } else {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Label("Accessibility permission required for Auto-Paste", systemImage: "exclamationmark.triangle.fill")
                                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                            .foregroundStyle(.orange)
                                        Spacer()
                                        Button("Grant Access…") {
                                            AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                                        }
                                        .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                        Button("Refresh") {
                                            hasAccessibilityAccess = AutoPasteService.hasAccessibilityPermission
                                        }
                                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                    }
                                    Text("Tip: On unsigned local builds, if the toggle is already ON in Accessibility, remove the old entry with ‘–’ and re-add this app.")
                                        .font(LumenFontRegistry.uiFont(size: 11))
                                        .foregroundStyle(resolvedTheme.textSecondary)
                                }
                            }
                        }
                    }
                }

                SummonSectionCard(
                    eyebrow: "Reading & Accessibility",
                    title: "Reading Text Size",
                    subtitle: "Enlarges text in the editor, master list, search results, and hover descriptions without changing saved card dimensions."
                ) {
                    SummonSegmentedControl(
                        options: ReadingTextScale.allCases,
                        selection: Binding(
                            get: { store.settings.readingTextScale },
                            set: { store.updateReadingTextScale($0) }
                        ),
                        label: { $0.displayName }
                    )
                }

                #if DIRECT_DISTRIBUTION
                SummonSectionCard(eyebrow: "Updates", title: "Summon Direct") {
                    let updater = SummonDirectUpdateService.shared
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Version \(updater.currentVersion)")
                                .font(LumenFontRegistry.monoFont(size: 12, weight: .medium))
                                .foregroundStyle(resolvedTheme.textPrimary)
                            switch updater.status {
                            case .idle:
                                Text("On-demand check against official GitHub Releases (zero background telemetry).")
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            case .checking:
                                Text("Checking for updates…")
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            case .upToDate(let current):
                                Text("You’re up to date (v\(current)).")
                                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                                    .foregroundStyle(.green)
                            case .updateAvailable(let version, let url):
                                HStack(spacing: 8) {
                                    Text("Summon Direct v\(version) is available.")
                                        .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                                        .foregroundStyle(resolvedTheme.iconAccent)
                                    Button("Download Release ↗") {
                                        NSWorkspace.shared.open(url)
                                    }
                                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                }
                            case .failed(let msg):
                                Text(msg)
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        Button("Check for Updates…") {
                            Task { await updater.checkForUpdates() }
                        }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        .disabled(updater.status == .checking)
                    }
                }
                #endif

                // Lumen rule: Advanced controls live in a muted dashed well, collapsed by default
                SummonAdvancedDisclosureWell(
                    title: "Advanced · Developer Mode",
                    subtitle: "Raw AI logs and diagnostic controls",
                    initiallyExpanded: store.settings.developerMode
                ) {
                    Toggle(isOn: Binding(
                        get: { store.settings.developerMode },
                        set: { store.updateDeveloperMode($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable Developer Mode")
                                .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                                .foregroundStyle(resolvedTheme.textPrimary)
                            Text("Reveals Raw AI Logs and diagnostic controls inside AI Chat and Task windows. Off by default.")
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(resolvedTheme.textSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                }
            }
            .padding(.bottom, 10)
        }
    }

    // MARK: - Privacy & Storage Tab

    private var privacyTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SummonSectionCard(
                    eyebrow: "Privacy",
                    title: "Local-First & Sandboxed",
                    subtitle: "Works 100% locally without an account. Zero telemetry, zero background app scanning, and optional Pro Cloud Sync only when you sign in."
                ) {
                    VStack(spacing: 8) {
                        storageMetricRow(label: "Active Theme", value: "\(store.activeTheme.name) (\(resolvedTheme.isDark ? "Dark" : "Light"))")
                        Divider().overlay(resolvedTheme.border)
                        storageMetricRow(label: "Profiles & Cards", value: "\(store.profiles.count) profiles · \(store.totalCardCount) cards")
                        Divider().overlay(resolvedTheme.border)
                        storageMetricRow(
                            label: "Clipboard Behavior",
                            value: (AutoPasteService.isSupportedInBuild && store.settings.autoPasteEnabled && hasAccessibilityAccess)
                                ? "Copies & auto-pastes ⌘V (Direct build)"
                                : "Writes only on explicit copy"
                        )
                        Divider().overlay(resolvedTheme.border)
                        storageMetricRow(label: "Storage Mode", value: store.persistence.storageLocation.backingKind.displayName)
                        Divider().overlay(resolvedTheme.border)
                        HStack(spacing: 8) {
                            Text("Workspace Folder")
                                .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                .foregroundStyle(resolvedTheme.textSecondary)
                            Spacer()
                            Text(store.persistence.baseDirectory.path)
                                .font(LumenFontRegistry.monoFont(size: 10.5, weight: .regular))
                                .foregroundStyle(resolvedTheme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 280, alignment: .trailing)
                            Button("Reveal") {
                                let target = FileManager.default.fileExists(atPath: store.persistence.databaseFileURL.path)
                                    ? store.persistence.databaseFileURL
                                    : store.persistence.baseDirectory
                                NSWorkspace.shared.activateFileViewerSelecting([target])
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        }
                        Divider().overlay(resolvedTheme.border)
                        HStack {
                            Text("Storage Health")
                                .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                .foregroundStyle(resolvedTheme.textSecondary)
                            Spacer()
                            if let err = store.persistenceError {
                                Text("Error: \(err)")
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                    .foregroundStyle(.orange)
                            } else {
                                Label("All changes saved locally", systemImage: "checkmark.circle.fill")
                                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }

                SummonSectionCard(
                    eyebrow: "Portability",
                    title: "Import & Export (.summon.json)",
                    subtitle: "Back up your workspace or transfer profiles, cards, label images, and custom themes cleanly between macOS and Windows."
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                exchangeStatusMessage = nil
                                exchangeErrorMessage = nil
                                isExportSheetOpen = true
                            } label: {
                                Label("Export Workspace…", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(SummonPrimaryButtonStyle(compact: true))

                            Button {
                                beginImportFromSettings()
                            } label: {
                                Label(isInspectingImport ? "Inspecting…" : "Import…", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            .disabled(isInspectingImport)
                        }

                        if let exchangeStatusMessage {
                            Label(exchangeStatusMessage, systemImage: "checkmark.circle.fill")
                                .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                                .foregroundStyle(.green)
                        }
                        if let exchangeErrorMessage {
                            Label(exchangeErrorMessage, systemImage: "exclamationmark.triangle.fill")
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(.orange)
                        }
                    }
                }

                SummonSectionCard(
                    eyebrow: "Local WebKit",
                    title: "Embedded Browser Data",
                    subtitle: "Browser cards share a persistent WebKit cookie & storage session on this Mac (never exported or synced)."
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        if isConfirmingClearBrowserData {
                            HStack(spacing: 8) {
                                Text("Sign out of all Browser cards and clear cache?")
                                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                                    .foregroundStyle(.red)
                                Spacer()
                                Button("Cancel") {
                                    isConfirmingClearBrowserData = false
                                }
                                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                Button("Confirm Clear", role: .destructive) {
                                    isConfirmingClearBrowserData = false
                                    BrowserSession.clearAllBrowsingData {
                                        browserDataStatusMessage = "Browser cookies and cache cleared."
                                    }
                                }
                                .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                            }
                        } else {
                            Button("Clear Browser Cookies & Cache…", role: .destructive) {
                                browserDataStatusMessage = nil
                                isConfirmingClearBrowserData = true
                            }
                            .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                        }

                        if let browserDataStatusMessage {
                            Label(browserDataStatusMessage, systemImage: "checkmark.circle.fill")
                                .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
            .padding(.bottom, 10)
        }
    }

    private func storageMetricRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                .foregroundStyle(resolvedTheme.textSecondary)
            Spacer()
            Text(value)
                .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                .foregroundStyle(resolvedTheme.textPrimary)
        }
    }

    private func beginImportFromSettings() {
        guard !isInspectingImport else { return }
        exchangeStatusMessage = nil
        exchangeErrorMessage = nil
        guard let url = WorkspaceExchangePanelHelper.presentImportOpenPanel(store: store) else {
            return
        }
        isInspectingImport = true
        Task.detached(priority: .userInitiated) {
            do {
                let validated = try WorkspaceExchangeService.inspectImportFile(at: url)
                await MainActor.run {
                    isInspectingImport = false
                    pendingImportPayload = validated
                }
            } catch {
                await MainActor.run {
                    isInspectingImport = false
                    exchangeErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Interactive Keyboard Shortcut Recorder (§4.1)

private struct ShortcutRecorderControl: View {
    let shortcut: GlobalShortcut
    let hotKeyManager: GlobalHotKeyManager
    let onRecorded: (GlobalShortcut) -> Void

    @State private var isRecording = false
    @State private var localMonitor: Any?
    @State private var recorderHint: String?
    @State private var recordingWindowNumber: Int?
    @Environment(\.resolvedTheme) private var resolvedTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Single-Command system/editing shortcuts that would break basic macOS usage if hijacked globally.
    private static let reservedSingleCommandKeyCodes: Set<UInt16> = [
        12, // Q (Quit)
        13, // W (Close Window)
        4,  // H (Hide)
        46, // M (Minimize)
        8,  // C (Copy)
        9,  // V (Paste)
        7,  // X (Cut)
        6,  // Z (Undo)
        0   // A (Select All)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if isRecording {
                    stopRecording(restoreHotKeys: true)
                } else {
                    startRecording()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isRecording ? "record.circle.fill" : "keyboard")
                        .foregroundStyle(isRecording ? .red : resolvedTheme.textSecondary)
                    Text(isRecording ? "Press new shortcut… (Esc cancels)" : KeyCodeTranslator.displayString(for: shortcut))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(resolvedTheme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: resolvedTheme.traits.controlCornerRadius, style: .continuous)
                        .fill(isRecording ? resolvedTheme.accent.opacity(0.18) : resolvedTheme.subtleFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: resolvedTheme.traits.controlCornerRadius, style: .continuous)
                        .strokeBorder(isRecording ? resolvedTheme.accent : resolvedTheme.border, lineWidth: isRecording ? 1.8 : 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Record global shortcut, currently \(KeyCodeTranslator.accessibleDescription(for: shortcut))")

            if let recorderHint {
                Text(recorderHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear {
            stopRecording(restoreHotKeys: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            if isRecording, matchesRecorderWindow(note) {
                stopRecording(restoreHotKeys: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            if isRecording, matchesRecorderWindow(note) {
                stopRecording(restoreHotKeys: true)
            }
        }
    }

    private func matchesRecorderWindow(_ note: Notification) -> Bool {
        guard let targetNum = recordingWindowNumber,
              let window = note.object as? NSWindow else {
            return true
        }
        return window.windowNumber == targetNum
    }

    private func startRecording() {
        stopRecording(restoreHotKeys: false)
        isRecording = true
        recorderHint = nil
        recordingWindowNumber = NSApp.keyWindow?.windowNumber
        hotKeyManager.suspendForRecording()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stopRecording(restoreHotKeys: true)
                return nil
            }

            let mods = KeyCodeTranslator.carbonModifiers(from: event.modifierFlags)
            let isFunctionKey = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].contains(Int(event.keyCode))
            let hasPrimaryModifier = (mods & (GlobalShortcut.controlMask | GlobalShortcut.optionMask | GlobalShortcut.commandMask)) != 0
            guard hasPrimaryModifier || isFunctionKey else {
                recorderHint = "Include Control, Option, or Command with your key."
                return nil
            }

            if mods == GlobalShortcut.commandMask && Self.reservedSingleCommandKeyCodes.contains(event.keyCode) {
                recorderHint = "Standard macOS shortcuts (⌘Q, ⌘W, ⌘C, ⌘V, ⌘X, ⌘Z, ⌘A, ⌘H, ⌘M) cannot be used globally. Add Shift, Option, or Control."
                return nil
            }

            let recorded = GlobalShortcut(keyCode: UInt32(event.keyCode), carbonModifiers: mods)
            stopRecording(restoreHotKeys: false)
            onRecorded(recorded)
            return nil
        }
    }

    private func stopRecording(restoreHotKeys: Bool) {
        let wasRecording = isRecording
        isRecording = false
        recordingWindowNumber = nil
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if wasRecording && restoreHotKeys {
            hotKeyManager.resumeAfterRecording()
        }
    }
}
