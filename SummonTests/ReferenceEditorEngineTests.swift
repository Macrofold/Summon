import XCTest
import AppKit
@testable import Summon

/// Tests the native TextKit 2 `ReferenceNSTextView` editing behaviors:
/// - Atomic embedded reference loading & round-trip segment extraction (§7.3, §9.1)
/// - `@` trigger opening, live query updates, `@@` literal escape, Escape preservation (§8.1, A19, A20)
/// - Selected-text Command–C copying resolved text without dismissing overlay (§7.3, A11)
/// - Same-profile live reference paste vs cross-profile rejection vs plain-text paste (§7.3, §8.3, A35)
@MainActor
final class ReferenceEditorEngineTests: XCTestCase {
    private var tempDir: URL!
    private var clipboard: MockClipboard!
    private var store: CanvasStore!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_EditorTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        clipboard = MockClipboard()
        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        store = CanvasStore(persistence: persistence, clipboard: clipboard)
        store.autosaveDebounceNanoseconds = 0
        store.beginOverlayInvocation(usableSize: CGSize(width: 1440, height: 900))
    }

    override func tearDown() async throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private func makeTextView(for cardId: UUID, session: AtMentionSession) -> ReferenceNSTextView {
        let card = store.card(by: cardId)!
        let tv = ReferenceNSTextView(usingTextLayoutManager: true)
        tv.frame = NSRect(x: 0, y: 0, width: 420, height: 200)
        tv.store = store
        tv.cardId = card.id
        tv.mentionSession = session
        tv.loadSegments(card.segments, caretLocation: 0, font: NSFont.systemFont(ofSize: 13))
        return tv
    }

    // A19 & A20: Typing `@` opens picker, typing/backspacing updates query, selecting inserts atomic live reference; `@@` escapes to literal `@`
    func testAtTriggerInsertionAndLiteralEmailEscape() {
        let child = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Review Checklist")
        store.updateCardDescription(cardId: child.id, description: "Verify edge cases")
        store.updateCardSegments(cardId: child.id, segments: [.text("Check edge cases.")])

        let parent = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent")
        store.updateCardSegments(cardId: parent.id, segments: [.text("Intro: ")])

        let session = AtMentionSession()
        let tv = makeTextView(for: parent.id, session: session)
        tv.setSelectedRange(NSRange(location: 7, length: 0))

        // Type `@Revw` then backspace `w` -> picker stays open and matches Review Checklist!
        tv.insertText("@", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(session.isOpen)
        tv.insertText("R", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText("e", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText("v", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText("w", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.deleteBackward(nil)
        XCTAssertTrue(session.isOpen)
        XCTAssertEqual(session.query, "Rev")
        XCTAssertEqual(session.results.first?.card.id, child.id)

        // Select result -> replaces `@Rev` with atomic live reference!
        tv.insertMentionReference(for: store.card(by: child.id)!)
        XCTAssertFalse(session.isOpen)

        let extracted = tv.extractSegments()
        XCTAssertEqual(extracted.count, 2)
        XCTAssertEqual(extracted[0], .text("Intro: "))
        if case .reference(let ref) = extracted[1] {
            XCTAssertEqual(ref.targetCardId, child.id)
        } else {
            XCTFail("Expected embedded reference segment")
        }

        // Now type literal email using `@@` escape (A20)
        tv.insertText(" user", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText("@", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(session.isOpen)
        tv.insertText("@", replacementRange: NSRange(location: NSNotFound, length: 0)) // second `@` escapes to one literal `@`
        XCTAssertFalse(session.isOpen)
        tv.insertText("example.com", replacementRange: NSRange(location: NSNotFound, length: 0))

        let extractedWithEmail = tv.extractSegments()
        XCTAssertEqual(extractedWithEmail.last, .text(" user@example.com"))
    }

    // A11 & A35: Selected-text Command–C copies resolved selection without dismissing overlay;
    // same-profile paste preserves live reference; cross-profile paste is rejected; plain-text paste transfers wording!
    func testSelectionCopySameProfilePasteAndCrossProfileRejection() throws {
        let profile1 = store.activeProfileId
        let child = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Tone")
        store.updateCardSegments(cardId: child.id, segments: [.text("concise and direct")])

        let parent = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Draft")
        store.updateCardSegments(cardId: parent.id, segments: [
            .text("Paragraph 1.\nBe "),
            .reference(CardReference(targetCardId: child.id)),
            .text(".\nParagraph 3.")
        ])

        var overlayDismissed = false
        store.onCopyConfirmedShouldDismiss = { _, _, _ in overlayDismissed = true }

        let session = AtMentionSession()
        let tv = makeTextView(for: parent.id, session: session)

        // Select "Be [Tone]." (characters 13..18: "Be " (3) + attachment (1) + "." (1) = 5)
        tv.setSelectedRange(NSRange(location: 13, length: 5))
        tv.copy(nil)

        // Resolved plain text written to clipboard; overlay MUST NOT dismiss (A11)
        XCTAssertEqual(clipboard.plainText, "Be concise and direct.")
        XCTAssertFalse(overlayDismissed)
        XCTAssertNotNil(clipboard.internalFragment)

        // Same-profile paste into another card preserves live reference!
        let sibling = store.createCard(openInEditor: false)
        let siblingTV = makeTextView(for: sibling.id, session: AtMentionSession())
        siblingTV.paste(nil)
        let siblingSegs = siblingTV.extractSegments()
        XCTAssertTrue(siblingSegs.contains {
            if case .reference(let ref) = $0 { return ref.targetCardId == child.id }
            return false
        })

        // Switch to Profile 2 and attempt internal reference paste -> MUST reject without modifying destination (A35)
        let profile2 = try store.createProfile(named: "Other Profile").get()
        XCTAssertEqual(store.activeProfileId, profile2.id)
        let foreignCard = store.createCard(openInEditor: false)
        store.updateCardSegments(cardId: foreignCard.id, segments: [.text("Original")])

        var transientError: String?
        let foreignTV = makeTextView(for: foreignCard.id, session: AtMentionSession())
        foreignTV.onShowTransientError = { transientError = $0 }
        foreignTV.setSelectedRange(NSRange(location: 8, length: 0))
        foreignTV.paste(nil)

        XCTAssertNotNil(transientError, "Cross-profile live reference paste must be rejected")
        XCTAssertEqual(foreignTV.extractSegments(), [.text("Original")])

        // Explicit Paste as Plain Text transfers resolved wording without live link (§7.3)
        foreignTV.pasteAsPlainText(nil)
        XCTAssertEqual(foreignTV.extractSegments(), [.text("OriginalBe concise and direct.")])
        _ = profile1
    }
}
