import Foundation

// MARK: - Export & Import Configuration Models (STO04)

public enum ExportScope: Equatable, Hashable, Sendable {
    case workspace
    case profile(UUID)

    public var wireValue: String {
        switch self {
        case .workspace: return "workspace"
        case .profile: return "profile"
        }
    }
}

public struct ExportOptions: Equatable, Sendable {
    public var sanitizeForSharing: Bool
    public var clearTerminalCommands: Bool
    public var clearPrivateBrowserURLs: Bool
    public var stripPresets: Bool
    public var omitImages: Bool

    public init(
        sanitizeForSharing: Bool = false,
        clearTerminalCommands: Bool = false,
        clearPrivateBrowserURLs: Bool = false,
        stripPresets: Bool = false,
        omitImages: Bool = false
    ) {
        self.sanitizeForSharing = sanitizeForSharing
        self.clearTerminalCommands = clearTerminalCommands
        self.clearPrivateBrowserURLs = clearPrivateBrowserURLs
        self.stripPresets = stripPresets
        self.omitImages = omitImages
    }
}

public enum ImportMode: String, CaseIterable, Identifiable, Equatable, Sendable {
    case importAsNewProfiles
    case addIntoActiveProfile
    case replaceWorkspace

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .importAsNewProfiles: return "Import as New Profile(s)"
        case .addIntoActiveProfile: return "Add Cards Into Active Profile"
        case .replaceWorkspace: return "Replace Entire Workspace"
        }
    }

    public var subtitle: String {
        switch self {
        case .importAsNewProfiles:
            return "Safe default. Adds imported profiles alongside your existing boards without altering them."
        case .addIntoActiveProfile:
            return "Adds all imported cards into your current profile with fresh IDs and preserved @ references."
        case .replaceWorkspace:
            return "Replaces all profiles, cards, and portable appearance settings after saving a local backup."
        }
    }
}

public struct ImportOptions: Equatable, Sendable {
    public var mode: ImportMode
    public var importCustomThemes: Bool
    public var applyImportedActiveTheme: Bool

    public init(
        mode: ImportMode = .importAsNewProfiles,
        importCustomThemes: Bool = true,
        applyImportedActiveTheme: Bool = false
    ) {
        self.mode = mode
        self.importCustomThemes = importCustomThemes
        self.applyImportedActiveTheme = applyImportedActiveTheme
    }
}

/// Canonical single-file portable export envelope (`.summon.json`, `exportVersion: 1`).
public struct SummonExportEnvelope: Codable, Equatable, Sendable {
    public static let canonicalFormat = "summon-export"
    public static let currentExportVersion = 1

    public var format: String
    public var exportVersion: Int
    public var schemaVersion: Int
    public var exportScope: String
    public var exportedAt: Date
    public var sourcePlatform: String
    public var sanitized: Bool
    public var profiles: [Profile]
    public var zones: [SpatialZone]
    public var cards: [Card]
    public var appearance: PortableSettings?
    public var customThemes: [CustomTheme]
    public var embeddedAssets: [String: String]
    public var embeddedVaultAssets: [String: EmbeddedVaultAsset]

    public init(
        format: String = SummonExportEnvelope.canonicalFormat,
        exportVersion: Int = SummonExportEnvelope.currentExportVersion,
        schemaVersion: Int = CanvasStoreSnapshot.currentSchemaVersion,
        exportScope: String,
        exportedAt: Date = Date(),
        sourcePlatform: String = "macos",
        sanitized: Bool = false,
        profiles: [Profile],
        zones: [SpatialZone] = [],
        cards: [Card],
        appearance: PortableSettings?,
        customThemes: [CustomTheme],
        embeddedAssets: [String: String],
        embeddedVaultAssets: [String: EmbeddedVaultAsset] = [:]
    ) {
        self.format = format
        self.exportVersion = exportVersion
        self.schemaVersion = schemaVersion
        self.exportScope = exportScope
        self.exportedAt = exportedAt
        self.sourcePlatform = sourcePlatform
        self.sanitized = sanitized
        self.profiles = profiles
        self.zones = zones
        self.cards = cards
        self.appearance = appearance
        self.customThemes = customThemes
        self.embeddedAssets = embeddedAssets
        self.embeddedVaultAssets = embeddedVaultAssets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try c.decode(String.self, forKey: .format)
        self.exportVersion = try c.decode(Int.self, forKey: .exportVersion)
        self.schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        self.exportScope = try c.decodeIfPresent(String.self, forKey: .exportScope) ?? "workspace"
        self.exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        self.sourcePlatform = try c.decodeIfPresent(String.self, forKey: .sourcePlatform) ?? "unknown"
        self.sanitized = try c.decodeIfPresent(Bool.self, forKey: .sanitized) ?? false
        self.profiles = try c.decode([Profile].self, forKey: .profiles)
        self.zones = try c.decodeIfPresent([SpatialZone].self, forKey: .zones) ?? []
        self.cards = try c.decode([Card].self, forKey: .cards)
        self.appearance = try c.decodeIfPresent(PortableSettings.self, forKey: .appearance)
        self.customThemes = try c.decodeIfPresent([CustomTheme].self, forKey: .customThemes) ?? []
        self.embeddedAssets = try c.decodeIfPresent([String: String].self, forKey: .embeddedAssets) ?? [:]
        self.embeddedVaultAssets = try c.decodeIfPresent([String: EmbeddedVaultAsset].self, forKey: .embeddedVaultAssets) ?? [:]
    }
}

public struct ImportPreviewSummary: Equatable, Sendable {
    public let exportScope: String
    public let isWorkspaceScope: Bool
    public let exportedAt: Date
    public let sourcePlatform: String
    public let isRawStoreRecovery: Bool
    public let profileCount: Int
    public let singleProfileName: String?
    public let zoneCount: Int
    public let snippetCount: Int
    public let terminalCount: Int
    public let browserCount: Int
    public let cardCountsByType: [CardType: Int]
    public let embeddedImageCount: Int
    public let embeddedVaultFileCount: Int
    public let skippedInvalidAssetCount: Int
    public let customThemeCount: Int
    public let orphanCardsDropped: Int
    public let missingTerminalPathCount: Int
    public let crossOSTerminalShellCount: Int
    public let danglingReferenceCount: Int
    public let cyclicReferenceCount: Int

    public var totalCardCount: Int {
        cardCountsByType.values.reduce(0, +)
    }

    public var canAddIntoActiveProfile: Bool {
        profileCount == 1
    }

    public var canReplaceWorkspace: Bool {
        isWorkspaceScope
    }
}

public struct ValidatedImportPayload: Equatable, Sendable {
    public let envelope: SummonExportEnvelope
    public let summary: ImportPreviewSummary
    public let advisories: [String]
}

public struct StagedImportAssets: Equatable, Sendable {
    public let assetIdRemap: [String: String]
    public let importedCount: Int
    public let skippedCount: Int

    public static let empty = StagedImportAssets(assetIdRemap: [:], importedCount: 0, skippedCount: 0)
}

public struct ImportCommitResult: Equatable, Sendable {
    public let importedProfileCount: Int
    public let importedCardCount: Int
    public let importedImageCount: Int
    public let skippedImageCount: Int
    public let importedThemeCount: Int
    public let firstImportedProfileId: UUID?
}

public enum WorkspaceExchangeError: LocalizedError, Equatable, Sendable {
    case fileTooLarge(maxMegabytes: Int)
    case unreadableFile(String)
    case invalidFormat
    case unsupportedExportVersion(Int)
    case unsupportedSchemaVersion(Int)
    case emptyProfiles
    case profileNotFound
    case preImportBackupFailed(String)
    case writeFailed(String)
    case basicPlanLimitReached(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let maxMB):
            return "Import file exceeds the \(maxMB) MB safety limit."
        case .unreadableFile(let detail):
            return "Could not read the selected file: \(detail)"
        case .invalidFormat:
            return "Selected file is not a valid Summon export."
        case .unsupportedExportVersion(let version):
            return "This file uses export format v\(version), which requires a newer version of Summon."
        case .unsupportedSchemaVersion(let version):
            return "This file uses workspace schema v\(version), which requires a newer version of Summon."
        case .emptyProfiles:
            return "The selected export file contains no profiles."
        case .profileNotFound:
            return "The selected profile could not be found."
        case .preImportBackupFailed(let detail):
            return "Could not save a pre-import safety backup (\(detail)). Import cancelled; your workspace was not changed."
        case .writeFailed(let detail):
            return "Could not write the export file: \(detail)"
        case .basicPlanLimitReached(let detail):
            return detail
        }
    }
}

/// Off-main-actor `.summon.json` export, validation, and embedded asset staging service (`STO04`).
///
/// All methods are pure or file-I/O-only and safe to execute on background tasks before committing
/// validated payloads on `@MainActor` inside `CanvasStore`.
public enum WorkspaceExchangeService {
    public static let maxImportFileBytes = 100 * 1024 * 1024 // 100 MB safety cap

    /// Builds a clean default export filename (`Summon-Workspace-YYYY-MM-DD.summon.json` or profile-scoped equivalent).
    public static func suggestedFilename(
        for scope: ExportScope,
        profileName: String?,
        date: Date = Date()
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let dateStamp = formatter.string(from: date)

        switch scope {
        case .workspace:
            return "Summon-Workspace-\(dateStamp).summon.json"
        case .profile:
            let safeName = sanitizeFilenameSegment(profileName ?? "Profile")
            return "Summon-\(safeName)-\(dateStamp).summon.json"
        }
    }

    /// Encodes a portable `.summon.json` payload off-main-actor from a coherent state snapshot.
    /// Reads referenced `assets/<sha256>.png` and `vault/<sha256>.<ext>` files unless `options.omitImages` is true.
    public static func buildExportData(
        scope: ExportScope,
        profiles: [Profile],
        zones: [SpatialZone] = [],
        cards: [Card],
        portableSettings: PortableSettings,
        imageStore: ImageAssetStore,
        options: ExportOptions = ExportOptions(),
        exportedAt: Date = Date()
    ) throws -> Data {
        let scopedProfiles: [Profile]
        let scopedZones: [SpatialZone]
        let scopedCardsRaw: [Card]
        let scopedAppearance: PortableSettings?
        let scopedCustomThemes: [CustomTheme]

        switch scope {
        case .workspace:
            scopedProfiles = profiles.sorted { $0.creationOrder < $1.creationOrder }
            let validProfileIds = Set(scopedProfiles.map(\.id))
            scopedZones = zones
                .filter { validProfileIds.contains($0.profileId) }
                .sorted { ($0.zIndex, $0.id.uuidString) < ($1.zIndex, $1.id.uuidString) }
            scopedCardsRaw = cards
                .filter { validProfileIds.contains($0.profileId) }
                .sorted(by: Card.compareByTitleAndID)
            // Keep top-level `customThemes` as the single canonical array in `.summon.json` (no duplicate bloat).
            var appearanceWithoutDuplicateThemes = portableSettings
            appearanceWithoutDuplicateThemes.customThemes = []
            scopedAppearance = appearanceWithoutDuplicateThemes
            scopedCustomThemes = portableSettings.customThemes

        case .profile(let profileId):
            guard let targetProfile = profiles.first(where: { $0.id == profileId }) else {
                throw WorkspaceExchangeError.profileNotFound
            }
            scopedProfiles = [targetProfile]
            scopedZones = zones
                .filter { $0.profileId == profileId }
                .sorted { ($0.zIndex, $0.id.uuidString) < ($1.zIndex, $1.id.uuidString) }
            scopedCardsRaw = cards
                .filter { $0.profileId == profileId }
                .sorted(by: Card.compareByTitleAndID)
            scopedAppearance = nil
            var referencedThemeIds = Set<String>()
            referencedThemeIds.insert(targetProfile.themeSettings?.themeId ?? portableSettings.themeId)
            for card in scopedCardsRaw {
                if card.appearance?.source == .theme, let tid = card.appearance?.themeId {
                    referencedThemeIds.insert(tid)
                }
            }
            for zone in scopedZones {
                if zone.appearance?.source == .theme, let tid = zone.appearance?.themeId {
                    referencedThemeIds.insert(tid)
                }
            }
            scopedCustomThemes = portableSettings.customThemes.filter { referencedThemeIds.contains($0.id) }
        }

        let sanitizedCards: [Card] = scopedCardsRaw.map { card in
            CardBehaviorRegistry.sanitizeForSharing(card, options: options)
        }

        var embeddedAssets: [String: String] = [:]
        var embeddedVaultAssets: [String: EmbeddedVaultAsset] = [:]
        if !options.omitImages {
            let uniqueAssetIds = Set(sanitizedCards.compactMap(\.imageAssetId).filter(ImageAssetStore.isValidAssetId))
            for assetId in uniqueAssetIds.sorted() {
                if let assetURL = imageStore.assetURL(for: assetId),
                   let pngData = try? Data(contentsOf: assetURL, options: [.mappedIfSafe]),
                   !pngData.isEmpty {
                    embeddedAssets[assetId] = pngData.base64EncodedString()
                }
            }

            var vaultMetaBySha: [String: (ext: String, mime: String)] = [:]
            for card in sanitizedCards where card.cardType == .fileBoard {
                if let payload = card.typePayload.fileBoardPayload {
                    for item in payload.items where item.mode == .managed {
                        if let sha = item.assetSha256, ImageAssetStore.isValidAssetId(sha) {
                            let ext = ImageAssetStore.sanitizeVaultExtension(item.fileExt)
                            vaultMetaBySha[sha] = (ext, item.mimeType)
                        }
                    }
                }
            }
            for (sha, meta) in vaultMetaBySha.sorted(by: { $0.key < $1.key }) {
                if let url = imageStore.findVaultAssetURL(for: sha, preferredExtension: meta.ext),
                   let fileData = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                   !fileData.isEmpty,
                   fileData.count <= ImageAssetStore.maxVaultFileBytes {
                    let actualExt = ImageAssetStore.sanitizeVaultExtension(url.pathExtension)
                    embeddedVaultAssets[sha] = EmbeddedVaultAsset(
                        base64: fileData.base64EncodedString(),
                        mimeType: meta.mime,
                        fileExt: actualExt
                    )
                }
            }
        }

        let envelope = SummonExportEnvelope(
            exportScope: scope.wireValue,
            exportedAt: exportedAt,
            sourcePlatform: "macos",
            sanitized: options.sanitizeForSharing,
            profiles: scopedProfiles,
            zones: scopedZones,
            cards: sanitizedCards,
            appearance: scopedAppearance,
            customThemes: scopedCustomThemes,
            embeddedAssets: embeddedAssets,
            embeddedVaultAssets: embeddedVaultAssets
        )

        let encoder = SummonJSONCoding.makeEncoder(prettyPrinted: true)
        return try encoder.encode(envelope)
    }

    /// Writes encoded `.summon.json` bytes atomically to a user-selected `NSSavePanel` URL.
    /// Uses `Data.write(to:options:.atomic)` rather than sibling `.tmp` files so writes succeed inside
    /// Mac App Store `com.apple.security.files.user-selected.read-write` sandbox grants.
    public static func writeExportData(_ data: Data, to url: URL) throws {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            throw WorkspaceExchangeError.writeFailed(error.localizedDescription)
        }
    }

    /// Stage 1: Inspects and validates an import file off-main-actor without mutating any live workspace state.
    public static func inspectImportFile(
        at url: URL,
        homeDirectory: String = NSHomeDirectory(),
        directoryExists: (String) -> Bool = TerminalPathNormalizer.defaultDirectoryExists
    ) throws -> ValidatedImportPayload {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }

        let resolved = url.resolvingSymlinksInPath()
        let attrs = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard attrs?.isRegularFile == true else {
            throw WorkspaceExchangeError.unreadableFile("Selected item is not a regular file.")
        }
        if let size = attrs?.fileSize, size > maxImportFileBytes {
            throw WorkspaceExchangeError.fileTooLarge(maxMegabytes: maxImportFileBytes / (1024 * 1024))
        }

        let data: Data
        do {
            data = try Data(contentsOf: resolved, options: [.mappedIfSafe])
        } catch {
            throw WorkspaceExchangeError.unreadableFile(error.localizedDescription)
        }
        return try inspectImportData(data, homeDirectory: homeDirectory, directoryExists: directoryExists)
    }

    private struct EnvelopeHeaderProbe: Decodable {
        let format: String?
        let exportVersion: Int?
        let schemaVersion: Int?
    }

    /// Stage 1 core validator operating on in-memory UTF-8 JSON bytes (shared by file import and unit tests).
    public static func inspectImportData(
        _ data: Data,
        homeDirectory: String = NSHomeDirectory(),
        directoryExists: (String) -> Bool = TerminalPathNormalizer.defaultDirectoryExists
    ) throws -> ValidatedImportPayload {
        guard data.count <= maxImportFileBytes else {
            throw WorkspaceExchangeError.fileTooLarge(maxMegabytes: maxImportFileBytes / (1024 * 1024))
        }
        guard !data.isEmpty else {
            throw WorkspaceExchangeError.invalidFormat
        }

        let decoder = SummonJSONCoding.makeDecoder()

        // Lightweight header probe avoids allocating massive Objective-C NSDictionary trees for 50 MB Base64 files
        guard let probe = try? decoder.decode(EnvelopeHeaderProbe.self, from: data) else {
            throw WorkspaceExchangeError.invalidFormat
        }

        let rawEnvelope: SummonExportEnvelope
        let isRawRecovery: Bool

        if let format = probe.format {
            guard format == SummonExportEnvelope.canonicalFormat else {
                throw WorkspaceExchangeError.invalidFormat
            }
            if let exportVersion = probe.exportVersion,
               exportVersion > SummonExportEnvelope.currentExportVersion {
                throw WorkspaceExchangeError.unsupportedExportVersion(exportVersion)
            }
            if let schemaVersion = probe.schemaVersion,
               schemaVersion > CanvasStoreSnapshot.currentSchemaVersion {
                throw WorkspaceExchangeError.unsupportedSchemaVersion(schemaVersion)
            }
            do {
                rawEnvelope = try decoder.decode(SummonExportEnvelope.self, from: data)
                isRawRecovery = false
            } catch {
                throw WorkspaceExchangeError.invalidFormat
            }
        } else {
            if let schemaVersion = probe.schemaVersion,
               schemaVersion > CanvasStoreSnapshot.currentSchemaVersion {
                throw WorkspaceExchangeError.unsupportedSchemaVersion(schemaVersion)
            }
            guard let snapshot = try? decoder.decode(CanvasStoreSnapshot.self, from: data) else {
                throw WorkspaceExchangeError.invalidFormat
            }
            var portableAppearance = PortableSettings(from: snapshot.settings)
            let themes = portableAppearance.customThemes
            portableAppearance.customThemes = []
            rawEnvelope = SummonExportEnvelope(
                exportScope: "workspace",
                exportedAt: Date(),
                sourcePlatform: "recovery-backup",
                sanitized: false,
                profiles: snapshot.profiles,
                zones: snapshot.zones,
                cards: snapshot.cards,
                appearance: portableAppearance,
                customThemes: themes,
                embeddedAssets: [:]
            )
            isRawRecovery = true
        }

        // Deduplicate profiles, zones & cards defensively by ID (first-wins) so untrusted/hand-edited JSON can never trap
        var seenProfileIds = Set<UUID>()
        let uniqueProfiles = rawEnvelope.profiles.filter { seenProfileIds.insert($0.id).inserted }
        guard !uniqueProfiles.isEmpty else {
            throw WorkspaceExchangeError.emptyProfiles
        }

        let validProfileIds = seenProfileIds
        var seenZoneIds = Set<UUID>()
        let survivingZones = rawEnvelope.zones.filter {
            validProfileIds.contains($0.profileId) && seenZoneIds.insert($0.id).inserted
        }

        // Filter out orphan cards whose profileId is absent from imported profiles & deduplicate card IDs
        var seenCardIds = Set<UUID>()
        var survivingCards: [Card] = []
        survivingCards.reserveCapacity(rawEnvelope.cards.count)
        var orphanCount = 0
        for card in rawEnvelope.cards {
            if !validProfileIds.contains(card.profileId) {
                orphanCount += 1
                continue
            }
            if seenCardIds.insert(card.id).inserted {
                survivingCards.append(card)
            }
        }

        // Validate embedded asset keys (strict 64-char lowercase hex)
        var validEmbeddedAssets: [String: String] = [:]
        var validEmbeddedVaultAssets: [String: EmbeddedVaultAsset] = [:]
        var skippedInvalidAssetCount = 0
        for (assetId, base64) in rawEnvelope.embeddedAssets {
            if ImageAssetStore.isValidAssetId(assetId), !base64.isEmpty {
                validEmbeddedAssets[assetId] = base64
            } else {
                skippedInvalidAssetCount += 1
            }
        }
        for (sha, vaultAsset) in rawEnvelope.embeddedVaultAssets {
            if ImageAssetStore.isValidAssetId(sha), !vaultAsset.base64.isEmpty {
                validEmbeddedVaultAssets[sha] = vaultAsset
            } else {
                skippedInvalidAssetCount += 1
            }
        }

        // Audit cards in O(V + E): counts, missing/cross-profile/self refs, 3-color DFS cycles, and cross-OS Terminal advisories
        var cardCountsByType: [CardType: Int] = [:]
        var missingTerminalPaths = 0
        var crossOSShells = 0
        var danglingRefs = 0

        let cardsById = Dictionary(survivingCards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var refCardIdsByProfile: [UUID: [UUID]] = [:]

        for card in survivingCards {
            cardCountsByType[card.cardType, default: 0] += 1
            let outgoing = card.allOutgoingReferencedCardIds
            if !outgoing.isEmpty {
                refCardIdsByProfile[card.profileId, default: []].append(card.id)
                for targetId in outgoing {
                    guard let target = cardsById[targetId] else {
                        danglingRefs += 1
                        continue
                    }
                    if target.profileId != card.profileId {
                        danglingRefs += 1
                    }
                }
            }
            if card.cardType == .terminal {
                let resolution = TerminalPathNormalizer.resolveEffectiveConfig(
                    for: card,
                    localOverride: nil,
                    homeDirectory: homeDirectory,
                    directoryExists: directoryExists
                )
                if resolution.isFallbackToHome {
                    missingTerminalPaths += 1
                }
                if resolution.isUnsupportedOnCurrentOS {
                    crossOSShells += 1
                }
            }
        }

        let cyclicRefs = countCyclicReferencesLinear(cardIdsByProfile: refCardIdsByProfile, cardsById: cardsById)

        var advisories: [String] = []
        if isRawRecovery {
            advisories.append("Detected raw local store.json backup (label images are not embedded in raw store backups).")
        }
        if missingTerminalPaths > 0 {
            advisories.append("\(missingTerminalPaths) terminal \(missingTerminalPaths == 1 ? "card uses" : "cards use") a working directory not found on this Mac (will safely fall back to Home with a 1-click local override).")
        }
        if crossOSShells > 0 {
            advisories.append("\(crossOSShells) terminal \(crossOSShells == 1 ? "card targets" : "cards target") a Windows shell (will use your macOS default shell while preserving the setting).")
        }
        if skippedInvalidAssetCount > 0 {
            advisories.append("\(skippedInvalidAssetCount) embedded image \(skippedInvalidAssetCount == 1 ? "entry had" : "entries had") an invalid asset ID and will be skipped.")
        }
        if orphanCount > 0 {
            advisories.append("\(orphanCount) orphan \(orphanCount == 1 ? "card" : "cards") with unknown profile IDs were ignored.")
        }
        if danglingRefs > 0 {
            advisories.append("\(danglingRefs) broken or cross-profile @ \(danglingRefs == 1 ? "reference was" : "references were") detected and will remain visible for repair.")
        }
        if cyclicRefs > 0 {
            advisories.append("\(cyclicRefs) circular @ \(cyclicRefs == 1 ? "reference was" : "references were") detected in imported cards.")
        }

        var cleanedEnvelope = rawEnvelope
        cleanedEnvelope.profiles = uniqueProfiles
        cleanedEnvelope.zones = survivingZones
        cleanedEnvelope.cards = survivingCards
        cleanedEnvelope.embeddedAssets = validEmbeddedAssets
        cleanedEnvelope.embeddedVaultAssets = validEmbeddedVaultAssets
        // Fall back to appearance.customThemes if a hand-crafted export placed themes there instead of top-level
        if cleanedEnvelope.customThemes.isEmpty,
           let embeddedThemes = cleanedEnvelope.appearance?.customThemes,
           !embeddedThemes.isEmpty {
            cleanedEnvelope.customThemes = embeddedThemes
        }

        let isWorkspaceScope = (cleanedEnvelope.exportScope != "profile") || isRawRecovery
        let summary = ImportPreviewSummary(
            exportScope: cleanedEnvelope.exportScope,
            isWorkspaceScope: isWorkspaceScope,
            exportedAt: cleanedEnvelope.exportedAt,
            sourcePlatform: cleanedEnvelope.sourcePlatform,
            isRawStoreRecovery: isRawRecovery,
            profileCount: cleanedEnvelope.profiles.count,
            singleProfileName: cleanedEnvelope.profiles.count == 1 ? cleanedEnvelope.profiles[0].name : nil,
            zoneCount: cleanedEnvelope.zones.count,
            snippetCount: cardCountsByType[.snippet] ?? 0,
            terminalCount: cardCountsByType[.terminal] ?? 0,
            browserCount: cardCountsByType[.browser] ?? 0,
            cardCountsByType: cardCountsByType,
            embeddedImageCount: validEmbeddedAssets.count,
            embeddedVaultFileCount: validEmbeddedVaultAssets.count,
            skippedInvalidAssetCount: skippedInvalidAssetCount,
            customThemeCount: cleanedEnvelope.customThemes.count,
            orphanCardsDropped: orphanCount,
            missingTerminalPathCount: missingTerminalPaths,
            crossOSTerminalShellCount: crossOSShells,
            danglingReferenceCount: danglingRefs,
            cyclicReferenceCount: cyclicRefs
        )

        return ValidatedImportPayload(
            envelope: cleanedEnvelope,
            summary: summary,
            advisories: advisories
        )
    }

    /// Off-main-actor Stage 3A: Decodes Base64 images and pipes every asset through `ImageAssetStore.importImage(data:)`
    /// (enforcing 25 MB / 64 MP pixel-bomb limits, still-image validation, EXIF stripping, and SHA-256 deduplication).
    public static func stageEmbeddedImages(
        _ embeddedAssets: [String: String],
        into imageStore: ImageAssetStore
    ) -> StagedImportAssets {
        guard !embeddedAssets.isEmpty else { return .empty }

        var remap: [String: String] = [:]
        var importedCount = 0
        var skippedCount = 0

        for (oldId, base64) in embeddedAssets {
            guard ImageAssetStore.isValidAssetId(oldId),
                  let rawData = Data(base64Encoded: base64, options: [.ignoreUnknownCharacters]),
                  rawData.count <= ImageAssetStore.maxInputBytes else {
                skippedCount += 1
                continue
            }
            if let sanitizedId = try? imageStore.importImage(data: rawData) {
                remap[oldId] = sanitizedId
                importedCount += 1
            } else {
                skippedCount += 1
            }
        }

        return StagedImportAssets(
            assetIdRemap: remap,
            importedCount: importedCount,
            skippedCount: skippedCount
        )
    }

    /// Off-main-actor Stage 3B: Decodes and stores embedded `File Board` Managed Vault files via SHA-256 verification.
    public static func stageEmbeddedVaultAssets(
        _ embeddedVaultAssets: [String: EmbeddedVaultAsset],
        into imageStore: ImageAssetStore
    ) -> StagedImportAssets {
        guard !embeddedVaultAssets.isEmpty else { return .empty }

        var remap: [String: String] = [:]
        var importedCount = 0
        var skippedCount = 0

        for (oldSha, asset) in embeddedVaultAssets {
            guard ImageAssetStore.isValidAssetId(oldSha),
                  let rawData = Data(base64Encoded: asset.base64, options: [.ignoreUnknownCharacters]),
                  !rawData.isEmpty,
                  rawData.count <= ImageAssetStore.maxVaultFileBytes else {
                skippedCount += 1
                continue
            }
            if let storedSha = try? imageStore.importVaultFile(data: rawData, fileExtension: asset.fileExt) {
                remap[oldSha] = storedSha
                importedCount += 1
            } else {
                skippedCount += 1
            }
        }

        return StagedImportAssets(
            assetIdRemap: remap,
            importedCount: importedCount,
            skippedCount: skippedCount
        )
    }

    /// Returns `true` when `rawURL` points to localhost, `.local`, or an RFC 1918 private network address.
    public static func isPrivateOrLocalURL(_ rawURL: String) -> Bool {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let normalized = trimmed.contains("://") ? trimmed : "http://\(trimmed)"
        guard let host = URL(string: normalized)?.host?.lowercased(), !host.isEmpty else {
            return false
        }
        if host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]" || host.hasSuffix(".local") {
            return true
        }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        if octets.count == 4 {
            if octets[0] == 10 { return true }
            if octets[0] == 192 && octets[1] == 168 { return true }
            if octets[0] == 172 && (16...31).contains(octets[1]) { return true }
        }
        return false
    }

    /// Iterative O(V + E) 3-color DFS counting back-edges (self-references and cycles) across imported profiles.
    /// Avoids O(V * E) per-edge BFS stalls when importing 3,000-card deep reference chains.
    private static func countCyclicReferencesLinear(
        cardIdsByProfile: [UUID: [UUID]],
        cardsById: [UUID: Card]
    ) -> Int {
        // 0 = unvisited, 1 = on active recursion stack, 2 = completely explored
        var color: [UUID: UInt8] = [:]
        color.reserveCapacity(cardsById.count)
        var cycleEdgeCount = 0

        for (profileId, cardIds) in cardIdsByProfile {
            for startId in cardIds {
                guard color[startId] == nil else { continue }
                var stack: [(id: UUID, refs: [UUID], nextIndex: Int)] = [
                    (startId, cardsById[startId]?.allOutgoingReferencedCardIds ?? [], 0)
                ]
                color[startId] = 1

                while !stack.isEmpty {
                    let topIdx = stack.count - 1
                    if stack[topIdx].nextIndex >= stack[topIdx].refs.count {
                        let finishedId = stack.removeLast().id
                        color[finishedId] = 2
                        continue
                    }

                    let targetId = stack[topIdx].refs[stack[topIdx].nextIndex]
                    stack[topIdx].nextIndex += 1

                    guard let target = cardsById[targetId], target.profileId == profileId else {
                        continue
                    }
                    let state = color[targetId] ?? 0
                    if state == 1 {
                        cycleEdgeCount += 1
                    } else if state == 0 {
                        color[targetId] = 1
                        stack.append((targetId, target.allOutgoingReferencedCardIds, 0))
                    }
                }
            }
        }
        return cycleEdgeCount
    }

    private static func sanitizeFilenameSegment(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(cleaned)
            .replacingOccurrences(of: "--+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "Profile" : String(collapsed.prefix(40))
    }
}
