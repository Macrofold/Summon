import Foundation

public enum PersistenceError: LocalizedError, Sendable {
    case writeFailed(String)
    case readFailed(String)
    case simulatedFailure

    public var errorDescription: String? {
        switch self {
        case .writeFailed(let detail):
            return "Failed to save data to disk: \(detail)"
        case .readFailed(let detail):
            return "Failed to load saved data: \(detail)"
        case .simulatedFailure:
            return "Storage write failed (simulated disk failure)."
        }
    }
}

/// Result of loading Summon's unified SQLite WAL workspace (`summon.sqlite`), including legacy JSON import status.
public struct LoadedWorkspace: Sendable {
    public let snapshot: CanvasStoreSnapshot
    public let localSettings: LocalDeviceSettings
    public let syncMetadata: LocalSyncDeviceMetadata
    public let profileSyncMeta: [UUID: SyncEntityMeta]
    public let zoneSyncMeta: [UUID: SyncEntityMeta]
    public let cardSyncMeta: [UUID: SyncEntityMeta]
    public let customThemeSyncMeta: [String: SyncEntityMeta]
    public let portableSettingsSyncMeta: SyncEntityMeta
    public let recoveredFromBackup: Bool
    public let recoveredFromCorruption: Bool
    public let seededLocalFromLegacy: Bool
    public let loadError: String?

    public init(
        snapshot: CanvasStoreSnapshot,
        localSettings: LocalDeviceSettings,
        syncMetadata: LocalSyncDeviceMetadata = LocalSyncDeviceMetadata(),
        profileSyncMeta: [UUID: SyncEntityMeta] = [:],
        zoneSyncMeta: [UUID: SyncEntityMeta] = [:],
        cardSyncMeta: [UUID: SyncEntityMeta] = [:],
        customThemeSyncMeta: [String: SyncEntityMeta] = [:],
        portableSettingsSyncMeta: SyncEntityMeta = SyncEntityMeta(),
        recoveredFromBackup: Bool,
        recoveredFromCorruption: Bool = false,
        seededLocalFromLegacy: Bool,
        loadError: String?
    ) {
        self.snapshot = snapshot
        self.localSettings = localSettings
        self.syncMetadata = syncMetadata
        self.profileSyncMeta = profileSyncMeta
        self.zoneSyncMeta = zoneSyncMeta
        self.cardSyncMeta = cardSyncMeta
        self.customThemeSyncMeta = customThemeSyncMeta
        self.portableSettingsSyncMeta = portableSettingsSyncMeta
        self.recoveredFromBackup = recoveredFromBackup
        self.recoveredFromCorruption = recoveredFromCorruption
        self.seededLocalFromLegacy = seededLocalFromLegacy
        self.loadError = loadError
    }
}

/// Unified crash-safe SQLite WAL persistence facade (`summon.sqlite`, `RP01`) owning the single serial
/// `.utility` writer queue (`com.summon.sqlite.writer`) so `@MainActor` never blocks on SQLite disk I/O.
///
/// - Enforces `0o700` base directory and `0o600` POSIX permissions on `summon.sqlite`.
/// - Performs automatic 1-time import from legacy `store.json` / `local.json` when `summon.sqlite` is absent.
/// - Runs `PRAGMA quick_check(1)` on open; quarantines damaged DBs to `summon.sqlite.corrupt-<timestamp>` cleanly.
/// - Uses `VACUUM INTO summon.pre-import.sqlite` before `.replaceWorkspace` imports and `wal_checkpoint(TRUNCATE)` on Quit.
public final class CanvasStorePersistence: @unchecked Sendable {
    public let storageLocation: ResolvedStorageLocation
    public let baseDirectory: URL
    public let databaseFileURL: URL
    public let preImportBackupFileURL: URL

    /// Legacy JSON file paths checked strictly during 1-time dev/legacy import into `summon.sqlite`.
    public let storeFileURL: URL
    public let backupFileURL: URL
    public let localFileURL: URL

    private let writeQueue = DispatchQueue(label: "com.summon.sqlite.writer", qos: .utility)
    private var sqliteStore: SummonSQLiteStore?

    /// Test hook for verifying §7.2 Unsaved UI and non-destructive draft retention on persistence failure.
    public var simulateWriteFailure: Bool = false

    public init(baseDirectory: URL? = nil) {
        let resolved = StorageLocationResolver.resolve(overrideDirectory: baseDirectory)
        self.storageLocation = resolved
        self.baseDirectory = resolved.baseDirectory
        self.databaseFileURL = self.baseDirectory.appendingPathComponent("summon.sqlite", isDirectory: false)
        self.preImportBackupFileURL = self.baseDirectory.appendingPathComponent("summon.pre-import.sqlite", isDirectory: false)
        self.storeFileURL = self.baseDirectory.appendingPathComponent("store.json", isDirectory: false)
        self.backupFileURL = self.baseDirectory.appendingPathComponent("store.json.bak", isDirectory: false)
        self.localFileURL = self.baseDirectory.appendingPathComponent("local.json", isDirectory: false)
    }

    deinit {
        sqliteStore?.closeAndCheckpoint()
    }

    // MARK: - Boot Load & Legacy Import

    public func loadWorkspace() -> LoadedWorkspace {
        writeQueue.sync {
            let fm = FileManager.default
            do {
                try ensureBaseDirectory(using: fm)
            } catch {
                let initial = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
                let local = LocalDeviceSettings.seeded(from: initial)
                return LoadedWorkspace(
                    snapshot: initial,
                    localSettings: local,
                    recoveredFromBackup: false,
                    seededLocalFromLegacy: false,
                    loadError: error.localizedDescription
                )
            }

            let hadDatabaseFile = fm.fileExists(atPath: databaseFileURL.path)
            var recoveredFromCorruption = false
            var loadError: String?

            let store: SummonSQLiteStore
            do {
                store = try openOrReuseStoreLocked()
            } catch {
                // Corruption detected during open or PRAGMA quick_check(1): quarantine damaged DB and open fresh DB.
                if hadDatabaseFile {
                    quarantineCorruptDatabaseLocked(using: fm)
                    recoveredFromCorruption = true
                    loadError = "Detected a damaged local database and started a clean store. Sign in to Pro to re-sync from cloud or import a .summon.json backup."
                } else {
                    loadError = error.localizedDescription
                }
                do {
                    store = try openOrReuseStoreLocked()
                } catch let reopenErr {
                    let initial = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
                    let local = LocalDeviceSettings.seeded(from: initial)
                    return LoadedWorkspace(
                        snapshot: initial,
                        localSettings: local,
                        recoveredFromBackup: false,
                        recoveredFromCorruption: recoveredFromCorruption,
                        seededLocalFromLegacy: false,
                        loadError: reopenErr.localizedDescription
                    )
                }
            }

            let isEmpty = (try? store.isEmptyDatabase()) ?? true
            if isEmpty {
                // Check for 1-time legacy store.json (+ optional store.json.bak / local.json) import
                if !recoveredFromCorruption && (fm.fileExists(atPath: storeFileURL.path) || fm.fileExists(atPath: backupFileURL.path)) {
                    let legacy = importLegacyJSONIntoSQLiteLocked(store: store, using: fm)
                    return legacy
                }

                // Fresh first-launch database initialization
                let initial = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
                let local = LocalDeviceSettings.seeded(from: initial)
                let syncMeta = LocalSyncDeviceMetadata()
                var batch = SQLiteWriteBatch()
                batch.fullReplacePortable = PortableStoreSnapshot(
                    schemaVersion: CanvasStoreSnapshot.currentSchemaVersion,
                    profiles: initial.profiles,
                    zones: initial.zones,
                    cards: initial.cards,
                    settings: PortableSettings(from: initial.settings)
                )
                batch.fullReplaceLocal = local
                batch.syncMetadata = syncMeta
                try? store.applyBatch(batch)

                return LoadedWorkspace(
                    snapshot: initial,
                    localSettings: local,
                    syncMetadata: syncMeta,
                    recoveredFromBackup: false,
                    recoveredFromCorruption: recoveredFromCorruption,
                    seededLocalFromLegacy: false,
                    loadError: loadError
                )
            }

            do {
                let loaded = try store.loadActiveState()
                var localCopy = loaded.localSettings
                let sanitized = mergeAndSanitize(portableBase: loaded.snapshot, local: &localCopy)
                return LoadedWorkspace(
                    snapshot: sanitized,
                    localSettings: localCopy,
                    syncMetadata: loaded.syncMetadata,
                    profileSyncMeta: loaded.profileSyncMeta,
                    zoneSyncMeta: loaded.zoneSyncMeta,
                    cardSyncMeta: loaded.cardSyncMeta,
                    customThemeSyncMeta: loaded.customThemeSyncMeta,
                    portableSettingsSyncMeta: loaded.portableSettingsSyncMeta,
                    recoveredFromBackup: false,
                    recoveredFromCorruption: recoveredFromCorruption,
                    seededLocalFromLegacy: false,
                    loadError: loadError
                )
            } catch {
                let initial = CanvasStoreSnapshot.makeFirstLaunchSnapshot()
                let local = LocalDeviceSettings.seeded(from: initial)
                return LoadedWorkspace(
                    snapshot: initial,
                    localSettings: local,
                    recoveredFromBackup: false,
                    recoveredFromCorruption: recoveredFromCorruption,
                    seededLocalFromLegacy: false,
                    loadError: error.localizedDescription
                )
            }
        }
    }

    public func loadSnapshot() -> (snapshot: CanvasStoreSnapshot, recoveredFromBackup: Bool, loadError: String?) {
        let loaded = loadWorkspace()
        return (loaded.snapshot, loaded.recoveredFromBackup, loaded.loadError)
    }

    // MARK: - Granular SQLite Batch Commits (Zero Full-Store Rewrites on Single Edits!)

    public func commitBatch(_ batch: SQLiteWriteBatch) throws {
        guard !batch.isEmpty else { return }
        try writeQueue.sync {
            if simulateWriteFailure { throw PersistenceError.simulatedFailure }
            do {
                let store = try openOrReuseStoreLocked()
                try store.applyBatch(batch)
            } catch let err as PersistenceError {
                throw err
            } catch {
                throw PersistenceError.writeFailed(error.localizedDescription)
            }
        }
    }

    public func commitBatchAsync(
        _ batch: SQLiteWriteBatch,
        completion: @escaping @Sendable (Result<Void, Error>) -> Void
    ) {
        guard !batch.isEmpty else {
            completion(.success(()))
            return
        }
        writeQueue.async { [weak self] in
            guard let self else { return }
            if self.simulateWriteFailure {
                completion(.failure(PersistenceError.simulatedFailure))
                return
            }
            do {
                let store = try self.openOrReuseStoreLocked()
                try store.applyBatch(batch)
                completion(.success(()))
            } catch {
                completion(.failure(PersistenceError.writeFailed(error.localizedDescription)))
            }
        }
    }

    // MARK: - Full-Workspace Save Facade (Compatible With Existing Callers & Unit Tests)

    public func saveWorkspace(
        portable: PortableStoreSnapshot?,
        local: LocalDeviceSettings?,
        syncMetadata: LocalSyncDeviceMetadata? = nil
    ) throws {
        var batch = SQLiteWriteBatch()
        batch.fullReplacePortable = portable
        batch.fullReplaceLocal = local
        batch.syncMetadata = syncMetadata
        try commitBatch(batch)
    }

    public func saveWorkspaceAsync(
        portable: PortableStoreSnapshot?,
        local: LocalDeviceSettings?,
        syncMetadata: LocalSyncDeviceMetadata? = nil,
        completion: @escaping @Sendable (Result<Void, Error>) -> Void
    ) {
        var batch = SQLiteWriteBatch()
        batch.fullReplacePortable = portable
        batch.fullReplaceLocal = local
        batch.syncMetadata = syncMetadata
        commitBatchAsync(batch, completion: completion)
    }

    public func saveSnapshot(_ snapshot: CanvasStoreSnapshot) throws {
        let portable = PortableStoreSnapshot(
            schemaVersion: snapshot.schemaVersion,
            profiles: snapshot.profiles,
            zones: snapshot.zones,
            cards: snapshot.cards,
            settings: PortableSettings(from: snapshot.settings)
        )
        let local = LocalDeviceSettings.seeded(from: snapshot)
        try saveWorkspace(portable: portable, local: local)
    }

    public func saveSnapshotAsync(
        _ snapshot: CanvasStoreSnapshot,
        completion: @escaping @Sendable (Result<Void, Error>) -> Void
    ) {
        let portable = PortableStoreSnapshot(
            schemaVersion: snapshot.schemaVersion,
            profiles: snapshot.profiles,
            zones: snapshot.zones,
            cards: snapshot.cards,
            settings: PortableSettings(from: snapshot.settings)
        )
        let local = LocalDeviceSettings.seeded(from: snapshot)
        saveWorkspaceAsync(portable: portable, local: local, completion: completion)
    }

    // MARK: - Backup, Quit Checkpoint & Cold Table Queries

    /// Writes a crash-consistent standalone SQLite snapshot (`summon.pre-import.sqlite`) via `VACUUM INTO`
    /// before destructive `.replaceWorkspace` import or cloud replace.
    public func writePreImportBackup(to customDestination: URL? = nil) throws {
        let destination = customDestination ?? preImportBackupFileURL
        try writeQueue.sync {
            if simulateWriteFailure { throw PersistenceError.simulatedFailure }
            do {
                let store = try openOrReuseStoreLocked()
                try store.vacuumInto(destinationURL: destination)
            } catch let err as PersistenceError {
                throw err
            } catch {
                throw PersistenceError.writeFailed(error.localizedDescription)
            }
        }
    }

    /// Off-main-actor async variant of `writePreImportBackup(to:)` for async sync flows (Scenario C/D).
    public func writePreImportBackupAsync(to customDestination: URL? = nil) async -> Bool {
        let destination = customDestination ?? preImportBackupFileURL
        return await runOnWriteQueueAsync { store in
            guard let store else { return false }
            return (try? store.vacuumInto(destinationURL: destination)) != nil
        }
    }

    /// Blocks until any previously enqueued async writes complete and runs `PRAGMA wal_checkpoint(TRUNCATE)`.
    public func drainPendingWrites(checkpoint: Bool = false) {
        writeQueue.sync {
            if checkpoint {
                sqliteStore?.db.checkpointTruncate()
            }
        }
    }

    /// Orderly Quit shutdown: drains all queued writes, checkpoints WAL cleanly, and closes SQLite.
    public func closeForQuit() {
        writeQueue.sync {
            sqliteStore?.closeAndCheckpoint()
            sqliteStore = nil
        }
    }

    /// Executes a read or maintenance operation asynchronously on the serial SQLite writer queue
    /// (naturally serialized AFTER any previously enqueued `commitBatchAsync` writes, never blocking `@MainActor`).
    private func runOnWriteQueueAsync<T: Sendable>(_ work: @escaping @Sendable (SummonSQLiteStore?) -> T) async -> T {
        await withCheckedContinuation { continuation in
            writeQueue.async { [weak self] in
                let store = self.flatMap { try? $0.openOrReuseStoreLocked() }
                continuation.resume(returning: work(store))
            }
        }
    }

    public func fetchRevisions(for cardId: UUID, pinnedOnly: Bool = false, limit: Int = 200) -> [CardRevisionRecord] {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchRevisions(for: cardId, pinnedOnly: pinnedOnly, limit: limit)) ?? []
        }
    }

    public func fetchRevisionsAsync(for cardId: UUID, pinnedOnly: Bool = false, limit: Int = 200) async -> [CardRevisionRecord] {
        await runOnWriteQueueAsync { store in
            guard let store else { return [] }
            return (try? store.fetchRevisions(for: cardId, pinnedOnly: pinnedOnly, limit: limit)) ?? []
        }
    }

    public func fetchLatestRevision(for cardId: UUID) -> CardRevisionRecord? {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return nil }
            return try? store.fetchLatestRevision(for: cardId)
        }
    }

    public func fetchLatestRevisionAsync(for cardId: UUID) async -> CardRevisionRecord? {
        await runOnWriteQueueAsync { store in
            guard let store else { return nil }
            return try? store.fetchLatestRevision(for: cardId)
        }
    }

    public func fetchUnreviewedConflictCardIds() -> Set<UUID> {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchUnreviewedConflictCardIds()) ?? []
        }
    }

    public func fetchUnreviewedConflicts() -> [UUID: String] {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [:] }
            return (try? store.fetchUnreviewedConflicts()) ?? [:]
        }
    }

    public func dismissConflicts(for cardId: UUID) {
        writeQueue.async { [weak self] in
            guard let self, let store = try? self.openOrReuseStoreLocked() else { return }
            try? store.dismissConflicts(for: cardId)
        }
    }

    public func updateRevisionPin(revisionId: UUID, isPinned: Bool, label: String?) {
        writeQueue.async { [weak self] in
            guard let self, let store = try? self.openOrReuseStoreLocked() else { return }
            try? store.updateRevisionPin(revisionId: revisionId, isPinned: isPinned, label: label)
        }
    }

    public func fetchTrashItems(for profileId: UUID? = nil) -> [TrashItemRecord] {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchTrashItems(for: profileId)) ?? []
        }
    }

    public func fetchTrashItemsAsync(for profileId: UUID? = nil) async -> [TrashItemRecord] {
        await runOnWriteQueueAsync { store in
            guard let store else { return [] }
            return (try? store.fetchTrashItems(for: profileId)) ?? []
        }
    }

    public func fetchTrashItem(id: UUID) -> TrashItemRecord? {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return nil }
            return try? store.fetchTrashItem(id: id)
        }
    }

    public func fetchTrashItems(ids: [UUID]) -> [TrashItemRecord] {
        guard !ids.isEmpty else { return [] }
        return writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchTrashItems(ids: ids)) ?? []
        }
    }

    public func emptyTrash(for profileId: UUID?) {
        writeQueue.async { [weak self] in
            guard let self, let store = try? self.openOrReuseStoreLocked() else { return }
            try? store.emptyTrash(for: profileId)
        }
    }

    public func fetchWorkspaceActivity(for profileId: UUID, limit: Int = 100) -> [WorkspaceActivityRecord] {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchWorkspaceActivity(for: profileId, limit: limit)) ?? []
        }
    }

    public func fetchWorkspaceActivityAsync(for profileId: UUID, limit: Int = 100) async -> [WorkspaceActivityRecord] {
        await runOnWriteQueueAsync { store in
            guard let store else { return [] }
            return (try? store.fetchWorkspaceActivity(for: profileId, limit: limit)) ?? []
        }
    }

    public func fetchReadyOutboxRecords(limit: Int = 100) -> [SyncOutboxRecord] {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.fetchReadyOutboxRecords(limit: limit)) ?? []
        }
    }

    public func fetchReadyOutboxRecordsAsync(limit: Int = 100) async -> [SyncOutboxRecord] {
        await runOnWriteQueueAsync { store in
            guard let store else { return [] }
            return (try? store.fetchReadyOutboxRecords(limit: limit)) ?? []
        }
    }

    public func pendingOutboxCount() -> Int {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return 0 }
            return (try? store.pendingOutboxCount()) ?? 0
        }
    }

    public func pendingOutboxCountAsync() async -> Int {
        await runOnWriteQueueAsync { store in
            guard let store else { return 0 }
            return (try? store.pendingOutboxCount()) ?? 0
        }
    }

    public func removeOutboxMutations(ids: [String]) {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return }
            try? store.removeOutboxMutations(ids: ids)
        }
    }

    public func removeOutboxMutationsAsync(ids: [String]) async {
        guard !ids.isEmpty else { return }
        await runOnWriteQueueAsync { store in
            guard let store else { return }
            try? store.removeOutboxMutations(ids: ids)
        }
    }

    public func markOutboxRetry(mutationIds: [String], nextRetryAtMs: Int64) {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return }
            try? store.markOutboxRetry(mutationIds: mutationIds, nextRetryAtMs: nextRetryAtMs)
        }
    }

    public func markOutboxRetryAsync(mutationIds: [String], nextRetryAtMs: Int64) async {
        guard !mutationIds.isEmpty else { return }
        await runOnWriteQueueAsync { store in
            guard let store else { return }
            try? store.markOutboxRetry(mutationIds: mutationIds, nextRetryAtMs: nextRetryAtMs)
        }
    }

    public func clearAllOutbox() {
        writeQueue.async { [weak self] in
            guard let self, let store = try? self.openOrReuseStoreLocked() else { return }
            try? store.clearAllOutbox()
        }
    }

    /// Queries the union of referenced PNG asset IDs across live `cards`, `card_revisions`, `trash_items`,
    /// and `sync_outbox` off `@MainActor`, unions them with `extraProtectedIds` (in-memory / unflushed refs),
    /// and prunes only truly unreferenced local files.
    public func pruneUnreferencedAssetsAsync(
        in imageStore: ImageAssetStore,
        extraProtectedIds: Set<String> = []
    ) {
        writeQueue.async { [weak self] in
            guard let self, let store = try? self.openOrReuseStoreLocked() else { return }
            guard var referenced = try? store.allReferencedImageAssetIds() else { return }
            referenced.formUnion(extraProtectedIds)
            imageStore.pruneUnusedAssets(keeping: referenced)
        }
    }

    /// Synchronous variant used by deterministic unit tests.
    public func allReferencedImageAssetIds() -> Set<String> {
        writeQueue.sync {
            guard let store = try? openOrReuseStoreLocked() else { return [] }
            return (try? store.allReferencedImageAssetIds()) ?? []
        }
    }

    // MARK: - Internal Helpers (Must Run Inside `writeQueue`)

    private func openOrReuseStoreLocked() throws -> SummonSQLiteStore {
        if let existing = sqliteStore {
            return existing
        }
        let fm = FileManager.default
        try ensureBaseDirectory(using: fm)
        let opened = try SummonSQLiteStore(fileURL: databaseFileURL)
        self.sqliteStore = opened
        return opened
    }

    private func quarantineCorruptDatabaseLocked(using fm: FileManager) {
        sqliteStore?.db.close()
        sqliteStore = nil
        let stamp = Int64(Date().timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let src = URL(fileURLWithPath: databaseFileURL.path + suffix)
            if fm.fileExists(atPath: src.path) {
                let dst = URL(fileURLWithPath: databaseFileURL.path + ".corrupt-\(stamp)\(suffix)")
                try? fm.moveItem(at: src, to: dst)
            }
        }
    }

    private func importLegacyJSONIntoSQLiteLocked(store: SummonSQLiteStore, using fm: FileManager) -> LoadedWorkspace {
        let baseSnapshot: CanvasStoreSnapshot
        let recoveredFromBackup: Bool
        let loadError: String?

        if fm.fileExists(atPath: storeFileURL.path),
           let decoded = try? decodeJSON(CanvasStoreSnapshot.self, from: storeFileURL) {
            baseSnapshot = decoded
            recoveredFromBackup = false
            loadError = nil
        } else if fm.fileExists(atPath: backupFileURL.path),
                  let backup = try? decodeJSON(CanvasStoreSnapshot.self, from: backupFileURL) {
            baseSnapshot = backup
            recoveredFromBackup = true
            loadError = "Recovered workspace from legacy backup and upgraded storage to SQLite."
        } else {
            baseSnapshot = .makeFirstLaunchSnapshot()
            recoveredFromBackup = false
            loadError = "Legacy store.json could not be read. Started a fresh SQLite store."
        }

        var localSettings: LocalDeviceSettings
        let seededLocalFromLegacy: Bool
        if fm.fileExists(atPath: localFileURL.path),
           let decodedLocal = try? decodeJSON(LocalDeviceSettings.self, from: localFileURL) {
            localSettings = decodedLocal
            seededLocalFromLegacy = false
        } else {
            localSettings = LocalDeviceSettings.seeded(from: baseSnapshot)
            seededLocalFromLegacy = true
        }

        let merged = mergeAndSanitize(portableBase: baseSnapshot, local: &localSettings)
        let syncMeta = LocalSyncDeviceMetadata()

        var batch = SQLiteWriteBatch()
        batch.fullReplacePortable = PortableStoreSnapshot(
            schemaVersion: CanvasStoreSnapshot.currentSchemaVersion,
            profiles: merged.profiles,
            zones: merged.zones,
            cards: merged.cards,
            settings: PortableSettings(from: merged.settings)
        )
        batch.fullReplaceLocal = localSettings
        batch.syncMetadata = syncMeta

        if (try? store.applyBatch(batch)) != nil {
            // Only rename legacy JSON files AFTER SQLite atomic commit succeeds.
            if fm.fileExists(atPath: storeFileURL.path) {
                let migratedURL = baseDirectory.appendingPathComponent("store.json.migrated", isDirectory: false)
                if !fm.fileExists(atPath: migratedURL.path) {
                    try? fm.moveItem(at: storeFileURL, to: migratedURL)
                }
            }
        }

        return LoadedWorkspace(
            snapshot: merged,
            localSettings: localSettings,
            syncMetadata: syncMeta,
            recoveredFromBackup: recoveredFromBackup,
            seededLocalFromLegacy: seededLocalFromLegacy,
            loadError: loadError
        )
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        return try SummonJSONCoding.makeDecoder().decode(type, from: data)
    }

    private func mergeAndSanitize(
        portableBase raw: CanvasStoreSnapshot,
        local: inout LocalDeviceSettings
    ) -> CanvasStoreSnapshot {
        var snapshot = raw
        if snapshot.profiles.isEmpty {
            snapshot.profiles = [Profile(name: "Personal", creationOrder: 0)]
        }

        let validProfileIds = Set(snapshot.profiles.map(\.id))
        snapshot.zones = snapshot.zones.filter { validProfileIds.contains($0.profileId) }
        snapshot.cards = snapshot.cards.compactMap { card in
            guard validProfileIds.contains(card.profileId) else { return nil }
            var copy = card
            if let assetId = copy.imageAssetId, !ImageAssetStore.isValidAssetId(assetId) {
                copy.imageAssetId = nil
            }
            return copy
        }

        let validCardIds = Set(snapshot.cards.map(\.id))

        snapshot.settings.shortcut = local.shortcutsByOS.macos ?? snapshot.settings.shortcut
        snapshot.settings.launchAtLogin = local.launchAtLogin
        snapshot.settings.showInDock = local.showInDockOrTaskbar
        snapshot.settings.autoPasteEnabled = local.autoPasteEnabled
        snapshot.settings.holdToPeekEnabled = local.holdToPeekEnabled
        snapshot.settings.holdToPeekMs = local.holdToPeekMs
        snapshot.settings.peekShortcut = local.peekShortcutsByOS.macos
        snapshot.settings.autoSwitchProfiles = local.autoSwitchProfiles
        snapshot.settings.restorePinsOnLaunch = local.restorePinsOnLaunch
        snapshot.settings.hasCompletedOnboarding = local.hasCompletedOnboarding
        snapshot.settings.developerMode = local.developerMode

        let candidateLastProfile = local.lastSelectedProfileId ?? snapshot.settings.lastSelectedProfileId
        if let lastId = candidateLastProfile, validProfileIds.contains(lastId) {
            snapshot.settings.lastSelectedProfileId = lastId
            local.lastSelectedProfileId = lastId
        } else {
            let oldest = snapshot.profiles.sorted { $0.creationOrder < $1.creationOrder }.first
            snapshot.settings.lastSelectedProfileId = oldest?.id
            local.lastSelectedProfileId = oldest?.id
        }

        let validDrafts = local.drafts.filter { draft in
            validProfileIds.contains(draft.profileId) && validCardIds.contains(draft.cardId)
        }
        local.drafts = validDrafts
        snapshot.drafts = validDrafts

        let prunedOverrides = local.parsedCardOverrides().filter { validCardIds.contains($0.key) }
        local.cardLocalOverrides = LocalDeviceSettings.encodedCardOverrides(prunedOverrides)

        snapshot.schemaVersion = CanvasStoreSnapshot.currentSchemaVersion
        return snapshot
    }

    private func ensureBaseDirectory(using fm: FileManager) throws {
        if !fm.fileExists(atPath: baseDirectory.path) {
            try fm.createDirectory(
                at: baseDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
    }
}
