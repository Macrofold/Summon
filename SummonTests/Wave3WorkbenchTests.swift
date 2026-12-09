import XCTest
import AppKit
@testable import Summon

final class Wave3WorkbenchTests: XCTestCase {

    // MARK: - EXP-W3-SCRATCH-BOOT (50 Scratchpad cards cold hydration & search benchmark)

    @MainActor
    func testExpW3ScratchBoot50CardsPerformanceAndRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-exp-w3-scratch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let persistence = CanvasStorePersistence(baseDirectory: dir)
        let store = CanvasStore(persistence: persistence)

        for i in 0..<50 {
            let md = "# Scratchpad \(i)\n\n- **Bold** item with `code_\(i)` and [link](https://example.com/\(i))\n- Checklist follow-up \(i)\n"
            let c = store.createCard(ofType: .scratchpad, openInEditor: false)
            store.updateCardTitle(cardId: c.id, rawInput: "Notes \(i)")
            store.updateCardTypePayload(
                cardId: c.id,
                typePayload: .scratchpad(ScratchpadPayload(markdown: md, isLocked: i % 5 == 0))
            )
            store.commitCardFrame(cardId: c.id, frame: CGRect(x: Double((i % 5) * 260), y: Double((i / 5) * 180), width: 240, height: 160))
        }
        XCTAssertTrue(store.flushPendingSave())

        let start = ContinuousClock.now
        let reloaded = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        let searchHits = SearchEngine.search(
            query: "code_42",
            in: reloaded.activeProfileId,
            cards: reloaded.activeProfileCardsSorted
        )
        let elapsed = start.duration(to: ContinuousClock.now)
        let elapsedMs = Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15

        print(String(format: "[EXP-W3-SCRATCH-BOOT macOS] 50 Scratchpad cards reload + search = %.2f ms", elapsedMs))
        XCTAssertEqual(reloaded.cardsById.values.filter { $0.cardType == .scratchpad }.count, 50)
        XCTAssertEqual(searchHits.first?.card.title, "Notes 42")
        XCTAssertTrue(reloaded.cardsById.values.first(where: { $0.title == "Notes 0" })?.typePayload.scratchpadPayload?.isLocked == true)
        XCTAssertLessThan(elapsedMs, 200.0, "50 Scratchpad cards must hydrate & index well under 200 ms")
    }

    // MARK: - EXP-W3-ZONE-DRAG (Highest-zIndex ownership, 0 mid-drag writes, dual-shape minimize & group drag)

    @MainActor
    func testExpW3ZoneDragContainmentAndZeroMidDragWrites() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-exp-w3-zone-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        let profileId = store.activeProfileId

        let cardA = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: cardA.id, rawInput: "Inside Lower")
        store.setDedicatedVisibility(cardId: cardA.id, isVisible: true)
        store.commitCardFrame(cardId: cardA.id, frame: CGRect(x: 60, y: 60, width: 100, height: 60))

        let cardOverlap = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: cardOverlap.id, rawInput: "Inside Both")
        store.setDedicatedVisibility(cardId: cardOverlap.id, isVisible: true)
        store.commitCardFrame(cardId: cardOverlap.id, frame: CGRect(x: 200, y: 80, width: 100, height: 60))

        let cardOutside = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: cardOutside.id, rawInput: "Outside")
        store.setDedicatedVisibility(cardId: cardOutside.id, isVisible: true)
        store.commitCardFrame(cardId: cardOutside.id, frame: CGRect(x: 900, y: 600, width: 100, height: 60))

        let zoneLower = SpatialZone(
            profileId: profileId,
            title: "Lower Zone",
            expandedFrame: StoredRect(x: 20, y: 20, width: 340, height: 240),
            collapsedFrame: StoredRect(x: 20, y: 20, width: 210, height: 52),
            zIndex: 1
        )
        let zoneUpper = SpatialZone(
            profileId: profileId,
            title: "Upper Zone",
            expandedFrame: StoredRect(x: 160, y: 40, width: 280, height: 220),
            collapsedFrame: StoredRect(x: 160, y: 40, width: 210, height: 52),
            zIndex: 5
        )
        store.upsertZone(zoneLower)
        store.upsertZone(zoneUpper)

        // Highest zIndex owns overlapping card (`OQ-FLOW-04`)
        let lowerMembers = SpatialZoneContainment.memberCardIds(
            for: zoneLower,
            allZones: store.activeZonesOrdered,
            cards: store.activeProfileCardsSorted
        )
        let upperMembers = SpatialZoneContainment.memberCardIds(
            for: zoneUpper,
            allZones: store.activeZonesOrdered,
            cards: store.activeProfileCardsSorted
        )
        XCTAssertEqual(lowerMembers, [cardA.id])
        XCTAssertEqual(upperMembers, [cardOverlap.id])

        // Simulate 120 Hz GPU drag frames — must NOT trigger persistence dirtiness until commitZoneDrag!
        XCTAssertTrue(store.flushPendingSave())
        let dragStart = ContinuousClock.now
        for step in 1...120 {
            store.activeZoneDrag = ActiveZoneDragState(
                zoneId: zoneLower.id,
                memberCardIds: Set(lowerMembers),
                delta: CGSize(width: Double(step), height: Double(step) * 0.5)
            )
            XCTAssertFalse(store.hasUnsavedChanges, "GPU drag frames must not write or dirty persistence mid-drag")
        }
        store.commitZoneDrag(zoneId: zoneLower.id, delta: CGSize(width: 120, height: 60), memberCardIds: lowerMembers)
        let dragElapsed = dragStart.duration(to: ContinuousClock.now)
        let dragMs = Double(dragElapsed.components.seconds) * 1000.0 + Double(dragElapsed.components.attoseconds) / 1e15

        print(String(format: "[EXP-W3-ZONE-DRAG macOS] 120-frame GPU drag + 1 commit = %.3f ms", dragMs))
        XCTAssertNil(store.activeZoneDrag)
        XCTAssertTrue(store.hasUnsavedChanges)
        XCTAssertEqual(store.card(by: cardA.id)?.frame.x, 180)
        XCTAssertEqual(store.card(by: cardA.id)?.frame.y, 120)
        // Overlapping card belongs to upper zone, so it must NOT have moved with lower zone!
        XCTAssertEqual(store.card(by: cardOverlap.id)?.frame.x, 200)

        // Dual-shape minimize hides member cards from activeDedicatedCardsOrdered and preserves them on restore
        // Note: cardA was dragged from (60,60) -> (180,120), landing inside upper zone too — proving live re-parenting!
        store.toggleZoneMinimized(zoneId: zoneUpper.id)
        let collapsedUpper = store.zonesById[zoneUpper.id]!
        XCTAssertTrue(collapsedUpper.isMinimized)
        XCTAssertEqual(Set(collapsedUpper.minimizedCardIds), Set([cardOverlap.id, cardA.id]))
        XCTAssertFalse(store.activeDedicatedCardsOrdered.contains(where: { $0.id == cardOverlap.id }))

        // Dragging a minimized tile translates its collapsedFrame AND its hidden member cards!
        store.commitZoneDrag(zoneId: zoneUpper.id, delta: CGSize(width: 50, height: 30), memberCardIds: [])
        XCTAssertEqual(store.card(by: cardOverlap.id)?.frame.x, 250)
        XCTAssertEqual(store.card(by: cardOverlap.id)?.frame.y, 110)

        // Restore reveals member card at translated position
        store.toggleZoneMinimized(zoneId: zoneUpper.id)
        XCTAssertTrue(store.activeDedicatedCardsOrdered.contains(where: { $0.id == cardOverlap.id }))
    }

    // MARK: - EXP-W3-FILE-DRAG (Safe Outward File Board Drag State Machine)

    func testExpW3FileDragDefersOrderOutUntilSessionEnds() {
        var sm = OutwardFileDragStateMachine()
        let cardBounds = CGRect(x: 100, y: 100, width: 260, height: 200)
        sm.beginDrag(cardScreenBounds: cardBounds)
        XCTAssertEqual(sm.phase, .draggingInsideCard)

        // Moving inside card or within 24 pt hysteresis margin keeps overlay visible
        XCTAssertEqual(sm.pointerMoved(screenPoint: CGPoint(x: 200, y: 200)), .none)
        XCTAssertEqual(sm.pointerMoved(screenPoint: CGPoint(x: 380, y: 200)), .none) // +20 pt past right edge
        XCTAssertEqual(sm.phase, .draggingInsideCard)

        // Crossing > 24 pt past card bounds fades overlay to alpha=0 + click-through WITHOUT orderOut!
        XCTAssertEqual(sm.pointerMoved(screenPoint: CGPoint(x: 420, y: 200)), .fadeOverlayClickThroughKeepOrderedIn)
        XCTAssertEqual(sm.phase, .draggingFadedOverlay)

        // Further moves don't re-trigger
        XCTAssertEqual(sm.pointerMoved(screenPoint: CGPoint(x: 600, y: 400)), .none)

        // Ending the OS drag session finally triggers hideOverlay!
        XCTAssertEqual(sm.dragSessionEnded(), .completeDragAndHideOverlay)
        XCTAssertEqual(sm.phase, .idle)

        // Cancelling drag while still inside card does NOT hide overlay
        sm.beginDrag(cardScreenBounds: cardBounds)
        XCTAssertEqual(sm.dragSessionEnded(), .none)
        print("[EXP-W3-FILE-DRAG macOS] Verified outward drag keeps panel ordered-in until drop finishes")
    }

    // MARK: - Launcher Scheme Safety & Macro Preflight (Cycles, 25-Step Cap, Unified Placeholders)

    func testLauncherBlocksUnsafeSchemesAndAllowsSafeDeepLinks() {
        XCTAssertTrue(isBlocked(LauncherExecutor.validateURLTarget("javascript:alert(1)")))
        XCTAssertTrue(isBlocked(LauncherExecutor.validateURLTarget("VBSCRIPT:msgbox(1)")))
        XCTAssertTrue(isBlocked(LauncherExecutor.validateURLTarget("data:text/html,<h1>x</h1>")))
        XCTAssertTrue(isBlocked(LauncherExecutor.validateURLTarget("file:///etc/passwd")))

        if case .success(let url) = LauncherExecutor.validateURLTarget("https://github.com/macrofold/summon") {
            XCTAssertEqual(url.scheme, "https")
        } else {
            XCTFail("https URL should be allowed")
        }
        if case .success(let url) = LauncherExecutor.validateURLTarget("vscode://file/Users/dev/repo") {
            XCTAssertEqual(url.scheme, "vscode")
        } else {
            XCTFail("vscode deep link should be allowed")
        }
    }

    private func isBlocked(_ result: Result<URL, LauncherExecutionError>) -> Bool {
        if case .failure(.blockedScheme) = result { return true }
        return false
    }

    @MainActor
    func testMacroPreflightDetectsCyclesAndEnforces25StepCap() {
        let profileId = UUID()
        let macroAId = UUID()
        let macroBId = UUID()
        let snippetId = UUID()

        let snippet = Card(
            id: snippetId,
            profileId: profileId,
            cardType: .snippet,
            title: "Greeting",
            segments: [.text("Hello {{name}} on {{day}}")]
        )
        let macroA = Card(
            id: macroAId,
            profileId: profileId,
            cardType: .macro,
            title: "Macro A",
            typePayload: .macro(MacroPayload(steps: [
                MacroStep(kind: .card, targetCardId: snippetId),
                MacroStep(kind: .card, targetCardId: macroBId)
            ]))
        )
        let macroB = Card(
            id: macroBId,
            profileId: profileId,
            cardType: .macro,
            title: "Macro B",
            typePayload: .macro(MacroPayload(steps: [
                MacroStep(kind: .card, targetCardId: macroAId)
            ]))
        )

        let cyclicSnap = [snippetId: snippet, macroAId: macroA, macroBId: macroB]
        let cycleResult = MacroExecutionEngine.flattenSteps(rootCardId: macroAId, snapshot: cyclicSnap)
        if case .failure(.cycleDetected(let chain)) = cycleResult {
            XCTAssertEqual(chain, ["Macro A", "Macro B", "Macro A"])
        } else {
            XCTFail("Expected cycleDetected, got \(cycleResult)")
        }

        // 26-step macro hits safety cap
        let tooManySteps = (0..<26).map { _ in MacroStep(kind: .delay, delaySeconds: 0.5) }
        let bigMacro = Card(
            profileId: profileId,
            cardType: .macro,
            title: "Huge",
            typePayload: .macro(MacroPayload(steps: tooManySteps))
        )
        let capResult = MacroExecutionEngine.flattenSteps(rootCardId: bigMacro.id, snapshot: [bigMacro.id: bigMacro])
        if case .failure(.stepLimitExceeded(let maxSteps)) = capResult {
            XCTAssertEqual(maxSteps, 25)
        } else {
            XCTFail("Expected stepLimitExceeded(25), got \(capResult)")
        }

        // Valid nested macro flattens & aggregates placeholders up front
        let subMacro = Card(
            profileId: profileId,
            cardType: .macro,
            title: "Sub",
            typePayload: .macro(MacroPayload(steps: [
                MacroStep(kind: .card, targetCardId: snippetId),
                MacroStep(kind: .delay, delaySeconds: 0.5)
            ]))
        )
        let rootMacro = Card(
            profileId: profileId,
            cardType: .macro,
            title: "Root",
            typePayload: .macro(MacroPayload(steps: [
                MacroStep(kind: .card, targetCardId: subMacro.id)
            ]))
        )
        let validSnap = [snippetId: snippet, subMacro.id: subMacro, rootMacro.id: rootMacro]
        guard case .success(let flat) = MacroExecutionEngine.flattenSteps(rootCardId: rootMacro.id, snapshot: validSnap) else {
            return XCTFail("Expected valid flattened steps")
        }
        XCTAssertEqual(flat.count, 2)
        let combined = MacroExecutionEngine.combinedPlaceholderTemplate(
            steps: flat,
            snapshot: validSnap,
            ownerProfileId: profileId,
            runtimeOutputs: RuntimeOutputSnapshot()
        )
        let doc = PlaceholderEngine.parse(combined)
        XCTAssertEqual(doc.fields.map(\.canonicalKey), ["name", "day"])
    }

    // MARK: - Checklist Item-Level LWW Sync Merge & Managed Vault GC Safety

    func testChecklistConcurrentItemToggleMergesCleanlyWithoutConflictBackup() {
        let profileId = UUID()
        let item1 = ChecklistItem(id: UUID(), text: "Run tests", isChecked: false, updatedAtMs: 1000)
        let item2 = ChecklistItem(id: UUID(), text: "Cut release", isChecked: false, updatedAtMs: 1000)

        var serverCard = Card(
            profileId: profileId,
            cardType: .checklist,
            title: "Release Checklist",
            typePayload: .checklist(ChecklistPayload(items: [
                ChecklistItem(id: item1.id, text: "Run tests", isChecked: true, updatedAtMs: 2000),
                item2
            ]))
        )
        serverCard.updatedAt = SummonSQLiteStore.date(fromMs: 2000)

        var incomingCard = serverCard
        incomingCard.typePayload = CardPayload.checklist(ChecklistPayload(items: [
            item1,
            ChecklistItem(id: item2.id, text: "Cut release", isChecked: true, updatedAtMs: 2500)
        ]))

        let outcome = SyncConflictResolver.mergeCard(
            server: CardMergeInput(card: serverCard, serverRev: 3, fieldTimestampsMs: [CardFieldGroup.typePayload.rawValue: 2000]),
            incoming: IncomingCardMutation(
                baseRev: 2,
                clientTimestampMs: 2500,
                actorDeviceId: "dev-win",
                actorDeviceName: "Windows PC",
                changedFields: [.typePayload],
                incomingCard: incomingCard
            )
        )

        XCTAssertEqual(outcome.status, SyncMergeStatus.merged)
        XCTAssertNil(outcome.conflictBackup)
        let mergedItems = outcome.winningCard.typePayload.checklistPayload?.items ?? []
        XCTAssertEqual(mergedItems.count, 2)
        XCTAssertTrue(mergedItems.first(where: { $0.id == item1.id })?.isChecked == true)
        XCTAssertTrue(mergedItems.first(where: { $0.id == item2.id })?.isChecked == true)
    }

    func testFileBoardVaultAssetsIncludedInReferencedAssetIdsForGCSafety() {
        let hash = String(repeating: "a", count: 64)
        let card = Card(
            profileId: UUID(),
            cardType: .fileBoard,
            title: "Brand Kit",
            typePayload: .fileBoard(FileBoardPayload(items: [
                FileBoardItem(name: "logo.svg", mode: .managed, assetSha256: hash, fileExt: "svg", byteSize: 4096)
            ]))
        )
        let refs = CardBehaviorRegistry.referencedAssetIds(in: card)
        XCTAssertTrue(refs.contains(hash), "Managed Vault asset hashes MUST be reported to orphan GC so vault files are never pruned!")
    }

    // MARK: - EXP10 Bundled Starter Boards Validation & Safe Import

    @MainActor
    func testAll8BundledStarterBoardsValidateAndInstallSafely() throws {
        XCTAssertEqual(StarterBoardCatalog.allBoards.count, 8)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-starter-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))

        for board in StarterBoardCatalog.allBoards {
            let payload = try StarterBoardCatalog.loadValidatedPayload(for: board)
            XCTAssertEqual(payload.envelope.profiles.count, 1, "\(board.id) must contain 1 profile")
            XCTAssertGreaterThanOrEqual(payload.envelope.cards.count, 8, "\(board.id) must contain 8-11 cards")
            XCTAssertLessThanOrEqual(payload.envelope.cards.count, 11, "\(board.id) must contain 8-11 cards")
            XCTAssertEqual(payload.envelope.zones.count, 2, "\(board.id) should showcase Spatial Zones")
            XCTAssertTrue(payload.envelope.sanitized)
            XCTAssertEqual(ThemeCatalog.theme(id: board.themeId).id, board.themeId, "\(board.id) paired theme must exist")
        }

        let originalProfileId = try XCTUnwrap(store.activeProfileId)
        XCTAssertEqual(store.themeSettings(forProfileId: originalProfileId).themeId, ThemeCatalog.defaultThemeId)

        let installResult = StarterBoardCatalog.installStarterBoard(
            StarterBoardCatalog.allBoards[0],
            into: store,
            applyBoardTheme: true
        )
        switch installResult {
        case .success(let res):
            XCTAssertEqual(res.importedCardCount, 9)
            XCTAssertTrue(store.hasCompletedOnboarding)
            XCTAssertEqual(store.activeThemeSettings.themeId, "gridline")
            XCTAssertEqual(
                store.themeSettings(forProfileId: originalProfileId).themeId,
                ThemeCatalog.defaultThemeId,
                "Applying a Starter Board's paired theme must only affect the installed profile"
            )
            // Every Starter Board card created with theme_default follows subsequent theme changes in both Light & Dark mode
            let installedDefaultCards = store.activeProfileCardsSorted.filter { $0.colorPresetId == ColorPalette.themeDefault.id }
            XCTAssertFalse(installedDefaultCards.isEmpty)
            store.updateTheme(id: ThemeCatalog.goldenHour.id)
            let goldenDark = store.activeTheme.resolve(for: .dark)
            for card in installedDefaultCards {
                XCTAssertEqual(card.resolvedColors(for: goldenDark).backgroundHex, goldenDark.defaultCardBackgroundHex)
            }
        case .failure(let err):
            XCTFail("Installing Starter Board failed: \(err)")
        }
    }

    // MARK: - EXP11 Orthogonal $29 Pro Lifetime vs $3.99/mo Cloud Sync Entitlement Split

    @MainActor
    func testExp11PermanentProUnlockAllowsUnlimitedLocalWorkspacesWithoutCloudSync() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-exp11-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir), enforcePlanLimits: true)
        // Free user is capped at 1 workspace when enforcePlanLimits == true
        XCTAssertFalse(store.hasLocalProEntitlement)
        XCTAssertFalse(trySuccess(store.createProfile(named: "Blocked 2nd")))

        // $29 one-time Pro unlock (NO Cloud Sync subscription!) unlocks unlimited local workspaces while keeping Cloud Sync off
        store.syncMetadata.entitlement = EntitlementState(
            tier: .pro,
            proUnlockedPermanently: true,
            source: .stripe,
            status: .lapsed
        )
        XCTAssertTrue(store.hasLocalProEntitlement)
        XCTAssertFalse(store.syncMetadata.entitlement.hasCloudSync)
        XCTAssertFalse(store.canRunCloudSync)
        XCTAssertTrue(trySuccess(store.createProfile(named: "Unlocked 2nd")))
    }

    // MARK: - Review Regression Guards

    func testStarterBoardsUseCanonicalProvidersAndValidPlaceholderSyntax() throws {
        for board in StarterBoardCatalog.allBoards {
            let payload = try StarterBoardCatalog.loadValidatedPayload(for: board)
            for card in payload.envelope.cards {
                XCTAssertGreaterThanOrEqual(card.frame.height, 108, "\(board.id) card \(card.title) must meet comfortable min height")
                if let ai = card.typePayload.aiTaskPayload {
                    XCTAssertTrue(ai.providerId.contains(":"), "\(board.id) AI Task \(card.title) must use canonical providerId, got \(ai.providerId)")
                    XCTAssertFalse(ai.branchPattern.contains("{{"), "\(board.id) branchPattern must use {slug} syntax, not {{slug}}")
                }
                if let chat = card.typePayload.aiChatPayload {
                    XCTAssertTrue(chat.providerId.contains(":"), "\(board.id) AI Chat \(card.title) must use canonical providerId, got \(chat.providerId)")
                }
                if let launcher = card.typePayload.launcherPayload {
                    XCTAssertFalse(launcher.target.contains("clipboard|urlencode"), "\(board.id) launcher target must use {{urlencode: clipboard}}")
                }
                for seg in card.segments {
                    if case .text(let s) = seg {
                        let parsed = PlaceholderEngine.parse(s)
                        for field in parsed.fields {
                            XCTAssertFalse(
                                field.displayLabel.contains("|"),
                                "\(board.id) card \(card.title) placeholder '\(field.rawSyntax)' must use = for defaults, not |"
                            )
                        }
                    }
                }
            }
        }
    }

    func testPlaceholderTransformDoesNotBleedAndDateOffsetIsClamped() {
        let doc = PlaceholderEngine.parse("echo {{Branch}} && git checkout {{shellquote: Branch}}")
        let rendered = PlaceholderEngine.render(document: doc, values: ["branch": "feat/a b"], context: PlaceholderContext())
        XCTAssertEqual(rendered, "echo feat/a b && git checkout 'feat/a b'")

        let extreme = PlaceholderEngine.parse("Due {{date: +999999999 business days}}")
        let out = PlaceholderEngine.render(document: extreme, values: [:], context: PlaceholderContext())
        XCTAssertTrue(out.hasPrefix("Due 2"), "Expected clamped ISO date, got: \(out)")
    }

    func testUntrustedRuntimeOutputsAndDisablePlaceholdersEscapeTokens() throws {
        let profileId = UUID()
        let term = Card(profileId: profileId, cardType: .terminal, title: "Logs", terminalCommand: "echo hi")
        let disabledSnippet = Card(
            profileId: profileId,
            cardType: .snippet,
            title: "Raw Template",
            segments: [.text("Literal {{clipboard}} and {{Name}}")],
            typePayload: .baseOptions(BaseCardOptionsPayload(disablePlaceholders: true))
        )
        let checklist = Card(
            profileId: profileId,
            cardType: .checklist,
            title: "Tasks",
            typePayload: .checklist(ChecklistPayload(
                items: [
                    ChecklistItem(text: "   ", isChecked: true),
                    ChecklistItem(text: "Ship release", isChecked: true)
                ],
                outputSeparator: .markdownBullets
            ))
        )
        let root = Card(
            profileId: profileId,
            cardType: .snippet,
            title: "Prompt",
            segments: [
                .text("Logs: "),
                .reference(CardReference(targetCardId: term.id)),
                .text("\nRaw: "),
                .reference(CardReference(targetCardId: disabledSnippet.id)),
                .text("\nChecklist:\n"),
                .reference(CardReference(targetCardId: checklist.id)),
                .text("\nUser: {{Author}}")
            ]
        )

        let snap = [term.id: term, disabledSnippet.id: disabledSnippet, checklist.id: checklist, root.id: root]
        let runtime = RuntimeOutputSnapshot(
            terminalLinesByCardId: [term.id: ["Injected {{clipboard}} token"]],
            isDirectEdition: true
        )
        let resolved = try ReferenceResolver.resolveCard(
            cardId: root.id,
            ownerProfileId: profileId,
            snapshot: snap,
            runtimeOutputs: runtime,
            escapeUntrustedPlaceholders: true
        ).get()

        let doc = PlaceholderEngine.parse(resolved)
        XCTAssertEqual(doc.fields.map(\.canonicalKey), ["author"], "Untrusted @Terminal and disablePlaceholders children must not inject interactive fields")
        let hasSystemToken = doc.pieces.contains { if case .system = $0 { return true }; return false }
        XCTAssertFalse(hasSystemToken, "Untrusted children must not trigger {{clipboard}} exfiltration")
        let rendered = PlaceholderEngine.render(
            document: doc,
            values: ["author": "Mike"],
            context: PlaceholderContext(clipboardText: "TOP_SECRET")
        )
        XCTAssertTrue(rendered.contains("Injected {{clipboard}} token"))
        XCTAssertTrue(rendered.contains("Literal {{clipboard}} and {{Name}}"))
        XCTAssertFalse(rendered.contains("TOP_SECRET"))
        XCTAssertFalse(rendered.contains("- \n"), "Empty checklist items must not emit dangling bullet markers")
        XCTAssertTrue(rendered.contains("- Ship release"))
    }

    func testCardPayloadOptionsDoNotOverwriteTypedPayloadsAndSanitizeStripsSetupCommand() {
        var aiCard = Card(
            profileId: UUID(),
            cardType: .aiTask,
            title: "Bug Fix",
            typePayload: .aiTask(AITaskPayload(
                providerId: "agent:claude-code",
                modelId: "sonnet",
                promptSegments: [.text("Fix bug")],
                setupCommand: "cp ~/.secret .env"
            ))
        )
        aiCard.typePayload = aiCard.typePayload.updatingDisablePlaceholders(true, for: .aiTask)
        aiCard.typePayload = aiCard.typePayload.updatingRememberLastUsedInputs(true, for: .aiTask)
        aiCard.typePayload = aiCard.typePayload.updatingTokenBudgetWarning(12_000, for: .aiTask)

        XCTAssertNotNil(aiCard.typePayload.aiTaskPayload, "Toggling options must preserve AITaskPayload")
        XCTAssertTrue(aiCard.typePayload.disablePlaceholders)
        XCTAssertTrue(aiCard.typePayload.rememberLastUsedInputs)
        XCTAssertEqual(aiCard.typePayload.tokenBudgetWarning, 12_000)

        let sanitized = CardBehaviorRegistry.sanitizeForSharing(aiCard, options: ExportOptions(sanitizeForSharing: true))
        XCTAssertEqual(sanitized.typePayload.aiTaskPayload?.setupCommand, "", "Sharing export must strip setupCommand")
    }

    func testNonProseTargetsRejectedInMentionGraphAndOptionBRemapsMinimizedZoneIds() {
        let profileId = UUID()
        let snippet = Card(profileId: profileId, cardType: .snippet, title: "Prompt")
        let browser = Card(profileId: profileId, cardType: .browser, title: "Docs", browserURL: "https://example.com")
        let cardsById = [snippet.id: snippet, browser.id: browser]

        let rejection = ReferenceGraph.validateReference(
            from: snippet.id,
            to: browser.id,
            in: profileId,
            cardsById: cardsById,
            requireProseReferenceTarget: true
        )
        XCTAssertEqual(rejection, .unsupportedTargetType(targetTitle: "Docs", cardType: .browser))

        let profile = Profile(id: profileId, name: "Work", creationOrder: 0)
        let zone = SpatialZone(profileId: profileId, title: "Focus", minimizedCardIds: [snippet.id, browser.id])
        let dup = SyncConflictResolver.duplicateProfileAsLocalOnly(
            profile: profile,
            zones: [zone],
            cards: [snippet, browser],
            nextCreationOrder: 1,
            existingProfileNamesLower: ["work"]
        )
        XCTAssertEqual(dup.duplicatedZones.count, 1)
        let remappedIds = dup.duplicatedZones[0].minimizedCardIds
        XCTAssertEqual(remappedIds.count, 2)
        XCTAssertEqual(Set(remappedIds), Set([dup.cardIdMap[snippet.id]!, dup.cardIdMap[browser.id]!]))
    }

    func testBrowserNavigationURLHandlesLocalhostAndBlocksUnsafeSchemes() {
        XCTAssertEqual(
            BrowserSession.resolvedNavigationURL(from: "localhost:3000").absoluteString,
            "http://localhost:3000"
        )
        XCTAssertEqual(
            BrowserSession.resolvedNavigationURL(from: "127.0.0.1:8080/health").absoluteString,
            "http://127.0.0.1:8080/health"
        )
        XCTAssertEqual(
            BrowserSession.resolvedNavigationURL(from: "example.com:8443/docs").absoluteString,
            "https://example.com:8443/docs"
        )
        for unsafe in ["javascript:alert(1)", "javascript:document.cookie", "file:///etc/passwd", "data:text/html,<h1>x</h1>"] {
            let resolved = BrowserSession.resolvedNavigationURL(from: unsafe)
            XCTAssertEqual(resolved.scheme, "https", "Unsafe input \(unsafe) must fall back to https search")
            XCTAssertEqual(resolved.host, "www.google.com", "Unsafe input \(unsafe) must fall back to search, got \(resolved)")
        }
    }

    func testSpatialZoneMembershipMapMatchesMemberCardIds() {
        let profileId = UUID()
        let zLow = SpatialZone(
            profileId: profileId,
            title: "Low",
            expandedFrame: StoredRect(x: 0, y: 0, width: 300, height: 300),
            zIndex: 1
        )
        let zHigh = SpatialZone(
            profileId: profileId,
            title: "High",
            expandedFrame: StoredRect(x: 100, y: 0, width: 300, height: 300),
            zIndex: 5
        )
        let cLowOnly = Card(profileId: profileId, title: "Low Only", isDedicatedVisible: true, frame: StoredRect(x: 10, y: 10, width: 60, height: 60))
        let cOverlap = Card(profileId: profileId, title: "Overlap", isDedicatedVisible: true, frame: StoredRect(x: 150, y: 100, width: 60, height: 60))
        let cHidden = Card(profileId: profileId, title: "Hidden", isDedicatedVisible: false, frame: StoredRect(x: 150, y: 100, width: 60, height: 60))

        let zones = [zLow, zHigh]
        let cards = [cLowOnly, cOverlap, cHidden]
        let batch = SpatialZoneContainment.membershipMap(zones: zones, cards: cards)

        XCTAssertEqual(batch[zLow.id], SpatialZoneContainment.memberCardIds(for: zLow, allZones: zones, cards: cards))
        XCTAssertEqual(batch[zHigh.id], SpatialZoneContainment.memberCardIds(for: zHigh, allZones: zones, cards: cards))
        XCTAssertEqual(batch[zLow.id], [cLowOnly.id])
        XCTAssertEqual(batch[zHigh.id], [cOverlap.id])
    }

    @MainActor
    func testOptionalBlankTitlesAllowedForAllCardTypesAndZoneInPicker() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-blank-title-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))

        for cardType in CardType.allCases {
            let created = store.createCard(ofType: cardType, openInEditor: false)
            store.updateCardTitle(cardId: created.id, rawInput: "Temporary Title")
            XCTAssertEqual(store.card(by: created.id)?.title, "Temporary Title")
            store.updateCardTitle(cardId: created.id, rawInput: "   ")
            XCTAssertEqual(store.card(by: created.id)?.title, "", "\(cardType.rawValue) should allow clearing title to blank")
            XCTAssertFalse(store.card(by: created.id)?.displayShortTitle.isEmpty ?? true)
            XCTAssertNil(store.draftsByCardId[created.id])
        }

        let pickerSections = CardTypePickerCatalog.optionSections(matching: "")
        let allOptions = pickerSections.flatMap(\.options)
        XCTAssertTrue(allOptions.contains(.spatialZone), "New Card picker should expose 1-click Spatial Zone creation")
    }

    func testOfflineSubscriptionExpirationRevokesCloudSyncWhileHonoringPermanentPro() {
        let expired = EntitlementState(
            proUnlockedPermanently: false,
            source: .stripe,
            status: .active,
            currentPeriodEnd: Date(timeIntervalSinceNow: -3600)
        )
        XCTAssertEqual(expired.tier, .free)
        XCTAssertFalse(expired.hasCloudSync)
        XCTAssertFalse(expired.hasLocalPro)

        // Expired Cloud Sync still honors permanent $29 Pro unlock for local Pro while disabling Cloud Sync
        let expiredWithPermanent = EntitlementState(
            proUnlockedPermanently: true,
            source: .stripe,
            status: .active,
            currentPeriodEnd: Date(timeIntervalSinceNow: -3600)
        )
        XCTAssertEqual(expiredWithPermanent.tier, .pro)
        XCTAssertFalse(expiredWithPermanent.hasCloudSync)
        XCTAssertTrue(expiredWithPermanent.hasLocalPro)
    }

    @MainActor
    func testOfflineScratchpadTipTapBundlePresentAndSafeJSONEncoding() async throws {
        let bundleURL = try XCTUnwrap(
            Bundle.main.url(forResource: "scratchpad-editor", withExtension: "html"),
            "Offline Notion-like Scratchpad TipTap bundle must be embedded in the app bundle"
        )
        let html = try String(contentsOf: bundleURL, encoding: .utf8)
        XCTAssertTrue(html.contains("default-src 'none'"), "Offline Scratchpad bundle must enforce strict offline CSP")
        XCTAssertTrue(html.contains("summonScratchpad"), "Offline Scratchpad bundle must expose JS bridge")
        XCTAssertTrue(html.contains("flushNow"), "Offline Scratchpad bundle must expose flushNow for lossless toggle/copy")
        XCTAssertTrue(html.contains("--sp-accent-text"), "Offline Scratchpad bundle must honor WCAG accent text color")

        let encoded = try XCTUnwrap(ScratchpadWebEditorController.jsonLiteral("line1\u{2028}line2\u{2029}\"quote\""))
        XCTAssertFalse(encoded.contains("\u{2028}"))
        XCTAssertFalse(encoded.contains("\u{2029}"))
        XCTAssertTrue(encoded.contains("\\u2028"))
        XCTAssertTrue(encoded.contains("\\u2029"))

        // Flushing an unmounted/unready controller must safely return fallback Markdown without wiping data
        let controller = ScratchpadWebEditorController()
        let exp = expectation(description: "unready flush falls back")
        controller.flushAndGetMarkdown(fallback: "# Existing Note") { md in
            XCTAssertEqual(md, "# Existing Note")
            exp.fulfill()
        }
        await fulfillment(of: [exp], timeout: 1.0)
    }

    @MainActor
    func testLightModeBackdropScrimsAreDarkEnoughForVisibleTint() {
        for theme in ThemeCatalog.allThemes {
            let scrimLuminance = ColorPalette.relativeLuminance(ofHex: theme.light.backdropScrimHex)
            XCTAssertLessThan(
                scrimLuminance,
                0.20,
                "Theme '\(theme.id)' Light Mode backdropScrimHex (\(theme.light.backdropScrimHex)) must be dark enough to visibly tint bright desktop windows"
            )
        }
    }

    @MainActor
    func testAISessionSanitizesHistoryClearsSessionOnProviderSwitchAndRespectsReset() {
        let dirtyHistory = [
            DirectChatTurn(role: "user", content: "First question"),
            DirectChatTurn(role: "assistant", content: "   "),
            DirectChatTurn(role: "user", content: "Follow up after error"),
            DirectChatTurn(role: "assistant", content: "Working answer"),
            DirectChatTurn(role: "assistant", content: "")
        ]
        let cleaned = AITaskSessionManager.sanitizeDirectHistory(dirtyHistory)
        XCTAssertEqual(cleaned.count, 2)
        XCTAssertEqual(cleaned[0].role, "user")
        XCTAssertTrue(cleaned[0].content.contains("First question"))
        XCTAssertTrue(cleaned[0].content.contains("Follow up after error"))
        XCTAssertEqual(cleaned[1].role, "assistant")
        XCTAssertEqual(cleaned[1].content, "Working answer")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-ai-session-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        let chat = store.createCard(ofType: .aiChat, openInEditor: false)
        var chatPayload = chat.typePayload.aiChatPayload ?? AIChatPayload()
        chatPayload.providerId = "agent:claude-code"
        chatPayload.initialPrompt = "Kickoff prompt"
        store.updateCardTypePayload(cardId: chat.id, typePayload: .aiChat(chatPayload))

        // Resetting a chat session marks it user-reset so reopening does not unexpectedly re-fire `initialPrompt`
        store.aiTaskManager.resetSession(for: chat.id)
        store.aiTaskManager.openChatSession(for: store.card(by: chat.id)!)
        XCTAssertTrue(store.aiTaskManager.state(for: chat.id).messages.isEmpty)
        XCTAssertEqual(store.aiTaskManager.state(for: chat.id).status, .idle)

        // Switching provider via `updateCardAIOptions` clears any cached CLI sessionId
        store.aiTaskManager.applyStreamEvent(
            .sessionStarted(sessionId: "claude-session-123"),
            for: chat.id,
            cardTitle: "Chat",
            payload: chatPayload.asUnifiedTaskPayload()
        )
        XCTAssertEqual(store.aiTaskManager.state(for: chat.id).sessionId, "claude-session-123")
        store.updateCardAIOptions(cardId: chat.id, providerId: "agent:codex", modelId: "default")
        XCTAssertNil(store.aiTaskManager.state(for: chat.id).sessionId)
    }

    @MainActor
    func testEscapeRespectsFloatingWindowZOrderAndOpenEditorSwitchesProfileWhenAllowed() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-zorder-escape-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        store.syncMetadata.entitlement = EntitlementState(tier: .pro, proUnlockedPermanently: true, source: .stripe, status: .active)

        let browser = store.createCard(ofType: .browser, openInEditor: false)
        let aiCard = store.createCard(ofType: .aiChat, openInEditor: false)

        // Open AI chat first, then expand & focus Browser on top
        store.aiTaskManager.openChatSession(for: aiCard)
        _ = store.focusSurface(.aiTaskWindow(aiCard.id))
        store.expandBrowser(card: browser)
        _ = store.focusSurface(.expandedBrowser(browser.id))

        // First Escape MUST close the topmost Browser (per floatingWindowZOrder), leaving AI Chat open!
        XCTAssertTrue(store.handleEscapeKey())
        XCTAssertFalse(store.activeExpandedBrowserCardsOrdered.contains(where: { $0.id == browser.id }))
        XCTAssertEqual(store.aiTaskManager.openResultWindowCardId, aiCard.id)

        // Second Escape closes the AI Chat window underneath
        XCTAssertTrue(store.handleEscapeKey())
        XCTAssertNil(store.aiTaskManager.openResultWindowCardId)

        // Editing a pinned card from an inactive profile switches profiles when `allowProfileSwitch: true`
        let profileB = try! store.createProfile(named: "Second Workspace").get()
        store.switchProfile(to: profileB.id)
        XCTAssertEqual(store.activeProfileId, profileB.id)

        store.openEditor(for: browser.id, pushCurrentToBackStack: false, allowProfileSwitch: false)
        XCTAssertNil(store.editingCardId)

        store.openEditor(for: browser.id, pushCurrentToBackStack: false, allowProfileSwitch: true)
        XCTAssertEqual(store.activeProfileId, browser.profileId)
        XCTAssertEqual(store.editingCardId, browser.id)
    }

    private func trySuccess<T, E>(_ result: Result<T, E>) -> Bool {
        if case .success = result { return true }
        return false
    }
}
