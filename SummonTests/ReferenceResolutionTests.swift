import XCTest
@testable import Summon

final class ReferenceResolutionTests: XCTestCase {
    private let profileA = UUID()
    private let profileB = UUID()

    // §9.2 exact example & A12, A16: Exact authored order, repeated references, nested grandchild, zero metadata leakage
    func testExactSpecExampleAndNestedRepeatedExpansion() {
        let grandchild = Card(
            profileId: profileA,
            title: "Performance Clause",
            cardDescription: "Should never leak",
            segments: [.text("and performance")]
        )
        let reviewRules = Card(
            profileId: profileA,
            title: "Review rules",
            cardDescription: "Standard code review expectations",
            segments: [
                .text("Check correctness "),
                .reference(CardReference(targetCardId: grandchild.id)),
                .text(".")
            ],
            labelMode: .icon,
            symbolName: "checkmark.shield"
        )
        let parent = Card(
            profileId: profileA,
            title: "PR Review Prompt",
            cardDescription: "Main review template",
            segments: [
                .text("Review this change:\n"),
                .reference(CardReference(targetCardId: reviewRules.id)),
                .text("\nExplain key decisions.")
            ]
        )

        let snapshot = Dictionary(uniqueKeysWithValues: [grandchild, reviewRules, parent].map { ($0.id, $0) })
        let result = ReferenceResolver.resolveCard(cardId: parent.id, ownerProfileId: profileA, snapshot: snapshot)

        XCTAssertEqual(result, .success("Review this change:\nCheck correctness and performance.\nExplain key decisions."))

        // Repeated occurrence of same child expands every time without deduplication (§9.2, A16)
        let repeated = Card(
            profileId: profileA,
            title: "Repeated",
            segments: [
                .reference(CardReference(targetCardId: grandchild.id)),
                .text(" | "),
                .reference(CardReference(targetCardId: grandchild.id))
            ]
        )
        var snap2 = snapshot
        snap2[repeated.id] = repeated
        let repResult = ReferenceResolver.resolveCard(cardId: repeated.id, ownerProfileId: profileA, snapshot: snap2)
        XCTAssertEqual(repResult, .success("and performance | and performance"))
    }

    // A12: Multiline Unicode, indentation, spaces, and Markdown survive verbatim
    func testVerbatimUnicodeAndMarkdownPreservation() {
        let markdown = "  ## Heading — 日本語 🚀\n\t- `code_block()`  \n\n> Quoted line\n"
        let card = Card(profileId: profileA, title: "MD", segments: [.text(markdown)])
        let result = ReferenceResolver.resolveCard(cardId: card.id, ownerProfileId: profileA, snapshot: [card.id: card])
        XCTAssertEqual(result, .success(markdown))
    }

    // A13: Text, Icon, and Image label modes produce identical plain text output
    func testAllVisualLabelModesProduceIdenticalPayload() {
        let payload = "Exact prompt text with\nmultiple lines."
        let textCard = Card(profileId: profileA, title: "A", segments: [.text(payload)], labelMode: .text)
        let iconCard = Card(profileId: profileA, title: "A", segments: [.text(payload)], labelMode: .icon, symbolName: "bolt")
        let imgCard  = Card(profileId: profileA, title: "A", segments: [.text(payload)], labelMode: .image, imageAssetId: String(repeating: "a", count: 64))

        let r1 = ReferenceResolver.resolveCard(cardId: textCard.id, ownerProfileId: profileA, snapshot: [textCard.id: textCard])
        let r2 = ReferenceResolver.resolveCard(cardId: iconCard.id, ownerProfileId: profileA, snapshot: [iconCard.id: iconCard])
        let r3 = ReferenceResolver.resolveCard(cardId: imgCard.id,  ownerProfileId: profileA, snapshot: [imgCard.id: imgCard])

        XCTAssertEqual(r1, .success(payload))
        XCTAssertEqual(r1, r2)
        XCTAssertEqual(r2, r3)
    }

    // §6.5: Existing empty child contributes empty string; whole card with zero resolved chars returns .emptyResolvedOutput
    func testEmptyChildVersusEmptyWholeCard() {
        let emptyChild = Card(profileId: profileA, title: "Empty Child", segments: [])
        let parentWithText = Card(
            profileId: profileA,
            title: "Parent",
            segments: [.text("Prefix"), .reference(CardReference(targetCardId: emptyChild.id)), .text("Suffix")]
        )
        let parentOnlyEmptyChild = Card(
            profileId: profileA,
            title: "Only Empty",
            segments: [.reference(CardReference(targetCardId: emptyChild.id))]
        )

        let snap = [emptyChild.id: emptyChild, parentWithText.id: parentWithText, parentOnlyEmptyChild.id: parentOnlyEmptyChild]
        XCTAssertEqual(
            ReferenceResolver.resolveCard(cardId: parentWithText.id, ownerProfileId: profileA, snapshot: snap),
            .success("PrefixSuffix")
        )
        XCTAssertEqual(
            ReferenceResolver.resolveCard(cardId: parentOnlyEmptyChild.id, ownerProfileId: profileA, snapshot: snap),
            .failure(.emptyResolvedOutput(cardTitle: "Only Empty"))
        )
    }

    // A29: Missing card, corrupted cross-profile link, and circular graph all report explicit errors without partial text
    func testIntegrityErrorsFailExplicitly() {
        let missingId = UUID()
        let missingParent = Card(profileId: profileA, title: "Broken", segments: [.text("Start"), .reference(CardReference(targetCardId: missingId))])
        let resMissing = ReferenceResolver.resolveCard(cardId: missingParent.id, ownerProfileId: profileA, snapshot: [missingParent.id: missingParent])
        XCTAssertEqual(resMissing, .failure(.missingReferencedCard(parentTitle: "Broken", targetCardId: missingId)))

        // Cross-profile corruption (§13.1, A29)
        let foreignCard = Card(profileId: profileB, title: "Foreign Secret", segments: [.text("Secret")])
        let crossParent = Card(profileId: profileA, title: "Leaker", segments: [.reference(CardReference(targetCardId: foreignCard.id))])
        let resCross = ReferenceResolver.resolveCard(
            cardId: crossParent.id,
            ownerProfileId: profileA,
            snapshot: [foreignCard.id: foreignCard, crossParent.id: crossParent]
        )
        XCTAssertEqual(resCross, .failure(.crossProfileReference(parentTitle: "Leaker", targetTitle: "Foreign Secret", targetCardId: foreignCard.id)))

        // Corrupted indirect cycle A -> B -> A
        let idA = UUID()
        let idB = UUID()
        let cardA = Card(id: idA, profileId: profileA, title: "Alpha", segments: [.reference(CardReference(targetCardId: idB))])
        let cardB = Card(id: idB, profileId: profileA, title: "Beta", segments: [.reference(CardReference(targetCardId: idA))])
        let resCycle = ReferenceResolver.resolveCard(cardId: idA, ownerProfileId: profileA, snapshot: [idA: cardA, idB: cardB])
        XCTAssertEqual(resCycle, .failure(.circularReference(chainTitles: ["Alpha", "Beta", "Alpha"])))
    }

    // Security & §9.3: Exponential DAG bomb is bounded safely without OOM; deep linear chains work without shallow cap
    func testDeepChainWorksAndExponentialDAGIsBounded() {
        // 300-level deep non-cyclic chain must resolve cleanly (no shallow nesting cap §9.3)
        var cards: [UUID: Card] = [:]
        var prevId: UUID?
        for i in 0..<300 {
            let id = UUID()
            let segs: [ContentSegment] = prevId.map { [.text("."), .reference(CardReference(targetCardId: $0))] } ?? [.text("LEAF")]
            cards[id] = Card(id: id, profileId: profileA, title: "Level \(i)", segments: segs)
            prevId = id
        }
        let deepRes = ReferenceResolver.resolveCard(cardId: prevId!, ownerProfileId: profileA, snapshot: cards)
        if case .success(let text) = deepRes {
            XCTAssertTrue(text.hasSuffix("LEAF"))
            XCTAssertEqual(text.count, 299 + 4)
        } else {
            XCTFail("Expected deep linear chain to resolve cleanly, got \(deepRes)")
        }

        // Exponential billion-laughs DAG: 2^25 * 1 KB = 32 GB -> must abort cleanly at memory budget
        var dag: [UUID: Card] = [:]
        let baseId = UUID()
        dag[baseId] = Card(id: baseId, profileId: profileA, title: "Base", segments: [.text(String(repeating: "X", count: 1024))])
        var lastId = baseId
        for level in 1...22 {
            let id = UUID()
            dag[id] = Card(id: id, profileId: profileA, title: "Doubler \(level)", segments: [
                .reference(CardReference(targetCardId: lastId)),
                .reference(CardReference(targetCardId: lastId))
            ])
            lastId = id
        }
        let bombRes = ReferenceResolver.resolveCard(
            cardId: lastId,
            ownerProfileId: profileA,
            snapshot: dag,
            maxOutputBytes: 2 * 1024 * 1024 // 2 MB cap for quick deterministic test
        )
        XCTAssertEqual(bombRes, .failure(.outputSizeLimitExceeded(maxBytes: 2 * 1024 * 1024)))
    }

    // A21 & §10: Direct backlinks with exact occurrence counts
    func testDirectBacklinksOccurrenceCounts() {
        let child = Card(profileId: profileA, title: "Child")
        let parentOne = Card(profileId: profileA, title: "Alpha Parent", segments: [
            .reference(CardReference(targetCardId: child.id)),
            .text(" middle "),
            .reference(CardReference(targetCardId: child.id))
        ])
        let parentTwo = Card(profileId: profileA, title: "Beta Parent", segments: [
            .reference(CardReference(targetCardId: child.id))
        ])
        let grandparent = Card(profileId: profileA, title: "Grandparent", segments: [
            .reference(CardReference(targetCardId: parentTwo.id))
        ])

        let backlinks = ReferenceGraph.directParents(of: child.id, in: profileA, cards: [child, parentTwo, grandparent, parentOne])
        XCTAssertEqual(backlinks.count, 2)
        XCTAssertEqual(backlinks[0].parentCard.id, parentOne.id)
        XCTAssertEqual(backlinks[0].occurrenceCount, 2)
        XCTAssertEqual(backlinks[1].parentCard.id, parentTwo.id)
        XCTAssertEqual(backlinks[1].occurrenceCount, 1)
    }
}
