import Foundation

public enum UnicodeDisplayLimiter {
    /// Truncates text to at most `maxGraphemes` user-perceived characters (extended grapheme clusters),
    /// including a trailing ellipsis (`…`) when truncation is required (§6.2).
    /// Never splits a composed Unicode character or modifies the stored string.
    public static func truncate(_ text: String, maxGraphemes: Int = 32) -> String {
        guard maxGraphemes > 0 else { return "" }
        if text.count <= maxGraphemes {
            return text
        }
        if maxGraphemes == 1 {
            return "…"
        }
        return String(text.prefix(maxGraphemes - 1)) + "…"
    }
}
