import SwiftUI
import AppKit

// MARK: - Unified 3-State Binding & Composable Appearance Knobs

/// Determines how a `Card` or `SpatialZone` resolves its visual appearance:
/// - `workspace`: Default for every new/uncustomized element. Dynamically follows the owning profile's
///   active workspace theme (updating live whenever the workspace switches themes or its theme is edited).
/// - `theme`: Points live by `themeId` to a specific built-in theme OR saved `My Themes` custom theme.
///   Immune to workspace theme switches, yet updates live whenever that referenced theme is edited.
/// - `custom`: Per-element custom knobs snapshot. Triggered automatically on any individual appearance tweak
///   and completely immune to workspace or theme edits until rebound to `workspace` or a `theme`.
public enum ElementAppearanceSource: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case workspace
    case theme
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .workspace: return "Workspace Theme"
        case .theme: return "Theme"
        case .custom: return "Custom"
        }
    }
}

/// Distinct structural frame & decorative surface styling treatments derived from Summon's
/// Lumen design system and Desktop Theme Study (`design/desktop-theme-study`).
/// All frame styles render via lightweight native shapes/gradients without changing hit areas or layout padding.
public enum CardFrameStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case standard
    case spectralRim
    case cutMetal
    case boundLeaf
    case ticketMark
    case draftingSheet
    case photoMount
    case keycapBevel
    case decoDouble
    case steppedShell
    case recessedBay
    case inkedHalftone
    case seaGlass

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .standard: return "Standard"
        case .spectralRim: return "Spectral Rim"
        case .cutMetal: return "Cut Metal"
        case .boundLeaf: return "Bound Leaf"
        case .ticketMark: return "Bench Ticket"
        case .draftingSheet: return "Drafting Sheet"
        case .photoMount: return "Photo Mount"
        case .keycapBevel: return "Keycap Dish"
        case .decoDouble: return "Deco Double"
        case .steppedShell: return "Stepped Shell"
        case .recessedBay: return "Recessed Bay"
        case .inkedHalftone: return "Inked Panel"
        case .seaGlass: return "Sea Glass"
        }
    }

    public var shortDescription: String {
        switch self {
        case .standard: return "Clean hairline perimeter"
        case .spectralRim: return "Iridescent prismatic edge"
        case .cutMetal: return "Machined top lip & alloy edge"
        case .boundLeaf: return "Left binding rule & leaf stack"
        case .ticketMark: return "Registration tab & crisp edge"
        case .draftingSheet: return "Corner fold mark & technical offset"
        case .photoMount: return "Bold frame & corner photo tabs"
        case .keycapBevel: return "Sculpted keycap rim & deep lip"
        case .decoDouble: return "Architectural inset double rule"
        case .steppedShell: return "Cartridge shell with deep base"
        case .recessedBay: return "Recessed hardware rack inset"
        case .inkedHalftone: return "Bold inked outline & offset shadow"
        case .seaGlass: return "Soft luminous tumbled-glass rim"
        }
    }

    public var symbolName: String {
        switch self {
        case .standard: return "rectangle"
        case .spectralRim: return "rainbow"
        case .cutMetal: return "menubar.rectangle"
        case .boundLeaf: return "book.closed"
        case .ticketMark: return "ticket"
        case .draftingSheet: return "ruler"
        case .photoMount: return "photo.artframe"
        case .keycapBevel: return "command.square"
        case .decoDouble: return "square.on.square"
        case .steppedShell: return "gamecontroller"
        case .recessedBay: return "slider.vertical.3"
        case .inkedHalftone: return "rectangle.portrait.on.rectangle.portrait"
        case .seaGlass: return "drop"
        }
    }
}

/// Border stroke treatment independently selectable per theme, card, or spatial zone.
public enum SurfaceBorderStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case solid
    case dashed
    case double
    case accentRail
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .solid: return "Solid"
        case .dashed: return "Dashed"
        case .double: return "Double"
        case .accentRail: return "Accent Rail"
        case .none: return "None"
        }
    }
}

/// Drop-shadow elevation treatment independently selectable per theme, card, or spatial zone.
public enum SurfaceShadowStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case ambient
    case none
    case crispOffset
    case elevated

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ambient: return "Ambient"
        case .none: return "Flat"
        case .crispOffset: return "Crisp Offset"
        case .elevated: return "Elevated"
        }
    }
}

/// Cross-platform canonical bundled font family IDs synced identically across macOS and Windows.
public enum SurfaceFontFamily: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case geist = "geist"
    case geistMono = "geist-mono"
    case spaceGrotesk = "space-grotesk"
    case fraunces = "fraunces"
    case nunito = "nunito"
    case jetBrainsMono = "jetbrains-mono"
    case unbounded = "unbounded"
    case syne = "syne"
    case instrumentSans = "instrument-sans"
    case newsreader = "newsreader"
    case crimsonPro = "crimson-pro"
    case cinzel = "cinzel"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .geist: return "Geist"
        case .geistMono: return "Geist Mono"
        case .spaceGrotesk: return "Space Grotesk"
        case .fraunces: return "Fraunces"
        case .nunito: return "Nunito"
        case .jetBrainsMono: return "JetBrains Mono"
        case .unbounded: return "Unbounded"
        case .syne: return "Syne"
        case .instrumentSans: return "Instrument Sans"
        case .newsreader: return "Newsreader"
        case .crimsonPro: return "Crimson Pro"
        case .cinzel: return "Cinzel"
        }
    }

    /// Exact PostScript name registered from `Summon/Resources/Fonts/*.ttf`.
    public var macPostScriptName: String {
        switch self {
        case .geist: return "Geist"
        case .geistMono: return "Geist Mono"
        case .spaceGrotesk: return "SpaceGroteskLight-SemiBold"
        case .fraunces: return "Fraunces-Medium"
        case .nunito: return "Nunito ExtraLight"
        case .jetBrainsMono: return "JetBrainsMono-Bold"
        case .unbounded: return "Unbounded-Bold"
        case .syne: return "Syne-Bold"
        case .instrumentSans: return "InstrumentSans-SemiBold"
        case .newsreader: return "Newsreader 16pt 18pt"
        case .crimsonPro: return "CrimsonPro-SemiBold"
        case .cinzel: return "Cinzel-SemiBold"
        }
    }

    public var fallbackStyle: ThemeFontStyle {
        switch self {
        case .geist, .spaceGrotesk, .unbounded, .syne, .instrumentSans:
            return .system
        case .fraunces, .newsreader, .crimsonPro, .cinzel:
            return .serif
        case .nunito:
            return .rounded
        case .geistMono, .jetBrainsMono:
            return .monospaced
        }
    }

    /// Maps either a canonical cross-OS ID (`"space-grotesk"`) or a macOS PostScript name
    /// (`"SpaceGroteskLight-SemiBold"`) to a `SurfaceFontFamily`.
    public static func fromStoredName(_ raw: String?) -> SurfaceFontFamily? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let direct = SurfaceFontFamily(rawValue: raw.lowercased()) {
            return direct
        }
        let lower = raw.lowercased()
        for family in allCases {
            if family.macPostScriptName.lowercased() == lower || family.displayName.lowercased() == lower {
                return family
            }
        }
        return nil
    }
}

/// Independent color and translucency knobs for a single appearance mode (Light OR Dark).
public struct SurfaceModeAppearance: Codable, Equatable, Hashable, Sendable {
    public var backgroundColorHex: String?
    public var backgroundOpacity: Double?
    public var foregroundColorHex: String?
    public var accentColorHex: String?
    public var borderColorHex: String?

    public init(
        backgroundColorHex: String? = nil,
        backgroundOpacity: Double? = nil,
        foregroundColorHex: String? = nil,
        accentColorHex: String? = nil,
        borderColorHex: String? = nil
    ) {
        self.backgroundColorHex = backgroundColorHex.map(ColorPalette.normalizeHex)
        self.backgroundOpacity = backgroundOpacity.map { max(0.0, min(1.0, $0)) }
        self.foregroundColorHex = foregroundColorHex.map(ColorPalette.normalizeHex)
        self.accentColorHex = accentColorHex.map(ColorPalette.normalizeHex)
        self.borderColorHex = borderColorHex.map(ColorPalette.normalizeHex)
    }

    public var isEmpty: Bool {
        backgroundColorHex == nil &&
        backgroundOpacity == nil &&
        foregroundColorHex == nil &&
        accentColorHex == nil &&
        borderColorHex == nil
    }

    /// Returns a merged mode spec where non-nil values on `self` override `base`.
    public func merging(over base: SurfaceModeAppearance) -> SurfaceModeAppearance {
        SurfaceModeAppearance(
            backgroundColorHex: backgroundColorHex ?? base.backgroundColorHex,
            backgroundOpacity: backgroundOpacity ?? base.backgroundOpacity,
            foregroundColorHex: foregroundColorHex ?? base.foregroundColorHex,
            accentColorHex: accentColorHex ?? base.accentColorHex,
            borderColorHex: borderColorHex ?? base.borderColorHex
        )
    }
}

/// Complete, composable set of visual knobs shared identically by:
/// 1. Every Theme's default Card appearance (`ThemeOverrides.cardDefaults`)
/// 2. Every Theme's default Spatial Zone appearance (`ThemeOverrides.zoneDefaults`)
/// 3. Any individually customized Card or Spatial Zone (`ElementAppearanceConfig.customStyle`)
public struct ComponentAppearanceSpec: Codable, Equatable, Hashable, Sendable {
    public var light: SurfaceModeAppearance
    public var dark: SurfaceModeAppearance
    public var materialStyle: ThemeMaterialStyle?
    public var frameStyle: CardFrameStyle?
    public var blurStyle: BackdropBlurStyle?
    public var blurIntensity: Double?
    public var borderStyle: SurfaceBorderStyle?
    public var borderWidth: Double?
    public var cornerRadius: Double?
    public var shadowStyle: SurfaceShadowStyle?
    public var titleFontStyle: ThemeFontStyle?
    public var titleFontFamily: String?
    public var bodyFontStyle: ThemeFontStyle?
    public var bodyFontFamily: String?

    public init(
        light: SurfaceModeAppearance = SurfaceModeAppearance(),
        dark: SurfaceModeAppearance = SurfaceModeAppearance(),
        materialStyle: ThemeMaterialStyle? = nil,
        frameStyle: CardFrameStyle? = nil,
        blurStyle: BackdropBlurStyle? = nil,
        blurIntensity: Double? = nil,
        borderStyle: SurfaceBorderStyle? = nil,
        borderWidth: Double? = nil,
        cornerRadius: Double? = nil,
        shadowStyle: SurfaceShadowStyle? = nil,
        titleFontStyle: ThemeFontStyle? = nil,
        titleFontFamily: String? = nil,
        bodyFontStyle: ThemeFontStyle? = nil,
        bodyFontFamily: String? = nil
    ) {
        self.light = light
        self.dark = dark
        self.materialStyle = materialStyle
        self.frameStyle = frameStyle
        self.blurStyle = blurStyle
        self.blurIntensity = blurIntensity.map { max(0.0, min(1.0, $0)) }
        self.borderStyle = borderStyle
        self.borderWidth = borderWidth.map { max(0.0, min(4.0, $0)) }
        self.cornerRadius = cornerRadius.map { max(0.0, min(24.0, $0)) }
        self.shadowStyle = shadowStyle
        self.titleFontStyle = titleFontStyle
        self.titleFontFamily = titleFontFamily
        self.bodyFontStyle = bodyFontStyle
        self.bodyFontFamily = bodyFontFamily
    }

    private enum CodingKeys: String, CodingKey {
        case light, dark
        case materialStyle, frameStyle, blurStyle, blurIntensity
        case borderStyle, borderWidth, cornerRadius, shadowStyle
        case titleFontStyle, titleFontFamily, bodyFontStyle, bodyFontFamily
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.light = try c.decodeIfPresent(SurfaceModeAppearance.self, forKey: .light) ?? SurfaceModeAppearance()
        self.dark = try c.decodeIfPresent(SurfaceModeAppearance.self, forKey: .dark) ?? SurfaceModeAppearance()
        self.materialStyle = try c.decodeIfPresent(ThemeMaterialStyle.self, forKey: .materialStyle)
        self.frameStyle = try c.decodeIfPresent(CardFrameStyle.self, forKey: .frameStyle)
        self.blurStyle = try c.decodeIfPresent(BackdropBlurStyle.self, forKey: .blurStyle)
        self.blurIntensity = try c.decodeIfPresent(Double.self, forKey: .blurIntensity).map { max(0.0, min(1.0, $0)) }
        self.borderStyle = try c.decodeIfPresent(SurfaceBorderStyle.self, forKey: .borderStyle)
        self.borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth).map { max(0.0, min(4.0, $0)) }
        self.cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius).map { max(0.0, min(24.0, $0)) }
        self.shadowStyle = try c.decodeIfPresent(SurfaceShadowStyle.self, forKey: .shadowStyle)
        self.titleFontStyle = try c.decodeIfPresent(ThemeFontStyle.self, forKey: .titleFontStyle)
        self.titleFontFamily = try c.decodeIfPresent(String.self, forKey: .titleFontFamily)
        self.bodyFontStyle = try c.decodeIfPresent(ThemeFontStyle.self, forKey: .bodyFontStyle)
        self.bodyFontFamily = try c.decodeIfPresent(String.self, forKey: .bodyFontFamily)
    }

    public var isEmpty: Bool {
        light.isEmpty &&
        dark.isEmpty &&
        materialStyle == nil &&
        frameStyle == nil &&
        blurStyle == nil &&
        blurIntensity == nil &&
        borderStyle == nil &&
        borderWidth == nil &&
        cornerRadius == nil &&
        shadowStyle == nil &&
        titleFontStyle == nil &&
        titleFontFamily == nil &&
        bodyFontStyle == nil &&
        bodyFontFamily == nil
    }

    /// Returns a merged spec where non-nil fields on `self` take precedence over `base`.
    /// When `self` specifies a font style without a bundled family, it intentionally clears `base`'s bundled family
    /// so switching to a system font style never inherits a bundled font from the underlying theme.
    public func merging(over base: ComponentAppearanceSpec) -> ComponentAppearanceSpec {
        let mergedTitleFamily: String? = {
            if let family = titleFontFamily { return family }
            if titleFontStyle != nil { return nil }
            return base.titleFontFamily
        }()
        let mergedBodyFamily: String? = {
            if let family = bodyFontFamily { return family }
            if bodyFontStyle != nil { return nil }
            return base.bodyFontFamily
        }()
        return ComponentAppearanceSpec(
            light: light.merging(over: base.light),
            dark: dark.merging(over: base.dark),
            materialStyle: materialStyle ?? base.materialStyle,
            frameStyle: frameStyle ?? base.frameStyle,
            blurStyle: blurStyle ?? base.blurStyle,
            blurIntensity: blurIntensity ?? base.blurIntensity,
            borderStyle: borderStyle ?? base.borderStyle,
            borderWidth: borderWidth ?? base.borderWidth,
            cornerRadius: cornerRadius ?? base.cornerRadius,
            shadowStyle: shadowStyle ?? base.shadowStyle,
            titleFontStyle: titleFontStyle ?? base.titleFontStyle,
            titleFontFamily: mergedTitleFamily,
            bodyFontStyle: bodyFontStyle ?? base.bodyFontStyle,
            bodyFontFamily: mergedBodyFamily
        )
    }
}

/// Persisted per-element appearance binding stored on `Card.appearance` and `SpatialZone.appearance`.
public struct ElementAppearanceConfig: Codable, Equatable, Hashable, Sendable {
    public var source: ElementAppearanceSource
    public var themeId: String?
    public var customStyle: ComponentAppearanceSpec?

    public init(
        source: ElementAppearanceSource = .workspace,
        themeId: String? = nil,
        customStyle: ComponentAppearanceSpec? = nil
    ) {
        self.source = source
        self.themeId = source == .theme ? themeId : nil
        self.customStyle = source == .custom ? (customStyle ?? ComponentAppearanceSpec()) : nil
    }

    public static let workspaceDefault = ElementAppearanceConfig(source: .workspace)

    public static func theme(_ themeId: String) -> ElementAppearanceConfig {
        ElementAppearanceConfig(source: .theme, themeId: themeId)
    }

    public static func custom(_ spec: ComponentAppearanceSpec) -> ElementAppearanceConfig {
        ElementAppearanceConfig(source: .custom, customStyle: spec)
    }
}

// MARK: - Resolved Runtime Render Contract

/// Immutable, O(1)-resolved visual appearance for rendering a single `Card` or `SpatialZone`
/// in the active Light or Dark color scheme, plus its paired Light+Dark `fullSpec` snapshot
/// so transitioning from `.workspace` or `.theme` to `.custom` never jumps visually.
public struct ResolvedElementAppearance: Equatable, Sendable {
    public let source: ElementAppearanceSource
    public let effectiveThemeId: String
    public let effectiveThemeName: String
    public let isDark: Bool

    public let backgroundColorHex: String
    public let backgroundOpacity: Double
    public let foregroundColorHex: String
    public let accentColorHex: String
    public let borderColorHex: String

    public let materialStyle: ThemeMaterialStyle
    public let frameStyle: CardFrameStyle
    public let blurStyle: BackdropBlurStyle
    public let blurIntensity: Double
    public let borderStyle: SurfaceBorderStyle
    public let borderWidth: CGFloat
    public let cornerRadius: CGFloat
    public let shadowStyle: SurfaceShadowStyle

    public let titleFontStyle: ThemeFontStyle
    public let titleFontFamily: String?
    public let bodyFontStyle: ThemeFontStyle
    public let bodyFontFamily: String?

    /// Complete paired Light + Dark spec backing this resolved appearance.
    /// Used to seed `ElementAppearanceConfig.custom(...)` on the first knob edit with zero jump.
    public let fullSpec: ComponentAppearanceSpec

    public var backgroundColor: Color { ColorPalette.color(fromHex: backgroundColorHex) }
    public var foregroundColor: Color { ColorPalette.color(fromHex: foregroundColorHex) }
    public var accentColor: Color { ColorPalette.color(fromHex: accentColorHex) }
    public var borderColor: Color { ColorPalette.color(fromHex: borderColorHex) }

    public var hasLiveBlur: Bool {
        blurStyle != .none && blurIntensity >= 0.01
    }

    public var isBackgroundDark: Bool {
        ColorPalette.relativeLuminance(ofHex: backgroundColorHex) < 0.35
    }

    /// Synthesizes `ThemeStyleTraits` so `LumenFontRegistry.displayFont` & `bodyFont` resolve
    /// per-card and per-zone fonts seamlessly without duplicating font lookup logic.
    public var typographyTraits: ThemeStyleTraits {
        let resolvedTitlePS = SurfaceFontFamily.fromStoredName(titleFontFamily)?.macPostScriptName ?? titleFontFamily
        let resolvedBodyPS = SurfaceFontFamily.fromStoredName(bodyFontFamily)?.macPostScriptName ?? bodyFontFamily
        return ThemeStyleTraits(
            titleFont: titleFontStyle,
            bodyFont: bodyFontStyle,
            customTitleFontName: resolvedTitlePS,
            customBodyFontName: resolvedBodyPS,
            titleWeightValue: 600,
            titleTracking: -0.01,
            materialStyle: materialStyle,
            panelCornerRadius: cornerRadius,
            cardCornerRadius: cornerRadius,
            controlCornerRadius: min(8, cornerRadius),
            borderWidth: borderWidth,
            prefersGlassChrome: materialStyle.usesFrostedBackdrop,
            cardFrameStyle: frameStyle,
            borderStyle: borderStyle,
            shadowStyle: shadowStyle
        )
    }

    /// Resolves the Light or Dark mode sub-spec for the requested color scheme (used by editors & live previews).
    public func modeSpec(isDark: Bool) -> SurfaceModeAppearance {
        isDark ? fullSpec.dark : fullSpec.light
    }
}

// MARK: - Stateless O(1) Appearance Resolution Engine

public enum ElementAppearanceResolver {
    public static let defaultZoneLightOpacity: Double = 0.06
    public static let defaultZoneDarkOpacity: Double = 0.05
    public static let defaultZoneBlurStyle: BackdropBlurStyle = .clearFrost
    public static let defaultZoneBlurIntensity: Double = 0.12

    /// Produces the baseline full Light+Dark `ComponentAppearanceSpec` for Cards in a given theme + overrides.
    public static func defaultCardSpec(
        for theme: AppTheme,
        overrides: ThemeOverrides = ThemeOverrides(),
        surfaceEffect: SurfaceEffectPreference = .themeDefault
    ) -> ComponentAppearanceSpec {
        let materialized = overrides.isEmpty && surfaceEffect == .themeDefault
            ? theme
            : theme.applying(
                overrides: overrides,
                materialOverride: surfaceEffect == .themeDefault ? nil : surfaceEffect.resolvedMaterial(for: theme)
            )
        let effectiveMaterial = materialized.traits.materialStyle
        let defaultLightOpacity: Double = defaultCardFillOpacity(for: effectiveMaterial, isDark: false)
        let defaultDarkOpacity: Double = defaultCardFillOpacity(for: effectiveMaterial, isDark: true)
        let base = ComponentAppearanceSpec(
            light: SurfaceModeAppearance(
                backgroundColorHex: materialized.light.panelSurfaceHex,
                backgroundOpacity: defaultLightOpacity,
                foregroundColorHex: materialized.light.textPrimaryHex,
                accentColorHex: materialized.light.iconAccentHex,
                borderColorHex: materialized.light.borderHex
            ),
            dark: SurfaceModeAppearance(
                backgroundColorHex: materialized.dark.panelSurfaceHex,
                backgroundOpacity: defaultDarkOpacity,
                foregroundColorHex: materialized.dark.textPrimaryHex,
                accentColorHex: materialized.dark.iconAccentHex,
                borderColorHex: materialized.dark.borderHex
            ),
            materialStyle: effectiveMaterial,
            frameStyle: materialized.traits.cardFrameStyle,
            blurStyle: BackdropBlurStyle.none,
            blurIntensity: 0.0,
            borderStyle: materialized.traits.borderStyle,
            borderWidth: Double(materialized.traits.borderWidth),
            cornerRadius: Double(materialized.traits.cardCornerRadius),
            shadowStyle: materialized.traits.shadowStyle,
            titleFontStyle: materialized.traits.titleFont,
            titleFontFamily: SurfaceFontFamily.fromStoredName(materialized.traits.customTitleFontName)?.rawValue
                ?? materialized.traits.customTitleFontName,
            bodyFontStyle: materialized.traits.bodyFont,
            bodyFontFamily: SurfaceFontFamily.fromStoredName(materialized.traits.customBodyFontName)?.rawValue
                ?? materialized.traits.customBodyFontName
        )
        if let cardOverrides = overrides.cardDefaults, !cardOverrides.isEmpty {
            return cardOverrides.merging(over: base)
        }
        return base
    }

    /// Produces the baseline full Light+Dark `ComponentAppearanceSpec` for Spatial Zones in a given theme + overrides.
    /// Zones default to subtle, mostly-transparent light frosted glass (`Clear Frost`, `12%` blur, `5–6%` fill).
    public static func defaultZoneSpec(
        for theme: AppTheme,
        overrides: ThemeOverrides = ThemeOverrides()
    ) -> ComponentAppearanceSpec {
        let materialized = overrides.isEmpty ? theme : theme.applying(overrides: overrides)
        let base = ComponentAppearanceSpec(
            light: SurfaceModeAppearance(
                backgroundColorHex: materialized.light.panelSurfaceHex,
                backgroundOpacity: defaultZoneLightOpacity,
                foregroundColorHex: materialized.light.textPrimaryHex,
                accentColorHex: materialized.light.iconAccentHex,
                borderColorHex: materialized.light.borderHex
            ),
            dark: SurfaceModeAppearance(
                backgroundColorHex: materialized.dark.panelSurfaceHex,
                backgroundOpacity: defaultZoneDarkOpacity,
                foregroundColorHex: materialized.dark.textPrimaryHex,
                accentColorHex: materialized.dark.iconAccentHex,
                borderColorHex: materialized.dark.borderHex
            ),
            materialStyle: .frostedGlass,
            frameStyle: materialized.traits.cardFrameStyle == .standard ? .standard : materialized.traits.cardFrameStyle,
            blurStyle: defaultZoneBlurStyle,
            blurIntensity: defaultZoneBlurIntensity,
            borderStyle: materialized.traits.borderStyle,
            borderWidth: Double(max(1.0, materialized.traits.borderWidth)),
            cornerRadius: Double(max(10.0, materialized.traits.panelCornerRadius)),
            shadowStyle: .ambient,
            titleFontStyle: materialized.traits.titleFont,
            titleFontFamily: SurfaceFontFamily.fromStoredName(materialized.traits.customTitleFontName)?.rawValue
                ?? materialized.traits.customTitleFontName,
            bodyFontStyle: materialized.traits.bodyFont,
            bodyFontFamily: SurfaceFontFamily.fromStoredName(materialized.traits.customBodyFontName)?.rawValue
                ?? materialized.traits.customBodyFontName
        )
        if let zoneOverrides = overrides.zoneDefaults, !zoneOverrides.isEmpty {
            return zoneOverrides.merging(over: base)
        }
        return base
    }

    public static func defaultCardFillOpacity(for material: ThemeMaterialStyle, isDark: Bool) -> Double {
        switch material {
        case .clearGlass: return isDark ? 0.68 : 0.72
        case .frostedGlass: return isDark ? 0.82 : 0.86
        case .luminousGlass, .prismGlass: return isDark ? 0.88 : 0.90
        case .cleanFlat, .tactilePaper, .industrialMatte, .crtPhosphor: return 1.0
        }
    }

    /// Resolves a `Card`'s effective appearance in O(1) time.
    public static func resolveCard(
        _ card: Card,
        colorScheme: ColorScheme,
        profileThemeSettings: ProfileThemeSettings,
        customThemesById: [String: CustomTheme],
        liveEditedThemeSettings: ProfileThemeSettings? = nil
    ) -> ResolvedElementAppearance {
        let binding = card.effectiveAppearanceBinding
        return resolveElement(
            isZone: false,
            binding: binding,
            legacyColors: card.surfaceColors,
            legacyZoneStyle: nil,
            legacyZoneTint: nil,
            colorScheme: colorScheme,
            profileThemeSettings: profileThemeSettings,
            customThemesById: customThemesById,
            liveEditedThemeSettings: liveEditedThemeSettings
        )
    }

    /// Resolves a `SpatialZone`'s effective appearance in O(1) time.
    public static func resolveZone(
        _ zone: SpatialZone,
        colorScheme: ColorScheme,
        profileThemeSettings: ProfileThemeSettings,
        customThemesById: [String: CustomTheme],
        liveEditedThemeSettings: ProfileThemeSettings? = nil
    ) -> ResolvedElementAppearance {
        let binding = zone.effectiveAppearanceBinding
        return resolveElement(
            isZone: true,
            binding: binding,
            legacyColors: zone.hasCustomSurfaceColors ? zone.surfaceColors : nil,
            legacyZoneStyle: zone.surfaceStyle,
            legacyZoneTint: zone.tint,
            colorScheme: colorScheme,
            profileThemeSettings: profileThemeSettings,
            customThemesById: customThemesById,
            liveEditedThemeSettings: liveEditedThemeSettings
        )
    }

    /// Resolves any theme ID (built-in OR saved `CustomTheme`, or live-edited `CustomTheme` in Theme Studio)
    /// into its underlying `(AppTheme, ThemeOverrides, SurfaceEffectPreference, displayName)`.
    public static func resolveThemeBundle(
        themeId: String,
        customThemesById: [String: CustomTheme],
        liveEditedThemeSettings: ProfileThemeSettings? = nil
    ) -> (base: AppTheme, overrides: ThemeOverrides, surfaceEffect: SurfaceEffectPreference, id: String, name: String) {
        if let live = liveEditedThemeSettings, live.themeId == themeId, let saved = customThemesById[themeId] {
            let base = ThemeCatalog.theme(id: saved.baseThemeId)
            return (base, live.themeOverrides, live.surfaceEffect, saved.id, saved.name)
        }
        if let saved = customThemesById[themeId] {
            let base = ThemeCatalog.theme(id: saved.baseThemeId)
            return (base, saved.overrides, saved.surfaceEffect, saved.id, saved.name)
        }
        let builtIn = ThemeCatalog.theme(id: themeId)
        return (builtIn, ThemeOverrides(), .themeDefault, builtIn.id, builtIn.name)
    }

    private static func resolveElement(
        isZone: Bool,
        binding: ElementAppearanceConfig,
        legacyColors: SurfaceColorAppearance?,
        legacyZoneStyle: SpatialZoneSurfaceStyle?,
        legacyZoneTint: SpatialZoneTint?,
        colorScheme: ColorScheme,
        profileThemeSettings: ProfileThemeSettings,
        customThemesById: [String: CustomTheme],
        liveEditedThemeSettings: ProfileThemeSettings?
    ) -> ResolvedElementAppearance {
        let isDark = (colorScheme == .dark)

        // 1. Compute workspace theme baseline (always needed as fallback/base)
        let workspaceBundle: (base: AppTheme, overrides: ThemeOverrides, surfaceEffect: SurfaceEffectPreference, id: String, name: String) = {
            if let saved = customThemesById[profileThemeSettings.themeId] {
                let base = ThemeCatalog.theme(id: saved.baseThemeId)
                return (base, profileThemeSettings.themeOverrides, profileThemeSettings.surfaceEffect, saved.id, saved.name)
            }
            let base = ThemeCatalog.theme(id: profileThemeSettings.themeId)
            let name = profileThemeSettings.hasUnsavedThemeEdits ? "Custom (\(base.name))" : base.name
            return (base, profileThemeSettings.themeOverrides, profileThemeSettings.surfaceEffect, base.id, name)
        }()

        let workspaceSpec = isZone
            ? defaultZoneSpec(for: workspaceBundle.base, overrides: workspaceBundle.overrides)
            : defaultCardSpec(for: workspaceBundle.base, overrides: workspaceBundle.overrides, surfaceEffect: workspaceBundle.surfaceEffect)

        let effectiveSpec: ComponentAppearanceSpec
        let effectiveThemeId: String
        let effectiveThemeName: String

        switch binding.source {
        case .workspace:
            effectiveSpec = workspaceSpec
            effectiveThemeId = workspaceBundle.id
            effectiveThemeName = workspaceBundle.name

        case .theme:
            let targetId = binding.themeId ?? workspaceBundle.id
            let bundle = resolveThemeBundle(
                themeId: targetId,
                customThemesById: customThemesById,
                liveEditedThemeSettings: liveEditedThemeSettings
            )
            effectiveSpec = isZone
                ? defaultZoneSpec(for: bundle.base, overrides: bundle.overrides)
                : defaultCardSpec(for: bundle.base, overrides: bundle.overrides, surfaceEffect: bundle.surfaceEffect)
            effectiveThemeId = bundle.id
            effectiveThemeName = bundle.name

        case .custom:
            // Custom elements merge against neutral Lumen defaults (NOT the workspace theme) so
            // switching workspace themes or editing another theme NEVER alters a Custom element.
            let neutralFallback = isZone
                ? defaultZoneSpec(for: ThemeCatalog.lumen)
                : defaultCardSpec(for: ThemeCatalog.lumen)
            var merged: ComponentAppearanceSpec
            if let explicitCustom = binding.customStyle {
                merged = explicitCustom.merging(over: neutralFallback)
            } else {
                merged = neutralFallback
                // Preserve legacy flat color / zone style customizations when migrating from pre-unified stores
                if let legacy = legacyColors, !legacy.usesThemeDefaultSurface {
                    let resolvedLumen = ThemeCatalog.lumen.resolve(for: colorScheme)
                    let lightPair = legacy.effectiveLightColors(for: resolvedLumen)
                    let darkPair = legacy.effectiveDarkColors(for: resolvedLumen)
                    merged.light.backgroundColorHex = lightPair.backgroundHex
                    merged.light.foregroundColorHex = lightPair.foregroundHex
                    merged.dark.backgroundColorHex = darkPair.backgroundHex
                    merged.dark.foregroundColorHex = darkPair.foregroundHex
                    if isZone {
                        merged.light.backgroundOpacity = 0.16
                        merged.dark.backgroundOpacity = 0.14
                    }
                }
                if isZone, legacyZoneStyle == .cleanFlat {
                    merged.blurStyle = BackdropBlurStyle.none
                    merged.blurIntensity = 0.0
                    merged.materialStyle = .cleanFlat
                    merged.light.backgroundOpacity = (legacyColors != nil && legacyColors?.usesThemeDefaultSurface == false) ? 0.86 : 0.62
                    merged.dark.backgroundOpacity = (legacyColors != nil && legacyColors?.usesThemeDefaultSurface == false) ? 0.78 : 0.48
                }
                if isZone, let tint = legacyZoneTint, tint != .neutral {
                    merged.light.accentColorHex = tint.accentHex
                    merged.dark.accentColorHex = tint.accentHex
                    merged.light.borderColorHex = tint.accentHex
                    merged.dark.borderColorHex = tint.accentHex
                }
            }
            effectiveSpec = merged
            effectiveThemeId = "custom"
            effectiveThemeName = "Custom"
        }

        let activeMode = isDark ? effectiveSpec.dark : effectiveSpec.light
        let fallbackPalette = binding.source == .custom
            ? ThemeCatalog.lumen.palette(for: colorScheme)
            : workspaceBundle.base.palette(for: colorScheme)
        let bgHex = activeMode.backgroundColorHex ?? fallbackPalette.panelSurfaceHex
        let fgHex = activeMode.foregroundColorHex ?? fallbackPalette.textPrimaryHex
        let accentHex = activeMode.accentColorHex ?? fallbackPalette.iconAccentHex
        let borderHex = activeMode.borderColorHex ?? fallbackPalette.borderHex
        let material = effectiveSpec.materialStyle ?? (isZone ? .frostedGlass : .cleanFlat)
        let defaultOpacity = isZone
            ? (isDark ? defaultZoneDarkOpacity : defaultZoneLightOpacity)
            : defaultCardFillOpacity(for: material, isDark: isDark)
        let opacity = max(0.0, min(1.0, activeMode.backgroundOpacity ?? defaultOpacity))

        return ResolvedElementAppearance(
            source: binding.source,
            effectiveThemeId: effectiveThemeId,
            effectiveThemeName: effectiveThemeName,
            isDark: isDark,
            backgroundColorHex: ColorPalette.normalizeHex(bgHex),
            backgroundOpacity: opacity,
            foregroundColorHex: ColorPalette.normalizeHex(fgHex),
            accentColorHex: ColorPalette.normalizeHex(accentHex),
            borderColorHex: ColorPalette.normalizeHex(borderHex),
            materialStyle: material,
            frameStyle: effectiveSpec.frameStyle ?? .standard,
            blurStyle: effectiveSpec.blurStyle ?? (isZone ? defaultZoneBlurStyle : .none),
            blurIntensity: max(0.0, min(1.0, effectiveSpec.blurIntensity ?? (isZone ? defaultZoneBlurIntensity : 0.0))),
            borderStyle: effectiveSpec.borderStyle ?? .solid,
            borderWidth: CGFloat(max(0.0, min(4.0, effectiveSpec.borderWidth ?? 1.0))),
            cornerRadius: CGFloat(max(0.0, min(24.0, effectiveSpec.cornerRadius ?? (isZone ? 12.0 : 10.0)))),
            shadowStyle: effectiveSpec.shadowStyle ?? .ambient,
            titleFontStyle: effectiveSpec.titleFontStyle ?? .system,
            titleFontFamily: effectiveSpec.titleFontFamily,
            bodyFontStyle: effectiveSpec.bodyFontStyle ?? .system,
            bodyFontFamily: effectiveSpec.bodyFontFamily,
            fullSpec: effectiveSpec
        )
    }
}
