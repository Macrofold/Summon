import Foundation

public enum SyncMergeStatus: String, Codable, Equatable, Sendable {
    case applied
    case merged
    case conflictBackupSaved = "conflict_backup_saved"
    case revived
}

public struct CardMergeInput: Equatable, Sendable {
    public var card: Card
    public var serverRev: Int64
    public var deletedAtMs: Int64?
    public var fieldTimestampsMs: [String: Int64]

    public init(
        card: Card,
        serverRev: Int64,
        deletedAtMs: Int64? = nil,
        fieldTimestampsMs: [String: Int64] = [:]
    ) {
        self.card = card
        self.serverRev = serverRev
        self.deletedAtMs = deletedAtMs
        self.fieldTimestampsMs = fieldTimestampsMs
    }
}

public struct IncomingCardMutation: Equatable, Sendable {
    public var baseRev: Int64
    public var clientTimestampMs: Int64
    public var actorDeviceId: String
    public var actorDeviceName: String
    public var changedFields: [CardFieldGroup]
    public var incomingCard: Card

    public init(
        baseRev: Int64,
        clientTimestampMs: Int64,
        actorDeviceId: String,
        actorDeviceName: String,
        changedFields: [CardFieldGroup],
        incomingCard: Card
    ) {
        self.baseRev = baseRev
        self.clientTimestampMs = clientTimestampMs
        self.actorDeviceId = actorDeviceId
        self.actorDeviceName = actorDeviceName
        self.changedFields = changedFields
        self.incomingCard = incomingCard
    }
}

public struct CardMergeOutcome: Equatable, Sendable {
    public let status: SyncMergeStatus
    public let winningCard: Card
    public let newServerRev: Int64
    public let updatedFieldTimestampsMs: [String: Int64]
    public let conflictBackup: CardRevisionRecord?
    public let revived: Bool
}

public struct OptionBDuplicateProfileResult: Equatable, Sendable {
    public let duplicatedProfile: Profile
    public let duplicatedZones: [SpatialZone]
    public let duplicatedCards: [Card]
    public let cardIdMap: [UUID: UUID]
}

/// Pure, zero-I/O deterministic conflict resolver, Option-B Sync-OFF duplicator, and cross-boundary `@` hint builder.
/// Verified against `shared/sync-contract/conflict-test-vectors.json` alongside the TypeScript backend and Windows client.
public enum SyncConflictResolver {

    /// Performs field-level deterministic merge between authoritative server card state and an incoming client mutation.
    /// - Matching `baseRev`: fast-path apply.
    /// - Deleted server card (`deletedAtMs != nil`): edit wins over delete, reviving the card cleanly.
    /// - Stale `baseRev` with disjoint fields: merges cleanly without creating a conflict backup.
    /// - Stale `baseRev` with overlapping field: newer timestamp wins live; losing edit is preserved verbatim as a `conflict_backup` revision.
    public static func mergeCard(
        server: CardMergeInput,
        incoming: IncomingCardMutation
    ) -> CardMergeOutcome {
        let nextRev = server.serverRev + 1
        var mergedCard = server.card
        var timestamps = server.fieldTimestampsMs
        let changed = incoming.changedFields.isEmpty ? CardFieldGroup.allCases : incoming.changedFields

        // Rule 1: Edit wins over delete (revive card out of 30-day Trash)
        if server.deletedAtMs != nil {
            for field in changed {
                applyField(field, from: incoming.incomingCard, to: &mergedCard)
                timestamps[field.rawValue] = max(timestamps[field.rawValue] ?? 0, incoming.clientTimestampMs)
            }
            mergedCard.updatedAt = SummonSQLiteStore.date(fromMs: incoming.clientTimestampMs)
            return CardMergeOutcome(
                status: .revived,
                winningCard: mergedCard,
                newServerRev: nextRev,
                updatedFieldTimestampsMs: timestamps,
                conflictBackup: nil,
                revived: true
            )
        }

        // Rule 2: Matching baseRev -> fast-path apply
        if incoming.baseRev >= server.serverRev {
            for field in changed {
                applyField(field, from: incoming.incomingCard, to: &mergedCard)
                timestamps[field.rawValue] = incoming.clientTimestampMs
            }
            mergedCard.updatedAt = SummonSQLiteStore.date(fromMs: incoming.clientTimestampMs)
            return CardMergeOutcome(
                status: .applied,
                winningCard: mergedCard,
                newServerRev: nextRev,
                updatedFieldTimestampsMs: timestamps,
                conflictBackup: nil,
                revived: false
            )
        }

        // Rule 3: Stale baseRev -> inspect per-field timestamps for disjoint vs. overlapping edits.
        // Any field with a server timestamp greater than the minimum baseline (i.e. modified more recently than the untouched fields)
        // that overlaps an incoming changed field triggers conflict preservation.
        let baselineTs = timestamps.values.min() ?? 0
        var overlappingFields: [CardFieldGroup] = []
        var disjointFields: [CardFieldGroup] = []

        for field in changed {
            let serverFieldTs = timestamps[field.rawValue] ?? 0
            // Treat a field as concurrently modified on the server when its timestamp advanced above baseline
            // (or when all fields share a single timestamp > 0 while baseRev < serverRev).
            let serverTouchedField = (serverFieldTs > baselineTs) || (timestamps.values.allSatisfy { $0 == serverFieldTs } && serverFieldTs > 0)
            if serverTouchedField && fieldDiffers(field, lhs: server.card, rhs: incoming.incomingCard) {
                // Item-level LWW merge for Checklist cards merges disjoint checkbox toggles cleanly without conflict backups!
                if field == .typePayload,
                   server.card.cardType == .checklist,
                   let serverChecklist = server.card.typePayload.checklistPayload,
                   let incomingChecklist = incoming.incomingCard.typePayload.checklistPayload {
                    let mergedChecklist = mergeChecklistPayloads(server: serverChecklist, incoming: incomingChecklist)
                    mergedCard.typePayload = .checklist(mergedChecklist)
                    timestamps[field.rawValue] = max(serverFieldTs, incoming.clientTimestampMs)
                } else {
                    overlappingFields.append(field)
                }
            } else {
                disjointFields.append(field)
            }
        }

        for field in disjointFields {
            applyField(field, from: incoming.incomingCard, to: &mergedCard)
            timestamps[field.rawValue] = max(timestamps[field.rawValue] ?? 0, incoming.clientTimestampMs)
        }

        if overlappingFields.isEmpty {
            mergedCard.updatedAt = SummonSQLiteStore.date(fromMs: incoming.clientTimestampMs)
            return CardMergeOutcome(
                status: .merged,
                winningCard: mergedCard,
                newServerRev: nextRev,
                updatedFieldTimestampsMs: timestamps,
                conflictBackup: nil,
                revived: false
            )
        }

        // Overlapping field conflict: newer timestamp wins live; losing state saved as `conflict_backup`.
        var losingCard = server.card
        for field in overlappingFields {
            let serverFieldTs = timestamps[field.rawValue] ?? 0
            if incoming.clientTimestampMs >= serverFieldTs {
                // Incoming wins live -> losing snapshot keeps server's pre-merge value
                applyField(field, from: incoming.incomingCard, to: &mergedCard)
                timestamps[field.rawValue] = incoming.clientTimestampMs
            } else {
                // Server stays live -> losing snapshot captures incoming's competing edit
                applyField(field, from: incoming.incomingCard, to: &losingCard)
            }
        }
        mergedCard.updatedAt = SummonSQLiteStore.date(fromMs: max(
            incoming.clientTimestampMs,
            timestamps.values.max() ?? incoming.clientTimestampMs
        ))

        let backupSnapshot = CardRevisionSnapshot(card: losingCard)
        let backup = CardRevisionRecord(
            id: UUID(),
            cardId: server.card.id,
            profileId: server.card.profileId,
            actorDeviceId: incoming.actorDeviceId,
            actorDeviceName: incoming.actorDeviceName,
            revisionKind: .conflictBackup,
            label: "Conflict backup · \(incoming.actorDeviceName)",
            isPinned: false,
            summary: "Offline conflict backup (\(overlappingFields.map(\.rawValue).joined(separator: ", ")))",
            contentHash: VersionHistoryRecorder.contentHash(for: backupSnapshot),
            snapshot: backupSnapshot,
            conflictDismissed: false,
            syncedToCloud: true,
            createdAtMs: incoming.clientTimestampMs
        )

        return CardMergeOutcome(
            status: .conflictBackupSaved,
            winningCard: mergedCard,
            newServerRev: nextRev,
            updatedFieldTimestampsMs: timestamps,
            conflictBackup: backup,
            revived: false
        )
    }

    /// Resolves a custom theme same-field offline conflict by keeping the newer edit on the live theme
    /// and creating a competing duplicate titled `"<Name> (Conflict — <DeviceName>)"`.
    public static func resolveCustomThemeConflict(
        server: CustomTheme,
        incoming: CustomTheme,
        deviceName: String
    ) -> (winner: CustomTheme, conflictDuplicate: CustomTheme) {
        let incomingWins = incoming.updatedAt >= server.updatedAt
        let winner = incomingWins ? incoming : server
        let loser = incomingWins ? server : incoming
        let duplicate = CustomTheme(
            id: "custom-\(UUID().uuidString)",
            name: "\(loser.name) (Conflict — \(deviceName))",
            baseThemeId: loser.baseThemeId,
            surfaceEffect: loser.surfaceEffect,
            backdropBlurStyle: loser.backdropBlurStyle,
            backdropBlurIntensity: loser.backdropBlurIntensity,
            backdropTintLight: loser.backdropTintLight,
            backdropTintDark: loser.backdropTintDark,
            runningGlowColorHex: loser.runningGlowColorHex,
            overrides: loser.overrides,
            createdAt: Date(),
            updatedAt: Date()
        )
        return (winner, duplicate)
    }

    /// Option B Sync-OFF (Default): clones a synced card into an independent local-only copy (`"<Title> (Local)"`).
    public static func duplicateCardAsLocalOnly(_ card: Card, existingTitlesLower: Set<String> = []) -> Card {
        var copy = card
        copy.id = UUID()
        copy.title = uniqueLocalTitle(base: card.title, existingLower: existingTitlesLower)
        copy.frame.x += 24
        copy.frame.y += 24
        copy.createdAt = Date()
        copy.updatedAt = Date()
        return copy
    }

    /// Option B Sync-OFF (Default): clones a synced workspace, its spatial zones, and all its cards into an
    /// independent local-only workspace with freshly generated UUIDs and atomically remapped internal references.
    public static func duplicateProfileAsLocalOnly(
        profile: Profile,
        zones: [SpatialZone] = [],
        cards: [Card],
        nextCreationOrder: Int,
        existingProfileNamesLower: Set<String>
    ) -> OptionBDuplicateProfileResult {
        let newProfileId = UUID()
        let newName = uniqueLocalTitle(base: profile.name, existingLower: existingProfileNamesLower)
        let newProfile = Profile(
            id: newProfileId,
            name: newName,
            createdAt: Date(),
            creationOrder: nextCreationOrder,
            masterListFrame: profile.masterListFrame,
            masterListScrollOffset: profile.masterListScrollOffset,
            appBindings: profile.appBindings
        )

        let cardIdMap = Dictionary(cards.map { ($0.id, UUID()) }, uniquingKeysWith: { first, _ in first })
        let duplicatedZones: [SpatialZone] = zones.map { zone in
            var copy = zone
            copy.id = UUID()
            copy.profileId = newProfileId
            copy.minimizedCardIds = zone.minimizedCardIds.compactMap { cardIdMap[$0] }
            copy.createdAt = Date()
            copy.updatedAt = Date()
            return copy
        }

        let duplicatedCards: [Card] = cards.compactMap { card in
            guard let mappedId = cardIdMap[card.id] else { return nil }
            var copy = card
            copy.id = mappedId
            copy.profileId = newProfileId
            CardBehaviorRegistry.remapCardReferences(
                in: &copy,
                using: cardIdMap,
                profileIdMap: [profile.id: newProfileId]
            )
            copy.createdAt = Date()
            copy.updatedAt = Date()
            return copy
        }

        return OptionBDuplicateProfileResult(
            duplicatedProfile: newProfile,
            duplicatedZones: duplicatedZones,
            duplicatedCards: duplicatedCards,
            cardIdMap: cardIdMap
        )
    }

    /// Collects non-sensitive display hints for any `@`-reference or linked card on a synced card whose target is `local_only`.
    public static func crossBoundaryReferenceHints(
        for card: Card,
        cardsById: [UUID: Card],
        cardSyncMeta: [UUID: SyncEntityMeta],
        originDeviceName: String
    ) -> [CrossBoundaryReferenceHint] {
        var pairs: [(occurrenceId: UUID, targetCardId: UUID)] = []
        switch card.cardType {
        case .snippet:
            for seg in card.segments {
                if case .reference(let ref) = seg { pairs.append((ref.occurrenceId, ref.targetCardId)) }
            }
        case .aiTask:
            for seg in card.typePayload.aiTaskPayload?.promptSegments ?? card.segments {
                if case .reference(let ref) = seg { pairs.append((ref.occurrenceId, ref.targetCardId)) }
            }
        case .launcher:
            for seg in card.typePayload.launcherPayload?.shortcutInputSegments ?? [] {
                if case .reference(let ref) = seg { pairs.append((ref.occurrenceId, ref.targetCardId)) }
            }
        case .checklist:
            for item in card.typePayload.checklistPayload?.items ?? [] {
                if let linked = item.linkedCardId { pairs.append((item.id, linked)) }
            }
        case .macro:
            for step in card.typePayload.macroPayload?.steps ?? [] {
                if let target = step.targetCardId { pairs.append((step.id, target)) }
            }
        case .terminal, .browser, .scratchpad, .fileBoard, .aiChat:
            return []
        }

        var hints: [CrossBoundaryReferenceHint] = []
        for (occId, targetId) in pairs {
            if let target = cardsById[targetId],
               cardSyncMeta[targetId]?.syncEnabled == false {
                hints.append(CrossBoundaryReferenceHint(
                    occurrenceId: occId,
                    targetCardId: targetId,
                    lastKnownTitle: target.title,
                    originDeviceName: originDeviceName
                ))
            }
        }
        return hints
    }

    /// Item-level Last-Write-Wins merge for `Checklist` payloads keyed by `item.id` + `updatedAtMs`.
    public static func mergeChecklistPayloads(
        server: ChecklistPayload,
        incoming: ChecklistPayload
    ) -> ChecklistPayload {
        var byId: [UUID: ChecklistItem] = [:]
        var orderedIds: [UUID] = []
        for item in server.items {
            byId[item.id] = item
            orderedIds.append(item.id)
        }
        for item in incoming.items {
            if let existing = byId[item.id] {
                if item.updatedAtMs >= existing.updatedAtMs {
                    byId[item.id] = item
                }
            } else {
                byId[item.id] = item
                orderedIds.append(item.id)
            }
        }
        let mergedItems = orderedIds.compactMap { byId[$0] }
        return ChecklistPayload(
            items: mergedItems,
            outputSeparator: incoming.outputSeparator
        )
    }

    // MARK: - Field Helpers

    private static func applyField(_ field: CardFieldGroup, from source: Card, to destination: inout Card) {
        switch field {
        case .title:
            destination.title = source.title
        case .cardDescription:
            destination.cardDescription = source.cardDescription
        case .segments:
            destination.segments = source.segments
        case .appearance:
            destination.labelMode = source.labelMode
            destination.showTitleOnCard = source.showTitleOnCard
            destination.symbolName = source.symbolName
            destination.imageAssetId = source.imageAssetId
            destination.backgroundColorHex = source.backgroundColorHex
            destination.foregroundColorHex = source.foregroundColorHex
            destination.darkBackgroundColorHex = source.darkBackgroundColorHex
            destination.darkForegroundColorHex = source.darkForegroundColorHex
            destination.colorPresetId = source.colorPresetId
            destination.appearance = source.appearance
        case .frame:
            destination.frame = source.frame
            destination.zIndex = source.zIndex
            destination.isDedicatedVisible = source.isDedicatedVisible
            destination.hasBeenDisplayedOnCanvas = source.hasBeenDisplayedOnCanvas
        case .terminalConfig:
            destination.terminalDirectory = source.terminalDirectory
            destination.terminalCommand = source.terminalCommand
            destination.terminalShell = source.terminalShell
            destination.showMiniTerminalOnCard = source.showMiniTerminalOnCard
        case .browserConfig:
            destination.browserURL = source.browserURL
            destination.browserExpandedFrame = source.browserExpandedFrame
        case .presets:
            destination.presets = source.presets
        case .typePayload:
            destination.typePayload = source.typePayload
        }
    }

    private static func fieldDiffers(_ field: CardFieldGroup, lhs: Card, rhs: Card) -> Bool {
        switch field {
        case .title: return lhs.title != rhs.title
        case .cardDescription: return lhs.cardDescription != rhs.cardDescription
        case .segments: return lhs.segments != rhs.segments
        case .appearance:
            return lhs.labelMode != rhs.labelMode
                || lhs.showTitleOnCard != rhs.showTitleOnCard
                || lhs.symbolName != rhs.symbolName
                || lhs.imageAssetId != rhs.imageAssetId
                || lhs.backgroundColorHex != rhs.backgroundColorHex
                || lhs.foregroundColorHex != rhs.foregroundColorHex
                || lhs.darkBackgroundColorHex != rhs.darkBackgroundColorHex
                || lhs.darkForegroundColorHex != rhs.darkForegroundColorHex
                || lhs.colorPresetId != rhs.colorPresetId
                || lhs.appearance != rhs.appearance
        case .frame:
            return lhs.frame != rhs.frame
                || lhs.zIndex != rhs.zIndex
                || lhs.isDedicatedVisible != rhs.isDedicatedVisible
                || lhs.hasBeenDisplayedOnCanvas != rhs.hasBeenDisplayedOnCanvas
        case .terminalConfig:
            return lhs.terminalDirectory != rhs.terminalDirectory
                || lhs.terminalCommand != rhs.terminalCommand
                || lhs.terminalShell != rhs.terminalShell
                || lhs.showMiniTerminalOnCard != rhs.showMiniTerminalOnCard
        case .browserConfig:
            return lhs.browserURL != rhs.browserURL
                || lhs.browserExpandedFrame != rhs.browserExpandedFrame
        case .presets:
            return lhs.presets != rhs.presets
        case .typePayload:
            return lhs.typePayload != rhs.typePayload
        }
    }

    private static func uniqueLocalTitle(base: String, existingLower: Set<String>) -> String {
        let first = "\(base) (Local)"
        if !existingLower.contains(first.lowercased()) { return first }
        var n = 2
        while existingLower.contains("\(base) (Local \(n))".lowercased()) {
            n += 1
        }
        return "\(base) (Local \(n))"
    }
}
