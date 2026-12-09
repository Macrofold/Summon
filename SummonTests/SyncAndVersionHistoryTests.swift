import XCTest
import AppKit
@testable import Summon

// MARK: - Mock Sync API Client for Deterministic Offline/Online Sync XCTests

private final class MockSyncAPIClient: SyncAPIClientProtocol, @unchecked Sendable {
    private let lock = NSLock()

    var bootstrapResponse: AccountBootstrapResponse
    var devices: [SyncDeviceInfo] = []
    var pushedMutations: [SyncPushWireMutation] = []
    var nextPushResponse: ((_ mutations: [SyncPushWireMutation]) throws -> SyncPushResponse)?
    var queuedPullPages: [SyncPullResponse] = []
    var deleteAccountCalled = false
    var pushErrorToThrow: Error?
    var pullErrorToThrow: Error?

    init(bootstrap: AccountBootstrapResponse) {
        self.bootstrapResponse = bootstrap
    }

    func fetchMe(accessToken: String, deviceId: String) async throws -> AccountBootstrapResponse {
        lock.withLock { bootstrapResponse }
    }

    func registerDevice(accessToken: String, device: SyncDeviceInfo) async throws -> SyncDeviceInfo {
        lock.withLock {
            devices.removeAll { $0.id == device.id }
            devices.append(device)
            return device
        }
    }

    func fetchDevices(accessToken: String, deviceId: String) async throws -> [SyncDeviceInfo] {
        lock.withLock { devices }
    }

    func renameDevice(accessToken: String, deviceId: String, targetDeviceId: String, newName: String) async throws {}
    func revokeDevice(accessToken: String, deviceId: String, targetDeviceId: String) async throws {}
    func revokeOtherDevices(accessToken: String, deviceId: String) async throws {}

    func pushMutations(accessToken: String, deviceId: String, mutations: [SyncPushWireMutation]) async throws -> SyncPushResponse {
        let (err, custom, totalCount) = lock.withLock { () -> (Error?, ((_ mutations: [SyncPushWireMutation]) throws -> SyncPushResponse)?, Int) in
            pushedMutations.append(contentsOf: mutations)
            return (pushErrorToThrow, nextPushResponse, pushedMutations.count)
        }

        if let err { throw err }
        if let custom { return try custom(mutations) }
        return SyncPushResponse(
            results: mutations.map { SyncPushResultItem(mutationId: $0.mutationId, status: .applied, serverRev: $0.baseRev + 1) },
            latestCursor: Int64(totalCount)
        )
    }

    func pullChanges(accessToken: String, deviceId: String, cursor: Int64, limit: Int) async throws -> SyncPullResponse {
        let (err, page) = lock.withLock { () -> (Error?, SyncPullResponse) in
            let nextPage: SyncPullResponse
            if !queuedPullPages.isEmpty {
                nextPage = queuedPullPages.removeFirst()
            } else {
                nextPage = SyncPullResponse(changes: SyncPullChanges(), nextCursor: cursor, hasMore: false)
            }
            return (pullErrorToThrow, nextPage)
        }
        if let err { throw err }
        return page
    }

    func presignAssetUploads(accessToken: String, deviceId: String, items: [(sha256: String, byteSize: Int)]) async throws -> AssetPresignUploadResponse {
        AssetPresignUploadResponse(alreadyExists: items.map(\.sha256), uploadUrls: [])
    }

    func presignAssetDownloads(accessToken: String, deviceId: String, sha256s: [String]) async throws -> AssetPresignDownloadResponse {
        AssetPresignDownloadResponse(downloadUrls: [])
    }

    func uploadBinaryToPresignedURL(_ url: URL, data: Data) async throws {}
    func downloadBinaryFromPresignedURL(_ url: URL) async throws -> Data { Data() }

    func verifyAppleTransaction(accessToken: String, deviceId: String, signedTransactionJWS: String) async throws -> EntitlementState {
        EntitlementState(
            tier: .cloudSync,
            hasLocalPro: true,
            hasCloudSync: true,
            proUnlockedPermanently: false,
            source: .appleIAP,
            status: .active
        )
    }

    func resendVerificationEmail(accessToken: String, deviceId: String) async throws {}

    func deleteAccount(accessToken: String, deviceId: String) async throws {
        lock.withLock { deleteAccountCalled = true }
    }
}

/// Comprehensive automated tests covering:
/// 1. Shared golden conflict & coalescing vectors (`shared/sync-contract/conflict-test-vectors.json`)
/// 2. Version History coalescing, layout exclusion, cycle-safe restore, Smart Trash healing, and image-prune union
/// 3. Summon Free capacity policy (`1` workspace / `15` active cards, empty-workspace replacement, `$29` offline Pro, `summon://billing/refresh`)
/// 4. Mocked-HTTP `SyncCoordinator` Scenarios A–D, offline conflict backups, remote workspace delete preserving local-only cards, Option-B Sync OFF, PKCE/callback parsing
/// 5. Isolated experiments `EXP-SYNC-SQLITE-PERF` and `EXP-SYNC-DIFF-SCALE`
@MainActor
final class SyncAndVersionHistoryTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_SyncTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private var contractVectorsURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("shared/sync-contract/conflict-test-vectors.json")
    }

    // MARK: - 1. Golden Shared Contract Vectors

    func testSharedConflictAndCoalescingGoldenVectors() throws {
        struct VectorFile: Decodable {
            struct MergeVector: Decodable {
                struct ServerCard: Decodable {
                    let id: String
                    let title: String
                    let cardDescription: String
                    let bodyText: String
                    let frameX: Double
                    let frameY: Double
                    let serverRev: Int64
                    let deletedAtMs: Int64?
                    let fieldTimestamps: [String: Int64]
                }
                struct Incoming: Decodable {
                    let baseRev: Int64
                    let clientTimestampMs: Int64
                    let actorDeviceName: String
                    let changedFields: [String]
                    let patch: [String: String]
                }
                struct Expected: Decodable {
                    let status: String
                    let serverRev: Int64
                    let winningTitle: String
                    let winningBodyText: String
                    let winningFrameX: Double
                    let conflictBackupCreated: Bool
                    let conflictBackupBodyText: String?
                    let revived: Bool
                }
                let id: String
                let serverCard: ServerCard
                let incoming: Incoming
                let expected: Expected
            }
            struct CoalesceVector: Decodable {
                let id: String
                let lastKind: String
                let lastDeviceId: String
                let lastCreatedAtMs: Int64
                let lastContentHash: String
                let newDeviceId: String
                let newTimestampMs: Int64
                let newContentHash: String
                let requestedKind: String
                let expectedAction: String
            }
            let mergeVectors: [MergeVector]
            let coalescingVectors: [CoalesceVector]
        }

        let data = try Data(contentsOf: contractVectorsURL)
        let suite = try JSONDecoder().decode(VectorFile.self, from: data)
        XCTAssertGreaterThanOrEqual(suite.mergeVectors.count, 5)
        XCTAssertGreaterThanOrEqual(suite.coalescingVectors.count, 5)

        let profileId = UUID()
        for vec in suite.mergeVectors {
            let cardId = try XCTUnwrap(UUID(uuidString: vec.serverCard.id))
            let serverCard = Card(
                id: cardId,
                profileId: profileId,
                title: vec.serverCard.title,
                cardDescription: vec.serverCard.cardDescription,
                segments: [.text(vec.serverCard.bodyText)],
                frame: StoredRect(x: vec.serverCard.frameX, y: vec.serverCard.frameY, width: 240, height: 144)
            )
            var incomingCard = serverCard
            if let newBody = vec.incoming.patch["bodyText"] {
                incomingCard.segments = [.text(newBody)]
            }
            if let newTitle = vec.incoming.patch["title"] {
                incomingCard.title = newTitle
            }
            let changed = vec.incoming.changedFields.compactMap(CardFieldGroup.init(rawValue:))

            let outcome = SyncConflictResolver.mergeCard(
                server: CardMergeInput(
                    card: serverCard,
                    serverRev: vec.serverCard.serverRev,
                    deletedAtMs: vec.serverCard.deletedAtMs,
                    fieldTimestampsMs: vec.serverCard.fieldTimestamps
                ),
                incoming: IncomingCardMutation(
                    baseRev: vec.incoming.baseRev,
                    clientTimestampMs: vec.incoming.clientTimestampMs,
                    actorDeviceId: "DEV-TEST",
                    actorDeviceName: vec.incoming.actorDeviceName,
                    changedFields: changed,
                    incomingCard: incomingCard
                )
            )

            XCTAssertEqual(outcome.status.rawValue, vec.expected.status, "Vector \(vec.id)")
            XCTAssertEqual(outcome.newServerRev, vec.expected.serverRev, "Vector \(vec.id)")
            XCTAssertEqual(outcome.winningCard.title, vec.expected.winningTitle, "Vector \(vec.id)")
            XCTAssertEqual(outcome.winningCard.literalTextRuns.joined(), vec.expected.winningBodyText, "Vector \(vec.id)")
            XCTAssertEqual(outcome.winningCard.frame.x, vec.expected.winningFrameX, "Vector \(vec.id)")
            XCTAssertEqual(outcome.conflictBackup != nil, vec.expected.conflictBackupCreated, "Vector \(vec.id)")
            XCTAssertEqual(outcome.revived, vec.expected.revived, "Vector \(vec.id)")
            if let expectedBackupBody = vec.expected.conflictBackupBodyText {
                let actualBackupBody = outcome.conflictBackup?.snapshot.segments.compactMap { seg -> String? in
                    if case .text(let s) = seg { return s } else { return nil }
                }.joined()
                XCTAssertEqual(actualBackupBody, expectedBackupBody, "Vector \(vec.id)")
            }
        }

        for vec in suite.coalescingVectors {
            let action = VersionHistoryRecorder.decideAction(
                lastRevision: (
                    kind: RevisionKind(rawValue: vec.lastKind)!,
                    deviceId: vec.lastDeviceId,
                    createdAtMs: vec.lastCreatedAtMs,
                    contentHash: vec.lastContentHash
                ),
                newDeviceId: vec.newDeviceId,
                newTimestampMs: vec.newTimestampMs,
                newContentHash: vec.newContentHash,
                requestedKind: RevisionKind(rawValue: vec.requestedKind)!
            )
            XCTAssertEqual(action.rawValue, vec.expectedAction, "Coalesce vector \(vec.id)")
        }
    }

    // MARK: - 2. Version History, Layout Exclusion, Cycle Guard, Trash Healing & Image Union Safety

    func testVersionHistoryRestoreCycleGuardTrashHealingAndAssetRetention() throws {
        let storeDir = tempDir.appendingPathComponent("history_trash", isDirectory: true)
        let persistence = CanvasStorePersistence(baseDirectory: storeDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        // Create child & parent snippet cards + attach PNG label image to child
        let child = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: child.id, rawInput: "Tone Guidelines")
        store.updateCardSegments(cardId: child.id, segments: [.text("Be concise.")])
        let pngId = try store.imageStore.importImage(data: makeSolidPNGData())
        store.setCardImageAsset(cardId: child.id, assetId: pngId)
        _ = store.flushPendingSave()

        let parent = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: parent.id, rawInput: "System Prompt")
        store.updateCardSegments(cardId: parent.id, segments: [.text("Follow "), .reference(CardReference(targetCardId: child.id))])
        let baselineRev = try XCTUnwrap(store.sealCardRevision(for: store.card(by: parent.id)!, kind: .named, label: "v1 Baseline", nowMs: 1_000_000))
        _ = store.flushPendingSave()

        // Dragging card frame must NOT create a new version history revision!
        let revsBeforeDrag = persistence.fetchRevisions(for: parent.id).count
        store.commitCardFrame(cardId: parent.id, frame: CGRect(x: 400, y: 300, width: 260, height: 160))
        _ = store.flushPendingSave()
        XCTAssertEqual(persistence.fetchRevisions(for: parent.id).count, revsBeforeDrag)

        // Remove @child reference from parent, then delete child into 30-day Trash
        store.updateCardSegments(cardId: parent.id, segments: [.text("Standalone prompt")])
        _ = store.sealCardRevision(for: store.card(by: parent.id)!, kind: .auto, nowMs: 1_200_000)
        _ = store.deleteCard(cardId: child.id)
        _ = store.flushPendingSave()

        // CRITICAL BUG CHECK: Child's PNG MUST still be referenced by Trash + History union (never prematurely pruned!)
        let referencedUnion = persistence.allReferencedImageAssetIds()
        XCTAssertTrue(referencedUnion.contains(pngId), "Asset in Trash/History must stay protected from pruning")
        store.imageStore.pruneUnusedAssets(keeping: referencedUnion)
        XCTAssertTrue(store.imageStore.assetExists(pngId))

        // Restore parent to v1 Baseline -> preserves parent's new (400, 300) frame, creates pre_restore snapshot, AND surfaces Smart Trash Healing for @Tone Guidelines!
        let restoreOutcome = store.restoreRevision(baselineRev)
        switch restoreOutcome {
        case .restored(_, let trashedRefs):
            XCTAssertEqual(trashedRefs.map(\.id), [child.id])
            // 1-click restore from Trash heals @ reference automatically!
            XCTAssertTrue(store.restoreTrashItem(trashedRefs[0]))
            XCTAssertNotNil(store.card(by: child.id))
        default:
            XCTFail("Expected restore with Smart Trash healing, got \(restoreOutcome)")
        }
        XCTAssertEqual(store.card(by: parent.id)?.frame.x, 400, "Restoring content must preserve spatial layout")

        // Cycle-guard test: create a revision on child referencing parent while parent references child -> restore must block cycle!
        var cyclicSnap = CardRevisionSnapshot(card: store.card(by: child.id)!)
        cyclicSnap.segments = [.reference(CardReference(targetCardId: parent.id))]
        let cyclicRev = CardRevisionRecord(
            cardId: child.id,
            profileId: child.profileId,
            actorDeviceId: "DEV",
            actorDeviceName: "Mac",
            revisionKind: .auto,
            summary: "Cyclic",
            contentHash: VersionHistoryRecorder.contentHash(for: cyclicSnap),
            snapshot: cyclicSnap
        )
        if case .blockedByCycle = store.restoreRevision(cyclicRev, stripCyclicReferences: false) {
            // Expected!
        } else {
            XCTFail("Cycle-guard must block restoring a circular @ reference")
        }
    }

    // MARK: - 3. Summon Free Capacity Policy (1 Workspace / 15 Cards), Golden Vectors & Offline Pro Durability

    func testSummonFreePlanCapacityPolicyOfflineProAndSignOutReset() throws {
        // 1. Cross-platform parity against shared/sync-contract/plan-capacity-vectors.json
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let vectorsURL = repoRoot
            .appendingPathComponent("shared/sync-contract/plan-capacity-vectors.json")
        let vectorsData = try Data(contentsOf: vectorsURL)
        struct CapacityVector: Decodable {
            let id: String
            let hasLocalPro: Bool
            let enforcePlanLimits: Bool
            let activeWorkspaces: Int
            let activeCards: Int
            let addWorkspaces: Int
            let addCards: Int
            let expectedViolation: String?
        }
        struct ReplacementVector: Decodable {
            let id: String
            let profileCount: Int
            let activeCardCount: Int
            let zoneCount: Int
            let expectedReplaceable: Bool
        }
        struct VectorFile: Decodable {
            let capacityVectors: [CapacityVector]
            let emptyDefaultReplacementVectors: [ReplacementVector]
        }
        let vectorFile = try JSONDecoder().decode(VectorFile.self, from: vectorsData)
        for v in vectorFile.capacityVectors {
            let result = PlanCapacityPolicy.evaluate(
                hasLocalPro: v.hasLocalPro,
                enforcePlanLimits: v.enforcePlanLimits,
                activeWorkspaces: v.activeWorkspaces,
                activeCards: v.activeCards,
                addWorkspaces: v.addWorkspaces,
                addCards: v.addCards
            )
            let actualKind: String? = switch result {
            case .workspaces: "workspaces"
            case .cards: "cards"
            case nil: nil
            }
            XCTAssertEqual(actualKind, v.expectedViolation, "Vector failed: \(v.id)")
        }
        for r in vectorFile.emptyDefaultReplacementVectors {
            XCTAssertEqual(
                PlanCapacityPolicy.shouldReplaceEmptySingleWorkspace(
                    profileCount: r.profileCount,
                    activeCardCount: r.activeCardCount,
                    zoneCount: r.zoneCount
                ),
                r.expectedReplaceable,
                "Replacement vector failed: \(r.id)"
            )
        }

        // 2. Empty single default workspace replacement on 1-workspace import (<= 15 cards succeeds, 16 blocked)
        let starterDir = tempDir.appendingPathComponent("free_starter_import", isDirectory: true)
        let starterStore = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: starterDir),
            clipboard: MockClipboard(),
            enforcePlanLimits: true,
            startSyncObservers: false
        )
        starterStore.autosaveDebounceNanoseconds = 0
        let starterProfile = Profile(name: "Starter Prompts", creationOrder: 0)
        let starterCards10 = (0..<10).map { i in Card(profileId: starterProfile.id, title: "Starter \(i)") }
        let starterEnvelope10 = SummonExportEnvelope(
            exportScope: "profile",
            exportedAt: Date(),
            sourcePlatform: "macos",
            sanitized: false,
            profiles: [starterProfile],
            cards: starterCards10,
            appearance: nil,
            customThemes: [],
            embeddedAssets: [:]
        )
        let starterData10 = try SummonJSONCoding.makeEncoder().encode(starterEnvelope10)
        let starterPayload10 = try WorkspaceExchangeService.inspectImportData(starterData10)
        XCTAssertNil(starterStore.importPlanLimitViolation(for: starterPayload10, mode: .importAsNewProfiles))
        let starterCommit = try starterStore.commitValidatedImport(
            starterPayload10,
            options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: false, applyImportedActiveTheme: false)
        )
        XCTAssertEqual(starterCommit.importedCardCount, 10)
        XCTAssertEqual(starterStore.profiles.count, 1, "Empty default workspace should be replaced cleanly in place")
        XCTAssertEqual(starterStore.profiles[0].name, "Starter Prompts")

        // 3. Summon Free enforces 1 workspace / 15 cards across all card types
        let storeDir = tempDir.appendingPathComponent("free_caps", isDirectory: true)
        let store = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: storeDir),
            clipboard: MockClipboard(),
            enforcePlanLimits: true,
            startSyncObservers: false
        )
        store.autosaveDebounceNanoseconds = 0

        // Free allows 1 workspace total (Personal), blocks #2 immediately
        XCTAssertEqual(store.createProfile(named: "Work"), .failure(.planLimitReached(limit: 1)))
        XCTAssertEqual(store.activePlanLimitPrompt, .workspaces(limit: 1))

        // Free allows 15 cards total (Snippet, Terminal, Browser all unrestricted within the 15-card cap), blocks #16
        let cardTypes: [CardType] = [.snippet, .terminal, .browser]
        for idx in 0..<15 {
            if case .failure(let err) = store.tryCreateCard(ofType: cardTypes[idx % 3], openInEditor: false) {
                XCTFail("Expected card \(idx + 1) within 15-card cap to succeed, got \(err)")
            }
        }
        if case .failure(let err) = store.tryCreateCard(ofType: .snippet, openInEditor: false) {
            XCTAssertEqual(err.kind, .cards(limit: 15))
        } else {
            XCTFail("Expected 16th card to be blocked on Summon Free")
        }

        // 4. $29 Summon Pro permanently unlocks unlimited local workspaces/cards offline WITHOUT enabling Cloud Sync!
        store.applyBootstrapResponse(AccountBootstrapResponse(
            user: AccountUserProfile(id: "USER-PRO", email: "pro@example.com", emailVerified: true, displayName: "Pro"),
            entitlement: EntitlementState(proUnlockedPermanently: true, source: .stripe, status: .inactive)
        ))
        XCTAssertEqual(store.accountUIState, .localProOnly)
        XCTAssertTrue(store.syncMetadata.entitlement.hasLocalPro)
        XCTAssertFalse(store.syncMetadata.entitlement.hasCloudSync)
        XCTAssertFalse(store.canRunCloudSync, "$29 Summon Pro must stay strictly orthogonal to Cloud Sync")
        XCTAssertNil(store.activePlanLimitPrompt)
        XCTAssertNotNil(try? store.createProfile(named: "Work").get())
        if case .failure(let err) = store.tryCreateCard(ofType: .snippet, openInEditor: false) {
            XCTFail("Summon Pro should allow unlimited cards, failed with \(err)")
        }
        XCTAssertTrue(store.flushPendingSave())

        // Reopen offline from summon.sqlite WITH a stored session -> cached_pro_unlocked persists AND
        // AccountUIState hydrates immediately to `.localProOnly` without needing network reachability!
        let offlineSession = InMemorySessionStore(initial: StoredAuthSession(
            accessToken: "offline-jwt",
            refreshToken: "offline-refresh",
            expiresAt: Date().addingTimeInterval(3600)
        ))
        let offlineCoordinator = SyncCoordinator(
            apiClient: MockSyncAPIClient(bootstrap: AccountBootstrapResponse(
                user: AccountUserProfile(id: "USER-PRO", email: "pro@example.com", emailVerified: true, displayName: "Pro"),
                entitlement: EntitlementState(proUnlockedPermanently: true, source: .stripe, status: .inactive)
            )),
            authManager: AuthSessionManager(tokenStore: offlineSession)
        )
        let reopenedOffline = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: storeDir),
            clipboard: MockClipboard(),
            syncCoordinator: offlineCoordinator,
            enforcePlanLimits: true,
            startSyncObservers: false
        )
        reopenedOffline.autosaveDebounceNanoseconds = 0
        XCTAssertTrue(reopenedOffline.syncMetadata.entitlement.proUnlockedPermanently)
        XCTAssertTrue(reopenedOffline.syncMetadata.entitlement.hasLocalPro)
        XCTAssertEqual(reopenedOffline.syncMetadata.entitlement.tier, .pro)
        XCTAssertEqual(reopenedOffline.accountUIState, .localProOnly)
        XCTAssertNotNil(try? reopenedOffline.createProfile(named: "Offline Third").get())

        // Expired Cloud Sync persisted to SQLite must derive `.free` on offline cold boot (never stale `.cloudSync`).
        let expiredDir = tempDir.appendingPathComponent("expired_offline_boot", isDirectory: true)
        let expiredStore = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: expiredDir),
            clipboard: MockClipboard(),
            enforcePlanLimits: true,
            startSyncObservers: false
        )
        expiredStore.autosaveDebounceNanoseconds = 0
        expiredStore.applyUpdatedEntitlement(EntitlementState(
            tier: .cloudSync,
            hasLocalPro: true,
            hasCloudSync: true,
            proUnlockedPermanently: false,
            source: .stripe,
            status: .active,
            billingInterval: .monthly,
            currentPeriodEnd: Date().addingTimeInterval(-3600)
        ))
        XCTAssertTrue(expiredStore.flushPendingSave())
        let reloadedExpired = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: expiredDir),
            clipboard: MockClipboard(),
            enforcePlanLimits: true,
            startSyncObservers: false
        )
        XCTAssertEqual(reloadedExpired.syncMetadata.entitlement.tier, .free)
        XCTAssertFalse(reloadedExpired.syncMetadata.entitlement.hasCloudSync)
        XCTAssertFalse(reloadedExpired.syncMetadata.entitlement.hasLocalPro)

        // Lapsing Cloud Sync preserves $29 Pro permanently; signing out clears cached_pro_unlocked while keeping data editable!
        reopenedOffline.markSyncPausedFreeOrLapsed()
        XCTAssertTrue(reopenedOffline.syncMetadata.entitlement.hasLocalPro)
        XCTAssertEqual(reopenedOffline.accountUIState, .localProOnly)

        reopenedOffline.clearSignedInSessionUIState(keepLocalData: true)
        XCTAssertFalse(reopenedOffline.syncMetadata.entitlement.proUnlockedPermanently)
        XCTAssertFalse(reopenedOffline.syncMetadata.entitlement.hasLocalPro)
        XCTAssertEqual(reopenedOffline.totalCardCount, 16)
        let firstId = reopenedOffline.cardsById.keys.first!
        reopenedOffline.updateCardTitle(cardId: firstId, rawInput: "Still Editable After Sign Out")
        XCTAssertEqual(reopenedOffline.card(by: firstId)?.title, "Still Editable After Sign Out")
        XCTAssertEqual(reopenedOffline.createProfile(named: "Blocked After Sign Out"), .failure(.planLimitReached(limit: 1)))
    }

    // MARK: - 4. Mocked-HTTP End-to-End SyncCoordinator (Scenarios A–D, Option-B, Remote Delete, Auth)

    func testMockedHTTPSyncScenariosOptionBRemoteDeleteAndRevocation() async throws {
        let storeDir = tempDir.appendingPathComponent("sync_e2e", isDirectory: true)
        let tokenStore = InMemorySessionStore(initial: StoredAuthSession(
            accessToken: "mock-jwt",
            refreshToken: "mock-refresh",
            expiresAt: Date().addingTimeInterval(3600)
        ))
        let cloudSyncEntitlement = EntitlementState(
            source: .stripe,
            status: .active,
            billingInterval: .annual,
            currentPeriodEnd: Date().addingTimeInterval(86_400 * 365)
        )
        let mockAPI = MockSyncAPIClient(bootstrap: AccountBootstrapResponse(
            user: AccountUserProfile(id: "USER-1", email: "alex@getsummon.app", emailVerified: true, displayName: "Alex"),
            identities: [LinkedAuthIdentity(provider: "google-oauth2", providerSub: "google|1", email: "alex@getsummon.app")],
            entitlement: cloudSyncEntitlement,
            cloudWorkspaceCount: 0,
            cloudCardCount: 0,
            latestCursor: 0
        ))
        let auth = AuthSessionManager(tokenStore: tokenStore)
        let coordinator = SyncCoordinator(apiClient: mockAPI, authManager: auth)
        let store = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: storeDir),
            clipboard: MockClipboard(),
            syncCoordinator: coordinator,
            enforcePlanLimits: false,
            startSyncObservers: false
        )
        store.autosaveDebounceNanoseconds = 0

        // Seed local card & run Scenario A (first computer empty cloud -> uploads local workspace + card!)
        let card = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: card.id, rawInput: "Prompt Alpha")
        _ = store.flushPendingSave()

        await coordinator.bootstrapAccountAndSync(triggerFirstSignInChecks: true)
        XCTAssertEqual(store.accountUIState, .activeCloudSync)
        XCTAssertEqual(store.syncMetadata.ownerUserId, "USER-1")
        XCTAssertTrue(mockAPI.pushedMutations.contains { $0.entityType == .card && $0.entityId == card.id.uuidString })

        // Verify summon://billing/refresh deep link refreshes entitlement + sets confirmation toast
        await coordinator.handleBillingRefreshDeepLink(openSettingsAccountTab: { nil })
        XCTAssertEqual(store.billingToastMessage, "Summon Cloud Sync active")

        // Option-B Sync-OFF (Default: Keep Cloud Copy & Duplicate Local-Only)
        store.requestToggleCardSync(cardId: card.id, enabled: false)
        XCTAssertNotNil(store.pendingSyncOffTarget)
        store.confirmSyncOffChoice(.keepCloudAndDuplicateLocal)
        let localDup = try XCTUnwrap(store.cardsById.values.first { $0.title == "Prompt Alpha (Local)" })
        XCTAssertFalse(store.isCardSyncEnabled(localDup.id))
        XCTAssertTrue(store.isCardSyncEnabled(card.id), "Original cloud card stays synced")

        // Remote workspace delete arriving when workspace contains a Local-Only card MUST preserve the Local-Only card!
        let wsDeletePull = SyncPullResponse(
            changes: SyncPullChanges(
                workspaces: [PulledWorkspaceDelta(profile: store.activeProfile, serverRev: 5, deletedAtMs: SummonSQLiteStore.nowMs())]
            ),
            nextCursor: 99,
            hasMore: false
        )
        mockAPI.queuedPullPages.append(wsDeletePull)
        await coordinator.syncNow()
        XCTAssertNotNil(store.card(by: localDup.id), "Local-only card must survive remote workspace delete")
        XCTAssertNil(store.card(by: card.id), "Synced card moved to Trash on remote workspace delete")
        XCTAssertFalse(store.isProfileSyncEnabled(store.activeProfileId))

        // Session revoked (401 SESSION_REVOKED) transitions cleanly to .sessionExpired keeping local data intact
        mockAPI.pullErrorToThrow = SyncAPIError.unauthorized(code: "SESSION_REVOKED", message: "Revoked")
        await coordinator.syncNow()
        XCTAssertEqual(store.accountUIState, .sessionExpired)
        XCTAssertNotNil(store.card(by: localDup.id))

        // Verify PKCE + pre-hijacking `account_link_required` callback parser
        let pkce = AuthSessionManager.generatePKCEPair()
        XCTAssertGreaterThanOrEqual(pkce.verifier.count, 43)
        XCTAssertThrowsError(try auth.parseCallbackCode(
            from: URL(string: "summon://auth/callback?error=account_link_required&email=alex@example.com&existing_provider=Password")!,
            expectedState: "abc"
        ))
    }

    func testWireContractFlatPullDecodingOutboxOrderingAssetVerificationAndAccountDeletionReset() throws {
        // 1. Verify SyncAPIClient normalizes baseURL so `/v1/` is NEVER stripped by relative URL resolution.
        let client = SyncAPIClient(baseURL: URL(string: "https://api.getsummon.app/v1")!)
        let resolvedMe = URL(string: "me", relativeTo: client.baseURL)?.absoluteString
        XCTAssertEqual(resolvedMe, "https://api.getsummon.app/v1/me")

        // 2. Verify Swift decodes the exact flat JSON emitted by `backend/src/sync/pullHandler.ts` & `accountHandler.ts`.
        let wsId = UUID()
        let cardId = UUID()
        let revId = UUID()
        let nowIso = "2026-11-29T12:00:00Z"
        let backendPullJSON = """
        {
          "changes": {
            "workspaces": [{
              "id": "\(wsId.uuidString)",
              "name": "Engineering",
              "createdAt": "\(nowIso)",
              "creationOrder": 0,
              "masterListFrame": { "x": 920, "y": 48, "width": 320, "height": 520 },
              "masterListScrollOffset": 0,
              "serverRev": 2,
              "fieldTimestamps": { "name": 1700000000000 },
              "deletedAt": null
            }],
            "cards": [{
              "id": "\(cardId.uuidString)",
              "profileId": "\(wsId.uuidString)",
              "cardType": "snippet",
              "title": "System Prompt",
              "cardDescription": "",
              "segments": [{ "type": "text", "text": "Hello from cloud" }],
              "labelMode": "text",
              "showTitleOnCard": true,
              "terminalDirectory": "",
              "terminalCommand": "",
              "showMiniTerminalOnCard": false,
              "browserURL": "https://google.com",
              "backgroundColorHex": "#2B2F3A",
              "foregroundColorHex": "#FFFFFF",
              "isDedicatedVisible": true,
              "hasBeenDisplayedOnCanvas": true,
              "frame": { "x": 40, "y": 40, "width": 240, "height": 144 },
              "zIndex": 1,
              "createdAt": "\(nowIso)",
              "updatedAt": "\(nowIso)",
              "serverRev": 3,
              "fieldTimestamps": { "title": 1700000000000 },
              "deletedAt": null
            }],
            "customThemes": [],
            "preferences": {
              "ergonomics": {},
              "activeAppearance": {},
              "shortcutsByOS": {},
              "serverRev": 1
            },
            "revisions": [{
              "id": "\(revId.uuidString)",
              "cardId": "\(cardId.uuidString)",
              "profileId": "\(wsId.uuidString)",
              "actorDeviceId": null,
              "actorDeviceName": "Studio PC",
              "revisionKind": "conflict_backup",
              "label": "Conflict backup",
              "isPinned": false,
              "summary": "Offline conflict",
              "contentHash": "\(String(repeating: "a", count: 64))",
              "snapshot": {
                "cardType": "snippet",
                "title": "System Prompt",
                "cardDescription": "",
                "segments": [{ "type": "text", "text": "Competing text" }],
                "labelMode": "text",
                "showTitleOnCard": true,
                "backgroundColorHex": "#2B2F3A",
                "foregroundColorHex": "#FFFFFF",
                "terminalDirectory": "",
                "terminalCommand": "",
                "showMiniTerminalOnCard": false,
                "browserURL": "https://google.com"
              },
              "createdAt": "\(nowIso)"
            }],
            "trash": [{
              "id": "\(cardId.uuidString)",
              "itemType": "workspace",
              "profileId": "\(wsId.uuidString)",
              "title": "Old Space",
              "cardType": null,
              "deletedByDevice": "MacBook",
              "deletedAt": "\(nowIso)",
              "expiresAt": "2026-12-29T12:00:00Z"
            }]
          },
          "nextCursor": 42,
          "hasMore": false
        }
        """
        let decodedPull = try SummonJSONCoding.makeDecoder().decode(SyncPullResponse.self, from: Data(backendPullJSON.utf8))
        XCTAssertEqual(decodedPull.nextCursor, 42)
        XCTAssertEqual(decodedPull.changes.workspaces.first?.profile.id, wsId)
        XCTAssertEqual(decodedPull.changes.workspaces.first?.serverRev, 2)
        XCTAssertEqual(decodedPull.changes.cards.first?.card.id, cardId)
        XCTAssertEqual(decodedPull.changes.cards.first?.serverRev, 3)
        XCTAssertEqual(decodedPull.changes.revisions.first?.actorDeviceName, "Studio PC")
        XCTAssertEqual(decodedPull.changes.trash.first?.itemType, .profile)

        // 3. Verify outbox coalescing NEVER reorders `upsert -> delete -> upsert` across an intervening delete.
        let outboxDir = tempDir.appendingPathComponent("outbox_order", isDirectory: true)
        let dbStore = try SummonSQLiteStore(fileURL: outboxDir.appendingPathComponent("summon.sqlite"))
        var b1 = SQLiteWriteBatch()
        b1.enqueueOutbox = [
            SyncOutboxRecord(entityType: .card, entityId: cardId.uuidString, operation: .upsert, changedFields: ["title"], payloadJSON: "{\"title\":\"v1\"}", baseRev: 1, clientTimestampMs: 1000),
            SyncOutboxRecord(entityType: .card, entityId: cardId.uuidString, operation: .delete, changedFields: ["deleted"], payloadJSON: "{}", baseRev: 1, clientTimestampMs: 2000),
            SyncOutboxRecord(entityType: .card, entityId: cardId.uuidString, operation: .upsert, changedFields: ["title"], payloadJSON: "{\"title\":\"restored\"}", baseRev: 1, clientTimestampMs: 3000)
        ]
        try dbStore.applyBatch(b1)
        let queued = try dbStore.fetchReadyOutboxRecords()
        XCTAssertEqual(queued.map(\.operation), [.upsert, .delete, .upsert], "Restore upsert must stay ordered AFTER delete")
        dbStore.closeAndCheckpoint()

        // 4. Verify ImageAssetStore.storeDownloadedAsset enforces exact SHA-256 integrity without hash drift.
        let assetDir = tempDir.appendingPathComponent("asset_verify", isDirectory: true)
        let imgStore = ImageAssetStore(baseDirectory: assetDir)
        let pngData = makeSolidPNGData()
        let importedId = try imgStore.importImage(data: pngData)
        let exactBytes = try Data(contentsOf: XCTUnwrap(imgStore.assetURL(for: importedId)))
        let secondStore = ImageAssetStore(baseDirectory: tempDir.appendingPathComponent("asset_verify_2", isDirectory: true))
        try secondStore.storeDownloadedAsset(data: exactBytes, expectedAssetId: importedId)
        XCTAssertTrue(secondStore.assetExists(importedId))
        XCTAssertThrowsError(try secondStore.storeDownloadedAsset(data: exactBytes, expectedAssetId: String(repeating: "f", count: 64)))

        // 5. Verify account deletion clears owner_user_id to NULL and resets stale serverRev on kept local cards.
        let delDir = tempDir.appendingPathComponent("delete_owner_reset", isDirectory: true)
        let delPersistence = CanvasStorePersistence(baseDirectory: delDir)
        let delStore = CanvasStore(persistence: delPersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        delStore.autosaveDebounceNanoseconds = 0
        delStore.bindOwnerUserId("USER-TO-DELETE")
        let keptCard = delStore.createCard(ofType: .snippet, openInEditor: false)
        let ackMutation = SyncOutboxRecord(entityType: .card, entityId: keptCard.id.uuidString, operation: .upsert, changedFields: ["title"], payloadJSON: "{}", baseRev: 0)
        delStore.applyPushAcknowledgments(
            batch: [ackMutation],
            results: [SyncPushResultItem(mutationId: ackMutation.mutationId, status: .applied, serverRev: 5)]
        )
        XCTAssertEqual(delStore.cardSyncMeta[keptCard.id]?.serverRev, 5)
        XCTAssertTrue(delStore.flushPendingSave())
        delStore.handleCompletedAccountDeletion(wipeLocalData: false)
        XCTAssertEqual(delStore.cardSyncMeta[keptCard.id]?.serverRev, 0, "Kept cards must reset serverRev to 0 on account deletion")
        XCTAssertTrue(delStore.flushPendingSave(checkpointForQuit: true))
        delPersistence.closeForQuit()

        let reloaded = CanvasStorePersistence(baseDirectory: delDir).loadWorkspace()
        XCTAssertNil(reloaded.syncMetadata.ownerUserId, "owner_user_id must clear to NULL after account deletion")

        // 6. Verify fresh cloud pull replaces untouched default "Personal" placeholder without "(Cloud)" suffix.
        let hydrateDir = tempDir.appendingPathComponent("clean_hydrate", isDirectory: true)
        let hydratePersistence = CanvasStorePersistence(baseDirectory: hydrateDir)
        let hydrateStore = CanvasStore(persistence: hydratePersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        hydrateStore.autosaveDebounceNanoseconds = 0
        let cloudWs = Profile(id: UUID(), name: "Personal", creationOrder: 0)
        let cloudCard = Card(profileId: cloudWs.id, title: "Cloud Note", segments: [.text("from cloud")])
        hydrateStore.applyRemotePullChanges(
            SyncPullChanges(
                workspaces: [PulledWorkspaceDelta(profile: cloudWs, serverRev: 1)],
                cards: [PulledCardDelta(card: cloudCard, serverRev: 1)],
                customThemes: [],
                preferences: nil,
                revisions: [],
                trash: []
            ),
            nextCursor: 10
        )
        XCTAssertEqual(hydrateStore.profiles.map(\.name), ["Personal"], "Untouched placeholder should be replaced cleanly without '(Cloud)' suffix")
        XCTAssertEqual(hydrateStore.activeProfileId, cloudWs.id)
        XCTAssertEqual(hydrateStore.cardsById[cloudCard.id]?.title, "Cloud Note")

        // 7. Verify turning Sync OFF on an offline unpushed card cancels its queued outbox mutation.
        let offlineDir = tempDir.appendingPathComponent("offline_sync_off", isDirectory: true)
        let offlinePersistence = CanvasStorePersistence(baseDirectory: offlineDir)
        let offlineStore = CanvasStore(persistence: offlinePersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        offlineStore.autosaveDebounceNanoseconds = 0
        offlineStore.signedInUser = AccountUserProfile(
            id: "USER-OFFLINE",
            email: "offline@example.com",
            emailVerified: true,
            displayName: "Offline"
        )
        offlineStore.syncMetadata.entitlement = EntitlementState(
            source: .stripe,
            status: .active,
            currentPeriodEnd: Date().addingTimeInterval(86_400 * 30)
        )
        offlineStore.accountUIState = .activeCloudSync
        offlineStore.bindOwnerUserId("USER-OFFLINE")
        let offlineCard = offlineStore.createCard(ofType: .snippet, openInEditor: false)
        XCTAssertTrue(offlineStore.flushPendingSave())
        XCTAssertFalse(offlinePersistence.fetchReadyOutboxRecords().isEmpty)
        offlineStore.requestToggleCardSync(cardId: offlineCard.id, enabled: false)
        XCTAssertTrue(offlineStore.flushPendingSave())
        let remainingCardOutbox = offlinePersistence.fetchReadyOutboxRecords().filter {
            $0.entityType == .card && $0.entityId == offlineCard.id.uuidString
        }
        XCTAssertTrue(remainingCardOutbox.isEmpty, "Unpushed card outbox mutation must be deleted when toggled to Local Only")

        // 8. Verify SyncPushWireMutation JSON encoding preserves numeric 0/1/floats without NSNumber->Bool corruption.
        let wireMut = SyncPushWireMutation(
            mutationId: UUID().uuidString,
            entityType: .card,
            entityId: cardId.uuidString,
            operation: .upsert,
            baseRev: 0,
            clientTimestamp: "2026-11-30T12:00:00Z",
            changedFields: ["frame"],
            payloadJSON: #"{"zIndex":0,"creationOrder":1,"opacity":1.0,"isDedicatedVisible":true,"showTitleOnCard":false}"#
        )
        let encodedWire = try SummonJSONCoding.makeEncoder().encode(wireMut)
        let encodedText = String(decoding: encodedWire, as: UTF8.self)
        XCTAssertTrue(encodedText.contains("\"zIndex\":0"), "Numeric 0 must stay 0, never boolean false: \(encodedText)")
        XCTAssertTrue(encodedText.contains("\"creationOrder\":1"), "Numeric 1 must stay 1, never boolean true: \(encodedText)")
        XCTAssertTrue(encodedText.contains("\"isDedicatedVisible\":true"))
        XCTAssertTrue(encodedText.contains("\"showTitleOnCard\":false"))

        // 9. Verify ergonomics preferences apply even when opt-in syncActiveAppearance is OFF,
        // and deleting the active custom theme falls back to its base built-in theme.
        let prefDir = tempDir.appendingPathComponent("prefs_and_theme_fallback", isDirectory: true)
        let prefPersistence = CanvasStorePersistence(baseDirectory: prefDir)
        let prefStore = CanvasStore(persistence: prefPersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        prefStore.autosaveDebounceNanoseconds = 0
        let customTheme = CustomTheme(
            id: "custom-nord-copy",
            name: "My Nord",
            baseThemeId: ThemeCatalog.nord.id,
            surfaceEffect: .frostedGlass,
            backdropBlurStyle: AppSettings.defaultBackdropBlurStyle,
            backdropBlurIntensity: 0.4,
            backdropTintLight: 0.2,
            backdropTintDark: 0.3,
            runningGlowColorHex: "#3B82F6",
            overrides: ThemeOverrides()
        )
        prefStore.applyRemotePullChanges(
            SyncPullChanges(
                customThemes: [PulledCustomThemeDelta(theme: customTheme, serverRev: 1)],
                preferences: PulledPreferencesDelta(
                    ergonomics: SyncedErgonomics(
                        editorFrame: StoredRect(x: 10, y: 20, width: 720, height: 540),
                        recentCardTypes: [.terminal, .snippet, .browser]
                    ),
                    activeAppearance: nil,
                    shortcutsByOS: nil,
                    serverRev: 2
                )
            ),
            nextCursor: 20
        )
        XCTAssertEqual(prefStore.settings.editorFrame?.width, 720)
        XCTAssertEqual(prefStore.settings.recentCardTypes, [.terminal, .snippet, .browser])

        // Activate the custom theme on the active profile, then pull its remote deletion -> must fall back to its baseThemeId ("nord").
        prefStore.updateTheme(id: customTheme.id)
        XCTAssertEqual(prefStore.activeThemeSettings.themeId, customTheme.id)
        prefStore.applyRemotePullChanges(
            SyncPullChanges(
                customThemes: [PulledCustomThemeDelta(theme: customTheme, serverRev: 2, deletedAtMs: 1_700_000_000_000)]
            ),
            nextCursor: 21
        )
        XCTAssertEqual(prefStore.activeThemeSettings.themeId, ThemeCatalog.nord.id)
    }

    func testMixedDirtyPortableSettingsPersistencePurgedTrashAndAccountReset() throws {
        let dir = tempDir.appendingPathComponent("mixed_dirty_and_reset", isDirectory: true)
        let persistence = CanvasStorePersistence(baseDirectory: dir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        store.autosaveDebounceNanoseconds = 0

        // 1. Mixed dirty batch: edit a card AND change Theme Studio appearance in the same flush.
        //    Profile theme settings must persist even when dirtyCardIds is non-empty!
        let card = try store.tryCreateCard(ofType: .snippet, openInEditor: false).get()
        store.updateCardTitle(cardId: card.id, rawInput: "Mixed Batch Card")
        store.updateTheme(id: ThemeCatalog.nord.id)
        store.updateBackdropBlurIntensity(0.75)
        store.updateBackdropTintDark(0.42)
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        persistence.closeForQuit()

        let reloadedPersistence = CanvasStorePersistence(baseDirectory: dir)
        let reloaded = CanvasStore(persistence: reloadedPersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        reloaded.autosaveDebounceNanoseconds = 0
        XCTAssertEqual(reloaded.activeThemeSettings.themeId, ThemeCatalog.nord.id)
        XCTAssertEqual(reloaded.activeThemeSettings.backdropBlurIntensity, 0.75, accuracy: 0.001)
        XCTAssertEqual(reloaded.activeThemeSettings.backdropTintDark, 0.42, accuracy: 0.001)

        // 2. Pulled `{ id, purged: true }` Trash tombstone decodes cleanly and removes stale local Trash row.
        reloaded.deleteCard(cardId: card.id)
        XCTAssertTrue(reloaded.flushPendingSave())
        XCTAssertTrue(reloadedPersistence.fetchTrashItems().contains(where: { $0.id == card.id }))

        let pullWireJSON = """
        {
          "changes": {
            "trash": [{ "id": "\(card.id.uuidString)", "purged": true }]
          },
          "nextCursor": 99,
          "hasMore": false
        }
        """
        let decodedPull = try SummonJSONCoding.makeDecoder().decode(SyncPullResponse.self, from: Data(pullWireJSON.utf8))
        XCTAssertEqual(decodedPull.changes.purgedTrashIds, [card.id])
        reloaded.applyRemotePullChanges(decodedPull.changes, nextCursor: decodedPull.nextCursor)
        XCTAssertTrue(reloaded.flushPendingSave())
        XCTAssertFalse(reloadedPersistence.fetchTrashItems().contains(where: { $0.id == card.id }))

        // 3. Account deletion with wipeLocalData clears custom themes & conflict state cleanly.
        let theme = CustomTheme(
            id: "custom-wipe-check",
            name: "Wipe Theme",
            baseThemeId: ThemeCatalog.studio.id,
            surfaceEffect: .frostedGlass,
            backdropBlurStyle: AppSettings.defaultBackdropBlurStyle,
            backdropBlurIntensity: 0.5,
            backdropTintLight: 0.2,
            backdropTintDark: 0.3,
            runningGlowColorHex: "#3B82F6",
            overrides: ThemeOverrides()
        )
        reloaded.settings.customThemes.append(theme)
        reloaded.unreviewedConflictCardIds.insert(UUID())
        reloaded.handleCompletedAccountDeletion(wipeLocalData: true)
        XCTAssertTrue(reloaded.settings.customThemes.isEmpty)
        XCTAssertTrue(reloaded.unreviewedConflictCardIds.isEmpty)
        XCTAssertEqual(reloaded.totalCardCount, 0)
        reloadedPersistence.closeForQuit()
    }

    // MARK: - 5. Isolated Performance Experiments (EXP-SYNC-SQLITE-PERF & EXP-SYNC-DIFF-SCALE)

    func testExpSyncSQLitePerf3000Cards() throws {
        let storeDir = tempDir.appendingPathComponent("exp_sqlite_perf", isDirectory: true)
        let persistence = CanvasStorePersistence(baseDirectory: storeDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        store.autosaveDebounceNanoseconds = 0

        let p1 = store.activeProfileId
        let p2 = try store.createProfile(named: "Secondary").get()
        store.switchProfile(to: p1)

        let body = String(repeating: "Prompt guidance line for SQLite performance validation.\n", count: 8)
        let bulk = (0..<3000).map { i in
            Card(
                profileId: p1,
                title: "SQLite Card \(String(format: "%04d", i))",
                segments: [.text(body + "#\(i)")],
                isDedicatedVisible: i < 150,
                frame: StoredRect(x: Double((i % 10) * 120), y: Double((i / 10) * 60), width: 220, height: 120),
                zIndex: i
            )
        }
        store.insertCardsBulk(bulk)
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        persistence.closeForQuit()

        // 1. Boot load 3,000 cards from summon.sqlite WAL
        let bootStart = CFAbsoluteTimeGetCurrent()
        let reopenedPersistence = CanvasStorePersistence(baseDirectory: storeDir)
        let reopenedStore = CanvasStore(persistence: reopenedPersistence, clipboard: MockClipboard(), enforcePlanLimits: false, startSyncObservers: false)
        reopenedStore.autosaveDebounceNanoseconds = 0
        let bootMs = (CFAbsoluteTimeGetCurrent() - bootStart) * 1000.0
        XCTAssertEqual(reopenedStore.totalCardCount, 3000)

        // 2. Single-card drag/edit SQLite commit latency (20 samples, p95)
        var writeLatencies: [Double] = []
        let sampleId = bulk[500].id
        for step in 0..<20 {
            let t0 = CFAbsoluteTimeGetCurrent()
            reopenedStore.commitCardFrame(cardId: sampleId, frame: CGRect(x: 100 + step * 5, y: 120, width: 220, height: 120))
            XCTAssertTrue(reopenedStore.flushPendingSave())
            writeLatencies.append((CFAbsoluteTimeGetCurrent() - t0) * 1000.0)
        }
        writeLatencies.sort()
        let p95WriteMs = writeLatencies[Int(Double(writeLatencies.count - 1) * 0.95)]

        // 3. Profile switch 3,000 -> 0 -> 3,000
        let sw0 = CFAbsoluteTimeGetCurrent()
        reopenedStore.switchProfile(to: p2.id)
        reopenedStore.switchProfile(to: p1)
        let switchMs = (CFAbsoluteTimeGetCurrent() - sw0) * 1000.0

        // 4. Cold @ search across 3,000 cards
        let sr0 = CFAbsoluteTimeGetCurrent()
        let found = reopenedStore.searchActiveProfile(query: "SQLite Card 2499", sourceCardId: bulk[0].id)
        let searchMs = (CFAbsoluteTimeGetCurrent() - sr0) * 1000.0
        XCTAssertEqual(found.count, 1)

        // 5. Orderly Quit WAL checkpoint
        let q0 = CFAbsoluteTimeGetCurrent()
        XCTAssertTrue(reopenedStore.flushPendingSave(checkpointForQuit: true))
        reopenedPersistence.closeForQuit()
        let quitCheckpointMs = (CFAbsoluteTimeGetCurrent() - q0) * 1000.0

        print(String(
            format: "BENCHMARK_RESULTS: EXP_SYNC_SQLITE_PERF boot3000=%.2fms p95SingleWrite=%.2fms switch3000=%.2fms search3000=%.2fms quitCheckpoint=%.2fms",
            bootMs, p95WriteMs, switchMs, searchMs, quitCheckpointMs
        ))

        XCTAssertLessThan(bootMs, 500.0)
        XCTAssertLessThan(searchMs, 100.0)
        XCTAssertLessThan(switchMs, 200.0)
        XCTAssertLessThan(quitCheckpointMs, 200.0)
    }

    func testExpSyncDiffScale() async {
        let profileId = UUID()
        let refIds = (0..<50).map { _ in UUID() }
        let titles = Dictionary(uniqueKeysWithValues: refIds.enumerated().map { ($0.element, "Ref\($0.offset)") })

        func makeSnippet(sizeKB: Int, mutateMiddle: Bool) -> CardRevisionSnapshot {
            var segs: [ContentSegment] = []
            let block = "The quick brown fox reviews Swift 6 concurrency and SQLite WAL durability invariants cleanly.\n"
            let blocksNeeded = max(1, (sizeKB * 1024) / block.utf8.count)
            for i in 0..<blocksNeeded {
                if mutateMiddle && i == blocksNeeded / 2 {
                    segs.append(.text("MODIFIED MIDDLE LINE WITH NEW CONTENT FOR DIFF BENCHMARKING.\n"))
                } else {
                    segs.append(.text(block))
                }
                if i < refIds.count {
                    segs.append(.reference(CardReference(targetCardId: refIds[i])))
                }
            }
            let card = Card(profileId: profileId, title: "Bench", segments: segs)
            return CardRevisionSnapshot(card: card)
        }

        let old10 = makeSnippet(sizeKB: 10, mutateMiddle: false)
        let new10 = makeSnippet(sizeKB: 10, mutateMiddle: true)
        let t10 = CFAbsoluteTimeGetCurrent()
        let res10 = await SnippetDiffEngine.diffAsync(older: old10, newer: new10, titleLookup: titles)
        let ms10 = (CFAbsoluteTimeGetCurrent() - t10) * 1000.0
        XCTAssertFalse(res10.usedLineFallback)

        let old100 = makeSnippet(sizeKB: 100, mutateMiddle: false)
        let new100 = makeSnippet(sizeKB: 100, mutateMiddle: true)
        let t100 = CFAbsoluteTimeGetCurrent()
        let res100 = await SnippetDiffEngine.diffAsync(older: old100, newer: new100, titleLookup: titles)
        let ms100 = (CFAbsoluteTimeGetCurrent() - t100) * 1000.0

        let old500 = makeSnippet(sizeKB: 500, mutateMiddle: false)
        let new500 = makeSnippet(sizeKB: 500, mutateMiddle: true)
        let t500 = CFAbsoluteTimeGetCurrent()
        let res500 = await SnippetDiffEngine.diffAsync(older: old500, newer: new500, titleLookup: titles)
        let ms500 = (CFAbsoluteTimeGetCurrent() - t500) * 1000.0
        XCTAssertTrue(res500.usedLineFallback)

        print(String(
            format: "BENCHMARK_RESULTS: EXP_SYNC_DIFF_SCALE diff10KB=%.2fms diff100KB=%.2fms(lineFallback=%@) diff500KB=%.2fms",
            ms10, ms100, res100.usedLineFallback ? "true" : "false", ms500
        ))
        XCTAssertLessThan(ms10, 50.0)
        XCTAssertLessThan(ms500, 250.0)
    }

    @MainActor
    func testPass2SyncOwnershipGuardInlineRevisionsConflictCleanupAndAuxModalDepth() async throws {
        let storeDir = tempDir.appendingPathComponent("pass2_sync_safety", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)

        let tokenStore = InMemorySessionStore(initial: StoredAuthSession(
            accessToken: "acc-token",
            refreshToken: "ref-token",
            expiresAt: Date().addingTimeInterval(3600)
        ))
        let cloudSyncEntitlement = EntitlementState(
            source: .stripe,
            status: .active,
            billingInterval: .annual,
            currentPeriodEnd: Date().addingTimeInterval(86_400 * 365)
        )
        // Cloud has existing workspaces AND local has cards -> Scenario C must block silent sync even if canceled or relaunched!
        let mockAPI = MockSyncAPIClient(bootstrap: AccountBootstrapResponse(
            user: AccountUserProfile(id: "USER-NEW", email: "new@getsummon.app", emailVerified: true, displayName: "New"),
            identities: [],
            entitlement: cloudSyncEntitlement,
            cloudWorkspaceCount: 2,
            cloudCardCount: 5,
            latestCursor: 10
        ))
        let auth = AuthSessionManager(tokenStore: tokenStore)
        let coordinator = SyncCoordinator(apiClient: mockAPI, authManager: auth)
        let store = CanvasStore(
            persistence: CanvasStorePersistence(baseDirectory: storeDir),
            clipboard: MockClipboard(),
            syncCoordinator: coordinator,
            enforcePlanLimits: false,
            startSyncObservers: false
        )
        store.autosaveDebounceNanoseconds = 0

        // 1. Auxiliary modal depth counter prevents nested modal unlock bugs
        XCTAssertFalse(store.isPresentingAuxiliaryModal)
        store.beginAuxiliaryModal()
        store.beginAuxiliaryModal()
        store.endAuxiliaryModal()
        XCTAssertTrue(store.isPresentingAuxiliaryModal)
        store.endAuxiliaryModal()
        XCTAssertFalse(store.isPresentingAuxiliaryModal)

        // 2. Seed local Scratchpad and Checklist inline edits (editingCardId == nil!) and verify BOTH seal cleanly
        let scratch = store.createCard(ofType: .scratchpad, openInEditor: false)
        let checklist = store.createCard(ofType: .checklist, openInEditor: false)
        _ = store.flushPendingSave()

        store.updateCardTypePayload(cardId: scratch.id, typePayload: .scratchpad(ScratchpadPayload(markdown: "# Inline draft note")))
        store.updateCardTypePayload(cardId: checklist.id, typePayload: .checklist(ChecklistPayload(items: [ChecklistItem(text: "Verify inline revision sealing")])))
        XCTAssertNil(store.editingCardId)

        store.sealActiveEditingRevisionIfNeeded(for: scratch.id)
        store.commitPendingSaveAsyncIfDirty()
        let scratchRevs = await store.persistence.fetchRevisionsAsync(for: scratch.id, pinnedOnly: false)
        XCTAssertEqual(
            scratchRevs.first?.snapshot.typePayload.scratchpadPayload?.markdown,
            "# Inline draft note",
            "Inline scratchpad edits must seal & flush to SQLite before modal fetch"
        )

        store.sealActiveEditingRevisionIfNeeded()
        _ = store.flushPendingSave()
        let checklistRevs = await store.persistence.fetchRevisionsAsync(for: checklist.id, pinnedOnly: false)
        XCTAssertEqual(
            checklistRevs.first?.snapshot.typePayload.checklistPayload?.items.first?.text,
            "Verify inline revision sealing",
            "Editing a second card must not drop the first card's dirty revision"
        )

        // 3. Scenario C blocks sync even after cancel AND even when relaunched with triggerFirstSignInChecks: false
        await coordinator.bootstrapAccountAndSync(triggerFirstSignInChecks: false)
        XCTAssertNotNil(store.pendingFirstSignIn, "Mismatched/nil ownerUserId must still require Scenario C/D choice on relaunch")
        XCTAssertFalse(store.canRunCloudSync)

        store.cancelPendingFirstSignIn()
        XCTAssertNil(store.pendingFirstSignIn)
        XCTAssertTrue(store.needsFirstSignInSetupResolution)
        XCTAssertFalse(store.canRunCloudSync, "Canceling Scenario C modal must NEVER enable silent cross-account sync")
        await coordinator.syncNow()
        XCTAssertTrue(mockAPI.pushedMutations.isEmpty, "syncNow must not push mutations before ownership choice is resolved")

        // 4. Deleting a card with an unreviewed conflict clears the conflict indicator permanently
        let conflictCard = store.createCard(ofType: .snippet, openInEditor: false)
        _ = store.sealCardRevision(for: conflictCard, kind: .conflictBackup)
        _ = store.flushPendingSave()
        store.unreviewedConflictCardIds.insert(conflictCard.id)
        XCTAssertTrue(store.unreviewedConflictCardIds.contains(conflictCard.id))

        _ = store.deleteCard(cardId: conflictCard.id)
        _ = store.flushPendingSave()
        XCTAssertFalse(store.unreviewedConflictCardIds.contains(conflictCard.id))
        let persistedConflicts = store.persistence.fetchUnreviewedConflicts()
        XCTAssertNil(persistedConflicts[conflictCard.id], "Deleted cards must not resurrect unreviewed conflict banners on restart")
    }

    private func makeSolidPNGData() -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 32,
            pixelsHigh: 32,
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
        NSColor(srgbRed: 0.2, green: 0.5, blue: 0.8, alpha: 1.0).setFill()
        NSBezierPath.fill(NSRect(x: 0, y: 0, width: 32, height: 32))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}
