import SwiftUI

// MARK: - Unified Element Appearance Source Bar + Composable Knobs Editor

/// Top binding bar shown in both `CardEditorView` and `ZoneEditorView`:
/// displays the live 3-state appearance status (`Workspace Theme`, `Theme: <Name>`, or `Custom`),
/// lets the user bind to `Workspace Theme` or any built-in / `My Themes` theme in one click,
/// and offers one-click "Save as Theme…" to promote a Custom look into `My Themes`.
struct ElementAppearanceSourceBar: View {
    let store: CanvasStore
    let resolved: ResolvedElementAppearance
    let elementKindLabel: String
    let scale: ReadingTextScale
    let onSelectWorkspaceTheme: () -> Void
    let onSelectSpecificTheme: (String) -> Void
    let onSaveAsCustomTheme: (String) -> Void

    @State private var isPromptingSaveTheme: Bool = false
    @State private var newThemeName: String = ""
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Appearance Source")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 5) {
                        statusPill
                        Text(statusSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if resolved.source != .workspace {
                    Button("Workspace") {
                        onSelectWorkspaceTheme()
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .summonTooltip(
                        "Follow Workspace Theme",
                        subtitle: "Clears custom styling so this \(elementKindLabel.lowercased()) automatically updates with your workspace theme"
                    )
                }

                themePickerMenu
            }

            if resolved.source == .custom {
                if isPromptingSaveTheme {
                    HStack(spacing: 6) {
                        TextField("Theme name (e.g. Studio Frost)", text: $newThemeName)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(theme.inputBackground)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(theme.border, lineWidth: 1)
                            )
                            .onSubmit { commitSaveTheme() }

                        Button("Save") { commitSaveTheme() }
                            .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                            .disabled(newThemeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button("Cancel") {
                            isPromptingSaveTheme = false
                            newThemeName = ""
                        }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text("Custom \(elementKindLabel.lowercased()) — immune to workspace theme switches.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(2)
                        Spacer()
                        Button {
                            newThemeName = "My \(store.activeBaseBuiltInTheme.name)"
                            isPromptingSaveTheme = true
                        } label: {
                            Label("Save as Theme…", systemImage: "square.and.arrow.down")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        .summonTooltip(
                            "Save into My Themes",
                            subtitle: "Saves this style as a reusable theme and links this \(elementKindLabel.lowercased()) to it"
                        )
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.orange.opacity(theme.isDark ? 0.14 : 0.08))
                    )
                }
            }
        }
    }

    private func commitSaveTheme() {
        let trimmed = newThemeName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSaveAsCustomTheme(trimmed)
        isPromptingSaveTheme = false
        newThemeName = ""
    }

    @ViewBuilder
    private var statusPill: some View {
        let (label, tint): (String, Color) = {
            switch resolved.source {
            case .workspace: return ("Workspace", theme.iconAccent)
            case .theme: return (resolved.effectiveThemeName, theme.accent)
            case .custom: return ("Custom", .orange)
            }
        }()

        Text(label)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.14)))
    }

    private var statusSubtitle: String {
        switch resolved.source {
        case .workspace:
            return "Following \(store.activeThemeDisplayName)"
        case .theme:
            return "Live-linked to this theme"
        case .custom:
            return "Independent overrides"
        }
    }

    private var themePickerMenu: some View {
        Menu {
            Button {
                onSelectWorkspaceTheme()
            } label: {
                if resolved.source == .workspace {
                    Label("Workspace Theme (\(store.activeThemeDisplayName))", systemImage: "checkmark")
                } else {
                    Text("Workspace Theme (\(store.activeThemeDisplayName))")
                }
            }

            if !store.settings.customThemes.isEmpty {
                Divider()
                Section("My Themes") {
                    ForEach(store.settings.customThemes) { custom in
                        Button {
                            onSelectSpecificTheme(custom.id)
                        } label: {
                            if resolved.source == .theme && resolved.effectiveThemeId == custom.id {
                                Label(custom.name, systemImage: "checkmark")
                            } else {
                                Text(custom.name)
                            }
                        }
                    }
                }
            }

            Divider()
            Menu("Lumen Themes (\(ThemeCatalog.lumenThemes.count))") {
                ForEach(ThemeCatalog.lumenThemes) { appTheme in
                    themeMenuButton(appTheme)
                }
            }

            Menu("Studio Craft (\(ThemeCatalog.studioCraftThemes.count))") {
                ForEach(ThemeCatalog.studioCraftThemes) { appTheme in
                    themeMenuButton(appTheme)
                }
            }

            Menu("Classic Themes (\(ThemeCatalog.classicThemes.count))") {
                ForEach(ThemeCatalog.classicThemes) { appTheme in
                    themeMenuButton(appTheme)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "paintpalette")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(resolved.source == .theme ? resolved.effectiveThemeName : "Pick Theme")
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .fill(theme.panelSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .summonTooltip(
            "Apply a theme to this \(elementKindLabel.lowercased())",
            subtitle: "Binds live to the chosen theme without changing the rest of your workspace"
        )
    }

    @ViewBuilder
    private func themeMenuButton(_ appTheme: AppTheme) -> some View {
        Button {
            onSelectSpecificTheme(appTheme.id)
        } label: {
            if resolved.source == .theme && resolved.effectiveThemeId == appTheme.id {
                Label("\(appTheme.name) — \(appTheme.traits.cardFrameStyle.displayName)", systemImage: "checkmark")
            } else {
                Text("\(appTheme.name) — \(appTheme.traits.cardFrameStyle.displayName)")
            }
        }
    }
}

/// Reusable, DRY appearance knob panel shared across `CardEditorView`, `ZoneEditorView`,
/// AND `ThemeStudioView` (Cards & Zones tabs).
/// Exposes independent Light/Dark colors & opacity, editable blur strength bar & 6 frost types,
/// 8 surface materials, 13 Desktop Theme Study frame styles, borders, corner radius, shadows,
/// and Title/Body typography (system styles + all 12 bundled typefaces).
struct AppearanceKnobsEditor: View {
    let resolved: ResolvedElementAppearance
    let isZone: Bool
    @Binding var editingColorMode: ColorScheme?
    let scale: ReadingTextScale
    var compact: Bool = false
    var showColorPresets: Bool = true
    let onMutateSpec: ((inout ComponentAppearanceSpec) -> Void) -> Void
    var onApplyColorPreset: ((CardColorPreset) -> Void)? = nil

    @State private var isSurfaceStyleExpanded: Bool = false
    @State private var isTypographyExpanded: Bool = false
    @Environment(\.resolvedTheme) private var theme

    private var isEditingDark: Bool {
        (editingColorMode ?? (theme.isDark ? .dark : .light)) == .dark
    }

    private var activeModeSpec: SurfaceModeAppearance {
        resolved.modeSpec(isDark: isEditingDark)
    }

    private var activeBgHex: String {
        activeModeSpec.backgroundColorHex ?? resolved.backgroundColorHex
    }

    private var activeFgHex: String {
        activeModeSpec.foregroundColorHex ?? resolved.foregroundColorHex
    }

    private var activeAccentHex: String {
        activeModeSpec.accentColorHex ?? resolved.accentColorHex
    }

    private var activeBorderHex: String {
        activeModeSpec.borderColorHex ?? resolved.borderColorHex
    }

    private var activeOpacity: Double {
        activeModeSpec.backgroundOpacity ?? resolved.backgroundOpacity
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // 1. Light / Dark Mode Switcher (edits Light & Dark colors/opacity independently)
            HStack {
                Text("Mode Controls")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Color Mode", selection: Binding(
                    get: { editingColorMode ?? (theme.isDark ? .dark : .light) },
                    set: { editingColorMode = $0 }
                )) {
                    Label("Light", systemImage: "sun.max").tag(ColorScheme.light)
                    Label("Dark", systemImage: "moon").tag(ColorScheme.dark)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 148)
                .summonTooltip(
                    "Edit Light & Dark separately",
                    subtitle: "Colors and opacity are saved independently for Light mode and Dark mode"
                )
            }

            // 2. Frost & Blur Bar (placed right at the top for instant access, especially on Spatial Zones!)
            frostAndBlurSection

            Divider().opacity(0.55)

            // 3. Colors & Opacity (Light / Dark independent)
            colorsSection

            // 4. Surface Finish, Frame Style, Border & Shape (progressive disclosure)
            SummonDisclosureSection(
                isExpanded: $isSurfaceStyleExpanded,
                headerPadding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
                contentPadding: EdgeInsets(top: 0, leading: 10, bottom: 10, trailing: 10)
            ) {
                surfaceAndBorderSection
            } label: {
                HStack(spacing: 6) {
                    Text("Surface, Frame & Border")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Text("\(resolved.frameStyle.displayName) · \(Int(round(resolved.cornerRadius)))pt")
                        .font(LumenFontRegistry.monoFont(size: 10, weight: .regular))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.subtleFill.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.border.opacity(0.75), lineWidth: 0.8)
            )

            // 5. Typography (Title & Body fonts)
            SummonDisclosureSection(
                isExpanded: $isTypographyExpanded,
                headerPadding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
                contentPadding: EdgeInsets(top: 0, leading: 10, bottom: 10, trailing: 10)
            ) {
                typographySection
            } label: {
                HStack(spacing: 6) {
                    Text("Typography")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Text(currentFontSummary)
                        .font(LumenFontRegistry.monoFont(size: 10, weight: .regular))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.subtleFill.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.border.opacity(0.75), lineWidth: 0.8)
            )
        }
    }

    // MARK: - Frost & Editable Blur Bar

    private var frostAndBlurSection: some View {
        let currentBlurStyle = resolved.blurStyle
        let currentBlurValue = currentBlurStyle == .none ? 0.0 : resolved.blurIntensity

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Frost & Blur")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(currentBlurStyle == .none || currentBlurValue < 0.01
                     ? "Off"
                     : "\(currentBlurStyle.displayName) · \(Int(round(currentBlurValue * 100)))%")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }

            // Always-accessible Editable Blur Bar (dragging > 0% auto-enables Clear Frost!)
            HStack(spacing: 8) {
                Text("Blur")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 68, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { currentBlurValue },
                        set: { newVal in
                            let clamped = max(0.0, min(1.0, (newVal * 100).rounded() / 100))
                            onMutateSpec { spec in
                                if clamped < 0.01 {
                                    spec.blurStyle = BackdropBlurStyle.none
                                    spec.blurIntensity = 0.0
                                } else {
                                    if spec.blurStyle == nil || spec.blurStyle == BackdropBlurStyle.none {
                                        spec.blurStyle = .clearFrost
                                    }
                                    spec.blurIntensity = clamped
                                }
                            }
                        }
                    ),
                    in: 0.0...1.0,
                    step: 0.02
                )
                .controlSize(.small)

                Text("\(Int(round(currentBlurValue * 100)))%")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 34, alignment: .trailing)
            }

            // Frost Type 6-chip grid
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 5),
                    GridItem(.flexible(), spacing: 5),
                    GridItem(.flexible(), spacing: 5)
                ],
                spacing: 5
            ) {
                ForEach(BackdropBlurStyle.allCases) { style in
                    let selected = (currentBlurStyle == style)
                    Button {
                        onMutateSpec { spec in
                            spec.blurStyle = style
                            if style == .none {
                                spec.blurIntensity = 0.0
                            } else if (spec.blurIntensity ?? 0.0) < 0.02 {
                                spec.blurIntensity = isZone
                                    ? ElementAppearanceResolver.defaultZoneBlurIntensity
                                    : 0.35
                                // Gently lower opaque card fill when turning on blur so live frost shines through
                                if !isZone {
                                    if (spec.light.backgroundOpacity ?? 1.0) >= 0.99 {
                                        spec.light.backgroundOpacity = 0.72
                                    }
                                    if (spec.dark.backgroundOpacity ?? 1.0) >= 0.99 {
                                        spec.dark.backgroundOpacity = 0.68
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: style.symbolName)
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(style.displayName)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? theme.accentText : theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selected ? theme.accent : theme.panelSurface.opacity(0.9))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(selected ? Color.clear : theme.border.opacity(0.8), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                    .summonTooltip(style.displayName, subtitle: style.shortDescription)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            // Independent Light / Dark Background Opacity slider
            HStack(spacing: 8) {
                Text("Fill Opacity")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 68, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { activeOpacity },
                        set: { newVal in
                            let clamped = max(0.0, min(1.0, (newVal * 100).rounded() / 100))
                            onMutateSpec { spec in
                                if isEditingDark {
                                    spec.dark.backgroundOpacity = clamped
                                } else {
                                    spec.light.backgroundOpacity = clamped
                                }
                            }
                        }
                    ),
                    in: 0.0...1.0,
                    step: 0.02
                )
                .controlSize(.small)

                Text("\(Int(round(activeOpacity * 100)))%")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 34, alignment: .trailing)
            }
        }
    }

    // MARK: - Colors (Light / Dark Independent)

    private var colorsSection: some View {
        let contrastRatio = ColorPalette.contrastRatio(foregroundHex: activeFgHex, backgroundHex: activeBgHex)

        return VStack(alignment: .leading, spacing: 8) {
            if showColorPresets, let onApplyColorPreset {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Quick Color Presets")
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                        ForEach(ColorPalette.presets) { preset in
                            let chipBg = preset.backgroundColor(isDark: isEditingDark)
                            let chipFg = preset.foregroundColor(isDark: isEditingDark)
                            let isMatch = ColorPalette.normalizeHex(activeBgHex) == ColorPalette.normalizeHex(preset.backgroundHex(isDark: isEditingDark))
                                && ColorPalette.normalizeHex(activeFgHex) == ColorPalette.normalizeHex(preset.foregroundHex(isDark: isEditingDark))

                            Button {
                                onApplyColorPreset(preset)
                            } label: {
                                HStack(spacing: 4) {
                                    Circle().fill(chipFg).frame(width: 7, height: 7)
                                    Text(preset.name)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(chipFg)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(chipBg))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(isMatch ? theme.accent : Color.primary.opacity(0.14), lineWidth: isMatch ? 1.8 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            ColorSwatchRowView(
                label: "Background",
                swatches: isEditingDark ? ColorPalette.darkBackgroundSwatches : ColorPalette.backgroundSwatches,
                selectedHex: activeBgHex,
                onSelectHex: { hex in
                    let normalized = ColorPalette.normalizeHex(hex)
                    onMutateSpec { spec in
                        if isEditingDark {
                            spec.dark.backgroundColorHex = normalized
                        } else {
                            spec.light.backgroundColorHex = normalized
                        }
                    }
                }
            )

            ColorSwatchRowView(
                label: "Text",
                swatches: ColorPalette.foregroundSwatches,
                selectedHex: activeFgHex,
                onSelectHex: { hex in
                    let normalized = ColorPalette.normalizeHex(hex)
                    onMutateSpec { spec in
                        if isEditingDark {
                            spec.dark.foregroundColorHex = normalized
                        } else {
                            spec.light.foregroundColorHex = normalized
                        }
                    }
                }
            )

            // Compact inline Accent & Border color pickers
            HStack(spacing: 12) {
                compactColorPickerPill(
                    title: "Accent",
                    hex: activeAccentHex,
                    onChange: { hex in
                        onMutateSpec { spec in
                            if isEditingDark {
                                spec.dark.accentColorHex = hex
                            } else {
                                spec.light.accentColorHex = hex
                            }
                        }
                    }
                )

                compactColorPickerPill(
                    title: "Border",
                    hex: activeBorderHex,
                    onChange: { hex in
                        onMutateSpec { spec in
                            if isEditingDark {
                                spec.dark.borderColorHex = hex
                            } else {
                                spec.light.borderColorHex = hex
                            }
                        }
                    }
                )
            }

            if activeOpacity > 0.35 && contrastRatio < 4.5 {
                Label(
                    String(format: "Low contrast in %@ mode (%.1f:1) — text may be harder to read", isEditingDark ? "Dark" : "Light", contrastRatio),
                    systemImage: "circle.lefthalf.filled"
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.orange)
            }
        }
    }

    private func compactColorPickerPill(
        title: String,
        hex: String,
        onChange: @escaping (String) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(ColorPalette.normalizeHex(hex))
                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .regular))
                .foregroundStyle(theme.textTertiary)
            ColorPicker(
                "",
                selection: Binding(
                    get: { ColorPalette.color(fromHex: hex) },
                    set: { onChange(ColorPalette.hexString(from: $0)) }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.panelSurface.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.border.opacity(0.75), lineWidth: 0.75))
    }

    // MARK: - Surface Material, Frame Styling, Border & Shape

    private var surfaceAndBorderSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Frame Styling (from Lumen + Desktop Theme Study)
            VStack(alignment: .leading, spacing: 5) {
                Text("Frame Styling")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 5),
                        GridItem(.flexible(), spacing: 5),
                        GridItem(.flexible(), spacing: 5)
                    ],
                    spacing: 5
                ) {
                    ForEach(CardFrameStyle.allCases) { style in
                        let selected = (resolved.frameStyle == style)
                        Button {
                            onMutateSpec { $0.frameStyle = style }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: style.symbolName)
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(style.displayName)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? theme.accentText : theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .fill(selected ? theme.accent : theme.panelSurface.opacity(0.9))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : theme.border.opacity(0.8), lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .summonTooltip(style.displayName, subtitle: style.shortDescription)
                    }
                }
            }

            // Surface Material Finish
            VStack(alignment: .leading, spacing: 5) {
                Text("Surface Material")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 5),
                        GridItem(.flexible(), spacing: 5)
                    ],
                    spacing: 5
                ) {
                    ForEach(ThemeMaterialStyle.allCases) { mat in
                        let selected = (resolved.materialStyle == mat)
                        Button {
                            onMutateSpec { spec in
                                spec.materialStyle = mat
                                if !isZone {
                                    let defaultLight = ElementAppearanceResolver.defaultCardFillOpacity(for: mat, isDark: false)
                                    let defaultDark = ElementAppearanceResolver.defaultCardFillOpacity(for: mat, isDark: true)
                                    spec.light.backgroundOpacity = defaultLight
                                    spec.dark.backgroundOpacity = defaultDark
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mat.symbolName)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(mat.displayName)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(selected ? theme.accentText : theme.textPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .fill(selected ? theme.accent : theme.panelSurface.opacity(0.9))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : theme.border.opacity(0.8), lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .summonTooltip(mat.displayName, subtitle: mat.detailedDescription)
                    }
                }
            }

            // Border Style
            VStack(alignment: .leading, spacing: 5) {
                Text("Border Style")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                Picker("Border Style", selection: Binding(
                    get: { resolved.borderStyle },
                    set: { next in onMutateSpec { $0.borderStyle = next } }
                )) {
                    ForEach(SurfaceBorderStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }

            // Border Width slider
            HStack(spacing: 8) {
                Text("Border Width")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 82, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { Double(resolved.borderWidth) },
                        set: { val in
                            let snapped = (val * 2).rounded() / 2
                            onMutateSpec { $0.borderWidth = snapped }
                        }
                    ),
                    in: 0.0...4.0,
                    step: 0.5
                )
                .controlSize(.small)

                Text(String(format: "%.1f pt", resolved.borderWidth))
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 38, alignment: .trailing)
            }

            // Corner Radius slider
            HStack(spacing: 8) {
                Text("Corner Radius")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(width: 82, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { Double(resolved.cornerRadius) },
                        set: { val in onMutateSpec { $0.cornerRadius = val.rounded() } }
                    ),
                    in: 0.0...24.0,
                    step: 1.0
                )
                .controlSize(.small)

                Text("\(Int(round(resolved.cornerRadius))) pt")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 38, alignment: .trailing)
            }

            // Shadow Elevation
            VStack(alignment: .leading, spacing: 5) {
                Text("Shadow")
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                Picker("Shadow", selection: Binding(
                    get: { resolved.shadowStyle },
                    set: { next in onMutateSpec { $0.shadowStyle = next } }
                )) {
                    ForEach(SurfaceShadowStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }
        }
    }

    // MARK: - Typography (Title & Body Fonts)

    private var currentFontSummary: String {
        let titleName = SurfaceFontFamily.fromStoredName(resolved.titleFontFamily)?.displayName
            ?? resolved.titleFontStyle.displayName
        return titleName
    }

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: 9) {
            fontPickerRow(
                label: "Title Font",
                currentStyle: resolved.titleFontStyle,
                currentFamily: resolved.titleFontFamily,
                onSelectSystemStyle: { style in
                    onMutateSpec { spec in
                        spec.titleFontStyle = style
                        spec.titleFontFamily = nil
                    }
                },
                onSelectBundledFamily: { family in
                    onMutateSpec { spec in
                        spec.titleFontStyle = family.fallbackStyle
                        spec.titleFontFamily = family.rawValue
                    }
                }
            )

            fontPickerRow(
                label: "Body Font",
                currentStyle: resolved.bodyFontStyle,
                currentFamily: resolved.bodyFontFamily,
                onSelectSystemStyle: { style in
                    onMutateSpec { spec in
                        spec.bodyFontStyle = style
                        spec.bodyFontFamily = nil
                    }
                },
                onSelectBundledFamily: { family in
                    onMutateSpec { spec in
                        spec.bodyFontStyle = family.fallbackStyle
                        spec.bodyFontFamily = family.rawValue
                    }
                }
            )
        }
    }

    private func fontPickerRow(
        label: String,
        currentStyle: ThemeFontStyle,
        currentFamily: String?,
        onSelectSystemStyle: @escaping (ThemeFontStyle) -> Void,
        onSelectBundledFamily: @escaping (SurfaceFontFamily) -> Void
    ) -> some View {
        let activeBundled = SurfaceFontFamily.fromStoredName(currentFamily)
        let activeDisplay = activeBundled?.displayName ?? "System \(currentStyle.displayName)"

        return HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 72, alignment: .leading)

            Spacer()

            Menu {
                Section("System Styles") {
                    ForEach(ThemeFontStyle.allCases) { style in
                        Button {
                            onSelectSystemStyle(style)
                        } label: {
                            if activeBundled == nil && currentStyle == style {
                                Label("System \(style.displayName)", systemImage: "checkmark")
                            } else {
                                Text("System \(style.displayName)")
                            }
                        }
                    }
                }
                Divider()
                Section("Bundled Studio Fonts") {
                    ForEach(SurfaceFontFamily.allCases) { family in
                        Button {
                            onSelectBundledFamily(family)
                        } label: {
                            if activeBundled == family {
                                Label(family.displayName, systemImage: "checkmark")
                            } else {
                                Text(family.displayName)
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(activeDisplay)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.panelSurface))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.border, lineWidth: 0.8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }
}

/// Shared right-click "Appearance Theme" submenu for both Cards and Spatial Zones.
/// Keeps theme-binding menus DRY and avoids blowing up SwiftUI type-check times inside complex card/zone bodies.
struct ElementThemeContextSubmenu: View {
    let binding: ElementAppearanceConfig
    let activeThemeDisplayName: String
    let customThemes: [CustomTheme]
    let onSelectWorkspace: () -> Void
    let onSelectThemeId: (String) -> Void

    var body: some View {
        Menu {
            Button(action: onSelectWorkspace) {
                menuItemLabel(
                    title: "Workspace Theme (\(activeThemeDisplayName))",
                    isSelected: binding.source == .workspace
                )
            }

            if !customThemes.isEmpty {
                Divider()
                Section("My Themes") {
                    ForEach(customThemes) { custom in
                        Button {
                            onSelectThemeId(custom.id)
                        } label: {
                            menuItemLabel(
                                title: custom.name,
                                isSelected: binding.source == .theme && binding.themeId == custom.id
                            )
                        }
                    }
                }
            }

            Divider()
            themeGroupMenu("Lumen Themes", themes: ThemeCatalog.lumenThemes)
            themeGroupMenu("Studio Craft Themes", themes: ThemeCatalog.studioCraftThemes)
            themeGroupMenu("Classic Themes", themes: ThemeCatalog.classicThemes)
        } label: {
            Label("Appearance Theme", systemImage: "paintpalette")
        }
    }

    private func themeGroupMenu(_ title: String, themes: [AppTheme]) -> some View {
        Menu(title) {
            ForEach(themes) { appTheme in
                Button {
                    onSelectThemeId(appTheme.id)
                } label: {
                    menuItemLabel(
                        title: appTheme.name,
                        isSelected: binding.source == .theme && binding.themeId == appTheme.id
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func menuItemLabel(title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}
