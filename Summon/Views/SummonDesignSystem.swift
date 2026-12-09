import SwiftUI
import AppKit
import CoreText
import QuartzCore

// MARK: - Lumen Bundled Font Registry & Typography Helpers

/// Registers the bundled SIL OFL 1.1 Lumen fonts once per process (supplementing `ATSApplicationFontsPath`)
/// so both the main app and unit-test harnesses resolve custom display, body, mono, and wordmark typefaces cleanly.
@MainActor
public enum LumenFontRegistry {
    private static var hasRegistered = false
    private static var availabilityCache: [String: Bool] = [:]

    public static func registerBundledFontsIfNeeded() {
        guard !hasRegistered else { return }
        hasRegistered = true

        // Fast path: macOS automatically loads `Resources/Fonts` via `Info.plist` `ATSApplicationFontsPath`.
        // Skip synchronous directory enumeration and CoreText registration on cold launch when already active.
        if NSFont(name: "Geist", size: 13) != nil && NSFont(name: "Cinzel-SemiBold", size: 13) != nil {
            availabilityCache["Geist"] = true
            availabilityCache["Cinzel-SemiBold"] = true
            return
        }

        let candidateDirs: [URL] = {
            var dirs: [URL] = []
            if let resURL = Bundle.main.resourceURL {
                dirs.append(resURL.appendingPathComponent("Fonts", isDirectory: true))
            }
            #if DEBUG
            let sourceFallback = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/Fonts", isDirectory: true)
            dirs.append(sourceFallback)
            #endif
            return dirs
        }()

        for dir in candidateDirs where FileManager.default.fileExists(atPath: dir.path) {
            guard let files = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil
            ) else { continue }
            for file in files where file.pathExtension.lowercased() == "ttf" {
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            }
            break
        }
    }

    static func isFontAvailable(_ name: String) -> Bool {
        if let hit = availabilityCache[name] { return hit }
        registerBundledFontsIfNeeded()
        let available = NSFont(name: name, size: 13) != nil
        availabilityCache[name] = available
        return available
    }

    static func displayFont(size: CGFloat, traits: ThemeStyleTraits, weight: Font.Weight? = nil) -> Font {
        registerBundledFontsIfNeeded()
        if let custom = traits.customTitleFontName, isFontAvailable(custom) {
            if custom == "Geist" || custom == "Newsreader 16pt 18pt" || custom == "Nunito ExtraLight" {
                return .custom(custom, size: size).weight(weight ?? traits.swiftUITitleWeight)
            }
            return .custom(custom, size: size)
        }
        return .system(size: size, weight: weight ?? traits.swiftUITitleWeight, design: traits.titleFont.swiftUIDesign)
    }

    static func bodyFont(size: CGFloat, traits: ThemeStyleTraits, weight: Font.Weight = .regular) -> Font {
        registerBundledFontsIfNeeded()
        if let custom = traits.customBodyFontName, isFontAvailable(custom) {
            return .custom(custom, size: size).weight(weight)
        }
        if isFontAvailable("Geist") && traits.bodyFont == .system {
            return .custom("Geist", size: size).weight(weight)
        }
        return .system(size: size, weight: weight, design: traits.bodyFont.swiftUIDesign)
    }

    static func uiFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        registerBundledFontsIfNeeded()
        if isFontAvailable("Geist") {
            return .custom("Geist", size: size).weight(weight)
        }
        return .system(size: size, weight: weight)
    }

    static func monoFont(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        registerBundledFontsIfNeeded()
        if isFontAvailable("Geist Mono") {
            return .custom("Geist Mono", size: size).weight(weight)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    static func wordmarkFont(size: CGFloat = 18) -> Font {
        registerBundledFontsIfNeeded()
        if isFontAvailable("SpaceGroteskLight-SemiBold") {
            return .custom("SpaceGroteskLight-SemiBold", size: size)
        }
        return .system(size: size, weight: .semibold)
    }

    static func nsBodyFont(size: CGFloat, traits: ThemeStyleTraits = ThemeCatalog.lumen.traits) -> NSFont {
        registerBundledFontsIfNeeded()
        if let custom = traits.customBodyFontName, let font = NSFont(name: custom, size: size) {
            return font
        }
        if let geist = NSFont(name: "Geist", size: size) {
            return geist
        }
        return NSFont.systemFont(ofSize: size, weight: .regular)
    }
}

// MARK: - Lumen Foil & Spacing Tokens

enum LumenTokens {
    static let spaceCard: CGFloat = 12
    static let spaceStack: CGFloat = 8
    static let spaceRow: CGFloat = 6
    static let spaceList: CGFloat = 5
    static let radiusWell: CGFloat = 6
    static let radiusChip: CGFloat = 5
    static let radiusControl: CGFloat = 8
    static let radiusHud: CGFloat = 12

    /// Exact 6-stop Lumen foil edge spectrum (`tokens.json`: `foil-1`..`foil-6`).
    static let foilEdgeColors: [Color] = [
        ColorPalette.color(fromHex: "#BFE6EE"),
        ColorPalette.color(fromHex: "#C3C7F0"),
        ColorPalette.color(fromHex: "#F2C9E6"),
        ColorPalette.color(fromHex: "#F5E0B4"),
        ColorPalette.color(fromHex: "#C4ECDA"),
        ColorPalette.color(fromHex: "#BCD0F4"),
        ColorPalette.color(fromHex: "#BFE6EE")
    ]

    /// Brighter foil spectrum for active surfaces (`foilhot-1`..`foilhot-6`).
    static let foilHotColors: [Color] = [
        ColorPalette.color(fromHex: "#9FE3F0"),
        ColorPalette.color(fromHex: "#A9B0F5"),
        ColorPalette.color(fromHex: "#F3A9DC"),
        ColorPalette.color(fromHex: "#F8DC96"),
        ColorPalette.color(fromHex: "#A3EFC9"),
        ColorPalette.color(fromHex: "#9FC0F7"),
        ColorPalette.color(fromHex: "#9FE3F0")
    ]

    /// Terminal block tokens (`tokens.json`: `term-*`).
    static let termBg = ColorPalette.color(fromHex: "#0E1116")
    static let termText = ColorPalette.color(fromHex: "#B9C4CE")
    static let termCmd = ColorPalette.color(fromHex: "#FFFFFF")
    static let termRun = ColorPalette.color(fromHex: "#2BD67B")
    static let termOnRun = ColorPalette.color(fromHex: "#06210F")
    static let termVar = ColorPalette.color(fromHex: "#FFD866")

    /// Hover tooltip / caption callout tokens (`tokens.json`: `tip-*`).
    static let tipBgLight = ColorPalette.color(fromHex: "#0E0F12")
    static let tipInkLight = ColorPalette.color(fromHex: "#FFFFFF")
}

// MARK: - Zero-Re-Render GPU Mouse-Cursor-Follow Sheen (CALayer NSViewRepresentable)

/// Passive zero-hit-test AppKit layer that renders a subtle radial specular (or iridescent prism) sheen
/// tracking the mouse cursor across gradient/glass card backgrounds (`clearGlass`, `frostedGlass`,
/// `luminousGlass`, `prismGlass`, `industrialMatte`).
///
/// Updates Core Animation `CAGradientLayer` directly inside `mouseMoved(with:)` so moving the pointer
/// triggers ZERO SwiftUI state updates, ZERO view-body invalidations, and ZERO hit-testing interference
/// with buttons, drag overlays, terminals, or WebViews. Automatically disabled during active drag/resize
/// and when macOS Reduce Motion is enabled.
struct PointerSheenOverlayView: NSViewRepresentable {
    enum Mode: Equatable {
        case specular
        case prismFoil
    }

    let isEnabled: Bool
    let isDarkSurface: Bool
    let cornerRadius: CGFloat
    let mode: Mode
    var accentNSColor: NSColor? = nil

    func makeNSView(context: Context) -> PointerSheenNSView {
        let view = PointerSheenNSView()
        view.configure(
            isEnabled: isEnabled,
            isDarkSurface: isDarkSurface,
            cornerRadius: cornerRadius,
            mode: mode,
            accentNSColor: accentNSColor
        )
        return view
    }

    func updateNSView(_ nsView: PointerSheenNSView, context: Context) {
        nsView.configure(
            isEnabled: isEnabled,
            isDarkSurface: isDarkSurface,
            cornerRadius: cornerRadius,
            mode: mode,
            accentNSColor: accentNSColor
        )
    }

    final class PointerSheenNSView: NSView {
        private let sheenLayer = CAGradientLayer()
        private let secondaryTintLayer = CAGradientLayer()
        private var trackingArea: NSTrackingArea?
        private var sheenEnabled: Bool = false
        private var isDarkSurface: Bool = false
        private var sheenMode: Mode = .specular
        private var accentColor: NSColor?
        private var pointerActive: Bool = false
        private var currentNormalizedPoint: CGPoint = CGPoint(x: 0.25, y: 0.2)

        override var isFlipped: Bool { true }

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            setupLayers()
        }

        required init?(coder: NSCoder) {
            super.init(coder: coder)
            setupLayers()
        }

        private func setupLayers() {
            wantsLayer = true
            layer?.masksToBounds = true

            sheenLayer.type = .radial
            sheenLayer.opacity = 0.0
            sheenLayer.startPoint = CGPoint(x: 0.25, y: 0.2)
            sheenLayer.endPoint = CGPoint(x: 0.85, y: 0.85)
            layer?.addSublayer(sheenLayer)

            secondaryTintLayer.type = .radial
            secondaryTintLayer.opacity = 0.0
            secondaryTintLayer.startPoint = CGPoint(x: 0.75, y: 0.8)
            secondaryTintLayer.endPoint = CGPoint(x: 1.35, y: 1.4)
            layer?.addSublayer(secondaryTintLayer)
        }

        /// Never intercepts mouse clicks, drags, scrolls, or cursor rects.
        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        func configure(
            isEnabled: Bool,
            isDarkSurface: Bool,
            cornerRadius: CGFloat,
            mode: Mode,
            accentNSColor: NSColor?
        ) {
            let needsPaletteRefresh = (self.isDarkSurface != isDarkSurface)
                || (self.sheenMode != mode)
                || (self.accentColor != accentNSColor)

            let wasEnabled = self.sheenEnabled
            self.sheenEnabled = isEnabled
            self.isDarkSurface = isDarkSurface
            self.sheenMode = mode
            self.accentColor = accentNSColor

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.cornerRadius = cornerRadius
            layer?.cornerCurve = .continuous
            if needsPaletteRefresh || sheenLayer.colors == nil {
                applySheenPalette()
            }
            if !isEnabled {
                pointerActive = false
                sheenLayer.opacity = 0.0
                secondaryTintLayer.opacity = 0.0
            }
            CATransaction.commit()

            if wasEnabled != isEnabled {
                syncTrackingArea()
            }
        }

        private func applySheenPalette() {
            switch sheenMode {
            case .specular:
                let peakAlpha: CGFloat = isDarkSurface ? 0.14 : 0.42
                let midAlpha: CGFloat = isDarkSurface ? 0.05 : 0.14
                sheenLayer.colors = [
                    NSColor.white.withAlphaComponent(peakAlpha).cgColor,
                    NSColor.white.withAlphaComponent(midAlpha).cgColor,
                    NSColor.white.withAlphaComponent(0.0).cgColor
                ]
                sheenLayer.locations = [0.0, 0.42, 1.0]

                let tint = (accentColor ?? NSColor.white).withAlphaComponent(isDarkSurface ? 0.08 : 0.06)
                secondaryTintLayer.colors = [
                    tint.cgColor,
                    tint.withAlphaComponent(0.0).cgColor
                ]
                secondaryTintLayer.locations = [0.0, 1.0]

            case .prismFoil:
                let alpha: CGFloat = isDarkSurface ? 0.22 : 0.30
                sheenLayer.colors = [
                    NSColor(srgbRed: 0.75, green: 0.90, blue: 0.93, alpha: alpha).cgColor,
                    NSColor(srgbRed: 0.95, green: 0.79, blue: 0.90, alpha: alpha * 0.72).cgColor,
                    NSColor(srgbRed: 0.76, green: 0.78, blue: 0.94, alpha: alpha * 0.35).cgColor,
                    NSColor.clear.cgColor
                ]
                sheenLayer.locations = [0.0, 0.36, 0.72, 1.0]

                secondaryTintLayer.colors = [
                    NSColor(srgbRed: 0.96, green: 0.88, blue: 0.71, alpha: alpha * 0.65).cgColor,
                    NSColor.clear.cgColor
                ]
                secondaryTintLayer.locations = [0.0, 1.0]
            }
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sheenLayer.frame = bounds
            secondaryTintLayer.frame = bounds
            CATransaction.commit()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil {
                if let existing = trackingArea {
                    removeTrackingArea(existing)
                    trackingArea = nil
                }
                pointerActive = false
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                sheenLayer.opacity = 0.0
                secondaryTintLayer.opacity = 0.0
                CATransaction.commit()
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncTrackingArea()
        }

        private func syncTrackingArea() {
            if let existing = trackingArea {
                removeTrackingArea(existing)
                trackingArea = nil
            }
            guard sheenEnabled, window != nil else { return }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            syncTrackingArea()
        }

        override func mouseEntered(with event: NSEvent) {
            guard sheenEnabled, (window?.alphaValue ?? 0) > 0.01 else { return }
            pointerActive = true
            updateSheenPosition(with: event, animateFadeIn: true)
        }

        override func mouseMoved(with event: NSEvent) {
            guard sheenEnabled, (window?.alphaValue ?? 0) > 0.01 else { return }
            let needsFadeIn = !pointerActive
            if needsFadeIn { pointerActive = true }
            updateSheenPosition(with: event, animateFadeIn: needsFadeIn)
        }

        override func mouseExited(with event: NSEvent) {
            pointerActive = false
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.22)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            sheenLayer.opacity = 0.0
            secondaryTintLayer.opacity = 0.0
            CATransaction.commit()
        }

        private func updateSheenPosition(with event: NSEvent, animateFadeIn: Bool) {
            guard bounds.width > 4, bounds.height > 4 else { return }
            let local = convert(event.locationInWindow, from: nil)
            let nx = max(-0.1, min(1.1, local.x / bounds.width))
            let ny = max(-0.1, min(1.1, local.y / bounds.height))
            currentNormalizedPoint = CGPoint(x: nx, y: ny)

            // Proportional circular radii match physical radial light across narrow, square, and wide cards
            let pixelRadius = min(max(bounds.width, bounds.height) * 0.55, 220)
            let radiusX = pixelRadius / bounds.width
            let radiusY = pixelRadius / bounds.height

            // Zero-allocation 120 Hz position tracking (no implicit CABasicAnimation per mouse pixel)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sheenLayer.startPoint = currentNormalizedPoint
            sheenLayer.endPoint = CGPoint(x: nx + radiusX, y: ny + radiusY)
            secondaryTintLayer.startPoint = CGPoint(x: nx + radiusX * 0.16, y: ny + radiusY * 0.16)
            secondaryTintLayer.endPoint = CGPoint(x: nx + radiusX * 1.15, y: ny + radiusY * 1.15)
            CATransaction.commit()

            if animateFadeIn {
                CATransaction.begin()
                CATransaction.setAnimationDuration(0.14)
                CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
                sheenLayer.opacity = 1.0
                secondaryTintLayer.opacity = 0.85
                CATransaction.commit()
            }
        }
    }
}

// MARK: - Summon Foil-Key Brand Mark, Wordmark & Tactile Keycaps

/// Exact vector glyph for the official Summon foil-key logo: caret (⌃ Control) over tray (␣ Space).
struct SummonFoilKeyGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var path = Path()
        // Caret: M7.5 10.5 L12 6 L16.5 10.5
        path.move(to: CGPoint(x: rect.minX + 7.5 * sx, y: rect.minY + 10.5 * sy))
        path.addLine(to: CGPoint(x: rect.minX + 12.0 * sx, y: rect.minY + 6.0 * sy))
        path.addLine(to: CGPoint(x: rect.minX + 16.5 * sx, y: rect.minY + 10.5 * sy))
        // Tray: M5 14 v4 h14 v-4
        path.move(to: CGPoint(x: rect.minX + 5.0 * sx, y: rect.minY + 14.0 * sy))
        path.addLine(to: CGPoint(x: rect.minX + 5.0 * sx, y: rect.minY + 18.0 * sy))
        path.addLine(to: CGPoint(x: rect.minX + 19.0 * sx, y: rect.minY + 18.0 * sy))
        path.addLine(to: CGPoint(x: rect.minX + 19.0 * sx, y: rect.minY + 14.0 * sy))
        return path
    }
}

/// Official Summon keycap brand mark with subtle pointer-reactive foil drop edge.
struct SummonLogoKeyMark: View {
    var size: CGFloat = 22
    var showFoilEdge: Bool = true
    @State private var isHovering = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let faceRadius = max(4, size * 0.27)
        let edgeDrop: CGFloat = showFoilEdge ? max(2, round(size * 0.14)) : 0
        let keyFace = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : Color.white
        let keyLine = theme.isDark ? ColorPalette.color(fromHex: "#343946") : ColorPalette.color(fromHex: "#E1E3E8")
        let keyInk = theme.isDark ? ColorPalette.color(fromHex: "#F4F5F7") : ColorPalette.color(fromHex: "#0E0F12")

        ZStack(alignment: .top) {
            if showFoilEdge {
                RoundedRectangle(cornerRadius: faceRadius + 1, style: .continuous)
                    .fill(
                        AngularGradient(
                            colors: LumenTokens.foilEdgeColors,
                            center: .center,
                            angle: .degrees(isHovering && !reduceMotion ? 245 : 200)
                        )
                    )
                    .saturation(isHovering ? 1.45 : 0.45)
                    .frame(width: size, height: size + edgeDrop)
            }

            RoundedRectangle(cornerRadius: faceRadius, style: .continuous)
                .fill(keyFace)
                .overlay(
                    RoundedRectangle(cornerRadius: faceRadius, style: .continuous)
                        .strokeBorder(keyLine, lineWidth: 1)
                )
                .overlay(
                    SummonFoilKeyGlyph()
                        .stroke(keyInk, style: StrokeStyle(lineWidth: max(1.3, size * 0.085), lineCap: .round, lineJoin: .round))
                        .padding(size * 0.16)
                )
                .frame(width: size, height: size)
                .offset(y: (isHovering && showFoilEdge && !reduceMotion) ? min(1.5, edgeDrop * 0.5) : 0)
        }
        .frame(width: size, height: size + edgeDrop)
        .onHover { isHovering = $0 }
    }
}

/// Official Summon lockup: foil-key mark + lowercase `summon` Space Grotesk SemiBold wordmark.
struct SummonBrandLockupView: View {
    var markSize: CGFloat = 24
    var wordmarkSize: CGFloat = 18
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            SummonLogoKeyMark(size: markSize, showFoilEdge: true)
            Text("summon")
                .font(LumenFontRegistry.wordmarkFont(size: wordmarkSize))
                .tracking(-0.03 * wordmarkSize)
                .foregroundStyle(theme.textPrimary)
        }
    }
}

/// Tactile Lumen shortcut keycap (`#FFFFFF` face, `#E1E3E8` border, subtle foil drop edge).
struct SummonKeycapView: View {
    let label: String
    var height: CGFloat = 22
    var showFoilEdge: Bool = false
    @State private var isHovering = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let faceRadius: CGFloat = max(4, min(8, height * 0.28))
        let drop: CGFloat = showFoilEdge ? 3 : 1.5
        let faceBg = theme.isDark ? ColorPalette.color(fromHex: "#232730") : Color.white
        let faceLine = theme.isDark ? ColorPalette.color(fromHex: "#363B48") : ColorPalette.color(fromHex: "#E1E3E8")
        let faceInk = theme.isDark ? ColorPalette.color(fromHex: "#F4F5F7") : ColorPalette.color(fromHex: "#0E0F12")

        ZStack(alignment: .top) {
            if showFoilEdge {
                RoundedRectangle(cornerRadius: faceRadius + 1, style: .continuous)
                    .fill(
                        AngularGradient(
                            colors: LumenTokens.foilEdgeColors,
                            center: .center,
                            angle: .degrees(isHovering && !reduceMotion ? 245 : 200)
                        )
                    )
                    .saturation(isHovering ? 1.5 : 0.42)
                    .frame(height: height + drop)
            } else {
                RoundedRectangle(cornerRadius: faceRadius, style: .continuous)
                    .fill(faceLine)
                    .frame(height: height + drop)
            }

            Text(label)
                .font(LumenFontRegistry.monoFont(size: max(9.5, height * 0.46), weight: .medium))
                .foregroundStyle(faceInk)
                .padding(.horizontal, max(6, height * 0.34))
                .frame(height: height)
                .background(
                    RoundedRectangle(cornerRadius: faceRadius, style: .continuous)
                        .fill(faceBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: faceRadius, style: .continuous)
                        .strokeBorder(faceLine, lineWidth: 1)
                )
                .offset(y: (isHovering && showFoilEdge && !reduceMotion) ? 1.5 : 0)
        }
        .fixedSize()
        .onHover { isHovering = $0 }
    }
}

// MARK: - Lumen Card-Type Inline Stroke Icon

/// Crisp 24px-grid inline stroke glyph for each Summon card type matching the Lumen Design System `TypeIcons`.
struct LumenCardTypeIcon: View {
    let cardType: CardType
    var size: CGFloat = 13.5
    var color: Color? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let strokeColor = color ?? theme.iconAccent
        Image(systemName: sfSymbolName)
            .font(.system(size: size * 0.88, weight: .medium))
            .foregroundStyle(strokeColor)
            .frame(width: size + 1, height: size + 1)
    }

    private var sfSymbolName: String {
        switch cardType {
        case .snippet: return "doc.on.doc"
        case .terminal: return "chevron.left.forwardslash.chevron.right"
        case .browser: return "globe"
        case .checklist: return "checkmark.square"
        case .scratchpad: return "square.and.pencil"
        case .fileBoard: return "folder"
        case .launcher: return "bolt"
        case .macro: return "arrow.right.circle"
        case .aiTask: return "sparkles"
        case .aiChat: return "bubble.left.and.text.bubble.right"
        }
    }
}

// MARK: - Lumen Button Styles

/// Primary filled action button (`--accent` fill, `--onaccent` ink, crisp control/theme radius).
struct SummonPrimaryButtonStyle: ButtonStyle {
    var compact: Bool = false
    var useThemeRadius: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let radius = useThemeRadius ? theme.traits.cardCornerRadius : theme.traits.controlCornerRadius
        configuration.label
            .font(LumenFontRegistry.uiFont(size: compact ? 11.5 : 12.5, weight: .semibold))
            .foregroundStyle(theme.accentText)
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.accent.opacity(configuration.isPressed ? 0.84 : (isEnabled ? 1.0 : 0.42)))
            )
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Secondary hairline button (`--card`/`--tint` surface, `1 px` `--line` hairline border, `--ink` text).
struct SummonSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let radius = theme.traits.controlCornerRadius
        configuration.label
            .font(LumenFontRegistry.uiFont(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(theme.textPrimary.opacity(isEnabled ? 1.0 : 0.45))
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(configuration.isPressed ? theme.subtleFill : theme.panelSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(configuration.isPressed ? theme.strongBorder : theme.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Quiet icon/ghost button (`28×28` or `24×24`, `8 px` radius, `--tint` hover fill).
struct SummonGhostIconButtonStyle: ButtonStyle {
    var size: CGFloat = 28
    var isActive: Bool = false
    @State private var isHovering = false
    @Environment(\.resolvedTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let radius = min(8, theme.traits.controlCornerRadius)
        configuration.label
            .foregroundStyle(isActive ? theme.iconAccent : (isHovering ? theme.textPrimary : theme.textSecondary))
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        isActive
                            ? theme.iconAccent.opacity(theme.isDark ? 0.18 : 0.12)
                            : (configuration.isPressed || isHovering ? theme.subtleFill : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(isActive ? theme.iconAccent.opacity(0.35) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .onHover { isHovering = $0 }
    }
}

/// Hairline destructive button preserving WCAG AA legibility in Light and Dark modes.
struct SummonDestructiveButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let radius = theme.traits.controlCornerRadius
        let dangerFg = theme.isDark ? ColorPalette.color(fromHex: "#F87171") : ColorPalette.color(fromHex: "#B91C1C")
        let dangerBg = Color.red.opacity(configuration.isPressed ? 0.18 : (theme.isDark ? 0.12 : 0.07))
        let dangerBorder = Color.red.opacity(theme.isDark ? 0.36 : 0.28)
        configuration.label
            .font(LumenFontRegistry.uiFont(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(dangerFg.opacity(isEnabled ? 1.0 : 0.45))
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(dangerBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(dangerBorder, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Lumen Structural Building Blocks (Eyebrows, Section Cards, Dashed Advanced Wells, Inputs, Pills)

/// Uppercase monospace section / card-type eyebrow (`10.5 pt`, `+0.07em` tracking, muted ink).
struct SummonMonoEyebrow: View {
    let text: String
    var color: Color? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        Text(text.uppercased())
            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
            .tracking(0.75)
            .foregroundStyle(color ?? theme.textSecondary)
    }
}

/// Rounded hairline status tag (`radius-pill`, `9.5 pt` mono uppercase — `PINNED`, `LOCKED`, `SAVED`, etc.).
struct SummonTagPill: View {
    let text: String
    var icon: String? = nil
    var tintColor: Color? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let fg = tintColor ?? theme.textSecondary
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .semibold))
            }
            Text(text.uppercased())
                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                .tracking(0.5)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(tintColor != nil ? fg.opacity(theme.isDark ? 0.16 : 0.10) : theme.panelSurface)
        )
        .overlay(
            Capsule()
                .strokeBorder(tintColor != nil ? fg.opacity(0.32) : theme.border, lineWidth: 1)
        )
    }
}

/// Dashed variable / reference pill (`--icon` dashed border & subtle tint fill matching `.sm-var`).
/// Uses translucent `accent` fill rather than `theme.panelSurface` so light ink on dark custom card presets
/// stays 100% legible in Light Mode.
struct SummonDashedTokenPill: View {
    let text: String
    var tint: Color? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let accent = tint ?? theme.iconAccent
        Text(text)
            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
            .foregroundStyle(accent)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                    .fill(accent.opacity(theme.isDark ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                    .stroke(accent.opacity(0.68), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
            )
    }
}

/// Clean Lumen hairline section card used throughout Settings, Theme Studio, Account, and Modals.
struct SummonSectionCard<HeaderTrailing: View, Content: View>: View {
    let eyebrow: String?
    let title: String?
    let subtitle: String?
    var padding: CGFloat = 14
    @ViewBuilder let headerTrailing: () -> HeaderTrailing
    @ViewBuilder let content: () -> Content
    @Environment(\.resolvedTheme) private var theme

    init(
        eyebrow: String? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        padding: CGFloat = 14,
        @ViewBuilder headerTrailing: @escaping () -> HeaderTrailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.padding = padding
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        let radius = max(8, min(14, theme.traits.cardCornerRadius))
        VStack(alignment: .leading, spacing: 10) {
            if eyebrow != nil || title != nil || subtitle != nil {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        if let eyebrow {
                            SummonMonoEyebrow(text: eyebrow)
                        }
                        if let title {
                            Text(title)
                                .font(LumenFontRegistry.displayFont(size: 14, traits: theme.traits, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    headerTrailing()
                }
            }
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.panelSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }
}

/// Lumen rule for advanced options: visually separated in a muted dashed well, collapsed by default.
struct SummonAdvancedDisclosureWell<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @State private var isExpanded: Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.resolvedTheme) private var theme

    init(
        title: String,
        subtitle: String? = nil,
        initiallyExpanded: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self._isExpanded = State(initialValue: initiallyExpanded)
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 12)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                            .tracking(0.6)
                            .foregroundStyle(theme.textSecondary)
                            .textCase(.uppercase)
                        if let subtitle, !isExpanded {
                            Text(subtitle)
                                .font(LumenFontRegistry.uiFont(size: 11))
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                    Spacer()
                    Text(isExpanded ? "Hide" : "Show")
                        .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                        .foregroundStyle(theme.textTertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    Divider().overlay(theme.border.opacity(0.75))
                    content()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(theme.subtleFill.opacity(0.65)))
        .overlay(
            shape.stroke(theme.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }
}

/// Full-row clickable accordion replacing macOS SwiftUI's tiny-arrow-only `DisclosureGroup`.
/// Clicking anywhere across the entire header bar (including its outer padding) toggles expansion.
struct SummonDisclosureSection<Label: View, Content: View>: View {
    @Binding var isExpanded: Bool
    var headerPadding: EdgeInsets = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)
    var contentPadding: EdgeInsets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0)
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)
                    label()
                    Spacer(minLength: 0)
                }
                .padding(headerPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                content()
                    .padding(contentPadding)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SummonDisclosureSection where Label == Text {
    init(
        _ title: String,
        isExpanded: Binding<Bool>,
        headerPadding: EdgeInsets = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0),
        contentPadding: EdgeInsets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isExpanded = isExpanded
        self.headerPadding = headerPadding
        self.contentPadding = contentPadding
        self.content = content
        self.label = { Text(title) }
    }
}

/// Self-managed full-row clickable accordion when the parent doesn't need an external `isExpanded` binding.
struct SummonCollapsibleSection<Content: View>: View {
    let title: String
    var headerPadding: EdgeInsets = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)
    var contentPadding: EdgeInsets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0)
    @State private var isExpanded: Bool
    @ViewBuilder let content: () -> Content

    init(
        _ title: String,
        initiallyExpanded: Bool = false,
        headerPadding: EdgeInsets = EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0),
        contentPadding: EdgeInsets = EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.headerPadding = headerPadding
        self.contentPadding = contentPadding
        self._isExpanded = State(initialValue: initiallyExpanded)
        self.content = content
    }

    var body: some View {
        SummonDisclosureSection(
            title,
            isExpanded: $isExpanded,
            headerPadding: headerPadding,
            contentPadding: contentPadding,
            content: content
        )
    }
}

/// Clean Lumen segmented control matching `.voice-options` (tinted hairline well + crisp active card tab).
struct SummonSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    var compact: Bool = false
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let outerRadius = theme.traits.controlCornerRadius
        let innerRadius = max(4, outerRadius - 2)
        HStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                let isSelected = (option == selection)
                Button {
                    selection = option
                } label: {
                    Text(label(option))
                        .font(LumenFontRegistry.uiFont(size: compact ? 11 : 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, compact ? 8 : 10)
                        .padding(.vertical, compact ? 4.5 : 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                .fill(isSelected ? theme.panelSurface : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
                        )
                        .shadow(color: isSelected ? Color.black.opacity(theme.isDark ? 0.22 : 0.05) : .clear, radius: 2, y: 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
}

/// Hairline input well modifier (`--tint` / `inputBackground`, `1 px` `--line` border, `8 px` control radius).
struct SummonInputWellModifier: ViewModifier {
    var isFocused: Bool = false
    var cornerRadius: CGFloat? = nil
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 7
    @Environment(\.resolvedTheme) private var theme

    func body(content: Content) -> some View {
        let radius = cornerRadius ?? theme.traits.controlCornerRadius
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.inputBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        isFocused ? theme.iconAccent.opacity(0.85) : theme.border,
                        lineWidth: isFocused ? 1.25 : 1
                    )
            )
    }
}

extension View {
    func summonInputWell(
        isFocused: Bool = false,
        cornerRadius: CGFloat? = nil,
        horizontalPadding: CGFloat = 10,
        verticalPadding: CGFloat = 7
    ) -> some View {
        modifier(SummonInputWellModifier(
            isFocused: isFocused,
            cornerRadius: cornerRadius,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding
        ))
    }
}
