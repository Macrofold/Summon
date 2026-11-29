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

/// Result of loading the dual-file workspace (`store.json` + `local.json`), including legacy seeding status.
public struct LoadedWorkspace: Sendable {
    public let snapshot: CanvasStoreSnapshot
    public let localSettings: LocalDeviceSettings
    public let recoveredFromBackup: Bool
    public let seededLocalFromLegacy: Bool
    public let loadError: String?
}

/// Crash-safe, sandboxed atomic JSON persistence with backup recovery, strict 0700/0600 permissions,
/// dual-file portable/local separation (`store.json` + `local.json`), and a serial background write queue
/// so autosave & profile switching never stall `@MainActor` (§13.1, §14.2, `STO03`).
public final class CanvasStorePersistence: @unchecked Sendable {
    public let storageLocation: ResolvedStorageLocation
    public let baseDirectory: URL
    public let storeFileURL: URL
    public let backupFileURL: URL
    public let localFileURL: URL
    public let preImportBackupFileURL: URL
    private let writeQueue = DispatchQueue(label: "com.summon.persistence.writer", qos: .utility)

    /// Test hook for verifying §7.2 Unsaved UI and non-destructive draft retention on persistence failure.
    public var simulateWriteFailure: Bool = false

    public init(baseDirectory: URL? = nil) {
        let resolved = StorageLocationResolver.resolve(overrideDirectory: baseDirectory)
        self.storageLocation = resolved
        self.baseDirectory = resolved.baseDirectory
        self.storeFileURL = self.baseDirectory.appendingPathComponent("store.json", isDirectory: false)
        self.backupFileURL = self.baseDirectory.appendingPathComponent("store.json.bak", isDirectory: false)
        self.localFileURL = self.baseDirectory.appendingPathComponent("local.json", isDirectory: false)
        self.preImportBackupFileURL = self.baseDirectory.appendingPathComponent("store.pre-import.bak", isDirectory: false)
    }

    /// Loads `store.json` and `local.json` together, seeding `local.json` from legacy single-file `store.json`
    /// on first run without modifying `store.json`.
    public func loadWorkspace() -> LoadedWorkspace {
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

        let baseSnapshot: CanvasStoreSnapshot
        let recoveredFromBackup: Bool
        let loadError: String?
        let isFirstLaunch: Bool

        if fm.fileExists(atPath: storeFileURL.path) {
            isFirstLaunch = false
            if let decoded = try? decodeJSON(CanvasStoreSnapshot.self, from: storeFileURL) {
                baseSnapshot = decoded
                recoveredFromBackup = false
                loadError = nil
            } else if fm.fileExists(atPath: backupFileURL.path),
                      let backup = try? decodeJSON(CanvasStoreSnapshot.self, from: backupFileURL) {
                baseSnapshot = backup
                recoveredFromBackup = true
                loadError = "Recovered workspace from backup after detecting a damaged store file."
            } else {
                baseSnapshot = .makeFirstLaunchSnapshot()
                recoveredFromBackup = false
                loadError = "Saved data could not be read. Started a fresh session."
            }
        } else {
            isFirstLaunch = true
            baseSnapshot = .makeFirstLaunchSnapshot()
            recoveredFromBackup = false
            loadError = nil
        }

        var localSettings: LocalDeviceSettings
        var seededLocalFromLegacy = false
        var shouldWriteLocalOnLoad = false

        if fm.fileExists(atPath: localFileURL.path),
           let decodedLocal = try? decodeJSON(LocalDeviceSettings.self, from: localFileURL) {
            localSettings = decodedLocal
        } else {
            // Seed from legacy store.json (or first-launch defaults); persist after sanitization below.
            // If local.json existed but was unreadable, silently restore defaults rather than alarming the user.
            localSettings = LocalDeviceSettings.seeded(from: baseSnapshot)
            seededLocalFromLegacy = !isFirstLaunch && !fm.fileExists(atPath: localFileURL.path)
            shouldWriteLocalOnLoad = !isFirstLaunch
        }

        let merged = mergeAndSanitize(portableBase: baseSnapshot, local: &localSettings)

        if isFirstLaunch {
            let portable = PortableStoreSnapshot(
                schemaVersion: CanvasStoreSnapshot.currentSchemaVersion,
                profiles: merged.profiles,
                cards: merged.cards,
                settings: PortableSettings(from: merged.settings)
            )
            try? saveWorkspace(portable: portable, local: localSettings)
        } else if shouldWriteLocalOnLoad {
            try? saveWorkspace(portable: nil, local: localSettings)
        }

        return LoadedWorkspace(
            snapshot: merged,
            localSettings: localSettings,
            recoveredFromBackup: recoveredFromBackup,
            seededLocalFromLegacy: seededLocalFromLegacy,
            loadError: loadError
        )
    }

    /// Legacy single-snapshot loader preserved for existing persistence tests and callers.
    public func loadSnapshot() -> (snapshot: CanvasStoreSnapshot, recoveredFromBackup: Bool, loadError: String?) {
        let loaded = loadWorkspace()
        return (loaded.snapshot, loaded.recoveredFromBackup, loaded.loadError)
    }

    /// Synchronously writes `store.json` and/or `local.json` on the serial persistence queue.
    /// Pass `nil` for either file to skip encoding and disk I/O for that tier.
    public func saveWorkspace(
        portable: PortableStoreSnapshot?,
        local: LocalDeviceSettings?
    ) throws {
        try writeQueue.sync {
            if let portable {
                try writeAtomicJSON(portable, to: storeFileURL, keepBackup: true, backupURL: backupFileURL)
            }
            if let local {
                try writeAtomicJSON(local, to: localFileURL, keepBackup: false)
            }
        }
    }

    /// Enqueues an off-main-thread atomic write of only the dirty tier(s) (`store.json` and/or `local.json`).
    public func saveWorkspaceAsync(
        portable: PortableStoreSnapshot?,
        local: LocalDeviceSettings?,
        completion: @escaping @Sendable (Result<Void, Error>) -> Void
    ) {
        writeQueue.async { [weak self] in
            guard let self else { return }
            do {
                if let portable {
                    try self.writeAtomicJSON(portable, to: self.storeFileURL, keepBackup: true, backupURL: self.backupFileURL)
                }
                if let local {
                    try self.writeAtomicJSON(local, to: self.localFileURL, keepBackup: false)
                }
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
        }
    }

    /// Synchronously writes a combined `CanvasStoreSnapshot` to `store.json` (used by legacy/unit tests).
    public func saveSnapshot(_ snapshot: CanvasStoreSnapshot) throws {
        try writeQueue.sync {
            try writeAtomicJSON(snapshot, to: storeFileURL, keepBackup: true, backupURL: backupFileURL)
        }
    }

    /// Enqueues an off-main-thread save of a combined `CanvasStoreSnapshot` (used by legacy callers).
    public func saveSnapshotAsync(
        _ snapshot: CanvasStoreSnapshot,
        completion: @escaping @Sendable (Result<Void, Error>) -> Void
    ) {
        writeQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.writeAtomicJSON(snapshot, to: self.storeFileURL, keepBackup: true, backupURL: self.backupFileURL)
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
        }
    }

    /// Writes a single overwriting recovery backup (`store.pre-import.bak`) before destructive Replace Workspace import.
    /// Fails closed if `store.json` exists and cannot be durably backed up.
    public func writePreImportBackup() throws {
        try writeQueue.sync {
            if simulateWriteFailure {
                throw PersistenceError.simulatedFailure
            }
            let fm = FileManager.default
            try ensureBaseDirectory(using: fm)
            guard fm.fileExists(atPath: storeFileURL.path) else { return }

            let data = try readCoordinatedData(from: storeFileURL)
            try writeRawAtomic(data: data, to: preImportBackupFileURL, keepBackup: false, backupURL: nil)
        }
    }

    /// Blocks until any previously enqueued async writes have completed (used during orderly Quit / flush).
    public func drainPendingWrites() {
        writeQueue.sync {}
    }

    // MARK: - Single Shared Atomic JSON Writer & Coordinated Reader

    private func writeAtomicJSON<T: Encodable>(
        _ value: T,
        to destinationURL: URL,
        keepBackup: Bool,
        backupURL: URL? = nil
    ) throws {
        if simulateWriteFailure {
            throw PersistenceError.simulatedFailure
        }
        do {
            try ensureBaseDirectory(using: FileManager.default)
            let encoder = SummonJSONCoding.makeEncoder(prettyPrinted: false)
            let data = try encoder.encode(value)
            try writeRawAtomic(data: data, to: destinationURL, keepBackup: keepBackup, backupURL: backupURL)
        } catch let error as PersistenceError {
            throw error
        } catch {
            throw PersistenceError.writeFailed(error.localizedDescription)
        }
    }

    private func writeRawAtomic(
        data: Data,
        to destinationURL: URL,
        keepBackup: Bool,
        backupURL: URL?
    ) throws {
        let fm = FileManager.default
        let tempURL = baseDirectory.appendingPathComponent(
            ".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp",
            isDirectory: false
        )
        defer {
            if fm.fileExists(atPath: tempURL.path) {
                try? fm.removeItem(at: tempURL)
            }
        }

        guard fm.createFile(
            atPath: tempURL.path,
            contents: data,
            attributes: [.posixPermissions: 0o600]
        ) else {
            throw PersistenceError.writeFailed("Unable to create temporary file.")
        }

        let handle = try FileHandle(forWritingTo: tempURL)
        try handle.synchronize()
        try handle.close()

        var coordinatorError: NSError?
        var replaceError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: destinationURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
            do {
                if keepBackup, let backupURL, fm.fileExists(atPath: coordinatedURL.path) {
                    if fm.fileExists(atPath: backupURL.path) {
                        try? fm.removeItem(at: backupURL)
                    }
                    try? fm.copyItem(at: coordinatedURL, to: backupURL)
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)
                }

                _ = try fm.replaceItemAt(
                    coordinatedURL,
                    withItemAt: tempURL,
                    backupItemName: nil,
                    options: .usingNewMetadataOnly
                )
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: coordinatedURL.path)
            } catch {
                replaceError = error
            }
        }
        if let err = coordinatorError ?? replaceError {
            throw PersistenceError.writeFailed(err.localizedDescription)
        }
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try readCoordinatedData(from: url)
        return try SummonJSONCoding.makeDecoder().decode(type, from: data)
    }

    private func readCoordinatedData(from url: URL) throws -> Data {
        var coordinatorError: NSError?
        var readError: Error?
        var loadedData: Data?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatorError) { coordinatedURL in
            do {
                loadedData = try Data(contentsOf: coordinatedURL)
            } catch {
                readError = error
            }
        }
        if let err = coordinatorError ?? readError {
            throw PersistenceError.readFailed(err.localizedDescription)
        }
        guard let data = loadedData else {
            throw PersistenceError.readFailed("Empty or unreadable store file.")
        }
        return data
    }

    /// Merges portable snapshot with `LocalDeviceSettings` and validates structural invariants while intentionally
    /// preserving broken/cross-profile reference occurrences so resolution errors report explicitly (§13.1, A29).
    private func mergeAndSanitize(
        portableBase raw: CanvasStoreSnapshot,
        local: inout LocalDeviceSettings
    ) -> CanvasStoreSnapshot {
        var snapshot = raw
        if snapshot.profiles.isEmpty {
            let personal = Profile(name: "Personal", creationOrder: 0)
            snapshot.profiles = [personal]
        }

        let validProfileIds = Set(snapshot.profiles.map(\.id))

        snapshot.cards = snapshot.cards.compactMap { card in
            guard validProfileIds.contains(card.profileId) else { return nil }
            var copy = card
            if let assetId = copy.imageAssetId, !ImageAssetStore.isValidAssetId(assetId) {
                copy.imageAssetId = nil
            }
            return copy
        }

        let validCardIds = Set(snapshot.cards.map(\.id))

        // Overlay machine-local settings from local.json onto in-memory AppSettings
        snapshot.settings.shortcut = local.shortcutsByOS.macos ?? snapshot.settings.shortcut
        snapshot.settings.launchAtLogin = local.launchAtLogin
        snapshot.settings.showInDock = local.showInDockOrTaskbar
        snapshot.settings.autoPasteEnabled = local.autoPasteEnabled

        let candidateLastProfile = local.lastSelectedProfileId ?? snapshot.settings.lastSelectedProfileId
        if let lastId = candidateLastProfile, validProfileIds.contains(lastId) {
            snapshot.settings.lastSelectedProfileId = lastId
            local.lastSelectedProfileId = lastId
        } else {
            let oldest = snapshot.profiles.sorted { $0.creationOrder < $1.creationOrder }.first
            snapshot.settings.lastSelectedProfileId = oldest?.id
            local.lastSelectedProfileId = oldest?.id
        }

        // Filter drafts & prune orphaned local card overrides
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
