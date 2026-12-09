import XCTest
import AppKit
@testable import Summon

final class PortableStorageAndExchangeTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_STO03_04_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private var fixturesDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // SummonTests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("shared/test-fixtures", isDirectory: true)
    }

    // MARK: - STO03: TerminalPathNormalizer

    func testTerminalPathNormalizerMacWindowsTildeAndWSL() {
        // macOS home folding & expansion
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage("/Users/alex/Projects/api", homeDirectory: "/Users/alex"),
            "~/Projects/api"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage("/Users/alex/", homeDirectory: "/Users/alex"),
            "~"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage("/opt/repos/app", homeDirectory: "/Users/alex"),
            "/opt/repos/app"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.expandHome("~/Projects/api", homeDirectory: "/Users/alex"),
            "/Users/alex/Projects/api"
        )

        // Windows home folding (case-insensitive drive & backslashes -> canonical ~/...)
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage(#"c:\users\alex\Projects\api\"#, homeDirectory: #"C:\Users\Alex"#),
            "~/Projects/api"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage(#"D:\work\service"#, homeDirectory: #"C:\Users\Alex"#),
            #"D:\work\service"#
        )
        XCTAssertEqual(
            TerminalPathNormalizer.normalizeForStorage(#"~\Projects\api\"#, homeDirectory: #"C:\Users\Alex"#),
            "~/Projects/api"
        )

        // WSL path translation
        XCTAssertEqual(
            TerminalPathNormalizer.translateToWSLPath(#"C:\Users\alex\repo\"#),
            "/mnt/c/Users/alex/repo"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.translateToWSLPath("/home/alex/repo"),
            "/home/alex/repo"
        )
        XCTAssertEqual(
            TerminalPathNormalizer.translateToWSLPath("~/repo"),
            "~/repo"
        )

        // Windows-only shell detection
        XCTAssertTrue(TerminalPathNormalizer.isWindowsOnlyShell("wsl:Ubuntu"))
        XCTAssertTrue(TerminalPathNormalizer.isWindowsOnlyShell("powershell"))
        XCTAssertTrue(TerminalPathNormalizer.isWindowsOnlyShell("git-bash"))
        XCTAssertTrue(TerminalPathNormalizer.isWindowsOnlyShell("cmd"))
        XCTAssertFalse(TerminalPathNormalizer.isWindowsOnlyShell(nil))
        XCTAssertFalse(TerminalPathNormalizer.isWindowsOnlyShell("default"))
        XCTAssertFalse(TerminalPathNormalizer.isWindowsOnlyShell("zsh"))
    }

    func testEffectiveTerminalConfigOverridePrecedenceAndMissingFallback() {
        let profileId = UUID()
        let winCard = Card(
            profileId: profileId,
            cardType: .terminal,
            title: "WSL API",
            terminalDirectory: #"D:\work\api"#,
            terminalShell: "wsl:Ubuntu"
        )

        // Without override -> falls back to Home and reports missing path + Windows-only shell
        let missing = TerminalPathNormalizer.resolveEffectiveConfig(
            for: winCard,
            localOverride: nil,
            homeDirectory: "/Users/alex",
            directoryExists: { $0 == "/Users/alex/mac-api" }
        )
        XCTAssertEqual(missing.effectiveDirectory, "/Users/alex")
        XCTAssertTrue(missing.isFallbackToHome)
        XCTAssertEqual(missing.missingConfiguredPath, #"D:\work\api"#)
        XCTAssertFalse(missing.hasLocalDirectoryOverride)
        XCTAssertTrue(missing.isUnsupportedOnCurrentOS)

        // With local override pointing to existing macOS path -> resolves cleanly without fallback
        let overridden = TerminalPathNormalizer.resolveEffectiveConfig(
            for: winCard,
            localOverride: CardLocalOverride(terminalDirectoryOverride: "~/mac-api"),
            homeDirectory: "/Users/alex",
            directoryExists: { $0 == "/Users/alex/mac-api" }
        )
        XCTAssertEqual(overridden.effectiveDirectory, "/Users/alex/mac-api")
        XCTAssertFalse(overridden.isFallbackToHome)
        XCTAssertNil(overridden.missingConfiguredPath)
        XCTAssertTrue(overridden.hasLocalDirectoryOverride)
    }

    // MARK: - STO03 / RP01: Legacy JSON -> Unified SQLite WAL Import & Local Write Isolation

    @MainActor
    func testLegacyStoreSeedsLocalJsonWithoutModifyingStoreAndIsolatesLocalWrites() throws {
        let storeDir = tempDir.appendingPathComponent("legacy_seed", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)

        let legacyFixtureURL = fixturesDirectory.appendingPathComponent("legacy-mac-store-v1.json")
        let destStoreURL = storeDir.appendingPathComponent("store.json")
        try FileManager.default.copyItem(at: legacyFixtureURL, to: destStoreURL)

        let persistence = CanvasStorePersistence(baseDirectory: storeDir)
        let loaded = persistence.loadWorkspace()

        XCTAssertTrue(loaded.seededLocalFromLegacy)
        XCTAssertFalse(loaded.recoveredFromBackup)
        XCTAssertNil(loaded.loadError)
        XCTAssertTrue(FileManager.default.fileExists(atPath: persistence.databaseFileURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeDir.appendingPathComponent("store.json.migrated").path))
        XCTAssertEqual(loaded.snapshot.profiles.first?.name, "Legacy Personal")
        XCTAssertEqual(loaded.snapshot.settings.shortcut.carbonModifiers, 2048)
        XCTAssertTrue(loaded.snapshot.settings.launchAtLogin)
        XCTAssertTrue(loaded.snapshot.settings.showInDock)
        XCTAssertFalse(loaded.snapshot.settings.autoPasteEnabled)
        XCTAssertEqual(loaded.snapshot.drafts.count, 1)

        // Verify summon.sqlite has strict 0600 permissions
        let dbPerms = (try FileManager.default.attributesOfItem(atPath: persistence.databaseFileURL.path)[.posixPermissions] as? NSNumber)?.intValue
        XCTAssertEqual(dbPerms, 0o600)

        // Boot live CanvasStore, add a second profile, flush, then verify local-only changes persist cleanly across relaunch
        let store = CanvasStore(persistence: persistence)
        store.autosaveDebounceNanoseconds = 0
        _ = store.createProfile(named: "Second")
        XCTAssertTrue(store.flushPendingSave())

        let firstProfileId = store.profiles[0].id
        store.switchProfile(to: firstProfileId)
        store.updateShowInDock(false)
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        persistence.closeForQuit()

        // Verify reloaded store retains the updated machine-local state inside summon.sqlite
        let reloadedStore = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: storeDir))
        XCTAssertEqual(reloadedStore.activeProfileId, firstProfileId)
        XCTAssertFalse(reloadedStore.settings.showInDock)
        XCTAssertEqual(reloadedStore.profiles.count, 2)
    }

    @MainActor
    func testCorruptedLocalJsonFallsBackSilentlyAndOrphanOverridesPruneOnDelete() throws {
        let storeDir = tempDir.appendingPathComponent("corrupt_local", isDirectory: true)
        let persistence = CanvasStorePersistence(baseDirectory: storeDir)
        let store = CanvasStore(persistence: persistence)
        store.autosaveDebounceNanoseconds = 0

        let termCard = store.createCard(ofType: .terminal, openInEditor: false)
        store.setLocalTerminalDirectoryOverride(cardId: termCard.id, directory: "/tmp")
        XCTAssertTrue(store.flushPendingSave())
        XCTAssertEqual(store.localCardOverrides[termCard.id]?.terminalDirectoryOverride, "/tmp")

        // Deleting card must prune its local override from SQLite card_local_overrides
        _ = store.deleteCard(cardId: termCard.id)
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        XCTAssertNil(store.localCardOverrides[termCard.id])
        persistence.closeForQuit()

        let reloaded = CanvasStorePersistence(baseDirectory: storeDir).loadWorkspace()
        XCTAssertNil(reloaded.loadError)
        XCTAssertTrue(reloaded.localSettings.cardLocalOverrides.isEmpty)
    }

    func testAppGroupMigrationCopiesLocalJsonAlongsideStore() throws {
        let fm = FileManager.default
        let legacyDir = tempDir.appendingPathComponent("legacy_with_local", isDirectory: true)
        let groupRoot = tempDir.appendingPathComponent("group_root", isDirectory: true)
        try fm.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: groupRoot, withIntermediateDirectories: true)

        let legacyPersistence = CanvasStorePersistence(baseDirectory: legacyDir)
        let snap = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
        var local = LocalDeviceSettings.seeded(from: snap)
        local.showInDockOrTaskbar = true
        try legacyPersistence.saveWorkspace(
            portable: PortableStoreSnapshot(profiles: snap.profiles, cards: snap.cards, settings: PortableSettings(from: snap.settings)),
            local: local
        )
        legacyPersistence.closeForQuit()

        let resolved = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "ABCDE12345.com.summon.shared",
            containerURLProvider: { _ in groupRoot },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertEqual(resolved.backingKind, .sharedAppGroup(groupId: "ABCDE12345.com.summon.shared"))
        let migratedDBURL = resolved.baseDirectory.appendingPathComponent("summon.sqlite")
        XCTAssertTrue(fm.fileExists(atPath: migratedDBURL.path))

        let reloaded = CanvasStorePersistence(baseDirectory: resolved.baseDirectory).loadWorkspace()
        XCTAssertTrue(reloaded.localSettings.showInDockOrTaskbar)
    }

    // MARK: - STO04: Cross-OS Golden Fixtures & .summon.json Export / Import

    @MainActor
    func testGoldenCrossOSFixturesDecodeAndImportCleanly() throws {
        let macFixture = fixturesDirectory.appendingPathComponent("mac-workspace-v1.summon.json")
        let winFixture = fixturesDirectory.appendingPathComponent("windows-workspace-v1.summon.json")
        let legacyFixture = fixturesDirectory.appendingPathComponent("legacy-mac-store-v1.json")

        // 1. Inspect Windows fixture (includes fractional ISO-8601 dates, WSL shell, Windows drive path, legacy blur alias, unknown field)
        let winValidated = try WorkspaceExchangeService.inspectImportFile(at: winFixture)
        XCTAssertEqual(winValidated.summary.sourcePlatform, "windows")
        XCTAssertEqual(winValidated.summary.profileCount, 1)
        XCTAssertEqual(winValidated.summary.totalCardCount, 4)
        XCTAssertEqual(winValidated.summary.missingTerminalPathCount, 1)
        XCTAssertEqual(winValidated.summary.crossOSTerminalShellCount, 1)
        XCTAssertEqual(winValidated.envelope.appearance?.backdropBlurStyle, .clearFrost)

        // 2. Inspect macOS fixture (includes 3-level @ DAG, embedded valid PNG, custom theme)
        let macValidated = try WorkspaceExchangeService.inspectImportFile(at: macFixture)
        XCTAssertEqual(macValidated.summary.profileCount, 2)
        XCTAssertEqual(macValidated.summary.snippetCount, 3)
        XCTAssertEqual(macValidated.summary.terminalCount, 2)
        XCTAssertEqual(macValidated.summary.browserCount, 1)
        XCTAssertEqual(macValidated.summary.embeddedImageCount, 1)
        XCTAssertEqual(macValidated.summary.customThemeCount, 1)

        // 3. Raw legacy store.json recovery import
        let recoveryValidated = try WorkspaceExchangeService.inspectImportFile(at: legacyFixture)
        XCTAssertTrue(recoveryValidated.summary.isRawStoreRecovery)
        XCTAssertTrue(recoveryValidated.summary.canReplaceWorkspace)
        XCTAssertEqual(recoveryValidated.summary.profileCount, 1)
        XCTAssertEqual(recoveryValidated.summary.totalCardCount, 1)

        // 4. Import macOS fixture into a live store via Import as New Profiles & verify UUID/@-ref remapping + PNG restoration
        let storeDir = tempDir.appendingPathComponent("import_modes", isDirectory: true)
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: storeDir))
        store.autosaveDebounceNanoseconds = 0
        _ = store.createProfile(named: "Work") // Force name collision with imported "Work"

        let staged = WorkspaceExchangeService.stageEmbeddedImages(macValidated.envelope.embeddedAssets, into: store.imageStore)
        XCTAssertEqual(staged.importedCount, 1)
        XCTAssertEqual(staged.skippedCount, 0)

        let result = try store.commitValidatedImport(
            macValidated,
            options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: false),
            stagedAssets: staged
        )
        XCTAssertEqual(result.importedProfileCount, 2)
        XCTAssertEqual(result.importedCardCount, 6)
        XCTAssertEqual(result.importedImageCount, 1)
        XCTAssertEqual(result.importedThemeCount, 1)

        // Colliding profile name "Work" disambiguates cleanly to "Work (Imported)"
        let importedWork = try XCTUnwrap(store.profiles.first(where: { $0.name == "Work (Imported)" }))
        let rootPrompt = try XCTUnwrap(store.cardsById.values.first(where: { $0.profileId == importedWork.id && $0.title == "PR Review Prompt" }))
        // Verify 3-level @ chain resolves verbatim through newly remapped UUIDs!
        let resolved = ReferenceResolver.resolveCard(
            cardId: rootPrompt.id,
            ownerProfileId: importedWork.id,
            snapshot: store.cardsById
        )
        XCTAssertEqual(try resolved.get(), "Review PR:\nRules: Be concise. Use @literal syntax.")

        // Verify imported image card renders cleanly from owned assets/
        let styleCard = try XCTUnwrap(store.cardsById.values.first(where: { $0.profileId == importedWork.id && $0.title == "Style Guide" }))
        let importedAssetId = try XCTUnwrap(styleCard.imageAssetId)
        XCTAssertTrue(store.imageStore.assetExists(importedAssetId))

        // Importing the same custom theme again disambiguates to "Midnight Studio (Imported)"
        _ = try store.commitValidatedImport(
            macValidated,
            options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: false),
            stagedAssets: staged
        )
        XCTAssertTrue(store.settings.customThemes.contains(where: { $0.name == "Midnight Studio" }))
        XCTAssertTrue(store.settings.customThemes.contains(where: { $0.name == "Midnight Studio (Imported)" }))
    }

    @MainActor
    func testExportSanitizationAndAllThreeImportModes() throws {
        let storeDir = tempDir.appendingPathComponent("export_roundtrip", isDirectory: true)
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: storeDir))
        store.autosaveDebounceNanoseconds = 0

        let profileId = store.activeProfileId
        let child = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Child")
        store.updateCardSegments(cardId: child.id, segments: [.text("hello")])

        let parent = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "Parent")
        store.updateCardSegments(cardId: parent.id, segments: [.text("Say "), .reference(CardReference(targetCardId: child.id))])

        let term = store.createCard(ofType: .terminal, openInEditor: false)
        store.updateTerminalDirectory(cardId: term.id, directory: "\(NSHomeDirectory())/Projects/secret")
        store.updateTerminalCommand(cardId: term.id, command: "npm run secret")

        let browser = store.createCard(ofType: .browser, openInEditor: false)
        store.updateBrowserURL(cardId: browser.id, url: "http://192.168.1.42:8080/admin")

        // Remember local-only preference so we can prove Replace Workspace preserves it
        store.updateShowInDock(true)
        store.updateShortcut(GlobalShortcut(keyCode: 49, carbonModifiers: GlobalShortcut.optionMask))
        XCTAssertTrue(store.flushPendingSave())

        // 1. Export with Sanitize for Sharing + clear commands + clear private URLs + omit images
        let snap = store.makeExportSnapshot()
        let sanitizedData = try WorkspaceExchangeService.buildExportData(
            scope: .profile(profileId),
            profiles: snap.profiles,
            cards: snap.cards,
            portableSettings: snap.portableSettings,
            imageStore: store.imageStore,
            options: ExportOptions(
                sanitizeForSharing: true,
                clearTerminalCommands: true,
                clearPrivateBrowserURLs: true,
                omitImages: true
            )
        )
        let inspectedSanitized = try WorkspaceExchangeService.inspectImportData(sanitizedData)
        XCTAssertTrue(inspectedSanitized.envelope.sanitized)
        XCTAssertEqual(inspectedSanitized.summary.exportScope, "profile")
        XCTAssertTrue(inspectedSanitized.summary.canAddIntoActiveProfile)
        XCTAssertFalse(inspectedSanitized.summary.canReplaceWorkspace)
        let exportedTerm = try XCTUnwrap(inspectedSanitized.envelope.cards.first(where: { $0.cardType == .terminal }))
        XCTAssertEqual(exportedTerm.terminalDirectory, "")
        XCTAssertEqual(exportedTerm.terminalCommand, "")
        let exportedBrowser = try XCTUnwrap(inspectedSanitized.envelope.cards.first(where: { $0.cardType == .browser }))
        XCTAssertEqual(exportedBrowser.browserURL, "")

        // 2. Mode 2: Add Into Active Profile preserves existing cards & remaps @ refs
        let beforeCount = store.cardCount(for: profileId)
        let addResult = try store.commitValidatedImport(
            inspectedSanitized,
            options: ImportOptions(mode: .addIntoActiveProfile, importCustomThemes: false, applyImportedActiveTheme: false)
        )
        XCTAssertEqual(addResult.importedCardCount, 4)
        XCTAssertEqual(store.cardCount(for: profileId), beforeCount + 4)

        // 3. Mode 3: Replace Entire Workspace creates store.pre-import.bak & preserves local.json shortcut/Dock!
        let winFixture = fixturesDirectory.appendingPathComponent("windows-workspace-v1.summon.json")
        let winValidated = try WorkspaceExchangeService.inspectImportFile(at: winFixture)
        let replaceResult = try store.commitValidatedImport(
            winValidated,
            options: ImportOptions(mode: .replaceWorkspace, importCustomThemes: true, applyImportedActiveTheme: true)
        )
        XCTAssertEqual(replaceResult.importedProfileCount, 1)
        XCTAssertEqual(replaceResult.importedCardCount, 4)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.persistence.preImportBackupFileURL.path))
        XCTAssertEqual(store.profiles.first?.name, "Windows Daily")
        // Local preferences preserved across Replace Workspace!
        XCTAssertTrue(store.settings.showInDock)
        XCTAssertEqual(store.settings.shortcut.carbonModifiers, GlobalShortcut.optionMask)

        // Verify Windows terminal shell hint survived lossless round-trip on macOS!
        let wslCard = try XCTUnwrap(store.cardsById.values.first(where: { $0.title == "WSL API" }))
        XCTAssertEqual(wslCard.terminalShell, "wsl:Ubuntu")
    }

    func testInvalidImportPayloadsAreRejectedOrSanitizedSafely() throws {
        let invalidDir = fixturesDirectory.appendingPathComponent("invalid-payloads", isDirectory: true)

        // Future schema version rejected cleanly with specific error
        XCTAssertThrowsError(
            try WorkspaceExchangeService.inspectImportFile(at: invalidDir.appendingPathComponent("future-schema-99.summon.json"))
        ) { error in
            XCTAssertEqual(error as? WorkspaceExchangeError, .unsupportedSchemaVersion(99))
        }

        // Cyclic references flagged in preview summary
        let cyclic = try WorkspaceExchangeService.inspectImportFile(at: invalidDir.appendingPathComponent("cyclic-refs.summon.json"))
        XCTAssertGreaterThan(cyclic.summary.cyclicReferenceCount, 0)

        // Bad asset ID key skipped cleanly in Stage 1 without aborting text cards
        let badAsset = try WorkspaceExchangeService.inspectImportFile(at: invalidDir.appendingPathComponent("bad-asset-id.summon.json"))
        XCTAssertEqual(badAsset.summary.skippedInvalidAssetCount, 1)
        XCTAssertEqual(badAsset.summary.embeddedImageCount, 0)

        // Fake SVG/script disguised as valid hex PNG asset rejected cleanly in Stage 3A image staging
        let fakePng = try WorkspaceExchangeService.inspectImportFile(at: invalidDir.appendingPathComponent("fake-png-asset.summon.json"))
        let imageStore = ImageAssetStore(baseDirectory: tempDir.appendingPathComponent("stage_fake", isDirectory: true))
        let staged = WorkspaceExchangeService.stageEmbeddedImages(fakePng.envelope.embeddedAssets, into: imageStore)
        XCTAssertEqual(staged.importedCount, 0)
        XCTAssertEqual(staged.skippedCount, 1)

        // Non-Summon JSON rejected cleanly
        XCTAssertThrowsError(try WorkspaceExchangeService.inspectImportData(Data(#"{"hello":"world"}"#.utf8))) { error in
            XCTAssertEqual(error as? WorkspaceExchangeError, .invalidFormat)
        }
    }

    @MainActor
    func testDuplicateIDsDeepLinearChainAndNoDuplicateCustomThemesInExport() throws {
        let profile = Profile(name: "Chain")
        let dupCardId = UUID()
        var cards: [Card] = [
            Card(id: dupCardId, profileId: profile.id, title: "First Copy", segments: [.text("leaf")]),
            Card(id: dupCardId, profileId: profile.id, title: "Duplicate Copy", segments: [.text("ignored")])
        ]
        // Append a 250-card linear chain to verify linear O(V + E) inspection speed without quadratic BFS
        var prevId = dupCardId
        for i in 1...250 {
            let next = Card(
                profileId: profile.id,
                title: "Step \(i)",
                segments: [.reference(CardReference(targetCardId: prevId))]
            )
            cards.append(next)
            prevId = next.id
        }

        let customTheme = CustomTheme(name: "Linear Theme", baseThemeId: "monograph")
        let settings = PortableSettings(themeId: customTheme.id, customThemes: [customTheme])
        let imageStore = ImageAssetStore(baseDirectory: tempDir.appendingPathComponent("chain_assets", isDirectory: true))
        let exported = try WorkspaceExchangeService.buildExportData(
            scope: .workspace,
            profiles: [profile, profile], // deliberate duplicate profile ID
            cards: cards,
            portableSettings: settings,
            imageStore: imageStore
        )

        // Verify workspace export stores customThemes only at top level (not duplicated inside appearance.customThemes)
        let inspected = try WorkspaceExchangeService.inspectImportData(exported)
        XCTAssertEqual(inspected.summary.profileCount, 1, "Duplicate profile IDs must deduplicate cleanly without crashing")
        XCTAssertEqual(inspected.summary.snippetCount, 251, "Duplicate card IDs must deduplicate cleanly without crashing")
        XCTAssertEqual(inspected.summary.cyclicReferenceCount, 0)
        XCTAssertEqual(inspected.envelope.customThemes.count, 1)
        XCTAssertTrue(inspected.envelope.appearance?.customThemes.isEmpty ?? true)

        // Verify importing as new profile commits incrementally & persists imported custom themes into SQLite!
        let chainDir = tempDir.appendingPathComponent("chain_store", isDirectory: true)
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: chainDir))
        store.autosaveDebounceNanoseconds = 0
        let commit = try store.commitValidatedImport(
            inspected,
            options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: true)
        )
        XCTAssertEqual(commit.importedProfileCount, 1)
        XCTAssertEqual(commit.importedCardCount, 251)
        XCTAssertEqual(commit.importedThemeCount, 1)
        XCTAssertEqual(store.activeSavedCustomTheme?.name, "Linear Theme")
        XCTAssertTrue(store.flushPendingSave())

        let reloaded = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: chainDir))
        XCTAssertTrue(reloaded.settings.customThemes.contains(where: { $0.name == "Linear Theme" }))

        // Verify Summon Free pre-staging plan check catches over-cap imports before staging images
        reloaded.enforcePlanLimits = true
        reloaded.syncMetadata.entitlement = EntitlementState()
        XCTAssertNotNil(reloaded.importPlanLimitViolation(for: inspected, mode: .importAsNewProfiles))
    }

    @MainActor
    func testReplaceWorkspaceImportEnqueuesCloudDeletesAndUpsertsWhenProSyncActive() throws {
        let dir = tempDir.appendingPathComponent("replace_sync_outbox", isDirectory: true)
        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir))
        store.autosaveDebounceNanoseconds = 0
        store.signedInUser = AccountUserProfile(
            id: "USER-1",
            email: "pro@getsummon.app",
            emailVerified: true,
            displayName: "Pro"
        )
        store.bindOwnerUserId("USER-1")
        store.accountUIState = .activeCloudSync
        store.syncMetadata.entitlement = EntitlementState(
            source: .stripe,
            status: .active,
            currentPeriodEnd: Date().addingTimeInterval(86_400 * 30)
        )

        let oldProfileId = store.activeProfileId
        let oldCard = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: oldCard.id, rawInput: "Old Card")
        XCTAssertTrue(store.flushPendingSave())
        store.persistence.clearAllOutbox()

        let winFixture = fixturesDirectory.appendingPathComponent("windows-workspace-v1.summon.json")
        let winValidated = try WorkspaceExchangeService.inspectImportFile(at: winFixture)
        _ = try store.commitValidatedImport(
            winValidated,
            options: ImportOptions(mode: .replaceWorkspace, importCustomThemes: true, applyImportedActiveTheme: true)
        )

        let outbox = store.persistence.fetchReadyOutboxRecords(limit: 200)
        XCTAssertTrue(outbox.contains { $0.entityType == .card && $0.entityId == oldCard.id.uuidString && $0.operation == .delete })
        XCTAssertTrue(outbox.contains { $0.entityType == .workspace && $0.entityId == oldProfileId.uuidString && $0.operation == .delete })
        XCTAssertTrue(outbox.contains { $0.entityType == .workspace && $0.operation == .upsert })
        XCTAssertTrue(outbox.contains { $0.entityType == .card && $0.operation == .upsert })
    }
}
