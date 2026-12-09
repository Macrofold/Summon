import SwiftUI
import AppKit

/// Reusable visual surface for Spatial Zones (`Layer 2.5`) and live Zone previews in `ZoneEditorView`.
///
/// Defaults to `.frostedBlur` across ALL themes (including Lumen) so Spatial Zones read as crisp frosted glass
/// containers distinct from crisp flat Lumen cards, while honoring `accessibilityReduceTransparency`,
/// single-pass desktop blur (`hasActiveWindowBackdropBlur`), optional custom Light/Dark colors, and quick tint accents.
struct ZoneSurfaceBackground: View {
    let zone: SpatialZone
    let cornerRadius: CGFloat
    var isFocused: Bool = false
    /// Set to `false` for small static previews inside `ZoneEditorView` so previews never spin up a live `CABackdropLayer`.
    var enableLiveBackdrop: Bool = true

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    private var tintColor: Color {
        if zone.tint == .neutral { return theme.textPrimary }
        return ColorPalette.color(fromHex: zone.tint.accentHex)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let usesFrostedBlur = (zone.surfaceStyle == .frostedBlur)
        let hasCustomColor = zone.hasCustomSurfaceColors
        let customPair = zone.surfaceColors.resolvedColors(for: theme)
        let baseFillColor: Color = hasCustomColor
            ? ColorPalette.color(fromHex: customPair.backgroundHex)
            : theme.panelSurface

        let baseFillOpacity: Double = {
            if !usesFrostedBlur {
                if hasCustomColor {
                    return zone.isMinimized ? 0.96 : (theme.isDark ? 0.78 : 0.86)
                }
                return zone.isMinimized ? 0.96 : (theme.isDark ? 0.48 : 0.62)
            }
            if reduceTransparency {
                return 0.94
            }
            if hasCustomColor {
                return zone.isMinimized ? (theme.isDark ? 0.34 : 0.38) : (theme.isDark ? 0.14 : 0.16)
            }
            return zone.isMinimized ? (theme.isDark ? 0.18 : 0.22) : (theme.isDark ? 0.05 : 0.06)
        }()

        let tintWashOpacity: Double = {
            if zone.tint == .neutral { return 0 }
            if hasCustomColor {
                return zone.isMinimized ? 0.06 : 0.03
            }
            return zone.isMinimized
                ? (theme.isDark ? 0.10 : 0.07)
                : (theme.isDark ? 0.05 : 0.035)
        }()

        let borderColor: Color = {
            if hasCustomColor {
                return ColorPalette.subtleBorderColor(forBackgroundHex: customPair.backgroundHex, increasedContrast: false)
            }
            if !usesFrostedBlur {
                return zone.tint == .neutral ? theme.border : tintColor.opacity(0.42)
            }
            if zone.tint == .neutral {
                return theme.isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.11)
            }
            return tintColor.opacity(zone.isMinimized ? 0.42 : 0.30)
        }()

        ZStack {
            // Single-pass rule: mount a light, mostly-transparent behind-window optical blur (~4 px) when frosted
            // blur is active and the full overlay is not already running a desktop backdrop blur pass.
            if enableLiveBackdrop && usesFrostedBlur && !reduceTransparency && !hasActiveWindowBackdropBlur {
                #if DIRECT_DISTRIBUTION
                OpticalBackdropBlurRepresentable(
                    spec: BackdropBlurOpticalSpec(
                        blurRadius: 3.0,
                        saturation: 1.04,
                        mistHazeOpacity: 0,
                        vibrancySheenOpacity: 0,
                        etchedGrainOpacity: 0,
                        etchedMatteLiftOpacity: 0,
                        cinemaVignetteOpacity: 0
                    ),
                    cornerRadius: cornerRadius
                )
                #else
                VisualEffectView(
                    material: .fullScreenUI,
                    blendingMode: .behindWindow,
                    state: .active,
                    maskAlpha: 0.16,
                    cornerRadius: cornerRadius
                )
                #endif
            }

            baseFillColor.opacity(baseFillOpacity)

            if tintWashOpacity > 0 {
                tintColor.opacity(tintWashOpacity)
            }

            if usesFrostedBlur && !reduceTransparency {
                // Whisper-subtle top glass glint keeping the interior mostly transparent
                LinearGradient(
                    colors: [
                        Color.white.opacity(theme.isDark ? 0.04 : 0.10),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .center
                )
                .allowsHitTesting(false)
            }
        }
        .clipShape(shape)
        .overlay {
            if isFocused {
                shape
                    .stroke(
                        theme.iconAccent.opacity(0.90),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4])
                    )
                    .padding(0.75)
                    .allowsHitTesting(false)
            } else {
                shape
                    .strokeBorder(borderColor, lineWidth: 1.0)
                    .allowsHitTesting(false)
            }
        }
        .shadow(
            color: Color.black.opacity(isFocused ? (theme.isDark ? 0.46 : 0.22) : (theme.isDark ? 0.16 : 0.06)),
            radius: isFocused ? 24 : 8,
            y: isFocused ? 10 : 3
        )
    }

    /// Resolved primary title ink color honoring custom Zone colors when configured, otherwise theme text primary.
    static func resolvedForegroundColor(for zone: SpatialZone, theme: ResolvedTheme) -> Color {
        if zone.hasCustomSurfaceColors {
            let pair = zone.surfaceColors.resolvedColors(for: theme)
            return ColorPalette.color(fromHex: pair.foregroundHex)
        }
        return theme.textPrimary
    }

    /// Resolved secondary metadata ink color (member count, icons) harmonized with custom or theme foreground.
    static func resolvedSecondaryColor(for zone: SpatialZone, theme: ResolvedTheme) -> Color {
        if zone.hasCustomSurfaceColors {
            return resolvedForegroundColor(for: zone, theme: theme).opacity(0.72)
        }
        return theme.textSecondary
    }
}
