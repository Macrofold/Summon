import Foundation
import SwiftUI
import AppKit
import os

public struct CardColorPreset: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let backgroundHex: String
    public let foregroundHex: String
    public let darkBackgroundHex: String
    public let darkForegroundHex: String

    public init(
        id: String,
        name: String,
        backgroundHex: String,
        foregroundHex: String,
        darkBackgroundHex: String? = nil,
        darkForegroundHex: String? = nil
    ) {
        self.id = id
        self.name = name
        self.backgroundHex = backgroundHex
        self.foregroundHex = foregroundHex
        if let darkBg = darkBackgroundHex, let darkFg = darkForegroundHex {
            self.darkBackgroundHex = darkBg
            self.darkForegroundHex = darkFg
        } else if ColorPalette.isDarkColor(backgroundHex) {
            self.darkBackgroundHex = backgroundHex
            self.darkForegroundHex = foregroundHex
        } else {
            self.darkBackgroundHex = darkBackgroundHex ?? ColorPalette.derivedDarkBackground(fromLightHex: backgroundHex)
            self.darkForegroundHex = darkForegroundHex ?? "#F0F2F7"
        }
    }

    public var backgroundColor: Color { ColorPalette.color(fromHex: backgroundHex) }
    public var foregroundColor: Color { ColorPalette.color(fromHex: foregroundHex) }
    public var darkBackgroundColor: Color { ColorPalette.color(fromHex: darkBackgroundHex) }
    public var darkForegroundColor: Color { ColorPalette.color(fromHex: darkForegroundHex) }
    public var backgroundNSColor: NSColor { ColorPalette.nsColor(fromHex: backgroundHex) }
    public var foregroundNSColor: NSColor { ColorPalette.nsColor(fromHex: foregroundHex) }

    public func backgroundHex(isDark: Bool) -> String { isDark ? darkBackgroundHex : backgroundHex }
    public func foregroundHex(isDark: Bool) -> String { isDark ? darkForegroundHex : foregroundHex }
    public func backgroundColor(isDark: Bool) -> Color { isDark ? darkBackgroundColor : backgroundColor }
    public func foregroundColor(isDark: Bool) -> Color { isDark ? darkForegroundColor : foregroundColor }
}

public enum ColorPalette {
    /// Default adaptive pure Lumen white (`#FFFFFF` / `#0E0F12`) in Light mode & Lumen Graphite (`#1C1F26` / `#F4F5F7`) in Dark mode.
    /// When `colorPresetId == "theme_default"`, cards dynamically follow the active theme's Light & Dark card defaults.
    public static let themeDefault = CardColorPreset(
        id: "theme_default",
        name: "Default",
        backgroundHex: "#FFFFFF",
        foregroundHex: "#0E0F12",
        darkBackgroundHex: "#1C1F26",
        darkForegroundHex: "#F4F5F7"
    )

    // Exact curated paired Light + Dark presets (every pair WCAG 2.1 AA >= 4.5:1 in BOTH Light and Dark modes)
    public static let porcelain = CardColorPreset(id: "porcelain", name: "Porcelain", backgroundHex: "#F5F2EC", foregroundHex: "#332F2A", darkBackgroundHex: "#272522", darkForegroundHex: "#F0ECE6")
    public static let slate     = CardColorPreset(id: "slate",     name: "Slate",     backgroundHex: "#E5EAF1", foregroundHex: "#253244", darkBackgroundHex: "#212A37", darkForegroundHex: "#E7EEF8")
    public static let mist      = CardColorPreset(id: "mist",      name: "Mist",      backgroundHex: "#E0EDE9", foregroundHex: "#1E4036", darkBackgroundHex: "#1C2F2A", darkForegroundHex: "#E3F2EC")
    public static let sage      = CardColorPreset(id: "sage",      name: "Sage",      backgroundHex: "#E7EBD8", foregroundHex: "#3A4424", darkBackgroundHex: "#262D1F", darkForegroundHex: "#E9EEDB")
    public static let sand      = CardColorPreset(id: "sand",      name: "Sand",      backgroundHex: "#EFE4D1", foregroundHex: "#4A3928", darkBackgroundHex: "#2F271E", darkForegroundHex: "#F3E8D8")
    public static let peach     = CardColorPreset(id: "peach",     name: "Peach",     backgroundHex: "#F4DFD4", foregroundHex: "#5B3328", darkBackgroundHex: "#35231E", darkForegroundHex: "#F7E6DD")
    public static let rose      = CardColorPreset(id: "rose",      name: "Rose",      backgroundHex: "#F1DDE4", foregroundHex: "#592B3F", darkBackgroundHex: "#332029", darkForegroundHex: "#F5E2EA")
    public static let lavender  = CardColorPreset(id: "lavender",  name: "Lavender",  backgroundHex: "#E7E0F2", foregroundHex: "#3E315E", darkBackgroundHex: "#282238", darkForegroundHex: "#ECE6F8")
    public static let midnight  = CardColorPreset(id: "midnight",  name: "Midnight",  backgroundHex: "#242A38", foregroundHex: "#F2F4F8", darkBackgroundHex: "#191E29", darkForegroundHex: "#F2F4F8")
    public static let forest    = CardColorPreset(id: "forest",    name: "Forest",    backgroundHex: "#203D36", foregroundHex: "#E9F3EC", darkBackgroundHex: "#162C27", darkForegroundHex: "#E9F3EC")

    public static let presets: [CardColorPreset] = [
        porcelain, slate, mist, sage, sand, peach, rose, lavender, midnight, forest
    ]

    /// All curated card color presets including the adaptive Theme Default first.
    public static let allPresetsWithDefault: [CardColorPreset] = [themeDefault] + presets

    public static let foregroundSwatches: [String] = [
        "#0E0F12", "#3A1F2B", "#0B1020", "#14213D", "#12284C", "#1F1E1B",
        "#5B3328", "#592B3F", "#3E315E", "#F4F5F7", "#F3EDE0", "#FFFFFF"
    ]

    public static let backgroundSwatches: [String] = [
        "#FFFFFF", "#F5F6F8", "#FBF4EC", "#F1F4F9", "#EAF2FF", "#FAF8F3",
        "#F4DFD4", "#F1DDE4", "#E7E0F2", "#1C1F26", "#262E2B", "#14181F"
    ]

    public static let darkBackgroundSwatches: [String] = [
        "#1C1F26", "#111318", "#262E2B", "#151A22", "#162238", "#24211D",
        "#3A2447", "#171C33", "#1F1F24", "#16233C", "#191E29", "#162C27"
    ]

    /// Derives a calm, legible dark-surface counterpart from any pastel/light hex while preserving hue character.
    public static func derivedDarkBackground(fromLightHex hex: String) -> String {
        guard let rgb = parseHex(hex) else { return "#23252C" }
        let dr = max(0.10, min(0.24, rgb.r * 0.21))
        let dg = max(0.10, min(0.24, rgb.g * 0.21))
        let db = max(0.11, min(0.26, rgb.b * 0.22))
        return hexString(r: dr, g: dg, b: db)
    }

    public static func preset(id: String?) -> CardColorPreset? {
        guard let id else { return nil }
        if id == themeDefault.id { return themeDefault }
        return presets.first { $0.id == id }
    }

    public static func matchingPreset(backgroundHex: String, foregroundHex: String) -> CardColorPreset? {
        let bg = normalizeHex(backgroundHex)
        let fg = normalizeHex(foregroundHex)
        return presets.first {
            normalizeHex($0.backgroundHex) == bg && normalizeHex($0.foregroundHex) == fg
        }
    }

    public struct RGBComponents: Equatable, Sendable {
        public let r: Double
        public let g: Double
        public let b: Double
    }

    private struct CachedColorMetrics: Sendable {
        let rgb: RGBComponents
        let luminance: Double
    }

    private static let hexMetricsCache = OSAllocatedUnfairLock<[String: CachedColorMetrics]>(initialState: [:])

    private static func cachedMetrics(for hex: String) -> CachedColorMetrics? {
        if let hit = hexMetricsCache.withLock({ $0[hex] }) {
            return hit
        }
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        let rgb = RGBComponents(r: r, g: g, b: b)
        @inline(__always) func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        let lum = 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
        let metrics = CachedColorMetrics(rgb: rgb, luminance: lum)
        hexMetricsCache.withLock { dict in
            if dict.count > 512 { dict.removeAll(keepingCapacity: true) }
            dict[hex] = metrics
        }
        return metrics
    }

    public static func parseHex(_ hex: String) -> RGBComponents? {
        cachedMetrics(for: hex)?.rgb
    }

    public static func normalizeHex(_ hex: String) -> String {
        guard let rgb = parseHex(hex) else { return "#F5F2EC" }
        return hexString(r: rgb.r, g: rgb.g, b: rgb.b)
    }

    public static func hexString(r: Double, g: Double, b: Double) -> String {
        let ri = Int((max(0, min(1, r)) * 255.0).rounded())
        let gi = Int((max(0, min(1, g)) * 255.0).rounded())
        let bi = Int((max(0, min(1, b)) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    public static func hexString(from nsColor: NSColor) -> String {
        guard let srgb = nsColor.usingColorSpace(.sRGB) else {
            return "#332F2A"
        }
        return hexString(
            r: Double(srgb.redComponent),
            g: Double(srgb.greenComponent),
            b: Double(srgb.blueComponent)
        )
    }

    public static func hexString(from color: Color) -> String {
        hexString(from: NSColor(color))
    }

    public static func nsColor(fromHex hex: String) -> NSColor {
        let rgb = parseHex(hex) ?? RGBComponents(r: 0.96, g: 0.95, b: 0.93)
        return NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
    }

    public static func color(fromHex hex: String) -> Color {
        let rgb = parseHex(hex) ?? RGBComponents(r: 0.96, g: 0.95, b: 0.93)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
    }

    /// WCAG 2.1 relative luminance in sRGB (memoized per hex string for O(1) UI hot-path lookups).
    public static func relativeLuminance(ofHex hex: String) -> Double {
        cachedMetrics(for: hex)?.luminance ?? 0.5
    }

    /// WCAG 2.1 contrast ratio between 1.0 and 21.0.
    public static func contrastRatio(foregroundHex: String, backgroundHex: String) -> Double {
        let l1 = relativeLuminance(ofHex: foregroundHex)
        let l2 = relativeLuminance(ofHex: backgroundHex)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    public static func isLowContrast(foregroundHex: String, backgroundHex: String) -> Bool {
        contrastRatio(foregroundHex: foregroundHex, backgroundHex: backgroundHex) < 4.5
    }

    public static func isDarkColor(_ hex: String) -> Bool {
        relativeLuminance(ofHex: hex) < 0.28
    }

    /// Picks the mathematically higher-contrast ink (`#0E0F12` vs `#FFFFFF`) for filled badges,
    /// checkboxes, and pills rendered on top of `bgHex`. Uses memoized WCAG 2.1 luminance in O(1).
    public static func contrastingInkHex(forBackgroundHex bgHex: String) -> String {
        let darkContrast = contrastRatio(foregroundHex: "#0E0F12", backgroundHex: bgHex)
        let lightContrast = contrastRatio(foregroundHex: "#FFFFFF", backgroundHex: bgHex)
        return darkContrast > lightContrast ? "#0E0F12" : "#FFFFFF"
    }

    public static func contrastingInkColor(forBackgroundHex bgHex: String) -> Color {
        color(fromHex: contrastingInkHex(forBackgroundHex: bgHex))
    }

    /// Subtle border color that adapts gracefully to both light and dark card backgrounds.
    public static func subtleBorderColor(forBackgroundHex bgHex: String, increasedContrast: Bool) -> Color {
        let isDark = isDarkColor(bgHex)
        if increasedContrast {
            return isDark ? Color.white.opacity(0.42) : Color.black.opacity(0.36)
        }
        return isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }
}
