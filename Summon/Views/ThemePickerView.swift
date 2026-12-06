import SwiftUI

/// Shared hover detail payload displayed cleanly in the live inspector bar when hovering any
/// Surface Effect chip or Theme tile in either the in-app popover or Settings gallery.
struct StyleHoverDetail: Equatable {
    let title: String
    let subtitleBadge: String?
    let symbolName: String
    let description: String
    let tags: [String]
    let accentColor: Color

    static func forTheme(
        _ theme: AppTheme,
        scheme: ColorScheme,
        customMaterialOverride: ThemeMaterialStyle? = nil
    ) -> StyleHoverDetail {
        let resolved = theme.resolve(for: scheme)
        let displayedMaterial = customMaterialOverride ?? theme.traits.materialStyle
        let badge = customMaterialOverride != nil
            ? "\(displayedMaterial.displayName) (Custom)"
            : displayedMaterial.displayName
        let tags: [String] = {
            guard let customMaterialOverride else { return theme.tags }
            var list = theme.tags
            if !list.isEmpty { list[0] = customMaterialOverride.displayName }
            return list
        }()
        return StyleHoverDetail(
            title: theme.name,
            subtitleBadge: badge,
            symbolName: displayedMaterial.symbolName,
            description: customMaterialOverride != nil
                ? "\(theme.tagline). Customized with \(displayedMaterial.displayName.lowercased()) — click \(theme.name) again to restore \(theme.traits.materialStyle.displayName.lowercased())."
                : theme.detailedDescription,
            tags: tags,
            accentColor: resolved.accent
        )
    }

    static func forMaterial(
        _ material: ThemeMaterialStyle,
        activeTheme: AppTheme,
        resolved: ResolvedTheme
    ) -> StyleHoverDetail {
        let isSignature = (material == activeTheme.traits.materialStyle)
        let badge = isSignature ? "\(activeTheme.name) Default" : "Custom Finish"
        return StyleHoverDetail(
            title: material.displayName,
            subtitleBadge: badge,
            symbolName: material.symbolName,
            description: material.detailedDescription,
            tags: material.tags,
            accentColor: resolved.accent
        )
    }
}

/// Reusable fixed-height live detail & tags inspector bar for hovering themes and surface effects.
struct StyleHoverInspectorBar: View {
    let detail: StyleHoverDetail
    let isHoveredPreview: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: detail.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(detail.accentColor)

                Text(detail.title)
                    .font(LumenFontRegistry.displayFont(size: 12.5, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                if let badge = detail.subtitleBadge {
                    SummonTagPill(text: badge, tintColor: detail.accentColor)
                }

                Spacer(minLength: 4)

                Text(isHoveredPreview ? "PREVIEW" : "ACTIVE")
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                    .tracking(0.5)
                    .foregroundStyle(theme.textTertiary)
            }

            Text(detail.description)
                .font(LumenFontRegistry.uiFont(size: 11.5))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                ForEach(detail.tags, id: \.self) { tag in
                    Text(tag)
                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary.opacity(0.84))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                .fill(theme.panelSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                .strokeBorder(theme.border, lineWidth: 1)
                        )
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                .strokeBorder(
                    isHoveredPreview ? detail.accentColor.opacity(0.50) : theme.border,
                    lineWidth: 1
                )
        )
    }
}

/// Preset-Sync Surface Effect selector showing all 8 physical finishes (Clean Flat + 4 Glass/Sheen + 3 Tactile)
/// in two balanced 4-item rows. Selecting a theme automatically highlights its signature finish; clicking any chip customizes it live.
struct SurfaceEffectPickerView: View {
    let activeMaterial: ThemeMaterialStyle
    let themeSignatureMaterial: ThemeMaterialStyle
    let compact: Bool
    let onSelect: (ThemeMaterialStyle) -> Void
    let onHoverChanged: (ThemeMaterialStyle?) -> Void

    @State private var hoveredMaterial: ThemeMaterialStyle?
    @Environment(\.resolvedTheme) private var theme

    private let primaryRow: [ThemeMaterialStyle] = [.cleanFlat, .clearGlass, .frostedGlass, .luminousGlass]
    private let secondaryRow: [ThemeMaterialStyle] = [.prismGlass, .tactilePaper, .industrialMatte, .crtPhosphor]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(primaryRow) { material in
                    materialChip(material)
                }
            }
            HStack(spacing: 6) {
                ForEach(secondaryRow) { material in
                    materialChip(material)
                }
            }
        }
    }

    @ViewBuilder
    private func materialChip(_ material: ThemeMaterialStyle) -> some View {
        let isSelected = (activeMaterial == material)
        let isHovered = (hoveredMaterial == material)
        let isSignature = (material == themeSignatureMaterial)
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)

        Button {
            onSelect(material)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: material.symbolName)
                    .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                Text(compact ? compactLabel(for: material) : material.displayName)
                    .font(LumenFontRegistry.uiFont(size: compact ? 10 : 11, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? theme.accentText : theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 5)
            .padding(.vertical, compact ? 5.5 : 6.5)
            .background(
                shape.fill(isSelected ? theme.accent : (isHovered ? theme.iconAccent.opacity(0.10) : theme.panelSurface))
            )
            .overlay(
                shape.strokeBorder(
                    isSelected
                        ? theme.accent
                        : (isHovered
                            ? theme.iconAccent.opacity(0.45)
                            : (isSignature ? theme.iconAccent.opacity(0.35) : theme.border)),
                    lineWidth: isSelected ? 1.2 : 1
                )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredMaterial = material
                onHoverChanged(material)
            } else if hoveredMaterial == material {
                hoveredMaterial = nil
                onHoverChanged(nil)
            }
        }
        .summonTooltip(
            material.displayName,
            subtitle: material.supportsPointerSheen
                ? "\(material.detailedDescription) · Includes subtle cursor-follow sheen."
                : material.detailedDescription
        )
        .accessibilityLabel("\(material.displayName). \(material.detailedDescription)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func compactLabel(for material: ThemeMaterialStyle) -> String {
        switch material {
        case .cleanFlat: return "Clean Flat"
        case .clearGlass: return "Clear Glass"
        case .frostedGlass: return "Frosted"
        case .luminousGlass: return "Smoked"
        case .prismGlass: return "Prism"
        case .tactilePaper: return "Paper"
        case .industrialMatte: return "Matte"
        case .crtPhosphor: return "CRT"
        }
    }
}

/// Rich visual preview tile for a theme showing its actual surface, header, miniature floating cards,
/// live/signature material badge, typography design, dual Light/Dark swatch, and hover details.
struct ThemePreviewCardView: View {
    let appTheme: AppTheme
    let previewScheme: ColorScheme
    let isSelected: Bool
    /// When the selected theme has a customized Surface Effect, displays that live active finish
    /// instead of a contradictory default badge.
    var activeMaterialOverride: ThemeMaterialStyle? = nil
    let compact: Bool
    let onSelect: () -> Void
    var onHoverChanged: ((Bool) -> Void)? = nil

    @State private var isHovering = false

    var body: some View {
        let resolved = appTheme.resolve(for: previewScheme)
        let altPalette = appTheme.palette(for: previewScheme == .dark ? .light : .dark)
        let cardRadius = min(11, max(6, appTheme.traits.panelCornerRadius * 0.65))
        let innerRadius = max(3, appTheme.traits.cardCornerRadius * 0.42)
        let displayedMaterial = (isSelected ? activeMaterialOverride : nil) ?? appTheme.traits.materialStyle
        let isCustomized = isSelected && activeMaterialOverride != nil

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: compact ? 5 : 8) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: cardRadius - 2, style: .continuous)
                        .fill(ColorPalette.color(fromHex: resolved.palette.backdropOpaqueHex))

                    HStack(spacing: 5) {
                        VStack(spacing: 4) {
                            miniCardTile(
                                bgHex: appTheme.cardPresets.first?.backgroundHex ?? resolved.palette.panelSurfaceHex,
                                fgHex: appTheme.cardPresets.first?.foregroundHex ?? resolved.palette.textPrimaryHex,
                                accent: resolved.accent,
                                radius: innerRadius
                            )
                            miniCardTile(
                                bgHex: appTheme.cardPresets.dropFirst().first?.backgroundHex ?? resolved.palette.subtleFillHex,
                                fgHex: appTheme.cardPresets.dropFirst().first?.foregroundHex ?? resolved.palette.textPrimaryHex,
                                accent: nil,
                                radius: innerRadius
                            )
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 3) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(resolved.accent)
                                    .frame(width: 14, height: 4)
                                Spacer()
                                Circle()
                                    .fill(resolved.textSecondary.opacity(0.6))
                                    .frame(width: 4, height: 4)
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 3)
                            .background(resolved.panelHeader)

                            VStack(alignment: .leading, spacing: 3) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(resolved.textPrimary.opacity(0.85))
                                    .frame(height: 3.5)
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(resolved.textSecondary.opacity(0.55))
                                    .frame(width: 24, height: 2.5)
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(resolved.textPrimary.opacity(0.65))
                                    .frame(width: 30, height: 3)
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 4)
                            Spacer(minLength: 0)
                        }
                        .frame(width: compact ? 42 : 52)
                        .background(resolved.panelSurface)
                        .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                .strokeBorder(resolved.border, lineWidth: 0.75)
                        )
                    }
                    .padding(6)
                }
                .frame(height: compact ? 52 : 66)
                .overlay(
                    RoundedRectangle(cornerRadius: cardRadius - 2, style: .continuous)
                        .strokeBorder(resolved.border, lineWidth: 0.8)
                )

                VStack(alignment: .leading, spacing: 3.5) {
                    HStack(spacing: 5) {
                        Text(appTheme.name)
                            .font(LumenFontRegistry.displayFont(size: compact ? 12 : 13, traits: appTheme.traits))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        HStack(spacing: 3) {
                            Circle()
                                .fill(resolved.iconAccent)
                                .frame(width: 7, height: 7)
                            Circle()
                                .fill(ColorPalette.color(fromHex: altPalette.panelSurfaceHex))
                                .frame(width: 7, height: 7)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5))
                        }

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(resolved.iconAccent)
                        }
                    }

                    // Always synced with what's actually active on the selected card (never contradicts Surface Effect!)
                    HStack(spacing: 4) {
                        Image(systemName: displayedMaterial.symbolName)
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(isCustomized ? "\(displayedMaterial.displayName) · Custom" : displayedMaterial.displayName)
                            .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(resolved.iconAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .fill(resolved.iconAccent.opacity(0.11))
                    )

                    if !compact {
                        Text(appTheme.tagline)
                            .font(LumenFontRegistry.uiFont(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(compact ? 8 : 10)
            .background(
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .fill(isSelected ? resolved.iconAccent.opacity(0.08) : (isHovering ? Color.primary.opacity(0.04) : Color.primary.opacity(0.015)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? resolved.iconAccent : (isHovering ? resolved.iconAccent.opacity(0.50) : Color.primary.opacity(0.12)),
                        lineWidth: isSelected ? 1.8 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
            onHoverChanged?(hovering)
        }
        .summonTooltip("\(appTheme.name) (\(displayedMaterial.displayName))", subtitle: appTheme.detailedDescription)
        .accessibilityLabel("\(appTheme.name) theme. \(appTheme.detailedDescription)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func miniCardTile(bgHex: String, fgHex: String, accent: Color?, radius: CGFloat) -> some View {
        let bg = ColorPalette.color(fromHex: bgHex)
        let fg = ColorPalette.color(fromHex: fgHex)

        VStack(alignment: .leading, spacing: 2.5) {
            HStack {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(fg.opacity(0.85))
                    .frame(width: 24, height: 3.5)
                Spacer()
                if let accent {
                    Circle()
                        .fill(accent)
                        .frame(width: 4.5, height: 4.5)
                }
            }
            RoundedRectangle(cornerRadius: 1.5)
                .fill(fg.opacity(0.4))
                .frame(height: 2.5)
        }
        .padding(4.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(bg, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(fg.opacity(0.15), lineWidth: 0.5)
        )
    }
}

/// Appearance mode picker (System / Light / Dark) with crisp iconography and live macOS system status.
struct AppearanceModePickerView: View {
    let selection: AppearancePreference
    let onSelect: (AppearancePreference) -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let outerRadius = LumenTokens.radiusControl
        let innerRadius = max(5, outerRadius - 2)
        HStack(spacing: 3) {
            ForEach(AppearancePreference.allCases, id: \.self) { pref in
                let active = (selection == pref)
                Button {
                    onSelect(pref)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: iconName(for: pref))
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(pref.displayName)
                            .font(LumenFontRegistry.uiFont(size: 12, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                            .fill(active ? theme.panelSurface : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                            .strokeBorder(active ? theme.border : Color.clear, lineWidth: 1)
                    )
                    .shadow(color: active ? Color.black.opacity(theme.isDark ? 0.24 : 0.06) : .clear, radius: 2, y: 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }

    private func iconName(for pref: AppearancePreference) -> String {
        switch pref {
        case .system: return "laptopcomputer"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }
}

/// Interactive floating Theme Studio popover invoked directly from the top-bar overlay HUD.
/// Uses the same progressive-disclosure Overview → Edit Theme / Change Theme architecture as Settings
/// so you can edit blur, tint, surface effects, glow, and colors live over your real canvas & desktop.
struct OverlayThemeQuickPopoverView: View {
    let store: CanvasStore
    var onOpenSettings: (() -> Void)? = nil
    @Environment(\.resolvedTheme) private var resolvedTheme

    var body: some View {
        ThemeStudioView(store: store, compact: true)
            .padding(14)
            .background(resolvedTheme.panelSurface)
    }
}
