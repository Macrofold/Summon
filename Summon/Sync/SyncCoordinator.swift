import Foundation
import AppKit
import Network

/// Off-main-actor sync engine draining `sync_outbox`, pulling monotonic cursor deltas,
/// synchronizing SHA-256 PNG label images lazily via presigned S3 URLs, and orchestrating
/// First Sign-In Scenarios A–D without ever delaying Summon's `< 150 ms` overlay summon.
@MainActor
public final class SyncCoordinator {
    public static let typingPushDebounceNanoseconds: UInt64 = 1_500_000_000 // 1.5 s
    public static let heartbeatIntervalNanoseconds: UInt64 = 45_000_000_000 // 45 s
    public static let backoffScheduleSeconds: [TimeInterval] = [2, 4, 8, 16, 32, 60, 120, 300]

    public let apiClient: SyncAPIClientProtocol
    public let authManager: AuthSessionManager
    public let billingManager: StoreKitBillingManager

    private weak var store: CanvasStore?
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.summon.sync.network", qos: .utility)
    private var isNetworkReachable: Bool = true
    private var consecutiveFailures: Int = 0
    private var isSyncLoopRunning: Bool = false
    private var pendingResyncRequested: Bool = false
    /// In-memory set of SHA-256 asset IDs already confirmed present in cloud S3 for the current session.
    private var knownUploadedAssetIds: Set<String> = []
    /// SHA-256 asset IDs whose download failed or were not yet available on S3 so subsequent syncs retry them.
    private var pendingMissingAssetIds: Set<String> = []
    private static let isoFormatter = ISO8601DateFormatter()

    private var debouncedPushTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    nonisolated(unsafe) private var wakeObserver: NSObjectProtocol?

    public init(
        apiClient: SyncAPIClientProtocol = SyncAPIClient(),
        authManager: AuthSessionManager = AuthSessionManager(),
        billingManager: StoreKitBillingManager = StoreKitBillingManager()
    ) {
        self.apiClient = apiClient
        self.authManager = authManager
        self.billingManager = billingManager
    }

    deinit {
        pathMonitor.cancel()
        debouncedPushTask?.cancel()
        heartbeatTask?.cancel()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    public func attach(to store: CanvasStore, startBackgroundObservers: Bool = true) {
        self.store = store
        billingManager.onVerifiedTransactionJWS = { [weak self] jws in
            guard let self else { return }
            try await self.verifyApplePurchaseOnServer(jws: jws)
        }
        if authManager.hasStoredSession {
            // Hydrate offline-truthful Account UI state immediately from cached SQLite entitlement
            // so launching offline on a flight never displays "Signed Out" to a paid $29 Pro / Cloud Sync user.
            let cachedEnt = store.syncMetadata.entitlement
            if cachedEnt.hasCloudSync {
                store.accountUIState = .activeCloudSync
            } else if cachedEnt.hasLocalPro {
                store.accountUIState = .localProOnly
            } else {
                store.accountUIState = .freeOrLapsed
            }
        }
        guard startBackgroundObservers else { return }

        billingManager.startObservingTransactions()
        startNetworkAndWakeObservers()
        startHeartbeatLoop()

        if authManager.hasStoredSession {
            Task { @MainActor [weak self] in
                await self?.bootstrapAccountAndSync(triggerFirstSignInChecks: false)
            }
        }
    }

    // MARK: - Sign In / Sign Out / Re-Auth / Account Deletion

    public func beginInteractiveSignIn(anchorWindow: NSWindow? = nil, forceFreshAuth: Bool = false) async {
        guard let store else { return }
        guard !store.isAccountSignInInFlight else { return }
        store.isAccountSignInInFlight = true
        defer { store.isAccountSignInInFlight = false }
        store.accountErrorMessage = nil
        do {
            _ = try await authManager.signIn(store: store, anchorWindow: anchorWindow, forceFreshAuth: forceFreshAuth)
            await bootstrapAccountAndSync(triggerFirstSignInChecks: true)
        } catch AuthError.cancelled {
            // Silent cancel
        } catch {
            store.accountErrorMessage = error.localizedDescription
        }
    }

    public func signOutCurrentDevice() async {
        guard let store else { return }
        // Best-effort flush before clearing local session
        _ = await flushOutboxNow(timeoutSeconds: 2.0)
        // Best-effort server-side device revocation so signed-out Macs do not linger in "Signed-In Devices".
        if let token = try? await authManager.validAccessToken() {
            let deviceId = store.syncMetadata.deviceId
            let revokeTask = Task { [apiClient] in
                try? await apiClient.revokeDevice(accessToken: token, deviceId: deviceId, targetDeviceId: deviceId)
            }
            let timeoutTask = Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                revokeTask.cancel()
            }
            await revokeTask.value
            timeoutTask.cancel()
        }
        knownUploadedAssetIds.removeAll()
        pendingMissingAssetIds.removeAll()
        authManager.signOutLocally()
        store.clearSignedInSessionUIState(keepLocalData: true)
    }

    internal func clearKnownAssetUploadCache() {
        knownUploadedAssetIds.removeAll()
        pendingMissingAssetIds.removeAll()
    }

    public func resendVerificationEmail() async -> Result<Void, Error> {
        guard let store else {
            return .failure(SyncAPIError.networkError("Store unavailable"))
        }
        do {
            let token = try await authManager.validAccessToken()
            try await apiClient.resendVerificationEmail(accessToken: token, deviceId: store.syncMetadata.deviceId)
            return .success(())
        } catch {
            store.accountErrorMessage = error.localizedDescription
            return .failure(error)
        }
    }

    public func deleteAccountOnServer(wipeLocalData: Bool, anchorWindow: NSWindow? = nil) async -> Result<Void, Error> {
        guard let store else {
            return .failure(SyncAPIError.networkError("Store unavailable"))
        }
        do {
            // Fresh interactive authentication (auth_time <= 5 min) required before destructive account deletion.
            let freshSession = try await authManager.signIn(store: store, anchorWindow: anchorWindow, forceFreshAuth: true)
            try await apiClient.deleteAccount(accessToken: freshSession.accessToken, deviceId: store.syncMetadata.deviceId)
            knownUploadedAssetIds.removeAll()
            pendingMissingAssetIds.removeAll()
            authManager.signOutLocally()
            store.handleCompletedAccountDeletion(wipeLocalData: wipeLocalData)
            return .success(())
        } catch {
            store.accountErrorMessage = error.localizedDescription
            return .failure(error)
        }
    }

    public func refreshDevicesList() async {
        guard let store else { return }
        do {
            let token = try await authManager.validAccessToken()
            let devices = try await apiClient.fetchDevices(accessToken: token, deviceId: store.syncMetadata.deviceId)
            store.signedInDevices = devices
        } catch {
            handleSyncError(error, on: store)
        }
    }

    public func renameCurrentDevice(to newName: String) async {
        guard let store else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let token = try await authManager.validAccessToken()
            try await apiClient.renameDevice(
                accessToken: token,
                deviceId: store.syncMetadata.deviceId,
                targetDeviceId: store.syncMetadata.deviceId,
                newName: trimmed
            )
            await refreshDevicesList()
        } catch {
            store.accountErrorMessage = error.localizedDescription
        }
    }

    public func revokeDevice(targetDeviceId: String) async {
        guard let store else { return }
        do {
            let token = try await authManager.validAccessToken()
            try await apiClient.revokeDevice(accessToken: token, deviceId: store.syncMetadata.deviceId, targetDeviceId: targetDeviceId)
            await refreshDevicesList()
        } catch {
            store.accountErrorMessage = error.localizedDescription
        }
    }

    public func revokeOtherDevices() async {
        guard let store else { return }
        do {
            let token = try await authManager.validAccessToken()
            try await apiClient.revokeOtherDevices(accessToken: token, deviceId: store.syncMetadata.deviceId)
            await refreshDevicesList()
        } catch {
            store.accountErrorMessage = error.localizedDescription
        }
    }

    public func verifyApplePurchaseOnServer(jws: String) async throws {
        guard let store else { return }
        let token = try await authManager.validAccessToken()
        let updatedEntitlement = try await apiClient.verifyAppleTransaction(
            accessToken: token,
            deviceId: store.syncMetadata.deviceId,
            signedTransactionJWS: jws
        )
        store.applyUpdatedEntitlement(updatedEntitlement)
        // Only trigger an immediate sync when this device is already bound to the account and not awaiting Scenario C/D.
        if updatedEntitlement.hasCloudSync && store.syncMetadata.ownerUserId != nil && store.pendingFirstSignIn == nil {
            await syncNow()
        }
    }

    /// Handles `summon://billing/refresh` returned by `account.getsummon.app/billing?status=success`.
    /// - Signed in: refreshes `/v1/me`, dismisses any open Free limit sheet, brings Summon forward, and shows confirmation toast.
    /// - Guest mode (bought on web before signing into desktop): opens Settings → Account and launches PKCE sign-in
    ///   with `isPresentingAuxiliaryModal` safely managed by `AuthSessionManager.signIn(...)`.
    public func handleBillingRefreshDeepLink(
        openSettingsAccountTab: @escaping @MainActor () -> NSWindow?,
        revealSummonIfSignedIn: (@MainActor () -> Void)? = nil
    ) async {
        guard let store else { return }
        store.hasPendingCheckoutInBrowser = false
        store.activePlanLimitPrompt = nil

        if authManager.hasStoredSession {
            revealSummonIfSignedIn?()
            await bootstrapAccountAndSync(triggerFirstSignInChecks: false)
            let ent = store.syncMetadata.entitlement
            if ent.hasCloudSync {
                store.showBillingToast("Summon Cloud Sync active")
            } else if ent.proUnlockedPermanently {
                store.showBillingToast("Summon Pro unlocked permanently")
            } else {
                store.showBillingToast("Account status refreshed")
            }
        } else {
            let anchor = openSettingsAccountTab()
            await beginInteractiveSignIn(anchorWindow: anchor)
            let ent = store.syncMetadata.entitlement
            if ent.hasCloudSync {
                store.showBillingToast("Summon Cloud Sync active")
            } else if ent.proUnlockedPermanently {
                store.showBillingToast("Summon Pro unlocked permanently")
            }
        }
    }

    /// Guarded app-focus fallback: ONLY calls `/v1/me` if the user explicitly launched external browser checkout
    /// (`hasPendingCheckoutInBrowser == true`). Ordinary `⌃Space` summons trigger zero network calls.
    public func refreshEntitlementOnFocusIfPendingCheckout() async {
        guard let store, store.hasPendingCheckoutInBrowser else { return }
        store.hasPendingCheckoutInBrowser = false
        guard authManager.hasStoredSession else { return }
        let wasLocalPro = store.syncMetadata.entitlement.hasLocalPro
        let wasCloudSync = store.syncMetadata.entitlement.hasCloudSync
        await bootstrapAccountAndSync(triggerFirstSignInChecks: false)
        let ent = store.syncMetadata.entitlement
        if !wasCloudSync && ent.hasCloudSync {
            store.showBillingToast("Summon Cloud Sync active")
        } else if !wasLocalPro && ent.proUnlockedPermanently {
            store.showBillingToast("Summon Pro unlocked permanently")
        }
    }

    // MARK: - Account Bootstrap & First Sign-In Scenarios A–D

    public func bootstrapAccountAndSync(triggerFirstSignInChecks: Bool) async {
        guard let store else { return }
        do {
            let token = try await authManager.validAccessToken()

            // During interactive sign-in, register FIRST so a previously revoked device un-revokes cleanly
            // via `allowFreshDeviceReauth` before `/v1/me` checks revocation (and rotates `deviceId` automatically
            // if switching from another account that owns the previous `deviceId`).
            if triggerFirstSignInChecks {
                await registerCurrentDeviceWithConflictRecovery(accessToken: token, store: store)
            }

            let me = try await apiClient.fetchMe(accessToken: token, deviceId: store.syncMetadata.deviceId)
            store.applyBootstrapResponse(me)

            if !triggerFirstSignInChecks {
                await registerCurrentDeviceWithConflictRecovery(accessToken: token, store: store)
            }
            await refreshDevicesList()

            guard me.user.emailVerified else {
                store.syncStatus = .attention("Verify your email to activate Cloud Sync")
                return
            }
            if !me.entitlement.hasCloudSync && StoreKitBillingManager.isMacAppStoreEdition {
                // Re-verify any active Mac App Store subscription purchased prior to signing in.
                await billingManager.syncUnfinishedTransactionsIfNeeded()
            }
            guard store.syncMetadata.entitlement.hasCloudSync else {
                store.syncStatus = .idle
                return
            }

            let needsOwnershipResolution = triggerFirstSignInChecks || store.syncMetadata.ownerUserId != me.user.id
            if needsOwnershipResolution {
                // Scenario D: Account Switch on a machine previously bound to a different Summon user_id
                if let previousOwner = store.syncMetadata.ownerUserId, previousOwner != me.user.id {
                    store.pendingFirstSignIn = PendingFirstSignInContext(
                        isAccountSwitch: true,
                        newAccountEmail: me.user.email,
                        localWorkspaceCount: store.profiles.count,
                        localCardCount: store.totalCardCount,
                        cloudWorkspaceCount: me.cloudWorkspaceCount,
                        cloudCardCount: me.cloudCardCount
                    )
                    store.syncStatus = .attention("Choose how to handle local workspaces before syncing")
                    return
                }

                // Scenario A: Empty cloud account -> bind owner and enqueue all local data silently
                if me.cloudWorkspaceCount == 0 {
                    store.bindOwnerUserId(me.user.id)
                    store.enqueueFullLocalWorkspaceForInitialUpload()
                    await syncNow()
                    return
                }

                // Scenario B: Cloud has data & local store is untouched default Personal workspace -> silently hydrate!
                if store.isUntouchedDefaultWorkspace {
                    store.bindOwnerUserId(me.user.id)
                    store.resetCursorForFullPull(preserveLocalOnlyProfiles: false)
                    await syncNow()
                    return
                }

                // Scenario C: Both cloud and this computer have real data -> ask user before pushing or pulling!
                if store.syncMetadata.ownerUserId == nil {
                    store.pendingFirstSignIn = PendingFirstSignInContext(
                        isAccountSwitch: false,
                        newAccountEmail: me.user.email,
                        localWorkspaceCount: store.profiles.count,
                        localCardCount: store.totalCardCount,
                        cloudWorkspaceCount: me.cloudWorkspaceCount,
                        cloudCardCount: me.cloudCardCount
                    )
                    store.syncStatus = .attention("Choose how to merge local and cloud workspaces")
                    return
                }
            }

            store.bindOwnerUserId(me.user.id)
            await syncNow()
        } catch {
            handleSyncError(error, on: store)
        }
    }

    // MARK: - Trigger Entry Points

    /// Coalesced push trigger called during typing (1.5 s debounce).
    public func scheduleDebouncedPush() {
        guard let store, store.canRunCloudSync else { return }
        debouncedPushTask?.cancel()
        debouncedPushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.typingPushDebounceNanoseconds)
            guard let self, !Task.isCancelled else { return }
            await self.syncNow()
        }
    }

    /// Detached fire-and-forget pull invoked when the overlay summons (never delays `< 150 ms` summon!).
    public func triggerNonBlockingSummonPull() {
        guard let store, store.canRunCloudSync else { return }
        Task { @MainActor [weak self] in
            await self?.syncNow()
        }
    }

    private func registerCurrentDeviceWithConflictRecovery(accessToken: String, store: CanvasStore) async {
        let device = Self.currentDeviceInfo(deviceId: store.syncMetadata.deviceId)
        do {
            _ = try await apiClient.registerDevice(accessToken: accessToken, device: device)
        } catch let SyncAPIError.clientError(status, code, _) where status == 403 && code == "DEVICE_ID_CONFLICT" {
            // Switching accounts on the same computer: rotate to a fresh device UUID and register cleanly.
            store.rotateDeviceId()
            let rotated = Self.currentDeviceInfo(deviceId: store.syncMetadata.deviceId)
            _ = try? await apiClient.registerDevice(accessToken: accessToken, device: rotated)
        } catch {
            // Non-fatal on offline/transient errors; subsequent sync will retry.
        }
    }

    /// Immediate flush with bounded timeout used on orderly Quit (`applicationWillTerminate`).
    @discardableResult
    public func flushOutboxNow(timeoutSeconds: TimeInterval = 2.0) async -> Bool {
        guard let store, store.canRunCloudSync else { return true }
        guard !isSyncLoopRunning else { return true }
        debouncedPushTask?.cancel()
        debouncedPushTask = nil
        let task = Task { @MainActor in
            await self.pushPendingOutbox(on: store)
        }
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
            task.cancel()
        }
        let result = await task.value
        timeoutTask.cancel()
        return result
    }

    /// Runs a full push -> lazy asset upload -> incremental pull -> lazy asset download cycle off `@MainActor`.
    public func syncNow() async {
        guard let store else { return }
        guard store.canRunCloudSync else { return }
        guard store.pendingFirstSignIn == nil else { return }
        if isSyncLoopRunning {
            pendingResyncRequested = true
            return
        }

        if !isNetworkReachable {
            let queued = await store.persistence.pendingOutboxCountAsync()
            store.syncStatus = .offline(queuedCount: queued)
            return
        }

        isSyncLoopRunning = true
        defer {
            isSyncLoopRunning = false
            if pendingResyncRequested {
                pendingResyncRequested = false
                Task { @MainActor [weak self] in
                    await self?.syncNow()
                }
            }
        }

        let queuedBefore = await store.persistence.pendingOutboxCountAsync()
        store.syncStatus = .syncing(pendingCount: queuedBefore)

        do {
            // 1. Push outbox mutations (uploading newly referenced PNGs off-main-actor first)
            let token = try await authManager.validAccessToken()
            try await uploadReferencedLocalAssetsIfNeeded(accessToken: token, store: store)
            _ = try await pushPendingOutboxThrowing(accessToken: token, store: store)

            // 2. Pull monotonic cursor deltas in pages of up to 500 entities (bounded against non-advancing cursors)
            var cursor = store.syncMetadata.syncCursor
            var hasMore = true
            var pageCount = 0
            var candidateDownloadAssets = Set<String>()

            while hasMore && pageCount < 100 {
                pageCount += 1
                let pulled = try await apiClient.pullChanges(
                    accessToken: token,
                    deviceId: store.syncMetadata.deviceId,
                    cursor: cursor,
                    limit: 500
                )
                let neededAssets = store.applyRemotePullChanges(pulled.changes, nextCursor: pulled.nextCursor)
                candidateDownloadAssets.formUnion(neededAssets)
                let advanced = pulled.nextCursor > cursor
                cursor = max(cursor, pulled.nextCursor)
                hasMore = pulled.hasMore && advanced && !Task.isCancelled
            }

            // 3. Lazy-download any newly referenced or previously failed PNG/Vault assets missing on local disk
            candidateDownloadAssets.formUnion(pendingMissingAssetIds)
            if !candidateDownloadAssets.isEmpty {
                await downloadMissingAssets(Array(candidateDownloadAssets), accessToken: token, store: store)
            }

            consecutiveFailures = 0
            let now = Date()
            store.recordSuccessfulSyncTimestamp(now)
            store.syncStatus = .synced(now)
        } catch {
            await handleSyncErrorAsync(error, on: store)
        }
    }

    // MARK: - Push / Asset Transfer / Backoff

    @discardableResult
    private func pushPendingOutbox(on store: CanvasStore) async -> Bool {
        do {
            let token = try await authManager.validAccessToken()
            return try await pushPendingOutboxThrowing(accessToken: token, store: store)
        } catch {
            await handleSyncErrorAsync(error, on: store)
            return false
        }
    }

    @discardableResult
    private func pushPendingOutboxThrowing(accessToken: String, store: CanvasStore) async throws -> Bool {
        let iso = Self.isoFormatter
        while !Task.isCancelled {
            let batch = await store.persistence.fetchReadyOutboxRecordsAsync(limit: 100)
            guard !batch.isEmpty else { return true }

            let wireMutations = batch.map { rec in
                SyncPushWireMutation(
                    mutationId: rec.mutationId,
                    entityType: rec.entityType,
                    entityId: rec.entityId,
                    operation: rec.operation,
                    baseRev: rec.baseRev,
                    clientTimestamp: iso.string(from: SummonSQLiteStore.date(fromMs: rec.clientTimestampMs)),
                    changedFields: rec.changedFields,
                    payloadJSON: rec.payloadJSON
                )
            }

            do {
                let response = try await apiClient.pushMutations(
                    accessToken: accessToken,
                    deviceId: store.syncMetadata.deviceId,
                    mutations: wireMutations
                )
                let ackIds = response.results.map(\.mutationId)
                guard !ackIds.isEmpty else { return false }
                await store.persistence.removeOutboxMutationsAsync(ids: ackIds)
                store.applyPushAcknowledgments(batch: batch, results: response.results)
            } catch let apiErr as SyncAPIError where apiErr.isRetryable {
                let delaySec = nextBackoffDelaySeconds()
                let nextRetryMs = SummonSQLiteStore.nowMs() + Int64(delaySec * 1000)
                await store.persistence.markOutboxRetryAsync(mutationIds: batch.map(\.mutationId), nextRetryAtMs: nextRetryMs)
                throw apiErr
            }
        }
        return false
    }

    private func uploadReferencedLocalAssetsIfNeeded(accessToken: String, store: CanvasStore) async throws {
        struct CandidateAsset: Sendable {
            let sha256: String
            let isVault: Bool
            let mimeType: String
            let fileExt: String
        }
        var candidatesByHash: [String: CandidateAsset] = [:]
        for card in store.cardsById.values where store.isCardEffectivelySynced(card) {
            if let assetId = card.imageAssetId,
               ImageAssetStore.isValidAssetId(assetId),
               !knownUploadedAssetIds.contains(assetId) {
                candidatesByHash[assetId] = CandidateAsset(sha256: assetId, isVault: false, mimeType: "image/png", fileExt: "png")
            }
            if card.cardType == .fileBoard, let fb = card.typePayload.fileBoardPayload {
                for item in fb.items where item.mode == .managed {
                    if let sha = item.assetSha256,
                       ImageAssetStore.isValidAssetId(sha),
                       !knownUploadedAssetIds.contains(sha) {
                        let ext = ImageAssetStore.sanitizeVaultExtension(item.fileExt)
                        let mime = item.mimeType.trimmingCharacters(in: .whitespacesAndNewlines)
                        candidatesByHash[sha] = CandidateAsset(
                            sha256: sha,
                            isVault: true,
                            mimeType: mime.isEmpty ? "application/octet-stream" : mime,
                            fileExt: ext
                        )
                    }
                }
            }
        }
        let candidates = Array(candidatesByHash.values)
        guard !candidates.isEmpty else { return }

        // Stat file sizes off `@MainActor` first; read bytes ONLY for hashes the server asks us to upload.
        let imageStore = store.imageStore
        let sizedItems: [(descriptor: AssetUploadDescriptor, url: URL)] = await Task.detached(priority: .utility) {
            var items: [(AssetUploadDescriptor, URL)] = []
            for cand in candidates {
                let resolvedURL: URL?
                let maxBytes: Int
                if cand.isVault {
                    resolvedURL = imageStore.findVaultAssetURL(for: cand.sha256, preferredExtension: cand.fileExt)
                    maxBytes = ImageAssetStore.maxVaultFileBytes
                } else {
                    resolvedURL = imageStore.assetURL(for: cand.sha256)
                    maxBytes = 5 * 1024 * 1024
                }
                guard let url = resolvedURL,
                      let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
                      let size = values.fileSize,
                      size > 0,
                      size <= maxBytes else { continue }
                let desc = AssetUploadDescriptor(
                    sha256: cand.sha256,
                    byteSize: size,
                    mimeType: cand.mimeType,
                    fileExt: cand.fileExt
                )
                items.append((desc, url))
            }
            return items
        }.value
        guard !sizedItems.isEmpty else { return }

        let metaByHash = Dictionary(uniqueKeysWithValues: sizedItems.map { ($0.descriptor.sha256, ($0.url, $0.descriptor.mimeType)) })
        // Presign in chunks of 100 matching backend `POST /v1/assets/presign-upload` limit.
        for start in stride(from: 0, to: sizedItems.count, by: 100) {
            let chunk = Array(sizedItems[start..<min(start + 100, sizedItems.count)])
            let presigned = try await apiClient.presignAssetUploads(
                accessToken: accessToken,
                deviceId: store.syncMetadata.deviceId,
                descriptors: chunk.map(\.descriptor)
            )
            knownUploadedAssetIds.formUnion(presigned.alreadyExists)
            for item in presigned.uploadUrls {
                guard let putURL = URL(string: item.putUrl), let (localURL, contentType) = metaByHash[item.sha256] else { continue }
                let data: Data? = await Task.detached(priority: .utility) {
                    try? Data(contentsOf: localURL)
                }.value
                if let data, !data.isEmpty {
                    try await apiClient.uploadBinaryToPresignedURL(putURL, data: data, contentType: contentType)
                    knownUploadedAssetIds.insert(item.sha256)
                }
            }
        }
    }

    private func downloadMissingAssets(_ sha256s: [String], accessToken: String, store: CanvasStore) async {
        // Distinguish label PNGs (`assets/*.png`) from File Board Managed Vault files (`vault/*.<ext>`).
        var vaultExtBySha: [String: String] = [:]
        var labelImageShas = Set<String>()
        for card in store.cardsById.values {
            if let img = card.imageAssetId {
                labelImageShas.insert(img)
            }
            if card.cardType == .fileBoard, let fb = card.typePayload.fileBoardPayload {
                for item in fb.items where item.mode == .managed {
                    if let sha = item.assetSha256 {
                        vaultExtBySha[sha] = ImageAssetStore.sanitizeVaultExtension(item.fileExt)
                    }
                }
            }
        }

        let imageStore = store.imageStore
        let extSnapshot = vaultExtBySha
        let labelSnapshot = labelImageShas
        let missing: [String] = await Task.detached(priority: .utility) {
            sha256s.filter { sha in
                guard ImageAssetStore.isValidAssetId(sha) else { return false }
                let needsLabel = labelSnapshot.contains(sha) && !imageStore.assetExists(sha)
                let needsVault: Bool
                if let ext = extSnapshot[sha] {
                    needsVault = imageStore.findVaultAssetURL(for: sha, preferredExtension: ext) == nil
                } else {
                    needsVault = false
                }
                if !labelSnapshot.contains(sha) && extSnapshot[sha] == nil {
                    return !imageStore.assetExists(sha) && imageStore.findVaultAssetURL(for: sha, preferredExtension: "bin") == nil
                }
                return needsLabel || needsVault
            }
        }.value

        // Any SHA already present locally can be cleared from retry tracking immediately.
        let missingSet = Set(missing)
        for sha in sha256s where !missingSet.contains(sha) {
            pendingMissingAssetIds.remove(sha)
        }
        guard !missing.isEmpty else { return }

        var downloadedAny = false
        for start in stride(from: 0, to: missing.count, by: 200) {
            let chunk = Array(missing[start..<min(start + 200, missing.count)])
            let response: AssetPresignDownloadResponse
            do {
                response = try await apiClient.presignAssetDownloads(
                    accessToken: accessToken,
                    deviceId: store.syncMetadata.deviceId,
                    sha256s: chunk
                )
            } catch {
                pendingMissingAssetIds.formUnion(chunk)
                continue
            }

            let returnedShas = Set(response.downloadUrls.map(\.sha256))
            for sha in chunk where !returnedShas.contains(sha) {
                pendingMissingAssetIds.insert(sha)
            }

            for item in response.downloadUrls {
                let sha = item.sha256
                guard let url = URL(string: item.getUrl),
                      let data = try? await apiClient.downloadBinaryFromPresignedURL(url) else {
                    pendingMissingAssetIds.insert(sha)
                    continue
                }
                let vaultExt = extSnapshot[sha] ?? (item.mimeType != nil && item.mimeType != "image/png" ? item.fileExt : nil)
                let shouldStoreLabel = labelSnapshot.contains(sha) || (vaultExt == nil)
                let storedOk: Bool = await Task.detached(priority: .utility) {
                    var ok = true
                    if let ext = vaultExt {
                        ok = ok && ((try? imageStore.storeDownloadedVaultAsset(data: data, expectedSha256: sha, fileExtension: ext)) != nil)
                    }
                    if shouldStoreLabel {
                        ok = ok && ((try? imageStore.storeDownloadedAsset(data: data, expectedAssetId: sha)) != nil)
                    }
                    return ok
                }.value
                if storedOk {
                    knownUploadedAssetIds.insert(sha)
                    pendingMissingAssetIds.remove(sha)
                    downloadedAny = true
                } else {
                    pendingMissingAssetIds.insert(sha)
                }
            }
        }
        if downloadedAny {
            store.assetRefreshVersion &+= 1
        }
    }

    private func handleSyncError(_ error: Error, on store: CanvasStore) {
        Task { @MainActor [weak self] in
            await self?.handleSyncErrorAsync(error, on: store)
        }
    }

    private func handleSyncErrorAsync(_ error: Error, on store: CanvasStore) async {
        if let apiErr = error as? SyncAPIError {
            switch apiErr {
            case .unauthorized(let code, _):
                store.markSessionExpired(reason: code == "SESSION_REVOKED"
                    ? "Your session was signed out from another device. Local edits are safe."
                    : "Your session expired. Sign in again to resume Cloud Sync.")
            case .emailUnverified:
                store.markEmailVerificationPending()
            case .proRequired:
                store.markSyncPausedFreeOrLapsed()
            case .quotaExceeded(let message):
                store.syncStatus = .attention(message)
            case .rateLimited, .serverError, .networkError:
                consecutiveFailures += 1
                let queued = await store.persistence.pendingOutboxCountAsync()
                store.syncStatus = .offline(queuedCount: queued)
            case .clientError(_, _, let message), .decodingError(let message):
                store.syncStatus = .attention(message)
            }
        } else if error is AuthError {
            store.markSessionExpired(reason: error.localizedDescription)
        } else {
            consecutiveFailures += 1
            let queued = await store.persistence.pendingOutboxCountAsync()
            store.syncStatus = .offline(queuedCount: queued)
        }
    }

    private func nextBackoffDelaySeconds() -> TimeInterval {
        let idx = min(consecutiveFailures, Self.backoffScheduleSeconds.count - 1)
        let base = Self.backoffScheduleSeconds[idx]
        let jitter = Double.random(in: 0.85...1.15)
        return base * jitter
    }

    // MARK: - Network, Wake & 45 s Heartbeat Observers

    private func startNetworkAndWakeObservers() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let reachable = (path.status == .satisfied)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasOffline = !self.isNetworkReachable
                self.isNetworkReachable = reachable
                if reachable && wasOffline {
                    await self.syncNow()
                } else if !reachable, let store = self.store, store.canRunCloudSync {
                    let queued = await store.persistence.pendingOutboxCountAsync()
                    store.syncStatus = .offline(queuedCount: queued)
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncNow()
            }
        }
    }

    private func startHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.heartbeatIntervalNanoseconds)
                guard let self, !Task.isCancelled else { return }
                await self.syncNow()
            }
        }
    }

    public static func currentDeviceInfo(deviceId: String) -> SyncDeviceInfo {
        let hostName = CanvasStore.cachedHostDeviceName
        let edition: String
        #if DIRECT_DISTRIBUTION
        edition = "Summon Direct"
        #else
        edition = "Summon"
        #endif
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.5.0"
        return SyncDeviceInfo(
            id: deviceId,
            deviceName: hostName,
            platform: "macos",
            edition: edition,
            osVersion: osVersion,
            appVersion: appVersion,
            lastSyncedAt: Date()
        )
    }
}
