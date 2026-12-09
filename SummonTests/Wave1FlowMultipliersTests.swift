import XCTest
@testable import Summon

final class Wave1FlowMultipliersTests: XCTestCase {

    // MARK: - EXP-W1-PEEK-FOCUS: Zero-Focus-Theft Hold-to-Peek State Machine

    func testExpW1PeekFocusStateMachineZeroFocusTheftAndTapPromotion() {
        var sm = OverlayPeekStateMachine()

        // 1. 650 ms hold: pressing hotkey shows NON-KEY (0 makeKey calls!), holding >= 550 ms enters .peeking,
        //    releasing hides without calling restorePreviousApp (underlying app NEVER lost focus!)
        XCTAssertEqual(sm.handleMainHotKeyPressed(holdToPeekEnabled: true), .showNonKey(peekingImmediately: false))
        XCTAssertEqual(sm.state, .pendingTapOrPeek)
        XCTAssertEqual(sm.handleHoldThresholdElapsed(), .enterPeekingHUD)
        XCTAssertEqual(sm.state, .peeking)
        XCTAssertEqual(sm.handleMainHotKeyReleased(), .hideOverlay(restorePreviousApp: false, fastPeekFade: true))
        XCTAssertEqual(sm.state, .hidden)

        // 2. 180 ms quick tap: pressing shows NON-KEY, releasing BEFORE 550 ms promotes immediately to .interactive (makeKey!)
        XCTAssertEqual(sm.handleMainHotKeyPressed(holdToPeekEnabled: true), .showNonKey(peekingImmediately: false))
        XCTAssertEqual(sm.handleMainHotKeyReleased(), .promoteToInteractiveKey)
        XCTAssertEqual(sm.state, .interactive)
        // Late hold timer firing after tap promotion is cleanly ignored
        XCTAssertEqual(sm.handleHoldThresholdElapsed(), .ignore)
        XCTAssertEqual(sm.state, .interactive)

        // Pressing hotkey while .interactive hides & restores previous app
        XCTAssertEqual(sm.handleMainHotKeyPressed(holdToPeekEnabled: true), .hideOverlay(restorePreviousApp: true, fastPeekFade: false))
        XCTAssertEqual(sm.state, .hidden)

        // 3. Dedicated Peek shortcut: 0 ms immediate .peeking, click promotes to .interactive
        XCTAssertEqual(sm.handleDedicatedPeekPressed(), .showNonKey(peekingImmediately: true))
        XCTAssertEqual(sm.state, .peeking)
        XCTAssertEqual(sm.handleUserInteractionPromotion(), .promoteToInteractiveKey)
        XCTAssertEqual(sm.state, .interactive)
    }

    // MARK: - EXP-W1-PIN-PASS: Option-Hover Click-Through Temporary Unlock & Reduce-Transparency Floor

    func testExpW1PinPassOptionHoverUnlockAndOpacityFloor() {
        let panelFrame = CGRect(x: 100, y: 100, width: 320, height: 220)

        // Click-through OFF -> never needs temporary unlock
        XCTAssertFalse(ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
            isClickThroughEnabled: false,
            isOptionModifierDown: true,
            mouseLocation: CGPoint(x: 200, y: 200),
            panelFrame: panelFrame
        ))

        // Click-through ON, cursor inside, Option NOT held -> remains locked (clicks pass through)
        XCTAssertFalse(ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
            isClickThroughEnabled: true,
            isOptionModifierDown: false,
            mouseLocation: CGPoint(x: 200, y: 200),
            panelFrame: panelFrame
        ))

        // Click-through ON, Option held, cursor OUTSIDE frame -> remains locked
        XCTAssertFalse(ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
            isClickThroughEnabled: true,
            isOptionModifierDown: true,
            mouseLocation: CGPoint(x: 50, y: 50),
            panelFrame: panelFrame
        ))

        // Click-through ON, Option held, cursor INSIDE frame -> temporarily unlocks!
        XCTAssertTrue(ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
            isClickThroughEnabled: true,
            isOptionModifierDown: true,
            mouseLocation: CGPoint(x: 250, y: 210),
            panelFrame: panelFrame
        ))

        // Opacity clamping & Reduce Transparency >= 85% legibility floor
        XCTAssertEqual(ClickThroughUnlockEvaluator.effectiveOpacity(requested: 0.10, reduceTransparency: false), 0.30, accuracy: 0.001)
        XCTAssertEqual(ClickThroughUnlockEvaluator.effectiveOpacity(requested: 0.50, reduceTransparency: false), 0.50, accuracy: 0.001)
        XCTAssertEqual(ClickThroughUnlockEvaluator.effectiveOpacity(requested: 0.50, reduceTransparency: true), 0.85, accuracy: 0.001)
        XCTAssertEqual(ClickThroughUnlockEvaluator.effectiveOpacity(requested: 0.95, reduceTransparency: true), 0.95, accuracy: 0.001)
    }

    // MARK: - Pre-Paint Auto-Profile Switching & 3,000-Card Quick-Jump (< 15 ms)

    @MainActor
    func testAutoProfileSwitchAndThreeThousandCardQuickJumpSpeed() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("summon-w1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: tempDir), startSyncObservers: false)
        let devProfile = try store.createProfile(named: "Coding").get()
        let cursorRule = try XCTUnwrap(CrossPlatformAppCatalog.curatedApps.first { $0.canonicalAppId == "cursor" })
        store.updateProfileAppBindings(profileId: devProfile.id, appBindings: [cursorRule])

        // Switch away to Default profile, then simulate Cursor being frontmost
        let firstProfile = store.profiles[0]
        store.switchProfile(to: firstProfile.id)
        XCTAssertEqual(store.activeProfileId, firstProfile.id)

        let switched = store.applyAutoProfileSwitchIfNeeded(bundleId: "com.todesktop.230313mzl4w4u92", appName: "Cursor")
        XCTAssertTrue(switched)
        XCTAssertEqual(store.activeProfileId, devProfile.id)
        XCTAssertEqual(store.autoSwitchedAppName, "Cursor")

        // Profile Lock prevents auto-switching
        store.switchProfile(to: firstProfile.id)
        store.isProfileLocked = true
        XCTAssertFalse(store.applyAutoProfileSwitchIfNeeded(bundleId: "com.todesktop.230313mzl4w4u92", appName: "Cursor"))
        XCTAssertEqual(store.activeProfileId, firstProfile.id)

        // 3,000-card Quick-Jump SearchEngine latency check (< 15 ms)
        var cards: [Card] = []
        cards.reserveCapacity(3000)
        for i in 0..<3000 {
            cards.append(Card(
                profileId: devProfile.id,
                cardType: .snippet,
                title: i == 2500 ? "Production Kubernetes Rollout" : "Template Card \(i)",
                cardDescription: "Desc \(i)",
                segments: [.text("Body text for item \(i)")]
            ))
        }
        let index = SearchEngine.buildIndex(for: devProfile.id, cards: cards)
        let t0 = CFAbsoluteTimeGetCurrent()
        let matches = SearchEngine.search(query: "kubernetes", in: devProfile.id, indexedEntries: index, sourceCardId: nil)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        print("[EXP-W1-QUICKJUMP macOS] 3000-card query=\(String(format: "%.3f", elapsedMs))ms matches=\(matches.count)")
        XCTAssertEqual(matches.count, 1)
        XCTAssertLessThan(elapsedMs, 15.0)
    }

    // MARK: - Surface Focus Tracking, Profile Switcher Anchors & Focused-Only ⌘W Window Close

    @MainActor
    func testSurfaceFocusTrackingAndFocusedOnlyCmdWClose() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("summon-focus-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: tempDir), startSyncObservers: false)
        let snippetCard = store.createCard(ofType: .snippet, openInEditor: false)
        let browserCardA = store.createCard(ofType: .browser, openInEditor: false)
        let browserCardB = store.createCard(ofType: .browser, openInEditor: false)

        // 1. Expanding a browser focuses it and places it at the top of browserZOrder
        store.expandBrowser(card: browserCardA)
        XCTAssertEqual(store.focusedSurface, .expandedBrowser(browserCardA.id))
        XCTAssertTrue(store.browserManager.isExpanded(for: browserCardA.id))

        // 2. Clicking a card or Master List shifts focus away; ⌘W MUST NOT close the unfocused browser
        XCTAssertTrue(store.focusSurface(.card(snippetCard.id)))
        XCTAssertEqual(store.focusedSurface, .card(snippetCard.id))
        XCTAssertFalse(store.closeFocusedWindow())
        XCTAssertTrue(store.browserManager.isExpanded(for: browserCardA.id))

        XCTAssertTrue(store.focusSurface(.masterList))
        XCTAssertFalse(store.closeFocusedWindow())
        XCTAssertTrue(store.browserManager.isExpanded(for: browserCardA.id))

        // 3. Expanding a second browser stacks it on top; focusing the first brings it to front and ⌘W closes ONLY it
        store.expandBrowser(card: browserCardB)
        XCTAssertEqual(store.activeExpandedBrowserCardsOrdered.map(\.id), [browserCardA.id, browserCardB.id])
        XCTAssertTrue(store.focusSurface(.expandedBrowser(browserCardA.id)))
        XCTAssertEqual(store.activeExpandedBrowserCardsOrdered.map(\.id), [browserCardB.id, browserCardA.id])

        XCTAssertTrue(store.closeFocusedWindow())
        XCTAssertFalse(store.browserManager.isExpanded(for: browserCardA.id))
        XCTAssertTrue(store.browserManager.isExpanded(for: browserCardB.id))
        XCTAssertEqual(store.focusedSurface, .none)

        // With focus now .none, pressing ⌘W again MUST NOT close the remaining unfocused browser B
        XCTAssertFalse(store.closeFocusedWindow())
        XCTAssertTrue(store.browserManager.isExpanded(for: browserCardB.id))

        // Focusing browser B allows ⌘W to close it
        XCTAssertTrue(store.focusSurface(.expandedBrowser(browserCardB.id)))
        XCTAssertTrue(store.closeFocusedWindow())
        XCTAssertFalse(store.browserManager.isExpanded(for: browserCardB.id))

        // 4. Card editor focus & ⌘W close
        store.openEditor(for: snippetCard.id, pushCurrentToBackStack: false)
        XCTAssertEqual(store.focusedSurface, .cardEditor(snippetCard.id))
        XCTAssertTrue(store.closeFocusedWindow())
        XCTAssertNil(store.editingCardId)

        // 5. Profile switcher anchor toggling (Master List & Top HUD pill) + dismissal via ⌘W / Esc
        store.toggleProfileSwitcher(from: .topHudPill)
        XCTAssertTrue(store.isProfileSwitcherOpen)
        XCTAssertEqual(store.profileSwitcherAnchor, .topHudPill)
        XCTAssertEqual(store.focusedSurface, .modal)

        // Clicking Master List anchor moves the open popover instead of silently failing
        store.toggleProfileSwitcher(from: .masterList)
        XCTAssertTrue(store.isProfileSwitcherOpen)
        XCTAssertEqual(store.profileSwitcherAnchor, .masterList)

        // Clicking same anchor toggles it closed
        store.toggleProfileSwitcher(from: .masterList)
        XCTAssertFalse(store.isProfileSwitcherOpen)

        // Reopen and close via closeFocusedWindow()
        store.toggleProfileSwitcher(from: .topHudPill)
        XCTAssertTrue(store.closeFocusedWindow())
        XCTAssertFalse(store.isProfileSwitcherOpen)
    }

    @MainActor
    func testTerminalExclusiveMiniVsPopoutStateMachineAndZoneFocus() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SummonTermMode-\(UUID().uuidString)")
        let persistence = CanvasStorePersistence(baseDirectory: dir)
        let store = CanvasStore(persistence: persistence)
        defer { try? FileManager.default.removeItem(at: dir) }

        let termCard = store.createCard(ofType: .terminal, openInEditor: false)
        // New terminal cards start cleanly collapsed (.hidden) with Pop-Out as default preference
        XCTAssertEqual(store.terminalViewState(for: termCard), .hidden)

        // Clicking a collapsed terminal opens Pop-Out (its remembered mode) and focuses the floating window
        store.activateCard(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .popout)
        XCTAssertEqual(store.focusedSurface, .expandedTerminal(termCard.id))
        XCTAssertFalse(store.card(by: termCard.id)?.showMiniTerminalOnCard ?? true)

        // Pressing ⌘W on focused pop-out terminal closes & stops it while preserving Pop-Out preference
        XCTAssertTrue(store.closeFocusedWindow())
        XCTAssertEqual(store.terminalViewState(for: termCard), .hidden)
        XCTAssertFalse(store.card(by: termCard.id)?.showMiniTerminalOnCard ?? true)

        // Clicking the terminal card again reopens Pop-Out (remembered preference!)
        store.activateCard(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .popout)

        // Dock to Card switches exclusively back to .mini and remembers Mini preference
        store.dockTerminalToCard(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .mini)
        XCTAssertTrue(store.card(by: termCard.id)?.showMiniTerminalOnCard ?? false)

        // Hiding terminal hides the view while preserving Mini preference so next click restores Mini
        store.hideTerminalView(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .hidden)
        store.activateCard(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .mini)

        // Pop out switches exclusively from Mini back to Pop-Out and remembers Pop-Out
        store.popOutTerminal(cardId: termCard.id)
        XCTAssertEqual(store.terminalViewState(for: termCard), .popout)
        XCTAssertFalse(store.card(by: termCard.id)?.showMiniTerminalOnCard ?? true)

        // Spatial Zone auto-focuses on creation, can be refocused, and does not close via closeFocusedWindow()
        let zone = store.createSpatialZone(title: "Dev Area")
        XCTAssertEqual(store.focusedSurface, .zone(zone.id))
        _ = store.focusSurface(.card(termCard.id))
        XCTAssertTrue(store.focusSurface(.zone(zone.id)))
        XCTAssertEqual(store.focusedSurface, .zone(zone.id))
        XCTAssertFalse(store.closeFocusedWindow())
    }

    @MainActor
    func testMasterListGlowFlashAndNoticeBannerAutoDismiss() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SummonNoticeFlash-\(UUID().uuidString)")
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        defer { try? FileManager.default.removeItem(at: dir) }

        let card = store.createCard(ofType: .snippet, openInEditor: false)
        let prevPulse = store.flashPulseVersion
        store.flashCardGlow(cardId: card.id)
        XCTAssertEqual(store.flashedCardId, card.id)
        XCTAssertEqual(store.flashPulseVersion, prevPulse + 1)

        // Transient notice banner starts countdown timer and auto-dismisses cleanly
        store.noticeAutoDismissDurationSeconds = 0.08
        store.errorBanner = "“Untitled Snippet” has no text to copy."
        XCTAssertEqual(store.errorBannerDurationSeconds, 0.08)
        try? await Task.sleep(nanoseconds: 180_000_000)
        XCTAssertNil(store.errorBanner)
        XCTAssertNil(store.errorBannerDurationSeconds)
    }

    @MainActor
    func testCardsDropdownStaticTypeOrderRememberedColorAndContextualEditorAnchor() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SummonUXFlow-\(UUID().uuidString)")
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        defer { try? FileManager.default.removeItem(at: dir) }

        store.usableCanvasSize = CGSize(width: 1440, height: 900)

        // 1. CardTypePickerCatalog preserves fixed deterministic order regardless of recency
        let initialOrder = CardTypePickerCatalog.fixedOrderedTypes
        let initialSections = CardTypePickerCatalog.sections(matching: "").flatMap(\.types)

        let customBg = "#1F4E5F"
        let customFg = "#F4FAFC"
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: .aiTask,
            title: "Audit API",
            cardDescription: "Checks edge cases",
            backgroundColorHex: customBg,
            foregroundColorHex: customFg,
            colorPresetId: nil,
            typePayload: CardPayload.defaultPayload(for: .aiTask)
        )
        let created = try store.tryCreateConfiguredCard(draft: draft).get()
        XCTAssertEqual(created.title, "Audit API")
        XCTAssertEqual(created.backgroundColorHex, customBg)
        XCTAssertEqual(created.foregroundColorHex, customFg)
        // Unified creation modal creates directly on canvas without jumping to Edit Card
        XCTAssertNil(store.editingCardId)

        // Order never shifts even after creating an AI Task; instead AI Task gets an in-place Recent badge
        XCTAssertEqual(CardTypePickerCatalog.fixedOrderedTypes, initialOrder)
        XCTAssertEqual(CardTypePickerCatalog.sections(matching: "").flatMap(\.types), initialSections)
        XCTAssertTrue(store.recentCardTypeBadgeSet(withinDays: 7, maxCount: 3).contains(.aiTask))

        // 2. Newly created cards stay on adaptive Theme Default even after creating a custom-colored card
        let nextDefault = store.preferredNewCardColor(for: .snippet)
        XCTAssertEqual(nextDefault.colorPresetId, ColorPalette.themeDefault.id)
        XCTAssertEqual(nextDefault.backgroundHex, ColorPalette.themeDefault.backgroundHex)
        XCTAssertEqual(nextDefault.foregroundHex, ColorPalette.themeDefault.foregroundHex)
        XCTAssertNil(nextDefault.darkBackgroundHex)
        XCTAssertNil(nextDefault.darkForegroundHex)

        // 3. Cards dropdown toggles cleanly and closes on topmost Escape / modal dismissal
        XCTAssertFalse(store.isMasterListDropdownOpen)
        store.toggleMasterListDropdown()
        XCTAssertTrue(store.isMasterListDropdownOpen)
        XCTAssertTrue(store.hasActiveModalOrPopover)
        XCTAssertTrue(store.closeTopmostModal())
        XCTAssertFalse(store.isMasterListDropdownOpen)

        // 4. Opening Edit Card computes a contextual anchor frame adjacent to the card
        store.openEditor(for: created.id)
        XCTAssertEqual(store.editingCardId, created.id)
        let anchor = try XCTUnwrap(store.activeEditorAnchorFrame)
        let cardFrame = GeometryAdapter.adaptedCardFrame(stored: created.frame.cgRect, usableSize: store.usableCanvasSize)
        XCTAssertFalse(anchor.intersects(cardFrame))
        store.closeEditor()
        XCTAssertNil(store.activeEditorAnchorFrame)
    }
}
