import SwiftUI
import AppKit

/// Reusable visual surface for Spatial Zones (`Layer 2.5`) and live Zone previews in `ZoneEditorView` / `ThemeStudioView`.
/// Driven completely by `ResolvedElementAppearance` (supporting `Workspace Theme`, per-Zone `Theme`, and `Custom` knobs:
/// editable blur bar & frost type, Light/Dark background color & opacity, frame styling, borders, corner radius, and shadows).
struct ZoneSurfaceBackground: View {
    let zone: SpatialZone
    let appearance: ResolvedElementAppearance
    let cornerRadius: CGFloat
    var isFocused: Bool = false
    /// Set to `false` for small static previews inside inspectors so previews never spin up a live `CABackdropLayer`.
    var enableLiveBackdrop: Bool = true

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fillOpacity: Double = {
            if reduceTransparency { return 0.94 }
            if zone.isMinimized {
                return min(1.0, max(appearance.backgroundOpacity + 0.14, 0.22))
            }
            return appearance.backgroundOpacity
        }()
        let tintWashOpacity: Double = {
            guard zone.tint != .neutral else { return 0 }
            return zone.isMinimized ? 0.08 : 0.04
        }()
        let tintColor = zone.tint == .neutral
            ? appearance.accentColor
            : ColorPalette.color(fromHex: zone.tint.accentHex)

        ZStack {
            if appearance.hasLiveBlur {
                ElementOpticalBlurLayer(
                    style: appearance.blurStyle,
                    intensity: appearance.blurIntensity,
                    isDark: appearance.isDark,
                    cornerRadius: cornerRadius,
                    enableLiveBackdrop: enableLiveBackdrop
                )
            }

            appearance.backgroundColor.opacity(fillOpacity)

            if tintWashOpacity > 0 {
                tintColor.opacity(tintWashOpacity)
            }

            if appearance.materialStyle != .frostedGlass && appearance.materialStyle != .clearGlass {
                ThemeMaterialTextureLayer(
                    materialStyle: appearance.materialStyle,
                    isDark: appearance.isBackgroundDark
                )
            } else if appearance.hasLiveBlur && !reduceTransparency {
                // Whisper-subtle top glass glint keeping the interior mostly transparent
                LinearGradient(
                    colors: [
                        Color.white.opacity(appearance.isDark ? 0.04 : 0.10),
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
            ElementFrameOverlay(
                appearance: appearance,
                cornerRadius: cornerRadius,
                increasedContrast: contrast == .increased,
                isFocusedZone: isFocused,
                isJustCopied: false
            )
        }
        .shadow(
            color: zoneShadowColor,
            radius: zoneShadowRadius,
            x: zoneShadowOffset.width,
            y: zoneShadowOffset.height
        )
    }

    private var zoneShadowColor: Color {
        if appearance.shadowStyle == .none && !isFocused { return .clear }
        if appearance.shadowStyle == .crispOffset {
            return appearance.borderColor.opacity(appearance.isDark ? 0.50 : 0.30)
        }
        return Color.black.opacity(isFocused ? (appearance.isDark ? 0.46 : 0.22) : (appearance.isDark ? 0.16 : 0.06))
    }

    private var zoneShadowRadius: CGFloat {
        if appearance.shadowStyle == .crispOffset { return 0 }
        if appearance.shadowStyle == .elevated { return isFocused ? 28 : 16 }
        return isFocused ? 24 : 8
    }

    private var zoneShadowOffset: CGSize {
        if appearance.shadowStyle == .crispOffset { return CGSize(width: 3, height: 3) }
        return CGSize(width: 0, height: isFocused ? 10 : 3)
    }

    static func resolvedForegroundColor(for appearance: ResolvedElementAppearance) -> Color {
        appearance.foregroundColor
    }

    static func resolvedSecondaryColor(for appearance: ResolvedElementAppearance) -> Color {
        appearance.foregroundColor.opacity(0.68)
    }
}
