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

    /// Retina-sharp 2x architectural sandblasted micro-etch grain rendered once on first use for `etchedGlass`.
    static let etchedFrostGrain: NSImage = {
        let pixelSize = 128
        let pointSize = 64
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: pixelSize,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let ptr = ctx.data?.assumingMemoryBound(to: UInt8.self) else {
            return NSImage(size: NSSize(width: pointSize, height: pointSize))
        }
        // High-contrast silica micro-crystal distribution centered around neutral 50% gray for clean `.overlay` blending
        var state: UInt64 = 0xD1B54A32D192ED03
        for i in 0..<(pixelSize * pixelSize) {
            state = state &* 2862933555777941757 &+ 3037000493
            let raw = Int((state >> 56) & 0xFF) - 128
            let contrasted = max(0, min(255, 128 + Int(Double(raw) * 1.45)))
            ptr[i] = UInt8(contrasted)
        }
        guard let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: pointSize, height: pointSize))
        }
        return NSImage(cgImage: cg, size: NSSize(width: pointSize, height: pointSize))
    }()
}

// MARK: - Surface Compositing Environment Keys

private struct HasActiveWindowBackdropBlurKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    /// True inside `OverlayRootView` when the full-screen `BackdropBlurLayer` is already blurring behind the window.
    /// Child cards, panels, and HUD controls skip mounting redundant `NSVisualEffectView` (`CABackdropLayer`) views
    /// when true—cutting WindowServer blur passes from 30+ down to 1 and letting the chosen backdrop blur shine through.
    var hasActiveWindowBackdropBlur: Bool {
        get { self[HasActiveWindowBackdropBlurKey.self] }
        set { self[HasActiveWindowBackdropBlurKey.self] = newValue }
    }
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
    let cornerRadius: CGFloat

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active,
        maskAlpha: Double = 1.0,
        cornerRadius: CGFloat = 0
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
        self.maskAlpha = maskAlpha
        self.cornerRadius = cornerRadius
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.wantsLayer = true
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.maskImage = BlurMaskImageCache.maskImage(forAlpha: maskAlpha)
        applyCornerClipping(to: view)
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
        applyCornerClipping(to: nsView)
    }

    private func applyCornerClipping(to view: NSVisualEffectView) {
        guard let layer = view.layer else { return }
        let shouldMask = cornerRadius > 0
        guard layer.cornerRadius != cornerRadius || layer.masksToBounds != shouldMask else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = shouldMask
        CATransaction.commit()
    }
}

/// Deterministic per-preset optical profile driving `BackdropBlurLayer` and `OpticalBackdropBlurNSView`.
/// Keeps all 6 `BackdropBlurStyle` presets unmistakably distinct in blur radius, color saturation, and atmospheric
/// optical treatments across both Light and Dark modes without relying on AppKit's hardcoded dark HUD fill layer.
struct BackdropBlurOpticalSpec: Equatable, Sendable {
    let blurRadius: CGFloat
    let saturation: CGFloat
    let mistHazeOpacity: Double
    let vibrancySheenOpacity: Double
    let etchedGrainOpacity: Double
    let etchedMatteLiftOpacity: Double
    let cinemaVignetteOpacity: Double

    static func resolve(style: BackdropBlurStyle, intensity: Double, isDark: Bool) -> BackdropBlurOpticalSpec {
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

        let cgT = CGFloat(t)
        switch style {
        case .none:
            return BackdropBlurOpticalSpec(
                blurRadius: 0,
                saturation: 1.0,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: 0
            )
        case .softMist:
            // Delicate 1.5..9 px soft-focus veil (~5.25 px at 50%) preserving readable window structure + airy pearl/slate haze
            return BackdropBlurOpticalSpec(
                blurRadius: 1.5 + 7.5 * cgT,
                saturation: 0.88 - 0.14 * cgT,
                mistHazeOpacity: (isDark ? 0.08 : 0.14) * t,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: 0
            )
        case .clearFrost:
            // Pure crystal tint-free optical frosted glass: fast 4..24 px radius (~14 px at 50%), true-to-life neutral color
            return BackdropBlurOpticalSpec(
                blurRadius: 4.0 + 20.0 * cgT,
                saturation: 1.04,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: 0
            )
        case .appleVibrancy:
            // Rich luminous vibrancy: 6..30 px radius (~18 px at 50%) + strong 1.45..2.40× color boost + subtle specular bloom
            return BackdropBlurOpticalSpec(
                blurRadius: 6.0 + 24.0 * cgT,
                saturation: 1.45 + 0.95 * cgT,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: (isDark ? 0.075 : 0.105) * t,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: 0
            )
        case .etchedGlass:
            // Architectural sandblasted matte frost: 5..26 px radius (~15.5 px at 50%), muted 0.88× color + crisp Retina grain
            return BackdropBlurOpticalSpec(
                blurRadius: 5.0 + 21.0 * cgT,
                saturation: 0.88,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: (isDark ? 0.15 : 0.17) * (0.45 + 0.55 * t),
                etchedMatteLiftOpacity: (isDark ? 0.055 : 0.105) * t,
                cinemaVignetteOpacity: 0
            )
        case .cinemaBokeh:
            // Deep painterly bokeh: wide 14..56 px radius (~35 px at 50%) + 1.36× cinema color + subtle edge lens vignette
            return BackdropBlurOpticalSpec(
                blurRadius: 14.0 + 42.0 * cgT,
                saturation: 1.22 + 0.28 * cgT,
                mistHazeOpacity: 0,
                vibrancySheenOpacity: 0,
                etchedGrainOpacity: 0,
                etchedMatteLiftOpacity: 0,
                cinemaVignetteOpacity: (isDark ? 0.24 : 0.14) * t
            )
        }
    }
}

/// Renders the selectable full-screen behind-window optical frosted-glass backdrop blur styles.
/// - In `SummonDirect` (`DIRECT_DISTRIBUTION`), directly drives macOS's hardware-accelerated `CABackdropLayer`
///   Gaussian blur radius and color saturation (`colorSaturate`) while zeroing AppKit's opaque `fill`, `tone`,
///   and `CAChameleonLayer` (`desktop tint`) sublayers so Light and Dark modes stay crisp and deterministic.
/// - In the Mac App Store target (`Summon`), pairs public `NSVisualEffectView` materials with the same optical
///   finishing layers (airy mist, vibrancy sheen, Retina sandblasted grain, and cinema vignette).
struct BackdropBlurLayer: View {
    let style: BackdropBlurStyle
    let intensity: Double
    let isDark: Bool

    var body: some View {
        let clamped = max(0.0, min(1.0, intensity))
        let spec = BackdropBlurOpticalSpec.resolve(style: style, intensity: clamped, isDark: isDark)
        if style == .none || clamped < 0.01 {
            EmptyView()
        } else {
            ZStack {
                #if DIRECT_DISTRIBUTION
                OpticalBackdropBlurRepresentable(spec: spec)
                #else
                VisualEffectView(
                    material: appStoreMaterial(for: style, isDark: isDark),
                    blendingMode: .behindWindow,
                    state: .active,
                    maskAlpha: appStoreMaskAlpha(for: style, clampedIntensity: clamped)
                )
                #endif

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
                    Image(nsImage: SurfaceTextureCache.etchedFrostGrain)
                        .resizable(resizingMode: .tile)
                        .opacity(spec.etchedGrainOpacity)
                        .blendMode(.overlay)
                }

                if spec.cinemaVignetteOpacity > 0 {
                    RadialGradient(
                        colors: [
                            Color.clear,
                            Color.black.opacity(spec.cinemaVignetteOpacity * 0.45),
                            Color.black.opacity(spec.cinemaVignetteOpacity)
                        ],
                        center: .center,
                        startRadius: 220,
                        endRadius: 980
                    )
                }
            }
        }
    }

    #if !DIRECT_DISTRIBUTION
    private func appStoreMaterial(for style: BackdropBlurStyle, isDark: Bool) -> NSVisualEffectView.Material {
        switch style {
        case .none: return .hudWindow
        case .softMist: return .underWindowBackground
        case .clearFrost: return isDark ? .hudWindow : .sheet
        case .appleVibrancy: return .popover
        case .etchedGlass: return isDark ? .sidebar : .headerView
        case .cinemaBokeh: return .fullScreenUI
        }
    }

    private func appStoreMaskAlpha(for style: BackdropBlurStyle, clampedIntensity: Double) -> Double {
        switch style {
        case .none: return 0.0
        case .softMist: return 0.22 + 0.36 * clampedIntensity
        case .clearFrost, .appleVibrancy, .etchedGlass, .cinemaBokeh: return clampedIntensity
        }
    }
    #endif
}

#if DIRECT_DISTRIBUTION
/// True optical behind-window Gaussian blur view backed by `NSVisualEffectView`'s WindowServer-registered
/// `backdrop` layer—zeroing the opaque `fill`, `tone`, and `CAChameleonLayer` (`desktop tint`) sublayers and
/// updating `gaussianBlur.inputRadius` + `colorSaturate.inputAmount` only when the optical parameters change.
private struct OpticalBackdropBlurRepresentable: NSViewRepresentable {
    let spec: BackdropBlurOpticalSpec

    func makeNSView(context: Context) -> OpticalBackdropBlurNSView {
        let view = OpticalBackdropBlurNSView()
        view.configure(spec: spec)
        return view
    }

    func updateNSView(_ nsView: OpticalBackdropBlurNSView, context: Context) {
        nsView.configure(spec: spec)
    }

    final class OpticalBackdropBlurNSView: NSVisualEffectView {
        private var targetRadius: CGFloat = 14.0
        private var targetSaturation: CGFloat = 1.04
        private var lastAppliedBackdropId: ObjectIdentifier?
        private var lastAppliedRadius: CGFloat = -1
        private var lastAppliedSaturation: CGFloat = -1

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

        func configure(spec: BackdropBlurOpticalSpec) {
            let changed = abs(targetRadius - spec.blurRadius) > 0.01 || abs(targetSaturation - spec.saturation) > 0.005
            targetRadius = spec.blurRadius
            targetSaturation = spec.saturation
            if blendingMode != .behindWindow { blendingMode = .behindWindow }
            if state != .active { state = .active }
            if material != .hudWindow { material = .hudWindow }
            if changed || lastAppliedBackdropId == nil {
                applyOpticalParameters(force: changed)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyOpticalParameters(force: true)
            if layer?.sublayers == nil {
                // AppKit builds its internal material sublayers when the window first attaches to WindowServer
                DispatchQueue.main.async { [weak self] in
                    self?.applyOpticalParameters(force: true)
                }
            }
        }

        override func updateLayer() {
            super.updateLayer()
            // AppKit may reset fill/tone/backdrop defaults during appearance or state updates; re-assert cleanly
            applyOpticalParameters(force: true)
        }

        override func layout() {
            super.layout()
            if lastAppliedBackdropId == nil {
                applyOpticalParameters(force: true)
            }
        }

        private func applyOpticalParameters(force: Bool) {
            guard let rootSublayers = layer?.sublayers, !rootSublayers.isEmpty else { return }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }

            for container in rootSublayers {
                let candidates = [container] + (container.sublayers ?? [])
                for sub in candidates {
                    let name = sub.name ?? ""
                    let typeName = String(describing: type(of: sub))
                    if name == "backdrop" || typeName.contains("BackdropLayer") {
                        let currentId = ObjectIdentifier(sub)
                        if force
                            || lastAppliedBackdropId != currentId
                            || abs(lastAppliedRadius - targetRadius) > 0.01
                            || abs(lastAppliedSaturation - targetSaturation) > 0.005 {
                            sub.setValue(targetRadius, forKeyPath: "filters.gaussianBlur.inputRadius")
                            sub.setValue(targetSaturation, forKeyPath: "filters.colorSaturate.inputAmount")
                            lastAppliedBackdropId = currentId
                            lastAppliedRadius = targetRadius
                            lastAppliedSaturation = targetSaturation
                        }
                    } else if name == "fill" || name == "tone" || name == "Chameleon" || name == "desktop tint" || typeName.contains("Chameleon") {
                        if sub.opacity != 0.0 {
                            sub.opacity = 0.0
                        }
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
            .tint(resolved.accent)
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
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    func body(content: Content) -> some View {
        let radius = customCornerRadius ?? theme.traits.controlCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let material = theme.effectiveMaterialStyle
        let useTranslucentGlass = !reduceTransparency && material.usesFrostedBackdrop
        let shadowRadius: CGFloat = useTranslucentGlass ? 12 : 10
        let shadowOpacity: Double = useTranslucentGlass
            ? (theme.isDark ? 0.32 : 0.10)
            : (theme.isDark ? 0.30 : 0.08)

        // Render `content` as a single invariant node (placing all mode/blur conditionals strictly inside `.background`)
        // so toggling `hasActiveWindowBackdropBlur`, `reduceTransparency`, or `material.usesFrostedBackdrop` NEVER
        // resets SwiftUI structural identity or dismisses anchored popovers/menus!
        content
            .background {
            controlBackground(
                radius: radius,
                shape: shape,
                material: material,
                useTranslucentGlass: useTranslucentGlass
            )
            }
            .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
            .shadow(color: Color.black.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: 4)
    }

    @ViewBuilder
    private func controlBackground(
        radius: CGFloat,
        shape: RoundedRectangle,
        material: ThemeMaterialStyle,
        useTranslucentGlass: Bool
    ) -> some View {
        if !useTranslucentGlass {
            ZStack {
                theme.panelHeader
                ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
            }
            .clipShape(shape)
        } else if hasActiveWindowBackdropBlur {
            // Single-pass compositing: the full-screen `BackdropBlurLayer` already blurs behind the window,
            // so HUD controls render pure GPU translucent glass without spawning extra `CABackdropLayer`s.
            let surfaceAlpha: Double = material == .clearGlass
                ? (theme.isDark ? 0.56 : 0.66)
                : (theme.isDark ? 0.76 : 0.84)
            ZStack {
                theme.panelHeader.opacity(surfaceAlpha)
                ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
            }
            .clipShape(shape)
        } else if #available(macOS 26.0, *) {
            let tintAlpha: Double = material == .clearGlass
                ? (theme.isDark ? 0.16 : 0.22)
                : (theme.isDark ? 0.32 : 0.40)
            shape
                .fill(theme.glassTint.opacity(tintAlpha))
                .glassEffect(.regular, in: shape)
        } else {
            let tintAlpha: Double = material == .clearGlass
                ? (theme.isDark ? 0.22 : 0.28)
                : (theme.isDark ? 0.40 : 0.50)
            ZStack {
                VisualEffectView(
                    material: material == .clearGlass ? .fullScreenUI : (theme.isDark ? .hudWindow : .popover),
                    blendingMode: .behindWindow,
                    cornerRadius: radius
                )
                ZStack {
                    theme.glassTint.opacity(tintAlpha)
                    ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
                }
                .clipShape(shape)
            }
        }
    }
}

/// Elevated themed panel surface for Master List, Card Editor, Hover Descriptions, and Pickers.
/// Uses genuine frosted glass vibrancy on Glass modes, archival cotton grain on Paper,
/// machined bevels on Industrial, neon rim on Prism, scanlines on CRT, and multi-layered shadows.
struct ContentPanelSurfaceModifier: ViewModifier {
    let customCornerRadius: CGFloat?
    let elevation: CGFloat
    /// Static per-callsite flag: set `false` on panels hosting live AppKit `TerminalView`/`NSTextView` subviews
    /// (`CardEditorView`) whose top headers round themselves, avoiding SwiftUI `CAShapeLayer` masks over `NSView`s.
    let clipContent: Bool
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    func body(content: Content) -> some View {
        let radius = customCornerRadius ?? theme.traits.panelCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let material = theme.effectiveMaterialStyle
        let mountOwnBackdrop = !reduceTransparency && material.usesFrostedBackdrop && !hasActiveWindowBackdropBlur
        let surfaceOpacity: Double = {
            if reduceTransparency { return 1.0 }
            switch material {
            case .clearGlass:
                return hasActiveWindowBackdropBlur
                    ? (theme.isDark ? 0.52 : 0.60)
                    : (theme.isDark ? 0.28 : 0.34)
            case .frostedGlass:
                return hasActiveWindowBackdropBlur
                    ? (theme.isDark ? 0.74 : 0.80)
                    : (theme.isDark ? 0.54 : 0.60)
            case .luminousGlass, .prismGlass:
                return hasActiveWindowBackdropBlur
                    ? (theme.isDark ? 0.82 : 0.86)
                    : (theme.isDark ? 0.64 : 0.70)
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

        let base = content
            .background(
                ZStack {
                    if mountOwnBackdrop {
                        VisualEffectView(
                            material: material == .clearGlass ? .fullScreenUI : (theme.isDark ? .hudWindow : .popover),
                            blendingMode: .behindWindow,
                            cornerRadius: radius
                        )
                    }
                    ZStack {
                        theme.panelSurface.opacity(surfaceOpacity)
                        ThemeMaterialTextureLayer(materialStyle: material, isDark: theme.isDark)
                    }
                    .clipShape(shape)
                }
            )

        Group {
            if clipContent {
                base.clipShape(shape)
            } else {
                base
            }
        }
        .overlay(ThemeMaterialRimOverlay(cornerRadius: radius, theme: theme, increasedContrast: contrast == .increased))
        // Sharp contact shadow + diffuse realistic elevation shadow
        .shadow(color: Color.black.opacity(theme.isDark ? 0.34 : 0.09), radius: 2, x: 0, y: 1)
        .shadow(
            color: Color.black.opacity(theme.palette.shadowOpacity * 0.78),
            radius: elevation,
            x: 0,
            y: elevation * 0.38
        )
        .shadow(
            color: glowColor.opacity(hasGlow ? (theme.isDark ? 0.22 : 0.08) : 0),
            radius: hasGlow ? elevation * 0.95 : 0,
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

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let bgColor = ColorPalette.color(fromHex: backgroundHex)
        let isCardDark = ColorPalette.relativeLuminance(ofHex: backgroundHex) < 0.35
        let material = theme.effectiveMaterialStyle
        let useTranslucentGlass = !reduceTransparency && material.usesFrostedBackdrop
        let mountOwnBackdrop = useTranslucentGlass && !hasActiveWindowBackdropBlur

        let fillOpacity: Double = {
            guard useTranslucentGlass else { return 1.0 }
            switch material {
            case .clearGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.56 : 0.62)
                    : (isCardDark ? 0.42 : 0.46)
            case .frostedGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.76 : 0.80)
                    : (isCardDark ? 0.64 : 0.68)
            case .luminousGlass, .prismGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.84 : 0.88)
                    : (isCardDark ? 0.72 : 0.76)
            default:
                return 1.0
            }
        }()

        // Avoid wrapping `content` in SwiftUI `.clipShape(shape)` so embedded AppKit `LocalProcessTerminalView`
        // subviews (and their 60 Hz blinking `CaretView` layer) never sit inside an offscreen `CAShapeLayer` mask.
        content
            .background(
                ZStack {
                    if mountOwnBackdrop {
                        VisualEffectView(
                            material: material == .clearGlass ? .fullScreenUI : (isCardDark ? .hudWindow : .popover),
                            blendingMode: .behindWindow,
                            cornerRadius: cornerRadius
                        )
                    }
                    ZStack {
                        bgColor.opacity(fillOpacity)
                        ThemeMaterialTextureLayer(materialStyle: material, isDark: isCardDark)
                    }
                    .clipShape(shape)
                }
            )
            .overlay(cardBorderOverlay(shape: shape, isCardDark: isCardDark, material: material))
            // Realistic dual shadow: crisp contact + atmospheric elevation
            .shadow(
                color: Color.black.opacity(isDragging ? 0.24 : (isHovered ? 0.16 : 0.11)),
                radius: isDragging ? 3 : 1.5,
                x: 0,
                y: isDragging ? 2 : 1
            )
            .shadow(
                color: Color.black.opacity(isDragging ? 0.28 : (isHovered ? 0.20 : 0.13)),
                radius: isDragging ? 24 : (isHovered ? 16 : 10),
                x: 0,
                y: isDragging ? 14 : (isHovered ? 8 : 4)
            )
    }

    @ViewBuilder
    private func cardBorderOverlay(shape: RoundedRectangle, isCardDark: Bool, material: ThemeMaterialStyle) -> some View {
        if isJustCopied || isFocused {
            shape.strokeBorder(theme.accent.opacity(0.85), lineWidth: 1.75)
        } else {
            ZStack {
                switch material {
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

    func contentPanelSurface(cornerRadius: CGFloat? = nil, elevation: CGFloat = 18, clipContent: Bool = true) -> some View {
        modifier(ContentPanelSurfaceModifier(customCornerRadius: cornerRadius, elevation: elevation, clipContent: clipContent))
    }

    func themedCardSurface(
        backgroundHex: String,
        cornerRadius: CGFloat,
        isHovered: Bool,
        isDragging: Bool,
        isFocused: Bool,
        isJustCopied: Bool
    ) -> some View {
        modifier(ThemedCardSurfaceModifier(
            backgroundHex: backgroundHex,
            cornerRadius: cornerRadius,
            isHovered: isHovered,
            isDragging: isDragging,
            isFocused: isFocused,
            isJustCopied: isJustCopied
        ))
    }
}

/// Consistent macOS typography helpers respecting both Reading Text Scale and active Theme font personality (§6.1, §14.1).
enum AppTypography {
    static func title(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.studio.traits) -> Font {
        .system(size: 14.5 * scale.multiplier, weight: .semibold, design: traits.titleFont.swiftUIDesign)
    }

    static func body(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.studio.traits) -> Font {
        .system(size: 13 * scale.multiplier, weight: .regular, design: traits.bodyFont.swiftUIDesign)
    }

    static func bodyMedium(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.studio.traits) -> Font {
        .system(size: 13 * scale.multiplier, weight: .medium, design: traits.bodyFont.swiftUIDesign)
    }

    static func secondary(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.studio.traits) -> Font {
        .system(size: 12 * scale.multiplier, weight: .regular, design: traits.bodyFont.swiftUIDesign)
    }

    static func caption(_ scale: ReadingTextScale = .standard, traits: ThemeStyleTraits = ThemeCatalog.studio.traits) -> Font {
        .system(size: 11 * scale.multiplier, weight: .medium, design: traits.bodyFont.swiftUIDesign)
    }

    static func nsBodyFont(_ scale: ReadingTextScale = .standard) -> NSFont {
        NSFont.systemFont(ofSize: 13 * scale.multiplier, weight: .regular)
    }
}

// MARK: - Universal Zero-Delay UI Hover Popover Design-System Primitive

/// Reusable UI-designed hover card payload usable across Theme Studio, preset pickers, starter boards, and swatches.
struct HoverPopoverContent: Equatable {
    let title: String
    let subtitleBadge: String?
    let symbolName: String
    let description: String
    let tags: [String]
    let accentColor: Color
    let isCurrentlyActive: Bool
}

/// Generic live hover anchor pairing any `Equatable` target ID with its measured frame in a named coordinate space.
struct AnchoredHoverPopover<TargetID: Equatable>: Equatable {
    var target: TargetID
    var anchorFrame: CGRect
}

/// Filled pointer triangle overlapping 1.5 pt into the card body so no hairline gap appears between arrow and card.
private struct HoverPopoverCaretFill: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointingUp {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY + 1.5))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY + 1.5))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY - 1.5))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY - 1.5))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// Open two-sided chevron stroke along only the outer angled edges of the pointer arrow (never stroking the base).
private struct HoverPopoverCaretBorder: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointingUp {
            p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return p
    }
}

/// Instant (`0 ms` delay), non-blocking (`allowsHitTesting(false)`) UI-designed floating hover popover card.
/// Automatically flips above or below the hovered control, clamps horizontally with exact pointer-arrow alignment,
/// and avoids AppKit `NSPopover` focus-stealing or 1-second OS `.help()` tooltip delays.
struct InstantHoverPopoverOverlay: View {
    let content: HoverPopoverContent
    let anchorFrame: CGRect
    let containerSize: CGSize
    var compact: Bool = false

    @State private var measuredCardHeight: CGFloat = 106
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let horizontalMargin: CGFloat = 8
        let maxWidth: CGFloat = compact ? 290 : 322
        let cardWidth = min(maxWidth, max(210, containerSize.width - horizontalMargin * 2))
        let caretWidth: CGFloat = 13
        let caretHeight: CGFloat = 6.5
        let gap: CGFloat = 6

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
        let caretFillColor = theme.panelSurface.opacity(theme.isDark ? 0.98 : 0.99)
        let caretStrokeColor = content.accentColor.opacity(theme.isDark ? 0.52 : 0.40)

        VStack(spacing: 0) {
            if !placeAbove {
                HoverPopoverCaretFill(pointingUp: true)
                    .fill(caretFillColor)
                    .frame(width: caretWidth, height: caretHeight)
                    .overlay(
                        HoverPopoverCaretBorder(pointingUp: true)
                            .stroke(caretStrokeColor, style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
                    )
                    .offset(x: caretOffsetX)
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
                HoverPopoverCaretFill(pointingUp: false)
                    .fill(caretFillColor)
                    .frame(width: caretWidth, height: caretHeight)
                    .overlay(
                        HoverPopoverCaretBorder(pointingUp: false)
                            .stroke(caretStrokeColor, style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
                    )
                    .offset(x: caretOffsetX)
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
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(content.accentColor.opacity(theme.isDark ? 0.20 : 0.13))
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(content.accentColor.opacity(0.32), lineWidth: 0.75)
                    Image(systemName: content.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(content.accentColor)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(content.title)
                            .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        if content.isCurrentlyActive {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Active")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(content.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(content.accentColor.opacity(theme.isDark ? 0.18 : 0.12)))
                        }
                    }

                    if let badge = content.subtitleBadge {
                        Text(badge)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(content.accentColor.opacity(0.92))
                            .lineLimit(1)
                    }
                }
            }

            Text(content.description)
                .font(.system(size: 11.2, weight: .regular))
                .foregroundStyle(theme.textSecondary)
                .lineSpacing(1.6)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if !content.tags.isEmpty {
                HStack(spacing: 5) {
                    ForEach(content.tags, id: \.self) { tag in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(content.accentColor.opacity(0.80))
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
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: width, alignment: .topLeading)
        .background(
            ZStack {
                theme.panelSurface.opacity(theme.isDark ? 0.98 : 0.99)
                LinearGradient(
                    colors: [
                        content.accentColor.opacity(theme.isDark ? 0.13 : 0.08),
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
                        content.accentColor.opacity(theme.isDark ? 0.56 : 0.42),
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

/// Non-observable mutable frame holder so 120 Hz scrolling through grids/lists updates item coordinates
/// with zero `@State` view-body re-evaluations on non-hovered items.
@MainActor
private final class HoverAnchorTracker {
    var frame: CGRect = .zero
    var isHovered: Bool = false
}

private struct InstantHoverPopoverAnchorModifier<TargetID: Equatable>: ViewModifier {
    let target: TargetID
    let coordinateSpaceName: String
    @Binding var activeHover: AnchoredHoverPopover<TargetID>?
    let viewportTopInset: CGFloat
    let containerHeight: CGFloat

    @State private var tracker = HoverAnchorTracker()

    private func isFrameVisible(_ rect: CGRect) -> Bool {
        guard rect.width > 0 else { return false }
        if rect.maxY < viewportTopInset + 4 { return false }
        if containerHeight > 0 && rect.minY > containerHeight - 8 { return false }
        return true
    }

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    let frame = geo.frame(in: .named(coordinateSpaceName))
                    Color.clear
                        .onAppear {
                            tracker.frame = frame
                            // Handles stationary cursor already inside the control on initial mount
                            if tracker.isHovered && isFrameVisible(frame) {
                                activeHover = AnchoredHoverPopover(target: target, anchorFrame: frame)
                            }
                        }
                        .onChange(of: frame) { _, updated in
                            tracker.frame = updated
                            guard tracker.isHovered else { return }
                            if isFrameVisible(updated) {
                                activeHover = AnchoredHoverPopover(target: target, anchorFrame: updated)
                            } else if activeHover?.target == target {
                                activeHover = nil
                            }
                        }
                }
            )
            .onHover { hovering in
                tracker.isHovered = hovering
                if hovering {
                    if isFrameVisible(tracker.frame) {
                        activeHover = AnchoredHoverPopover(target: target, anchorFrame: tracker.frame)
                    }
                } else if activeHover?.target == target {
                    activeHover = nil
                }
            }
    }
}

extension View {
    /// Attaches zero-delay UI hover popover tracking to any button, chip, swatch, or preview card.
    func instantHoverPopoverTarget<TargetID: Equatable>(
        _ target: TargetID,
        in coordinateSpaceName: String,
        activeHover: Binding<AnchoredHoverPopover<TargetID>?>,
        viewportTopInset: CGFloat = 0,
        containerHeight: CGFloat = 0
    ) -> some View {
        modifier(
            InstantHoverPopoverAnchorModifier(
                target: target,
                coordinateSpaceName: coordinateSpaceName,
                activeHover: activeHover,
                viewportTopInset: viewportTopInset,
                containerHeight: containerHeight
            )
        )
    }
}
