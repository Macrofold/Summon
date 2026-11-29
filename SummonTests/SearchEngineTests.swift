import XCTest
@testable import Summon

final class SearchEngineTests: XCTestCase {
    private let profileA = UUID()
    private let profileB = UUID()

    // A17 & §8.2 exact example: Title > Description > Own Literal Content; repetition never overrides field priority
    func testStrictThreeTierFieldPriority() {
        let titleCard = Card(
            profileId: profileA,
            title: "Performance review",
            cardDescription: "General checklist",
            segments: [.text("Review deliverables carefully.")]
        )
        let descCard = Card(
            profileId: profileA,
            title: "Post-sprint retrospective",
            cardDescription: "Use after performance work",
            segments: [.text("Reflect on wins and bottlenecks.")]
        )
        let bodyCard = Card(
            profileId: profileA,
            title: "Load checklist",
            cardDescription: "Server verification",
            segments: [.text("Check performance under load. Measure performance, performance, performance!")]
        )

        let results = SearchEngine.search(
            query: "performance",
            in: profileA,
            cards: [bodyCard, descCard, titleCard]
        )

        XCTAssertEqual(results.map(\.card.id), [titleCard.id, descCard.id, bodyCard.id])
        XCTAssertEqual(results[0].tier, .title)
        XCTAssertEqual(results[1].tier, .description)
        XCTAssertEqual(results[2].tier, .content)
        XCTAssertNotNil(results[0].titleHighlightRange)
        XCTAssertNotNil(results[1].matchedExcerpt)
        XCTAssertNotNil(results[2].matchedExcerpt)
    }

    // Prefix match precedes non-prefix substring match within the same tier (§8.2)
    func testPrefixPrecedesNonPrefixWithinTier() {
        let contains = Card(profileId: profileA, title: "Alpha Review Guide")
        let prefix = Card(profileId: profileA, title: "Review Checklist")

        let results = SearchEngine.search(query: "review", in: profileA, cards: [contains, prefix])
        XCTAssertEqual(results.map(\.card.id), [prefix.id, contains.id])
        XCTAssertTrue(results[0].isPrefixMatch)
        XCTAssertFalse(results[1].isPrefixMatch)
    }

    // A18: Deep match inside long multiline body highlights exact matching substring on actual matching line
    func testDeepMultilineContentExcerptAndExactHighlight() {
        let longLeading = String(repeating: "context words ", count: 10)
        let longTrailing = String(repeating: " trailing details", count: 10)
        let body = """
        Line 1 introduction
        Line 2 setup instructions
        Line 3 notes
        \(longLeading)Critical Latency Budget\(longTrailing)
        Line 5 conclusion
        """
        let card = Card(
            profileId: profileA,
            title: "Deep Prompt",
            cardDescription: "Long body test",
            segments: [.text(body)]
        )

        let results = SearchEngine.search(query: "latency budget", in: profileA, cards: [card])
        XCTAssertEqual(results.count, 1)
        guard let excerpt = results[0].matchedExcerpt else {
            return XCTFail("Expected content excerpt")
        }
        XCTAssertTrue(excerpt.text.hasPrefix("…"))
        XCTAssertTrue(excerpt.text.hasSuffix("…"))

        let nsText = excerpt.text as NSString
        let highlighted = nsText.substring(with: excerpt.highlightRange)
        XCTAssertEqual(highlighted, "Latency Budget")
    }

    // Diacritic-insensitive matching preserves exact highlight range in original accented text (§8.2)
    func testDiacriticInsensitiveOriginalCaseHighlight() {
        let card = Card(
            profileId: profileA,
            title: "Résumé & Café Guidelines",
            cardDescription: "Naïve assumptions check",
            segments: [.text("Review über architecture")]
        )

        let r1 = SearchEngine.search(query: "cafe", in: profileA, cards: [card])
        XCTAssertEqual(r1.count, 1)
        let highlightedTitle = (card.title as NSString).substring(with: r1[0].titleHighlightRange!)
        XCTAssertEqual(highlightedTitle, "Café")

        let r2 = SearchEngine.search(query: "naive", in: profileA, cards: [card])
        XCTAssertEqual(r2.count, 1)
        let excerpt2 = r2[0].matchedExcerpt!
        XCTAssertEqual((excerpt2.text as NSString).substring(with: excerpt2.highlightRange), "Naïve")
    }

    // §8.2: References are search boundaries; never bridge text across a reference or duplicate child content into parent
    func testReferencesAreStrictSearchBoundaries() {
        let child = Card(
            profileId: profileA,
            title: "Child Card",
            cardDescription: "UniqueChildDescription",
            segments: [.text("SecretChildBodyToken")]
        )
        let parent = Card(
            profileId: profileA,
            title: "Parent Card",
            cardDescription: "Parent desc",
            segments: [
                .text("alpha"),
                .reference(CardReference(targetCardId: child.id)),
                .text("beta")
            ]
        )

        // Must NOT manufacture "alphabeta" across reference boundary
        let bridged = SearchEngine.search(query: "alphabeta", in: profileA, cards: [child, parent])
        XCTAssertTrue(bridged.isEmpty)

        // Must find ONLY child, not parent, for child's own content/description
        let childOnly = SearchEngine.search(query: "SecretChildBodyToken", in: profileA, cards: [child, parent])
        XCTAssertEqual(childOnly.map(\.card.id), [child.id])
    }

    // A35: Strict profile isolation in search
    func testProfileIsolation() {
        let cardA = Card(profileId: profileA, title: "Shared Term")
        let cardB = Card(profileId: profileB, title: "Shared Term")

        let results = SearchEngine.search(query: "Shared", in: profileA, cards: [cardA, cardB])
        XCTAssertEqual(results.map(\.card.id), [cardA.id])
    }

    // A37: Titles longer than 32-char canvas limit remain fully searchable across Text, Icon, and Image modes
    func testLongTitleSearchableInIconAndImageModes() {
        let longTitle = "Very Long Descriptive Prompt Title Beyond Thirty-Two Chars — QuantumFlux"
        let iconCard = Card(profileId: profileA, title: longTitle, labelMode: .icon, symbolName: "bolt")
        XCTAssertLessThanOrEqual(iconCard.displayShortTitle.count, 32)

        let results = SearchEngine.search(query: "QuantumFlux", in: profileA, cards: [iconCard])
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].tier, .title)
    }

    // A27 & §8.3: Self-reference and cycle targets are marked disabled with exact reasons
    func testSelfReferenceAndCycleDisabledAnnotations() {
        let cardC = Card(profileId: profileA, title: "Card C")
        let cardB = Card(profileId: profileA, title: "Card B", segments: [.reference(CardReference(targetCardId: cardC.id))])
        let cardA = Card(profileId: profileA, title: "Card A", segments: [.reference(CardReference(targetCardId: cardB.id))])
        let safeCard = Card(profileId: profileA, title: "Card Safe")

        let results = SearchEngine.search(
            query: "Card",
            in: profileA,
            cards: [cardA, cardB, cardC, safeCard],
            sourceCardId: cardC.id
        )

        let byId = Dictionary(uniqueKeysWithValues: results.map { ($0.card.id, $0) })
        XCTAssertEqual(byId[cardC.id]?.disabledReason, .selfReference)
        XCTAssertEqual(byId[cardB.id]?.disabledReason, .circularReference(targetTitle: "Card B"))
        XCTAssertEqual(byId[cardA.id]?.disabledReason, .circularReference(targetTitle: "Card A"))
        XCTAssertNil(byId[safeCard.id]?.disabledReason)
    }
}
