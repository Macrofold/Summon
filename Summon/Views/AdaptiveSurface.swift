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
struct OpticalBackdropBlurRepresentable: NSViewRepresentable {
    let spec: BackdropBlurOpticalSpec
    var cornerRadius: CGFloat = 0

    init(spec: BackdropBlurOpticalSpec, cornerRadius: CGFloat = 0) {
        self.spec = spec
        self.cornerRadius = cornerRadius
    }

    init(style: BackdropBlurStyle, intensity: Double, isDark: Bool, cornerRadius: CGFloat = 0) {
        self.spec = BackdropBlurOpticalSpec.resolve(style: style, intensity: intensity, isDark: isDark)
        self.cornerRadius = cornerRadius
    }

    func makeNSView(context: Context) -> OpticalBackdropBlurNSView {
        let view = OpticalBackdropBlurNSView()
        view.configure(spec: spec, cornerRadius: cornerRadius)
        return view
    }

    func updateNSView(_ nsView: OpticalBackdropBlurNSView, context: Context) {
        nsView.configure(spec: spec, cornerRadius: cornerRadius)
    }

    final class OpticalBackdropBlurNSView: NSVisualEffectView {
        private var targetRadius: CGFloat = 14.0
        private var targetSaturation: CGFloat = 1.04
        private var appliedCornerRadius: CGFloat = 0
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

        private var hasStrippedAppKitFill: Bool = false

        private func setupBase() {
            wantsLayer = true
            layerUsesCoreImageFilters = false
            blendingMode = .behindWindow
            state = .active
            material = .hudWindow
            maskImage = nil
            // Keep hidden until AppKit's internal `fill`/`tone`/`Chameleon` sublayers are stripped
            // so newly mounted standalone blur surfaces (e.g. Spatial Zones) never flash dark HUD tint for 1 frame.
            alphaValue = 0.0
        }

        func configure(spec: BackdropBlurOpticalSpec, cornerRadius: CGFloat = 0) {
            let changed = abs(targetRadius - spec.blurRadius) > 0.01 || abs(targetSaturation - spec.saturation) > 0.005
            targetRadius = spec.blurRadius
            targetSaturation = spec.saturation
            appliedCornerRadius = cornerRadius
            if blendingMode != .behindWindow { blendingMode = .behindWindow }
            if state != .active { state = .active }
            if material != .hudWindow { material = .hudWindow }
            syncCornerMask()
            if changed || lastAppliedBackdropId == nil {
                applyOpticalParameters(force: changed)
            }
        }

        private func syncCornerMask() {
            guard let rootLayer = layer else { return }
            let shouldMask = appliedCornerRadius > 0
            if rootLayer.cornerRadius != appliedCornerRadius || rootLayer.masksToBounds != shouldMask {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                rootLayer.cornerRadius = appliedCornerRadius
                rootLayer.cornerCurve = .continuous
                rootLayer.masksToBounds = shouldMask
                CATransaction.commit()
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncCornerMask()
            applyOpticalParameters(force: true)
            if layer?.sublayers == nil {
                // AppKit builds its internal material sublayers when the window first attaches to WindowServer
                DispatchQueue.main.async { [weak self] in
                    self?.syncCornerMask()
                    self?.applyOpticalParameters(force: true)
                }
            }
        }

        override func updateLayer() {
            super.updateLayer()
            syncCornerMask()
            // AppKit may reset fill/tone/backdrop defaults during appearance or state updates; re-assert cleanly
            applyOpticalParameters(force: true)
        }

        override func layout() {
            super.layout()
            syncCornerMask()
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
            if !hasStrippedAppKitFill {
                hasStrippedAppKitFill = true
                alphaValue = 1.0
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
    var cardId: UUID? = nil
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
        let targetProfileId = cardId.flatMap { store.cardsById[$0]?.profileId } ?? store.activeProfileId
        let profileTheme = store.themeSettings(forProfileId: targetProfileId)
        let resolved = store.resolvedAppTheme(forProfileId: targetProfileId).resolve(
            for: scheme,
            surfaceOverride: profileTheme.surfaceEffect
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
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    func body(content: Content) -> some View {
        let radius = customCornerRadius ?? theme.traits.controlCornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let material = theme.effectiveMaterialStyle
        let useTranslucentGlass = !reduceTransparency && material.usesFrostedBackdrop
        let shadowRadius: CGFloat = material == .cleanFlat ? 14 : (useTranslucentGlass ? 12 : 10)
        let shadowY: CGFloat = material == .cleanFlat ? 6 : 4
        let shadowOpacity: Double = material == .cleanFlat
            ? (theme.isDark ? 0.42 : 0.14)
            : (useTranslucentGlass ? (theme.isDark ? 0.32 : 0.10) : (theme.isDark ? 0.30 : 0.08))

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
            .shadow(color: Color.black.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: shadowY)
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
                material == .cleanFlat ? theme.panelSurface : theme.panelHeader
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
    var isFocused: Bool = false
    /// Static per-callsite flag: set `false` on panels hosting live AppKit `TerminalView`/`NSTextView` subviews
    /// whose top headers round themselves, avoiding SwiftUI `CAShapeLayer` masks over `NSView`s.
    var clipContent: Bool = true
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
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let bgColor = ColorPalette.color(fromHex: backgroundHex)
        let isCardDark = ColorPalette.relativeLuminance(ofHex: backgroundHex) < 0.35
        let material = theme.effectiveMaterialStyle
        let useTranslucentGlass = !reduceTransparency && material.usesFrostedBackdrop
        let usePointerSheen = material.supportsPointerSheen && !reduceMotion && !reduceTransparency

        // Cards sit over the full-screen BackdropBlurLayer & frosted Spatial Zones. Avoiding per-card
        // NSVisualEffectView eliminates N separate WindowServer GPU backdrop-blur passes during open/close,
        // and placing the shadow on the simple RoundedRectangle background enables hardware path shadows
        // instead of offscreen alpha-rasterizing every card's text/icons/terminals twice per frame!
        let fillOpacity: Double = {
            guard useTranslucentGlass else { return 1.0 }
            switch material {
            case .clearGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.56 : 0.62)
                    : (isCardDark ? 0.68 : 0.72)
            case .frostedGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.76 : 0.80)
                    : (isCardDark ? 0.82 : 0.86)
            case .luminousGlass, .prismGlass:
                return hasActiveWindowBackdropBlur
                    ? (isCardDark ? 0.84 : 0.88)
                    : (isCardDark ? 0.86 : 0.90)
            default:
                return 1.0
            }
        }()

        // Avoid wrapping `content` in SwiftUI `.clipShape(shape)` so embedded AppKit `LocalProcessTerminalView`
        // subviews (and their 60 Hz blinking `CaretView` layer) never sit inside an offscreen `CAShapeLayer` mask.
        content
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
    func applyAppTheme(store: CanvasStore, cardId: UUID? = nil) -> some View {
        modifier(AppThemeEnvironmentModifier(store: store, cardId: cardId))
    }

    func adaptiveGlassControl(cornerRadius: CGFloat? = nil) -> some View {
        modifier(AdaptiveGlassControlModifier(customCornerRadius: cornerRadius))
    }

    func contentPanelSurface(
        cornerRadius: CGFloat? = nil,
        elevation: CGFloat = 18,
        isFocused: Bool = false,
        clipContent: Bool = true
    ) -> some View {
        modifier(
            ContentPanelSurfaceModifier(
                customCornerRadius: cornerRadius,
                elevation: elevation,
                isFocused: isFocused,
                clipContent: clipContent
            )
        )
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
    func summonTooltip(_ title: String, subtitle: String? = nil, tags: [String] = []) -> some View {
        modifier(SummonInstantTooltipModifier(title: title, subtitle: subtitle, tags: tags))
    }
}

// MARK: - Universal Instant (`0 ms`) Styled UI Tooltip System

public struct SummonTooltipPayload: Equatable {
    public let id: UUID
    public let title: String
    public let subtitle: String?
    public let tags: [String]
    public let anchorRect: CGRect
}

@MainActor
@Observable
public final class SummonTooltipManager {
    public var activeTooltip: SummonTooltipPayload?

    public init() {}

    public func show(id: UUID, title: String, subtitle: String? = nil, tags: [String] = [], anchorRect: CGRect) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, anchorRect.width > 0, anchorRect.height > 0 else { return }
        let cleanedTags = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        activeTooltip = SummonTooltipPayload(
            id: id,
            title: trimmed,
            subtitle: subtitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? subtitle : nil,
            tags: cleanedTags,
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
    let tags: [String]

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
                    manager.show(id: token, title: title, subtitle: subtitle, tags: tags, anchorRect: rect)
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

/// Strokes only the two angled sides of the tooltip caret so no seam line cuts across its base.
private struct SummonTooltipCaretEdgesShape: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        return path
    }
}

/// Sizes a child to its natural width up to `maxWidth` while computing its true wrapped height.
/// Unlike `.frame(maxWidth:)` + `.fixedSize(horizontal: true, vertical: true)`, this never measures
/// single-line unwrapped height and guarantees multiline tooltip text stays strictly inside its background.
struct MaxWidthWrappingLayout: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let cap = max(40, min(maxWidth, proposal.width ?? maxWidth))
        let fitting = subview.sizeThatFits(ProposedViewSize(width: cap, height: nil))
        return CGSize(width: min(cap, ceil(fitting.width)), height: ceil(fitting.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

/// Caps a child's proposed height at `maxHeight` while sizing strictly to the child's actual fitted height
/// (preventing `.frame(maxHeight:)` from stretching popovers into empty top/bottom whitespace).
struct MaxHeightFittingLayout: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let cappedHeight = max(80, min(maxHeight, proposal.height ?? maxHeight))
        let fitting = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: cappedHeight))
        return CGSize(width: ceil(fitting.width), height: min(cappedHeight, ceil(fitting.height)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

/// Compact wrapping flow layout for subtle tag chips inside tooltips so tags never clip horizontally.
private struct TooltipWrappingTagsLayout: Layout {
    let spacing: CGFloat
    let rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxW {
                currentX = 0
                currentY += rowHeight + rowSpacing
                rowHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: ceil(maxUsedWidth), height: ceil(currentY + rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX, currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + rowSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), anchor: .topLeading, proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Shared styled tooltip bubble card reused by both `SummonTooltipOverlayHost` and desktop pinned-card tooltips.
/// Follows Lumen's crisp dark hover tip (`tip-bg` `#0E0F12`, `tip-ink` `#FFFFFF`, `8 px` radius).
struct SummonTooltipBubbleContent: View {
    let title: String
    let subtitle: String?
    var tags: [String] = []
    let maxWidth: CGFloat
    var includeShadow: Bool = true
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
        let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.14)

        MaxWidthWrappingLayout(maxWidth: maxWidth) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(LumenTokens.tipInkLight)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(LumenFontRegistry.uiFont(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.80))
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                }

                if !tags.isEmpty {
                    TooltipWrappingTagsLayout(spacing: 4, rowSpacing: 4) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.86))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.white.opacity(0.11))
                                )
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tipBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(tipBorder, lineWidth: 1)
        )
        .shadow(
            color: includeShadow ? Color.black.opacity(theme.isDark ? 0.52 : 0.28) : .clear,
            radius: includeShadow ? 14 : 0,
            y: includeShadow ? 6 : 0
        )
    }
}

private struct SummonTooltipMeasurement: Equatable {
    let tipId: UUID?
    let size: CGSize
}

private struct SummonTooltipMeasuredSizeKey: PreferenceKey {
    static var defaultValue: SummonTooltipMeasurement {
        SummonTooltipMeasurement(tipId: nil, size: CGSize(width: 180, height: 36))
    }
    static func reduce(value: inout SummonTooltipMeasurement, nextValue: () -> SummonTooltipMeasurement) {
        value = nextValue()
    }
}

/// Topmost non-hit-testing overlay rendering instant (`0 ms`) theme-styled tooltips cleanly above every
/// window, modal, and scroll view without ever clipping or overflowing.
struct SummonTooltipOverlayHost: View {
    let manager: SummonTooltipManager
    let containerSize: CGSize

    @State private var bubbleSize: CGSize = CGSize(width: 180, height: 36)
    @State private var measuredTipId: UUID? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        if let tip = manager.activeTooltip, containerSize.width > 0, containerSize.height > 0 {
            let gap: CGFloat = 7
            let caretW: CGFloat = 10
            let caretH: CGFloat = 5
            let maxW = min(304, max(180, containerSize.width - 24))
            let isMeasured = (measuredTipId == tip.id)
            let measuredW = isMeasured ? min(maxW, max(64, bubbleSize.width)) : min(maxW, 220)
            let measuredH = isMeasured ? max(28, bubbleSize.height) : 48

            // Prefer showing above the control; flip cleanly below if near the top edge.
            let fitsAbove = (tip.anchorRect.minY - measuredH - gap) >= 10
            let fitsBelow = (tip.anchorRect.maxY + gap + measuredH) <= (containerSize.height - 10)
            let placeBelow = !fitsAbove && fitsBelow
            let rawX = tip.anchorRect.midX - measuredW / 2
            let clampedX = max(10, min(containerSize.width - measuredW - 10, rawX))
            let caretX = max(14, min(measuredW - 14, tip.anchorRect.midX - clampedX))
            let yPos = placeBelow
                ? min(containerSize.height - measuredH - 10, tip.anchorRect.maxY + gap)
                : max(10, min(containerSize.height - measuredH - 10, tip.anchorRect.minY - measuredH - gap))

            let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
            let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.14)

            VStack(alignment: .leading, spacing: 0) {
                if placeBelow {
                    SummonTooltipCaretShape(pointsDown: false)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretEdgesShape(pointsDown: false).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: 1)
                        .zIndex(1)
                }

                SummonTooltipBubbleContent(
                    title: tip.title,
                    subtitle: tip.subtitle,
                    tags: tip.tags,
                    maxWidth: maxW,
                    includeShadow: true
                )

                if !placeBelow {
                    SummonTooltipCaretShape(pointsDown: true)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretEdgesShape(pointsDown: true).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: -1)
                        .zIndex(1)
                }
            }
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: SummonTooltipMeasuredSizeKey.self,
                        value: SummonTooltipMeasurement(tipId: tip.id, size: geo.size)
                    )
                }
            )
            .onPreferenceChange(SummonTooltipMeasuredSizeKey.self) { measurement in
                guard measurement.tipId == tip.id else { return }
                if measuredTipId != tip.id || bubbleSize != measurement.size {
                    measuredTipId = tip.id
                    bubbleSize = measurement.size
                }
            }
            .opacity(isMeasured ? 1 : 0)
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

