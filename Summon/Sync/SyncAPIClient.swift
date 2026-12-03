import Foundation

// MARK: - Wire Envelopes (Matching shared/sync-contract/sync-wire-v1.schema.json)

public struct APIErrorBody: Codable, Equatable, Sendable {
    public struct Detail: Codable, Equatable, Sendable {
        public let code: String
        public let message: String
        public let retryAfterSeconds: Int?
    }
    public let error: Detail
}

public enum SyncAPIError: LocalizedError, Equatable, Sendable {
    case unauthorized(code: String, message: String)
    case emailUnverified(message: String)
    case proRequired(message: String)
    case quotaExceeded(message: String)
    case rateLimited(retryAfterSeconds: Int?, message: String)
    case clientError(status: Int, code: String, message: String)
    case serverError(status: Int, message: String)
    case networkError(String)
    case decodingError(String)

    public var errorDescription: String? {
        switch self {
        case .unauthorized(_, let message): return message
        case .emailUnverified(let message): return message
        case .proRequired(let message): return message
        case .quotaExceeded(let message): return message
        case .rateLimited(_, let message): return message
        case .clientError(_, _, let message): return message
        case .serverError(_, let message): return message
        case .networkError(let detail): return detail
        case .decodingError(let detail): return "Invalid server response: \(detail)"
        }
    }

    public var isRetryable: Bool {
        switch self {
        case .networkError, .serverError, .rateLimited: return true
        default: return false
        }
    }
}

public struct AccountBootstrapResponse: Codable, Equatable, Sendable {
    public var user: AccountUserProfile
    public var identities: [LinkedAuthIdentity]
    public var entitlement: EntitlementState
    public var quota: SyncQuotaInfo
    public var cloudWorkspaceCount: Int
    public var cloudCardCount: Int
    public var latestCursor: Int64

    public init(
        user: AccountUserProfile,
        identities: [LinkedAuthIdentity] = [],
        entitlement: EntitlementState,
        quota: SyncQuotaInfo = SyncQuotaInfo(),
        cloudWorkspaceCount: Int = 0,
        cloudCardCount: Int = 0,
        latestCursor: Int64 = 0
    ) {
        self.user = user
        self.identities = identities
        self.entitlement = entitlement
        self.quota = quota
        self.cloudWorkspaceCount = cloudWorkspaceCount
        self.cloudCardCount = cloudCardCount
        self.latestCursor = latestCursor
    }

    private enum CodingKeys: String, CodingKey {
        case user, identities, entitlement, quota, cloudWorkspaceCount, cloudCardCount, latestCursor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = try c.decode(AccountUserProfile.self, forKey: .user)
        identities = (try? c.decode([LinkedAuthIdentity].self, forKey: .identities)) ?? []
        entitlement = try c.decode(EntitlementState.self, forKey: .entitlement)
        quota = (try? c.decode(SyncQuotaInfo.self, forKey: .quota)) ?? SyncQuotaInfo()
        cloudWorkspaceCount = (try? c.decode(Int.self, forKey: .cloudWorkspaceCount)) ?? 0
        cloudCardCount = (try? c.decode(Int.self, forKey: .cloudCardCount)) ?? 0
        latestCursor = (try? c.decode(Int64.self, forKey: .latestCursor)) ?? 0
    }
}

public struct SyncPushWireMutation: Codable, Equatable, Sendable {
    public var mutationId: String
    public var entityType: SyncEntityType
    public var entityId: String
    public var operation: SyncMutationOperation
    public var baseRev: Int64
    public var clientTimestamp: String
    public var changedFields: [String]
    public var payload: Data // Raw JSON object bytes embedded cleanly when encoding

    public init(
        mutationId: String,
        entityType: SyncEntityType,
        entityId: String,
        operation: SyncMutationOperation,
        baseRev: Int64,
        clientTimestamp: String,
        changedFields: [String],
        payloadJSON: String
    ) {
        self.mutationId = mutationId
        self.entityType = entityType
        self.entityId = entityId
        self.operation = operation
        self.baseRev = baseRev
        self.clientTimestamp = clientTimestamp
        self.changedFields = changedFields
        self.payload = Data(payloadJSON.utf8)
    }

    private enum CodingKeys: String, CodingKey {
        case mutationId, entityType, entityId, operation, baseRev, clientTimestamp, changedFields, payload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mutationId = try c.decode(String.self, forKey: .mutationId)
        entityType = try c.decode(SyncEntityType.self, forKey: .entityType)
        entityId = try c.decode(String.self, forKey: .entityId)
        operation = try c.decode(SyncMutationOperation.self, forKey: .operation)
        baseRev = try c.decode(Int64.self, forKey: .baseRev)
        clientTimestamp = try c.decode(String.self, forKey: .clientTimestamp)
        changedFields = try c.decode([String].self, forKey: .changedFields)
        if let rawObj = try? c.decode(JSONValue.self, forKey: .payload),
           let data = try? JSONEncoder().encode(rawObj) {
            payload = data
        } else {
            payload = Data("{}".utf8)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mutationId, forKey: .mutationId)
        try c.encode(entityType, forKey: .entityType)
        try c.encode(entityId, forKey: .entityId)
        try c.encode(operation, forKey: .operation)
        try c.encode(baseRev, forKey: .baseRev)
        try c.encode(clientTimestamp, forKey: .clientTimestamp)
        try c.encode(changedFields, forKey: .changedFields)
        let decoded = (try? JSONDecoder().decode(JSONValue.self, from: payload)) ?? .object([:])
        try c.encode(decoded, forKey: .payload)
    }
}

public struct SyncPushResultItem: Codable, Equatable, Sendable {
    public var mutationId: String
    public var status: SyncMergeStatus
    public var serverRev: Int64
    public var conflictRevisionId: String?

    public init(mutationId: String, status: SyncMergeStatus, serverRev: Int64, conflictRevisionId: String? = nil) {
        self.mutationId = mutationId
        self.status = status
        self.serverRev = serverRev
        self.conflictRevisionId = conflictRevisionId
    }
}

public struct SyncPushResponse: Codable, Equatable, Sendable {
    public var results: [SyncPushResultItem]
    public var latestCursor: Int64

    public init(results: [SyncPushResultItem], latestCursor: Int64) {
        self.results = results
        self.latestCursor = latestCursor
    }
}

/// Decodes canonical flat workspace objects returned by `GET /v1/sync/pull` (matching `backend/src/sync/serializers.ts`).
public struct PulledWorkspaceDelta: Codable, Equatable, Sendable {
    public var profile: Profile
    public var serverRev: Int64
    public var deletedAtMs: Int64?
    public var fieldTimestamps: [String: Int64]

    public init(
        profile: Profile,
        serverRev: Int64,
        deletedAtMs: Int64? = nil,
        fieldTimestamps: [String: Int64] = [:]
    ) {
        self.profile = profile
        self.serverRev = serverRev
        self.deletedAtMs = deletedAtMs
        self.fieldTimestamps = fieldTimestamps
    }

    private enum MetaKeys: String, CodingKey {
        case serverRev, deletedAt, deletedAtMs, fieldTimestamps
    }

    public init(from decoder: Decoder) throws {
        self.profile = try Profile(from: decoder)
        let meta = try decoder.container(keyedBy: MetaKeys.self)
        self.serverRev = (try? meta.decode(Int64.self, forKey: .serverRev)) ?? 1
        if let ms = try? meta.decodeIfPresent(Int64.self, forKey: .deletedAtMs) {
            self.deletedAtMs = ms
        } else if let isoDate = try? meta.decodeIfPresent(Date.self, forKey: .deletedAt) {
            self.deletedAtMs = SummonSQLiteStore.ms(from: isoDate)
        } else {
            self.deletedAtMs = nil
        }
        self.fieldTimestamps = (try? meta.decode([String: Int64].self, forKey: .fieldTimestamps)) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        try profile.encode(to: encoder)
        var meta = encoder.container(keyedBy: MetaKeys.self)
        try meta.encode(serverRev, forKey: .serverRev)
        if let deletedAtMs {
            try meta.encode(SummonSQLiteStore.date(fromMs: deletedAtMs), forKey: .deletedAt)
        }
        try meta.encode(fieldTimestamps, forKey: .fieldTimestamps)
    }
}

/// Decodes canonical flat card objects returned by `GET /v1/sync/pull` (matching `backend/src/sync/serializers.ts`).
public struct PulledCardDelta: Codable, Equatable, Sendable {
    public var card: Card
    public var serverRev: Int64
    public var deletedAtMs: Int64?
    public var fieldTimestamps: [String: Int64]
    public var referenceHints: [CrossBoundaryReferenceHint]?

    public init(
        card: Card,
        serverRev: Int64,
        deletedAtMs: Int64? = nil,
        fieldTimestamps: [String: Int64] = [:],
        referenceHints: [CrossBoundaryReferenceHint]? = nil
    ) {
        self.card = card
        self.serverRev = serverRev
        self.deletedAtMs = deletedAtMs
        self.fieldTimestamps = fieldTimestamps
        self.referenceHints = referenceHints
    }

    private enum MetaKeys: String, CodingKey {
        case serverRev, deletedAt, deletedAtMs, fieldTimestamps, referenceHints
    }

    public init(from decoder: Decoder) throws {
        self.card = try Card(from: decoder)
        let meta = try decoder.container(keyedBy: MetaKeys.self)
        self.serverRev = (try? meta.decode(Int64.self, forKey: .serverRev)) ?? 1
        if let ms = try? meta.decodeIfPresent(Int64.self, forKey: .deletedAtMs) {
            self.deletedAtMs = ms
        } else if let isoDate = try? meta.decodeIfPresent(Date.self, forKey: .deletedAt) {
            self.deletedAtMs = SummonSQLiteStore.ms(from: isoDate)
        } else {
            self.deletedAtMs = nil
        }
        self.fieldTimestamps = (try? meta.decode([String: Int64].self, forKey: .fieldTimestamps)) ?? [:]
        self.referenceHints = try? meta.decodeIfPresent([CrossBoundaryReferenceHint].self, forKey: .referenceHints)
    }

    public func encode(to encoder: Encoder) throws {
        try card.encode(to: encoder)
        var meta = encoder.container(keyedBy: MetaKeys.self)
        try meta.encode(serverRev, forKey: .serverRev)
        if let deletedAtMs {
            try meta.encode(SummonSQLiteStore.date(fromMs: deletedAtMs), forKey: .deletedAt)
        }
        try meta.encode(fieldTimestamps, forKey: .fieldTimestamps)
        try meta.encodeIfPresent(referenceHints, forKey: .referenceHints)
    }
}

/// Decodes canonical flat custom theme objects returned by `GET /v1/sync/pull`.
public struct PulledCustomThemeDelta: Codable, Equatable, Sendable {
    public var theme: CustomTheme
    public var serverRev: Int64
    public var deletedAtMs: Int64?

    public init(theme: CustomTheme, serverRev: Int64, deletedAtMs: Int64? = nil) {
        self.theme = theme
        self.serverRev = serverRev
        self.deletedAtMs = deletedAtMs
    }

    private enum MetaKeys: String, CodingKey {
        case serverRev, deletedAt, deletedAtMs
    }

    public init(from decoder: Decoder) throws {
        self.theme = try CustomTheme(from: decoder)
        let meta = try decoder.container(keyedBy: MetaKeys.self)
        self.serverRev = (try? meta.decode(Int64.self, forKey: .serverRev)) ?? 1
        if let ms = try? meta.decodeIfPresent(Int64.self, forKey: .deletedAtMs) {
            self.deletedAtMs = ms
        } else if let isoDate = try? meta.decodeIfPresent(Date.self, forKey: .deletedAt) {
            self.deletedAtMs = SummonSQLiteStore.ms(from: isoDate)
        } else {
            self.deletedAtMs = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        try theme.encode(to: encoder)
        var meta = encoder.container(keyedBy: MetaKeys.self)
        try meta.encode(serverRev, forKey: .serverRev)
        if let deletedAtMs {
            try meta.encode(SummonSQLiteStore.date(fromMs: deletedAtMs), forKey: .deletedAt)
        }
    }
}

/// Always-synced workspace ergonomics preferences (`editorFrame`, `recentCardTypes`) per Personal Cloud Sync §2.1.
public struct SyncedErgonomics: Codable, Equatable, Sendable {
    public var editorFrame: StoredRect?
    public var recentCardTypes: [CardType]?

    public init(editorFrame: StoredRect? = nil, recentCardTypes: [CardType]? = nil) {
        self.editorFrame = editorFrame
        self.recentCardTypes = recentCardTypes
    }

    public var isEmpty: Bool {
        editorFrame == nil && (recentCardTypes == nil || recentCardTypes?.isEmpty == true)
    }
}

/// Canonical preferences payload matching backend `user_preferences` (`ergonomics`, `activeAppearance`, `shortcutsByOS`).
public struct PulledPreferencesDelta: Codable, Equatable, Sendable {
    public var ergonomics: SyncedErgonomics?
    public var activeAppearance: PortableSettings?
    public var shortcutsByOS: ShortcutsByOS?
    public var serverRev: Int64

    public init(
        ergonomics: SyncedErgonomics? = nil,
        activeAppearance: PortableSettings? = nil,
        shortcutsByOS: ShortcutsByOS? = nil,
        serverRev: Int64 = 0
    ) {
        self.ergonomics = ergonomics
        self.activeAppearance = activeAppearance
        self.shortcutsByOS = shortcutsByOS
        self.serverRev = serverRev
    }

    private enum CodingKeys: String, CodingKey {
        case ergonomics, activeAppearance, shortcutsByOS, serverRev
    }

    private struct DynamicCodingKey: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { self.stringValue = "\(intValue)"; self.intValue = intValue }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let decodedErg = try? c.decodeIfPresent(SyncedErgonomics.self, forKey: .ergonomics),
           !decodedErg.isEmpty {
            self.ergonomics = decodedErg
        } else {
            self.ergonomics = nil
        }
        // Strictly ignore empty `{}` objects from the backend when opt-in appearance sync has never been pushed;
        // otherwise `PortableSettings.init(from:)` would fill default `themeId = "studio"` and reset the user's theme!
        if let nested = try? c.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: .activeAppearance),
           !nested.allKeys.isEmpty,
           let decoded = try? c.decode(PortableSettings.self, forKey: .activeAppearance),
           !decoded.themeId.isEmpty {
            self.activeAppearance = decoded
        } else {
            self.activeAppearance = nil
        }
        self.shortcutsByOS = try? c.decodeIfPresent(ShortcutsByOS.self, forKey: .shortcutsByOS)
        self.serverRev = (try? c.decode(Int64.self, forKey: .serverRev)) ?? 0
    }
}

/// Tolerant wire decoder for `changes.revisions` from `GET /v1/sync/pull` (maps ISO-8601 `createdAt` + optional `actorDeviceId`).
public struct PulledRevisionWire: Codable, Equatable, Sendable {
    public var record: CardRevisionRecord?

    public init(record: CardRevisionRecord) {
        self.record = record
    }

    private enum CodingKeys: String, CodingKey {
        case id, cardId, profileId, actorDeviceId, actorDeviceName, revisionKind, label, isPinned, summary, contentHash, snapshot, conflictDismissed, syncedToCloud, createdAt, createdAtMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let snapshot = try? c.decodeIfPresent(CardRevisionSnapshot.self, forKey: .snapshot) else {
            self.record = nil
            return
        }
        let id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        let cardId = (try? c.decode(UUID.self, forKey: .cardId)) ?? UUID()
        let profileId = (try? c.decode(UUID.self, forKey: .profileId)) ?? UUID()
        let actorDeviceId = (try? c.decodeIfPresent(String.self, forKey: .actorDeviceId)) ?? ""
        let actorDeviceName = (try? c.decode(String.self, forKey: .actorDeviceName)) ?? "Another Computer"
        let kind = (try? c.decode(RevisionKind.self, forKey: .revisionKind)) ?? .auto
        let label = try? c.decodeIfPresent(String.self, forKey: .label)
        let isPinned = (try? c.decode(Bool.self, forKey: .isPinned)) ?? (kind == .named)
        let summary = (try? c.decode(String.self, forKey: .summary)) ?? "Edited card"
        let contentHash = (try? c.decode(String.self, forKey: .contentHash)) ?? VersionHistoryRecorder.contentHash(for: snapshot)
        let dismissed = (try? c.decode(Bool.self, forKey: .conflictDismissed)) ?? false
        let createdMs: Int64
        if let ms = try? c.decode(Int64.self, forKey: .createdAtMs) {
            createdMs = ms
        } else if let dt = try? c.decode(Date.self, forKey: .createdAt) {
            createdMs = SummonSQLiteStore.ms(from: dt)
        } else {
            createdMs = SummonSQLiteStore.nowMs()
        }
        self.record = CardRevisionRecord(
            id: id,
            cardId: cardId,
            profileId: profileId,
            actorDeviceId: actorDeviceId,
            actorDeviceName: actorDeviceName,
            revisionKind: kind,
            label: label,
            isPinned: isPinned,
            summary: summary,
            contentHash: contentHash,
            snapshot: snapshot,
            conflictDismissed: dismissed,
            syncedToCloud: true,
            createdAtMs: createdMs
        )
    }

    public func encode(to encoder: Encoder) throws {
        if let record {
            try record.encode(to: encoder)
        }
    }
}

/// Tolerant wire decoder for `changes.trash` from `GET /v1/sync/pull` (maps `itemType: "workspace"` -> `.profile`,
/// ISO dates, and `{ id, purged: true }` tombstones for permanently deleted or remotely restored Trash items).
public struct PulledTrashWire: Codable, Equatable, Sendable {
    public var record: TrashItemRecord?
    public var purgedId: UUID?

    public init(record: TrashItemRecord) {
        self.record = record
        self.purgedId = nil
    }

    public init(purgedId: UUID) {
        self.record = nil
        self.purgedId = purgedId
    }

    private enum CodingKeys: String, CodingKey {
        case id, purged, itemType, profileId, title, cardType, snapshot, snapshotJSON, deletedByDevice, deletedByDeviceId, deletedAt, deletedAtMs, expiresAt, expiresAtMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        if (try? c.decodeIfPresent(Bool.self, forKey: .purged)) == true {
            self.record = nil
            self.purgedId = id
            return
        }
        let rawType = (try? c.decode(String.self, forKey: .itemType)) ?? "card"
        let itemType: TrashItemType = (rawType == "workspace" || rawType == "profile") ? .profile : .card
        let profileId = (try? c.decode(UUID.self, forKey: .profileId)) ?? id
        let title = (try? c.decode(String.self, forKey: .title)) ?? "Deleted Item"
        let cardType = try? c.decodeIfPresent(CardType.self, forKey: .cardType)
        let snapshotJSON: String
        if let direct = try? c.decodeIfPresent(String.self, forKey: .snapshotJSON), !direct.isEmpty {
            snapshotJSON = direct
        } else if let obj = try? c.decodeIfPresent(JSONValue.self, forKey: .snapshot),
                  let data = try? JSONEncoder().encode(obj) {
            snapshotJSON = String(decoding: data, as: UTF8.self)
        } else {
            snapshotJSON = "{}"
        }
        let deletedBy = (try? c.decodeIfPresent(String.self, forKey: .deletedByDevice))
            ?? (try? c.decodeIfPresent(String.self, forKey: .deletedByDeviceId))
            ?? "Another Computer"
        let deletedAtMs: Int64
        if let ms = try? c.decode(Int64.self, forKey: .deletedAtMs) {
            deletedAtMs = ms
        } else if let dt = try? c.decode(Date.self, forKey: .deletedAt) {
            deletedAtMs = SummonSQLiteStore.ms(from: dt)
        } else {
            deletedAtMs = SummonSQLiteStore.nowMs()
        }
        let expiresAtMs: Int64
        if let ms = try? c.decode(Int64.self, forKey: .expiresAtMs) {
            expiresAtMs = ms
        } else if let dt = try? c.decode(Date.self, forKey: .expiresAt) {
            expiresAtMs = SummonSQLiteStore.ms(from: dt)
        } else {
            expiresAtMs = deletedAtMs + TrashItemRecord.retentionMs
        }
        self.purgedId = nil
        self.record = TrashItemRecord(
            id: id,
            itemType: itemType,
            profileId: profileId,
            title: title,
            cardType: cardType,
            snapshotJSON: snapshotJSON,
            deletedByDevice: deletedBy,
            deletedAtMs: deletedAtMs,
            expiresAtMs: expiresAtMs,
            syncedToCloud: true
        )
    }

    public func encode(to encoder: Encoder) throws {
        if let record {
            try record.encode(to: encoder)
        } else if let purgedId {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(purgedId, forKey: .id)
            try c.encode(true, forKey: .purged)
        }
    }
}

/// Decodes canonical flat Spatial Zone objects returned by `GET /v1/sync/pull`.
public struct PulledZoneDelta: Codable, Equatable, Sendable {
    public var zone: SpatialZone
    public var serverRev: Int64
    public var deletedAtMs: Int64?
    public var fieldTimestamps: [String: Int64]

    public init(
        zone: SpatialZone,
        serverRev: Int64,
        deletedAtMs: Int64? = nil,
        fieldTimestamps: [String: Int64] = [:]
    ) {
        self.zone = zone
        self.serverRev = serverRev
        self.deletedAtMs = deletedAtMs
        self.fieldTimestamps = fieldTimestamps
    }

    private enum MetaKeys: String, CodingKey {
        case serverRev, deletedAt, deletedAtMs, fieldTimestamps
    }

    public init(from decoder: Decoder) throws {
        self.zone = try SpatialZone(from: decoder)
        let meta = try decoder.container(keyedBy: MetaKeys.self)
        self.serverRev = (try? meta.decode(Int64.self, forKey: .serverRev)) ?? 1
        if let ms = try? meta.decodeIfPresent(Int64.self, forKey: .deletedAtMs) {
            self.deletedAtMs = ms
        } else if let isoDate = try? meta.decodeIfPresent(Date.self, forKey: .deletedAt) {
            self.deletedAtMs = SummonSQLiteStore.ms(from: isoDate)
        } else {
            self.deletedAtMs = nil
        }
        self.fieldTimestamps = (try? meta.decode([String: Int64].self, forKey: .fieldTimestamps)) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        try zone.encode(to: encoder)
        var meta = encoder.container(keyedBy: MetaKeys.self)
        try meta.encode(serverRev, forKey: .serverRev)
        if let deletedAtMs {
            try meta.encode(SummonSQLiteStore.date(fromMs: deletedAtMs), forKey: .deletedAt)
        }
        try meta.encode(fieldTimestamps, forKey: .fieldTimestamps)
    }
}

public struct SyncPullChanges: Codable, Equatable, Sendable {
    public var workspaces: [PulledWorkspaceDelta]
    public var zones: [PulledZoneDelta]
    public var cards: [PulledCardDelta]
    public var customThemes: [PulledCustomThemeDelta]
    public var preferences: PulledPreferencesDelta?
    public var revisions: [CardRevisionRecord]
    public var trash: [TrashItemRecord]
    public var purgedTrashIds: [UUID]

    public init(
        workspaces: [PulledWorkspaceDelta] = [],
        zones: [PulledZoneDelta] = [],
        cards: [PulledCardDelta] = [],
        customThemes: [PulledCustomThemeDelta] = [],
        preferences: PulledPreferencesDelta? = nil,
        revisions: [CardRevisionRecord] = [],
        trash: [TrashItemRecord] = [],
        purgedTrashIds: [UUID] = []
    ) {
        self.workspaces = workspaces
        self.zones = zones
        self.cards = cards
        self.customThemes = customThemes
        self.preferences = preferences
        self.revisions = revisions
        self.trash = trash
        self.purgedTrashIds = purgedTrashIds
    }

    private enum CodingKeys: String, CodingKey {
        case workspaces, zones, cards, customThemes, preferences, revisions, trash
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workspaces = (try? c.decode([PulledWorkspaceDelta].self, forKey: .workspaces)) ?? []
        self.zones = (try? c.decode([PulledZoneDelta].self, forKey: .zones)) ?? []
        self.cards = (try? c.decode([PulledCardDelta].self, forKey: .cards)) ?? []
        self.customThemes = (try? c.decode([PulledCustomThemeDelta].self, forKey: .customThemes)) ?? []
        self.preferences = try? c.decodeIfPresent(PulledPreferencesDelta.self, forKey: .preferences)
        let revWires = (try? c.decode([PulledRevisionWire].self, forKey: .revisions)) ?? []
        self.revisions = revWires.compactMap(\.record)
        let trashWires = (try? c.decode([PulledTrashWire].self, forKey: .trash)) ?? []
        self.trash = trashWires.compactMap(\.record)
        self.purgedTrashIds = trashWires.compactMap(\.purgedId)
    }
}

public struct SyncPullResponse: Codable, Equatable, Sendable {
    public var changes: SyncPullChanges
    public var nextCursor: Int64
    public var hasMore: Bool

    public init(changes: SyncPullChanges, nextCursor: Int64, hasMore: Bool = false) {
        self.changes = changes
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

public struct AssetUploadDescriptor: Codable, Equatable, Sendable {
    public var sha256: String
    public var byteSize: Int
    public var mimeType: String
    public var fileExt: String

    public init(sha256: String, byteSize: Int, mimeType: String = "image/png", fileExt: String = "png") {
        self.sha256 = sha256
        self.byteSize = byteSize
        self.mimeType = mimeType
        self.fileExt = fileExt
    }
}

public struct AssetPresignUploadItem: Codable, Equatable, Sendable {
    public var sha256: String
    public var putUrl: String
}

public struct AssetPresignUploadResponse: Codable, Equatable, Sendable {
    public var alreadyExists: [String]
    public var uploadUrls: [AssetPresignUploadItem]
}

public struct AssetPresignDownloadItem: Codable, Equatable, Sendable {
    public var sha256: String
    public var getUrl: String
    public var mimeType: String?
    public var fileExt: String?

    public init(sha256: String, getUrl: String, mimeType: String? = nil, fileExt: String? = nil) {
        self.sha256 = sha256
        self.getUrl = getUrl
        self.mimeType = mimeType
        self.fileExt = fileExt
    }
}

public struct AssetPresignDownloadResponse: Codable, Equatable, Sendable {
    public var downloadUrls: [AssetPresignDownloadItem]
}

// MARK: - Protocol Abstraction (Enables 100% Deterministic Mocked-HTTP XCTests)

public protocol SyncAPIClientProtocol: Sendable {
    func fetchMe(accessToken: String, deviceId: String) async throws -> AccountBootstrapResponse
    func registerDevice(accessToken: String, device: SyncDeviceInfo) async throws -> SyncDeviceInfo
    func fetchDevices(accessToken: String, deviceId: String) async throws -> [SyncDeviceInfo]
    func renameDevice(accessToken: String, deviceId: String, targetDeviceId: String, newName: String) async throws
    func revokeDevice(accessToken: String, deviceId: String, targetDeviceId: String) async throws
    func revokeOtherDevices(accessToken: String, deviceId: String) async throws
    func pushMutations(accessToken: String, deviceId: String, mutations: [SyncPushWireMutation]) async throws -> SyncPushResponse
    func pullChanges(accessToken: String, deviceId: String, cursor: Int64, limit: Int) async throws -> SyncPullResponse
    func presignAssetUploads(accessToken: String, deviceId: String, items: [(sha256: String, byteSize: Int)]) async throws -> AssetPresignUploadResponse
    func presignAssetUploads(accessToken: String, deviceId: String, descriptors: [AssetUploadDescriptor]) async throws -> AssetPresignUploadResponse
    func presignAssetDownloads(accessToken: String, deviceId: String, sha256s: [String]) async throws -> AssetPresignDownloadResponse
    func uploadBinaryToPresignedURL(_ url: URL, data: Data) async throws
    func uploadBinaryToPresignedURL(_ url: URL, data: Data, contentType: String) async throws
    func downloadBinaryFromPresignedURL(_ url: URL) async throws -> Data
    func verifyAppleTransaction(accessToken: String, deviceId: String, signedTransactionJWS: String) async throws -> EntitlementState
    func resendVerificationEmail(accessToken: String, deviceId: String) async throws
    func deleteAccount(accessToken: String, deviceId: String) async throws
}

public extension SyncAPIClientProtocol {
    func presignAssetUploads(
        accessToken: String,
        deviceId: String,
        descriptors: [AssetUploadDescriptor]
    ) async throws -> AssetPresignUploadResponse {
        try await presignAssetUploads(
            accessToken: accessToken,
            deviceId: deviceId,
            items: descriptors.map { ($0.sha256, $0.byteSize) }
        )
    }

    func uploadBinaryToPresignedURL(_ url: URL, data: Data, contentType: String) async throws {
        try await uploadBinaryToPresignedURL(url, data: data)
    }
}

/// Concrete `URLSession` client targeting `https://api.getsummon.app/v1`.
public final class SyncAPIClient: SyncAPIClientProtocol, @unchecked Sendable {
    public let baseURL: URL
    private let session: URLSession

    public init(
        baseURL: URL = URL(string: ProcessInfo.processInfo.environment["SUMMON_API_BASE_URL"] ?? "https://api.getsummon.app/v1")!,
        session: URLSession = .shared
    ) {
        // Ensure a trailing slash so relative endpoint paths preserve `/v1/` instead of stripping the last path segment.
        let normalized = baseURL.absoluteString.hasSuffix("/")
            ? baseURL
            : (URL(string: baseURL.absoluteString + "/") ?? baseURL)
        self.baseURL = normalized
        self.session = session
    }

    public func fetchMe(accessToken: String, deviceId: String) async throws -> AccountBootstrapResponse {
        try await sendJSON(path: "me", method: "GET", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
    }

    public func registerDevice(accessToken: String, device: SyncDeviceInfo) async throws -> SyncDeviceInfo {
        struct Req: Encodable {
            let deviceId: String
            let deviceName: String
            let platform: String
            let edition: String
            let osVersion: String
            let appVersion: String
        }
        struct Wrapper: Decodable { let device: SyncDeviceInfo }
        let res: Wrapper = try await sendJSON(
            path: "devices/register",
            method: "POST",
            accessToken: accessToken,
            deviceId: device.id,
            body: Req(
                deviceId: device.id,
                deviceName: device.deviceName,
                platform: device.platform,
                edition: device.edition,
                osVersion: device.osVersion,
                appVersion: device.appVersion
            )
        )
        return res.device
    }

    public func fetchDevices(accessToken: String, deviceId: String) async throws -> [SyncDeviceInfo] {
        struct Wrapper: Decodable { let devices: [SyncDeviceInfo] }
        let res: Wrapper = try await sendJSON(path: "devices", method: "GET", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
        return res.devices
    }

    public func renameDevice(accessToken: String, deviceId: String, targetDeviceId: String, newName: String) async throws {
        struct Req: Encodable { let deviceName: String }
        struct Empty: Decodable {}
        let encodedId = targetDeviceId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? targetDeviceId
        let _: Empty = try await sendJSON(path: "devices/\(encodedId)", method: "PATCH", accessToken: accessToken, deviceId: deviceId, body: Req(deviceName: newName))
    }

    public func revokeDevice(accessToken: String, deviceId: String, targetDeviceId: String) async throws {
        struct Empty: Decodable {}
        let encodedId = targetDeviceId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? targetDeviceId
        let _: Empty = try await sendJSON(path: "devices/\(encodedId)", method: "DELETE", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
    }

    public func revokeOtherDevices(accessToken: String, deviceId: String) async throws {
        struct Empty: Decodable {}
        let _: Empty = try await sendJSON(path: "devices/revoke-others", method: "POST", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
    }

    public func pushMutations(accessToken: String, deviceId: String, mutations: [SyncPushWireMutation]) async throws -> SyncPushResponse {
        struct Req: Encodable { let mutations: [SyncPushWireMutation] }
        return try await sendJSON(path: "sync/push", method: "POST", accessToken: accessToken, deviceId: deviceId, body: Req(mutations: mutations))
    }

    public func pullChanges(accessToken: String, deviceId: String, cursor: Int64, limit: Int) async throws -> SyncPullResponse {
        try await sendJSON(path: "sync/pull?cursor=\(cursor)&limit=\(limit)", method: "GET", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
    }

    public func presignAssetUploads(accessToken: String, deviceId: String, items: [(sha256: String, byteSize: Int)]) async throws -> AssetPresignUploadResponse {
        try await presignAssetUploads(
            accessToken: accessToken,
            deviceId: deviceId,
            descriptors: items.map { AssetUploadDescriptor(sha256: $0.sha256, byteSize: $0.byteSize) }
        )
    }

    public func presignAssetUploads(accessToken: String, deviceId: String, descriptors: [AssetUploadDescriptor]) async throws -> AssetPresignUploadResponse {
        struct Req: Encodable { let assets: [AssetUploadDescriptor] }
        return try await sendJSON(
            path: "assets/presign-upload",
            method: "POST",
            accessToken: accessToken,
            deviceId: deviceId,
            body: Req(assets: descriptors)
        )
    }

    public func presignAssetDownloads(accessToken: String, deviceId: String, sha256s: [String]) async throws -> AssetPresignDownloadResponse {
        struct Req: Encodable { let hashes: [String] }
        return try await sendJSON(path: "assets/presign-download", method: "POST", accessToken: accessToken, deviceId: deviceId, body: Req(hashes: sha256s))
    }

    public func uploadBinaryToPresignedURL(_ url: URL, data: Data) async throws {
        try await uploadBinaryToPresignedURL(url, data: data, contentType: "image/png")
    }

    public func uploadBinaryToPresignedURL(_ url: URL, data: Data, contentType: String) async throws {
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let (_, response) = try await session.upload(for: req, from: data)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SyncAPIError.serverError(status: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "Asset upload failed")
        }
    }

    public func downloadBinaryFromPresignedURL(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SyncAPIError.serverError(status: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "Asset download failed")
        }
        return data
    }

    public func verifyAppleTransaction(accessToken: String, deviceId: String, signedTransactionJWS: String) async throws -> EntitlementState {
        struct Req: Encodable { let signedTransactionInfo: String }
        struct Res: Decodable { let entitlement: EntitlementState }
        let res: Res = try await sendJSON(path: "billing/apple/verify", method: "POST", accessToken: accessToken, deviceId: deviceId, body: Req(signedTransactionInfo: signedTransactionJWS))
        return res.entitlement
    }

    public func resendVerificationEmail(accessToken: String, deviceId: String) async throws {
        struct Empty: Decodable {}
        let _: Empty = try await sendJSON(path: "account/resend-verification", method: "POST", accessToken: accessToken, deviceId: deviceId, body: Optional<Int>.none)
    }

    public func deleteAccount(accessToken: String, deviceId: String) async throws {
        struct Req: Encodable { let confirm: String }
        struct Empty: Decodable {}
        let _: Empty = try await sendJSON(path: "account", method: "DELETE", accessToken: accessToken, deviceId: deviceId, body: Req(confirm: "DELETE"))
    }

    // MARK: - Core HTTP Request Pipeline

    private func sendJSON<Body: Encodable, Response: Decodable>(
        path: String,
        method: String,
        accessToken: String,
        deviceId: String,
        body: Body?
    ) async throws -> Response {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw SyncAPIError.networkError("Invalid endpoint path: \(path)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(deviceId, forHTTPHeaderField: "X-Summon-Device-Id")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try SummonJSONCoding.makeEncoder().encode(body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw SyncAPIError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw SyncAPIError.networkError("Non-HTTP server response.")
        }

        if (200...299).contains(http.statusCode) {
            if data.isEmpty, let empty = try? JSONDecoder().decode(Response.self, from: Data("{}".utf8)) {
                return empty
            }
            do {
                return try SummonJSONCoding.makeDecoder().decode(Response.self, from: data)
            } catch {
                throw SyncAPIError.decodingError(error.localizedDescription)
            }
        }

        let parsedErr = try? JSONDecoder().decode(APIErrorBody.self, from: data)
        let code = parsedErr?.error.code ?? "HTTP_\(http.statusCode)"
        let message = parsedErr?.error.message ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
        let retryAfter = parsedErr?.error.retryAfterSeconds

        switch http.statusCode {
        case 401:
            throw SyncAPIError.unauthorized(code: code, message: message)
        case 402:
            throw SyncAPIError.proRequired(message: message)
        case 403 where code == "EMAIL_UNVERIFIED":
            throw SyncAPIError.emailUnverified(message: message)
        case 413:
            throw SyncAPIError.quotaExceeded(message: message)
        case 429:
            throw SyncAPIError.rateLimited(retryAfterSeconds: retryAfter, message: message)
        case 500...599:
            throw SyncAPIError.serverError(status: http.statusCode, message: message)
        default:
            throw SyncAPIError.clientError(status: http.statusCode, code: code, message: message)
        }
    }
}

/// Pure-Swift Sendable JSON AST for embedding pre-serialized entity payloads on the wire without
/// Objective-C `NSNumber` bridging (which erroneously coerces numeric `0`/`1` into `false`/`true`).
private enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int64.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([JSONValue].self) {
            self = .array(arr)
        } else if let dict = try? container.decode([String: JSONValue].self) {
            self = .object(dict)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let b):
            try container.encode(b)
        case .int(let i):
            try container.encode(i)
        case .double(let d):
            try container.encode(d)
        case .string(let s):
            try container.encode(s)
        case .array(let arr):
            try container.encode(arr)
        case .object(let dict):
            try container.encode(dict)
        }
    }
}
