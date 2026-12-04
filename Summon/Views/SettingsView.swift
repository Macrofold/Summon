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
    }
}

private struct SettingsThemedContent: View {
    let store: CanvasStore
    let hotKeyManager: GlobalHotKeyManager
    @Binding var loginItemError: String?
    @Binding var hasAccessibilityAccess: Bool
    @State private var isExportSheetOpen = false
    @State private var pendingImportPayload: ValidatedImportPayload?
    @State private var exchangeStatusMessage: String?
    @State private var exchangeErrorMessage: String?
    @State private var isConfirmingClearBrowserData = false
    @State private var browserDataStatusMessage: String?
    @Environment(\.resolvedTheme) private var resolvedTheme

    var body: some View {
        TabView {
            ThemeStudioView(store: store)
                .tabItem {
                    Label("Themes & Appearance", systemImage: "paintpalette")
                }

            shortcutTab
                .tabItem {
                    Label("Shortcut", systemImage: "command")
                }

            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            AISettingsTabView(store: store)
                .tabItem {
                    Label("AI & Agents", systemImage: "sparkles")
                }

            privacyTab
                .tabItem {
                    Label("Privacy & Storage", systemImage: "lock.shield")
                }

            AccountSettingsTabView(store: store)
                .tabItem {
                    Label("Account", systemImage: "person.crop.circle")
                }
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 700, minHeight: 580, idealHeight: 680)
        .background(resolvedTheme.panelSurface)
    }

    // MARK: - Shortcut Tab (§4.1)

    private var shortcutTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Overlay Global Shortcut")
                    .font(AppTypography.title(.standard, traits: resolvedTheme.traits))
                    .foregroundStyle(resolvedTheme.textPrimary)
                Text("Press this shortcut from any app to show or hide Summon.")
                    .font(.system(size: 12))
                    .foregroundStyle(resolvedTheme.textSecondary)
            }

            HStack(spacing: 12) {
                ShortcutRecorderControl(
                    shortcut: store.settings.shortcut,
                    onRecorded: { newShortcut in
                        store.updateShortcut(newShortcut)
                    }
                )

                Button("Reset to ⌃Space") {
                    store.updateShortcut(.defaultShortcut)
                }
                .disabled(store.settings.shortcut == .defaultShortcut)
            }

            statusBanner

            if let advisory = hotKeyManager.conflictAdvisory {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(resolvedTheme.textSecondary)
                        .padding(.top, 2)
                    Text(advisory)
                        .font(.system(size: 11.5))
                        .foregroundStyle(resolvedTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: resolvedTheme.traits.controlCornerRadius, style: .continuous)
                        .fill(resolvedTheme.subtleFill)
                )
            }

            Spacer()
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private var statusBanner: some View {
        switch hotKeyManager.status {
        case .registered(let shortcut):
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Registered globally as \(KeyCodeTranslator.displayString(for: shortcut))")
                    .font(.system(size: 12.5, weight: .medium))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: resolvedTheme.traits.controlCornerRadius, style: .continuous)
                    .fill(Color.green.opacity(0.11))
            )

        case .failed(_, _, let explanation):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                Text(explanation)
                    .font(.system(size: 12))
                    .foregroundStyle(resolvedTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: resolvedTheme.traits.controlCornerRadius, style: .continuous)
                    .fill(Color.orange.opacity(0.14))
            )

        case .unregistered:
            Text("No shortcut registered.")
                .font(.system(size: 12))
                .foregroundStyle(resolvedTheme.textSecondary)
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        Form {
            Section("Startup") {
                Toggle("Launch Summon at login", isOn: Binding(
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
                ))
                Text(LoginItemManager.statusDescription)
                    .font(.system(size: 11.5))
                    .foregroundStyle(resolvedTheme.textSecondary)

                if let loginItemError {
                    Text(loginItemError)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.orange)
                }

                Toggle("Show app icon in Dock", isOn: Binding(
                    get: { store.settings.showInDock },
                    set: { store.updateShowInDock($0) }
                ))
                Text("Helpful if your MacBook menu bar is crowded near the notch. Off keeps the app menu-bar only.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(resolvedTheme.textSecondary)
            }

            Section("Hold-to-Peek, Pinning & Context Switching") {
                Toggle("Hold global shortcut to Peek without stealing focus", isOn: Binding(
                    get: { store.settings.holdToPeekEnabled },
                    set: { store.updateHoldToPeek(enabled: $0, thresholdMs: store.settings.holdToPeekMs) }
                ))
                if store.settings.holdToPeekEnabled {
                    HStack {
                        Text("Hold threshold")
                        Spacer()
                        Slider(
                            value: Binding(
                                get: { Double(store.settings.holdToPeekMs) },
                                set: { store.updateHoldToPeek(enabled: true, thresholdMs: Int($0)) }
                            ),
                            in: 350...1000,
                            step: 50
                        )
                        .frame(width: 150)
                        Text("\(store.settings.holdToPeekMs) ms")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 54, alignment: .trailing)
                    }
                }
                Text("Quick tap opens Summon interactively; holding past the threshold shows the overlay non-key and dismisses when released without interrupting your active app.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(resolvedTheme.textSecondary)

                Toggle("Auto-switch profile for linked frontmost apps", isOn: Binding(
                    get: { store.settings.autoSwitchProfiles },
                    set: { store.updateAutoSwitchProfiles($0) }
                ))

                Toggle("Restore pinned cards on relaunch", isOn: Binding(
                    get: { store.settings.restorePinsOnLaunch },
                    set: { store.updateRestorePinsOnLaunch($0) }
                ))
            }

            if AutoPasteService.isSupportedInBuild {
                Section("Auto-Paste (Direct Build)") {
                    Toggle("Paste automatically into active app", isOn: Binding(
                        get: { store.settings.autoPasteEnabled },
                        set: { store.updateAutoPasteEnabled($0) }
                    ))
                    Text("Clicking a card copies its resolved text, restores focus to your previous app, and presses ⌘V automatically. Hold ⌥+Click anytime to copy without pasting.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(resolvedTheme.textSecondary)

                    HStack(spacing: 10) {
                        if hasAccessibilityAccess {
                            Label("Accessibility granted — Auto-Paste active", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.green)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 10) {
                                    Label("Accessibility permission required for Auto-Paste", systemImage: "exclamationmark.triangle.fill")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.orange)
                                    Spacer()
                                    Button("Grant Access…") {
                                        AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                                    }
                                    .controlSize(.small)
                                    Button("Refresh") {
                                        hasAccessibilityAccess = AutoPasteService.hasAccessibilityPermission
                                    }
                                    .controlSize(.small)
                                }
                                Text("Tip: On unsigned local builds, if the toggle is already ON in Accessibility, click ‘–’ to remove the old entry and click ‘+’ to re-add this app.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                            }
                        }
                    }
                }
            }

            Section("Reading & Accessibility") {
                Picker("Reading Text Size", selection: Binding(
                    get: { store.settings.readingTextScale },
                    set: { store.updateReadingTextScale($0) }
                )) {
                    ForEach(ReadingTextScale.allCases, id: \.self) { scale in
                        Text(scale.displayName).tag(scale)
                    }
                }
                .pickerStyle(.segmented)

                Text("Enlarges text in the editor, master list, search results, and descriptions without changing saved card dimensions.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(resolvedTheme.textSecondary)
            }

            Section("Developer") {
                Toggle("Developer Mode", isOn: Binding(
                    get: { store.settings.developerMode },
                    set: { store.updateDeveloperMode($0) }
                ))
                Text("Reveals Raw AI Logs and diagnostic controls inside AI Chat and Task windows. Off by default for a clean experience.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(resolvedTheme.textSecondary)
            }

            #if DIRECT_DISTRIBUTION
            Section("Updates (Summon Direct)") {
                let updater = SummonDirectUpdateService.shared
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Version: \(updater.currentVersion)")
                            .font(.system(size: 12.5, weight: .medium))
                        switch updater.status {
                        case .idle:
                            Text("On-demand check against official GitHub Releases (no background telemetry).")
                                .font(.system(size: 11))
                                .foregroundStyle(resolvedTheme.textSecondary)
                        case .checking:
                            Text("Checking for updates…")
                                .font(.system(size: 11))
                                .foregroundStyle(resolvedTheme.textSecondary)
                        case .upToDate(let current):
                            Text("You’re up to date (v\(current)).")
                                .font(.system(size: 11))
                                .foregroundStyle(.green)
                        case .updateAvailable(let version, let url):
                            HStack(spacing: 6) {
                                Text("Summon Direct v\(version) is available.")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(resolvedTheme.accent)
                                Button("Download Release ↗") {
                                    NSWorkspace.shared.open(url)
                                }
                                .controlSize(.small)
                            }
                        case .failed(let msg):
                            Text(msg)
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    Button("Check for Updates…") {
                        Task { await updater.checkForUpdates() }
                    }
                    .controlSize(.small)
                    .disabled(updater.status == .checking)
                }
            }
            #endif
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Privacy & Storage Tab

    private var privacyTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(resolvedTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Local-First & Sandboxed")
                            .font(AppTypography.title(.standard, traits: resolvedTheme.traits))
                            .foregroundStyle(resolvedTheme.textPrimary)
                        Text("Works 100% locally without an account. Zero telemetry, zero background app scanning, and optional Pro Cloud Sync only when you sign in.")
                            .font(.system(size: 12))
                            .foregroundStyle(resolvedTheme.textSecondary)
                    }
                }

                Divider()

                LabeledContent("Active Theme") {
                    Text("\(store.activeTheme.name) (\(resolvedTheme.isDark ? "Dark" : "Light"))")
                }
                LabeledContent("Profiles") {
                    Text("\(store.profiles.count)")
                }
                LabeledContent("Total Cards") {
                    Text("\(store.totalCardCount)")
                }
                LabeledContent("Clipboard Behavior") {
                    if AutoPasteService.isSupportedInBuild && store.settings.autoPasteEnabled {
                        Text("Copies & auto-pastes ⌘V (Direct build)")
                            .foregroundStyle(resolvedTheme.textSecondary)
                    } else {
                        Text("Writes only on explicit copy")
                            .foregroundStyle(resolvedTheme.textSecondary)
                    }
                }
                LabeledContent("Storage Mode") {
                    Text(store.persistence.storageLocation.backingKind.displayName)
                        .foregroundStyle(resolvedTheme.textSecondary)
                }
                LabeledContent("Workspace Folder") {
                    HStack(spacing: 8) {
                        Text(store.persistence.baseDirectory.path)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(resolvedTheme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 320, alignment: .trailing)

                        Button("Reveal in Finder") {
                            let target = FileManager.default.fileExists(atPath: store.persistence.databaseFileURL.path)
                                ? store.persistence.databaseFileURL
                                : store.persistence.baseDirectory
                            NSWorkspace.shared.activateFileViewerSelecting([target])
                        }
                        .controlSize(.small)
                    }
                }
                LabeledContent("Storage Health") {
                    if let err = store.persistenceError {
                        Text("Error: \(err)")
                            .foregroundStyle(.orange)
                    } else {
                        Text("All changes saved locally")
                            .foregroundStyle(.green)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Import & Export (.summon.json)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(resolvedTheme.textPrimary)
                    Text("Back up your workspace or transfer profiles, cards, label images, and custom themes cleanly between macOS and Windows.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(resolvedTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            exchangeStatusMessage = nil
                            exchangeErrorMessage = nil
                            isExportSheetOpen = true
                        } label: {
                            Label("Export Workspace…", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            beginImportFromSettings()
                        } label: {
                            Label("Import…", systemImage: "square.and.arrow.down")
                        }
                    }

                    if let exchangeStatusMessage {
                        Label(exchangeStatusMessage, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.green)
                    }
                    if let exchangeErrorMessage {
                        Label(exchangeErrorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Embedded Browser Data")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(resolvedTheme.textPrimary)
                    Text("Browser cards share a persistent WebKit cookie & storage session on this Mac (never exported or synced).")
                        .font(.system(size: 11.5))
                        .foregroundStyle(resolvedTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if isConfirmingClearBrowserData {
                        HStack(spacing: 8) {
                            Text("Sign out of all Browser cards and clear cache?")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.red)
                            Button("Confirm Clear", role: .destructive) {
                                isConfirmingClearBrowserData = false
                                BrowserSession.clearAllBrowsingData {
                                    browserDataStatusMessage = "Browser cookies and cache cleared."
                                }
                            }
                            .controlSize(.small)
                            Button("Cancel") {
                                isConfirmingClearBrowserData = false
                            }
                            .controlSize(.small)
                        }
                    } else {
                        Button("Clear Browser Cookies & Cache…", role: .destructive) {
                            browserDataStatusMessage = nil
                            isConfirmingClearBrowserData = true
                        }
                    }

                    if let browserDataStatusMessage {
                        Label(browserDataStatusMessage, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.green)
                    }
                }

                Spacer(minLength: 8)
            }
            .padding(.top, 6)
        }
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
            set: { if !$0 { pendingImportPayload = nil } }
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

    private func beginImportFromSettings() {
        exchangeStatusMessage = nil
        exchangeErrorMessage = nil
        guard let url = WorkspaceExchangePanelHelper.presentImportOpenPanel(store: store) else {
            return
        }
        Task.detached(priority: .userInitiated) {
            do {
                let validated = try WorkspaceExchangeService.inspectImportFile(at: url)
                await MainActor.run {
                    pendingImportPayload = validated
                }
            } catch {
                await MainActor.run {
                    exchangeErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Interactive Keyboard Shortcut Recorder (§4.1)

private struct ShortcutRecorderControl: View {
    let shortcut: GlobalShortcut
    let onRecorded: (GlobalShortcut) -> Void

    @State private var isRecording = false
    @State private var localMonitor: Any?
    @State private var recorderHint: String?
    @Environment(\.resolvedTheme) private var resolvedTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if isRecording {
                    stopRecording()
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
            stopRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            if isRecording { stopRecording() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if isRecording { stopRecording() }
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        recorderHint = nil

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stopRecording()
                return nil
            }

            let mods = KeyCodeTranslator.carbonModifiers(from: event.modifierFlags)
            let isFunctionKey = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].contains(Int(event.keyCode))
            let hasPrimaryModifier = (mods & (GlobalShortcut.controlMask | GlobalShortcut.optionMask | GlobalShortcut.commandMask)) != 0
            guard hasPrimaryModifier || isFunctionKey else {
                recorderHint = "Include Control, Option, or Command with your key."
                return nil
            }

            let recorded = GlobalShortcut(keyCode: UInt32(event.keyCode), carbonModifiers: mods)
            stopRecording()
            onRecorded(recorded)
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }
}
