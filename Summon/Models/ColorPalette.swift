import Foundation
import SwiftUI
import AppKit
import os

public struct CardColorPreset: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let backgroundHex: String
    public let foregroundHex: String

    public init(id: String, name: String, backgroundHex: String, foregroundHex: String) {
        self.id = id
        self.name = name
        self.backgroundHex = backgroundHex
        self.foregroundHex = foregroundHex
    }

    public var backgroundColor: Color { ColorPalette.color(fromHex: backgroundHex) }
    public var foregroundColor: Color { ColorPalette.color(fromHex: foregroundHex) }
    public var backgroundNSColor: NSColor { ColorPalette.nsColor(fromHex: backgroundHex) }
    public var foregroundNSColor: NSColor { ColorPalette.nsColor(fromHex: foregroundHex) }
}

public enum ColorPalette {
    // Exact curated presets from spec §6.4
    public static let porcelain = CardColorPreset(id: "porcelain", name: "Porcelain", backgroundHex: "#F5F2EC", foregroundHex: "#332F2A")
    public static let slate     = CardColorPreset(id: "slate",     name: "Slate",     backgroundHex: "#E5EAF1", foregroundHex: "#253244")
    public static let mist      = CardColorPreset(id: "mist",      name: "Mist",      backgroundHex: "#E0EDE9", foregroundHex: "#1E4036")
    public static let sage      = CardColorPreset(id: "sage",      name: "Sage",      backgroundHex: "#E7EBD8", foregroundHex: "#3A4424")
    public static let sand      = CardColorPreset(id: "sand",      name: "Sand",      backgroundHex: "#EFE4D1", foregroundHex: "#4A3928")
    public static let peach     = CardColorPreset(id: "peach",     name: "Peach",     backgroundHex: "#F4DFD4", foregroundHex: "#5B3328")
    public static let rose      = CardColorPreset(id: "rose",      name: "Rose",      backgroundHex: "#F1DDE4", foregroundHex: "#592B3F")
    public static let lavender  = CardColorPreset(id: "lavender",  name: "Lavender",  backgroundHex: "#E7E0F2", foregroundHex: "#3E315E")
    public static let midnight  = CardColorPreset(id: "midnight",  name: "Midnight",  backgroundHex: "#242A38", foregroundHex: "#F2F4F8")
    public static let forest    = CardColorPreset(id: "forest",    name: "Forest",    backgroundHex: "#203D36", foregroundHex: "#E9F3EC")

    public static let presets: [CardColorPreset] = [
        porcelain, slate, mist, sage, sand, peach, rose, lavender, midnight, forest
    ]

    public static let foregroundSwatches: [String] = [
        "#332F2A", "#253244", "#1E4036", "#3A4424", "#4A3928",
        "#5B3328", "#592B3F", "#3E315E", "#111111", "#F2F4F8", "#E9F3EC", "#FFFFFF"
    ]

    public static let backgroundSwatches: [String] = [
        "#F5F2EC", "#E5EAF1", "#E0EDE9", "#E7EBD8", "#EFE4D1",
        "#F4DFD4", "#F1DDE4", "#E7E0F2", "#242A38", "#203D36", "#FFFFFF", "#181A1F"
    ]

    public static func preset(id: String?) -> CardColorPreset? {
        guard let id else { return nil }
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

    /// Subtle border color that adapts gracefully to both light and dark card backgrounds.
    public static func subtleBorderColor(forBackgroundHex bgHex: String, increasedContrast: Bool) -> Color {
        let isDark = isDarkColor(bgHex)
        if increasedContrast {
            return isDark ? Color.white.opacity(0.42) : Color.black.opacity(0.36)
        }
        return isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }
}
