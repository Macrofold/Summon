import Foundation
import CoreGraphics

// MARK: - Unified Canvas Element Protocols & Shared Appearance Value Types

/// Shared Light/Dark surface color specification & resolver used by `Card`, `SpatialZone`,
/// and any future customizable canvas element. Persisted as flat optional/non-optional hex fields
/// on owning models so existing JSON, SQLite, Windows, and Cloud Sync wire contracts stay 100% compatible.
public struct SurfaceColorAppearance: Equatable, Hashable, Sendable {
    public var backgroundColorHex: String
    public var foregroundColorHex: String
    public var darkBackgroundColorHex: String?
    public var darkForegroundColorHex: String?
    public var colorPresetId: String?

    public init(
        backgroundColorHex: String = ColorPalette.themeDefault.backgroundHex,
        foregroundColorHex: String = ColorPalette.themeDefault.foregroundHex,
        darkBackgroundColorHex: String? = nil,
        darkForegroundColorHex: String? = nil,
        colorPresetId: String? = ColorPalette.themeDefault.id
    ) {
        self.backgroundColorHex = backgroundColorHex
        self.foregroundColorHex = foregroundColorHex
        self.darkBackgroundColorHex = darkBackgroundColorHex
        self.darkForegroundColorHex = darkForegroundColorHex
        self.colorPresetId = colorPresetId
    }

    /// True when the element follows the active profile theme's default Light/Dark surface palette.
    public var usesThemeDefaultSurface: Bool {
        colorPresetId == ColorPalette.themeDefault.id
    }

    /// Resolves the active Light or Dark background/foreground hex pair under the given `ResolvedTheme`.
    public func resolvedColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        theme.isDark ? effectiveDarkColors(for: theme) : effectiveLightColors(for: theme)
    }

    public func effectiveLightColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        if usesThemeDefaultSurface {
            return (theme.defaultLightCardBackgroundHex, theme.defaultLightCardForegroundHex)
        }
        return (backgroundColorHex, foregroundColorHex)
    }

    public func effectiveDarkColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        if usesThemeDefaultSurface {
            return (theme.defaultDarkCardBackgroundHex, theme.defaultDarkCardForegroundHex)
        }
        if let darkBg = darkBackgroundColorHex, let darkFg = darkForegroundColorHex {
            return (darkBg, darkFg)
        }
        if let preset = ColorPalette.preset(id: colorPresetId) {
            return (
                darkBackgroundColorHex ?? preset.darkBackgroundHex,
                darkForegroundColorHex ?? preset.darkForegroundHex
            )
        }
        if let darkBg = darkBackgroundColorHex {
            return (darkBg, darkForegroundColorHex ?? (ColorPalette.isDarkColor(darkBg) ? "#ECEEF4" : "#1D1D1F"))
        }
        if ColorPalette.isDarkColor(backgroundColorHex) {
            return (darkBackgroundColorHex ?? backgroundColorHex, darkForegroundColorHex ?? foregroundColorHex)
        }
        return (
            darkBackgroundColorHex ?? ColorPalette.derivedDarkBackground(fromLightHex: backgroundColorHex),
            darkForegroundColorHex ?? "#ECEEF4"
        )
    }

    /// Applies an adaptive Light/Dark color preset (including `ColorPalette.themeDefault`).
    public mutating func applyPreset(_ preset: CardColorPreset) {
        backgroundColorHex = preset.backgroundHex
        foregroundColorHex = preset.foregroundHex
        if preset.id == ColorPalette.themeDefault.id {
            darkBackgroundColorHex = nil
            darkForegroundColorHex = nil
        } else {
            darkBackgroundColorHex = preset.darkBackgroundHex
            darkForegroundColorHex = preset.darkForegroundHex
        }
        colorPresetId = preset.id
    }

    /// Resets back to following the active profile theme's default surface palette.
    public mutating func resetToThemeDefault() {
        applyPreset(ColorPalette.themeDefault)
    }

    /// Sets a custom Light-mode background hex, materializing the paired Light foreground if leaving theme default.
    public mutating func setLightBackground(_ hex: String, defaultLightForegroundHex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        let wasThemeDefault = usesThemeDefaultSurface
        backgroundColorHex = normalized
        if wasThemeDefault {
            foregroundColorHex = defaultLightForegroundHex
            colorPresetId = nil
        } else {
            colorPresetId = ColorPalette.matchingPreset(
                backgroundHex: normalized,
                foregroundHex: foregroundColorHex
            )?.id
        }
    }

    /// Sets a custom Light-mode foreground hex, materializing the paired Light background if leaving theme default.
    public mutating func setLightForeground(_ hex: String, defaultLightBackgroundHex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        let wasThemeDefault = usesThemeDefaultSurface
        foregroundColorHex = normalized
        if wasThemeDefault {
            backgroundColorHex = defaultLightBackgroundHex
            colorPresetId = nil
        } else {
            colorPresetId = ColorPalette.matchingPreset(
                backgroundHex: backgroundColorHex,
                foregroundHex: normalized
            )?.id
        }
    }

    /// Sets a custom Dark-mode background hex, materializing Light defaults if leaving theme default.
    public mutating func setDarkBackground(_ hex: String, defaultLightBackgroundHex: String, defaultLightForegroundHex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        if usesThemeDefaultSurface {
            backgroundColorHex = defaultLightBackgroundHex
            foregroundColorHex = defaultLightForegroundHex
            colorPresetId = nil
        }
        darkBackgroundColorHex = normalized
        if darkForegroundColorHex == nil {
            darkForegroundColorHex = ColorPalette.isDarkColor(normalized) ? "#ECEEF4" : "#1D1D1F"
        }
    }

    /// Sets a custom Dark-mode foreground hex, materializing Light & Dark background defaults if leaving theme default.
    public mutating func setDarkForeground(
        _ hex: String,
        defaultLightBackgroundHex: String,
        defaultLightForegroundHex: String,
        defaultDarkBackgroundHex: String
    ) {
        let normalized = ColorPalette.normalizeHex(hex)
        if usesThemeDefaultSurface {
            backgroundColorHex = defaultLightBackgroundHex
            foregroundColorHex = defaultLightForegroundHex
            colorPresetId = nil
        }
        darkForegroundColorHex = normalized
        if darkBackgroundColorHex == nil {
            darkBackgroundColorHex = defaultDarkBackgroundHex
        }
    }
}

/// Visual surface style for `SpatialZone` frames.
/// Defaults to `.frostedBlur` across all themes (including Lumen) so zones read as distinct frosted glass containers.
public enum SpatialZoneSurfaceStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case frostedBlur = "frosted_blur"
    case cleanFlat = "clean_flat"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .frostedBlur: return "Frosted Blur"
        case .cleanFlat: return "Clean Flat"
        }
    }

    public var symbolName: String {
        switch self {
        case .frostedBlur: return "sparkles.rectangle.stack"
        case .cleanFlat: return "square"
        }
    }
}

/// Unified target currently open in Summon's floating Canvas Element Inspector (`CardEditorView` / `ZoneEditorView`).
public enum CanvasEditorTarget: Equatable, Hashable, Sendable {
    case card(UUID)
    case zone(UUID)

    public var elementId: UUID {
        switch self {
        case .card(let id), .zone(let id): return id
        }
    }
}

/// Common behavioral contract shared by all spatial canvas elements (`Card`, `SpatialZone`, and future elements).
public protocol CanvasElement: Identifiable, Sendable where ID == UUID {
    var id: UUID { get }
    var profileId: UUID { get }
    var title: String { get }
    var elementDescription: String { get }
    var canvasFrame: StoredRect { get }
    var zIndex: Int { get }
    var elementDisplayTitle: String { get }
    var elementTypeBadge: (symbol: String, label: String) { get }
}

public extension CanvasElement {
    var hasElementDescription: Bool {
        !elementDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Canvas element whose Light/Dark appearance binding (Workspace Theme / Specific Theme / Custom)
/// and surface colors can be customized in the shared Appearance editor.
public protocol CanvasColorCustomizable: CanvasElement {
    var surfaceColors: SurfaceColorAppearance { get set }
    var appearance: ElementAppearanceConfig? { get set }
    var effectiveAppearanceBinding: ElementAppearanceConfig { get }
}
