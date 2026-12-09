import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Single shared AppKit modal-panel presenter used by every `NSOpenPanel` and `NSSavePanel` across Summon
/// (directory chooser, label-image picker, `.summon.json` export & import).
/// Guards `store.isPresentingAuxiliaryModal`, activates macOS so panel chrome/buttons render active,
/// and restores key focus to `OverlayPanel` when invoked from inside the floating overlay.
@MainActor
enum NativePanelPresenter {
    static func runModal(_ panel: NSSavePanel, store: CanvasStore) -> NSApplication.ModalResponse {
        panel.level = .modalPanel
        let overlayWasVisible = store.isOverlayVisible
        store.beginAuxiliaryModal()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        let response = panel.runModal()
        store.endAuxiliaryModal()
        if overlayWasVisible {
            NSApp.windows.first(where: { $0 is OverlayPanel })?.makeKey()
        }
        return response
    }
}

/// Shared native open/save panel builders for `.summon.json` export & import (`STO04`).
@MainActor
enum WorkspaceExchangePanelHelper {
    static func presentExportSavePanel(
        store: CanvasStore,
        suggestedFilename: String
    ) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.allowsOtherFileTypes = true
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedFilename
        panel.prompt = "Export"
        panel.message = "Save portable Summon workspace export (.summon.json)."
        return NativePanelPresenter.runModal(panel, store: store) == .OK ? panel.url : nil
    }

    static func presentImportOpenPanel(store: CanvasStore) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.json]
        if let summonType = UTType(filenameExtension: "summon") {
            types.append(summonType)
        }
        panel.allowedContentTypes = types
        panel.prompt = "Inspect…"
        panel.message = "Select a Summon export (.summon.json / .summon) or local store.json backup."
        return NativePanelPresenter.runModal(panel, store: store) == .OK ? panel.url : nil
    }
}

/// Compact themed export options sheet shared between Settings (Full Workspace) and Manage Profiles (Single Profile).
struct ExportWorkspaceSheet: View {
    let store: CanvasStore
    let scope: ExportScope
    let profileName: String?
    let onCompleted: (String) -> Void
    let onDismiss: () -> Void

    @State private var options = ExportOptions()
    @State private var isExporting = false
    @State private var errorMessage: String?
    @Environment(\.resolvedTheme) private var theme

    private var scopeTitle: String {
        switch scope {
        case .workspace:
            return "Export Full Workspace"
        case .profile:
            return "Export Profile “\(profileName ?? "Profile")”"
        }
    }

    private var scopeSummaryText: String {
        switch scope {
        case .workspace:
            let pCount = store.profiles.count
            let cCount = store.totalCardCount
            let tCount = store.settings.customThemes.count
            return "\(pCount) \(pCount == 1 ? "profile" : "profiles"), \(cCount) \(cCount == 1 ? "card" : "cards"), and \(tCount) custom \(tCount == 1 ? "theme" : "themes"). Machine-local settings, browser cookies, and terminal history are never exported."
        case .profile(let id):
            let cCount = store.cardCount(for: id)
            return "\(cCount) \(cCount == 1 ? "card" : "cards") in this profile (self-contained, including internal @ references and referenced label images)."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(scopeTitle, systemImage: "square.and.arrow.up")
                    .font(LumenFontRegistry.displayFont(size: 15.5, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SummonGhostIconButtonStyle(size: 26))
                .disabled(isExporting)
                .accessibilityLabel("Close Export Options")
            }

            Text(scopeSummaryText)
                .font(LumenFontRegistry.uiFont(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 9) {
                Toggle("Sanitize personal paths for sharing", isOn: $options.sanitizeForSharing)
                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))

                Text("Clears local Terminal working directories before exporting. Without this option, home-folder paths export cleanly as ~/… for Mac ↔ Windows portability.")
                    .font(LumenFontRegistry.uiFont(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.leading, 20)

                if options.sanitizeForSharing {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Also clear Terminal commands", isOn: $options.clearTerminalCommands)
                            .font(LumenFontRegistry.uiFont(size: 12))
                        Toggle("Also clear localhost & private network Browser URLs", isOn: $options.clearPrivateBrowserURLs)
                            .font(LumenFontRegistry.uiFont(size: 12))
                        Toggle("Also strip saved placeholder presets", isOn: $options.stripPresets)
                            .font(LumenFontRegistry.uiFont(size: 12))
                    }
                    .padding(.leading, 20)
                    .padding(.top, 2)
                }

                Divider().overlay(theme.border)

                Toggle("Omit label images & vault files (text-only JSON)", isOn: $options.omitImages)
                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: .medium))
                Text("Useful for compact Git diffs. Leave off to bundle custom card PNGs and Managed Vault attachments inside one portable .summon.json file.")
                    .font(LumenFontRegistry.uiFont(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.leading, 20)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .fill(theme.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 1)
            )

            if let errorMessage {
                Text(errorMessage)
                    .font(LumenFontRegistry.uiFont(size: 11.5))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if isExporting {
                    ProgressView()
                        .controlSize(.small)
                    Text("Preparing export…")
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button("Cancel") {
                    onDismiss()
                }
                .buttonStyle(SummonSecondaryButtonStyle())
                .disabled(isExporting)

                Button("Export…") {
                    performExport()
                }
                .buttonStyle(SummonPrimaryButtonStyle())
                .disabled(isExporting)
            }
        }
        .padding(18)
        .frame(width: 440)
        .background(theme.panelSurface)
    }

    private func performExport() {
        errorMessage = nil
        let suggested = WorkspaceExchangeService.suggestedFilename(for: scope, profileName: profileName)
        guard let destinationURL = WorkspaceExchangePanelHelper.presentExportSavePanel(
            store: store,
            suggestedFilename: suggested
        ) else {
            return
        }

        let snapshot = store.makeExportSnapshot()
        let imageStore = store.imageStore
        let chosenOptions = options
        let chosenScope = scope
        isExporting = true
        store.isExchangeOperationBusy = true

        Task.detached(priority: .userInitiated) {
            do {
                let data = try WorkspaceExchangeService.buildExportData(
                    scope: chosenScope,
                    profiles: snapshot.profiles,
                    zones: snapshot.zones,
                    cards: snapshot.cards,
                    portableSettings: snapshot.portableSettings,
                    imageStore: imageStore,
                    options: chosenOptions
                )
                try WorkspaceExchangeService.writeExportData(data, to: destinationURL)
                let filename = destinationURL.lastPathComponent
                await MainActor.run {
                    isExporting = false
                    store.isExchangeOperationBusy = false
                    onCompleted("Exported to \(filename)")
                    onDismiss()
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    store.isExchangeOperationBusy = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

/// Stage 2 interactive preview & confirmation modal before mutating any live workspace state (`STO04`).
struct ImportPreviewSheet: View {
    let store: CanvasStore
    let payload: ValidatedImportPayload
    let onCompleted: (ImportCommitResult) -> Void
    let onDismiss: () -> Void

    @State private var mode: ImportMode = .importAsNewProfiles
    @State private var importCustomThemes: Bool
    @State private var applyImportedActiveTheme: Bool = false
    @State private var isImporting = false
    @State private var errorMessage: String?
    @Environment(\.resolvedTheme) private var theme

    init(
        store: CanvasStore,
        payload: ValidatedImportPayload,
        onCompleted: @escaping (ImportCommitResult) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.payload = payload
        self.onCompleted = onCompleted
        self.onDismiss = onDismiss
        _importCustomThemes = State(initialValue: payload.summary.customThemeCount > 0)
        let hasSingleProfileTheme = !payload.summary.isWorkspaceScope
            && payload.envelope.profiles.contains(where: { $0.themeSettings != nil })
        _applyImportedActiveTheme = State(initialValue: hasSingleProfileTheme)
    }

    private var availableModes: [ImportMode] {
        var modes: [ImportMode] = [.importAsNewProfiles]
        if payload.summary.canAddIntoActiveProfile {
            modes.append(.addIntoActiveProfile)
        }
        if payload.summary.canReplaceWorkspace {
            modes.append(.replaceWorkspace)
        }
        return modes
    }

    private var sourcePlatformDisplay: String {
        switch payload.summary.sourcePlatform.lowercased() {
        case "macos": return "macOS"
        case "windows": return "Windows"
        case "recovery-backup": return "Local Backup (store.json)"
        default: return payload.summary.sourcePlatform.capitalized
        }
    }

    var body: some View {
        let summary = payload.summary

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Import Workspace Preview", systemImage: "square.and.arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .disabled(isImporting)
                .accessibilityLabel("Close Import Preview")
            }

            // Scrollable body keeps header & Cancel/Import actions reachable at large Reading Text Scale
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Stage 2 Summary Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(summary.isWorkspaceScope
                                 ? "Full Workspace Export"
                                 : "Single Profile: “\(summary.singleProfileName ?? "Profile")”")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text(sourcePlatformDisplay)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(theme.subtleFill))
                        }

                        Text("Exported \(summary.exportedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)

                        HStack(spacing: 14) {
                            countBadge("\(summary.profileCount)", label: summary.profileCount == 1 ? "Profile" : "Profiles")
                            countBadge("\(summary.totalCardCount)", label: summary.totalCardCount == 1 ? "Card" : "Cards")
                            if summary.zoneCount > 0 {
                                countBadge("\(summary.zoneCount)", label: summary.zoneCount == 1 ? "Zone" : "Zones")
                            }
                            if summary.embeddedImageCount > 0 {
                                countBadge("\(summary.embeddedImageCount)", label: "Images")
                            }
                            if summary.embeddedVaultFileCount > 0 {
                                countBadge("\(summary.embeddedVaultFileCount)", label: summary.embeddedVaultFileCount == 1 ? "Vault File" : "Vault Files")
                            }
                            if summary.customThemeCount > 0 {
                                countBadge("\(summary.customThemeCount)", label: "Themes")
                            }
                        }
                        .padding(.top, 2)

                        let typeBreakdown = CardType.allCases.compactMap { type -> String? in
                            let count = summary.cardCountsByType[type] ?? 0
                            return count > 0 ? "\(count) \(type.displayName)" : nil
                        }
                        if !typeBreakdown.isEmpty {
                            Text(typeBreakdown.joined(separator: " · "))
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(theme.subtleFill)
                    )

                    // Cross-OS / Structural Advisories
                    if !payload.advisories.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(payload.advisories, id: \.self) { advisory in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "info.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.orange)
                                        .padding(.top, 2)
                                    Text(advisory)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(theme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.orange.opacity(0.10))
                        )
                    }

                    // Mode Picker
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Import Mode")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)

                        ForEach(availableModes) { candidate in
                            Button {
                                mode = candidate
                                applyImportedActiveTheme = (candidate == .replaceWorkspace)
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: mode == candidate ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 13))
                                        .foregroundStyle(mode == candidate ? theme.accent : theme.textSecondary)
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(candidate.title)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(candidate == .replaceWorkspace ? Color.red : theme.textPrimary)
                                        Text(candidate.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(theme.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer()
                                }
                                .padding(9)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(mode == candidate ? theme.accent.opacity(0.10) : theme.subtleFill.opacity(0.6))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(mode == candidate ? theme.accent : theme.border.opacity(0.6), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if store.shouldReplaceEmptyDefaultWorkspaceOnImport(envelope: payload.envelope, mode: mode) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(theme.accent)
                                .padding(.top, 1)
                            Text("Your empty default workspace will be replaced in place so this board fits inside Summon Free (1 workspace · 15 cards).")
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(theme.accent.opacity(0.09))
                        )
                    }

                    if mode == .replaceWorkspace {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .padding(.top, 1)
                            Text("This will replace your current \(store.profiles.count) \(store.profiles.count == 1 ? "profile" : "profiles") and \(store.totalCardCount) \(store.totalCardCount == 1 ? "card" : "cards"), closing any running terminals and browsers. A recovery backup (summon.pre-import.sqlite) will be saved first, and your Mac shortcut and local settings will be preserved.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.red.opacity(0.09))
                        )
                    }

                    // Theme Import Checkboxes
                    let hasProfileThemes = payload.envelope.profiles.contains(where: { $0.themeSettings != nil })
                    if summary.customThemeCount > 0 || payload.envelope.appearance != nil || hasProfileThemes {
                        VStack(alignment: .leading, spacing: 6) {
                            if summary.customThemeCount > 0 {
                                Toggle("Import Custom Themes into My Themes (\(summary.customThemeCount))", isOn: $importCustomThemes)
                                    .font(.system(size: 12))
                            }
                            Toggle(summary.isWorkspaceScope ? "Apply imported active theme" : "Preserve imported profile theme", isOn: $applyImportedActiveTheme)
                                .font(.system(size: 12))
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .frame(maxHeight: 460)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if isImporting {
                    ProgressView()
                        .controlSize(.small)
                    Text("Sanitizing images & importing…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button("Cancel") {
                    onDismiss()
                }
                .buttonStyle(SummonSecondaryButtonStyle())
                .disabled(isImporting)

                if mode == .replaceWorkspace {
                    Button("Replace Workspace") {
                        performCommit()
                    }
                    .buttonStyle(SummonDestructiveButtonStyle())
                    .disabled(isImporting)
                } else {
                    Button("Import") {
                        performCommit()
                    }
                    .buttonStyle(SummonPrimaryButtonStyle())
                    .disabled(isImporting)
                }
            }
        }
        .padding(18)
        .frame(width: 500)
        .background(theme.panelSurface)
    }

    @ViewBuilder
    private func countBadge(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(theme.textPrimary)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func performCommit() {
        errorMessage = nil
        if let limitViolation = store.importPlanLimitViolation(for: payload, mode: mode) {
            store.activePlanLimitPrompt = limitViolation
            errorMessage = limitViolation.headline
            return
        }
        isImporting = true
        store.isExchangeOperationBusy = true

        let embeddedAssets = payload.envelope.embeddedAssets
        let embeddedVaultAssets = payload.envelope.embeddedVaultAssets
        let imageStore = store.imageStore
        let persistence = store.persistence
        let needsPreImportBackup = (mode == .replaceWorkspace)
        let chosenOptions = ImportOptions(
            mode: mode,
            importCustomThemes: importCustomThemes,
            applyImportedActiveTheme: applyImportedActiveTheme
        )

        Task.detached(priority: .userInitiated) {
            if needsPreImportBackup {
                do {
                    try persistence.writePreImportBackup()
                } catch {
                    let message = WorkspaceExchangeError.preImportBackupFailed(error.localizedDescription).localizedDescription
                    await MainActor.run {
                        isImporting = false
                        store.isExchangeOperationBusy = false
                        errorMessage = message
                    }
                    return
                }
            }
            let stagedImages = WorkspaceExchangeService.stageEmbeddedImages(embeddedAssets, into: imageStore)
            let stagedVault = WorkspaceExchangeService.stageEmbeddedVaultAssets(embeddedVaultAssets, into: imageStore)
            let mergedRemap = stagedImages.assetIdRemap.merging(stagedVault.assetIdRemap) { _, newer in newer }
            let staged = StagedImportAssets(
                assetIdRemap: mergedRemap,
                importedCount: stagedImages.importedCount + stagedVault.importedCount,
                skippedCount: stagedImages.skippedCount + stagedVault.skippedCount
            )
            await MainActor.run {
                do {
                    let result = try store.commitValidatedImport(
                        payload,
                        options: chosenOptions,
                        stagedAssets: staged,
                        preImportBackupAlreadySaved: needsPreImportBackup
                    )
                    isImporting = false
                    store.isExchangeOperationBusy = false
                    onCompleted(result)
                    onDismiss()
                } catch {
                    isImporting = false
                    store.isExchangeOperationBusy = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
