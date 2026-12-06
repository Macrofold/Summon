import XCTest
import AppKit
@testable import Summon

final class PersistenceAndSecurityTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_SecTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    // §13.1 & RP01: Unified SQLite WAL permissions (0700/0600), VACUUM INTO backup, corruption quarantine, and legacy backup recovery
    func testAtomicPersistenceBackupRecoveryAndPermissions() throws {
        let storeDir = tempDir.appendingPathComponent("store", isDirectory: true)
        let persistence = CanvasStorePersistence(baseDirectory: storeDir)

        var snap1 = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
        let pId = snap1.profiles[0].id
        snap1.cards.append(Card(profileId: pId, title: "Surviving Card", segments: [.text("Safe payload")]))
        try persistence.saveSnapshot(snap1)

        // Verify directory permissions (0700) and summon.sqlite permissions (0600)
        let dirAttrs = try FileManager.default.attributesOfItem(atPath: persistence.baseDirectory.path)
        let fileAttrs = try FileManager.default.attributesOfItem(atPath: persistence.databaseFileURL.path)
        XCTAssertEqual((dirAttrs[.posixPermissions] as? NSNumber)?.intValue, 0o700)
        XCTAssertEqual((fileAttrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)

        // Verify VACUUM INTO pre-import backup produces a clean 0600 standalone snapshot
        try persistence.writePreImportBackup()
        XCTAssertTrue(FileManager.default.fileExists(atPath: persistence.preImportBackupFileURL.path))
        let backupAttrs = try FileManager.default.attributesOfItem(atPath: persistence.preImportBackupFileURL.path)
        XCTAssertEqual((backupAttrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)

        // Close and corrupt summon.sqlite -> startup PRAGMA quick_check quarantines it and initializes a clean store
        persistence.closeForQuit()
        try Data("not a valid sqlite database header".utf8).write(to: persistence.databaseFileURL)
        let reopened = CanvasStorePersistence(baseDirectory: storeDir).loadWorkspace()
        XCTAssertTrue(reopened.recoveredFromCorruption)
        XCTAssertNotNil(reopened.loadError)
        let files = try FileManager.default.contentsOfDirectory(atPath: storeDir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("summon.sqlite.corrupt-") })

        // Legacy store.json corruption with valid store.json.bak still recovers cleanly on 1-time import
        let legacyDir = tempDir.appendingPathComponent("legacy_backup_recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        let encodedSnap = try SummonJSONCoding.makeEncoder().encode(snap1)
        try Data("{ corrupted json".utf8).write(to: legacyDir.appendingPathComponent("store.json"))
        try encodedSnap.write(to: legacyDir.appendingPathComponent("store.json.bak"))
        let legacyLoaded = CanvasStorePersistence(baseDirectory: legacyDir).loadSnapshot()
        XCTAssertTrue(legacyLoaded.recoveredFromBackup)
        XCTAssertEqual(legacyLoaded.snapshot.cards.first?.title, "Surviving Card")
    }

    // Security & A39: ImageAssetStore validates formats, strips metadata, deduplicates, blocks traversal, survives source deletion
    func testHardenedImageAssetStore() throws {
        let imageStore = ImageAssetStore(baseDirectory: tempDir)

        // Create a real valid PNG file externally
        let sourceFile = tempDir.appendingPathComponent("external_logo.png")
        let pngData = makeSolidPNGData(width: 64, height: 48)
        try pngData.write(to: sourceFile)

        let assetId1 = try imageStore.importImage(from: sourceFile)
        XCTAssertTrue(ImageAssetStore.isValidAssetId(assetId1))

        // Importing identical content deduplicates to same SHA-256 asset ID
        let assetId2 = try imageStore.importImage(data: pngData)
        XCTAssertEqual(assetId1, assetId2)

        // Delete original source file -> owned copy still renders cleanly (A39)
        try FileManager.default.removeItem(at: sourceFile)
        XCTAssertNotNil(imageStore.thumbnail(for: assetId1, maxPixelSize: 256))

        // Path traversal / malformed IDs strictly rejected
        XCTAssertFalse(ImageAssetStore.isValidAssetId("../store.json"))
        XCTAssertNil(imageStore.assetURL(for: "../store.json"))
        XCTAssertNil(imageStore.thumbnail(for: "../../etc/passwd"))

        // Non-image garbage data strictly rejected
        XCTAssertThrowsError(try imageStore.importImage(data: Data("<svg><script>alert(1)</script></svg>".utf8)))

        // Empty payload fails closed with unreadableFile
        XCTAssertThrowsError(try imageStore.importImage(data: Data())) { error in
            XCTAssertEqual(error as? ImageImportError, .unreadableFile)
        }

        // Truncated/corrupt PNG header fails closed with decodingFailed
        XCTAssertThrowsError(try imageStore.importImage(data: pngData.prefix(16))) { error in
            XCTAssertEqual(error as? ImageImportError, .decodingFailed)
        }

        // Oversized valid PNG (16,385 x 1) triggers pixel-bomb dimension guard before full decode
        let oversizedPNG = makeSolidPNGData(width: ImageAssetStore.maxSourceDimension + 1, height: 1)
        XCTAssertThrowsError(try imageStore.importImage(data: oversizedPNG)) { error in
            if case .imageDimensionsTooLarge(let w, let h) = error as? ImageImportError {
                XCTAssertEqual(w, ImageAssetStore.maxSourceDimension + 1)
                XCTAssertEqual(h, 1)
            } else {
                XCTFail("Expected imageDimensionsTooLarge, got \(error)")
            }
        }

        // Corrupt owned asset file -> graceful nil fallback without crash (A39)
        let assetPath = imageStore.assetURL(for: assetId1)!
        imageStore.evictFromCache(assetId: assetId1)
        try Data("corrupted bytes".utf8).write(to: assetPath)
        XCTAssertNil(imageStore.thumbnail(for: assetId1, maxPixelSize: 256))
    }

    // §13.2 & A40: Pruning unused assets never removes a deduplicated asset still used by another surviving card
    func testAssetPruningPreservesSharedAssets() throws {
        let imageStore = ImageAssetStore(baseDirectory: tempDir)
        let idKeep = try imageStore.importImage(data: makeSolidPNGData(width: 32, height: 32, red: 0.2))
        let idDrop = try imageStore.importImage(data: makeSolidPNGData(width: 32, height: 32, red: 0.8))

        XCTAssertTrue(imageStore.assetExists(idKeep))
        XCTAssertTrue(imageStore.assetExists(idDrop))

        imageStore.pruneUnusedAssets(keeping: [idKeep])
        XCTAssertTrue(imageStore.assetExists(idKeep))
        XCTAssertFalse(imageStore.assetExists(idDrop))
    }

    // Security & A35 & A43: Clipboard HMAC rejects forged internal fragments & handles publication failure honestly
    @MainActor
    func testClipboardHMACIntegrityAndFailureHook() {
        let pb = NSPasteboard(name: NSPasteboard.Name("Summon_TestPB_\(UUID().uuidString)"))
        let service = SystemClipboardService(pasteboard: pb)

        let profileId = UUID()
        let fragment = InternalSnippetFragment(
            profileId: profileId,
            segments: [.text("Hello "), .reference(CardReference(targetCardId: UUID()))]
        )

        XCTAssertTrue(service.publishEditorSelection(plainText: "Hello World", internalFragment: fragment))
        XCTAssertEqual(service.readPlainText(), "Hello World")
        XCTAssertEqual(service.readInternalFragment(), fragment)

        // Forge an unsigned/tampered payload directly onto pasteboard -> must be rejected!
        pb.clearContents()
        let forgedJSON = Data(#"{"payloadBase64":"e30=","macHex":"0000000000000000000000000000000000000000000000000000000000000000"}"#.utf8)
        pb.setData(forgedJSON, forType: SystemClipboardService.internalPasteboardType)
        XCTAssertNil(service.readInternalFragment())

        // Simulated clipboard refusal (A43)
        service.simulatePublicationFailure = true
        XCTAssertFalse(service.publishPlainText("Should not publish"))
    }

    // Unified Storage Plan: Strict 10-char Apple Team ID prefix validation for macOS App Groups
    func testAppGroupIdentifierValidation() {
        XCTAssertTrue(StorageLocationResolver.isValidMacOSAppGroupIdentifier("ABCDE12345.com.summon.shared"))
        XCTAssertTrue(StorageLocationResolver.isValidMacOSAppGroupIdentifier("1234567890.com.summon.shared"))

        // Unsigned / empty prefix / malformed / lowercase must all be rejected cleanly
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier("com.summon.shared"))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier(".com.summon.shared"))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier("ABC.com.summon.shared"))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier("abcde12345.com.summon.shared"))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier("ABCDE12345."))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier(nil))
        XCTAssertFalse(StorageLocationResolver.isValidMacOSAppGroupIdentifier(""))
    }

    // Unified Storage Plan: Safe fallback to Local App Container when unsigned or container is unwritable
    func testResolverFallsBackToLocalWhenUnsignedOrUnwritable() throws {
        let legacyDir = tempDir.appendingPathComponent("legacy", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)

        // 1. Container URL provider returns nil -> clean fallback
        let nilContainerResolved = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "ABCDE12345.com.summon.shared",
            containerURLProvider: { _ in nil },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertEqual(nilContainerResolved.backingKind, .localApplicationSupport)
        XCTAssertEqual(nilContainerResolved.baseDirectory, legacyDir)
        XCTAssertNil(nilContainerResolved.migratedFromLegacyPath)

        // 2. Un-prefixed (unsigned) App Group ID -> clean fallback without even calling containerURLProvider
        let unsignedResolved = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "com.summon.shared",
            containerURLProvider: { _ in
                XCTFail("Should not query containerURL for un-prefixed App Group ID")
                return nil
            },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertEqual(unsignedResolved.backingKind, .localApplicationSupport)

        // 3. Container URL points to read-only (0500) directory -> write-probe fails -> clean fallback
        let readOnlyRoot = tempDir.appendingPathComponent("readonly_group", isDirectory: true)
        let readOnlySubdir = readOnlyRoot.appendingPathComponent("Summon", isDirectory: true)
        try FileManager.default.createDirectory(at: readOnlySubdir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: readOnlySubdir.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: readOnlySubdir.path)
        }

        let unwritableResolved = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "ABCDE12345.com.summon.shared",
            containerURLProvider: { _ in readOnlyRoot },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertEqual(unwritableResolved.backingKind, .localApplicationSupport)
        XCTAssertEqual(unwritableResolved.baseDirectory, legacyDir)
    }

    // Unified Storage Plan: Crash-safe one-time migration of store.json, store.json.bak, and SHA-256 assets
    func testOneTimeLegacyMigrationCopiesStoreBackupAndAssetsWithoutDataLoss() throws {
        let fm = FileManager.default
        let legacyDir = tempDir.appendingPathComponent("legacy_summon", isDirectory: true)
        let groupRoot = tempDir.appendingPathComponent("mock_group_container", isDirectory: true)
        try fm.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: groupRoot, withIntermediateDirectories: true)

        // Seed legacy workspace with an imported PNG asset + two cards in summon.sqlite
        let legacyImages = ImageAssetStore(baseDirectory: legacyDir)
        let assetId = try legacyImages.importImage(data: makeSolidPNGData(width: 40, height: 40, red: 0.35))

        let legacyPersistence = CanvasStorePersistence(baseDirectory: legacyDir)
        var snap1 = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
        let profileId = snap1.profiles[0].id
        snap1.cards.append(Card(profileId: profileId, title: "First Card", segments: [.text("Alpha")]))
        snap1.cards.append(Card(
            profileId: profileId,
            title: "Image Card",
            segments: [.text("Beta")],
            labelMode: .image,
            imageAssetId: assetId
        ))
        try legacyPersistence.saveSnapshot(snap1)
        legacyPersistence.closeForQuit()

        // First resolution into fresh App Group performs one-time migration
        let resolved1 = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "ABCDE12345.com.summon.shared",
            containerURLProvider: { _ in groupRoot },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertEqual(resolved1.backingKind, .sharedAppGroup(groupId: "ABCDE12345.com.summon.shared"))
        XCTAssertEqual(resolved1.migratedFromLegacyPath, legacyDir.path)

        let sharedBase = groupRoot.appendingPathComponent("Summon", isDirectory: true)
        let sharedDBURL = sharedBase.appendingPathComponent("summon.sqlite")
        let sharedAssetURL = sharedBase.appendingPathComponent("assets/\(assetId).png")
        let markerURL = legacyDir.appendingPathComponent(StorageLocationResolver.migrationMarkerFilename)

        XCTAssertTrue(fm.fileExists(atPath: sharedDBURL.path))
        XCTAssertTrue(fm.fileExists(atPath: sharedAssetURL.path))
        XCTAssertTrue(fm.fileExists(atPath: markerURL.path))
        XCTAssertTrue(fm.fileExists(atPath: legacyDir.appendingPathComponent("summon.sqlite").path))

        // Verify strict 0600 permissions on migrated files
        XCTAssertEqual((try fm.attributesOfItem(atPath: sharedDBURL.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual((try fm.attributesOfItem(atPath: sharedAssetURL.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)

        // Verify migrated store decodes cleanly and includes both cards + image
        let sharedPersistence = CanvasStorePersistence(baseDirectory: sharedBase)
        let loaded = sharedPersistence.loadSnapshot()
        XCTAssertEqual(loaded.snapshot.cards.count, 2)
        XCTAssertTrue(ImageAssetStore(baseDirectory: sharedBase).assetExists(assetId))

        // Mutate shared store and re-resolve -> must NOT overwrite newer shared data!
        var snap3 = loaded.snapshot
        snap3.cards.append(Card(profileId: profileId, title: "Post-Migration Card"))
        try sharedPersistence.saveSnapshot(snap3)

        let resolved2 = StorageLocationResolver.resolve(
            appGroupIdentifierOverride: "ABCDE12345.com.summon.shared",
            containerURLProvider: { _ in groupRoot },
            legacyDirectoryOverride: legacyDir
        )
        XCTAssertNil(resolved2.migratedFromLegacyPath)
        XCTAssertEqual(sharedPersistence.loadSnapshot().snapshot.cards.count, 3)
    }

    // Unified Storage Plan: Advisory flock prevents simultaneous App Store + Direct dual writes
    func testSingleInstanceLockBlocksSecondConcurrentHolderAndReleasesCleanly() {
        let lockDir = tempDir.appendingPathComponent("lock_test", isDirectory: true)
        let lock1 = SingleInstanceLock(baseDirectory: lockDir)
        let lock2 = SingleInstanceLock(baseDirectory: lockDir)

        XCTAssertTrue(lock1.tryAcquire())
        XCTAssertTrue(lock1.tryAcquire(), "Re-acquiring an already held lock on the same instance is idempotent")
        XCTAssertFalse(lock2.tryAcquire(), "Second concurrent holder must be blocked while lock1 is active")

        lock1.release()
        XCTAssertTrue(lock2.tryAcquire(), "Lock must become available immediately after first holder releases")
        lock2.release()
    }

    private func makeSolidPNGData(width: Int, height: Int, red: CGFloat = 0.5) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(srgbRed: red, green: 0.4, blue: 0.7, alpha: 0.9).setFill()
        NSBezierPath.fill(NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}
