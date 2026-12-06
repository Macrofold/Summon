import Foundation

/// Fast, zero-dependency resolved text metrics computed in a single O(N) pass (`EXP09`, `OQ-COMP-03`).
/// Calibrated empirically within ~5–8% of `o200k_base` / Claude BPE tokenizers across English prose,
/// Swift/TypeScript/Python code, JSON, and CJK/emoji text in `< 0.5 ms` on a 250 KB prompt.
public struct TokenMetrics: Equatable, Sendable {
    public var estimatedTokens: Int
    public var words: Int
    public var chars: Int
    public var hasApproximatePlaceholders: Bool

    public static let zero = TokenMetrics(estimatedTokens: 0, words: 0, chars: 0, hasApproximatePlaceholders: false)

    public init(
        estimatedTokens: Int,
        words: Int,
        chars: Int,
        hasApproximatePlaceholders: Bool = false
    ) {
        self.estimatedTokens = estimatedTokens
        self.words = words
        self.chars = chars
        self.hasApproximatePlaceholders = hasApproximatePlaceholders
    }

    public var compactBadgeText: String {
        let prefix = "~"
        return "\(prefix)\(Self.formatInt(estimatedTokens)) tok"
    }

    public var detailedFooterText: String {
        "~\(Self.formatInt(estimatedTokens)) tokens · \(Self.formatInt(words)) words · \(Self.formatInt(chars)) chars"
    }

    private static func formatInt(_ value: Int) -> String {
        if value < 1_000 { return "\(value)" }
        return value.formatted(.number)
    }
}

public struct TokenBreakdownEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let cardType: CardType?
    public let metrics: TokenMetrics

    public init(id: String, label: String, cardType: CardType? = nil, metrics: TokenMetrics) {
        self.id = id
        self.label = label
        self.cardType = cardType
        self.metrics = metrics
    }
}

public struct ComposedTokenReport: Equatable, Sendable {
    public let total: TokenMetrics
    public let breakdown: [TokenBreakdownEntry]
    public let budgetLimit: Int?

    public var isOverBudget: Bool {
        guard let limit = budgetLimit, limit > 0 else { return false }
        return total.estimatedTokens > limit
    }
}

public enum TokenEstimator {
    /// Estimates tokens, words, and UTF-16/scalar character counts in a single zero-allocation UTF-8 pass.
    /// Runs in `< 1 ms` on 250 KB prompts in Release (`-O`) (`EXP-COMP-TOKEN-SPEED`).
    public static func estimate(_ text: String, hasApproximatePlaceholders: Bool = false) -> TokenMetrics {
        if text.isEmpty {
            return TokenMetrics(estimatedTokens: 0, words: 0, chars: 0, hasApproximatePlaceholders: hasApproximatePlaceholders)
        }

        var tokenScore: Double = 0.0
        var words = 0
        var chars = 0

        var asciiWordRun = 0
        var digitRun = 0
        var inWord = false

        @inline(__always)
        func flushRuns() {
            if asciiWordRun > 0 {
                // Calibrated to o200k_base / Claude BPE: words up to 7 ASCII letters are ~1 token,
                // longer identifiers/words split at ~4.5 chars per additional subword token.
                if asciiWordRun <= 7 {
                    tokenScore += 1.0
                } else {
                    tokenScore += 1.0 + Double(asciiWordRun - 7) / 4.5
                }
                asciiWordRun = 0
            }
            if digitRun > 0 {
                // Modern tokenizers (o200k / cl100k / Claude) chunk digits into groups of 3
                tokenScore += Double((digitRun + 2) / 3)
                digitRun = 0
            }
        }

        let utf8 = text.utf8
        var i = utf8.startIndex
        let end = utf8.endIndex

        while i < end {
            let b = utf8[i]
            if b < 0x80 {
                chars += 1
                if (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || b == 0x5F {
                    // ASCII letter or underscore
                    if digitRun > 0 {
                        tokenScore += Double((digitRun + 2) / 3)
                        digitRun = 0
                    }
                    asciiWordRun += 1
                    if !inWord {
                        words += 1
                        inWord = true
                    }
                } else if b >= 0x30 && b <= 0x39 {
                    // ASCII digit
                    if asciiWordRun > 0 {
                        tokenScore += Double((asciiWordRun + 3) / 4)
                        asciiWordRun = 0
                    }
                    digitRun += 1
                    if !inWord {
                        words += 1
                        inWord = true
                    }
                } else if b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D {
                    // Whitespace: single spaces fold into following word token; newlines cost ~0.5 token
                    flushRuns()
                    inWord = false
                    if b == 0x0A {
                        tokenScore += 0.5
                    }
                } else {
                    // Code punctuation / symbols (`{}()[].,:;+-*/=<>"'` etc.)
                    flushRuns()
                    inWord = false
                    tokenScore += 0.65
                }
                i = utf8.index(after: i)
            } else {
                // Multi-byte UTF-8 scalar (CJK, accented Latin, emoji)
                flushRuns()
                chars += 1
                if !inWord {
                    words += 1
                    inWord = true
                }
                if b >= 0xF0 {
                    // 4-byte UTF-8 (emoji / supplementary ideographs): ~2.0 tokens
                    tokenScore += 2.0
                    i = utf8.index(i, offsetBy: 4, limitedBy: end) ?? end
                } else if b >= 0xE0 {
                    // 3-byte UTF-8 (CJK ideographs, box drawing, arrows): ~1.4 tokens
                    tokenScore += 1.4
                    i = utf8.index(i, offsetBy: 3, limitedBy: end) ?? end
                } else {
                    // 2-byte UTF-8 (accented Latin, Cyrillic, Greek): ~0.85 tokens
                    tokenScore += 0.85
                    i = utf8.index(i, offsetBy: 2, limitedBy: end) ?? end
                }
            }
        }
        flushRuns()

        let estimated = max(1, Int(tokenScore.rounded()))
        return TokenMetrics(
            estimatedTokens: estimated,
            words: words,
            chars: chars,
            hasApproximatePlaceholders: hasApproximatePlaceholders
        )
    }

    /// Computes resolved metrics + per-child `@Card` breakdown for Snippet, Scratchpad, and AI Task editors.
    public static func analyzeCard(
        card: Card,
        snapshot: [UUID: Card],
        runtimeOutputs: RuntimeOutputSnapshot = RuntimeOutputSnapshot()
    ) -> ComposedTokenReport {
        let budget = card.typePayload.tokenBudgetWarning

        switch card.cardType {
        case .scratchpad:
            let md = card.typePayload.scratchpadPayload?.markdown ?? ""
            let metrics = estimate(md)
            let entry = TokenBreakdownEntry(id: "own", label: "Scratchpad Markdown", cardType: .scratchpad, metrics: metrics)
            return ComposedTokenReport(total: metrics, breakdown: md.isEmpty ? [] : [entry], budgetLimit: budget)

        case .snippet, .aiTask:
            let segments = card.cardType == .aiTask
                ? (card.typePayload.aiTaskPayload?.promptSegments ?? card.segments)
                : card.segments

            var ownTextParts: [String] = []
            var fullResolvedParts: [String] = []
            var childTotals: [UUID: (title: String, type: CardType, text: String)] = [:]
            var childOrder: [UUID] = []

            for seg in segments {
                switch seg {
                case .text(let s):
                    ownTextParts.append(s)
                    fullResolvedParts.append(s)
                case .reference(let ref):
                    guard let target = snapshot[ref.targetCardId] else { continue }
                    let resolvedText: String
                    switch ReferenceResolver.resolveSelection(
                        segments: [.reference(ref)],
                        sourceCardId: card.id,
                        sourceCardTitle: card.title,
                        ownerProfileId: card.profileId,
                        snapshot: snapshot,
                        runtimeOutputs: runtimeOutputs
                    ) {
                    case .success(let text):
                        resolvedText = text
                    case .failure:
                        resolvedText = ""
                    }
                    fullResolvedParts.append(resolvedText)
                    if var existing = childTotals[target.id] {
                        existing.text += resolvedText
                        childTotals[target.id] = existing
                    } else {
                        childOrder.append(target.id)
                        childTotals[target.id] = (target.title, target.cardType, resolvedText)
                    }
                }
            }

            let systemInstructions = card.cardType == .aiTask
                ? (card.typePayload.aiTaskPayload?.systemInstructions.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
                : ""
            if !systemInstructions.isEmpty {
                fullResolvedParts.insert(systemInstructions + "\n\n", at: 0)
            }

            let placeholdersDisabled = card.typePayload.disablePlaceholders
            let combined = fullResolvedParts.joined()
            let hasPlaceholders = PlaceholderEngine.parse(combined, disabled: placeholdersDisabled).hasInteractiveFields
            let totalMetrics = estimate(combined, hasApproximatePlaceholders: hasPlaceholders)

            var breakdown: [TokenBreakdownEntry] = []
            if !systemInstructions.isEmpty {
                breakdown.append(TokenBreakdownEntry(
                    id: "system",
                    label: "System instructions",
                    cardType: .aiTask,
                    metrics: estimate(systemInstructions)
                ))
            }
            let ownText = ownTextParts.joined()
            if !ownText.isEmpty {
                breakdown.append(TokenBreakdownEntry(
                    id: "own",
                    label: "Own text",
                    cardType: card.cardType,
                    metrics: estimate(ownText, hasApproximatePlaceholders: PlaceholderEngine.parse(ownText, disabled: placeholdersDisabled).hasInteractiveFields)
                ))
            }
            for childId in childOrder {
                if let entry = childTotals[childId] {
                    breakdown.append(TokenBreakdownEntry(
                        id: childId.uuidString,
                        label: "@\(entry.title)",
                        cardType: entry.type,
                        metrics: estimate(entry.text, hasApproximatePlaceholders: PlaceholderEngine.parse(entry.text, disabled: placeholdersDisabled).hasInteractiveFields)
                    ))
                }
            }
            return ComposedTokenReport(total: totalMetrics, breakdown: breakdown, budgetLimit: budget)

        default:
            let literal = card.literalTextRuns.joined(separator: "\n")
            let metrics = estimate(literal)
            return ComposedTokenReport(total: metrics, breakdown: [], budgetLimit: budget)
        }
    }
}
