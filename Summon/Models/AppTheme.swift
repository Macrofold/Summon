import SwiftUI
import AppKit

// MARK: - Theme Categories & Typography / Geometry Personality

public enum ThemeCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case editorial = "Editorial"
    case classics = "Classics"
    case nature = "Nature"
    case expressive = "Expressive"

    public var id: String { rawValue }
}

public enum ThemeFontStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case system
    case serif
    case rounded
    case monospaced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .serif: return "Editorial"
        case .rounded: return "Rounded"
        case .monospaced: return "Mono"
        }
    }

    public var swiftUIDesign: Font.Design {
        switch self {
        case .system: return .default
        case .serif: return .serif
        case .rounded: return .rounded
        case .monospaced: return .monospaced
        }
    }
}

/// Distinct physical surface materiality for each theme so switching themes or surface effects
/// changes live translucency, blur, texture, specular lighting, borders, and shadow depth—not just palette hex colors.
public enum ThemeMaterialStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case clearGlass       // Maximum live behind-window frosted blur + bright crystal specular rim
    case frostedGlass     // Balanced Apple frosted glass vibrancy + overhead specular rim
    case luminousGlass    // Smoked deep glass + directional rim sheen + soft ambient bloom
    case tactilePaper     // Warm matte archival cotton grain + hairline ink borders
    case industrialMatte  // Anodized precision chassis + machined inner top/bottom bevel
    case prismGlass       // Smoked glass + iridescent dual-stop neon gradient rim
    case crtPhosphor      // Instrument glass + fine horizontal scanlines + phosphor edge

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .clearGlass: return "Clear Glass"
        case .frostedGlass: return "Frosted Glass"
        case .luminousGlass: return "Smoked Glass"
        case .tactilePaper: return "Tactile Paper"
        case .industrialMatte: return "Machined Matte"
        case .prismGlass: return "Prism Glass"
        case .crtPhosphor: return "CRT Phosphor"
        }
    }

    public var symbolName: String {
        switch self {
        case .clearGlass: return "sparkles"
        case .frostedGlass: return "drop.halffull"
        case .luminousGlass: return "moon.haze.fill"
        case .tactilePaper: return "doc.richtext"
        case .industrialMatte: return "cube.fill"
        case .prismGlass: return "rainbow"
        case .crtPhosphor: return "terminal.fill"
        }
    }

    public var detailedDescription: String {
        switch self {
        case .clearGlass:
            return "Ultra-translucent live frosted blur over your desktop with crystal specular top rims and light color glaze."
        case .frostedGlass:
            return "Balanced macOS frosted glass vibrancy with overhead sheen, soft dual shadows, and effortless readability."
        case .luminousGlass:
            return "Deep smoked translucent glass with directional accent rim highlights and subtle atmospheric glow."
        case .tactilePaper:
            return "Matte archival cotton-paper grain with quiet deckled hairline borders and warm tactile elevation."
        case .industrialMatte:
            return "Anodized precision matte chassis inspired by Dieter Rams with machined top/bottom inner bevels."
        case .prismGlass:
            return "Smoked translucent glass framed by an iridescent magenta-to-cyan gradient rim and neon ambient bloom."
        case .crtPhosphor:
            return "Tactile hardware instrument surface with subtle horizontal micro-scanlines and phosphor edge luminescence."
        }
    }

    public var tags: [String] {
        switch self {
        case .clearGlass: return ["Live Blur", "Ultra-Translucent", "Specular Rim"]
        case .frostedGlass: return ["Live Blur", "Apple Vibrancy", "Glass Sheen"]
        case .luminousGlass: return ["Smoked Blur", "Directional Rim", "Soft Glow"]
        case .tactilePaper: return ["Paper Grain", "Matte", "Hairline Ink"]
        case .industrialMatte: return ["Machined Bevel", "Matte", "Architectural"]
        case .prismGlass: return ["Iridescent Rim", "Smoked Blur", "Neon Bloom"]
        case .crtPhosphor: return ["Scanlines", "Phosphor Glow", "Instrument"]
        }
    }

    public var usesFrostedBackdrop: Bool {
        switch self {
        case .clearGlass, .frostedGlass, .luminousGlass, .prismGlass:
            return true
        case .tactilePaper, .industrialMatte, .crtPhosphor:
            return false
        }
    }
}

/// Optional user-selected surface effect override independent of the color theme.
public enum SurfaceEffectPreference: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case themeDefault
    case clearGlass
    case frostedGlass
    case luminousGlass
    case tactilePaper
    case industrialMatte
    case prismGlass
    case crtPhosphor

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .themeDefault: return "Theme Auto"
        case .clearGlass: return ThemeMaterialStyle.clearGlass.displayName
        case .frostedGlass: return ThemeMaterialStyle.frostedGlass.displayName
        case .luminousGlass: return ThemeMaterialStyle.luminousGlass.displayName
        case .tactilePaper: return ThemeMaterialStyle.tactilePaper.displayName
        case .industrialMatte: return ThemeMaterialStyle.industrialMatte.displayName
        case .prismGlass: return ThemeMaterialStyle.prismGlass.displayName
        case .crtPhosphor: return ThemeMaterialStyle.crtPhosphor.displayName
        }
    }

    public var symbolName: String {
        switch self {
        case .themeDefault: return "wand.and.stars"
        case .clearGlass: return ThemeMaterialStyle.clearGlass.symbolName
        case .frostedGlass: return ThemeMaterialStyle.frostedGlass.symbolName
        case .luminousGlass: return ThemeMaterialStyle.luminousGlass.symbolName
        case .tactilePaper: return ThemeMaterialStyle.tactilePaper.symbolName
        case .industrialMatte: return ThemeMaterialStyle.industrialMatte.symbolName
        case .prismGlass: return ThemeMaterialStyle.prismGlass.symbolName
        case .crtPhosphor: return ThemeMaterialStyle.crtPhosphor.symbolName
        }
    }

    public var detailedDescription: String {
        switch self {
        case .themeDefault:
            return "Automatically matches each color theme’s handcrafted signature surface effect, lighting, and texture."
        case .clearGlass: return ThemeMaterialStyle.clearGlass.detailedDescription
        case .frostedGlass: return ThemeMaterialStyle.frostedGlass.detailedDescription
        case .luminousGlass: return ThemeMaterialStyle.luminousGlass.detailedDescription
        case .tactilePaper: return ThemeMaterialStyle.tactilePaper.detailedDescription
        case .industrialMatte: return ThemeMaterialStyle.industrialMatte.detailedDescription
        case .prismGlass: return ThemeMaterialStyle.prismGlass.detailedDescription
        case .crtPhosphor: return ThemeMaterialStyle.crtPhosphor.detailedDescription
        }
    }

    public var tags: [String] {
        switch self {
        case .themeDefault: return ["Per Theme", "Adaptive", "Curated"]
        case .clearGlass: return ThemeMaterialStyle.clearGlass.tags
        case .frostedGlass: return ThemeMaterialStyle.frostedGlass.tags
        case .luminousGlass: return ThemeMaterialStyle.luminousGlass.tags
        case .tactilePaper: return ThemeMaterialStyle.tactilePaper.tags
        case .industrialMatte: return ThemeMaterialStyle.industrialMatte.tags
        case .prismGlass: return ThemeMaterialStyle.prismGlass.tags
        case .crtPhosphor: return ThemeMaterialStyle.crtPhosphor.tags
        }
    }

    public func resolvedMaterial(for theme: AppTheme) -> ThemeMaterialStyle {
        switch self {
        case .themeDefault: return theme.traits.materialStyle
        case .clearGlass: return .clearGlass
        case .frostedGlass: return .frostedGlass
        case .luminousGlass: return .luminousGlass
        case .tactilePaper: return .tactilePaper
        case .industrialMatte: return .industrialMatte
        case .prismGlass: return .prismGlass
        case .crtPhosphor: return .crtPhosphor
        }
    }

    public static func from(material: ThemeMaterialStyle) -> SurfaceEffectPreference {
        switch material {
        case .clearGlass: return .clearGlass
        case .frostedGlass: return .frostedGlass
        case .luminousGlass: return .luminousGlass
        case .tactilePaper: return .tactilePaper
        case .industrialMatte: return .industrialMatte
        case .prismGlass: return .prismGlass
        case .crtPhosphor: return .crtPhosphor
        }
    }
}

public struct ThemeStyleTraits: Equatable, Hashable, Sendable {
    public let titleFont: ThemeFontStyle
    public let bodyFont: ThemeFontStyle
    public let materialStyle: ThemeMaterialStyle
    public let panelCornerRadius: CGFloat
    public let cardCornerRadius: CGFloat
    public let controlCornerRadius: CGFloat
    public let borderWidth: CGFloat
    public let prefersGlassChrome: Bool

    public init(
        titleFont: ThemeFontStyle = .system,
        bodyFont: ThemeFontStyle = .system,
        materialStyle: ThemeMaterialStyle = .frostedGlass,
        panelCornerRadius: CGFloat = 18,
        cardCornerRadius: CGFloat = 16,
        controlCornerRadius: CGFloat = 10,
        borderWidth: CGFloat = 1,
        prefersGlassChrome: Bool = true
    ) {
        self.titleFont = titleFont
        self.bodyFont = bodyFont
        self.materialStyle = materialStyle
        self.panelCornerRadius = panelCornerRadius
        self.cardCornerRadius = cardCornerRadius
        self.controlCornerRadius = controlCornerRadius
        self.borderWidth = borderWidth
        self.prefersGlassChrome = prefersGlassChrome
    }
}

/// Complete light OR dark surface/ink/accent palette for a theme.
/// Every pair of `textPrimaryHex` over `panelSurfaceHex` and `inputBackgroundHex` is validated against WCAG AA (>= 4.5:1).
public struct ThemeModePalette: Equatable, Hashable, Sendable {
    public let backdropScrimHex: String
    public let backdropOpacity: Double
    public let backdropOpaqueHex: String
    public let panelSurfaceHex: String
    public let panelHeaderHex: String
    public let inputBackgroundHex: String
    public let subtleFillHex: String
    public let borderHex: String
    public let strongBorderHex: String
    public let textPrimaryHex: String
    public let textSecondaryHex: String
    public let textTertiaryHex: String
    public let accentHex: String
    public let accentTextHex: String
    public let glassTintHex: String
    public let gridDotHex: String
    public let glowHex: String?
    public let shadowOpacity: Double

    public init(
        backdropScrimHex: String,
        backdropOpacity: Double,
        backdropOpaqueHex: String,
        panelSurfaceHex: String,
        panelHeaderHex: String,
        inputBackgroundHex: String,
        subtleFillHex: String,
        borderHex: String,
        strongBorderHex: String,
        textPrimaryHex: String,
        textSecondaryHex: String,
        textTertiaryHex: String,
        accentHex: String,
        accentTextHex: String = "#FFFFFF",
        glassTintHex: String,
        gridDotHex: String,
        glowHex: String? = nil,
        shadowOpacity: Double
    ) {
        self.backdropScrimHex = backdropScrimHex
        self.backdropOpacity = backdropOpacity
        self.backdropOpaqueHex = backdropOpaqueHex
        self.panelSurfaceHex = panelSurfaceHex
        self.panelHeaderHex = panelHeaderHex
        self.inputBackgroundHex = inputBackgroundHex
        self.subtleFillHex = subtleFillHex
        self.borderHex = borderHex
        self.strongBorderHex = strongBorderHex
        self.textPrimaryHex = textPrimaryHex
        self.textSecondaryHex = textSecondaryHex
        self.textTertiaryHex = textTertiaryHex
        self.accentHex = accentHex
        self.accentTextHex = accentTextHex
        self.glassTintHex = glassTintHex
        self.gridDotHex = gridDotHex
        self.glowHex = glowHex
        self.shadowOpacity = shadowOpacity
    }
}

/// A complete aesthetic theme with coordinated Light and Dark modes, geometry/typography traits,
/// and 4 optional harmonious card color presets.
public struct AppTheme: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let tagline: String
    public let category: ThemeCategory
    public let traits: ThemeStyleTraits
    public let light: ThemeModePalette
    public let dark: ThemeModePalette
    public let cardPresets: [CardColorPreset]

    public func palette(for colorScheme: ColorScheme) -> ThemeModePalette {
        colorScheme == .dark ? dark : light
    }

    public func resolve(
        for colorScheme: ColorScheme,
        surfaceOverride: SurfaceEffectPreference = .themeDefault
    ) -> ResolvedTheme {
        ResolvedTheme(theme: self, colorScheme: colorScheme, surfaceOverride: surfaceOverride)
    }

    /// Descriptive metadata tags shown on hover in the theme picker and Settings gallery.
    public var tags: [String] {
        let fontTag: String = {
            switch traits.titleFont {
            case .system: return "SF Sans"
            case .serif: return "Editorial Serif"
            case .rounded: return "Soft Rounded"
            case .monospaced: return "Monospace"
            }
        }()
        return [traits.materialStyle.displayName, category.rawValue, fontTag, "Light & Dark"]
    }

    /// Rich multi-part description shown on hover explaining both aesthetic palette and surface finish.
    public var detailedDescription: String {
        "\(tagline). Default finish: \(traits.materialStyle.displayName.lowercased()) — \(traits.materialStyle.detailedDescription)"
    }

    /// Produces a derived `AppTheme` applying any live or saved `ThemeOverrides` (colors, corner radius, typography)
    /// while automatically preserving high-contrast accent button text.
    public func applying(
        overrides: ThemeOverrides,
        nameOverride: String? = nil,
        idOverride: String? = nil,
        taglineOverride: String? = nil,
        materialOverride: ThemeMaterialStyle? = nil
    ) -> AppTheme {
        let newTraits = ThemeStyleTraits(
            titleFont: overrides.titleFontStyle ?? traits.titleFont,
            bodyFont: traits.bodyFont,
            materialStyle: materialOverride ?? traits.materialStyle,
            panelCornerRadius: overrides.cardCornerRadius.map { CGFloat($0) + 2 } ?? traits.panelCornerRadius,
            cardCornerRadius: overrides.cardCornerRadius.map { CGFloat($0) } ?? traits.cardCornerRadius,
            controlCornerRadius: traits.controlCornerRadius,
            borderWidth: traits.borderWidth,
            prefersGlassChrome: traits.prefersGlassChrome
        )

        func patchedPalette(_ base: ThemeModePalette, accentHex: String?, surfaceHex: String?, scrimHex: String?) -> ThemeModePalette {
            let finalAccent = accentHex.map(ColorPalette.normalizeHex) ?? base.accentHex
            let finalAccentText: String = {
                guard accentHex != nil else { return base.accentTextHex }
                return ColorPalette.relativeLuminance(ofHex: finalAccent) > 0.42 ? "#111111" : "#FFFFFF"
            }()
            let finalSurface = surfaceHex.map(ColorPalette.normalizeHex) ?? base.panelSurfaceHex
            let finalScrim = scrimHex.map(ColorPalette.normalizeHex) ?? base.backdropScrimHex
            return ThemeModePalette(
                backdropScrimHex: finalScrim,
                backdropOpacity: base.backdropOpacity,
                backdropOpaqueHex: base.backdropOpaqueHex,
                panelSurfaceHex: finalSurface,
                panelHeaderHex: surfaceHex != nil ? finalSurface : base.panelHeaderHex,
                inputBackgroundHex: base.inputBackgroundHex,
                subtleFillHex: base.subtleFillHex,
                borderHex: base.borderHex,
                strongBorderHex: base.strongBorderHex,
                textPrimaryHex: base.textPrimaryHex,
                textSecondaryHex: base.textSecondaryHex,
                textTertiaryHex: base.textTertiaryHex,
                accentHex: finalAccent,
                accentTextHex: finalAccentText,
                glassTintHex: base.glassTintHex,
                gridDotHex: base.gridDotHex,
                glowHex: base.glowHex,
                shadowOpacity: base.shadowOpacity
            )
        }

        return AppTheme(
            id: idOverride ?? id,
            name: nameOverride ?? name,
            tagline: taglineOverride ?? tagline,
            category: category,
            traits: newTraits,
            light: patchedPalette(
                light,
                accentHex: overrides.lightAccentHex,
                surfaceHex: overrides.lightPanelSurfaceHex,
                scrimHex: overrides.lightBackdropScrimHex
            ),
            dark: patchedPalette(
                dark,
                accentHex: overrides.darkAccentHex,
                surfaceHex: overrides.darkPanelSurfaceHex,
                scrimHex: overrides.darkBackdropScrimHex
            ),
            cardPresets: cardPresets
        )
    }
}

public extension CustomTheme {
    /// Materializes a renderable `AppTheme` for preview tiles and live UI rendering.
    func materializedTheme() -> AppTheme {
        let base = ThemeCatalog.theme(id: baseThemeId)
        let effectiveMaterial = surfaceEffect.resolvedMaterial(for: base)
        return base.applying(
            overrides: overrides,
            nameOverride: name,
            idOverride: id,
            taglineOverride: "Custom theme based on \(base.name) · \(backdropBlurStyle.displayName) blur",
            materialOverride: effectiveMaterial
        )
    }
}

extension AppTheme {
    /// Curated contrasting indicator/glow color paired with each built-in theme so switching themes
    /// harmonizes both the focus accent color and the live/hover glow color automatically.
    public var defaultRunningGlowHex: String {
        switch id {
        case "studio": return "#34D399"              // Luminous mint-emerald
        case "braun-swiss": return "#F97316"         // Braun signal orange
        case "kyoto-washi": return "#E86A58"         // Cinnabar vermilion
        case "alabaster-monograph": return "#38BDF8" // Crisp cobalt sky contrast
        case "catppuccin": return "#89B4FA"          // Catppuccin sapphire contrast
        case "rose-pine": return "#9CCFD8"           // Rosé Pine foam cyan contrast
        case "nord": return "#A3BE8C"                // Nord aurora emerald
        case "tokyo-night": return "#7DCFFF"         // Tokyo Night electric cyan
        case "kanagawa": return "#FFA066"            // Kanagawa surimi amber
        case "gruvbox": return "#FABD2F"             // Gruvbox warm gold
        case "solarized": return "#2AA198"           // Solarized signature cyan
        case "dracula": return "#50FA7B"             // Dracula neon green contrast
        case "everforest": return "#DBBC7F"          // Everforest sunbeam gold
        case "ayu-mirage": return "#73D0FF"          // Ayu sky cyan contrast
        case "coastal-mist": return "#2DD4BF"        // Coastal seafoam teal
        case "monokai-pro": return "#FFD866"         // Monokai signature gold
        case "synthwave-84": return "#00E5FF"        // Synthwave holo cyan contrast
        case "amber-terminal": return "#7EE787"      // P31 phosphor green contrast
        default:
            return dark.glowHex ?? dark.accentHex
        }
    }
}

/// Concrete resolved colors & tokens for the currently active `ColorScheme` and `SurfaceEffectPreference`.
public struct ResolvedTheme: Equatable, Sendable {
    public let theme: AppTheme
    public let colorScheme: ColorScheme
    public let surfaceOverride: SurfaceEffectPreference
    public let palette: ThemeModePalette

    public init(
        theme: AppTheme,
        colorScheme: ColorScheme,
        surfaceOverride: SurfaceEffectPreference = .themeDefault
    ) {
        self.theme = theme
        self.colorScheme = colorScheme
        self.surfaceOverride = surfaceOverride
        self.palette = theme.palette(for: colorScheme)
    }

    public var traits: ThemeStyleTraits { theme.traits }
    public var effectiveMaterialStyle: ThemeMaterialStyle { surfaceOverride.resolvedMaterial(for: theme) }
    public var isDark: Bool { colorScheme == .dark }

    public var backdropScrim: Color {
        backdropScrim(
            lightIntensity: AppSettings.defaultBackdropTintLight,
            darkIntensity: AppSettings.defaultBackdropTintDark
        )
    }

    /// Subtle full-screen veil (default 20% Light / 25% Dark) that lifts floating cards off the desktop
    /// while keeping underlying apps legible and maintaining a >= 1% alpha floor for backdrop click-to-dismiss.
    public func backdropScrim(lightIntensity: Double, darkIntensity: Double) -> Color {
        let raw = isDark ? darkIntensity : lightIntensity
        let clamped = max(0.0, min(0.60, raw))
        let effectiveAlpha = max(0.01, clamped)
        return ColorPalette.color(fromHex: palette.backdropScrimHex).opacity(effectiveAlpha)
    }
    public var backdropOpaque: Color {
        ColorPalette.color(fromHex: palette.backdropOpaqueHex).opacity(0.94)
    }
    public var panelSurface: Color { ColorPalette.color(fromHex: palette.panelSurfaceHex) }
    public var panelHeader: Color { ColorPalette.color(fromHex: palette.panelHeaderHex) }
    public var inputBackground: Color { ColorPalette.color(fromHex: palette.inputBackgroundHex) }
    public var subtleFill: Color { ColorPalette.color(fromHex: palette.subtleFillHex) }
    public var border: Color { ColorPalette.color(fromHex: palette.borderHex) }
    public var strongBorder: Color { ColorPalette.color(fromHex: palette.strongBorderHex) }
    public var textPrimary: Color { ColorPalette.color(fromHex: palette.textPrimaryHex) }
    public var textSecondary: Color { ColorPalette.color(fromHex: palette.textSecondaryHex) }
    public var textTertiary: Color { ColorPalette.color(fromHex: palette.textTertiaryHex) }
    public var accent: Color { ColorPalette.color(fromHex: palette.accentHex) }
    public var accentText: Color { ColorPalette.color(fromHex: palette.accentTextHex) }
    public var glassTint: Color { ColorPalette.color(fromHex: palette.glassTintHex) }
    public var gridDot: Color { ColorPalette.color(fromHex: palette.gridDotHex) }
    public var glow: Color? { palette.glowHex.map { ColorPalette.color(fromHex: $0) } }

    public var textPrimaryNSColor: NSColor { ColorPalette.nsColor(fromHex: palette.textPrimaryHex) }
    public var accentNSColor: NSColor { ColorPalette.nsColor(fromHex: palette.accentHex) }
    public var inputBackgroundNSColor: NSColor { ColorPalette.nsColor(fromHex: palette.inputBackgroundHex) }

    /// Theme-tailored default card background & foreground colors for the active Light/Dark mode.
    /// Default Studio Light uses crisp Codex/Antigravity warm off-white (`#FAF9F7`); Studio Dark uses refined charcoal (`#23252C`).
    /// Every built-in theme supplies its own harmonized Light & Dark defaults verified >= 4.5:1 WCAG AA.
    public var defaultCardBackgroundHex: String {
        if theme.id == ThemeCatalog.defaultThemeId {
            return isDark ? ColorPalette.themeDefault.darkBackgroundHex : ColorPalette.themeDefault.backgroundHex
        }
        return palette.panelSurfaceHex
    }

    public var defaultCardForegroundHex: String {
        if theme.id == ThemeCatalog.defaultThemeId {
            return isDark ? ColorPalette.themeDefault.darkForegroundHex : ColorPalette.themeDefault.foregroundHex
        }
        return palette.textPrimaryHex
    }

    public var defaultLightCardBackgroundHex: String {
        theme.id == ThemeCatalog.defaultThemeId ? ColorPalette.themeDefault.backgroundHex : theme.light.panelSurfaceHex
    }

    public var defaultLightCardForegroundHex: String {
        theme.id == ThemeCatalog.defaultThemeId ? ColorPalette.themeDefault.foregroundHex : theme.light.textPrimaryHex
    }

    public var defaultDarkCardBackgroundHex: String {
        theme.id == ThemeCatalog.defaultThemeId ? ColorPalette.themeDefault.darkBackgroundHex : theme.dark.panelSurfaceHex
    }

    public var defaultDarkCardForegroundHex: String {
        theme.id == ThemeCatalog.defaultThemeId ? ColorPalette.themeDefault.darkForegroundHex : theme.dark.textPrimaryHex
    }

    public func borderColor(increasedContrast: Bool) -> Color {
        increasedContrast ? strongBorder : border
    }
}

// MARK: - SwiftUI Environment Integration

private struct ResolvedThemeKey: EnvironmentKey {
    static let defaultValue = ThemeCatalog.studio.resolve(for: .light)
}

extension EnvironmentValues {
    public var resolvedTheme: ResolvedTheme {
        get { self[ResolvedThemeKey.self] }
        set { self[ResolvedThemeKey.self] = newValue }
    }
}

// MARK: - Curated Catalog of 18 High-Craft Dual-Mode Themes

public enum ThemeCatalog {
    public static let defaultThemeId = "studio"

    public static func theme(id: String?) -> AppTheme {
        guard let id, let match = allThemes.first(where: { $0.id == id }) else {
            return studio
        }
        return match
    }

    public static func themes(in category: ThemeCategory) -> [AppTheme] {
        category == .all ? allThemes : allThemes.filter { $0.category == category }
    }

    public static let allThemes: [AppTheme] = [
        // Editorial & Native (4)
        studio,
        braunSwiss,
        kyotoWashi,
        alabasterMonograph,
        // Developer Classics (8)
        catppuccin,
        rosePine,
        nord,
        tokyoNight,
        kanagawa,
        gruvbox,
        solarized,
        dracula,
        // Atmospheric & Nature (3)
        everforest,
        ayuMirage,
        coastalMist,
        // Expressive & Retro-Futuristic (3)
        monokaiPro,
        synthwave84,
        amberTerminal
    ]

    // MARK: 1. Studio (Default — Apple Liquid Glass + OpenAI Quiet Restraint)
    public static let studio = AppTheme(
        id: "studio",
        name: "Studio",
        tagline: "Restrained Apple glass & quiet monochrome clarity",
        category: .editorial,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .frostedGlass,
            panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#0B0D12", backdropOpacity: 0.20, backdropOpaqueHex: "#E8EAEF",
            panelSurfaceHex: "#FAFAFB", panelHeaderHex: "#F2F3F6", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#ECEEF2", borderHex: "#DCDFE6", strongBorderHex: "#6B7280",
            textPrimaryHex: "#14161A", textSecondaryHex: "#555B66", textTertiaryHex: "#7A818E",
            accentHex: "#0B7E60", accentTextHex: "#FFFFFF",
            glassTintHex: "#FFFFFF", gridDotHex: "#1F242D", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#050608", backdropOpacity: 0.42, backdropOpaqueHex: "#101216",
            panelSurfaceHex: "#17181C", panelHeaderHex: "#1F2127", inputBackgroundHex: "#111216",
            subtleFillHex: "#252830", borderHex: "#2F333E", strongBorderHex: "#8B93A3",
            textPrimaryHex: "#F3F4F6", textSecondaryHex: "#A4ABB8", textTertiaryHex: "#777F8D",
            accentHex: "#20B890", accentTextHex: "#0A1713",
            glassTintHex: "#1E2028", gridDotHex: "#E5E7EB", shadowOpacity: 0.44
        ),
        cardPresets: [ColorPalette.porcelain, ColorPalette.slate, ColorPalette.mist, ColorPalette.midnight]
    )

    // MARK: 2. Braun / Swiss (Dieter Rams ET66 Industrial Precision)
    public static let braunSwiss = AppTheme(
        id: "braun-swiss",
        name: "Braun Swiss",
        tagline: "Dieter Rams precision grid & signal orange",
        category: .editorial,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .industrialMatte,
            panelCornerRadius: 9, cardCornerRadius: 8, controlCornerRadius: 6,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1A1917", backdropOpacity: 0.22, backdropOpaqueHex: "#E5E3DD",
            panelSurfaceHex: "#F7F6F3", panelHeaderHex: "#ECEAE4", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#E8E6DF", borderHex: "#D4D1C8", strongBorderHex: "#4D4B45",
            textPrimaryHex: "#181816", textSecondaryHex: "#57554F", textTertiaryHex: "#7C7971",
            accentHex: "#C64514", accentTextHex: "#FFFFFF",
            glassTintHex: "#F3F1EC", gridDotHex: "#2E2C28", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#080807", backdropOpacity: 0.46, backdropOpaqueHex: "#121210",
            panelSurfaceHex: "#181816", panelHeaderHex: "#22211E", inputBackgroundHex: "#121210",
            subtleFillHex: "#2B2A26", borderHex: "#383631", strongBorderHex: "#9A968C",
            textPrimaryHex: "#EFECE6", textSecondaryHex: "#ABA69B", textTertiaryHex: "#807C73",
            accentHex: "#F06A35", accentTextHex: "#1A0D06",
            glassTintHex: "#242320", gridDotHex: "#DFDBD2", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "braun-paper", name: "Archival", backgroundHex: "#F7F6F3", foregroundHex: "#181816"),
            CardColorPreset(id: "braun-stone", name: "Limestone", backgroundHex: "#E7E4DC", foregroundHex: "#2B2925"),
            CardColorPreset(id: "braun-chassis", name: "Chassis", backgroundHex: "#232220", foregroundHex: "#EFECE6"),
            CardColorPreset(id: "braun-signal", name: "Signal", backgroundHex: "#FDECE4", foregroundHex: "#7C2D12")
        ]
    )

    // MARK: 3. Kyoto Washi (Japanese Stationery & Serif Editorial)
    public static let kyotoWashi = AppTheme(
        id: "kyoto-washi",
        name: "Kyoto Washi",
        tagline: "Warm cotton paper, serif headings & hanko ink",
        category: .editorial,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system, materialStyle: .tactilePaper,
            panelCornerRadius: 14, cardCornerRadius: 12, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#211C17", backdropOpacity: 0.22, backdropOpaqueHex: "#EAE3D7",
            panelSurfaceHex: "#F8F4EC", panelHeaderHex: "#EFE8DC", inputBackgroundHex: "#FCF9F3",
            subtleFillHex: "#EAE2D3", borderHex: "#DDD3C2", strongBorderHex: "#6A5D4B",
            textPrimaryHex: "#26201A", textSecondaryHex: "#62574A", textTertiaryHex: "#877A6B",
            accentHex: "#B84030", accentTextHex: "#FFFFFF",
            glassTintHex: "#F6F0E4", gridDotHex: "#4D4135", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0C0A08", backdropOpacity: 0.48, backdropOpaqueHex: "#151310",
            panelSurfaceHex: "#1C1917", panelHeaderHex: "#25211E", inputBackgroundHex: "#151311",
            subtleFillHex: "#2E2925", borderHex: "#3D3630", strongBorderHex: "#A69888",
            textPrimaryHex: "#F2EAE0", textSecondaryHex: "#B5A898", textTertiaryHex: "#8A7D6E",
            accentHex: "#E06855", accentTextHex: "#1F0C09",
            glassTintHex: "#28231F", gridDotHex: "#E6DDD0", shadowOpacity: 0.46
        ),
        cardPresets: [
            CardColorPreset(id: "washi-cream", name: "Washi", backgroundHex: "#F7F1E4", foregroundHex: "#2E251D"),
            CardColorPreset(id: "washi-matcha", name: "Matcha", backgroundHex: "#E5ECDC", foregroundHex: "#2F3D24"),
            CardColorPreset(id: "washi-sakura", name: "Sakura", backgroundHex: "#F5E5E3", foregroundHex: "#5C2A27"),
            CardColorPreset(id: "washi-sumi", name: "Sumi Ink", backgroundHex: "#221F1D", foregroundHex: "#F2EAE0")
        ]
    )

    // MARK: 4. Alabaster Monograph (Gallery Minimalist)
    public static let alabasterMonograph = AppTheme(
        id: "alabaster-monograph",
        name: "Monograph",
        tagline: "Editorial ivory & obsidian gallery monochrome",
        category: .editorial,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system, materialStyle: .tactilePaper,
            panelCornerRadius: 12, cardCornerRadius: 10, controlCornerRadius: 7,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#0A0A0B", backdropOpacity: 0.18, backdropOpaqueHex: "#EBEAE6",
            panelSurfaceHex: "#FAF9F7", panelHeaderHex: "#F2F0EC", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#ECEAE5", borderHex: "#DAD7D0", strongBorderHex: "#3F3F46",
            textPrimaryHex: "#121214", textSecondaryHex: "#525258", textTertiaryHex: "#7A7A82",
            accentHex: "#242529", accentTextHex: "#FAFAFA",
            glassTintHex: "#FAF9F7", gridDotHex: "#27272A", shadowOpacity: 0.13
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#000000", backdropOpacity: 0.50, backdropOpaqueHex: "#0C0C0E",
            panelSurfaceHex: "#121315", panelHeaderHex: "#1A1B1E", inputBackgroundHex: "#0C0D0F",
            subtleFillHex: "#222429", borderHex: "#2F3138", strongBorderHex: "#9EA1AA",
            textPrimaryHex: "#F5F5F4", textSecondaryHex: "#A3A3A8", textTertiaryHex: "#75757C",
            accentHex: "#E7E5E4", accentTextHex: "#121315",
            glassTintHex: "#1B1C20", gridDotHex: "#E4E4E7", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "mono-ivory", name: "Ivory", backgroundHex: "#FAF9F5", foregroundHex: "#18181B"),
            CardColorPreset(id: "mono-pebble", name: "Pebble", backgroundHex: "#EAE9E5", foregroundHex: "#27272A"),
            CardColorPreset(id: "mono-graphite", name: "Graphite", backgroundHex: "#27272A", foregroundHex: "#F4F4F5"),
            CardColorPreset(id: "mono-obsidian", name: "Obsidian", backgroundHex: "#141417", foregroundHex: "#FAFAF9")
        ]
    )

    // MARK: 5. Catppuccin (Latte ↔ Mocha)
    public static let catppuccin = AppTheme(
        id: "catppuccin",
        name: "Catppuccin",
        tagline: "Soothing Latte & Mocha pastels with mauve accents",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .system, materialStyle: .frostedGlass,
            panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1E1E2E", backdropOpacity: 0.22, backdropOpaqueHex: "#DCE0E8",
            panelSurfaceHex: "#EFF1F5", panelHeaderHex: "#E6E9EF", inputBackgroundHex: "#F8F9FC",
            subtleFillHex: "#DCE0E8", borderHex: "#CCD0DA", strongBorderHex: "#6C6F85",
            textPrimaryHex: "#4C4F69", textSecondaryHex: "#5C5F77", textTertiaryHex: "#7C7F93",
            accentHex: "#8839EF", accentTextHex: "#FFFFFF",
            glassTintHex: "#EFF1F5", gridDotHex: "#6C6F85", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#11111B", backdropOpacity: 0.46, backdropOpaqueHex: "#11111B",
            panelSurfaceHex: "#1E1E2E", panelHeaderHex: "#181825", inputBackgroundHex: "#141420",
            subtleFillHex: "#313244", borderHex: "#45475A", strongBorderHex: "#9399B2",
            textPrimaryHex: "#CDD6F4", textSecondaryHex: "#BAC2DE", textTertiaryHex: "#9399B2",
            accentHex: "#CBA6F7", accentTextHex: "#1E1E2E",
            glassTintHex: "#242438", gridDotHex: "#BAC2DE", glowHex: "#CBA6F7", shadowOpacity: 0.46
        ),
        cardPresets: [
            CardColorPreset(id: "ctp-latte", name: "Latte", backgroundHex: "#EFF1F5", foregroundHex: "#4C4F69"),
            CardColorPreset(id: "ctp-mocha", name: "Mocha", backgroundHex: "#1E1E2E", foregroundHex: "#CDD6F4"),
            CardColorPreset(id: "ctp-flamingo", name: "Flamingo", backgroundHex: "#F5E0DC", foregroundHex: "#572B36"),
            CardColorPreset(id: "ctp-sky", name: "Sapphire", backgroundHex: "#DCEAF7", foregroundHex: "#1E3A5F")
        ]
    )

    // MARK: 6. Rosé Pine (Dawn ↔ Main)
    public static let rosePine = AppTheme(
        id: "rose-pine",
        name: "Rosé Pine",
        tagline: "Dreamy Dawn & twilight pine-forest warmth",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .system, materialStyle: .luminousGlass,
            panelCornerRadius: 17, cardCornerRadius: 15, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#26233A", backdropOpacity: 0.22, backdropOpaqueHex: "#F2E9E1",
            panelSurfaceHex: "#FAF4ED", panelHeaderHex: "#F2E9E1", inputBackgroundHex: "#FFFAF3",
            subtleFillHex: "#ECE2D8", borderHex: "#DFDAD9", strongBorderHex: "#6E6A86",
            textPrimaryHex: "#575279", textSecondaryHex: "#6E6A86", textTertiaryHex: "#87829E",
            accentHex: "#286983", accentTextHex: "#FFFFFF",
            glassTintHex: "#FAF4ED", gridDotHex: "#797593", shadowOpacity: 0.15
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#100E18", backdropOpacity: 0.48, backdropOpaqueHex: "#14121E",
            panelSurfaceHex: "#191724", panelHeaderHex: "#1F1D2E", inputBackgroundHex: "#14121E",
            subtleFillHex: "#26233A", borderHex: "#393552", strongBorderHex: "#908CAA",
            textPrimaryHex: "#E0DEF4", textSecondaryHex: "#B5B1CD", textTertiaryHex: "#8E8AA6",
            accentHex: "#EBBCBA", accentTextHex: "#191724",
            glassTintHex: "#232136", gridDotHex: "#C4A7E7", glowHex: "#EBBCBA", shadowOpacity: 0.46
        ),
        cardPresets: [
            CardColorPreset(id: "rp-dawn", name: "Dawn", backgroundHex: "#FAF4ED", foregroundHex: "#575279"),
            CardColorPreset(id: "rp-twilight", name: "Twilight", backgroundHex: "#1F1D2E", foregroundHex: "#E0DEF4"),
            CardColorPreset(id: "rp-foam", name: "Foam", backgroundHex: "#E1EFEF", foregroundHex: "#234959"),
            CardColorPreset(id: "rp-iris", name: "Iris", backgroundHex: "#EFE9F8", foregroundHex: "#49376B")
        ]
    )

    // MARK: 7. Nord (Snow Storm ↔ Polar Night)
    public static let nord = AppTheme(
        id: "nord",
        name: "Nord",
        tagline: "Crisp arctic Snow Storm & Polar Night frost",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#2E3440", backdropOpacity: 0.22, backdropOpaqueHex: "#D8DEE9",
            panelSurfaceHex: "#ECEFF4", panelHeaderHex: "#E5E9F0", inputBackgroundHex: "#F7F9FC",
            subtleFillHex: "#D8DEE9", borderHex: "#C7D0DF", strongBorderHex: "#4C566A",
            textPrimaryHex: "#2E3440", textSecondaryHex: "#4C566A", textTertiaryHex: "#6B768B",
            accentHex: "#3B6B94", accentTextHex: "#FFFFFF",
            glassTintHex: "#ECEFF4", gridDotHex: "#4C566A", shadowOpacity: 0.15
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#191D24", backdropOpacity: 0.46, backdropOpaqueHex: "#20252E",
            panelSurfaceHex: "#2E3440", panelHeaderHex: "#272C36", inputBackgroundHex: "#242933",
            subtleFillHex: "#3B4252", borderHex: "#4C566A", strongBorderHex: "#A3B1C6",
            textPrimaryHex: "#ECEFF4", textSecondaryHex: "#D8DEE9", textTertiaryHex: "#9BA7BC",
            accentHex: "#88C0D0", accentTextHex: "#1E252D",
            glassTintHex: "#323947", gridDotHex: "#88C0D0", shadowOpacity: 0.44
        ),
        cardPresets: [
            CardColorPreset(id: "nord-snow", name: "Snow", backgroundHex: "#ECEFF4", foregroundHex: "#2E3440"),
            CardColorPreset(id: "nord-polar", name: "Polar", backgroundHex: "#2E3440", foregroundHex: "#ECEFF4"),
            CardColorPreset(id: "nord-frost", name: "Frost", backgroundHex: "#DCEBF0", foregroundHex: "#264653"),
            CardColorPreset(id: "nord-aurora", name: "Aurora", backgroundHex: "#E4ECDF", foregroundHex: "#364A2B")
        ]
    )

    // MARK: 8. Tokyo Night (Day ↔ Night)
    public static let tokyoNight = AppTheme(
        id: "tokyo-night",
        name: "Tokyo Night",
        tagline: "Electric twilight indigo & luminous sky highlights",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .luminousGlass,
            panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1A1B26", backdropOpacity: 0.24, backdropOpaqueHex: "#D5D6DB",
            panelSurfaceHex: "#E9EAEF", panelHeaderHex: "#DFE0E8", inputBackgroundHex: "#F5F6FA",
            subtleFillHex: "#D6D8E3", borderHex: "#C2C6D6", strongBorderHex: "#4C5680",
            textPrimaryHex: "#263259", textSecondaryHex: "#4D587E", textTertiaryHex: "#6B769B",
            accentHex: "#2E59B8", accentTextHex: "#FFFFFF",
            glassTintHex: "#E6E8F0", gridDotHex: "#3760BF", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#0D0E16", backdropOpacity: 0.50, backdropOpaqueHex: "#11121B",
            panelSurfaceHex: "#1A1B26", panelHeaderHex: "#16161E", inputBackgroundHex: "#13141D",
            subtleFillHex: "#24283B", borderHex: "#343B58", strongBorderHex: "#8996C8",
            textPrimaryHex: "#C0CAF5", textSecondaryHex: "#9AA5CE", textTertiaryHex: "#737AA2",
            accentHex: "#7AA2F7", accentTextHex: "#131726",
            glassTintHex: "#1F2335", gridDotHex: "#7AA2F7", glowHex: "#7AA2F7", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "tn-night", name: "Night", backgroundHex: "#1F2335", foregroundHex: "#C0CAF5"),
            CardColorPreset(id: "tn-storm", name: "Storm", backgroundHex: "#292E42", foregroundHex: "#DDE4FF"),
            CardColorPreset(id: "tn-day", name: "Daylight", backgroundHex: "#E6E8F0", foregroundHex: "#263259"),
            CardColorPreset(id: "tn-cyan", name: "Neon Sky", backgroundHex: "#DCF1FA", foregroundHex: "#16425B")
        ]
    )

    // MARK: 9. Kanagawa (Lotus ↔ Wave)
    public static let kanagawa = AppTheme(
        id: "kanagawa",
        name: "Kanagawa",
        tagline: "Hokusai woodblock ink, lotus parchment & wave blue",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .serif, bodyFont: .system, materialStyle: .tactilePaper,
            panelCornerRadius: 14, cardCornerRadius: 12, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1F1F28", backdropOpacity: 0.24, backdropOpaqueHex: "#E5DFC5",
            panelSurfaceHex: "#F4EED2", panelHeaderHex: "#EAE2C0", inputBackgroundHex: "#FAF6E4",
            subtleFillHex: "#E5DDB8", borderHex: "#D4CA9E", strongBorderHex: "#545464",
            textPrimaryHex: "#363646", textSecondaryHex: "#59596B", textTertiaryHex: "#7A7889",
            accentHex: "#4D699B", accentTextHex: "#FFFFFF",
            glassTintHex: "#F2ECBC", gridDotHex: "#545464", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#121218", backdropOpacity: 0.48, backdropOpaqueHex: "#16161D",
            panelSurfaceHex: "#1F1F28", panelHeaderHex: "#181820", inputBackgroundHex: "#16161D",
            subtleFillHex: "#2A2A37", borderHex: "#3D3D50", strongBorderHex: "#9A9AB0",
            textPrimaryHex: "#DCD7BA", textSecondaryHex: "#B5B096", textTertiaryHex: "#8A8673",
            accentHex: "#7E9CD8", accentTextHex: "#141824",
            glassTintHex: "#252532", gridDotHex: "#DCD7BA", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "kana-lotus", name: "Lotus", backgroundHex: "#F2ECBC", foregroundHex: "#3D3D4E"),
            CardColorPreset(id: "kana-wave", name: "Wave", backgroundHex: "#1F1F28", foregroundHex: "#DCD7BA"),
            CardColorPreset(id: "kana-sakura", name: "Blossom", backgroundHex: "#F3E1E7", foregroundHex: "#692B40"),
            CardColorPreset(id: "kana-spring", name: "Bamboo", backgroundHex: "#E4ECDF", foregroundHex: "#2F472B")
        ]
    )

    // MARK: 10. Gruvbox (Retro Warm Cream ↔ Charcoal)
    public static let gruvbox = AppTheme(
        id: "gruvbox",
        name: "Gruvbox",
        tagline: "Warm earthy 70s groove & burnished amber",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .industrialMatte,
            panelCornerRadius: 12, cardCornerRadius: 10, controlCornerRadius: 7,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#282828", backdropOpacity: 0.24, backdropOpaqueHex: "#EBDBB2",
            panelSurfaceHex: "#FBF1C7", panelHeaderHex: "#F2E5BC", inputBackgroundHex: "#FDF8E0",
            subtleFillHex: "#EBDBB2", borderHex: "#D5C4A1", strongBorderHex: "#665C54",
            textPrimaryHex: "#3C3836", textSecondaryHex: "#5D544D", textTertiaryHex: "#7C6F64",
            accentHex: "#AF3A03", accentTextHex: "#FFFFFF",
            glassTintHex: "#F9F5D7", gridDotHex: "#665C54", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#141617", backdropOpacity: 0.48, backdropOpaqueHex: "#1D2021",
            panelSurfaceHex: "#282828", panelHeaderHex: "#1F1F1F", inputBackgroundHex: "#1D2021",
            subtleFillHex: "#3C3836", borderHex: "#504945", strongBorderHex: "#A89984",
            textPrimaryHex: "#EBDBB2", textSecondaryHex: "#C5B492", textTertiaryHex: "#9A8B73",
            accentHex: "#FE8019", accentTextHex: "#1D140B",
            glassTintHex: "#32302F", gridDotHex: "#D5C4A1", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "gruv-cream", name: "Parchment", backgroundHex: "#FBF1C7", foregroundHex: "#3C3836"),
            CardColorPreset(id: "gruv-dark", name: "Espresso", backgroundHex: "#282828", foregroundHex: "#EBDBB2"),
            CardColorPreset(id: "gruv-aqua", name: "Patina", backgroundHex: "#E1ECE2", foregroundHex: "#2C4A34"),
            CardColorPreset(id: "gruv-ochre", name: "Ochre", backgroundHex: "#F7E5BE", foregroundHex: "#5C3D0E")
        ]
    )

    // MARK: 11. Solarized (CIELAB Light ↔ Deep Teal Dark)
    public static let solarized = AppTheme(
        id: "solarized",
        name: "Solarized",
        tagline: "Precision CIELAB light parchment & deep ocean teal",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#002B36", backdropOpacity: 0.22, backdropOpaqueHex: "#EEE8D5",
            panelSurfaceHex: "#FDF6E3", panelHeaderHex: "#EEE8D5", inputBackgroundHex: "#FFFDF5",
            subtleFillHex: "#E8E1CC", borderHex: "#D8D0B8", strongBorderHex: "#586E75",
            textPrimaryHex: "#073642", textSecondaryHex: "#486067", textTertiaryHex: "#6B8288",
            accentHex: "#1E74B3", accentTextHex: "#FFFFFF",
            glassTintHex: "#FDF6E3", gridDotHex: "#586E75", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#001920", backdropOpacity: 0.48, backdropOpaqueHex: "#002029",
            panelSurfaceHex: "#002B36", panelHeaderHex: "#073642", inputBackgroundHex: "#00222B",
            subtleFillHex: "#0D4250", borderHex: "#1A5362", strongBorderHex: "#839496",
            textPrimaryHex: "#EEE8D5", textSecondaryHex: "#A4B3B5", textTertiaryHex: "#7A8F92",
            accentHex: "#2AA198", accentTextHex: "#001F1D",
            glassTintHex: "#073642", gridDotHex: "#93A1A1", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "sol-light", name: "Base3", backgroundHex: "#FDF6E3", foregroundHex: "#073642"),
            CardColorPreset(id: "sol-dark", name: "Base03", backgroundHex: "#002B36", foregroundHex: "#EEE8D5"),
            CardColorPreset(id: "sol-cyan", name: "Lagoon", backgroundHex: "#DEF0EE", foregroundHex: "#0E4C47"),
            CardColorPreset(id: "sol-violet", name: "Violet", backgroundHex: "#E8E8F7", foregroundHex: "#393C7A")
        ]
    )

    // MARK: 12. Dracula (Alucard ↔ Classic)
    public static let dracula = AppTheme(
        id: "dracula",
        name: "Dracula",
        tagline: "Vibrant Alucard daylight & iconic violet midnight",
        category: .classics,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .system, materialStyle: .luminousGlass,
            panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#282A36", backdropOpacity: 0.24, backdropOpaqueHex: "#EFE9D8",
            panelSurfaceHex: "#FFFDF5", panelHeaderHex: "#F5F0E1", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#EFE9D8", borderHex: "#DDD5C1", strongBorderHex: "#555066",
            textPrimaryHex: "#22212C", textSecondaryHex: "#555269", textTertiaryHex: "#7B7791",
            accentHex: "#644AC9", accentTextHex: "#FFFFFF",
            glassTintHex: "#FFFDF5", gridDotHex: "#6272A4", shadowOpacity: 0.16
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#14151C", backdropOpacity: 0.50, backdropOpaqueHex: "#1B1C25",
            panelSurfaceHex: "#282A36", panelHeaderHex: "#21222C", inputBackgroundHex: "#1E1F29",
            subtleFillHex: "#383B4C", borderHex: "#4B4F66", strongBorderHex: "#9DA8D4",
            textPrimaryHex: "#F8F8F2", textSecondaryHex: "#BCC2DC", textTertiaryHex: "#8C95BA",
            accentHex: "#BD93F9", accentTextHex: "#1C1829",
            glassTintHex: "#2E3040", gridDotHex: "#BD93F9", glowHex: "#BD93F9", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "drac-night", name: "Nosferatu", backgroundHex: "#282A36", foregroundHex: "#F8F8F2"),
            CardColorPreset(id: "drac-alucard", name: "Alucard", backgroundHex: "#FFFBEB", foregroundHex: "#282A36"),
            CardColorPreset(id: "drac-orchid", name: "Orchid", backgroundHex: "#F5E2F2", foregroundHex: "#5E1E52"),
            CardColorPreset(id: "drac-mint", name: "Spectral", backgroundHex: "#DEF7EA", foregroundHex: "#144D31")
        ]
    )

    // MARK: 13. Everforest (Botanical Soft Light ↔ Moss Dark)
    public static let everforest = AppTheme(
        id: "everforest",
        name: "Everforest",
        tagline: "Organic botanical moss & eye-soothing forest tones",
        category: .nature,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .frostedGlass,
            panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#272E33", backdropOpacity: 0.22, backdropOpaqueHex: "#EFEBD4",
            panelSurfaceHex: "#FDF6E3", panelHeaderHex: "#F4F0D9", inputBackgroundHex: "#FFFDF5",
            subtleFillHex: "#ECE7CE", borderHex: "#DCD6BA", strongBorderHex: "#5C6A72",
            textPrimaryHex: "#3A464C", textSecondaryHex: "#5C6A72", textTertiaryHex: "#7D8B8E",
            accentHex: "#5C7A1F", accentTextHex: "#FFFFFF",
            glassTintHex: "#F8F3DF", gridDotHex: "#5C6A72", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#161B1E", backdropOpacity: 0.46, backdropOpaqueHex: "#1E2326",
            panelSurfaceHex: "#2D353B", panelHeaderHex: "#272E33", inputBackgroundHex: "#232A2E",
            subtleFillHex: "#38434A", borderHex: "#4A565D", strongBorderHex: "#9DA9A0",
            textPrimaryHex: "#D3C6AA", textSecondaryHex: "#AEB7A8", textTertiaryHex: "#859289",
            accentHex: "#A7C080", accentTextHex: "#1E2617",
            glassTintHex: "#323B41", gridDotHex: "#A7C080", shadowOpacity: 0.46
        ),
        cardPresets: [
            CardColorPreset(id: "ef-meadow", name: "Meadow", backgroundHex: "#F4F0D9", foregroundHex: "#3A464C"),
            CardColorPreset(id: "ef-canopy", name: "Canopy", backgroundHex: "#2D353B", foregroundHex: "#D3C6AA"),
            CardColorPreset(id: "ef-lichen", name: "Lichen", backgroundHex: "#E3ECD9", foregroundHex: "#314421"),
            CardColorPreset(id: "ef-cedar", name: "Cedar", backgroundHex: "#F3E4D5", foregroundHex: "#593722")
        ]
    )

    // MARK: 14. Ayu Mirage (Golden Sunlight ↔ Deep Slate Mirage)
    public static let ayuMirage = AppTheme(
        id: "ayu-mirage",
        name: "Ayu Mirage",
        tagline: "Warm sunlit minimal light & golden-hour twilight slate",
        category: .nature,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system, materialStyle: .luminousGlass,
            panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1F2430", backdropOpacity: 0.20, backdropOpaqueHex: "#ECEEF2",
            panelSurfaceHex: "#FCFCFC", panelHeaderHex: "#F3F4F6", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#ECEEF2", borderHex: "#DCE0E6", strongBorderHex: "#575F66",
            textPrimaryHex: "#2C323B", textSecondaryHex: "#5C6570", textTertiaryHex: "#828A94",
            accentHex: "#A85800", accentTextHex: "#FFFFFF",
            glassTintHex: "#FCFCFC", gridDotHex: "#575F66", shadowOpacity: 0.14
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#10131A", backdropOpacity: 0.48, backdropOpaqueHex: "#171B24",
            panelSurfaceHex: "#1F2430", panelHeaderHex: "#1A1E29", inputBackgroundHex: "#171B24",
            subtleFillHex: "#2B3142", borderHex: "#3B4358", strongBorderHex: "#9BA3B4",
            textPrimaryHex: "#DFDDD6", textSecondaryHex: "#ACB2BF", textTertiaryHex: "#7E8696",
            accentHex: "#FFCC66", accentTextHex: "#241905",
            glassTintHex: "#252B39", gridDotHex: "#FFCC66", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "ayu-sun", name: "Sunlight", backgroundHex: "#FFF9EC", foregroundHex: "#4D3714"),
            CardColorPreset(id: "ayu-mirage", name: "Mirage", backgroundHex: "#1F2430", foregroundHex: "#DFDDD6"),
            CardColorPreset(id: "ayu-breeze", name: "Breeze", backgroundHex: "#E4F1FA", foregroundHex: "#1C3F59"),
            CardColorPreset(id: "ayu-coral", name: "Coral", backgroundHex: "#FCE6E3", foregroundHex: "#612520")
        ]
    )

    // MARK: 15. Coastal Mist (Pacific Sea-Glass & Deep Fjord)
    public static let coastalMist = AppTheme(
        id: "coastal-mist",
        name: "Coastal Mist",
        tagline: "Pacific sea-glass light & calm deep fjord blue",
        category: .nature,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .system, materialStyle: .luminousGlass,
            panelCornerRadius: 17, cardCornerRadius: 15, controlCornerRadius: 10,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#0E2029", backdropOpacity: 0.22, backdropOpaqueHex: "#DCE9ED",
            panelSurfaceHex: "#F2F7F9", panelHeaderHex: "#E6F0F3", inputBackgroundHex: "#FAFCFD",
            subtleFillHex: "#DFECF0", borderHex: "#C9DCE2", strongBorderHex: "#3B6470",
            textPrimaryHex: "#132E36", textSecondaryHex: "#3F5E68", textTertiaryHex: "#64828C",
            accentHex: "#0B6E8A", accentTextHex: "#FFFFFF",
            glassTintHex: "#EEF6F8", gridDotHex: "#2A5866", shadowOpacity: 0.15
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#071217", backdropOpacity: 0.48, backdropOpaqueHex: "#0C181E",
            panelSurfaceHex: "#12222A", panelHeaderHex: "#0E1C23", inputBackgroundHex: "#0C181E",
            subtleFillHex: "#1D323D", borderHex: "#2B4654", strongBorderHex: "#82A8BA",
            textPrimaryHex: "#E3F2F7", textSecondaryHex: "#A6C2CE", textTertiaryHex: "#7A98A6",
            accentHex: "#38BDF8", accentTextHex: "#08202E",
            glassTintHex: "#172B35", gridDotHex: "#38BDF8", glowHex: "#38BDF8", shadowOpacity: 0.48
        ),
        cardPresets: [
            CardColorPreset(id: "coast-foam", name: "Seafoam", backgroundHex: "#E7F4F6", foregroundHex: "#163C45"),
            CardColorPreset(id: "coast-fjord", name: "Fjord", backgroundHex: "#142731", foregroundHex: "#E3F2F7"),
            CardColorPreset(id: "coast-drift", name: "Driftwood", backgroundHex: "#F0EAE1", foregroundHex: "#453A2E"),
            CardColorPreset(id: "coast-kelp", name: "Kelp", backgroundHex: "#DFEFE8", foregroundHex: "#1D4537")
        ]
    )

    // MARK: 16. Monokai Pro (Studio Paper ↔ Filtered Octagon)
    public static let monokaiPro = AppTheme(
        id: "monokai-pro",
        name: "Monokai Pro",
        tagline: "Studio-filtered charcoal octagon & vivid berry-gold",
        category: .expressive,
        traits: ThemeStyleTraits(
            titleFont: .system, bodyFont: .system,
            panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
            borderWidth: 1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#282A3A", backdropOpacity: 0.22, backdropOpaqueHex: "#ECEAE4",
            panelSurfaceHex: "#FAF8F5", panelHeaderHex: "#F1EEE8", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#ECE8E1", borderHex: "#DBD6CC", strongBorderHex: "#5B565C",
            textPrimaryHex: "#2C292D", textSecondaryHex: "#5E5A60", textTertiaryHex: "#837F85",
            accentHex: "#C72E5B", accentTextHex: "#FFFFFF",
            glassTintHex: "#FAF8F5", gridDotHex: "#5B565C", shadowOpacity: 0.15
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#14151F", backdropOpacity: 0.50, backdropOpaqueHex: "#1B1C28",
            panelSurfaceHex: "#282A3A", panelHeaderHex: "#212230", inputBackgroundHex: "#1E1F2B",
            subtleFillHex: "#36394F", borderHex: "#4A4E69", strongBorderHex: "#9CA2BC",
            textPrimaryHex: "#EAF2F1", textSecondaryHex: "#B5C0C0", textTertiaryHex: "#879299",
            accentHex: "#FF657A", accentTextHex: "#240B11",
            glassTintHex: "#2F3245", gridDotHex: "#FFD866", glowHex: "#FF657A", shadowOpacity: 0.50
        ),
        cardPresets: [
            CardColorPreset(id: "mono-pro-oct", name: "Octagon", backgroundHex: "#282A3A", foregroundHex: "#EAF2F1"),
            CardColorPreset(id: "mono-pro-berry", name: "Berry", backgroundHex: "#FCE4EA", foregroundHex: "#691930"),
            CardColorPreset(id: "mono-pro-gold", name: "Spectrum", backgroundHex: "#FDF4D7", foregroundHex: "#54410E"),
            CardColorPreset(id: "mono-pro-mint", name: "Mint", backgroundHex: "#E2F4EB", foregroundHex: "#1D4A38")
        ]
    )

    // MARK: 17. Synthwave '84 (Vapor Dawn ↔ Neon Void)
    public static let synthwave84 = AppTheme(
        id: "synthwave-84",
        name: "Synthwave ’84",
        tagline: "Retro-futuristic outrun indigo, magenta & laser cyan",
        category: .expressive,
        traits: ThemeStyleTraits(
            titleFont: .rounded, bodyFont: .system, materialStyle: .prismGlass,
            panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
            borderWidth: 1.1, prefersGlassChrome: true
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1A0933", backdropOpacity: 0.25, backdropOpaqueHex: "#EFE2FA",
            panelSurfaceHex: "#FAF2FF", panelHeaderHex: "#F1E3FC", inputBackgroundHex: "#FFFFFF",
            subtleFillHex: "#EBDAF8", borderHex: "#D8BDF0", strongBorderHex: "#63388A",
            textPrimaryHex: "#2B144A", textSecondaryHex: "#5D3B82", textTertiaryHex: "#8261A6",
            accentHex: "#C2186A", accentTextHex: "#FFFFFF",
            glassTintHex: "#F7EBFF", gridDotHex: "#8A2BE2", glowHex: "#D946EF", shadowOpacity: 0.18
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#090214", backdropOpacity: 0.54, backdropOpaqueHex: "#0E0521",
            panelSurfaceHex: "#190E33", panelHeaderHex: "#130A29", inputBackgroundHex: "#110824",
            subtleFillHex: "#29184F", borderHex: "#44287A", strongBorderHex: "#B58CEB",
            textPrimaryHex: "#F5ECFF", textSecondaryHex: "#C6B0E3", textTertiaryHex: "#967BB8",
            accentHex: "#FF42A1", accentTextHex: "#1E0515",
            glassTintHex: "#241347", gridDotHex: "#00E5FF", glowHex: "#FF42A1", shadowOpacity: 0.56
        ),
        cardPresets: [
            CardColorPreset(id: "sw-void", name: "Outrun", backgroundHex: "#1C103A", foregroundHex: "#F5ECFF"),
            CardColorPreset(id: "sw-magenta", name: "Laser Pink", backgroundHex: "#FCE3F1", foregroundHex: "#691243"),
            CardColorPreset(id: "sw-cyan", name: "Holo Cyan", backgroundHex: "#DCF9FD", foregroundHex: "#0F4A57"),
            CardColorPreset(id: "sw-sunset", name: "Sunset", backgroundHex: "#FEEAD8", foregroundHex: "#6B2D0F")
        ]
    )

    // MARK: 18. Amber Terminal (Archival Vellum ↔ CRT Phosphor)
    public static let amberTerminal = AppTheme(
        id: "amber-terminal",
        name: "Amber Terminal",
        tagline: "Tactile monospace craft, ledger vellum & CRT phosphor",
        category: .expressive,
        traits: ThemeStyleTraits(
            titleFont: .monospaced, bodyFont: .system, materialStyle: .crtPhosphor,
            panelCornerRadius: 8, cardCornerRadius: 7, controlCornerRadius: 5,
            borderWidth: 1, prefersGlassChrome: false
        ),
        light: ThemeModePalette(
            backdropScrimHex: "#1C140A", backdropOpacity: 0.24, backdropOpaqueHex: "#EAE1CF",
            panelSurfaceHex: "#F7F2E7", panelHeaderHex: "#EDE5D4", inputBackgroundHex: "#FDFBF5",
            subtleFillHex: "#E8DEC9", borderHex: "#D4C6AA", strongBorderHex: "#6B532C",
            textPrimaryHex: "#2B2010", textSecondaryHex: "#614D2E", textTertiaryHex: "#87714E",
            accentHex: "#A84E06", accentTextHex: "#FFFFFF",
            glassTintHex: "#F5EFE0", gridDotHex: "#6E5224", shadowOpacity: 0.15
        ),
        dark: ThemeModePalette(
            backdropScrimHex: "#080603", backdropOpacity: 0.56, backdropOpaqueHex: "#0E0B07",
            panelSurfaceHex: "#15120D", panelHeaderHex: "#1C1811", inputBackgroundHex: "#0F0D09",
            subtleFillHex: "#262016", borderHex: "#3D3221", strongBorderHex: "#B88C44",
            textPrimaryHex: "#F7C96E", textSecondaryHex: "#C79E54", textTertiaryHex: "#96753C",
            accentHex: "#FFB000", accentTextHex: "#1A1203",
            glassTintHex: "#211B12", gridDotHex: "#FFB000", glowHex: "#FFB000", shadowOpacity: 0.55
        ),
        cardPresets: [
            CardColorPreset(id: "crt-phosphor", name: "Phosphor", backgroundHex: "#17130C", foregroundHex: "#F7C96E"),
            CardColorPreset(id: "crt-vellum", name: "Ledger", backgroundHex: "#F7F2E7", foregroundHex: "#2B2010"),
            CardColorPreset(id: "crt-green", name: "P31 Green", backgroundHex: "#101B14", foregroundHex: "#7EE787"),
            CardColorPreset(id: "crt-copper", name: "Copper", backgroundHex: "#F5E5CE", foregroundHex: "#57330E")
        ]
    )
}
