import Foundation

public enum StorageBackingKind: Equatable, Sendable {
    case sharedAppGroup(groupId: String)
    case localApplicationSupport
    case customDirectory

    public var displayName: String {
        switch self {
        case .sharedAppGroup:
            return "Shared App Group (Unified)"
        case .localApplicationSupport:
            return "Local App Container"
        case .customDirectory:
            return "Custom Directory"
        }
    }
}

public struct ResolvedStorageLocation: Equatable, Sendable {
    public let baseDirectory: URL
    public let backingKind: StorageBackingKind
    public let migratedFromLegacyPath: String?

    public init(baseDirectory: URL, backingKind: StorageBackingKind, migratedFromLegacyPath: String?) {
        self.baseDirectory = baseDirectory
        self.backingKind = backingKind
        self.migratedFromLegacyPath = migratedFromLegacyPath
    }
}

/// Resolves the canonical local storage directory for Summon (both Mac App Store and Direct builds).
///
/// Resolution order:
/// 1. Explicit `overrideDirectory` (used by unit tests).
/// 2. Signed macOS App Group container (`~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/`),
///    verified to have a valid 10-character Apple Team ID prefix AND verified writable.
/// 3. Fallback to `Application Support/Summon/` (unsigned local dev builds / CI).
///
/// When resolving into a fresh App Group container for the first time, performs a safe one-time copy
/// of any existing legacy `store.json`, `store.json.bak`, and `assets/` from `Application Support/Summon/`
/// without deleting the legacy directory (leaving a `.migrated-to-app-group` marker for rollback safety).
public enum StorageLocationResolver {
    public static let appGroupInfoPlistKey = "SummonAppGroupIdentifier"
    public static let subdirectoryName = "Summon"
    public static let migrationMarkerFilename = ".migrated-to-app-group"

    /// Validates that a macOS App Group identifier begins with a real 10-char uppercase alphanumeric Team ID + `.`.
    public static func isValidMacOSAppGroupIdentifier(_ candidate: String?) -> Bool {
        guard let candidate, !candidate.isEmpty else { return false }
        let parts = candidate.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let teamPrefix = parts[0]
        let groupSuffix = parts[1]
        guard teamPrefix.count == 10, !groupSuffix.isEmpty else { return false }
        return teamPrefix.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) // 0-9
                || (scalar.value >= 65 && scalar.value <= 90) // A-Z
        }
    }

    /// Resolves storage directory and runs one-time migration from legacy Application Support if applicable.
    public static func resolve(
        overrideDirectory: URL? = nil,
        bundle: Bundle = .main,
        appGroupIdentifierOverride: String? = nil,
        fileManager: FileManager = .default,
        containerURLProvider: ((String) -> URL?)? = nil,
        legacyDirectoryOverride: URL? = nil
    ) -> ResolvedStorageLocation {
        if let overrideDirectory {
            return ResolvedStorageLocation(
                baseDirectory: overrideDirectory,
                backingKind: .customDirectory,
                migratedFromLegacyPath: nil
            )
        }

        let legacyDir = legacyDirectoryOverride ?? defaultApplicationSupportDirectory(using: fileManager)
        let configuredGroupId = appGroupIdentifierOverride
            ?? (bundle.object(forInfoDictionaryKey: appGroupInfoPlistKey) as? String)

        if isValidMacOSAppGroupIdentifier(configuredGroupId),
           let groupId = configuredGroupId {
            let provider = containerURLProvider ?? { id in
                fileManager.containerURL(forSecurityApplicationGroupIdentifier: id)
            }
            if let groupRoot = provider(groupId) {
                let sharedBase = groupRoot.appendingPathComponent(subdirectoryName, isDirectory: true)
                if isDirectoryWritable(sharedBase, using: fileManager) {
                    let migratedSource = migrateLegacyDataIfNeeded(
                        from: legacyDir,
                        to: sharedBase,
                        using: fileManager
                    )
                    return ResolvedStorageLocation(
                        baseDirectory: sharedBase,
                        backingKind: .sharedAppGroup(groupId: groupId),
                        migratedFromLegacyPath: migratedSource
                    )
                }
            }
        }

        return ResolvedStorageLocation(
            baseDirectory: legacyDir,
            backingKind: .localApplicationSupport,
            migratedFromLegacyPath: nil
        )
    }

    public static func defaultApplicationSupportDirectory(using fm: FileManager = .default) -> URL {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport.appendingPathComponent(subdirectoryName, isDirectory: true)
    }

    /// Ensures `directory` exists (with 0700 perms) and verifies write access with an atomic probe file.
    private static func isDirectoryWritable(_ directory: URL, using fm: FileManager) -> Bool {
        do {
            if !fm.fileExists(atPath: directory.path) {
                try fm.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            }
            let probe = directory.appendingPathComponent(".write-probe-\(UUID().uuidString)")
            guard fm.createFile(atPath: probe.path, contents: Data(), attributes: [.posixPermissions: 0o600]) else {
                return false
            }
            try? fm.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }

    /// Crash-safe one-time migration from `legacyDir` into `destinationDir`.
    /// Runs ONLY when `destinationDir` has neither `summon.sqlite` nor `store.json` yet, and `legacyDir`
    /// contains `summon.sqlite` or `store.json`. Copies assets first, then atomically commits the store,
    /// leaving the legacy folder intact with a `.migrated-to-app-group` marker.
    @discardableResult
    public static func migrateLegacyDataIfNeeded(
        from legacyDir: URL,
        to destinationDir: URL,
        using fm: FileManager = .default
    ) -> String? {
        let legacyResolved = legacyDir.standardizedFileURL.resolvingSymlinksInPath()
        let destResolved = destinationDir.standardizedFileURL.resolvingSymlinksInPath()
        guard legacyResolved != destResolved else { return nil }

        let destSQLite = destinationDir.appendingPathComponent("summon.sqlite", isDirectory: false)
        let destStore = destinationDir.appendingPathComponent("store.json", isDirectory: false)
        let legacySQLite = legacyDir.appendingPathComponent("summon.sqlite", isDirectory: false)
        let legacyStore = legacyDir.appendingPathComponent("store.json", isDirectory: false)
        let markerFile = legacyDir.appendingPathComponent(migrationMarkerFilename, isDirectory: false)

        let hasLegacySQLite = fm.fileExists(atPath: legacySQLite.path)
        let hasLegacyJSON = fm.fileExists(atPath: legacyStore.path)

        // Never overwrite an already-populated shared store; never re-run if already migrated.
        guard !fm.fileExists(atPath: destSQLite.path),
              !fm.fileExists(atPath: destStore.path),
              (hasLegacySQLite || hasLegacyJSON),
              !fm.fileExists(atPath: markerFile.path) else {
            return nil
        }

        do {
            try fm.createDirectory(
                at: destinationDir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )

            // 1. Copy SHA-256 label image assets AND File Board Managed Vault files first so cards never reference missing files
            for subdir in ["assets", "vault"] {
                let legacySubdir = legacyDir.appendingPathComponent(subdir, isDirectory: true)
                let destSubdir = destinationDir.appendingPathComponent(subdir, isDirectory: true)
                if fm.fileExists(atPath: legacySubdir.path) {
                    try fm.createDirectory(
                        at: destSubdir,
                        withIntermediateDirectories: true,
                        attributes: [.posixPermissions: 0o700]
                    )
                    let files = try fm.contentsOfDirectory(
                        at: legacySubdir,
                        includingPropertiesForKeys: [.isRegularFileKey],
                        options: [.skipsHiddenFiles]
                    )
                    for file in files {
                        let target = destSubdir.appendingPathComponent(file.lastPathComponent, isDirectory: false)
                        if !fm.fileExists(atPath: target.path) {
                            try fm.copyItem(at: file, to: target)
                            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
                        }
                    }
                }
            }

            // 2. Migrate unified summon.sqlite (via clean checkpointed VACUUM INTO when openable) or legacy store.json
            if hasLegacySQLite {
                let tempDB = destinationDir.appendingPathComponent(".migrate-\(UUID().uuidString).sqlite", isDirectory: false)
                defer { try? fm.removeItem(at: tempDB) }
                if let sourceDB = try? SQLiteDatabase(fileURL: legacySQLite) {
                    sourceDB.checkpointTruncate()
                    try sourceDB.vacuumInto(destinationURL: tempDB)
                    sourceDB.close()
                    _ = try fm.replaceItemAt(destSQLite, withItemAt: tempDB, backupItemName: nil, options: .usingNewMetadataOnly)
                } else {
                    try fm.copyItem(at: legacySQLite, to: tempDB)
                    _ = try fm.replaceItemAt(destSQLite, withItemAt: tempDB, backupItemName: nil, options: .usingNewMetadataOnly)
                    // Preserve any uncheckpointed WAL/SHM sidecars when raw-copying a busy/unopenable legacy DB.
                    for suffix in ["-wal", "-shm"] {
                        let legacySidecar = URL(fileURLWithPath: legacySQLite.path + suffix)
                        let destSidecar = URL(fileURLWithPath: destSQLite.path + suffix)
                        if fm.fileExists(atPath: legacySidecar.path) {
                            try? fm.removeItem(at: destSidecar)
                            try? fm.copyItem(at: legacySidecar, to: destSidecar)
                            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destSidecar.path)
                        }
                    }
                }
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destSQLite.path)
            } else if hasLegacyJSON {
                guard let storeData = try? Data(contentsOf: legacyStore), !storeData.isEmpty else {
                    return nil
                }

                let legacyBackup = legacyDir.appendingPathComponent("store.json.bak", isDirectory: false)
                let destBackup = destinationDir.appendingPathComponent("store.json.bak", isDirectory: false)
                if fm.fileExists(atPath: legacyBackup.path), !fm.fileExists(atPath: destBackup.path) {
                    try? fm.copyItem(at: legacyBackup, to: destBackup)
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destBackup.path)
                }

                let legacyLocal = legacyDir.appendingPathComponent("local.json", isDirectory: false)
                let destLocal = destinationDir.appendingPathComponent("local.json", isDirectory: false)
                if fm.fileExists(atPath: legacyLocal.path), !fm.fileExists(atPath: destLocal.path) {
                    try? fm.copyItem(at: legacyLocal, to: destLocal)
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destLocal.path)
                }

                let tempStore = destinationDir.appendingPathComponent(".migrate.\(UUID().uuidString).tmp", isDirectory: false)
                defer {
                    if fm.fileExists(atPath: tempStore.path) {
                        try? fm.removeItem(at: tempStore)
                    }
                }
                guard fm.createFile(atPath: tempStore.path, contents: storeData, attributes: [.posixPermissions: 0o600]) else {
                    return nil
                }
                let handle = try FileHandle(forWritingTo: tempStore)
                try handle.synchronize()
                try handle.close()

                _ = try fm.replaceItemAt(
                    destStore,
                    withItemAt: tempStore,
                    backupItemName: nil,
                    options: .usingNewMetadataOnly
                )
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destStore.path)
            }

            // 3. Drop non-destructive marker in legacy directory so rollback remains possible
            let markerBody = Data("Migrated to \(destinationDir.path) at \(ISO8601DateFormatter().string(from: Date()))\n".utf8)
            fm.createFile(atPath: markerFile.path, contents: markerBody, attributes: [.posixPermissions: 0o600])

            return legacyDir.path
        } catch {
            return nil
        }
    }
}
