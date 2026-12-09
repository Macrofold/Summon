import SwiftUI

/// Compact modal overlay for creating a new profile (§2.4).
struct NewProfileModalView: View {
    let store: CanvasStore
    let onDismiss: () -> Void

    @State private var name: String = ""
    @State private var validationMessage: String?
    @FocusState private var isFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("New Profile")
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
                .accessibilityLabel("Close")
            }

            Text("Create an independent collection with its own cards and canvas layout.")
                .font(LumenFontRegistry.uiFont(size: 12.5))
                .foregroundStyle(theme.textSecondary)

            VStack(alignment: .leading, spacing: 6) {
                TextField("e.g. Builder, Marketing, Life", text: $name)
                    .textFieldStyle(.plain)
                    .focusEffectDisabled()
                    .font(LumenFontRegistry.uiFont(size: 13))
                    .foregroundStyle(theme.textPrimary)
                    .summonInputWell(isFocused: isFieldFocused)
                    .focused($isFieldFocused)
                    .onSubmit {
                        submit()
                    }
                    .onChange(of: name) { _, _ in
                        validationMessage = nil
                    }

                if let validationMessage {
                    Text(validationMessage)
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(.red)
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    onDismiss()
                }
                .buttonStyle(SummonSecondaryButtonStyle())
                Button("Create Profile") {
                    submit()
                }
                .buttonStyle(SummonPrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 360)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22, isFocused: true)
        .onAppear {
            DispatchQueue.main.async {
                isFieldFocused = true
            }
        }
    }

    private func submit() {
        switch store.createProfile(named: name) {
        case .success:
            onDismiss()
        case .failure(let error):
            validationMessage = error.errorDescription
        }
    }
}

/// Floating Manage Profiles panel supporting Create, Rename, and confirmed Delete with card counts (§2.4, A40).
struct ManageProfilesModalView: View {
    let store: CanvasStore
    let onDismiss: () -> Void

    @State private var renamingProfileId: UUID?
    @State private var renameText: String = ""
    @State private var renameError: String?
    @State private var pendingDeleteProfile: Profile?
    @State private var exportingProfile: Profile?
    @State private var exportStatusMessage: String?
    @State private var newProfileName: String = ""
    @State private var createError: String?
    @FocusState private var focusedInput: ProfileInputFocus?
    @Environment(\.resolvedTheme) private var theme

    private enum ProfileInputFocus: Hashable {
        case newProfile
        case rename(UUID)
    }

    var body: some View {
        let scale = store.settings.readingTextScale

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Manage Profiles")
                    .font(LumenFontRegistry.displayFont(size: 15.5, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button {
                    onDismiss()
                    store.isStarterBoardsGalleryOpen = true
                } label: {
                    Label("Browse Starter Boards…", systemImage: "sparkles.rectangle.stack")
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SummonGhostIconButtonStyle(size: 26))
                .accessibilityLabel("Close Manage Profiles")
            }

            // Inline Delete Confirmation (§2.4: shows profile name & card count; cancellation changes nothing)
            if let toDelete = pendingDeleteProfile {
                let count = store.cardCount(for: toDelete.id)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Delete profile “\(toDelete.name)”?", systemImage: "exclamationmark.triangle.fill")
                        .font(LumenFontRegistry.uiFont(size: 13.5, weight: .semibold))
                        .foregroundStyle(.red)
                    Text("This permanently removes “\(toDelete.name)” and all \(count) \(count == 1 ? "card" : "cards") in it, including internal references and unused label images.")
                        .font(AppTypography.secondary(scale))
                        .foregroundStyle(theme.textPrimary)
                    HStack(spacing: 8) {
                        Spacer()
                        Button("Cancel") {
                            pendingDeleteProfile = nil
                        }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        Button("Delete Profile", role: .destructive) {
                            _ = store.deleteProfile(id: toDelete.id)
                            pendingDeleteProfile = nil
                        }
                        .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                        .fill(Color.red.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                        .strokeBorder(Color.red.opacity(0.32), lineWidth: 1)
                )
            }

            // List of profiles
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(store.profiles) { profile in
                        profileRow(profile, scale: scale)
                    }
                }
            }
            .frame(maxHeight: 240)

            Divider().overlay(theme.border)

            // Quick create row
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField("New profile name…", text: $newProfileName)
                        .textFieldStyle(.plain)
                        .focusEffectDisabled()
                        .font(LumenFontRegistry.uiFont(size: 13))
                        .foregroundStyle(theme.textPrimary)
                        .summonInputWell(isFocused: focusedInput == .newProfile)
                        .focused($focusedInput, equals: .newProfile)
                        .onSubmit {
                            createQuickProfile()
                        }
                        .onChange(of: newProfileName) { _, _ in
                            createError = nil
                        }
                    Button("Add") {
                        createQuickProfile()
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .disabled(newProfileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let createError {
                    Text(createError)
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(.red)
                }
            }

            HStack {
                if let exportStatusMessage {
                    Label(exportStatusMessage, systemImage: "checkmark.circle.fill")
                        .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                        .foregroundStyle(.green)
                        .lineLimit(1)
                } else if store.profiles.count <= 1 {
                    Text("At least one profile must remain.")
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button("Done") {
                    onDismiss()
                }
                .buttonStyle(SummonPrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 520)
        .frame(minHeight: exportingProfile != nil ? 430 : nil)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22, isFocused: true)
        .overlay {
            if let profile = exportingProfile {
                ZStack {
                    Color.black.opacity(0.32)
                        .clipShape(RoundedRectangle(cornerRadius: max(10, theme.traits.panelCornerRadius), style: .continuous))
                        .onTapGesture {
                            if !store.isExchangeOperationBusy {
                                exportingProfile = nil
                            }
                        }
                    ExportWorkspaceSheet(
                        store: store,
                        scope: .profile(profile.id),
                        profileName: profile.name,
                        onCompleted: { msg in
                            exportStatusMessage = msg
                        },
                        onDismiss: {
                            exportingProfile = nil
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: max(10, theme.traits.panelCornerRadius), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(10, theme.traits.panelCornerRadius), style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.28), radius: 22, y: 10)
                }
            }
        }
    }

    @ViewBuilder
    private func profileRow(_ profile: Profile, scale: ReadingTextScale) -> some View {
        let isActive = (profile.id == store.activeProfileId)
        let count = store.cardCount(for: profile.id)
        let isRenaming = (renamingProfileId == profile.id)

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if isRenaming {
                    TextField("Profile name", text: $renameText)
                        .textFieldStyle(.plain)
                        .focusEffectDisabled()
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                                .fill(theme.inputBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                                .strokeBorder(
                                    focusedInput == .rename(profile.id) ? theme.accent : theme.border,
                                    lineWidth: focusedInput == .rename(profile.id) ? 1.75 : 1
                                )
                        )
                        .focused($focusedInput, equals: .rename(profile.id))
                        .onSubmit { commitRename(profileId: profile.id) }
                        .onExitCommand {
                            renamingProfileId = nil
                            renameError = nil
                        }
                    Button("Save") {
                        commitRename(profileId: profile.id)
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                    Button("Cancel") {
                        renamingProfileId = nil
                        renameError = nil
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                } else {
                    Button {
                        store.switchProfile(to: profile.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 12))
                                .foregroundStyle(isActive ? theme.accent : Color.secondary)
                            Text(profile.name)
                                .font(AppTypography.bodyMedium(scale))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(count) \(count == 1 ? "card" : "cards")")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        let nextSync = !store.isProfileSyncEnabled(profile.id)
                        store.requestToggleProfileSync(profileId: profile.id, enabled: nextSync)
                    } label: {
                        Image(systemName: store.isProfileSyncEnabled(profile.id) ? "icloud" : "icloud.slash")
                            .font(.system(size: 12))
                            .foregroundStyle(store.isProfileSyncEnabled(profile.id) ? theme.textSecondary : .orange)
                    }
                    .controlSize(.small)
                    .summonTooltip(
                        store.isProfileSyncEnabled(profile.id) ? "Sync to the cloud (On)" : "Sync to the cloud (Off)",
                        subtitle: store.isProfileSyncEnabled(profile.id)
                            ? "This profile syncs to the cloud across your devices. Click to keep it local only."
                            : "Local only on this Mac. Click to sync this profile to the cloud."
                    )
                    .accessibilityLabel("Toggle sync to the cloud for \(profile.name)")

                    // App Auto-Switch Binding Picker (`EXP08a`)
                    Menu {
                        ForEach(CrossPlatformAppCatalog.curatedApps, id: \.displayName) { app in
                            let bound = profile.appBindings.contains { $0.canonicalAppId == app.canonicalAppId }
                            Button {
                                var next = profile.appBindings
                                if bound {
                                    next.removeAll { $0.canonicalAppId == app.canonicalAppId }
                                } else {
                                    next.append(app)
                                }
                                store.updateProfileAppBindings(profileId: profile.id, appBindings: next)
                            } label: {
                                HStack {
                                    Text(app.displayName)
                                    if bound { Image(systemName: "checkmark") }
                                }
                            }
                        }
                        if !profile.appBindings.isEmpty {
                            Divider()
                            Button("Clear App Bindings", role: .destructive) {
                                store.updateProfileAppBindings(profileId: profile.id, appBindings: [])
                            }
                        }
                    } label: {
                        if let firstBundle = profile.appBindings.first?.macBundleIds.first {
                            HStack(spacing: 3) {
                                InstalledAppIconView(bundleId: firstBundle, size: 13)
                                if profile.appBindings.count > 1 {
                                    Text("+\(profile.appBindings.count - 1)")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(theme.accent)
                                }
                            }
                        } else {
                            Image(systemName: "app.dashed")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .summonTooltip(
                        profile.appBindings.isEmpty ? "Bind apps to auto-switch" : "Auto-switches for apps",
                        subtitle: profile.appBindings.isEmpty
                            ? "Automatically open this profile when you summon over selected apps."
                            : profile.appBindings.map(\.displayName).joined(separator: ", ")
                    )

                    Button {
                        onDismiss()
                        store.switchProfile(to: profile.id)
                        store.isWorkspaceTrashOpen = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 12))
                    }
                    .controlSize(.small)
                    .summonTooltip("History & 30-Day Trash", subtitle: "Recover deleted cards or inspect recent activity in \(profile.name)")
                    .accessibilityLabel("History and Trash for \(profile.name)")

                    Button {
                        exportStatusMessage = nil
                        exportingProfile = profile
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12))
                    }
                    .controlSize(.small)
                    .summonTooltip("Export profile", subtitle: "Save \(profile.name) as a portable .summon.json file")
                    .accessibilityLabel("Export profile \(profile.name)")

                    Button {
                        renamingProfileId = profile.id
                        renameText = profile.name
                        renameError = nil
                        DispatchQueue.main.async {
                            focusedInput = .rename(profile.id)
                        }
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                    }
                    .controlSize(.small)
                    .summonTooltip("Rename profile", subtitle: "Change the name of \(profile.name)")
                    .accessibilityLabel("Rename profile \(profile.name)")

                    Button(role: .destructive) {
                        pendingDeleteProfile = profile
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .controlSize(.small)
                    .disabled(store.profiles.count <= 1)
                    .summonTooltip(
                        store.profiles.count <= 1 ? "Cannot delete last profile" : "Delete profile",
                        subtitle: store.profiles.count <= 1 ? "At least one profile must remain." : "Permanently remove \(profile.name) and its cards"
                    )
                    .accessibilityLabel("Delete profile \(profile.name)")
                }
            }

            if isRenaming, let renameError {
                Text(renameError)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? theme.accent.opacity(0.10) : Color.primary.opacity(0.04))
        )
    }

    private func commitRename(profileId: UUID) {
        switch store.renameProfile(id: profileId, to: renameText) {
        case .success:
            renamingProfileId = nil
            renameError = nil
        case .failure(let err):
            renameError = err.errorDescription
        }
    }

    private func createQuickProfile() {
        switch store.createProfile(named: newProfileName) {
        case .success:
            newProfileName = ""
            createError = nil
        case .failure(let err):
            createError = err.errorDescription
        }
    }
}
