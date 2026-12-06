import SwiftUI
import AppKit
import Observation

// MARK: - Live macOS System Appearance Observer (Fixes System/Light/Dark Switching)

/// Tracks the real macOS System Settings Light/Dark mode independently of `NSApp.appearance`
/// overrides so switching Light → Dark → System always snaps immediately to the true OS appearance.
@MainActor
@Observable
public final class SystemAppearanceObserver {
    public static let shared = SystemAppearanceObserver()

    public private(set) var colorScheme: ColorScheme
    @ObservationIgnored public var onSystemAppearanceChanged: ((ColorScheme) -> Void)?
    @ObservationIgnored nonisolated(unsafe) private var observer: NSObjectProtocol?

    private init() {
        self.colorScheme = Self.readSystemColorScheme()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    public func refresh() {
        let updated = Self.readSystemColorScheme()
        if colorScheme != updated {
            colorScheme = updated
            onSystemAppearanceChanged?(updated)
        }
    }

    public static func readSystemColorScheme() -> ColorScheme {
        // Global domain "AppleInterfaceStyle" is "Dark" in macOS Dark Mode and absent in Light Mode.
        // Reading globalDomain guarantees NSApp.appearance overrides never corrupt the system value.
        let globalDomain = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        let style = (globalDomain?["AppleInterfaceStyle"] as? String)
            ?? UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        return style?.caseInsensitiveCompare("Dark") == .orderedSame ? .dark : .light
    }

    public static func effectiveColorScheme(for preference: AppearancePreference) -> ColorScheme {
        switch preference {
        case .system: return shared.colorScheme
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Cached Lightweight Procedural Surface Textures (Zero Per-Frame CPU Cost)

private enum SurfaceTextureCache {
    /// Subtle tileable archival paper grain rendered once on first use.
    static let paperGrain: NSImage = {
        let size = 96
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let ptr = ctx.data?.assumingMemoryBound(to: UInt8.self) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        // Deterministic PRNG for clean archival grain without flicker
        var state: UInt64 = 0x9E3779B97F4A7C15
        for i in 0..<(size * size) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let v = UInt8((state >> 56) & 0xFF)
            ptr[i] = v
        }
        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        return NSImage(cgImage: cg, size: NSSize(width: size, height: size))
    }()

    /// Crisp 3px CRT horizontal micro-scanline tile rendered once on first use.
    static let scanlineTile: NSImage = {
        let w = 4
        let h = 3
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSRect(x: 0, y: 0, width: w, height: 1).fill()
        img.unlockFocus()
        return img
    }()
}

// MARK: - Native NSVisualEffectView Bridge (Real Live Behind-Window Frosted Blur)

/// Cached 8×8 stretchable RGBA alpha mask images for `NSVisualEffectView.maskImage`.
/// Using `maskImage` keeps `NSVisualEffectView.alphaValue == 1.0` so macOS WindowServer preserves
/// live GPU `CABackdropLayer` behind-window frosted blur at any blur strength (0%–100%) without
/// SwiftUI `.opacity()` breaking the blur or flashing solid gray frames.
@MainActor
private enum BlurMaskImageCache {
    private static var cache: [Int: NSImage] = [:]

    static func maskImage(forAlpha alpha: Double) -> NSImage? {
        let pct = max(0, min(100, Int((alpha * 100.0).rounded())))
        if pct >= 100 { return nil }
        if let cached = cache[pct] { return cached }

        let w = 8
        let h = 8
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: CGFloat(pct) / 100.0)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        guard let cg = ctx.makeImage() else { return nil }

        let image = NSImage(cgImage: cg, size: NSSize(width: w, height: h))
        image.capInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
        image.resizingMode = .stretch
        cache[pct] = image
        return image
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let state: NSVisualEffectView.State
    let maskAlpha: Double

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active,
        maskAlpha: Double = 1.0
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
        self.maskAlpha = maskAlpha
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.maskImage = BlurMaskImageCache.maskImage(forAlpha: maskAlpha)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != blendingMode {
            nsView.blendingMode = blendingMode
        }
        if nsView.state != state {
            nsView.state = state
        }
        let targetMask = BlurMaskImageCache.maskImage(forAlpha: maskAlpha)
        if nsView.maskImage !== targetMask {
            nsView.maskImage = targetMask
        }
    }
}

/// Renders the selectable full-screen behind-window optical frosted-glass backdrop blur styles.
/// - In `SummonDirect` (`DIRECT_DISTRIBUTION`), directly drives macOS's hardware-accelerated `CABackdropLayer`
///   Gaussian blur radius (`0..56 px`) and color vibrancy saturation (`colorSaturate`) while stripping Apple's
///   heavy 48% milky gray material fill—delivering true, crisp, tint-free optical frosted glass with zero open flash!
/// - In the Mac App Store target (`Summon`), uses strictly public `NSVisualEffectView` / `NSGlassEffectView` APIs.
struct BackdropBlurLayer: View {
    let style: BackdropBlurStyle
    let intensity: Double
    let isDark: Bool

    var body: some View {
        let clamped = max(0.0, min(1.0, intensity))
        if style == .none || clamped < 0.01 {
            EmptyView()
        } else {
            ZStack {
                #if DIRECT_DISTRIBUTION
                OpticalBackdropBlurRepresentable(style: style, intensity: clamped, isDark: isDark)
                #else
                VisualEffectView(
                    material: appStoreMaterial(for: style, isDark: isDark),
                    blendingMode: .behindWindow,
                    state: .active,
                    maskAlpha: clamped
                )
                #endif

                // Distinct optical finish layers so every blur style has an unmistakable visual character
                // at the same intensity percentage (not just different Gaussian radii!).
                switch style {
                case .none, .clearFrost:
                    EmptyView()

                case .appleVibrancy:
                    // Luminous Control Center vibrancy sheen (lifts highlights without fogging colors)
                    LinearGradient(
                        colors: [
                            Color.white.opacity((isDark ? 0.07 : 0.14) * clamped),
                            Color.clear,
                            Color.accentColor.opacity((isDark ? 0.08 : 0.05) * clamped)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                case .softMist:
                    // Dreamy milky low-contrast mist haze that softens harsh desktop text underneath
                    (isDark ? Color(red: 0.16, green: 0.18, blue: 0.23) : Color(red: 0.96, green: 0.97, blue: 0.99))
                        .opacity((isDark ? 0.28 : 0.34) * clamped)

                case .cinemaBokeh:
                    // Photographic telephoto edge vignette framing the center canvas
                    RadialGradient(
                        colors: [
                            Color.clear,
                            Color.black.opacity((isDark ? 0.36 : 0.22) * clamped)
                        ],
                        center: .center,
                        startRadius: 220,
                        endRadius: 960
                    )

                case .etchedGlass:
                    // Architectural sandblasted privacy-glass micro-grain + diagonal frost reflection
                    ZStack {
                        Image(nsImage: SurfaceTextureCache.paperGrain)
                            .resizable(resizingMode: .tile)
                            .opacity((isDark ? 0.13 : 0.11) * clamped)
                            .blendMode(.overlay)

                        LinearGradient(
                            colors: [
                                Color.white.opacity((isDark ? 0.10 : 0.22) * clamped),
                                Color.clear,
                                Color.white.opacity((isDark ? 0.05 : 0.12) * clamped)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
            }
        }
    }

    #if !DIRECT_DISTRIBUTION
    private func appStoreMaterial(for style: BackdropBlurStyle, isDark: Bool) -> NSVisualEffectView.Material {
        switch style {
        case .none: return .hudWindow
        case .clearFrost: return .hudWindow
        case .appleVibrancy: return .fullScreenUI
        case .softMist: return isDark ? .menu : .popover
        case .cinemaBokeh: return .fullScreenUI
        case .etchedGlass: return .hudWindow
        }
    }
    #endif
}

#if DIRECT_DISTRIBUTION
/// True optical behind-window Gaussian blur view backed by `NSVisualEffectView`'s WindowServer-registered
/// `backdrop` layer—stripping the opaque milky/dark `fill` & `tone` sublayers so blur strength smoothly adjusts
/// the real Gaussian blur pixel radius (`inputRadius`) and vibrancy saturation (`colorSaturate`).
struct OpticalBackdropBlurRepresentable: NSViewRepresentable {
    let style: BackdropBlurStyle
    let intensity: Double
    let isDark: Bool
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> OpticalBackdropBlurNSView {
        let view = OpticalBackdropBlurNSView()
        view.configure(style: style, intensity: intensity, isDark: isDark, cornerRadius: cornerRadius)
        return view
    }

    func updateNSView(_ nsView: OpticalBackdropBlurNSView, context: Context) {
        nsView.configure(style: style, intensity: intensity, isDark: isDark, cornerRadius: cornerRadius)
    }

    final class OpticalBackdropBlurNSView: NSVisualEffectView {
        private var blurStyle: BackdropBlurStyle = .clearFrost
        private var blurIntensity: Double = 0.50
        private var isDarkAppearance: Bool = false
        private var appliedCornerRadius: CGFloat = 0

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            setupBase()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setupBase()
        }

        private func setupBase() {
            wantsLayer = true
            layerUsesCoreImageFilters = false
            blendingMode = .behindWindow
            state = .active
            material = .hudWindow
            maskImage = nil
        }

        func configure(style: BackdropBlurStyle, intensity: Double, isDark: Bool, cornerRadius: CGFloat) {
            self.blurStyle = style
            self.blurIntensity = max(0.0, min(1.0, intensity))
            self.isDarkAppearance = isDark
            self.appliedCornerRadius = cornerRadius
            if self.blendingMode != .behindWindow { self.blendingMode = .behindWindow }
            if self.state != .active { self.state = .active }
            if self.material != .hudWindow { self.material = .hudWindow }
            if let rootLayer = self.layer {
                rootLayer.cornerRadius = cornerRadius
                rootLayer.cornerCurve = .continuous
                rootLayer.masksToBounds = cornerRadius > 0
            }
            applyOpticalParameters()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyOpticalParameters()
            // Re-apply right after AppKit builds its initial material sublayers on first attach
            DispatchQueue.main.async { [weak self] in
                self?.applyOpticalParameters()
            }
        }

        override func updateLayer() {
            super.updateLayer()
            applyOpticalParameters()
        }

        override func layout() {
            super.layout()
            applyOpticalParameters()
        }

        private func opticalRecipe() -> (radius: CGFloat, saturation: CGFloat, fillOpacity: Float, toneOpacity: Float) {
            let t = CGFloat(blurIntensity)
            switch blurStyle {
            case .none:
                return (0.0, 1.0, 0.0, 0.0)
            case .clearFrost:
                // Pure crystal tint-free optical frosted glass: smooth 2..32 px Gaussian blur, natural color clarity
                return (2.0 + 30.0 * t, 1.04, 0.0, 0.0)
            case .appleVibrancy:
                // VisionOS / Control Center vibrant glass: bold saturation boost (1.8x–2.7x) + luminous depth
                return (2.0 + 30.0 * t, 1.80 + 0.90 * t, Float(0.08 * t), 0.0)
            case .softMist:
                // Airy desaturated soft-focus mist: washes harsh background color into calm low-contrast frost
                return (2.0 + 24.0 * t, max(0.30, 0.80 - 0.45 * t), Float(0.22 * t), Float(0.12 * t))
            case .cinemaBokeh:
                // Deep telephoto bokeh: dramatic 10..62 px painterly blur + subtle richness (paired with edge vignette)
                return (10.0 + 52.0 * t, 1.25 + 0.30 * t, 0.0, 0.0)
            case .etchedGlass:
                // Architectural sandblasted glass: crisp 3..26 px frosted privacy blur + matte grain overlay
                return (3.0 + 23.0 * t, 0.88, Float(0.12 * t), 0.0)
            }
        }

        private func applyOpticalParameters() {
            if let rootLayer = layer {
                rootLayer.cornerRadius = appliedCornerRadius
                rootLayer.cornerCurve = .continuous
                rootLayer.masksToBounds = appliedCornerRadius > 0
            }
            guard let rootSublayers = layer?.sublayers else { return }
            let recipe = opticalRecipe()

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }

            for container in rootSublayers {
                let candidates = [container] + (container.sublayers ?? [])
                for sub in candidates {
                    let name = sub.name ?? ""
                    if name == "backdrop" || String(describing: type(of: sub)).contains("BackdropLayer") {
                        sub.setValue(recipe.radius, forKeyPath: "filters.gaussianBlur.inputRadius")
                        sub.setValue(recipe.saturation, forKeyPath: "filters.colorSaturate.inputAmount")
                    } else if name == "fill" {
                        sub.opacity = recipe.fillOpacity
                    } else if name == "tone" {
                        sub.opacity = recipe.toneOpacity
                    } else if name == "Chameleon" {
                        sub.opacity = 0.0
                    }
                }
            }
        }
    }
}
#endif

// MARK: - Theme Environment Injector

/// Injects resolved `AppTheme` tokens, explicit Light/Dark color scheme (live-synced to macOS in System mode),
/// and accent tint into any SwiftUI subtree.
struct AppThemeEnvironmentModifier: ViewModifier {
    let store: CanvasStore
    private let systemAppearance = SystemAppearanceObserver.shared

    private var effectiveColorScheme: ColorScheme {
        switch store.settings.appearancePreference {
        case .system: return systemAppearance.colorScheme
        case .light: return .light
        case .dark: return .dark
        }
    }

    func body(content: Content) -> some View {
        let scheme = effectiveColorScheme
        let resolved = store.activeTheme.resolve(
            for: scheme,
            surfaceOverride: store.settings.surfaceEffect
        )
        content
            .environment(\.resolvedTheme, resolved)
            // Use `iconAccent` for native macOS checkboxes/switches/sliders so Dark-mode monochrome
            // Lumen themes (`accent == #F4F5F7`) never draw white checkmarks on white checkboxes,
            // while primary CTA buttons continue using `theme.accent` / `theme.accentText`.
            .tint(resolved.iconAccent)
            // Always pass explicit .light/.dark (never nil) so switching Light -> Dark -> System
            // ALWAYS updates SwiftUI views immediately on macOS.
            .preferredColorScheme(scheme)
    }
}

// MARK: - Specular Rim & Material Texture Overlays

private struct ThemeMaterialRimOverlay: View {
    let cornerRadius: CGFloat
    let theme: ResolvedTheme
    let increasedContrast: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let stroke = theme.borderColor(increasedContrast: increasedContrast)
        let lineW: CGFloat = increasedContrast ? 1.5 : theme.traits.borderWidth
        let material = theme.effectiveMaterialStyle

        ZStack {
            switch material {
            case .cleanFlat:
                // Quiet 1 px Lumen hairline border with no milky specular glow
                shape.strokeBorder(stroke, lineWidth: lineW)

            case .clearGlass:
                // Bright crystal glass rim light + luminous top refraction edge
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(theme.isDark ? 0.52 : 0.96),
                            Color.white.opacity(theme.isDark ? 0.16 : 0.44),
                            Color.white.opacity(theme.isDark ? 0.08 : 0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.25, lineW)
                )

            case .frostedGlass:
                // Crisp overhead specular rim light + subtle neutral glass edge
                shape.strokeBorder(stroke.opacity(theme.isDark ? 0.65 : 0.72), lineWidth: lineW)
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(theme.isDark ? 0.34 : 0.92),
                            Color.white.opacity(theme.isDark ? 0.08 : 0.22),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.15
                )

            case .luminousGlass:
                // Smoked glass catching subtle directional light from top-left
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            (theme.glow ?? theme.accent).opacity(theme.isDark ? 0.56 : 0.36),
                            stroke.opacity(0.65),
                            stroke.opacity(0.35)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.1, lineW)
                )
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(theme.isDark ? 0.26 : 0.76), Color.clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 0.95
                )

            case .prismGlass:
                // Iridescent dual-tone outrun prism edge
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            theme.accent.opacity(theme.isDark ? 0.92 : 0.70),
                            ColorPalette.color(fromHex: "#00E5FF").opacity(theme.isDark ? 0.76 : 0.50),
                            theme.accent.opacity(theme.isDark ? 0.58 : 0.36)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.4, lineW)
                )

            case .industrialMatte:
                // Machined precision chassis: sharp outer hairline + prominent top/bottom inner bevel
                shape.strokeBorder(stroke, lineWidth: max(1.0, lineW))
                shape.inset(by: 1)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(theme.isDark ? 0.20 : 0.85),
                                Color.clear,
                                Color.black.opacity(theme.isDark ? 0.45 : 0.14)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.2
                    )

            case .tactilePaper:
                // Quiet deckled ink hairline border + subtle recessed stationery rule
                shape.strokeBorder(stroke.opacity(0.95), lineWidth: lineW)
                shape.inset(by: 2.5)
                    .strokeBorder(stroke.opacity(theme.isDark ? 0.28 : 0.36), lineWidth: 0.5)

            case .crtPhosphor:
                // Sharp phosphor instrument border with warm luminous glow
                shape.strokeBorder(
                    theme.isDark ? theme.accent.opacity(0.65) : stroke,
                    lineWidth: max(1.1, lineW)
                )
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ThemeMaterialTextureLayer: View {
    let materialStyle: ThemeMaterialStyle
    let isDark: Bool

    var body: some View {
        switch materialStyle {
        case .cleanFlat:
            EmptyView()

        case .tactilePaper:
            Image(nsImage: SurfaceTextureCache.paperGrain)
                .resizable(resizingMode: .tile)
                .opacity(isDark ? 0.062 : 0.070)
                .blendMode(.overlay)
                .allowsHitTesting(false)

        case .crtPhosphor:
            Image(nsImage: SurfaceTextureCache.scanlineTile)
                .resizable(resizingMode: .tile)
                .opacity(isDark ? 0.28 : 0.09)
                .allowsHitTesting(false)

        case .clearGlass:
            // Bright diagonal crystal glass refraction sheen
            LinearGradient(
                colors: [
                    Color.white.opacity(isDark ? 0.16 : 0.44),
                    Color.white.opacity(isDark ? 0.04 : 0.12),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .allowsHitTesting(false)

        case .frostedGlass, .luminousGlass, .prismGlass:
            // Delicate overhead sheen gradient mimicking polished glass refraction
            LinearGradient(
                colors: [
                    Color.white.opacity(isDark ? 0.10 : 0.34),
                    Color.white.opacity(0.0)
                ],
                startPoint: .topLeading,
                endPoint: .center
            )
            .allowsHitTesting(false)

        case .industrialMatte:
            LinearGradient(
                colors: [
                    Color.white.opacity(isDark ? 0.06 : 0.26),
                    Color.clear,
                    Color.black.opacity(isDark ? 0.12 : 0.05)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Surface Modifiers (Controls, Panels, and Dedicated Cards)

/// Theme-aware native glass / tactile control surface for HUD pills & floating toolbar controls.
struct AdaptiveGlassControlModifier: ViewModifier {
    let customCornerRadius: CGFloat?
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let radius = customCornerRadius ?? theme.traits.controlCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let material = theme.effectiveMaterialStyle

        if reduceTransparency || !material.usesFrostedBackdrop {
            content
                .background(
                    ZStack {
                        material == .cleanFlat ? theme.panelSurface : theme.panelHeader
                        ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
                    }
                    .clipShape(shape)
                )
                .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
                .shadow(
                    color: Color.black.opacity(material == .cleanFlat ? (theme.isDark ? 0.42 : 0.14) : (theme.isDark ? 0.30 : 0.08)),
                    radius: material == .cleanFlat ? 14 : 10,
                    x: 0,
                    y: material == .cleanFlat ? 6 : 4
                )
        } else if #available(macOS 26.0, *) {
            let tintAlpha: Double = material == .clearGlass
                ? (theme.isDark ? 0.16 : 0.22)
                : (theme.isDark ? 0.32 : 0.40)
            content
                .background(theme.glassTint.opacity(tintAlpha), in: shape)
                .glassEffect(.regular, in: shape)
                .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
                .shadow(color: Color.black.opacity(theme.isDark ? 0.32 : 0.10), radius: 12, x: 0, y: 4)
        } else {
            let tintAlpha: Double = material == .clearGlass
                ? (theme.isDark ? 0.22 : 0.28)
                : (theme.isDark ? 0.40 : 0.50)
            content
                .background(
                    ZStack {
                        VisualEffectView(
                            material: material == .clearGlass ? .fullScreenUI : (theme.isDark ? .hudWindow : .popover),
                            blendingMode: .behindWindow
                        )
                        theme.glassTint.opacity(tintAlpha)
                        ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
                    }
                    .clipShape(shape)
                )
                .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
                .shadow(color: Color.black.opacity(theme.isDark ? 0.34 : 0.10), radius: 12, x: 0, y: 4)
        }
    }
}

/// Elevated themed panel surface for Master List, Card Editor, Hover Descriptions, and Pickers.
/// Uses genuine frosted glass vibrancy on Glass modes, archival cotton grain on Paper,
/// machined bevels on Industrial, neon rim on Prism, scanlines on CRT, and multi-layered shadows.
struct ContentPanelSurfaceModifier: ViewModifier {
    let customCornerRadius: CGFloat?
    let elevation: CGFloat
    var isFocused: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let radius = customCornerRadius ?? theme.traits.panelCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let material = theme.effectiveMaterialStyle
        let useBlur = !reduceTransparency && material.usesFrostedBackdrop
        let surfaceOpacity: Double = {
            if reduceTransparency { return 1.0 }
            switch material {
            case .clearGlass:
                return theme.isDark ? 0.28 : 0.34
            case .frostedGlass:
                return theme.isDark ? 0.54 : 0.60
            case .luminousGlass, .prismGlass:
                return theme.isDark ? 0.64 : 0.70
            case .cleanFlat:
                return 1.0
            case .tactilePaper, .industrialMatte, .crtPhosphor:
                return 0.985
            }
        }()

        let glowColor: Color = {
            if material == .prismGlass { return theme.accent }
            if material == .crtPhosphor && theme.isDark { return theme.accent }
            return theme.glow ?? .clear
        }()
        let hasGlow = (material == .prismGlass || (material == .crtPhosphor && theme.isDark) || theme.glow != nil)

        content
            .background(
                ZStack {
                    if useBlur {
                        VisualEffectView(
                            material: material == .clearGlass ? .fullScreenUI : (theme.isDark ? .hudWindow : .popover),
                            blendingMode: .behindWindow
                        )
                    }
                    theme.panelSurface.opacity(surfaceOpacity)
                    ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
                }
                .clipShape(shape)
            )
            .clipShape(shape)
            .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
            // Native macOS focus hierarchy: active windows cast a noticeably deeper, unmistakable drop shadow;
            // inactive windows settle with a flatter, lighter elevation so focus is immediately obvious at a glance.
            .shadow(
                color: Color.black.opacity(isFocused ? (theme.isDark ? 0.56 : 0.22) : (theme.isDark ? 0.18 : 0.05)),
                radius: isFocused ? 5 : 1.5,
                x: 0,
                y: isFocused ? 2.5 : 0.5
            )
            .shadow(
                color: Color.black.opacity(theme.palette.shadowOpacity * (isFocused ? 1.45 : 0.42)),
                radius: isFocused ? elevation * 1.55 : elevation * 0.48,
                x: 0,
                y: isFocused ? elevation * 0.62 : elevation * 0.18
            )
            .shadow(
                color: glowColor.opacity(hasGlow ? (isFocused ? (theme.isDark ? 0.28 : 0.12) : (theme.isDark ? 0.08 : 0.03)) : 0),
                radius: hasGlow ? (isFocused ? elevation * 1.05 : elevation * 0.45) : 0,
                x: 0,
                y: 0
            )
    }
}

/// Distinct physical card surface respecting the card's own custom background color while
/// inheriting the active surface materiality (clear glass, frosted glass, smoked glass,
/// cotton paper grain, machined bevel, prism rim, or CRT micro-scanlines).
struct ThemedCardSurfaceModifier: ViewModifier {
    let backgroundHex: String
    let cornerRadius: CGFloat
    let isHovered: Bool
    let isDragging: Bool
    let isFocused: Bool
    let isJustCopied: Bool
    var includeShadow: Bool = true

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let bgColor = ColorPalette.color(fromHex: backgroundHex)
        let isCardDark = ColorPalette.relativeLuminance(ofHex: backgroundHex) < 0.35
        let material = theme.effectiveMaterialStyle
        let useFrosted = !reduceTransparency && material.usesFrostedBackdrop
        let usePointerSheen = material.supportsPointerSheen && !reduceMotion && !reduceTransparency

        // Cards sit over the full-screen BackdropBlurLayer & frosted Spatial Zones. Avoiding per-card
        // NSVisualEffectView eliminates N separate WindowServer GPU backdrop-blur passes during open/close,
        // and placing the shadow on the simple RoundedRectangle background enables hardware path shadows
        // instead of offscreen alpha-rasterizing every card's text/icons/terminals twice per frame!
        let fillOpacity: Double = {
            guard useFrosted else { return 1.0 }
            switch material {
            case .clearGlass: return isCardDark ? 0.68 : 0.72
            case .frostedGlass: return isCardDark ? 0.82 : 0.86
            case .luminousGlass, .prismGlass: return isCardDark ? 0.86 : 0.90
            default: return 1.0
            }
        }()

        content
            .clipShape(shape)
            .background(
                ZStack {
                    if !includeShadow {
                        shape.fill(bgColor.opacity(fillOpacity))
                    } else if isDragging {
                        // Single hardware path lift shadow during active drag for 120 Hz smoothness.
                        shape
                            .fill(bgColor.opacity(fillOpacity))
                            .shadow(
                                color: Color.black.opacity(theme.isDark ? 0.44 : 0.28),
                                radius: 22,
                                x: 0,
                                y: 10
                            )
                    } else if isFocused {
                        // Unmistakable deep dual-layer elevation shadow on the focused card.
                        shape
                            .fill(bgColor.opacity(fillOpacity))
                            .shadow(
                                color: Color.black.opacity(theme.isDark ? 0.42 : 0.16),
                                radius: 6,
                                x: 0,
                                y: 3
                            )
                            .shadow(
                                color: Color.black.opacity(theme.isDark ? 0.62 : 0.30),
                                radius: 26,
                                x: 0,
                                y: 12
                            )
                    } else if material == .cleanFlat {
                        // Lumen stage elevation: crisp floating shadow at rest, lifted shadow on hover.
                        shape
                            .fill(bgColor.opacity(fillOpacity))
                            .shadow(
                                color: Color.black.opacity(isHovered ? (theme.isDark ? 0.44 : 0.20) : (theme.isDark ? 0.30 : 0.13)),
                                radius: isHovered ? 18 : 12,
                                x: 0,
                                y: isHovered ? 9 : 5
                            )
                    } else {
                        // Subtle resting elevation on unfocused cards so the focused card pops immediately.
                        shape
                            .fill(bgColor.opacity(fillOpacity))
                            .shadow(
                                color: Color.black.opacity(isHovered ? (theme.isDark ? 0.30 : 0.16) : (theme.isDark ? 0.18 : 0.08)),
                                radius: isHovered ? 11 : 4.5,
                                x: 0,
                                y: isHovered ? 4.5 : 1.5
                            )
                    }
                    ThemeMaterialTextureLayer(materialStyle: material, isDark: isCardDark)
                        .clipShape(shape)
                }
            )
            .overlay {
                if usePointerSheen {
                    PointerSheenOverlayView(
                        isEnabled: !isDragging,
                        isDarkSurface: isCardDark,
                        cornerRadius: cornerRadius,
                        mode: material == .prismGlass ? .prismFoil : .specular,
                        accentNSColor: theme.iconAccentNSColor
                    )
                    .allowsHitTesting(false)
                }
            }
            .overlay(cardBorderOverlay(shape: shape, isCardDark: isCardDark, material: material))
    }

    @ViewBuilder
    private func cardBorderOverlay(shape: RoundedRectangle, isCardDark: Bool, material: ThemeMaterialStyle) -> some View {
        if isJustCopied {
            shape.strokeBorder(theme.iconAccent.opacity(0.90), lineWidth: 1.75)
        } else {
            ZStack {
                switch material {
                case .cleanFlat:
                    let usesThemeSurface = ColorPalette.normalizeHex(backgroundHex) == ColorPalette.normalizeHex(theme.palette.panelSurfaceHex)
                    shape.strokeBorder(
                        usesThemeSurface
                            ? theme.borderColor(increasedContrast: contrast == .increased)
                            : ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )

                case .clearGlass:
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isCardDark ? 0.50 : 0.94),
                                Color.white.opacity(isCardDark ? 0.14 : 0.36),
                                ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.25
                    )

                case .prismGlass:
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                theme.accent.opacity(0.80),
                                ColorPalette.color(fromHex: "#00E5FF").opacity(0.60)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.25
                    )

                case .industrialMatte:
                    shape.strokeBorder(
                        ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased),
                        lineWidth: 1
                    )
                    shape.inset(by: 1).stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(isCardDark ? 0.20 : 0.80), Color.clear, Color.black.opacity(0.18)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )

                case .tactilePaper:
                    shape.strokeBorder(
                        ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased),
                        lineWidth: 1
                    )
                    shape.inset(by: 2.5).strokeBorder(
                        ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: false).opacity(0.55),
                        lineWidth: 0.5
                    )

                case .crtPhosphor:
                    shape.strokeBorder(
                        isCardDark ? theme.accent.opacity(0.55) : ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased),
                        lineWidth: 1.1
                    )

                case .frostedGlass, .luminousGlass:
                    shape.strokeBorder(
                        ColorPalette.subtleBorderColor(forBackgroundHex: backgroundHex, increasedContrast: contrast == .increased),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isCardDark ? 0.30 : 0.85),
                                Color.white.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.1
                    )
                }
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    func applyAppTheme(store: CanvasStore) -> some View {
        modifier(AppThemeEnvironmentModifier(store: store))
    }

    func adaptiveGlassControl(cornerRadius: CGFloat? = nil) -> some View {
        modifier(AdaptiveGlassControlModifier(customCornerRadius: cornerRadius))
    }

    func contentPanelSurface(cornerRadius: CGFloat? = nil, elevation: CGFloat = 18, isFocused: Bool = false) -> some View {
        modifier(ContentPanelSurfaceModifier(customCornerRadius: cornerRadius, elevation: elevation, isFocused: isFocused))
    }

    /// Passively registers this view's screen bounds with `OverlayPanel` so clicking anywhere inside it
    /// (including buttons, scroll views, text fields, `WKWebView`, or `SwiftTerm`) reliably updates
    /// `store.focusedSurface` without ever intercepting or blocking mouse events.
    func trackOverlayFocusSurface(
        _ surface: OverlayFocusedSurface,
        layerPriority: Int,
        subOrder: Int = 0
    ) -> some View {
        background(
            OverlayFocusRegionBridge(
                surface: surface,
                layerPriority: layerPriority,
                subOrder: subOrder
            )
            .allowsHitTesting(false)
        )
    }

    func themedCardSurface(
        backgroundHex: String,
        cornerRadius: CGFloat,
        isHovered: Bool,
        isDragging: Bool,
        isFocused: Bool,
        isJustCopied: Bool,
        includeShadow: Bool = true
    ) -> some View {
        modifier(ThemedCardSurfaceModifier(
            backgroundHex: backgroundHex,
            cornerRadius: cornerRadius,
            isHovered: isHovered,
            isDragging: isDragging,
            isFocused: isFocused,
            isJustCopied: isJustCopied,
            includeShadow: includeShadow
        ))
    }

    /// Universal instant (`0 ms`) theme-styled UI hover callout replacing slow native macOS `.help(...)` tooltips.
    /// Computes anchor coordinates lazily only on hover-enter with zero per-frame layout or drag overhead.
    func summonTooltip(_ title: String, subtitle: String? = nil) -> some View {
        modifier(SummonInstantTooltipModifier(title: title, subtitle: subtitle))
    }
}

// MARK: - Universal Instant (`0 ms`) Styled UI Tooltip System

public struct SummonTooltipPayload: Equatable {
    public let id: UUID
    public let title: String
    public let subtitle: String?
    public let anchorRect: CGRect
}

@MainActor
@Observable
public final class SummonTooltipManager {
    public var activeTooltip: SummonTooltipPayload?

    public init() {}

    public func show(id: UUID, title: String, subtitle: String? = nil, anchorRect: CGRect) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, anchorRect.width > 0, anchorRect.height > 0 else { return }
        activeTooltip = SummonTooltipPayload(
            id: id,
            title: trimmed,
            subtitle: subtitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? subtitle : nil,
            anchorRect: anchorRect
        )
    }

    public func hide(id: UUID) {
        if activeTooltip?.id == id {
            activeTooltip = nil
        }
    }

    public func hideAll() {
        activeTooltip = nil
    }
}

private struct SummonTooltipManagerKey: EnvironmentKey {
    static let defaultValue: SummonTooltipManager? = nil
}

extension EnvironmentValues {
    var summonTooltipManager: SummonTooltipManager? {
        get { self[SummonTooltipManagerKey.self] }
        set { self[SummonTooltipManagerKey.self] = newValue }
    }
}

@MainActor
private final class TooltipAnchorViewBox {
    weak var view: NSView?

    func windowTopLeftRect() -> CGRect {
        guard let view, let window = view.window, let contentView = window.contentView else {
            return .zero
        }
        // When the hovered control lives inside an NSPopover attached to the overlay/settings window,
        // convert through screen coordinates into the parent window's top-left coordinate space so the
        // tooltip aligns precisely over the popover button instead of clamping to (0, 0).
        if let parentWindow = window.parent, let parentContent = parentWindow.contentView {
            let rectInWindow = view.convert(view.bounds, to: nil)
            let rectOnScreen = window.convertToScreen(rectInWindow)
            let rectInParent = parentWindow.convertFromScreen(rectOnScreen)
            let rectInParentContent = parentContent.convert(rectInParent, from: nil)
            let topY = parentContent.isFlipped
                ? rectInParentContent.minY
                : (parentContent.bounds.height - rectInParentContent.maxY)
            return CGRect(x: rectInParentContent.minX, y: topY, width: rectInParentContent.width, height: rectInParentContent.height)
        }
        let rectInContent = view.convert(view.bounds, to: contentView)
        let topY = contentView.isFlipped
            ? rectInContent.minY
            : (contentView.bounds.height - rectInContent.maxY)
        return CGRect(x: rectInContent.minX, y: topY, width: rectInContent.width, height: rectInContent.height)
    }
}

private struct TooltipAnchorBridge: NSViewRepresentable {
    let box: TooltipAnchorViewBox

    func makeNSView(context: Context) -> PassiveAnchorNSView {
        let view = PassiveAnchorNSView()
        box.view = view
        return view
    }

    func updateNSView(_ nsView: PassiveAnchorNSView, context: Context) {
        box.view = nsView
    }

    final class PassiveAnchorNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private struct SummonInstantTooltipModifier: ViewModifier {
    let title: String
    let subtitle: String?

    @Environment(\.summonTooltipManager) private var manager
    @State private var token = UUID()
    @State private var anchorBox = TooltipAnchorViewBox()

    func body(content: Content) -> some View {
        content
            .background(TooltipAnchorBridge(box: anchorBox).allowsHitTesting(false))
            .onHover { hovering in
                guard let manager else { return }
                if hovering {
                    let rect = anchorBox.windowTopLeftRect()
                    manager.show(id: token, title: title, subtitle: subtitle, anchorRect: rect)
                } else {
                    manager.hide(id: token)
                }
            }
            .onDisappear {
                manager?.hide(id: token)
            }
    }
}

struct SummonTooltipCaretShape: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

/// Shared styled tooltip bubble card reused by both `SummonTooltipOverlayHost` and desktop pinned-card tooltips.
/// Follows Lumen's crisp dark hover tip (`tip-bg` `#0E0F12`, `tip-ink` `#FFFFFF`, `7 px` radius).
struct SummonTooltipBubbleContent: View {
    let title: String
    let subtitle: String?
    let maxWidth: CGFloat
    var includeShadow: Bool = true
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
        let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.12)

        VStack(alignment: .leading, spacing: 2.5) {
            Text(title)
                .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                .foregroundStyle(LumenTokens.tipInkLight)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(LumenFontRegistry.uiFont(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tipBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(tipBorder, lineWidth: 1)
        )
        .shadow(
            color: includeShadow ? Color.black.opacity(theme.isDark ? 0.50 : 0.26) : .clear,
            radius: includeShadow ? 12 : 0,
            y: includeShadow ? 5 : 0
        )
    }
}

private struct SummonTooltipMeasuredSizeKey: PreferenceKey {
    static var defaultValue: CGSize { CGSize(width: 180, height: 36) }
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

/// Topmost non-hit-testing overlay rendering instant (`0 ms`) theme-styled tooltips cleanly above every
/// window, modal, and scroll view without ever clipping.
struct SummonTooltipOverlayHost: View {
    let manager: SummonTooltipManager
    let containerSize: CGSize

    @State private var bubbleSize: CGSize = CGSize(width: 180, height: 36)
    @State private var measuredTipId: UUID? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        if let tip = manager.activeTooltip, containerSize.width > 0, containerSize.height > 0 {
            let gap: CGFloat = 6
            let caretW: CGFloat = 10
            let caretH: CGFloat = 5
            let maxW = min(280, max(160, containerSize.width - 24))
            // Use fresh size once measured for this tip ID; estimate cleanly on frame 1 so switching tooltips never flashes stale widths.
            let estimatedW = min(maxW, max(76, CGFloat(max(tip.title.count, tip.subtitle?.count ?? 0)) * 6.8 + 24))
            let estimatedH: CGFloat = (tip.subtitle != nil) ? 46 : 30
            let activeSize = (measuredTipId == tip.id) ? bubbleSize : CGSize(width: estimatedW, height: estimatedH)
            let measuredW = min(maxW, max(72, activeSize.width))
            let measuredH = max(28, activeSize.height)

            // Prefer showing above the control; flip cleanly below if near the top edge.
            let placeBelow = (tip.anchorRect.minY - measuredH - gap) < 10
            let rawX = tip.anchorRect.midX - measuredW / 2
            let clampedX = max(10, min(containerSize.width - measuredW - 10, rawX))
            let caretX = max(14, min(measuredW - 14, tip.anchorRect.midX - clampedX))
            let yPos = placeBelow
                ? min(containerSize.height - measuredH - 10, tip.anchorRect.maxY + gap)
                : max(10, tip.anchorRect.minY - measuredH - gap)

            let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
            let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.12)

            VStack(alignment: .leading, spacing: 0) {
                if placeBelow {
                    SummonTooltipCaretShape(pointsDown: false)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretShape(pointsDown: false).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: 1)
                        .zIndex(1)
                }

                SummonTooltipBubbleContent(title: tip.title, subtitle: tip.subtitle, maxWidth: maxW, includeShadow: true)

                if !placeBelow {
                    SummonTooltipCaretShape(pointsDown: true)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretShape(pointsDown: true).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: -1)
                        .zIndex(1)
                }
            }
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: SummonTooltipMeasuredSizeKey.self, value: geo.size)
                }
            )
            .onPreferenceChange(SummonTooltipMeasuredSizeKey.self) { size in
                measuredTipId = tip.id
                bubbleSize = size
            }
            .offset(x: clampedX, y: yPos)
            .id(tip.id)
            .allowsHitTesting(false)
            .zIndex(999)
        }
    }
}

/// Passive zero-hit-test AppKit marker registering a SwiftUI surface's frame with `OverlayPanel`.
/// Because `hitTest(_:)` returns `nil`, it never steals clicks, drags, scroll events, or cursor rects.
private struct OverlayFocusRegionBridge: NSViewRepresentable {
    let surface: OverlayFocusedSurface
    let layerPriority: Int
    let subOrder: Int

    func makeNSView(context: Context) -> FocusRegionMarkerNSView {
        let view = FocusRegionMarkerNSView()
        view.updateRegistration(surface: surface, layerPriority: layerPriority, subOrder: subOrder)
        return view
    }

    func updateNSView(_ nsView: FocusRegionMarkerNSView, context: Context) {
        nsView.updateRegistration(surface: surface, layerPriority: layerPriority, subOrder: subOrder)
    }

    final class FocusRegionMarkerNSView: NSView {
        private let regionId = UUID()
        private weak var registeredPanel: OverlayPanel?
        private var currentSurface: OverlayFocusedSurface = .none
        private var currentLayerPriority: Int = 0
        private var currentSubOrder: Int = 0

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        func updateRegistration(surface: OverlayFocusedSurface, layerPriority: Int, subOrder: Int) {
            let panel = window as? OverlayPanel
            if currentSurface == surface,
               currentLayerPriority == layerPriority,
               currentSubOrder == subOrder,
               registeredPanel === panel {
                return
            }
            currentSurface = surface
            currentLayerPriority = layerPriority
            currentSubOrder = subOrder
            syncWithPanel()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil {
                registeredPanel?.unregisterFocusRegion(id: regionId)
                registeredPanel = nil
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncWithPanel()
        }

        private func syncWithPanel() {
            if let panel = window as? OverlayPanel {
                if let prev = registeredPanel, prev !== panel {
                    prev.unregisterFocusRegion(id: regionId)
                }
                registeredPanel = panel
                panel.registerFocusRegion(
                    id: regionId,
                    view: self,
                    surface: currentSurface,
                    layerPriority: currentLayerPriority,
                    subOrder: currentSubOrder
                )
            } else if let prev = registeredPanel {
                prev.unregisterFocusRegion(id: regionId)
                registeredPanel = nil
            }
        }
    }
}

/// Consistent macOS typography helpers respecting both Reading Text Scale and active Lumen/Theme typography (§6.1, §14.1).
@MainActor
enum AppTypography {
    static func title(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> Font {
        LumenFontRegistry.displayFont(size: 15 * scale.multiplier, traits: traits)
    }

    static func body(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> Font {
        LumenFontRegistry.bodyFont(size: 13 * scale.multiplier, traits: traits, weight: .regular)
    }

    static func bodyMedium(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> Font {
        LumenFontRegistry.bodyFont(size: 13 * scale.multiplier, traits: traits, weight: .medium)
    }

    static func secondary(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> Font {
        LumenFontRegistry.uiFont(size: 12 * scale.multiplier, weight: .regular)
    }

    static func caption(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> Font {
        LumenFontRegistry.monoFont(size: 10.5 * scale.multiplier, weight: .medium)
    }

    static func nsBodyFont(_ scale: ReadingTextScale = .standard) -> NSFont {
        LumenFontRegistry.nsBodyFont(size: 13 * scale.multiplier)
    }
}
