import XCTest
@testable import Summon

final class ComposableFoundationTests: XCTestCase {

    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("summon-exp00-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    // MARK: - 1. All 10 Active Card Types + Presets + Zones + AppBindings SQLite Round-Trip

    func testSQLiteRoundTripForAllTenCardTypesZonesAndAppBindings() throws {
        let dbURL = tempDir.appendingPathComponent("summon.sqlite")
        let store = try SummonSQLiteStore(fileURL: dbURL)
        let profileId = UUID()
        let profile = Profile(
            id: profileId,
            name: "Engineering",
            creationOrder: 0,
            masterListFrame: StoredRect(x: 40, y: 40, width: 320, height: 500),
            appBindings: [
                AppBindingRule(
                    canonicalAppId: "com.microsoft.VSCode",
                    macBundleIds: ["com.microsoft.VSCode"],
                    windowsExeNames: ["Code.exe"],
                    displayName: "VS Code"
                )
            ]
        )

        let snippetId = UUID()
        let scratchId = UUID()
        let checklistId = UUID()
        let terminalId = UUID()
        let browserId = UUID()
        let fileBoardId = UUID()
        let launcherId = UUID()
        let macroId = UUID()
        let aiTaskId = UUID()
        let aiChatId = UUID()
        let vaultSha = String(repeating: "a", count: 64)

        let cards: [Card] = [
            Card(
                id: snippetId,
                profileId: profileId,
                cardType: .snippet,
                title: "Snippet",
                segments: [.text("Deploy {{Env}}")],
                presets: [CardPlaceholderPreset(name: "Prod", values: ["Env": "prod"])]
            ),
            Card(id: terminalId, profileId: profileId, cardType: .terminal, title: "Term", terminalDirectory: "~/repo", terminalCommand: "swift test"),
            Card(id: browserId, profileId: profileId, cardType: .browser, title: "Docs", browserURL: "https://example.com"),
            Card(
                id: checklistId,
                profileId: profileId,
                cardType: .checklist,
                title: "Checklist",
                typePayload: .checklist(ChecklistPayload(
                    items: [ChecklistItem(text: "Run tests", isChecked: true, defaultChecked: false, linkedCardId: terminalId, updatedAtMs: 1000)],
                    outputSeparator: .markdownBullets
                ))
            ),
            Card(
                id: scratchId,
                profileId: profileId,
                cardType: .scratchpad,
                title: "Notes",
                typePayload: .scratchpad(ScratchpadPayload(markdown: "# Cheat Sheet\n- `git status`", isLocked: true))
            ),
            Card(
                id: fileBoardId,
                profileId: profileId,
                cardType: .fileBoard,
                title: "Assets",
                typePayload: .fileBoard(FileBoardPayload(
                    viewMode: .list,
                    defaultStorageMode: .managed,
                    items: [FileBoardItem(name: "spec.pdf", mode: .managed, assetSha256: vaultSha, fileExt: "pdf", mimeType: "application/pdf", byteSize: 4096)]
                ))
            ),
            Card(
                id: launcherId,
                profileId: profileId,
                cardType: .launcher,
                title: "Launch",
                typePayload: .launcher(LauncherPayload(kind: .url, target: "https://github.com/{{Repo}}", shortcutInputSegments: [.reference(CardReference(targetCardId: snippetId))]))
            ),
            Card(
                id: macroId,
                profileId: profileId,
                cardType: .macro,
                title: "Macro",
                typePayload: .macro(MacroPayload(steps: [MacroStep(kind: .card, targetCardId: aiTaskId), MacroStep(kind: .delay, delaySeconds: 2)], errorPolicy: .continue))
            ),
            Card(
                id: aiTaskId,
                profileId: profileId,
                cardType: .aiTask,
                title: "Review PR",
                presets: [CardPlaceholderPreset(name: "Quick", values: ["Focus": "security"])],
                typePayload: .aiTask(AITaskPayload(
                    providerId: "agent:claude-code",
                    modelId: "claude-sonnet-4-6",
                    promptSegments: [.text("Review "), .reference(CardReference(targetCardId: scratchId))],
                    systemInstructions: "Be concise.",
                    workingDirectory: "~/repo",
                    worktreeMode: .isolatedWorktree
                ))
            ),
            Card(
                id: aiChatId,
                profileId: profileId,
                cardType: .aiChat,
                title: "Pair Chat",
                typePayload: .aiChat(AIChatPayload(providerId: "agent:codex", modelId: "o3", workingDirectory: "~/repo", initialPrompt: "Hello"))
            ),
        ]

        let zone = SpatialZone(
            profileId: profileId,
            title: "Build & Ship",
            tint: .violet,
            expandedFrame: StoredRect(x: 20, y: 20, width: 640, height: 420),
            collapsedFrame: StoredRect(x: 20, y: 20, width: 112, height: 112),
            isMinimized: true,
            minimizedCardIds: [terminalId, aiTaskId],
            zIndex: 1
        )

        var portableSettings = AppSettings(lastSelectedProfileId: profileId)
        portableSettings.recentCardTypes = CardType.allCases
        let snapshot = PortableStoreSnapshot(
            profiles: [profile],
            zones: [zone],
            cards: cards,
            settings: PortableSettings(from: portableSettings)
        )
        var batch = SQLiteWriteBatch()
        batch.fullReplacePortable = snapshot
        batch.fullReplaceLocal = LocalDeviceSettings(lastSelectedProfileId: profileId)
        try store.applyBatch(batch)

        let reloaded = try store.loadActiveState()
        XCTAssertEqual(reloaded.snapshot.profiles.count, 1)
        XCTAssertEqual(reloaded.snapshot.profiles[0].appBindings.first?.canonicalAppId, "com.microsoft.VSCode")
        XCTAssertEqual(reloaded.snapshot.zones.count, 1)
        XCTAssertEqual(reloaded.snapshot.zones[0].tint, SpatialZoneTint.violet)
        XCTAssertEqual(reloaded.snapshot.zones[0].isMinimized, true)
        XCTAssertEqual(reloaded.snapshot.zones[0].minimizedCardIds, [terminalId, aiTaskId])
        XCTAssertEqual(reloaded.snapshot.cards.count, 10)
        XCTAssertEqual(Set(reloaded.snapshot.cards.map(\.cardType)), Set(CardType.allCases))

        let byId = Dictionary(uniqueKeysWithValues: reloaded.snapshot.cards.map { ($0.id, $0) })
        XCTAssertEqual(byId[snippetId]?.presets.first?.values["Env"], "prod")
        XCTAssertEqual(byId[checklistId]?.typePayload.checklistPayload?.items.first?.linkedCardId, terminalId)
        XCTAssertEqual(byId[scratchId]?.typePayload.scratchpadPayload?.isLocked, true)
        XCTAssertEqual(byId[fileBoardId]?.typePayload.fileBoardPayload?.items.first?.assetSha256, vaultSha)
        XCTAssertEqual(byId[aiTaskId]?.typePayload.aiTaskPayload?.worktreeMode, .isolatedWorktree)
        XCTAssertEqual(byId[aiChatId]?.typePayload.aiChatPayload?.providerId, "agent:codex")

        // Verify File Board Managed Vault asset SHA-256 is protected by asset pruning union
        let protectedAssets = try store.allReferencedImageAssetIds()
        XCTAssertTrue(protectedAssets.contains(vaultSha))
        store.closeAndCheckpoint()
    }

    // MARK: - 2. Version History Preserves Presets & TypePayload + Asset GC Safety

    @MainActor
    func testVersionHistoryAndAssetGCSafetyForVaultFiles() throws {
        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, startSyncObservers: false)
        let vaultBytes = Data("hello vault pdf".utf8)
        let vaultSha = try store.imageStore.importVaultFile(data: vaultBytes, fileExtension: "txt")
        XCTAssertNotNil(store.imageStore.vaultAssetURL(for: vaultSha, fileExtension: "txt"))

        let created = store.createCard(ofType: .fileBoard, openInEditor: false)
        let fbPayload = FileBoardPayload(
            items: [FileBoardItem(name: "notes.txt", mode: .managed, assetSha256: vaultSha, fileExt: "txt", mimeType: "text/plain", byteSize: Int64(vaultBytes.count))]
        )
        store.updateCardTitle(cardId: created.id, rawInput: "Vault Board")
        store.updateCardPresets(cardId: created.id, presets: [CardPlaceholderPreset(name: "P1", values: ["k": "v"])])
        store.updateCardTypePayload(cardId: created.id, typePayload: .fileBoard(fbPayload))
        let named = try XCTUnwrap(store.saveNamedVersion(for: created.id, label: "v1-with-vault"))
        _ = store.flushPendingSave()

        // Clear items from live card; vault file must STILL survive GC because Version History references it!
        store.updateCardPresets(cardId: created.id, presets: [])
        store.updateCardTypePayload(cardId: created.id, typePayload: .fileBoard(FileBoardPayload(items: [])))
        _ = store.flushPendingSave()
        XCTAssertNotNil(store.imageStore.vaultAssetURL(for: vaultSha, fileExtension: "txt"), "Vault file referenced by revision must not be pruned")

        // Restore named revision and verify both presets & typePayload come back intact
        let outcome = store.restoreRevision(named)
        if case .restored = outcome {
            // ok
        } else {
            XCTFail("Expected revision restore to succeed, got \(outcome)")
        }

        let restored = try XCTUnwrap(store.cardsById[created.id])
        XCTAssertEqual(restored.presets.first?.name, "P1")
        XCTAssertEqual(restored.typePayload.fileBoardPayload?.items.first?.assetSha256, vaultSha)
    }

    // MARK: - 3. Export / Additive Import Remaps All Card References, Zones & Embedded Vault Assets

    @MainActor
    func testExportAndAdditiveImportPreservesZonesVaultAssetsAndRemapsReferences() throws {
        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, startSyncObservers: false)
        let vaultBytes = Data("binary-vault-sample".utf8)
        let vaultSha = try store.imageStore.importVaultFile(data: vaultBytes, fileExtension: "bin")

        let scratch = store.createCard(ofType: .scratchpad, openInEditor: false)
        store.updateCardTitle(cardId: scratch.id, rawInput: "Scratch")
        store.updateCardTypePayload(cardId: scratch.id, typePayload: .scratchpad(ScratchpadPayload(markdown: "Reference rules", isLocked: true)))

        let aiTask = store.createCard(ofType: .aiTask, openInEditor: false)
        store.updateCardTitle(cardId: aiTask.id, rawInput: "AI Reviewer")
        store.updateCardTypePayload(
            cardId: aiTask.id,
            typePayload: .aiTask(AITaskPayload(promptSegments: [.text("Use "), .reference(CardReference(targetCardId: scratch.id))]))
        )

        let board = store.createCard(ofType: .fileBoard, openInEditor: false)
        store.updateCardTitle(cardId: board.id, rawInput: "Dropzone")
        store.updateCardTypePayload(
            cardId: board.id,
            typePayload: .fileBoard(FileBoardPayload(items: [
                FileBoardItem(name: "sample.bin", mode: .managed, assetSha256: vaultSha, fileExt: "bin", mimeType: "application/octet-stream", byteSize: Int64(vaultBytes.count))
            ]))
        )

        let zone = SpatialZone(
            profileId: store.activeProfileId,
            title: "AI Zone",
            tint: .blue,
            expandedFrame: StoredRect(x: 10, y: 10, width: 500, height: 350),
            collapsedFrame: StoredRect(x: 10, y: 10, width: 112, height: 112),
            isMinimized: false,
            minimizedCardIds: [aiTask.id],
            zIndex: 0
        )
        store.upsertZone(zone)

        let exportedData = try WorkspaceExchangeService.buildExportData(
            scope: .profile(store.activeProfileId),
            profiles: store.profiles,
            zones: Array(store.zonesById.values),
            cards: Array(store.cardsById.values),
            portableSettings: PortableSettings(from: store.settings),
            imageStore: store.imageStore,
            options: ExportOptions(sanitizeForSharing: false, omitImages: false)
        )

        // Import into a brand-new isolated store using additive importAsNewProfiles
        let destDir = tempDir.appendingPathComponent("dest", isDirectory: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let destStore = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: destDir), startSyncObservers: false)
        let validated = try WorkspaceExchangeService.inspectImportData(exportedData)
        XCTAssertEqual(validated.envelope.zones.count, 1)
        XCTAssertEqual(validated.envelope.embeddedVaultAssets.count, 1)

        let stagedImages = WorkspaceExchangeService.stageEmbeddedImages(validated.envelope.embeddedAssets, into: destStore.imageStore)
        _ = WorkspaceExchangeService.stageEmbeddedVaultAssets(validated.envelope.embeddedVaultAssets, into: destStore.imageStore)
        let result = try destStore.commitValidatedImport(
            validated,
            options: ImportOptions(mode: .importAsNewProfiles),
            stagedAssets: stagedImages
        )
        XCTAssertEqual(result.importedProfileCount, 1)
        XCTAssertNotNil(destStore.imageStore.vaultAssetURL(for: vaultSha, fileExtension: "bin"))

        let importedProfileId = try XCTUnwrap(result.firstImportedProfileId)
        let importedCards = destStore.cardsById.values.filter { $0.profileId == importedProfileId }
        let importedScratch = try XCTUnwrap(importedCards.first { $0.cardType == .scratchpad })
        let importedAITask = try XCTUnwrap(importedCards.first { $0.cardType == .aiTask })
        XCTAssertNotEqual(importedScratch.id, scratch.id)
        XCTAssertNotEqual(importedAITask.id, aiTask.id)

        // AI Task prompt reference must be remapped to the newly allocated Scratchpad UUID!
        let refTarget = importedAITask.typePayload.aiTaskPayload?.promptSegments.compactMap { seg -> UUID? in
            if case .reference(let ref) = seg { return ref.targetCardId }
            return nil
        }.first
        XCTAssertEqual(refTarget, importedScratch.id)

        // Imported zone minimizedCardIds must also be remapped to the newly allocated AI Task UUID!
        let importedZone = try XCTUnwrap(destStore.zonesById.values.first { $0.profileId == importedProfileId })
        XCTAssertEqual(importedZone.minimizedCardIds, [importedAITask.id])
    }

    // MARK: - 4. Checklist Item-Level LWW Merge & ActiveCardRuntimeRegistry Priority

    @MainActor
    func testChecklistItemLevelMergeAndRuntimeBadgePriority() throws {
        let profileId = UUID()
        let itemAId = UUID()
        let itemBId = UUID()
        let cardId = UUID()

        let serverCard = Card(
            id: cardId,
            profileId: profileId,
            cardType: .checklist,
            title: "Release",
            typePayload: .checklist(ChecklistPayload(items: [
                ChecklistItem(id: itemAId, text: "Lint", isChecked: true, updatedAtMs: 2000),
                ChecklistItem(id: itemBId, text: "Test", isChecked: false, updatedAtMs: 1000),
            ]))
        )
        let incomingCard = Card(
            id: cardId,
            profileId: profileId,
            cardType: .checklist,
            title: "Release",
            typePayload: .checklist(ChecklistPayload(items: [
                ChecklistItem(id: itemAId, text: "Lint", isChecked: false, updatedAtMs: 1000),
                ChecklistItem(id: itemBId, text: "Test", isChecked: true, updatedAtMs: 2500),
            ]))
        )

        let outcome = SyncConflictResolver.mergeCard(
            server: CardMergeInput(card: serverCard, serverRev: 5, fieldTimestampsMs: ["typePayload": 2000]),
            incoming: IncomingCardMutation(
                baseRev: 4,
                clientTimestampMs: 2500,
                actorDeviceId: "DEV-B",
                actorDeviceName: "Mac B",
                changedFields: [.typePayload],
                incomingCard: incomingCard
            )
        )
        let mergedItems = try XCTUnwrap(outcome.winningCard.typePayload.checklistPayload?.items)
        let byId = Dictionary(uniqueKeysWithValues: mergedItems.map { ($0.id, $0) })
        XCTAssertEqual(byId[itemAId]?.isChecked, true, "Item A newer server timestamp (2000) should win")
        XCTAssertEqual(byId[itemBId]?.isChecked, true, "Item B newer incoming timestamp (2500) should win")

        // Verify ActiveCardRuntimeRegistry priority ordering: needsInput > running > finishedUnread > idle
        let registry = ActiveCardRuntimeRegistry()
        let c1 = Card(profileId: profileId, cardType: .aiTask, title: "Task 1")
        let c2 = Card(profileId: profileId, cardType: .aiTask, title: "Task 2")
        let c3 = Card(profileId: profileId, cardType: .macro, title: "Macro 1")
        registry.setState(.finishedUnread, for: c1.id)
        registry.setState(.running, for: c2.id)
        registry.setState(.needsInput, for: c3.id)

        let cardsById = [c1.id: c1, c2.id: c2, c3.id: c3]
        let termMgr = TerminalSessionManager()
        let browserMgr = BrowserSessionManager()
        XCTAssertEqual(registry.aggregateBadgeState(for: [c1.id, c2.id], cardsById: cardsById, terminalManager: termMgr, browserManager: browserMgr), .running)
        XCTAssertEqual(registry.aggregateBadgeState(for: [c1.id, c2.id, c3.id], cardsById: cardsById, terminalManager: termMgr, browserManager: browserMgr), .needsInput)
    }

    // MARK: - 5. Spatial Zone Frosted Blur Default, Unified Inspector & SQLite Round-Trip

    @MainActor
    func testSpatialZoneFrostedBlurDefaultUnifiedInspectorAndSQLitePersistence() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("summon-zone-editor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        let zone = store.createSpatialZone(title: "Focus Cluster", tint: .blue, focusInlineRename: false)

        // Default Spatial Zone surface style MUST be frosted blur even on Lumen's cleanFlat default theme
        XCTAssertEqual(zone.surfaceStyle, SpatialZoneSurfaceStyle.frostedBlur)
        XCTAssertEqual(zone.zoneDescription, "")
        XCTAssertFalse(zone.hasCustomSurfaceColors)

        // Opening the unified inspector targets `.zone(id)` without breaking `editingCardId` facade
        store.openZoneEditor(for: zone.id)
        XCTAssertEqual(store.editingTarget, .zone(zone.id))
        XCTAssertEqual(store.editingZoneId, zone.id)
        XCTAssertNil(store.editingCardId)
        XCTAssertTrue(store.hasActiveEditor)
        XCTAssertEqual(store.focusedSurface, .zoneEditor(zone.id))

        // Mutate title, description, surface style, and custom Light/Dark colors via first-class Zone mutators
        store.updateZoneTitle(zoneId: zone.id, rawInput: "Deep Work")
        store.updateZoneDescription(zoneId: zone.id, description: "Daily sprint cards")
        store.updateZoneSurfaceStyle(zoneId: zone.id, style: .cleanFlat)
        store.setZoneBackgroundColor(zoneId: zone.id, hex: "#EEF2FF")
        store.setZoneForegroundColor(zoneId: zone.id, hex: "#1E1B4B")
        store.setZoneDarkBackgroundColor(zoneId: zone.id, hex: "#1E1B4B")
        store.setZoneDarkForegroundColor(zoneId: zone.id, hex: "#EEF2FF")

        let updated = try XCTUnwrap(store.zone(by: zone.id))
        XCTAssertEqual(updated.title, "Deep Work")
        XCTAssertEqual(updated.zoneDescription, "Daily sprint cards")
        XCTAssertEqual(updated.surfaceStyle, SpatialZoneSurfaceStyle.cleanFlat)
        XCTAssertTrue(updated.hasCustomSurfaceColors)
        XCTAssertEqual(updated.backgroundColorHex, "#EEF2FF")
        XCTAssertEqual(updated.foregroundColorHex, "#1E1B4B")
        XCTAssertEqual(updated.darkBackgroundColorHex, "#1E1B4B")
        XCTAssertEqual(updated.darkForegroundColorHex, "#EEF2FF")

        // Escape dismisses the Zone inspector cleanly
        XCTAssertTrue(store.handleEscapeKey())
        XCTAssertNil(store.editingTarget)
        XCTAssertFalse(store.hasActiveEditor)

        // Flush to SQLite and verify cold-restart round-trip preserves all new Zone fields
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        let reloaded = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        let persisted = try XCTUnwrap(reloaded.zone(by: zone.id))
        XCTAssertEqual(persisted.title, "Deep Work")
        XCTAssertEqual(persisted.zoneDescription, "Daily sprint cards")
        XCTAssertEqual(persisted.surfaceStyle, SpatialZoneSurfaceStyle.cleanFlat)
        XCTAssertEqual(persisted.backgroundColorHex, "#EEF2FF")
        XCTAssertEqual(persisted.foregroundColorHex, "#1E1B4B")
        XCTAssertEqual(persisted.darkBackgroundColorHex, "#1E1B4B")
        XCTAssertEqual(persisted.darkForegroundColorHex, "#EEF2FF")

        // Legacy JSON zone without `surfaceStyle` or `zoneDescription` decodes with frosted blur default
        let legacyJson = """
        {
          "id": "\(UUID().uuidString)",
          "profileId": "\(zone.profileId.uuidString)",
          "title": "Legacy Zone",
          "tint": "neutral",
          "expandedFrame": {"x": 10, "y": 10, "width": 300, "height": 200},
          "collapsedFrame": {"x": 10, "y": 10, "width": 112, "height": 112},
          "isMinimized": false,
          "minimizedCardIds": [],
          "zIndex": 0
        }
        """
        let decodedLegacy = try JSONDecoder().decode(SpatialZone.self, from: Data(legacyJson.utf8))
        XCTAssertEqual(decodedLegacy.surfaceStyle, SpatialZoneSurfaceStyle.frostedBlur)
        XCTAssertEqual(decodedLegacy.zoneDescription, "")
        XCTAssertFalse(decodedLegacy.hasCustomSurfaceColors)
    }
}
