import SwiftUI

/// Coordinate-space name shared by `ThemeStudioView` so hovered chips, summary pills, and theme cards
/// anchor an instant floating UI popover via `InstantHoverPopoverOverlay`.
let themeStudioCoordinateSpaceName = "themeStudioSpace"

/// Identifies which style control is currently hovered so `ThemeStudioView` resolves live
/// active/default badges and theme colors even while clicking options under the pointer.
enum HoveredStyleTarget: Equatable, Hashable, Sendable {
    case backdropBlur(BackdropBlurStyle)
    case surfaceMaterial(ThemeMaterialStyle)
    case builtInTheme(String)
    case customTheme(String)
}

typealias AnchoredStyleHover = AnchoredHoverPopover<HoveredStyleTarget>
typealias StyleHoverDetail = HoverPopoverContent

extension HoverPopoverContent {
    static func forTheme(
        _ theme: AppTheme,
        scheme: ColorScheme,
        isSelected: Bool = false,
        customMaterialOverride: ThemeMaterialStyle? = nil
    ) -> HoverPopoverContent {
        let resolved = theme.resolve(for: scheme)
        let displayedMaterial = customMaterialOverride ?? theme.traits.materialStyle
        let badge = customMaterialOverride != nil
            ? "\(displayedMaterial.displayName) · Custom"
            : displayedMaterial.displayName
        let tags: [String] = {
            guard let customMaterialOverride else { return theme.tags }
            var list = theme.tags
            if !list.isEmpty { list[0] = customMaterialOverride.displayName }
            return list
        }()
        return HoverPopoverContent(
            title: theme.name,
            subtitleBadge: badge,
            symbolName: displayedMaterial.symbolName,
            description: customMaterialOverride != nil
                ? "\(theme.tagline). Customized with \(displayedMaterial.displayName.lowercased()) — click \(theme.name) again to restore \(theme.traits.materialStyle.displayName.lowercased())."
                : theme.detailedDescription,
            tags: tags,
            accentColor: resolved.accent,
            isCurrentlyActive: isSelected
        )
    }

    static func forMaterial(
        _ material: ThemeMaterialStyle,
        activeTheme: AppTheme,
        resolved: ResolvedTheme,
        isSelected: Bool = false
    ) -> HoverPopoverContent {
        let isSignature = (material == activeTheme.traits.materialStyle)
        let badge = isSignature ? "\(activeTheme.name) Default" : "Surface Finish"
        return HoverPopoverContent(
            title: material.displayName,
            subtitleBadge: badge,
            symbolName: material.symbolName,
            description: material.detailedDescription,
            tags: material.tags,
            accentColor: resolved.accent,
            isCurrentlyActive: isSelected
        )
    }

    static func forBackdropBlur(
        _ style: BackdropBlurStyle,
        resolved: ResolvedTheme,
        isSelected: Bool = false
    ) -> HoverPopoverContent {
        HoverPopoverContent(
            title: style.displayName,
            subtitleBadge: "Backdrop Blur",
            symbolName: style.symbolName,
            description: style.detailedDescription,
            tags: style.tags,
            accentColor: resolved.accent,
            isCurrentlyActive: isSelected
        )
    }
}

/// Preset-Sync Surface Effect selector showing the 7 physical finishes in two balanced rows.
/// Selecting a theme automatically highlights its signature finish here; clicking any chip customizes it live.
struct SurfaceEffectPickerView: View {
    let activeMaterial: ThemeMaterialStyle
    let themeSignatureMaterial: ThemeMaterialStyle
    let compact: Bool
    var activeHover: Binding<AnchoredStyleHover?>? = nil
    var viewportTopInset: CGFloat = 44
    var containerHeight: CGFloat = 0
    let onSelect: (ThemeMaterialStyle) -> Void
    var onHoverChanged: ((ThemeMaterialStyle?) -> Void)? = nil

    @State private var hoveredMaterial: ThemeMaterialStyle?
    @Environment(\.resolvedTheme) private var theme

    private let glassRow: [ThemeMaterialStyle] = [.clearGlass, .frostedGlass, .luminousGlass, .prismGlass]
    private let tactileRow: [ThemeMaterialStyle] = [.tactilePaper, .industrialMatte, .crtPhosphor]

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(glassRow) { material in
                    materialChip(material)
                }
            }
            HStack(spacing: 6) {
                ForEach(tactileRow) { material in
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

        let button = Button {
            onSelect(material)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: material.symbolName)
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                Text(compact ? compactLabel(for: material) : material.displayName)
                    .font(.system(size: compact ? 10.5 : 11.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? theme.accentText : theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.vertical, compact ? 5.5 : 6.5)
            .background(
                RoundedRectangle(cornerRadius: max(6, theme.traits.controlCornerRadius - 1), style: .continuous)
                    .fill(isSelected ? theme.accent : (isHovered ? theme.accent.opacity(0.12) : theme.subtleFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: max(6, theme.traits.controlCornerRadius - 1), style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? theme.accent
                            : (isHovered
                                ? theme.accent.opacity(0.45)
                                : (isSignature ? theme.accent.opacity(0.32) : theme.border.opacity(0.75))),
                        lineWidth: isSelected ? 1.2 : 0.8
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredMaterial = material
                onHoverChanged?(material)
            } else if hoveredMaterial == material {
                hoveredMaterial = nil
                onHoverChanged?(nil)
            }
        }
        .accessibilityLabel("\(material.displayName). \(material.detailedDescription)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        if let activeHover {
            button.instantHoverPopoverTarget(
                .surfaceMaterial(material),
                in: themeStudioCoordinateSpaceName,
                activeHover: activeHover,
                viewportTopInset: viewportTopInset,
                containerHeight: containerHeight
            )
        } else {
            button
        }
    }

    private func compactLabel(for material: ThemeMaterialStyle) -> String {
        switch material {
        case .clearGlass: return "Clear Glass"
        case .frostedGlass: return "Frosted"
        case .luminousGlass: return "Smoked"
        case .prismGlass: return "Prism"
        case .tactilePaper: return "Tactile Paper"
        case .industrialMatte: return "Machined Matte"
        case .crtPhosphor: return "CRT Phosphor"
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

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(appTheme.name)
                            .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold, design: appTheme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        HStack(spacing: 3) {
                            Circle()
                                .fill(resolved.accent)
                                .frame(width: 7, height: 7)
                            Circle()
                                .fill(ColorPalette.color(fromHex: altPalette.panelSurfaceHex))
                                .frame(width: 7, height: 7)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5))
                        }

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(resolved.accent)
                        }
                    }

                    // Always synced with what's actually active on the selected card (never contradicts Surface Effect!)
                    HStack(spacing: 4) {
                        Image(systemName: displayedMaterial.symbolName)
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(isCustomized ? "\(displayedMaterial.displayName) · Custom" : displayedMaterial.displayName)
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(resolved.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(resolved.accent.opacity(0.12)))

                    if !compact {
                        Text(appTheme.tagline)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(compact ? 7 : 9)
            .background(
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .fill(isSelected ? resolved.accent.opacity(0.11) : (isHovering ? Color.primary.opacity(0.06) : Color.primary.opacity(0.025)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? resolved.accent : (isHovering ? resolved.accent.opacity(0.50) : Color.primary.opacity(0.10)),
                        lineWidth: isSelected ? 2 : (isHovering ? 1.2 : 0.9)
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
            onHoverChanged?(hovering)
        }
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
        HStack(spacing: 4) {
            ForEach(AppearancePreference.allCases, id: \.self) { pref in
                let active = (selection == pref)
                Button {
                    onSelect(pref)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: iconName(for: pref))
                            .font(.system(size: 11, weight: .semibold))
                        Text(pref.displayName)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? theme.accentText : theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: max(5, theme.traits.controlCornerRadius - 1), style: .continuous)
                            .fill(active ? theme.accent : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.traits.controlCornerRadius, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 0.8)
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
