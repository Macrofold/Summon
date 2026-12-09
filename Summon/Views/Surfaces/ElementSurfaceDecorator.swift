import SwiftUI
import AppKit

// MARK: - Unified Per-Element Optical Blur, Frame Styling & Border Engine

extension BackdropBlurOpticalSpec {
    /// Smooth per-element optical blur curve (used on Spatial Zones and individually frosted Cards).
    /// Curves smoothly from `~1 px` at `2%` (so default Spatial Zones at `12%` sit right at `~3.2 px`
    /// subtle mostly-transparent glass) up to full optical blur radius at `100%`.
    static func resolveForElement(style: BackdropBlurStyle, intensity: Double, isDark: Bool) -> BackdropBlurOpticalSpec {
        let t = max(0.0, min(1.0, intensity))
        guard style != .none, t >= 0.01 else {
            return BackdropBlurOpticalSpec(
                blurRadius: 0,
                saturation: 1.0,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: 0
            )
        }
        let full = BackdropBlurOpticalSpec.resolve(style: style, intensity: t, isDark: isDark)
        // Smooth ease-in blend from 0..0.25 so low blur-bar values (5%–20%) stay genuinely light & transparent
        let lowRamp = min(1.0, t / 0.25)
        let scaledRadius = full.blurRadius * CGFloat(0.28 + 0.72 * lowRamp)
        return BackdropBlurOpticalSpec(
            blurRadius: scaledRadius,
            saturation: 1.0 + (full.saturation - 1.0) * CGFloat(lowRamp),
            mistHazeOpacity: full.mistHazeOpacity * lowRamp,
            vibrancySheenOpacity: full.vibrancySheenOpacity * lowRamp,
            etchedGrainOpacity: full.etchedGrainOpacity * lowRamp,
            etchedMatteLiftOpacity: full.etchedMatteLiftOpacity * lowRamp,
            cinemaVignetteOpacity: full.cinemaVignetteOpacity * lowRamp
        )
    }
}

/// Shared per-element behind-window optical frost/blur layer used by BOTH Spatial Zones and Cards
/// whose resolved `blurStyle != .none && blurIntensity >= 0.01`.
/// Mounts ZERO AppKit/GPU views when blur is disabled (`blurStyle == .none` or `blurIntensity < 0.01`),
/// and honors single-pass compositing (`hasActiveWindowBackdropBlur`) + `accessibilityReduceTransparency`.
struct ElementOpticalBlurLayer: View {
    let style: BackdropBlurStyle
    let intensity: Double
    let isDark: Bool
    let cornerRadius: CGFloat
    var enableLiveBackdrop: Bool = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    var body: some View {
        let clamped = max(0.0, min(1.0, intensity))
        if style == .none || clamped < 0.01 || reduceTransparency {
            EmptyView()
        } else {
            let spec = BackdropBlurOpticalSpec.resolveForElement(style: style, intensity: clamped, isDark: isDark)
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ZStack {
                if enableLiveBackdrop && !hasActiveWindowBackdropBlur {
                    #if DIRECT_DISTRIBUTION
                    OpticalBackdropBlurRepresentable(spec: spec, cornerRadius: cornerRadius)
                    #else
                    VisualEffectView(
                        material: appStoreElementMaterial(for: style, isDark: isDark),
                        blendingMode: .behindWindow,
                        state: .active,
                        maskAlpha: min(1.0, 0.12 + 0.88 * clamped),
                        cornerRadius: cornerRadius
                    )
                    #endif
                }

                if spec.mistHazeOpacity > 0 {
                    (isDark ? Color(white: 0.78) : Color.white)
                        .opacity(spec.mistHazeOpacity)
                }

                if spec.vibrancySheenOpacity > 0 {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(spec.vibrancySheenOpacity),
                            Color.clear,
                            (isDark ? Color.cyan : Color.indigo).opacity(spec.vibrancySheenOpacity * 0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .blendMode(.plusLighter)
                }

                if spec.etchedMatteLiftOpacity > 0 {
                    (isDark ? Color(white: 0.85) : Color.white)
                        .opacity(spec.etchedMatteLiftOpacity)
                }

                if spec.etchedGrainOpacity > 0 {
                    Color.primary.opacity(spec.etchedGrainOpacity * 0.25)
                }

                if spec.cinemaVignetteOpacity > 0 {
                    RadialGradient(
                        colors: [
                            Color.clear,
                            Color.black.opacity(spec.cinemaVignetteOpacity * 0.40),
                            Color.black.opacity(spec.cinemaVignetteOpacity * 0.85)
                        ],
                        center: .center,
                        startRadius: 40,
                        endRadius: 320
                    )
                }
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        }
    }

    #if !DIRECT_DISTRIBUTION
    private func appStoreElementMaterial(for style: BackdropBlurStyle, isDark: Bool) -> NSVisualEffectView.Material {
        switch style {
        case .none: return .hudWindow
        case .softMist: return .underWindowBackground
        case .clearFrost: return .fullScreenUI
        case .appleVibrancy: return .popover
        case .etchedGlass: return isDark ? .sidebar : .headerView
        case .cinemaBokeh: return .hudWindow
        }
    }
    #endif
}

/// Renders all 13 `CardFrameStyle` treatments and 5 `SurfaceBorderStyle` modes purely in SwiftUI
/// without affecting layout geometry or hit-testing. Shared by Cards, Pinned Cards, Spatial Zones,
/// and live Inspector / Theme Studio previews.
struct ElementFrameOverlay: View {
    let appearance: ResolvedElementAppearance
    let cornerRadius: CGFloat
    let increasedContrast: Bool
    var isFocusedZone: Bool = false
    var isJustCopied: Bool = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let strokeColor: Color = increasedContrast ? appearance.foregroundColor.opacity(0.65) : appearance.borderColor
        let baseWidth: CGFloat = increasedContrast ? max(1.5, appearance.borderWidth) : appearance.borderWidth

        ZStack {
            if isJustCopied {
                shape.strokeBorder(appearance.accentColor.opacity(0.92), lineWidth: 1.85)
            } else if isFocusedZone {
                shape
                    .stroke(
                        appearance.accentColor.opacity(0.90),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4])
                    )
                    .padding(0.75)
            } else {
                // 1. Primary border stroke according to `borderStyle`
                primaryBorderStroke(shape: shape, strokeColor: strokeColor, lineWidth: baseWidth)

                // 2. Signature frame ornament according to `frameStyle`
                frameStyleAccent(shape: shape, strokeColor: strokeColor, lineWidth: baseWidth)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func primaryBorderStroke(shape: RoundedRectangle, strokeColor: Color, lineWidth: CGFloat) -> some View {
        if appearance.borderStyle != .none && lineWidth > 0.05 {
            switch appearance.borderStyle {
            case .solid:
                if appearance.frameStyle == .spectralRim {
                    shape.strokeBorder(
                        AngularGradient(
                            colors: appearance.isDark
                                ? [ColorPalette.color(fromHex: "#886F97"), ColorPalette.color(fromHex: "#617E9F"), ColorPalette.color(fromHex: "#658B7B"), ColorPalette.color(fromHex: "#92816F"), ColorPalette.color(fromHex: "#8B7185"), ColorPalette.color(fromHex: "#886F97")]
                                : [ColorPalette.color(fromHex: "#C3A0D4"), ColorPalette.color(fromHex: "#95B9DB"), ColorPalette.color(fromHex: "#B0D8C4"), ColorPalette.color(fromHex: "#D9C6A6"), ColorPalette.color(fromHex: "#CEB1CA"), ColorPalette.color(fromHex: "#C3A0D4")],
                            center: .center
                        ),
                        lineWidth: max(1.5, lineWidth)
                    )
                } else {
                    shape.strokeBorder(strokeColor, lineWidth: lineWidth)
                }

            case .dashed:
                shape
                    .stroke(
                        strokeColor,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [5, 4])
                    )
                    .padding(lineWidth * 0.5)

            case .double:
                shape.strokeBorder(strokeColor, lineWidth: max(1.0, lineWidth))
                shape
                    .inset(by: max(2.5, lineWidth + 1.5))
                    .strokeBorder(strokeColor.opacity(0.68), lineWidth: 0.75)

            case .accentRail:
                shape.strokeBorder(strokeColor.opacity(0.75), lineWidth: lineWidth)
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(appearance.accentColor)
                        .frame(width: 3.0)
                        .padding(.vertical, max(4, cornerRadius * 0.45))
                        .padding(.leading, 2.5)
                    Spacer(minLength: 0)
                }

            case .none:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func frameStyleAccent(shape: RoundedRectangle, strokeColor: Color, lineWidth: CGFloat) -> some View {
        let isCardDark = appearance.isBackgroundDark
        switch appearance.frameStyle {
        case .standard:
            materialRimFallback(shape: shape, isCardDark: isCardDark)

        case .spectralRim:
            // Inner soft iridescent specular highlight when borderStyle != .solid already drew outer edge
            if appearance.borderStyle != .solid {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [appearance.accentColor.opacity(0.75), ColorPalette.color(fromHex: "#95B9DB").opacity(0.60)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.3, lineWidth)
                )
            }

        case .cutMetal:
            // Machined top bright cut edge + deeper bottom lip (Silverline)
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color.white.opacity(isCardDark ? 0.28 : 0.90))
                    .frame(height: 1.5)
                Spacer(minLength: 0)
                Rectangle()
                    .fill(Color.black.opacity(isCardDark ? 0.55 : 0.24))
                    .frame(height: 2.5)
            }
            .clipShape(shape)

        case .boundLeaf:
            // Editorial left binding rule + subtle bottom fore-edge leaf line (Fieldnotes)
            ZStack {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(appearance.accentColor.opacity(0.85))
                        .frame(width: 2.0)
                        .padding(.vertical, 6)
                        .padding(.leading, 3.5)
                    Spacer(minLength: 0)
                }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(strokeColor.opacity(0.55))
                        .frame(height: 1.0)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 2.5)
                }
            }
            .clipShape(shape)

        case .ticketMark:
            // Top-right registration mark tab (Workshop)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(appearance.accentColor.opacity(0.85))
                        .frame(width: 18, height: 3.5)
                        .padding(.trailing, 10)
                }
                Spacer(minLength: 0)
            }
            .clipShape(shape)

        case .draftingSheet:
            // Top-right corner drafting fold mark + bottom-right scale ticks (Diazo)
            ZStack {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 0))
                            p.addLine(to: CGPoint(x: 9, y: 0))
                            p.addLine(to: CGPoint(x: 9, y: 9))
                            p.closeSubpath()
                        }
                        .fill(strokeColor.opacity(0.45))
                        .frame(width: 9, height: 9)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 2.5) {
                        Spacer(minLength: 0)
                        ForEach(0..<6, id: \.self) { _ in
                            Rectangle()
                                .fill(strokeColor.opacity(0.65))
                                .frame(width: 1, height: 3.5)
                        }
                    }
                    .padding(.trailing, 6)
                    .padding(.bottom, 2)
                }
            }
            .clipShape(shape)

        case .photoMount:
            // Diagonal archival corner photo brackets at top-left & bottom-right (Darkroom / Herbarium)
            ZStack {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 0))
                            p.addLine(to: CGPoint(x: 11, y: 0))
                            p.addLine(to: CGPoint(x: 0, y: 11))
                            p.closeSubpath()
                        }
                        .fill(strokeColor.opacity(0.75))
                        .frame(width: 11, height: 11)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Path { p in
                            p.move(to: CGPoint(x: 11, y: 11))
                            p.addLine(to: CGPoint(x: 0, y: 11))
                            p.addLine(to: CGPoint(x: 11, y: 0))
                            p.closeSubpath()
                        }
                        .fill(strokeColor.opacity(0.75))
                        .frame(width: 11, height: 11)
                    }
                }
            }
            .clipShape(shape)

        case .keycapBevel:
            // Sculpted top sheen + tactile bottom polymer skirt (Keycap / Kiln)
            ZStack {
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.white.opacity(isCardDark ? 0.16 : 0.72), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 5)
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(strokeColor.opacity(isCardDark ? 0.65 : 0.45))
                        .frame(height: 3.0)
                }
            }
            .clipShape(shape)

        case .decoDouble:
            // Architectural stepped inset brass rule (Deco)
            if appearance.borderStyle != .double {
                shape
                    .inset(by: 3.0)
                    .strokeBorder(strokeColor.opacity(0.72), lineWidth: 0.8)
            }

        case .steppedShell:
            // Chunky bottom cartridge lip + inner step bezel (Pocket Arcade)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Rectangle()
                    .fill(strokeColor.opacity(0.85))
                    .frame(height: 3.5)
            }
            .clipShape(shape)

        case .recessedBay:
            // Top inner shadow + subtle bottom highlight simulating a recessed hardware bay (Patchbay / Phosphor)
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(isCardDark ? 0.42 : 0.18), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 4.5)
                Spacer(minLength: 0)
                Rectangle()
                    .fill(Color.white.opacity(isCardDark ? 0.14 : 0.65))
                    .frame(height: 1.0)
            }
            .clipShape(shape)

        case .inkedHalftone:
            // Bold comic ink outer rule (offset shadow handled by shadow style)
            if appearance.borderStyle == .solid && lineWidth < 1.8 {
                shape.strokeBorder(strokeColor, lineWidth: 2.0)
            }

        case .seaGlass:
            // Soft tumbled-glass inner luminance along top-left & subtle depth bottom-right (Tidepool)
            shape
                .inset(by: 1.0)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isCardDark ? 0.34 : 0.82),
                            Color.clear,
                            strokeColor.opacity(isCardDark ? 0.32 : 0.28)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2.0
                )
        }
    }

    @ViewBuilder
    private func materialRimFallback(shape: RoundedRectangle, isCardDark: Bool) -> some View {
        switch appearance.materialStyle {
        case .clearGlass:
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(isCardDark ? 0.45 : 0.90), Color.white.opacity(0.12), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.15
            )
        case .frostedGlass, .luminousGlass:
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(isCardDark ? 0.28 : 0.78), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                ),
                lineWidth: 1.0
            )
        case .prismGlass:
            shape.strokeBorder(
                LinearGradient(
                    colors: [appearance.accentColor.opacity(0.78), ColorPalette.color(fromHex: "#00E5FF").opacity(0.55)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.25
            )
        case .industrialMatte:
            shape.inset(by: 1).stroke(
                LinearGradient(
                    colors: [Color.white.opacity(isCardDark ? 0.18 : 0.75), Color.clear, Color.black.opacity(0.16)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.0
            )
        case .tactilePaper:
            shape.inset(by: 2.5).strokeBorder(appearance.borderColor.opacity(0.45), lineWidth: 0.5)
        case .cleanFlat, .crtPhosphor:
            EmptyView()
        }
    }
}
