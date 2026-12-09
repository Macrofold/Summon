import SwiftUI

// MARK: - Shared Inspector Primitives & Reusable Sections

/// Standardized rounded section container for inspector cards (Appearance, Used by, Layout & Contents).
struct InspectorSectionWell<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
    }
}

/// Reusable uppercase Lumen type badge shown next to the Inspector window title (`SNIPPET`, `ZONE`, etc.).
struct InspectorTypeBadgePill<Icon: View>: View {
    let label: String
    var tooltipTitle: String? = nil
    var tooltipSubtitle: String? = nil
    @ViewBuilder let icon: () -> Icon

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let pill = HStack(spacing: 4) {
            icon()
            Text(label.uppercased())
                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                .tracking(0.5)
        }
        .foregroundStyle(theme.iconAccent)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                .fill(theme.iconAccent.opacity(theme.isDark ? 0.16 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                .strokeBorder(theme.iconAccent.opacity(0.32), lineWidth: 1)
        )

        if let tooltipTitle {
            pill.summonTooltip(tooltipTitle, subtitle: tooltipSubtitle)
        } else {
            pill
        }
    }
}

/// Shared Title + Description form fields reused across `CardEditorView`, `ZoneEditorView`,
/// and any future canvas element inspector. Uses `.summonInputWell()` for consistent focus rings and theming.
struct ElementIdentityFieldsSection: View {
    let titleLabel: String
    let titlePlaceholder: String
    var titleTrailingHint: String? = nil
    let descriptionLabel: String
    let descriptionPlaceholder: String
    let scale: ReadingTextScale

    @Binding var titleInput: String
    @Binding var descriptionInput: String
    let onTitleChanged: (String) -> Void
    let onDescriptionChanged: (String) -> Void

    @Environment(\.resolvedTheme) private var theme
    @FocusState private var focusedField: Field?

    private enum Field {
        case title
        case description
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(titleLabel)
                        .font(AppTypography.caption(scale))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let titleTrailingHint, !titleTrailingHint.isEmpty {
                        Text(titleTrailingHint)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                TextField(titlePlaceholder, text: $titleInput)
                    .font(AppTypography.title(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)
                    .focused($focusedField, equals: .title)
                    .summonInputWell(isFocused: focusedField == .title)
                    .onChange(of: titleInput) { _, newValue in
                        onTitleChanged(newValue)
                    }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(descriptionLabel)
                    .font(AppTypography.caption(scale))
                    .foregroundStyle(.secondary)

                TextField(descriptionPlaceholder, text: $descriptionInput, axis: .vertical)
                    .font(AppTypography.body(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2...4)
                    .focused($focusedField, equals: .description)
                    .summonInputWell(isFocused: focusedField == .description)
                    .onChange(of: descriptionInput) { _, newValue in
                        onDescriptionChanged(newValue)
                    }
            }
        }
    }
}

/// Shared Light/Dark surface color customization section (`Color Presets`, active theme palette,
/// Background & Text swatches + native color pickers, and WCAG AA contrast warning).
/// Reused by both `CardEditorView` and `ZoneEditorView`.
struct ElementColorAppearanceSection: View {
    let appearance: SurfaceColorAppearance
    @Binding var editingColorMode: ColorScheme?
    let scale: ReadingTextScale
    let onApplyPreset: (CardColorPreset) -> Void
    let onSetLightBackground: (String) -> Void
    let onSetLightForeground: (String) -> Void
    let onSetDarkBackground: (String) -> Void
    let onSetDarkForeground: (String) -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let isEditingDark = (editingColorMode ?? (theme.isDark ? .dark : .light)) == .dark
        let lightColors = appearance.effectiveLightColors(for: theme)
        let darkColors = appearance.effectiveDarkColors(for: theme)
        let activeBgHex = isEditingDark ? darkColors.backgroundHex : lightColors.backgroundHex
        let activeFgHex = isEditingDark ? darkColors.foregroundHex : lightColors.foregroundHex
        let contrastRatio = ColorPalette.contrastRatio(
            foregroundHex: activeFgHex,
            backgroundHex: activeBgHex
        )

        VStack(alignment: .leading, spacing: 10) {
            // Curated named color presets (each preset pairs tuned Light + Dark colors) (§6.4)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Color Presets")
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
                    .frame(width: 146)
                    .summonTooltip(
                        "Customize Light & Dark colors",
                        subtitle: "Presets set both modes automatically; toggle here to fine-tune each mode"
                    )
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(ColorPalette.allPresetsWithDefault) { preset in
                        let isSelected = (appearance.colorPresetId == preset.id)
                            || (preset.id == ColorPalette.themeDefault.id && appearance.usesThemeDefaultSurface)
                        let chipBgHex: String = {
                            if preset.id == ColorPalette.themeDefault.id {
                                return isEditingDark ? theme.defaultDarkCardBackgroundHex : theme.defaultLightCardBackgroundHex
                            }
                            return preset.backgroundHex(isDark: isEditingDark)
                        }()
                        let chipFgHex: String = {
                            if preset.id == ColorPalette.themeDefault.id {
                                return isEditingDark ? theme.defaultDarkCardForegroundHex : theme.defaultLightCardForegroundHex
                            }
                            return preset.foregroundHex(isDark: isEditingDark)
                        }()
                        let chipBg = ColorPalette.color(fromHex: chipBgHex)
                        let chipFg = ColorPalette.color(fromHex: chipFgHex)

                        Button {
                            onApplyPreset(preset)
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(chipFg)
                                    .frame(width: 8, height: 8)
                                Text(preset.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(chipFg)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(chipBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? theme.accent : Color.primary.opacity(0.14),
                                        lineWidth: isSelected ? 2 : 0.8
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(preset.name) color preset")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }

                // Active Theme's curated 4-card palette for optional harmony
                if theme.theme.id != ThemeCatalog.defaultThemeId {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(theme.theme.name) Palette")
                            .font(AppTypography.caption(scale))
                            .foregroundStyle(theme.textSecondary)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                            ForEach(theme.theme.cardPresets) { preset in
                                let isSelected = !appearance.usesThemeDefaultSurface
                                    && ColorPalette.normalizeHex(appearance.backgroundColorHex) == ColorPalette.normalizeHex(preset.backgroundHex)
                                    && ColorPalette.normalizeHex(appearance.foregroundColorHex) == ColorPalette.normalizeHex(preset.foregroundHex)
                                let chipBg = preset.backgroundColor(isDark: isEditingDark)
                                let chipFg = preset.foregroundColor(isDark: isEditingDark)

                                Button {
                                    onApplyPreset(preset)
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(chipFg)
                                            .frame(width: 9, height: 9)
                                        Text(preset.name)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(chipFg)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(chipBg)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? theme.accent : Color.primary.opacity(0.14),
                                                lineWidth: isSelected ? 2 : 0.8
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(theme.theme.name) \(preset.name) color preset")
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }

            // Independent Background & Foreground swatches + native custom-color pickers for Light & Dark modes (§6.4)
            VStack(alignment: .leading, spacing: 8) {
                ColorSwatchRowView(
                    label: "Background",
                    swatches: isEditingDark ? ColorPalette.darkBackgroundSwatches : ColorPalette.backgroundSwatches,
                    selectedHex: activeBgHex,
                    onSelectHex: { hex in
                        if isEditingDark {
                            onSetDarkBackground(hex)
                        } else {
                            onSetLightBackground(hex)
                        }
                    }
                )

                ColorSwatchRowView(
                    label: "Text",
                    swatches: ColorPalette.foregroundSwatches,
                    selectedHex: activeFgHex,
                    onSelectHex: { hex in
                        if isEditingDark {
                            onSetDarkForeground(hex)
                        } else {
                            onSetLightForeground(hex)
                        }
                    }
                )

                // Subtle contrast indication without silently overriding (§6.4)
                if contrastRatio < 4.5 {
                    Label(
                        String(format: "Low contrast in %@ mode (%.1f:1) — text may be harder to read", isEditingDark ? "Dark" : "Light", contrastRatio),
                        systemImage: "circle.lefthalf.filled"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                }
            }
        }
    }
}
