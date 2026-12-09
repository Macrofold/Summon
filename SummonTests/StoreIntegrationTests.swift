import XCTest
import AppKit
@testable import Summon

@MainActor
final class MockClipboard: ClipboardPublishing {
    var plainText: String?
    var internalFragment: InternalSnippetFragment?
    var shouldFailPublish: Bool = false
    var publishCallCount: Int = 0

    func publishPlainText(_ text: String) -> Bool {
        publishCallCount += 1
        if shouldFailPublish { return false }
        plainText = text
        internalFragment = nil
        return true
    }

    func publishEditorSelection(plainText: String, internalFragment: InternalSnippetFragment) -> Bool {
        publishCallCount += 1
        if shouldFailPublish { return false }
        self.plainText = plainText
        self.internalFragment = internalFragment
        return true
    }

    func readInternalFragment() -> InternalSnippetFragment? { internalFragment }
    func readPlainText() -> String? { plainText }
}

@MainActor
final class StoreIntegrationTests: XCTestCase {
    private var tempDir: URL!
    private var clipboard: MockClipboard!
    private var persistence: CanvasStorePersistence!
    private var store: CanvasStore!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_StoreTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        clipboard = MockClipboard()
        persistence = CanvasStorePersistence(baseDirectory: tempDir)
        store = CanvasStore(persistence: persistence, clipboard: clipboard)
        store.autosaveDebounceNanoseconds = 0
        store.beginOverlayInvocation(usableSize: CGSize(width: 1440, height: 900))
    }

    override func tearDown() async throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    // §2.2, §2.4, A34, A40: First launch, multiple profiles, unique validation, rename, delete oldest switch, last-profile lock
    func testProfileLifecycleAndRelaunchPersistence() {
        XCTAssertEqual(store.profiles.count, 1)
        XCTAssertEqual(store.activeProfile.name, "Personal")
        XCTAssertTrue(store.activeProfileCardsSorted.isEmpty)

        // Cannot delete final profile (§2.4, A40)
        if case .failure(let err) = store.deleteProfile(id: store.activeProfileId) {
            XCTAssertEqual(err, .cannotDeleteLastProfile)
        } else {
            XCTFail("Expected deleting final profile to fail")
        }

        // Trimmed case-insensitive uniqueness validation
        XCTAssertEqual(store.createProfile(named: "   "), .failure(.blankName))
        XCTAssertEqual(store.createProfile(named: "  personal "), .failure(.duplicateName("personal")))

        let openLegend = try! store.createProfile(named: "Open Legend").get()
        let avina = try! store.createProfile(named: "Avina").get()
        XCTAssertEqual(store.activeProfileId, avina.id)

        // Create card in Avina with custom geometry & color
        let avinaCard = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: avinaCard.id, rawInput: "Avina Prompt")
        store.updateCardSegments(cardId: avinaCard.id, segments: [.text("Avina content")])
        store.commitCardFrame(cardId: avinaCard.id, frame: CGRect(x: 128, y: 160, width: 310, height: 180))
        store.commitMasterListFrame(CGRect(x: 800, y: 80, width: 340, height: 500))

        // Switch to Open Legend and verify isolation
        store.switchProfile(to: openLegend.id)
        XCTAssertTrue(store.activeProfileCardsSorted.isEmpty)
        let olCard = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: olCard.id, rawInput: "Bane Rules")

        // Rename preserves identity & cards
        _ = store.renameProfile(id: openLegend.id, to: "Open Legend RPG")
        XCTAssertEqual(store.activeProfile.name, "Open Legend RPG")
        XCTAssertEqual(store.activeProfileCardsSorted.map(\.id), [olCard.id])

        // Simulate app relaunch (A04, A34)
        store.flushPendingSave()
        let relaunched = CanvasStore(persistence: persistence, clipboard: clipboard)
        XCTAssertEqual(relaunched.activeProfileId, openLegend.id)
        XCTAssertEqual(relaunched.activeProfile.name, "Open Legend RPG")
        relaunched.switchProfile(to: avina.id)
        XCTAssertEqual(relaunched.activeProfileCardsSorted.first?.frame.cgRect, CGRect(x: 128, y: 160, width: 310, height: 180))
        XCTAssertEqual(relaunched.activeProfile.masterListFrame.cgRect, CGRect(x: 800, y: 80, width: 340, height: 500))

        // Delete active profile -> switches to oldest remaining profile ("Personal") (§2.4, A40)
        let personalId = relaunched.profiles.first { $0.name == "Personal" }!.id
        if case .failure(let err) = relaunched.deleteProfile(id: avina.id) {
            XCTFail("Expected profile delete to succeed, failed with \(err)")
        }
        XCTAssertEqual(relaunched.activeProfileId, personalId)
        XCTAssertNil(relaunched.card(by: avinaCard.id))
    }

    // A24, A30, A36: Optional blank titles clear cleanly across all card types, transient UI closes on profile switch,
    // and persistence failure retains unsaved state even after successful copy (§7.2)
    func testUnfinishedDraftsAndPersistenceFailureBehavior() {
        let profile1Id = store.activeProfileId
        let profile2 = try! store.createProfile(named: "Work").get()
        store.switchProfile(to: profile1Id)

        let card = store.createCard(openInEditor: true)
        store.updateCardTitle(cardId: card.id, rawInput: "Valid Canonical Title")
        store.updateCardSegments(cardId: card.id, segments: [.text("Copyable body text")])
        store.flushPendingSave()

        // Clearing title to whitespace is allowed (titles are optional across all card types) with graceful fallback
        store.updateCardTitle(cardId: card.id, rawInput: "   ")
        XCTAssertEqual(store.card(by: card.id)?.title, "")
        XCTAssertEqual(store.card(by: card.id)?.displayTitle, "Snippet")
        XCTAssertEqual(store.card(by: card.id)?.displayShortTitle, "Snippet")

        // Open picker then switch profile (A36): transient UI closes, clipboard untouched!
        store.isIconPickerOpen = true
        clipboard.plainText = "Preexisting Clipboard"
        store.switchProfile(to: profile2.id)
        XCTAssertNil(store.editingCardId)
        XCTAssertFalse(store.isIconPickerOpen)
        XCTAssertEqual(clipboard.plainText, "Preexisting Clipboard")

        // Switch back & reopen card -> blank title persists cleanly
        store.switchProfile(to: profile1Id)
        store.openEditor(for: card.id)
        XCTAssertEqual(store.card(by: card.id)?.title, "")

        // Simulate disk write failure (§7.2): Unsaved state persists and is NOT cleared by successful copy!
        persistence.simulateWriteFailure = true
        store.updateCardDescription(cardId: card.id, description: "In-memory edit during disk outage")
        store.flushPendingSave()
        XCTAssertNotNil(store.persistenceError)
        XCTAssertTrue(store.hasUnsavedChanges)

        store.copyWholeCard(cardId: card.id)
        XCTAssertEqual(clipboard.plainText, "Copyable body text")
        XCTAssertNotNil(store.persistenceError, "Successful clipboard copy must NEVER clear persistence failure warning (§7.2)")

        // Recovery once disk works again
        persistence.simulateWriteFailure = false
        store.retrySave()
        XCTAssertNil(store.persistenceError)
        XCTAssertFalse(store.hasUnsavedChanges)
    }

    // A24: Back navigation preserves card history & caret position
    func testEditorBackNavigationStack() {
        let child = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Child")
        let parent = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent")

        store.openEditor(for: parent.id, pushCurrentToBackStack: false)
        store.currentEditorCaretLocation = 42
        store.openEditor(for: child.id, pushCurrentToBackStack: true)
        XCTAssertEqual(store.editingCardId, child.id)
        XCTAssertEqual(store.editorBackStack.count, 1)

        store.navigateEditorBack()
        XCTAssertEqual(store.editingCardId, parent.id)
        XCTAssertEqual(store.currentEditorCaretLocation, 42)
    }

    // A25 & A28: Direct dedicated visibility toggle & referenced-card deletion guard
    func testVisibilityToggleAndDeletionGuard() {
        let child = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Shared Clause")
        let savedFrame = CGRect(x: 200, y: 180, width: 260, height: 150)
        store.commitCardFrame(cardId: child.id, frame: savedFrame)

        // Toggle visibility off -> card hidden but geometry preserved
        store.toggleDedicatedVisibility(cardId: child.id)
        XCTAssertFalse(store.card(by: child.id)!.isDedicatedVisible)
        XCTAssertEqual(store.activeDedicatedCardsOrdered.count, 0)
        XCTAssertEqual(store.activeProfileCardsSorted.count, 1)

        // Toggle visibility back on -> exact geometry restored
        store.toggleDedicatedVisibility(cardId: child.id)
        XCTAssertTrue(store.card(by: child.id)!.isDedicatedVisible)
        XCTAssertEqual(store.card(by: child.id)?.frame.cgRect, savedFrame)

        // Reference child from parent -> deletion MUST be blocked and list direct parent (A28)
        let parent = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent Template")
        let reject = store.updateCardSegments(cardId: parent.id, segments: [.reference(CardReference(targetCardId: child.id))])
        XCTAssertNil(reject)

        let deleteBlocked = store.deleteCard(cardId: child.id)
        if case .failure(let error) = deleteBlocked {
            XCTAssertEqual(error.blockingParents.map(\.parentCard.id), [parent.id])
        } else {
            XCTFail("Expected deletion of referenced card to be blocked")
        }

        // Remove reference -> deletion now succeeds cleanly
        _ = store.updateCardSegments(cardId: parent.id, segments: [.text("No refs")])
        let deleteAllowed = store.deleteCard(cardId: child.id)
        if case .failure = deleteAllowed {
            XCTFail("Expected unreferenced card deletion to succeed")
        }
        XCTAssertNil(store.card(by: child.id))
    }

    // A41: Slow copy cancelled on profile switch never overwrites clipboard or dismisses new profile!
    func testSlowCopyCancelledOnProfileSwitch() async throws {
        let profile1 = store.activeProfileId
        let profile2 = try store.createProfile(named: "Second").get()
        store.switchProfile(to: profile1)

        let child = store.createCard(openInEditor: false)
        store.updateCardSegments(cardId: child.id, segments: [.text("Slow child content")])
        let parent = store.createCard(openInEditor: false)
        store.updateCardSegments(cardId: parent.id, segments: [.reference(CardReference(targetCardId: child.id))])

        var dismissCalled = false
        store.onCopyConfirmedShouldDismiss = { _, _, _ in
            dismissCalled = true
        }

        clipboard.plainText = "Original Clipboard"
        store.simulatedCopyDelayNanoseconds = 200_000_000 // 200 ms
        store.copyWholeCard(cardId: parent.id)
        XCTAssertTrue(store.isResolvingCopy)

        // Switch profile BEFORE the slow copy publishes!
        store.switchProfile(to: profile2.id)
        XCTAssertFalse(store.isResolvingCopy)

        // Wait past the original delay and verify late completion did NOTHING
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(clipboard.plainText, "Original Clipboard")
        XCTAssertFalse(dismissCalled)
        XCTAssertNil(store.copiedToast)
    }

    // A43: Simulated macOS clipboard refusal keeps overlay open & shows failure without Copied confirmation
    func testClipboardPublicationFailureStaysOpenWithoutFalseConfirmation() {
        let card = store.createCard(openInEditor: false)
        store.updateCardSegments(cardId: card.id, segments: [.text("Important prompt")])

        var dismissed = false
        store.onCopyConfirmedShouldDismiss = { _, _, _ in dismissed = true }
        clipboard.shouldFailPublish = true

        store.copyWholeCard(cardId: card.id)

        XCTAssertFalse(dismissed)
        XCTAssertNil(store.copiedToast)
        XCTAssertNotNil(store.errorBanner)
    }

    // §4.2: Escape closes innermost picker first, then editor, then signals overlay dismissal
    func testEscapeDismissalOrder() {
        let card = store.createCard(openInEditor: true)
        store.isIconPickerOpen = true
        store.isAtPickerOpen = true

        XCTAssertTrue(store.handleEscapeKey()) // closes @ picker
        XCTAssertFalse(store.isAtPickerOpen)
        XCTAssertTrue(store.isIconPickerOpen)
        XCTAssertEqual(store.editingCardId, card.id)

        XCTAssertTrue(store.handleEscapeKey()) // closes icon picker
        XCTAssertFalse(store.isIconPickerOpen)
        XCTAssertEqual(store.editingCardId, card.id)

        XCTAssertTrue(store.handleEscapeKey()) // closes editor
        XCTAssertNil(store.editingCardId)

        XCTAssertFalse(store.handleEscapeKey()) // ready to hide overlay
    }

    // A38: Unavailable saved SF Symbol preserves saved symbolName while flagging unavailability
    func testUnavailableSavedSymbolFallbackPreservesSymbolId() {
        let card = store.createCard(openInEditor: false)
        let fakeFutureSymbol = "future.nonexistent.symbol.v99"
        store.setCardSymbol(cardId: card.id, symbolName: fakeFutureSymbol)

        XCTAssertFalse(SymbolCatalog.isSymbolAvailable(fakeFutureSymbol))
        XCTAssertEqual(store.card(by: card.id)?.symbolName, fakeFutureSymbol)
        XCTAssertEqual(store.card(by: card.id)?.labelMode, .icon)
    }

    // Derived backlink index stays 100% consistent across add, duplicate, update, and remove operations
    func testDerivedBacklinkIndexStaysSynchronizedAndNoOpEditsDoNotDirtyStore() {
        let child = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Child")
        let parent = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent")
        store.flushPendingSave()
        XCTAssertFalse(store.hasUnsavedChanges)

        // No-op metadata writes must NOT spuriously mark store dirty
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent")
        store.updateCardDescription(cardId: parent.id, description: "")
        store.updateCardSegments(cardId: parent.id, segments: [])
        XCTAssertFalse(store.hasUnsavedChanges)

        // Add 2 occurrences -> backlink index reflects count 2
        store.updateCardSegments(cardId: parent.id, segments: [
            .reference(CardReference(targetCardId: child.id)),
            .text(" "),
            .reference(CardReference(targetCardId: child.id))
        ])
        let links1 = store.directParents(of: child.id)
        XCTAssertEqual(links1.count, 1)
        XCTAssertEqual(links1[0].occurrenceCount, 2)

        // Update to 1 occurrence -> backlink index drops cleanly to count 1
        store.updateCardSegments(cardId: parent.id, segments: [
            .reference(CardReference(targetCardId: child.id))
        ])
        XCTAssertEqual(store.directParents(of: child.id).first?.occurrenceCount, 1)

        // Remove all occurrences -> backlink index is empty
        store.updateCardSegments(cardId: parent.id, segments: [.text("Removed")])
        XCTAssertTrue(store.directParents(of: child.id).isEmpty)
    }

    // GEN05: Option+Click (skipAutoPaste: true) copies text & dismisses overlay while suppressing Auto-Paste
    func testOptionClickSkipAutoPastePropagatesToDismissCallback() async throws {
        let card = store.createCard(openInEditor: false)
        store.updateCardTitle(cardId: card.id, rawInput: "Quick Snippet")
        store.updateCardSegments(cardId: card.id, segments: [.text("Hello without paste")])
        store.beginOverlayInvocation(usableSize: CGSize(width: 1440, height: 900))

        var recordedSkipFlags: [Bool] = []
        store.onCopyConfirmedShouldDismiss = { _, _, skipAutoPaste in
            recordedSkipFlags.append(skipAutoPaste)
        }

        store.activateCard(cardId: card.id, skipAutoPaste: true)
        try await Task.sleep(nanoseconds: 220_000_000)
        XCTAssertEqual(clipboard.plainText, "Hello without paste")
        XCTAssertEqual(recordedSkipFlags, [true])

        store.activateCard(cardId: card.id)
        try await Task.sleep(nanoseconds: 220_000_000)
        XCTAssertEqual(recordedSkipFlags, [true, false])
    }

    // GEN04: OAuth / sized window.open() popups use linked child window while regular target=_blank loads in-card
    func testBrowserOAuthPopupClassification() {
        XCTAssertTrue(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "https://accounts.google.com/o/oauth2/v2/auth?client_id=abc"),
            hasExplicitWindowFeatures: false
        ))
        XCTAssertTrue(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "https://github.com/login/oauth/authorize?scope=read:user"),
            hasExplicitWindowFeatures: false
        ))
        XCTAssertTrue(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "https://app.example.com/custom-dialog"),
            hasExplicitWindowFeatures: true
        ))
        XCTAssertTrue(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "about:blank"),
            hasExplicitWindowFeatures: false
        ))
        XCTAssertFalse(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "https://developer.apple.com/documentation/webkit"),
            hasExplicitWindowFeatures: false
        ))
        XCTAssertFalse(BrowserSession.isOAuthOrPopupNavigation(
            url: URL(string: "https://github.com/apple/swift"),
            hasExplicitWindowFeatures: false
        ))
    }

    // Closing and reopening Summon must strictly hide/show without closing open Card Editors or modals.
    func testHideAndReopenOverlayPreservesOpenEditorAndModals() {
        let card = store.createCard(openInEditor: true)
        store.isThemePickerOpen = true
        store.activeDescriptionCardId = card.id
        store.isShiftSnappingActive = true

        store.endOverlayInvocation()
        XCTAssertFalse(store.isOverlayVisible)
        XCTAssertEqual(store.editingCardId, card.id)
        XCTAssertTrue(store.isThemePickerOpen)
        XCTAssertNil(store.activeDescriptionCardId)
        XCTAssertFalse(store.isShiftSnappingActive)

        store.beginOverlayInvocation(usableSize: CGSize(width: 1440, height: 900))
        XCTAssertTrue(store.isOverlayVisible)
        XCTAssertEqual(store.editingCardId, card.id)
        XCTAssertTrue(store.isThemePickerOpen)
    }
}
