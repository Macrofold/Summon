import SwiftUI

/// Coordinate-space name shared by `ThemeStudioView` so hovered chips and theme cards anchor
/// an instant floating UI popover without AppKit `NSPopover` focus-stealing or 1-second OS tooltip lag.
let themeStudioCoordinateSpaceName = "themeStudioSpace"

/// Identifies which style control is currently hovered so `ThemeStudioView` resolves live
/// active/default badges and theme colors even while clicking options under the pointer.
enum HoveredStyleTarget: Equatable, Hashable, Sendable {
    case backdropBlur(BackdropBlurStyle)
    case surfaceMaterial(ThemeMaterialStyle)
    case builtInTheme(String)
    case customTheme(String)
}

/// Live hover anchor pairing a `HoveredStyleTarget` with its measured frame in `themeStudioSpace`.
struct AnchoredStyleHover: Equatable {
    var target: HoveredStyleTarget
    var anchorFrame: CGRect
}

/// Shared hover detail payload displayed in the instant floating UI hover popover when hovering any
/// Backdrop Blur preset, Surface Effect chip, or Theme tile in either the HUD popover or Settings.
struct StyleHoverDetail: Equatable {
    let title: String
    let subtitleBadge: String?
    let symbolName: String
    let description: String
    let tags: [String]
    let accentColor: Color
    let isCurrentlyActive: Bool

    static func forTheme(
        _ theme: AppTheme,
        scheme: ColorScheme,
        isSelected: Bool = false,
        customMaterialOverride: ThemeMaterialStyle? = nil
    ) -> StyleHoverDetail {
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
        return StyleHoverDetail(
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
    ) -> StyleHoverDetail {
        let isSignature = (material == activeTheme.traits.materialStyle)
        let badge = isSignature ? "\(activeTheme.name) Default" : "Surface Finish"
        return StyleHoverDetail(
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
    ) -> StyleHoverDetail {
        StyleHoverDetail(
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

/// Directional pointer triangle connecting `StyleHoverPopoverCard` to the hovered control.
private struct HoverPopoverCaret: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointingUp {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// Instant, UI-designed floating hover card showing an option's icon badge, status pill, vivid description,
/// and characteristic pill tags—positioned automatically above or below the hovered item without clipping
/// or intercepting mouse clicks (`allowsHitTesting(false)`).
struct StyleHoverPopoverOverlay: View {
    let detail: StyleHoverDetail
    let anchorFrame: CGRect
    let containerSize: CGSize
    let compact: Bool

    @State private var measuredCardHeight: CGFloat = 108
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let horizontalMargin: CGFloat = 8
        let maxWidth: CGFloat = compact ? 290 : 322
        let cardWidth = min(maxWidth, max(210, containerSize.width - horizontalMargin * 2))
        let caretWidth: CGFloat = 13
        let caretHeight: CGFloat = 6.5
        let gap: CGFloat = 6

        // Prefer floating above the hovered chip; flip cleanly below when near the top of the panel/popover.
        let spaceAbove = anchorFrame.minY
        let spaceBelow = containerSize.height - anchorFrame.maxY
        let placeAbove = spaceAbove >= (measuredCardHeight + caretHeight + gap + 8) || spaceAbove > spaceBelow

        let halfW = cardWidth * 0.5
        let minCenterX = halfW + horizontalMargin
        let maxCenterX = max(minCenterX, containerSize.width - halfW - horizontalMargin)
        let clampedCenterX = min(max(minCenterX, anchorFrame.midX), maxCenterX)
        let caretOffsetX = max(-halfW + 20, min(halfW - 20, anchorFrame.midX - clampedCenterX))

        let totalHeight = measuredCardHeight + caretHeight
        let rawCenterY = placeAbove
            ? (anchorFrame.minY - gap - totalHeight * 0.5)
            : (anchorFrame.maxY + gap + totalHeight * 0.5)
        let clampedCenterY = min(
            max(totalHeight * 0.5 + 4, rawCenterY),
            max(totalHeight * 0.5 + 4, containerSize.height - totalHeight * 0.5 - 4)
        )

        VStack(spacing: 0) {
            if !placeAbove {
                HoverPopoverCaret(pointingUp: true)
                    .fill(theme.panelSurface)
                    .frame(width: caretWidth, height: caretHeight)
                    .overlay(
                        HoverPopoverCaret(pointingUp: true)
                            .stroke(detail.accentColor.opacity(theme.isDark ? 0.48 : 0.36), lineWidth: 1)
                    )
                    .offset(x: caretOffsetX, y: 1)
                    .zIndex(2)
            }

            popoverBody(width: cardWidth)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear {
                                if abs(measuredCardHeight - geo.size.height) > 0.5 {
                                    measuredCardHeight = geo.size.height
                                }
                            }
                            .onChange(of: geo.size.height) { _, newHeight in
                                if abs(measuredCardHeight - newHeight) > 0.5 {
                                    measuredCardHeight = newHeight
                                }
                            }
                    }
                )
                .zIndex(1)

            if placeAbove {
                HoverPopoverCaret(pointingUp: false)
                    .fill(theme.panelSurface)
                    .frame(width: caretWidth, height: caretHeight)
                    .overlay(
                        HoverPopoverCaret(pointingUp: false)
                            .stroke(detail.accentColor.opacity(theme.isDark ? 0.48 : 0.36), lineWidth: 1)
                    )
                    .offset(x: caretOffsetX, y: -1)
                    .zIndex(2)
            }
        }
        .shadow(color: Color.black.opacity(theme.isDark ? 0.42 : 0.14), radius: 2.5, x: 0, y: 1)
        .shadow(color: Color.black.opacity(theme.isDark ? 0.52 : 0.20), radius: 18, x: 0, y: 8)
        .position(x: clampedCenterX, y: clampedCenterY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func popoverBody(width: CGFloat) -> some View {
        let radius = max(11, min(15, theme.traits.controlCornerRadius + 3))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return VStack(alignment: .leading, spacing: 8) {
            // Top header: Tinted icon squircle + Title + Subtitle capsule + Active pill
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(detail.accentColor.opacity(theme.isDark ? 0.20 : 0.13))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(detail.accentColor.opacity(0.32), lineWidth: 0.75)
                    Image(systemName: detail.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(detail.accentColor)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(detail.title)
                            .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        if detail.isCurrentlyActive {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Active")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(detail.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(detail.accentColor.opacity(theme.isDark ? 0.18 : 0.12)))
                        }
                    }

                    if let badge = detail.subtitleBadge {
                        Text(badge)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(detail.accentColor.opacity(0.92))
                            .lineLimit(1)
                    }
                }
            }

            // Rich multi-line description
            Text(detail.description)
                .font(.system(size: 11.2, weight: .regular))
                .foregroundStyle(theme.textSecondary)
                .lineSpacing(1.6)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            // Characteristic pill tags
            HStack(spacing: 5) {
                ForEach(detail.tags, id: \.self) { tag in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(detail.accentColor.opacity(0.80))
                            .frame(width: 4, height: 4)
                        Text(tag)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(theme.textPrimary.opacity(0.90))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(theme.subtleFill))
                    .overlay(
                        Capsule().strokeBorder(theme.border.opacity(0.85), lineWidth: 0.65)
                    )
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: width, alignment: .topLeading)
        .background(
            ZStack {
                theme.panelSurface.opacity(theme.isDark ? 0.98 : 0.99)
                LinearGradient(
                    colors: [
                        detail.accentColor.opacity(theme.isDark ? 0.13 : 0.08),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipShape(shape)
        )
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        detail.accentColor.opacity(theme.isDark ? 0.56 : 0.42),
                        theme.border.opacity(0.95)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.05
            )
        )
    }
}

/// Attaches zero-delay hover tracking in `themeStudioSpace` to any style chip or theme card.
private struct StyleHoverAnchorModifier: ViewModifier {
    let target: HoveredStyleTarget
    @Binding var activeHover: AnchoredStyleHover?
    let containerHeight: CGFloat

    @State private var measuredFrame: CGRect = .zero
    @State private var isPointerInside: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    let frame = geo.frame(in: .named(themeStudioCoordinateSpaceName))
                    Color.clear
                        .onAppear {
                            measuredFrame = frame
                        }
                        .onChange(of: frame) { _, updated in
                            measuredFrame = updated
                            guard isPointerInside, activeHover?.target == target else { return }
                            // Dismiss cleanly if scrolled out of the visible viewport; otherwise follow smoothly
                            if containerHeight > 0 && (updated.maxY < 42 || updated.minY > containerHeight - 8) {
                                activeHover = nil
                            } else {
                                activeHover = AnchoredStyleHover(target: target, anchorFrame: updated)
                            }
                        }
                }
            )
            .onHover { hovering in
                isPointerInside = hovering
                if hovering {
                    guard measuredFrame.width > 0 else { return }
                    activeHover = AnchoredStyleHover(target: target, anchorFrame: measuredFrame)
                } else if activeHover?.target == target {
                    activeHover = nil
                }
            }
    }
}

extension View {
    func styleHoverPopoverTarget(
        _ target: HoveredStyleTarget,
        activeHover: Binding<AnchoredStyleHover?>,
        containerHeight: CGFloat = 0
    ) -> some View {
        modifier(StyleHoverAnchorModifier(target: target, activeHover: activeHover, containerHeight: containerHeight))
    }
}

/// Preset-Sync Surface Effect selector showing the 7 physical finishes in two balanced rows.
/// Selecting a theme automatically highlights its signature finish here; clicking any chip customizes it live.
struct SurfaceEffectPickerView: View {
    let activeMaterial: ThemeMaterialStyle
    let themeSignatureMaterial: ThemeMaterialStyle
    let compact: Bool
    var activeHover: Binding<AnchoredStyleHover?>? = nil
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
            button.styleHoverPopoverTarget(
                .surfaceMaterial(material),
                activeHover: activeHover,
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
