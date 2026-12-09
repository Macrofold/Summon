import SwiftUI
import AppKit

enum ThemeStudioRoute: Equatable {
    case overview
    case edit
    case browse
}

/// Progressive-disclosure Themes Studio shared by both **Settings → Themes & Appearance** (`compact: false`)
/// and the **Floating Overlay HUD Popover** (`compact: true`):
/// - **Overview**: Appearance Mode + Active Theme showcase card with **Edit Theme** and **Change Theme** actions.
/// - **Edit Theme**: Grouped controls for Backdrop Blur, Tint, Surface Effects, Glow, Palette Colors,
///   and Shape & Typography, with live unsaved custom state and inline Save / Save As into **My Themes**.
/// - **Change Theme**: Clean theme browser with a **My Themes** vs **Theme Library** filter.
struct ThemeStudioView: View {
    let store: CanvasStore
    var compact: Bool = false
    var externalRoute: Binding<ThemeStudioRoute>? = nil
    var availablePopoverSize: CGSize? = nil

    private enum BrowserSourceFilter: String, CaseIterable, Identifiable {
        case myThemes = "My Themes"
        case library = "Theme Library"
        var id: String { rawValue }
    }

    private enum NameSheetMode: Identifiable {
        case saveNew(suggestedName: String)
        case rename(themeId: String, currentName: String)

        var id: String {
            switch self {
            case .saveNew: return "saveNew"
            case .rename(let id, _): return "rename-\(id)"
            }
        }
    }

    private enum EditorTargetTab: String, CaseIterable, Identifiable {
        case backdrop = "Backdrop"
        case cards = "Cards"
        case zones = "Zones"
        var id: String { rawValue }
    }

    @State private var internalRoute: ThemeStudioRoute = .overview
    @State private var editorTargetTab: EditorTargetTab = .backdrop
    @State private var browserSource: BrowserSourceFilter = .library
    @State private var selectedLibraryCategory: ThemeCategory = .all
    @State private var editingColorSchemeTab: ColorScheme = .light
    @State private var componentEditingColorMode: ColorScheme? = nil
    @State private var nameSheetMode: NameSheetMode?
    @State private var justSavedBanner: Bool = false
    @State private var hoveredBlurStyle: BackdropBlurStyle? = nil
    @State private var isHoveringMyThemesRow: Bool = false

    @Environment(\.resolvedTheme) private var resolvedTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.summonTooltipManager) private var tooltipManager

    private var activeRoute: ThemeStudioRoute {
        externalRoute?.wrappedValue ?? internalRoute
    }

    private func setRoute(_ next: ThemeStudioRoute) {
        tooltipManager?.hideAll()
        if let externalRoute {
            externalRoute.wrappedValue = next
        } else {
            internalRoute = next
        }
    }

    private var isWideGallery: Bool {
        if !compact { return true }
        let usableW = availablePopoverSize?.width ?? 1280
        return usableW >= 720
    }

    private var themeColumns: [GridItem] {
        if isWideGallery {
            return [
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12),
                GridItem(.flexible(), spacing: 12)
            ]
        }
        return [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]
    }

    /// Roomy height for scrollable Edit/Browse panes inside the HUD popover (never applied to Overview,
    /// which sizes naturally to its content with zero extra whitespace or scrollbar).
    private var compactScrollablePaneHeight: CGFloat {
        let usableH = availablePopoverSize?.height ?? 860
        switch activeRoute {
        case .overview:
            return min(540, max(320, usableH - 128))
        case .edit:
            return min(620, max(400, usableH - 128))
        case .browse:
            return min(680, max(440, usableH - 128))
        }
    }

    var body: some View {
        Group {
            switch activeRoute {
            case .overview:
                overviewPane
            case .edit:
                editorPane
            case .browse:
                browserPane
            }
        }
        .frame(maxWidth: compact ? .infinity : nil)
        .overlay {
            // Inline modal card for Save Custom Theme / Rename (works seamlessly in both NSWindow and HUD Popover)
            if let mode = nameSheetMode {
                ZStack {
                    Color.black.opacity(resolvedTheme.isDark ? 0.50 : 0.28)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onTapGesture { nameSheetMode = nil }

                    ThemeNamePromptCard(
                        title: {
                            switch mode {
                            case .saveNew: return "Save Custom Theme"
                            case .rename: return "Rename Theme"
                            }
                        }(),
                        subtitle: {
                            switch mode {
                            case .saveNew: return "Adds this theme to My Themes with all current blur, tint, surface, glow, and color settings."
                            case .rename: return "Enter a new name for this theme in My Themes."
                            }
                        }(),
                        confirmTitle: {
                            switch mode {
                            case .saveNew: return "Save to My Themes"
                            case .rename: return "Rename"
                            }
                        }(),
                        initialName: {
                            switch mode {
                            case .saveNew(let suggested): return suggested
                            case .rename(_, let current): return current
                            }
                        }(),
                        compact: compact,
                        onCancel: { nameSheetMode = nil },
                        onConfirm: { enteredName in
                            switch mode {
                            case .saveNew:
                                store.saveCurrentTheme(asNewName: enteredName)
                                flashSavedConfirmation()
                            case .rename(let id, _):
                                store.renameCustomTheme(id: id, to: enteredName)
                            }
                            nameSheetMode = nil
                        }
                    )
                }
            }
        }
        .onAppear {
            editingColorSchemeTab = resolvedTheme.colorScheme
            browserSource = store.activeSavedCustomTheme != nil ? .myThemes : .library
        }
        .onChange(of: activeRoute) { _, _ in
            tooltipManager?.hideAll()
        }
        .onChange(of: browserSource) { _, _ in
            tooltipManager?.hideAll()
        }
        .onChange(of: selectedLibraryCategory) { _, _ in
            tooltipManager?.hideAll()
        }
    }

    // MARK: - 1. Overview Hub (Clean Active Theme Showcase)

    private var overviewPane: some View {
        ViewThatFits(in: .vertical) {
            overviewContent
            ScrollView {
                overviewContent
                    .padding(.trailing, 3)
            }
        }
    }

    private var overviewContent: some View {
        let profileTheme = store.activeThemeSettings
        let isSavedCustom = store.activeSavedCustomTheme != nil
        let isUnsavedCustom = profileTheme.hasUnsavedThemeEdits

        return VStack(alignment: .leading, spacing: compact ? 14 : 20) {
                // Most frequently changed quick control right at the top
                groupedCard(padding: compact ? 12 : 14) {
                    VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                        HStack {
                            Text("Appearance Mode")
                                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                                .foregroundStyle(resolvedTheme.textPrimary)
                            Spacer()
                            Text(modeStatusCaption)
                                .font(.system(size: compact ? 10.5 : 11.5))
                                .foregroundStyle(resolvedTheme.textSecondary)
                        }

                        AppearanceModePickerView(selection: store.settings.appearancePreference) { pref in
                            store.updateAppearance(pref)
                        }
                    }
                }

                // Hero Active Theme Showcase Card (scoped to active profile)
                groupedCard(padding: compact ? 14 : 18) {
                    VStack(alignment: .leading, spacing: compact ? 12 : 16) {
                        HStack(alignment: .top, spacing: compact ? 14 : 16) {
                            heroThemePreview
                                .frame(width: compact ? 156 : 214, height: compact ? 104 : 132)

                            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                                HStack(spacing: 6) {
                                    Text("THEME · \(store.activeProfile.name.uppercased())")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .tracking(0.6)
                                        .foregroundStyle(resolvedTheme.textTertiary)
                                        .lineLimit(1)

                                    if !compact && store.profiles.count > 1 {
                                        Menu {
                                            ForEach(store.profiles) { profile in
                                                Button {
                                                    store.switchProfile(to: profile.id)
                                                } label: {
                                                    if profile.id == store.activeProfileId {
                                                        Label(profile.name, systemImage: "checkmark")
                                                    } else {
                                                        Text(profile.name)
                                                    }
                                                }
                                            }
                                        } label: {
                                            HStack(spacing: 3) {
                                                Text("Switch")
                                                    .font(.system(size: 9.5, weight: .semibold))
                                                Image(systemName: "chevron.up.chevron.down")
                                                    .font(.system(size: 8, weight: .semibold))
                                            }
                                            .foregroundStyle(resolvedTheme.textSecondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(resolvedTheme.panelSurface.opacity(0.9)))
                                            .overlay(Capsule().strokeBorder(resolvedTheme.border, lineWidth: 0.7))
                                        }
                                        .menuStyle(.borderlessButton)
                                        .menuIndicator(.hidden)
                                        .fixedSize()
                                        .summonTooltip("Choose which profile's theme to view or edit")
                                    }

                                    Spacer()

                                    themeStatusBadge(isSavedCustom: isSavedCustom, isUnsavedCustom: isUnsavedCustom)
                                }

                                Text(store.activeThemeDisplayName)
                                    .font(LumenFontRegistry.displayFont(size: compact ? 17 : 20, traits: resolvedTheme.traits, weight: .bold))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                    .lineLimit(2)

                                Text(activeThemeSubtitle)
                                    .font(LumenFontRegistry.uiFont(size: compact ? 11.5 : 12))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)

                                HStack(spacing: 5) {
                                    specPill(
                                        icon: resolvedTheme.effectiveMaterialStyle.symbolName,
                                        text: resolvedTheme.effectiveMaterialStyle.displayName
                                    )
                                    .summonTooltip(
                                        resolvedTheme.effectiveMaterialStyle.displayName,
                                        subtitle: resolvedTheme.effectiveMaterialStyle.detailedDescription,
                                        tags: resolvedTheme.effectiveMaterialStyle.tags
                                    )
                                    specPill(
                                        icon: profileTheme.backdropBlurStyle.symbolName,
                                        text: profileTheme.backdropBlurStyle == .none
                                            ? "No Blur"
                                            : "\(profileTheme.backdropBlurStyle.displayName) \(Int(round(profileTheme.backdropBlurIntensity * 100)))%"
                                    )
                                    .summonTooltip(
                                        profileTheme.backdropBlurStyle.displayName,
                                        subtitle: profileTheme.backdropBlurStyle.detailedDescription,
                                        tags: profileTheme.backdropBlurStyle.tags
                                    )
                                }
                                .padding(.top, 2)
                            }
                            .frame(maxWidth: .infinity, minHeight: compact ? 104 : 132, alignment: .topLeading)
                        }

                        Divider().overlay(resolvedTheme.border)

                        if compact {
                            VStack(spacing: 10) {
                                HStack(spacing: 10) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(ColorPalette.color(fromHex: profileTheme.runningGlowColorHex))
                                            .frame(width: 8, height: 8)
                                            .shadow(color: ColorPalette.color(fromHex: profileTheme.runningGlowColorHex).opacity(0.6), radius: 3)
                                        Text("Glow")
                                            .font(LumenFontRegistry.uiFont(size: 11))
                                            .foregroundStyle(resolvedTheme.textSecondary)
                                    }

                                    Text("Tint: \(Int(round(profileTheme.backdropTintLight * 100)))% L · \(Int(round(profileTheme.backdropTintDark * 100)))% D")
                                        .font(LumenFontRegistry.monoFont(size: 10.5, weight: .regular))
                                        .foregroundStyle(resolvedTheme.textSecondary)

                                    Spacer()

                                    if isUnsavedCustom {
                                        Button(isSavedCustom ? "Save" : "Save…") {
                                            triggerSaveFlow()
                                        }
                                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                    }
                                }

                                HStack(spacing: 8) {
                                    Button {
                                        browserSource = store.activeSavedCustomTheme != nil ? .myThemes : .library
                                        setRoute(.browse)
                                    } label: {
                                        Label("Change Theme", systemImage: "square.grid.2x2")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))

                                    Button {
                                        editingColorSchemeTab = resolvedTheme.colorScheme
                                        setRoute(.edit)
                                    } label: {
                                        Label("Edit Theme", systemImage: "slider.horizontal.3")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                }
                            }
                        } else {
                            HStack(spacing: 10) {
                                HStack(spacing: 12) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(ColorPalette.color(fromHex: profileTheme.runningGlowColorHex))
                                            .frame(width: 9, height: 9)
                                            .shadow(color: ColorPalette.color(fromHex: profileTheme.runningGlowColorHex).opacity(0.6), radius: 3)
                                        Text("Glow")
                                            .font(LumenFontRegistry.uiFont(size: 11.5))
                                            .foregroundStyle(resolvedTheme.textSecondary)
                                    }

                                    Text("Tint: \(Int(round(profileTheme.backdropTintLight * 100)))% L · \(Int(round(profileTheme.backdropTintDark * 100)))% D")
                                        .font(LumenFontRegistry.monoFont(size: 11, weight: .regular))
                                        .foregroundStyle(resolvedTheme.textSecondary)
                                }

                                Spacer()

                                if isUnsavedCustom {
                                    Button {
                                        triggerSaveFlow()
                                    } label: {
                                        Label(isSavedCustom ? "Save" : "Save Theme…", systemImage: "square.and.arrow.down")
                                    }
                                    .buttonStyle(SummonSecondaryButtonStyle())
                                }

                                Button {
                                    browserSource = store.activeSavedCustomTheme != nil ? .myThemes : .library
                                    setRoute(.browse)
                                } label: {
                                    Label("Change Theme", systemImage: "square.grid.2x2")
                                }
                                .buttonStyle(SummonSecondaryButtonStyle())

                                Button {
                                    editingColorSchemeTab = resolvedTheme.colorScheme
                                    setRoute(.edit)
                                } label: {
                                    Label("Edit Theme", systemImage: "slider.horizontal.3")
                                }
                                .buttonStyle(SummonPrimaryButtonStyle())
                            }
                        }
                    }
                }

                // Quick link card into My Themes / Theme Library (entire card is clickable)
                Button {
                    browserSource = store.settings.customThemes.isEmpty ? .library : .myThemes
                    setRoute(.browse)
                } label: {
                    groupedCard(padding: compact ? 11 : 14) {
                        HStack(spacing: 10) {
                            Image(systemName: "star.square.on.square.fill")
                                .font(.system(size: compact ? 15 : 18))
                                .foregroundStyle(resolvedTheme.accent)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("My Themes")
                                    .font(.system(size: compact ? 12 : 13, weight: .semibold))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                Text(
                                    store.settings.customThemes.isEmpty
                                        ? "Edit any theme and save it to build your collection."
                                        : "\(store.settings.customThemes.count) custom saved · \(ThemeCatalog.allThemes.count) built-in"
                                )
                                .font(.system(size: compact ? 10.5 : 11.5))
                                .foregroundStyle(resolvedTheme.textSecondary)
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Text(store.settings.customThemes.isEmpty ? "Browse" : "View")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(isHoveringMyThemesRow ? resolvedTheme.accent : resolvedTheme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                                    .fill(isHoveringMyThemesRow ? resolvedTheme.accent.opacity(0.12) : resolvedTheme.subtleFill)
                            )
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: max(10, resolvedTheme.traits.cardCornerRadius), style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { isHoveringMyThemesRow = $0 }
            }
            .padding(.vertical, 2)
    }

    // MARK: - 2. Edit Theme Panel (All Theme Controls, Ordered Most Common → Advanced)

    private var editorPane: some View {
        let profileTheme = store.activeThemeSettings
        let isSavedCustom = store.activeSavedCustomTheme != nil
        let isModified = profileTheme.hasUnsavedThemeEdits

        return VStack(alignment: .leading, spacing: 0) {
            // Sticky HIG Header Bar: Back (left), Identity & Status (middle), Revert / Menu / Save (right)
            HStack(spacing: 8) {
                Button {
                    setRoute(.overview)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(compact ? "Back" : "Themes")
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(store.activeThemeDisplayName)
                            .font(.system(size: compact ? 13 : 14, weight: .semibold, design: resolvedTheme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(resolvedTheme.textPrimary)
                            .lineLimit(1)

                        if justSavedBanner {
                            Label("Saved", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.green)
                        } else if isModified {
                            Text(isSavedCustom ? "Modified" : "Custom")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.orange.opacity(0.14)))
                        }
                    }

                    if !compact {
                        Text(
                            isSavedCustom
                                ? "Saved in My Themes · Based on \(store.activeBaseBuiltInTheme.name)"
                                : (isModified ? "Editing a custom variation of \(store.activeBaseBuiltInTheme.name)" : "Built-in theme · Editing creates a custom theme")
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(resolvedTheme.textSecondary)
                    }
                }

                Spacer(minLength: 4)

                if isModified {
                    Button("Revert") {
                        store.revertUnsavedThemeEdits()
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .summonTooltip("Discard unsaved changes")
                }

                if let saved = store.activeSavedCustomTheme {
                    Menu {
                        Button("Save as Copy…") {
                            nameSheetMode = .saveNew(suggestedName: "\(saved.name) Copy")
                        }
                        Button("Rename…") {
                            nameSheetMode = .rename(themeId: saved.id, currentName: saved.name)
                        }
                        Divider()
                        Button("Delete Theme", role: .destructive) {
                            store.deleteCustomTheme(id: saved.id)
                            setRoute(.overview)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 14))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Button {
                    triggerSaveFlow()
                } label: {
                    Text(isSavedCustom ? "Save" : (compact ? "Save…" : "Save Theme…"))
                }
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                .disabled(isSavedCustom && !isModified)
            }
            .padding(.bottom, 10)

            Divider().opacity(0.65)

            // 3-section Target Switcher: Backdrop | Cards | Zones (each theme defines independent defaults!)
            Picker("Edit Target", selection: $editorTargetTab) {
                ForEach(EditorTargetTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(compact ? .small : .regular)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // Scrollable grouped editor controls (most frequently tuned at top)
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 14 : 16) {
                    if editorTargetTab == .cards {
                        themeCardsDefaultsEditor
                    } else if editorTargetTab == .zones {
                        themeZonesDefaultsEditor
                    } else {
                        backdropEditorSections(profileTheme: profileTheme)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 10)
                .padding(.trailing, 3)
            }
        }
        .frame(height: compact ? compactScrollablePaneHeight : nil)
    }

    @ViewBuilder
    private var themeCardsDefaultsEditor: some View {
        let previewScheme = componentEditingColorMode ?? resolvedTheme.colorScheme
        let sampleCard = Card(profileId: store.activeProfileId, cardType: .snippet, title: "Sample Card")
        let resolvedCard = store.resolvedCardAppearance(for: sampleCard, colorScheme: previewScheme)

        editorSection(
            title: "Card Defaults",
            subtitle: compact ? nil : "Configure default Light & Dark colors, frost/blur, frame styling, borders, and fonts for every Workspace-bound card.",
            trailingHeader: store.activeThemeSettings.themeOverrides.cardDefaults != nil
                ? AnyView(
                    Button("Reset Cards") {
                        store.resetThemeCardDefaults()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(resolvedTheme.accent)
                )
                : nil
        ) {
            AppearanceKnobsEditor(
                resolved: resolvedCard,
                isZone: false,
                editingColorMode: $componentEditingColorMode,
                scale: store.settings.readingTextScale,
                compact: compact,
                showColorPresets: false,
                onMutateSpec: { mutate in
                    store.updateThemeCardDefaults(mutate)
                }
            )
        }
    }

    @ViewBuilder
    private var themeZonesDefaultsEditor: some View {
        let previewScheme = componentEditingColorMode ?? resolvedTheme.colorScheme
        let sampleZone = SpatialZone(profileId: store.activeProfileId, title: "Sample Zone")
        let resolvedZone = store.resolvedZoneAppearance(for: sampleZone, colorScheme: previewScheme)

        editorSection(
            title: "Spatial Zone Defaults",
            subtitle: compact ? nil : "Configure default Light & Dark frost/blur bar, opacity, borders, and typography for every Workspace-bound zone.",
            trailingHeader: store.activeThemeSettings.themeOverrides.zoneDefaults != nil
                ? AnyView(
                    Button("Reset Zones") {
                        store.resetThemeZoneDefaults()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(resolvedTheme.accent)
                )
                : nil
        ) {
            AppearanceKnobsEditor(
                resolved: resolvedZone,
                isZone: true,
                editingColorMode: $componentEditingColorMode,
                scale: store.settings.readingTextScale,
                compact: compact,
                showColorPresets: false,
                onMutateSpec: { mutate in
                    store.updateThemeZoneDefaults(mutate)
                }
            )
        }
    }

    @ViewBuilder
    private func backdropEditorSections(profileTheme: ProfileThemeSettings) -> some View {
        // Section 1: Backdrop Blur & Tint
                    editorSection(
                        title: "Backdrop Blur & Tint",
                        subtitle: compact ? nil : "Control the optical frosted glass blur and dimming behind Summon."
                    ) {
                        VStack(alignment: .leading, spacing: 11) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Blur Style")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(resolvedTheme.textPrimary)
                                    Spacer()
                                    Text(profileTheme.backdropBlurStyle.shortDescription)
                                        .font(.system(size: 10))
                                        .foregroundStyle(resolvedTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                LazyVGrid(
                                    columns: [
                                        GridItem(.flexible(), spacing: 6),
                                        GridItem(.flexible(), spacing: 6),
                                        GridItem(.flexible(), spacing: 6)
                                    ],
                                    spacing: 6
                                ) {
                                    ForEach(BackdropBlurStyle.allCases) { style in
                                        let selected = (profileTheme.backdropBlurStyle == style)
                                        let hovered = (hoveredBlurStyle == style)
                                        Button {
                                            store.updateBackdropBlurStyle(style)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: style.symbolName)
                                                    .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                                                Text(style.displayName)
                                                    .font(.system(size: compact ? 10.5 : 11.5, weight: selected ? .semibold : .medium))
                                                    .lineLimit(1)
                                            }
                                            .foregroundStyle(selected ? resolvedTheme.accentText : resolvedTheme.textPrimary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, compact ? 5.5 : 6)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(selected ? resolvedTheme.accent : (hovered ? resolvedTheme.subtleFill : resolvedTheme.panelSurface.opacity(0.9)))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .strokeBorder(selected ? Color.clear : (hovered ? resolvedTheme.accent.opacity(0.45) : resolvedTheme.border.opacity(0.8)), lineWidth: 0.8)
                                            )
                                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .onHover { isOver in
                                            if isOver { hoveredBlurStyle = style } else if hoveredBlurStyle == style { hoveredBlurStyle = nil }
                                        }
                                        .summonTooltip(style.displayName, subtitle: style.detailedDescription, tags: style.tags)
                                        .accessibilityLabel("\(style.displayName). \(style.detailedDescription)")
                                        .accessibilityAddTraits(selected ? .isSelected : [])
                                    }
                                }
                            }

                            if profileTheme.backdropBlurStyle != .none {
                                sliderRow(
                                    label: "Blur Strength",
                                    value: Binding(
                                        get: { store.activeThemeSettings.backdropBlurIntensity },
                                        set: { store.updateBackdropBlurIntensity($0) }
                                    ),
                                    range: 0.0...1.0,
                                    step: 0.02,
                                    valueText: "\(Int(round(profileTheme.backdropBlurIntensity * 100)))%"
                                )
                            }

                            if reduceTransparency {
                                Label(
                                    "macOS Reduce Transparency is on (Accessibility → Display), which disables live desktop blur.",
                                    systemImage: "info.circle"
                                )
                                .font(.system(size: 10.5))
                                .foregroundStyle(.orange)
                            }

                            Divider().opacity(0.5)

                            sliderRow(
                                label: "Tint (Light)",
                                value: Binding(
                                    get: { store.activeThemeSettings.backdropTintLight },
                                    set: { store.updateBackdropTintLight($0) }
                                ),
                                range: 0.0...0.50,
                                step: 0.01,
                                valueText: "\(Int(round(profileTheme.backdropTintLight * 100)))%"
                            )

                            sliderRow(
                                label: "Tint (Dark)",
                                value: Binding(
                                    get: { store.activeThemeSettings.backdropTintDark },
                                    set: { store.updateBackdropTintDark($0) }
                                ),
                                range: 0.0...0.50,
                                step: 0.01,
                                valueText: "\(Int(round(profileTheme.backdropTintDark * 100)))%"
                            )
                        }
                    }

                    // Section 2: Surface Material & Glow
                    editorSection(
                        title: "Card Surface & Glow",
                        subtitle: compact ? nil : "Choose the physical materiality of cards & panels and the active highlight glow color."
                    ) {
                        VStack(alignment: .leading, spacing: 12) {
                            SurfaceEffectPickerView(
                                activeMaterial: resolvedTheme.effectiveMaterialStyle,
                                themeSignatureMaterial: store.activeBaseBuiltInTheme.traits.materialStyle,
                                compact: !isWideGallery,
                                onSelect: { material in
                                    store.updateSurfaceMaterial(material)
                                }
                            )

                            if resolvedTheme.effectiveMaterialStyle.supportsPointerSheen {
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(resolvedTheme.iconAccent)
                                    Text("Gradient sheen active: cards respond with a subtle cursor-follow sheen highlight.")
                                        .font(LumenFontRegistry.uiFont(size: 11))
                                        .foregroundStyle(resolvedTheme.textSecondary)
                                }
                            }

                            Divider().overlay(resolvedTheme.border)

                            HStack(spacing: 10) {
                                CardTypeCornerBadgeView(
                                    cardType: .terminal,
                                    foregroundColor: resolvedTheme.textPrimary,
                                    isRunning: true,
                                    runningGlowHex: profileTheme.runningGlowColorHex,
                                    compact: compact
                                )

                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Glow & Highlight")
                                        .font(.system(size: compact ? 11.5 : 12, weight: .semibold))
                                        .foregroundStyle(resolvedTheme.textPrimary)
                                    if !compact {
                                        Text("Running Terminal/Browser icons and hovered card glow")
                                            .font(.system(size: 11))
                                            .foregroundStyle(resolvedTheme.textSecondary)
                                    }
                                }

                                Spacer()

                                HStack(spacing: compact ? 5 : 6) {
                                    let themePairedGlow = ColorPalette.normalizeHex(store.activeBaseBuiltInTheme.defaultRunningGlowHex)
                                    let glowSwatches: [String] = {
                                        let base = ["#3B82F6", "#06B6D4", "#10B981", "#8B5CF6", "#F43F5E", "#F59E0B"]
                                        var list = [themePairedGlow]
                                        for hex in base where !list.contains(hex) {
                                            list.append(hex)
                                        }
                                        return Array(list.prefix(6))
                                    }()
                                    ForEach(glowSwatches, id: \.self) { hex in
                                        let selected = ColorPalette.normalizeHex(profileTheme.runningGlowColorHex) == hex
                                        Button {
                                            store.updateRunningGlowColor(hex: hex)
                                        } label: {
                                            Circle()
                                                .fill(ColorPalette.color(fromHex: hex))
                                                .frame(width: compact ? 16 : 18, height: compact ? 16 : 18)
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(selected ? resolvedTheme.textPrimary : Color.clear, lineWidth: 2)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                        .summonTooltip(hex == themePairedGlow ? "Theme paired glow" : "Set glow color")
                                    }

                                    ColorPicker(
                                        "",
                                        selection: Binding(
                                            get: { ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex) },
                                            set: { store.updateRunningGlowColor(hex: ColorPalette.hexString(from: $0)) }
                                        ),
                                        supportsOpacity: false
                                    )
                                    .labelsHidden()
                                    .summonTooltip("Pick custom glow color")
                                }
                            }
                        }
                    }

                    // Section 3: Palette Colors (Light / Dark mode tabs)
                    editorSection(
                        title: "Palette Colors",
                        subtitle: compact ? nil : "Customize Accent, Panel Surface, and Backdrop Tint colors for Light and Dark modes.",
                        trailingHeader: AnyView(
                            Picker("", selection: $editingColorSchemeTab) {
                                Text("Light").tag(ColorScheme.light)
                                Text("Dark").tag(ColorScheme.dark)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 114)
                            .controlSize(.small)
                        )
                    ) {
                        let isEditingDark = (editingColorSchemeTab == .dark)
                        let basePalette = store.activeBaseBuiltInTheme.palette(for: editingColorSchemeTab)
                        let ov = profileTheme.themeOverrides

                        VStack(spacing: 9) {
                            colorOverrideRow(
                                title: "Accent Color",
                                subtitle: compact ? nil : "Buttons, active pills, and selection indicators",
                                currentHex: (isEditingDark ? ov.darkAccentHex : ov.lightAccentHex) ?? basePalette.accentHex,
                                isCustomized: (isEditingDark ? ov.darkAccentHex : ov.lightAccentHex) != nil,
                                onChange: { hex in
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkAccentHex = hex } else { o.lightAccentHex = hex }
                                    }
                                },
                                onReset: {
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkAccentHex = nil } else { o.lightAccentHex = nil }
                                    }
                                }
                            )

                            Divider().opacity(0.45)

                            colorOverrideRow(
                                title: "Panel Surface",
                                subtitle: compact ? nil : "Master List, Card Editor, and popover backgrounds",
                                currentHex: (isEditingDark ? ov.darkPanelSurfaceHex : ov.lightPanelSurfaceHex) ?? basePalette.panelSurfaceHex,
                                isCustomized: (isEditingDark ? ov.darkPanelSurfaceHex : ov.lightPanelSurfaceHex) != nil,
                                onChange: { hex in
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkPanelSurfaceHex = hex } else { o.lightPanelSurfaceHex = hex }
                                    }
                                },
                                onReset: {
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkPanelSurfaceHex = nil } else { o.lightPanelSurfaceHex = nil }
                                    }
                                }
                            )

                            Divider().opacity(0.45)

                            colorOverrideRow(
                                title: "Backdrop Tint Color",
                                subtitle: compact ? nil : "Hue of the full-screen veil behind Summon",
                                currentHex: (isEditingDark ? ov.darkBackdropScrimHex : ov.lightBackdropScrimHex) ?? basePalette.backdropScrimHex,
                                isCustomized: (isEditingDark ? ov.darkBackdropScrimHex : ov.lightBackdropScrimHex) != nil,
                                onChange: { hex in
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkBackdropScrimHex = hex } else { o.lightBackdropScrimHex = hex }
                                    }
                                },
                                onReset: {
                                    store.updateThemeOverrides { o in
                                        if isEditingDark { o.darkBackdropScrimHex = nil } else { o.lightBackdropScrimHex = nil }
                                    }
                                }
                            )
                        }
                    }

                    // Section 4: Shape & Typography
                    editorSection(
                        title: "Shape & Typography",
                        subtitle: compact ? nil : "Fine-tune card corner roundness and heading typeface."
                    ) {
                        let currentRadius = profileTheme.themeOverrides.cardCornerRadius ?? Double(store.activeBaseBuiltInTheme.traits.cardCornerRadius)
                        let currentFont = profileTheme.themeOverrides.titleFontStyle ?? store.activeBaseBuiltInTheme.traits.titleFont

                        VStack(alignment: .leading, spacing: 11) {
                            HStack(spacing: 10) {
                                Text("Corner Radius")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                    .frame(width: compact ? 94 : 118, alignment: .leading)

                                Slider(
                                    value: Binding(
                                        get: { currentRadius },
                                        set: { newVal in
                                            store.updateThemeOverrides { $0.cardCornerRadius = round(newVal) }
                                        }
                                    ),
                                    in: 3...22,
                                    step: 1
                                )
                                .controlSize(.small)

                                Text("\(Int(round(currentRadius))) pt")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(resolvedTheme.textSecondary)
                                    .frame(width: 34, alignment: .trailing)

                                if profileTheme.themeOverrides.cardCornerRadius != nil {
                                    Button("Reset") {
                                        store.updateThemeOverrides { $0.cardCornerRadius = nil }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(resolvedTheme.accent)
                                }
                            }

                            HStack(spacing: 10) {
                                Text("Title Font")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(resolvedTheme.textPrimary)
                                    .frame(width: compact ? 94 : 118, alignment: .leading)

                                Picker("", selection: Binding(
                                    get: { currentFont },
                                    set: { newFont in
                                        store.updateThemeOverrides { $0.titleFontStyle = newFont }
                                    }
                                )) {
                                    ForEach(ThemeFontStyle.allCases) { fontStyle in
                                        Text(fontStyle.displayName).tag(fontStyle)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .controlSize(.small)
                            }
                        }
                    }
    }

    // MARK: - 3. Change Theme Browser (My Themes vs Theme Library)

    private var browserPane: some View {
        let profileTheme = store.activeThemeSettings
        let customOverride: ThemeMaterialStyle? = profileTheme.surfaceEffect == .themeDefault
            ? nil
            : resolvedTheme.effectiveMaterialStyle

        return VStack(alignment: .leading, spacing: 10) {
            // Sticky Header: Back (left), My Themes vs Theme Library filter (right)
            HStack(spacing: 8) {
                Button {
                    setRoute(.overview)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(compact ? "Back" : "Themes")
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))

                Text("Change Theme · \(store.activeProfile.name)")
                    .font(.system(size: compact ? 13 : 14.5, weight: .semibold))
                    .foregroundStyle(resolvedTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                Picker("", selection: $browserSource) {
                    Text("My Themes (\(store.settings.customThemes.count))").tag(BrowserSourceFilter.myThemes)
                    Text("Theme Library").tag(BrowserSourceFilter.library)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: compact ? 256 : 272)
                .controlSize(.small)
            }

            if browserSource == .library {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(ThemeCategory.allCases) { category in
                            let isActive = (selectedLibraryCategory == category)
                            Button {
                                selectedLibraryCategory = category
                            } label: {
                                Text(category.rawValue)
                                    .font(LumenFontRegistry.uiFont(size: 11, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(isActive ? resolvedTheme.accentText : resolvedTheme.textPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                            .fill(isActive ? resolvedTheme.accent : resolvedTheme.subtleFill)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                            .strokeBorder(isActive ? Color.clear : resolvedTheme.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if selectedLibraryCategory == .all {
                            // 1. Clean Lumen Design System Themes (9 themes) on top
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    SummonMonoEyebrow(text: "Lumen Design System · \(ThemeCatalog.lumenThemes.count)")
                                    Spacer()
                                }
                                LazyVGrid(columns: themeColumns, spacing: isWideGallery ? 12 : 10) {
                                    ForEach(ThemeCatalog.lumenThemes) { appTheme in
                                        libraryThemeTile(appTheme, customOverride: customOverride)
                                    }
                                }
                            }

                            Divider().overlay(resolvedTheme.border)

                            // 2. Studio Craft Themes (16 Desktop Theme Study dual-mode themes)
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    SummonMonoEyebrow(text: "Studio Craft · \(ThemeCatalog.studioCraftThemes.count)")
                                    Spacer()
                                }
                                LazyVGrid(columns: themeColumns, spacing: isWideGallery ? 12 : 10) {
                                    ForEach(ThemeCatalog.studioCraftThemes) { appTheme in
                                        libraryThemeTile(appTheme, customOverride: customOverride)
                                    }
                                }
                            }

                            Divider().overlay(resolvedTheme.border)

                            // 3. Classic Glass & Tactile Themes (18 themes) directly below
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    SummonMonoEyebrow(text: "Classic Themes · \(ThemeCatalog.classicThemes.count)")
                                    Spacer()
                                }
                                LazyVGrid(columns: themeColumns, spacing: isWideGallery ? 12 : 10) {
                                    ForEach(ThemeCatalog.classicThemes) { appTheme in
                                        libraryThemeTile(appTheme, customOverride: customOverride)
                                    }
                                }
                            }
                        } else {
                            let filtered = ThemeCatalog.themes(in: selectedLibraryCategory)
                            LazyVGrid(columns: themeColumns, spacing: isWideGallery ? 12 : 10) {
                                ForEach(filtered) { appTheme in
                                    libraryThemeTile(appTheme, customOverride: customOverride)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.trailing, 3)
                }
            } else {
                if store.settings.customThemes.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        Image(systemName: "paintpalette")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(resolvedTheme.textTertiary)
                        Text("No Saved Themes Yet")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(resolvedTheme.textPrimary)
                        Text("Edit any theme's blur, tint, surface effect, glow, or colors and click Save to keep it here.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(resolvedTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 300)
                        Button {
                            setRoute(.edit)
                        } label: {
                            Label("Customize Current Theme", systemImage: "slider.horizontal.3")
                        }
                        .buttonStyle(SummonPrimaryButtonStyle())
                        .padding(.top, 4)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: themeColumns, spacing: isWideGallery ? 12 : 10) {
                            ForEach(store.settings.customThemes) { custom in
                                let materialized = custom.materializedTheme()
                                let isSelected = (profileTheme.themeId == custom.id)
                                ZStack(alignment: .topTrailing) {
                                    ThemePreviewCardView(
                                        appTheme: materialized,
                                        previewScheme: resolvedTheme.colorScheme,
                                        isSelected: isSelected,
                                        activeMaterialOverride: nil,
                                        compact: !isWideGallery,
                                        onSelect: {
                                            store.updateTheme(id: custom.id)
                                        }
                                    )

                                    Menu {
                                        Button("Edit Theme") {
                                            store.updateTheme(id: custom.id)
                                            setRoute(.edit)
                                        }
                                        Button("Rename…") {
                                            nameSheetMode = .rename(themeId: custom.id, currentName: custom.name)
                                        }
                                        Divider()
                                        Button("Delete", role: .destructive) {
                                            store.deleteCustomTheme(id: custom.id)
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(resolvedTheme.textPrimary)
                                            .frame(width: 22, height: 22)
                                            .background(Circle().fill(resolvedTheme.panelSurface.opacity(0.92)))
                                            .overlay(Circle().strokeBorder(resolvedTheme.border, lineWidth: 0.7))
                                    }
                                    .menuStyle(.borderlessButton)
                                    .menuIndicator(.hidden)
                                    .fixedSize()
                                    .padding(10)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                        .padding(.trailing, 3)
                    }
                }
            }
        }
        .padding(.top, 2)
        .frame(height: compact ? compactScrollablePaneHeight : nil)
    }

    // MARK: - Helpers & Reusable Lumen Building Blocks

    @ViewBuilder
    private func libraryThemeTile(_ appTheme: AppTheme, customOverride: ThemeMaterialStyle?) -> some View {
        let isSelected = (store.activeThemeSettings.themeId == appTheme.id && store.activeSavedCustomTheme == nil)
        ThemePreviewCardView(
            appTheme: appTheme,
            previewScheme: resolvedTheme.colorScheme,
            isSelected: isSelected,
            activeMaterialOverride: isSelected ? customOverride : nil,
            compact: !isWideGallery,
            onSelect: {
                store.updateTheme(id: appTheme.id)
            }
        )
    }

    private func triggerSaveFlow() {
        if store.activeSavedCustomTheme != nil {
            store.saveCurrentTheme(asNewName: nil)
            flashSavedConfirmation()
        } else {
            let suggested = "My \(store.activeBaseBuiltInTheme.name)"
            nameSheetMode = .saveNew(suggestedName: suggested)
        }
    }

    private func flashSavedConfirmation() {
        justSavedBanner = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            justSavedBanner = false
        }
    }

    private var heroThemePreview: some View {
        let glowColor = ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex)
        let cardR = min(14, max(6, resolvedTheme.traits.cardCornerRadius * 0.72))

        return ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [
                    ColorPalette.color(fromHex: resolvedTheme.palette.backdropOpaqueHex),
                    resolvedTheme.accent.opacity(resolvedTheme.isDark ? 0.22 : 0.14),
                    ColorPalette.color(fromHex: resolvedTheme.palette.backdropOpaqueHex).opacity(0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: compact ? 6 : 8) {
                VStack(spacing: compact ? 5 : 7) {
                    RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous)
                        .fill(resolvedTheme.panelSurface)
                        .overlay(
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Circle().fill(resolvedTheme.accent).frame(width: 5, height: 5)
                                    RoundedRectangle(cornerRadius: 2).fill(resolvedTheme.textPrimary.opacity(0.85)).frame(maxWidth: .infinity, maxHeight: 4)
                                }
                                RoundedRectangle(cornerRadius: 1.5).fill(resolvedTheme.textSecondary.opacity(0.45)).frame(height: 3)
                            }
                            .padding(compact ? 6 : 8)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous)
                                .strokeBorder(resolvedTheme.border, lineWidth: 0.9)
                        )

                    RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous)
                        .fill(Color(red: 0.09, green: 0.10, blue: 0.14))
                        .overlay(
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(glowColor)
                                        .frame(width: 5, height: 5)
                                        .shadow(color: glowColor, radius: 3)
                                    RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.8)).frame(maxWidth: .infinity, maxHeight: 3.5)
                                }
                                RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.48, green: 0.64, blue: 0.97).opacity(0.85)).frame(height: 2.5)
                            }
                            .padding(compact ? 6 : 8)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous)
                                .strokeBorder(glowColor.opacity(0.75), lineWidth: 1.2)
                        )
                        .shadow(color: glowColor.opacity(0.35), radius: 6)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        RoundedRectangle(cornerRadius: 2).fill(resolvedTheme.accent).frame(width: compact ? 16 : 24, height: 4)
                        Spacer()
                        Circle().fill(resolvedTheme.textSecondary.opacity(0.5)).frame(width: 4, height: 4)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .background(resolvedTheme.panelHeader)

                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(resolvedTheme.textPrimary.opacity(0.82)).frame(height: 3.5)
                        RoundedRectangle(cornerRadius: 2).fill(resolvedTheme.textSecondary.opacity(0.55)).frame(width: compact ? 24 : 42, height: 3)
                        RoundedRectangle(cornerRadius: 2).fill(resolvedTheme.textPrimary.opacity(0.68)).frame(width: compact ? 30 : 50, height: 3.5)
                    }
                    .padding(.horizontal, 5)
                    Spacer(minLength: 0)
                }
                .frame(width: compact ? 48 : 74)
                .background(resolvedTheme.panelSurface)
                .clipShape(RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cardR * 0.75, style: .continuous)
                        .strokeBorder(resolvedTheme.border, lineWidth: 0.85)
                )
            }
            .padding(compact ? 8 : 11)
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(resolvedTheme.border, lineWidth: 1)
        )
    }

    private func themeStatusBadge(isSavedCustom: Bool, isUnsavedCustom: Bool) -> some View {
        let label: String
        let tint: Color
        if isUnsavedCustom {
            label = isSavedCustom ? "Modified" : "Unsaved"
            tint = .orange
        } else if isSavedCustom {
            label = "My Theme"
            tint = resolvedTheme.accent
        } else {
            label = "Library"
            tint = resolvedTheme.textSecondary
        }

        return Text(label)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.13)))
    }

    private var activeThemeSubtitle: String {
        if let saved = store.activeSavedCustomTheme {
            return "Saved custom theme based on \(ThemeCatalog.theme(id: saved.baseThemeId).name)."
        }
        if store.activeThemeSettings.hasUnsavedThemeEdits {
            return "Unsaved custom edits over \(store.activeBaseBuiltInTheme.name)."
        }
        return store.activeBaseBuiltInTheme.tagline
    }

    private var modeStatusCaption: String {
        switch store.settings.appearancePreference {
        case .system: return "App-wide · Following macOS (\(resolvedTheme.isDark ? "Dark" : "Light"))"
        case .light: return "App-wide · Always Light"
        case .dark: return "App-wide · Always Dark"
        }
    }

    private func specPill(icon: String, text: String) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(resolvedTheme.textPrimary.opacity(0.86))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(resolvedTheme.panelSurface.opacity(0.9)))
        .overlay(Capsule().strokeBorder(resolvedTheme.border.opacity(0.75), lineWidth: 0.7))
    }

    private func groupedCard<Content: View>(padding: CGFloat = 14, @ViewBuilder content: () -> Content) -> some View {
        let radius = max(8, min(14, resolvedTheme.traits.cardCornerRadius))
        return content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(resolvedTheme.subtleFill.opacity(0.60))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(resolvedTheme.border, lineWidth: 1)
            )
    }

    private func editorSection<Content: View>(
        title: String,
        subtitle: String?,
        trailingHeader: AnyView? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    SummonMonoEyebrow(text: title)
                    if let subtitle {
                        Text(subtitle)
                            .font(LumenFontRegistry.uiFont(size: 11.5))
                            .foregroundStyle(resolvedTheme.textSecondary)
                    }
                }
                Spacer()
                if let trailingHeader {
                    trailingHeader
                }
            }

            groupedCard(padding: compact ? 11 : 14) {
                content()
            }
        }
    }

    private func sliderRow(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String
    ) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: compact ? 11.5 : 12, weight: .medium))
                .foregroundStyle(resolvedTheme.textPrimary)
                .frame(width: compact ? 86 : 118, alignment: .leading)

            Slider(value: value, in: range, step: step)
                .controlSize(.small)

            Text(valueText)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(resolvedTheme.textSecondary)
                .frame(width: 36, alignment: .trailing)
        }
    }

    private func colorOverrideRow(
        title: String,
        subtitle: String?,
        currentHex: String,
        isCustomized: Bool,
        onChange: @escaping (String) -> Void,
        onReset: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: compact ? 11.5 : 12, weight: .semibold))
                    .foregroundStyle(resolvedTheme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(resolvedTheme.textSecondary)
                }
            }

            Spacer()

            if isCustomized {
                Button("Reset", action: onReset)
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(resolvedTheme.accent)
            }

            Text(ColorPalette.normalizeHex(currentHex))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(resolvedTheme.textTertiary)

            ColorPicker(
                "",
                selection: Binding(
                    get: { ColorPalette.color(fromHex: currentHex) },
                    set: { onChange(ColorPalette.hexString(from: $0)) }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
        }
    }
}

/// Crisp inline modal card for naming a new custom theme or renaming an existing one in My Themes.
/// Works identically inside both Settings (`NSWindow`) and the floating overlay (`NSPopover`).
private struct ThemeNamePromptCard: View {
    let title: String
    let subtitle: String
    let confirmTitle: String
    let initialName: String
    let compact: Bool
    let onCancel: () -> Void
    let onConfirm: (String) -> Void

    @State private var nameInput: String = ""
    @FocusState private var isFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("e.g. Midnight Frost, Studio Warm", text: $nameInput)
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .font(.system(size: 13))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                        .strokeBorder(
                            isFieldFocused ? theme.accent : theme.border,
                            lineWidth: isFieldFocused ? 1.75 : 1
                        )
                )
                .shadow(
                    color: isFieldFocused ? theme.accent.opacity(0.24) : .clear,
                    radius: isFieldFocused ? 4 : 0
                )
                .focused($isFieldFocused)
                .onSubmit {
                    guard !trimmed.isEmpty else { return }
                    onConfirm(trimmed)
                }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)

                Button(confirmTitle) {
                    onConfirm(trimmed)
                }
                .buttonStyle(SummonPrimaryButtonStyle())
                .disabled(trimmed.isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: compact ? 344 : 380)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.panelSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(theme.isDark ? 0.45 : 0.18), radius: 22, y: 10)
        .onAppear {
            nameInput = initialName
            isFieldFocused = true
        }
    }
}
