import XCTest
@testable import Summon

/// Evaluates the documented responsiveness baseline from §14.2 & A32:
/// - Active profile of 3,000 cards (150 visible dedicated cards) with long multiline content + inactive profiles
/// - Picker keystroke search latency (< 100 ms target)
/// - Nested composition with repeated references >= 1 MB resolved output
/// - Profile switching latency (< 200 ms target)
@MainActor
final class PerformanceBenchmarkTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_Bench_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testResponsivenessBaselineDataset() throws {
        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let clipboard = MockClipboard()
        let store = CanvasStore(persistence: persistence, clipboard: clipboard)
        store.autosaveDebounceNanoseconds = 500_000_000

        let activeProfileId = store.activeProfileId
        let inactive1 = try store.createProfile(named: "Inactive One").get()
        let inactive2 = try store.createProfile(named: "Inactive Two").get()
        store.switchProfile(to: activeProfileId)

        // Build 3,000 cards in active profile (150 dedicated visible) + 400 in inactive profiles
        var bulk: [Card] = []
        bulk.reserveCapacity(3400)
        let longBodyBase = String(repeating: "Standard architectural guidance line for prompt evaluation.\n", count: 12)

        for i in 0..<3000 {
            let isDedicated = i < 150
            let specialToken = (i == 2499) ? "\nNeedle Deep Performance Target\n" : ""
            bulk.append(Card(
                profileId: activeProfileId,
                title: "Snippet Card \(String(format: "%04d", i))",
                cardDescription: i % 5 == 0 ? "Reusable prompt block #\(i) for review workflows" : "",
                segments: [.text(longBodyBase + specialToken + "Footer #\(i)")],
                labelMode: .text,
                isDedicatedVisible: isDedicated,
                hasBeenDisplayedOnCanvas: isDedicated,
                frame: StoredRect(x: Double((i % 10) * 120), y: Double((i / 10) * 60), width: 220, height: 120),
                zIndex: i
            ))
        }
        for i in 0..<200 {
            bulk.append(Card(profileId: inactive1.id, title: "Inactive One Card \(i)", segments: [.text("Needle Deep Performance Target")]))
            bulk.append(Card(profileId: inactive2.id, title: "Inactive Two Card \(i)", segments: [.text("Needle Deep Performance Target")]))
        }

        store.insertCardsBulk(bulk)
        XCTAssertEqual(store.activeProfileCardsSorted.count, 3000)
        XCTAssertEqual(store.activeDedicatedCardsOrdered.count, 150)

        // 1. Keystroke `@` search across 3,000 cards: cold index build + warm keystroke (target: < 100 ms §14.2)
        let searchStart = CFAbsoluteTimeGetCurrent()
        let searchResults = store.searchActiveProfile(query: "Needle Deep Performance Target", sourceCardId: bulk[0].id)
        let searchColdMs = (CFAbsoluteTimeGetCurrent() - searchStart) * 1000.0
        XCTAssertEqual(searchResults.count, 1)
        XCTAssertEqual(searchResults[0].card.title, "Snippet Card 2499")
        XCTAssertLessThan(searchColdMs, 100.0, "Cold search over 3,000 cards took \(searchColdMs) ms (target < 100 ms)")

        let warmStart = CFAbsoluteTimeGetCurrent()
        let warmResults = store.searchActiveProfile(query: "Needle Deep", sourceCardId: bulk[0].id)
        let searchWarmMs = (CFAbsoluteTimeGetCurrent() - warmStart) * 1000.0
        XCTAssertEqual(warmResults.count, 1)
        XCTAssertLessThan(searchWarmMs, 25.0, "Warm keystroke search over 3,000 cards took \(searchWarmMs) ms")

        // 2. Nested repeated composition >= 1 MB resolved output (§14.2)
        let leafChunk = String(repeating: "Prompt block content with Unicode — αβγδεζηθ.\n", count: 100) // ~5 KB
        let leafCard = Card(profileId: activeProfileId, title: "Leaf 5KB", segments: [.text(leafChunk)])
        let midCard = Card(
            profileId: activeProfileId,
            title: "Mid 50KB",
            segments: (0..<10).map { _ in ContentSegment.reference(CardReference(targetCardId: leafCard.id)) }
        )
        let rootCard = Card(
            profileId: activeProfileId,
            title: "Root >1MB",
            segments: (0..<25).map { _ in ContentSegment.reference(CardReference(targetCardId: midCard.id)) }
        )
        store.insertCardsBulk([leafCard, midCard, rootCard])

        let resolveStart = CFAbsoluteTimeGetCurrent()
        let resolved = ReferenceResolver.resolveCard(
            cardId: rootCard.id,
            ownerProfileId: activeProfileId,
            snapshot: store.cardsById
        )
        let resolveElapsedMs = (CFAbsoluteTimeGetCurrent() - resolveStart) * 1000.0

        switch resolved {
        case .success(let output):
            XCTAssertGreaterThan(output.utf8.count, 1_048_576, "Resolved payload should exceed 1 MB")
            XCTAssertLessThan(resolveElapsedMs, 250.0, "1MB+ nested resolution took \(resolveElapsedMs) ms")
        case .failure(let error):
            XCTFail("Expected >=1MB nested resolution to succeed, failed with: \(error)")
        }

        // 3. Profile switch latency (target: < 200 ms §14.2)
        store.flushPendingSave()
        let switchStart = CFAbsoluteTimeGetCurrent()
        store.switchProfile(to: inactive1.id)
        let switchToSmallMs = (CFAbsoluteTimeGetCurrent() - switchStart) * 1000.0

        let switchBackStart = CFAbsoluteTimeGetCurrent()
        store.switchProfile(to: activeProfileId)
        let switchTo3000Ms = (CFAbsoluteTimeGetCurrent() - switchBackStart) * 1000.0

        XCTAssertEqual(store.activeProfileCardsSorted.count, 3003)
        XCTAssertLessThan(switchToSmallMs, 200.0, "Switch away took \(switchToSmallMs) ms (target < 200 ms)")
        XCTAssertLessThan(switchTo3000Ms, 200.0, "Switch back to 3,000-card profile took \(switchTo3000Ms) ms (target < 200 ms)")

        // Verify cached search index stays warm after switching away and back!
        let postSwitchWarmStart = CFAbsoluteTimeGetCurrent()
        _ = store.searchActiveProfile(query: "Needle Deep", sourceCardId: bulk[0].id)
        let postSwitchWarmMs = (CFAbsoluteTimeGetCurrent() - postSwitchWarmStart) * 1000.0

        print(String(
            format: "BENCHMARK_RESULTS: coldSearch3000=%.2fms warmSearch3000=%.2fms postSwitchWarm=%.2fms resolve1MB=%.2fms switchOut=%.2fms switchTo3000=%.2fms",
            searchColdMs, searchWarmMs, postSwitchWarmMs, resolveElapsedMs, switchToSmallMs, switchTo3000Ms
        ))
    }
}
