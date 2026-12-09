import Foundation

public enum SearchMatchTier: Int, Comparable, Sendable {
    case title = 1
    case description = 2
    case content = 3

    public static func < (lhs: SearchMatchTier, rhs: SearchMatchTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var fieldLabel: String {
        switch self {
        case .title: return "Title"
        case .description: return "Description"
        case .content: return "Content"
        }
    }
}

public struct HighlightedExcerpt: Equatable, Sendable {
    public let text: String
    /// Exact UTF-16 range inside `text` corresponding to the matched original substring.
    public let highlightRange: NSRange

    public init(text: String, highlightRange: NSRange) {
        self.text = text
        self.highlightRange = highlightRange
    }
}

public struct CardSearchResult: Identifiable, Equatable, Sendable {
    public let card: Card
    /// `nil` when query is empty (browsing in title order).
    public let tier: SearchMatchTier?
    public let isPrefixMatch: Bool
    /// Highlighted match inside the canonical title when `tier == .title`.
    public let titleHighlightRange: NSRange?
    /// Highlighted matching line excerpt when `tier == .description` or `tier == .content`.
    public let matchedExcerpt: HighlightedExcerpt?
    /// Non-nil if this card cannot be inserted into the current card (self-reference / circular reference).
    public let disabledReason: ReferenceRejectionReason?

    public var id: UUID { card.id }
    public var isSelectable: Bool { disabledReason == nil }
}

/// Pre-folded per-card search entry enabling sub-10ms keystroke search across 3,000+ long cards (§14.2)
/// while mapping highlight ranges strictly back to the original un-folded text (§8.2).
public struct IndexedCardSearchEntry: Sendable {
    public let card: Card
    public let foldedTitle: String
    public let foldedDescription: String
    public let literalRuns: [String]
    public let foldedLiteralRuns: [String]

    public init(card: Card) {
        self.card = card
        self.foldedTitle = SearchEngine.foldForPrefilter(card.displayTitle)
        self.foldedDescription = card.cardDescription.isEmpty
            ? ""
            : SearchEngine.foldForPrefilter(card.cardDescription)
        let runs = card.literalTextRuns
        self.literalRuns = runs
        self.foldedLiteralRuns = runs.map { SearchEngine.foldForPrefilter($0) }
    }
}

public enum SearchEngine {
    /// Fast Unicode case+diacritic folding used strictly for O(N) candidate pre-filtering.
    /// Contiguous UTF-8 storage avoids bridged NSString overhead during tight search loops.
    /// Exact highlight ranges are always computed on the original string via `range(of:options:)`.
    public static func foldForPrefilter(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        folded.makeContiguousUTF8()
        return folded
    }

    public static func buildIndex(for profileId: UUID, cards: [Card]) -> [IndexedCardSearchEntry] {
        cards
            .filter { $0.profileId == profileId }
            .sorted(by: Card.compareByTitleAndID)
            .map(IndexedCardSearchEntry.init(card:))
    }

    /// Strict 3-tier field-priority search contract (§8.2, §8.3):
    /// 1. Title matches (full canonical title)
    /// 2. Description matches (excluding tier 1)
    /// 3. Own literal textual-content matches (excluding tiers 1–2; references are hard search boundaries)
    ///
    /// Within each tier: prefix match precedes non-prefix match, then case-insensitive title order, then stable UUID.
    /// Case-insensitive & diacritic-insensitive substring match preserving exact highlight ranges in original text.
    public static func search(
        query rawQuery: String,
        in profileId: UUID,
        cards: [Card],
        sourceCardId: UUID? = nil
    ) -> [CardSearchResult] {
        let index = buildIndex(for: profileId, cards: cards)
        return search(
            query: rawQuery,
            in: profileId,
            indexedEntries: index,
            sourceCardId: sourceCardId
        )
    }

    /// High-throughput search operating over a cached per-profile `IndexedCardSearchEntry` array (§14.2).
    public static func search(
        query rawQuery: String,
        in profileId: UUID,
        indexedEntries: [IndexedCardSearchEntry],
        sourceCardId: UUID? = nil,
        precomputedAncestors: Set<UUID>? = nil
    ) -> [CardSearchResult] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        // Reuse store backlink-derived ancestors when provided, or precompute once (O(V+E)) so validating 3,000+ results is O(1) per card.
        let disallowedCycleTargets: Set<UUID>
        if let sourceCardId {
            disallowedCycleTargets = precomputedAncestors ?? computeAncestors(of: sourceCardId, entries: indexedEntries)
        } else {
            disallowedCycleTargets = []
        }

        func disabledReason(for candidate: Card) -> ReferenceRejectionReason? {
            guard let sourceCardId else { return nil }
            if candidate.id == sourceCardId {
                return .selfReference
            }
            if !CardBehaviorRegistry.descriptor(for: candidate.cardType).isProseReferenceTarget {
                return .unsupportedTargetType(targetTitle: candidate.displayTitle, cardType: candidate.cardType)
            }
            if disallowedCycleTargets.contains(candidate.id) {
                return .circularReference(targetTitle: candidate.displayTitle)
            }
            if candidate.profileId != profileId {
                return .crossProfile(targetTitle: candidate.displayTitle)
            }
            return nil
        }

        // Empty query: indexedEntries is already sorted by title + stable ID
        if query.isEmpty {
            return indexedEntries.map { entry in
                CardSearchResult(
                    card: entry.card,
                    tier: nil,
                    isPrefixMatch: false,
                    titleHighlightRange: nil,
                    matchedExcerpt: nil,
                    disabledReason: disabledReason(for: entry.card)
                )
            }
        }

        let foldedQuery = foldForPrefilter(query)
        let foldedQueryUTF8 = Array(foldedQuery.utf8)
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

        var results: [CardSearchResult] = []
        results.reserveCapacity(min(indexedEntries.count, 128))

        for entry in indexedEntries {
            let card = entry.card

            // Tier 1: Full canonical display title (falls back to card-type name when untitled)
            let searchableTitle = card.displayTitle
            if containsUTF8Bytes(haystack: entry.foldedTitle, needle: foldedQueryUTF8),
               let range = searchableTitle.range(of: query, options: options) {
                let nsRange = NSRange(range, in: searchableTitle)
                let isPrefix = range.lowerBound == searchableTitle.startIndex
                results.append(CardSearchResult(
                    card: card,
                    tier: .title,
                    isPrefixMatch: isPrefix,
                    titleHighlightRange: nsRange,
                    matchedExcerpt: nil,
                    disabledReason: disabledReason(for: card)
                ))
                continue
            }

            // Tier 2: Optional description
            if !entry.foldedDescription.isEmpty,
               containsUTF8Bytes(haystack: entry.foldedDescription, needle: foldedQueryUTF8),
               let match = findBestLineMatch(in: card.cardDescription, query: query, options: options) {
                let excerpt = makeCenteredExcerpt(line: match.line, matchRange: match.range)
                results.append(CardSearchResult(
                    card: card,
                    tier: .description,
                    isPrefixMatch: match.isFieldStart,
                    titleHighlightRange: nil,
                    matchedExcerpt: excerpt,
                    disabledReason: disabledReason(for: card)
                ))
                continue
            }

            // Tier 3: Own literal text runs (references are strict boundaries; never bridge across them)
            var bestContentMatch: LineMatch?
            for idx in entry.foldedLiteralRuns.indices {
                let foldedRun = entry.foldedLiteralRuns[idx]
                guard !foldedRun.isEmpty,
                      containsUTF8Bytes(haystack: foldedRun, needle: foldedQueryUTF8) else {
                    continue
                }
                let literal = entry.literalRuns[idx]
                if let match = findBestLineMatch(in: literal, query: query, options: options) {
                    if let currentBest = bestContentMatch {
                        if match.isLineStart && !currentBest.isLineStart {
                            bestContentMatch = match
                        }
                    } else {
                        bestContentMatch = match
                        if match.isLineStart {
                            break
                        }
                    }
                }
            }

            if let match = bestContentMatch {
                let excerpt = makeCenteredExcerpt(line: match.line, matchRange: match.range)
                results.append(CardSearchResult(
                    card: card,
                    tier: .content,
                    isPrefixMatch: match.isLineStart,
                    titleHighlightRange: nil,
                    matchedExcerpt: excerpt,
                    disabledReason: disabledReason(for: card)
                ))
            }
        }

        results.sort { lhs, rhs in
            let lTier = lhs.tier?.rawValue ?? Int.max
            let rTier = rhs.tier?.rawValue ?? Int.max
            if lTier != rTier {
                return lTier < rTier
            }
            if lhs.isPrefixMatch != rhs.isPrefixMatch {
                return lhs.isPrefixMatch && !rhs.isPrefixMatch
            }
            return Card.compareByTitleAndID(lhs.card, rhs.card)
        }

        return results
    }

    /// Zero-allocation raw UTF-8 substring search using `memmem` from Darwin C stdlib (~200x faster than ICU collation).
    @inline(__always)
    private static func containsUTF8Bytes(haystack: String, needle: [UInt8]) -> Bool {
        guard !needle.isEmpty else { return true }
        let needleCount = needle.count
        var mutableHaystack = haystack
        return mutableHaystack.withUTF8 { hayBuf in
            guard hayBuf.count >= needleCount, let hayBase = hayBuf.baseAddress else {
                return false
            }
            return needle.withUnsafeBytes { needleBuf in
                guard let needleBase = needleBuf.baseAddress else { return false }
                return memmem(hayBase, hayBuf.count, needleBase, needleCount) != nil
            }
        }
    }

    private struct LineMatch {
        let line: String
        let range: Range<String.Index>
        let isFieldStart: Bool
        let isLineStart: Bool
    }

    private static func findBestLineMatch(
        in text: String,
        query: String,
        options: String.CompareOptions
    ) -> LineMatch? {
        guard let firstMatch = text.range(of: query, options: options) else {
            return nil
        }

        let (line, lineStart) = extractLine(containing: firstMatch, in: text)
        let localStart = line.index(line.startIndex, offsetBy: text.distance(from: lineStart, to: firstMatch.lowerBound))
        let localEnd = line.index(localStart, offsetBy: text.distance(from: firstMatch.lowerBound, to: firstMatch.upperBound))
        let isFieldStart = firstMatch.lowerBound == text.startIndex
        let isLineStart = firstMatch.lowerBound == lineStart
        return LineMatch(
            line: line,
            range: localStart..<localEnd,
            isFieldStart: isFieldStart,
            isLineStart: isLineStart
        )
    }

    private static func extractLine(
        containing range: Range<String.Index>,
        in text: String
    ) -> (line: String, lineStart: String.Index) {
        var start = range.lowerBound
        while start > text.startIndex {
            let prev = text.index(before: start)
            if text[prev].isNewline {
                break
            }
            start = prev
        }

        var end = range.upperBound
        while end < text.endIndex {
            if text[end].isNewline {
                break
            }
            end = text.index(after: end)
        }

        return (String(text[start..<end]), start)
    }

    /// Centers a long matching line around the matched substring with `…` ellipses while guaranteeing
    /// the entire matched substring remains visible and its exact NSRange maps cleanly to original characters (§8.2).
    public static func makeCenteredExcerpt(
        line: String,
        matchRange: Range<String.Index>,
        maxLength: Int = 92
    ) -> HighlightedExcerpt {
        let totalChars = line.count
        if totalChars <= maxLength {
            return HighlightedExcerpt(text: line, highlightRange: NSRange(matchRange, in: line))
        }

        let matchStartOffset = line.distance(from: line.startIndex, to: matchRange.lowerBound)
        let matchCharCount = line.distance(from: matchRange.lowerBound, to: matchRange.upperBound)

        let targetBudget = max(maxLength, matchCharCount + 12)
        let remainingContext = max(0, targetBudget - matchCharCount)
        let leadingBudget = remainingContext / 2
        let trailingBudget = remainingContext - leadingBudget

        var windowStart = max(0, matchStartOffset - leadingBudget)
        var windowEnd = min(totalChars, matchStartOffset + matchCharCount + trailingBudget)

        if windowStart == 0 {
            windowEnd = min(totalChars, targetBudget)
        } else if windowEnd == totalChars {
            windowStart = max(0, totalChars - targetBudget)
        }

        windowStart = min(windowStart, matchStartOffset)
        windowEnd = max(windowEnd, matchStartOffset + matchCharCount)

        let startIdx = line.index(line.startIndex, offsetBy: windowStart)
        let endIdx = line.index(line.startIndex, offsetBy: windowEnd)
        let needsLeadingEllipsis = windowStart > 0
        let needsTrailingEllipsis = windowEnd < totalChars

        var excerpt = ""
        if needsLeadingEllipsis {
            excerpt.append("…")
        }
        let prefixUTF16Count = excerpt.utf16.count
        let slice = line[startIdx..<endIdx]
        excerpt.append(contentsOf: slice)
        if needsTrailingEllipsis {
            excerpt.append("…")
        }

        let relativeStartUTF16 = line.utf16.distance(from: startIdx, to: matchRange.lowerBound)
        let matchUTF16Len = line.utf16.distance(from: matchRange.lowerBound, to: matchRange.upperBound)
        let highlightNSRange = NSRange(location: prefixUTF16Count + relativeStartUTF16, length: matchUTF16Len)

        return HighlightedExcerpt(text: excerpt, highlightRange: highlightNSRange)
    }

    private static func computeAncestors(
        of targetCardId: UUID,
        entries: [IndexedCardSearchEntry]
    ) -> Set<UUID> {
        var reverseAdj: [UUID: [UUID]] = [:]
        for entry in entries {
            for targetId in entry.card.allOutgoingReferencedCardIds {
                reverseAdj[targetId, default: []].append(entry.card.id)
            }
        }

        var ancestors = Set<UUID>()
        var queue = reverseAdj[targetCardId] ?? []
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if ancestors.insert(current).inserted {
                if let parents = reverseAdj[current] {
                    queue.append(contentsOf: parents)
                }
            }
        }
        return ancestors
    }
}
