import Foundation

// MARK: - Sync Modes, Account Plans & Entitlements

public enum CardSyncMode: String, Codable, CaseIterable, Hashable, Sendable {
    case synced
    case localOnly = "local_only"
}

public enum AccountPlan: String, Codable, CaseIterable, Hashable, Sendable {
    case basic
    case pro
}

public enum EntitlementSource: String, Codable, CaseIterable, Hashable, Sendable {
    case none
    case trial
    case appleIAP = "apple_iap"
    case stripe
}

public enum EntitlementStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case active
    case gracePeriod = "grace_period"
    case lapsed
    case inactive
}

public struct EntitlementState: Codable, Equatable, Hashable, Sendable {
    public var plan: AccountPlan
    public var source: EntitlementSource
    public var status: EntitlementStatus
    public var proUnlockedPermanently: Bool
    public var hasStripeCustomer: Bool
    public var serverHasLocalPro: Bool?
    public var serverHasCloudSync: Bool?
    public var trialEndsAt: Date?
    public var currentPeriodEnd: Date?
    public var cloudArchiveUntil: Date?

    private enum CodingKeys: String, CodingKey {
        case plan, source, status, proUnlockedPermanently, hasStripeCustomer
        case serverHasLocalPro = "hasLocalPro"
        case serverHasCloudSync = "hasCloudSync"
        case trialEndsAt, currentPeriodEnd, cloudArchiveUntil
    }

    public init(
        plan: AccountPlan = .basic,
        source: EntitlementSource = .none,
        status: EntitlementStatus = .inactive,
        proUnlockedPermanently: Bool = false,
        hasStripeCustomer: Bool = false,
        serverHasLocalPro: Bool? = nil,
        serverHasCloudSync: Bool? = nil,
        trialEndsAt: Date? = nil,
        currentPeriodEnd: Date? = nil,
        cloudArchiveUntil: Date? = nil
    ) {
        self.plan = plan
        self.source = source
        self.status = status
        self.proUnlockedPermanently = proUnlockedPermanently
        self.hasStripeCustomer = hasStripeCustomer
        self.serverHasLocalPro = serverHasLocalPro
        self.serverHasCloudSync = serverHasCloudSync
        self.trialEndsAt = trialEndsAt
        self.currentPeriodEnd = currentPeriodEnd
        self.cloudArchiveUntil = cloudArchiveUntil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.plan = try c.decodeIfPresent(AccountPlan.self, forKey: .plan) ?? .basic
        self.source = try c.decodeIfPresent(EntitlementSource.self, forKey: .source) ?? .none
        self.status = try c.decodeIfPresent(EntitlementStatus.self, forKey: .status) ?? .inactive
        self.proUnlockedPermanently = try c.decodeIfPresent(Bool.self, forKey: .proUnlockedPermanently) ?? false
        self.hasStripeCustomer = try c.decodeIfPresent(Bool.self, forKey: .hasStripeCustomer) ?? false
        self.serverHasLocalPro = try c.decodeIfPresent(Bool.self, forKey: .serverHasLocalPro)
        self.serverHasCloudSync = try c.decodeIfPresent(Bool.self, forKey: .serverHasCloudSync)
        self.trialEndsAt = try c.decodeIfPresent(Date.self, forKey: .trialEndsAt)
        self.currentPeriodEnd = try c.decodeIfPresent(Date.self, forKey: .currentPeriodEnd)
        self.cloudArchiveUntil = try c.decodeIfPresent(Date.self, forKey: .cloudArchiveUntil)
    }

    public var isTrialActive: Bool {
        source == .trial && (trialEndsAt.map { $0 > Date() } ?? false)
    }

    /// True whenever Personal Cloud Sync ($3.99/mo subscription or active 14-day trial) is active.
    public var hasCloudSync: Bool {
        if source == .trial && !isTrialActive {
            return false
        }
        if let serverHasCloudSync {
            return serverHasCloudSync
        }
        if isTrialActive { return true }
        return plan == .pro && (status == .active || status == .gracePeriod)
    }

    /// True whenever local Pro features ($29 one-time unlock, active trial, or active Cloud Sync) are unlocked.
    public var hasLocalPro: Bool {
        if source == .trial && !isTrialActive {
            return proUnlockedPermanently
        }
        if let serverHasLocalPro {
            return serverHasLocalPro || proUnlockedPermanently
        }
        return proUnlockedPermanently || hasCloudSync
    }

    /// Compatibility helper used by Cloud Sync and plan-limit checks.
    public var isProOrTrial: Bool {
        hasCloudSync
    }

    public var remainingTrialDays: Int? {
        guard source == .trial, let trialEndsAt, trialEndsAt > Date() else { return nil }
        let seconds = trialEndsAt.timeIntervalSinceNow
        return max(1, Int(ceil(seconds / 86_400.0)))
    }
}

public enum BasicLimitKind: Equatable, Hashable, Sendable {
    case workspaces(limit: Int)
    case cards(limit: Int)

    public static let maxBasicWorkspaces = 3
    public static let maxBasicCards = 50

    public var headline: String {
        switch self {
        case .workspaces(let limit):
            return "You've reached the Basic limit (\(limit) workspaces)"
        case .cards(let limit):
            return "You've reached the Basic limit (\(limit) cards)"
        }
    }
}

// MARK: - Account Session, Linked Identities & Devices

public enum AccountUIState: Equatable, Sendable {
    case signedOut
    case verificationPending
    case activePro
    case syncPausedBasic
    case sessionExpired
}

public struct LinkedAuthIdentity: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { "\(provider):\(providerSub)" }
    public var provider: String        // "auth0" | "google-oauth2" | "apple"
    public var providerSub: String
    public var email: String?

    public init(provider: String, providerSub: String, email: String? = nil) {
        self.provider = provider
        self.providerSub = providerSub
        self.email = email
    }

    public var displayProviderName: String {
        switch provider {
        case "google-oauth2": return "Google"
        case "apple": return "Sign in with Apple"
        default: return "Email & Password"
        }
    }
}

public struct AccountUserProfile: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var email: String
    public var emailVerified: Bool
    public var displayName: String

    public init(id: String, email: String, emailVerified: Bool, displayName: String) {
        self.id = id
        self.email = email
        self.emailVerified = emailVerified
        self.displayName = displayName
    }

    public var initials: String {
        let source = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? email : displayName
        let parts = source.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "@" })
        let chars = parts.prefix(2).compactMap { $0.first }
        return chars.isEmpty ? "S" : String(chars).uppercased()
    }
}

public struct SyncDeviceInfo: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var deviceName: String
    public var platform: String       // "macos" | "windows"
    public var edition: String        // "Summon" | "Summon Direct" | "Summon Windows"
    public var osVersion: String
    public var appVersion: String
    public var lastSyncedAt: Date
    public var revokedAt: Date?

    public init(
        id: String,
        deviceName: String,
        platform: String,
        edition: String,
        osVersion: String,
        appVersion: String,
        lastSyncedAt: Date = Date(),
        revokedAt: Date? = nil
    ) {
        self.id = id
        self.deviceName = deviceName
        self.platform = platform
        self.edition = edition
        self.osVersion = osVersion
        self.appVersion = appVersion
        self.lastSyncedAt = lastSyncedAt
        self.revokedAt = revokedAt
    }
}

public struct SyncQuotaInfo: Codable, Equatable, Hashable, Sendable {
    public static let defaultStorageLimitBytes: Int64 = 2 * 1024 * 1024 * 1024 // 2 GB
    public static let defaultMaxCards = 25_000
    public static let defaultMaxNamedVersionsPerCard = 200

    public var storageBytesUsed: Int64
    public var storageBytesLimit: Int64

    public init(
        storageBytesUsed: Int64 = 0,
        storageBytesLimit: Int64 = SyncQuotaInfo.defaultStorageLimitBytes
    ) {
        self.storageBytesUsed = storageBytesUsed
        self.storageBytesLimit = storageBytesLimit
    }

    public var fractionUsed: Double {
        guard storageBytesLimit > 0 else { return 0 }
        return min(1.0, max(0.0, Double(storageBytesUsed) / Double(storageBytesLimit)))
    }
}

// MARK: - Canonical Wire Entity Types & Outbox

/// Shared wire entity type enum matching `shared/sync-contract/sync-wire-v1.schema.json`,
/// local SQLite `sync_outbox`, and cloud PostgreSQL `sync_changes`.
public enum SyncEntityType: String, Codable, CaseIterable, Hashable, Sendable {
    case workspace
    case zone
    case card
    case customTheme = "custom_theme"
    case preferences
    case revision
    case trash

    /// Deterministic parent->child apply priority for transactional `/v1/sync/push` upserts.
    public var upsertSortOrder: Int {
        switch self {
        case .workspace: return 0
        case .zone: return 1
        case .card: return 2
        case .customTheme: return 3
        case .preferences: return 4
        case .revision: return 5
        case .trash: return 6
        }
    }
}

public enum SyncMutationOperation: String, Codable, CaseIterable, Hashable, Sendable {
    case upsert
    case delete
    case pin
}

public enum CardFieldGroup: String, Codable, CaseIterable, Hashable, Sendable {
    case title
    case cardDescription
    case segments
    case appearance
    case frame
    case terminalConfig
    case browserConfig
    case presets
    case typePayload
}

public struct SyncOutboxRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { mutationId }
    public var seq: Int64
    public var mutationId: String
    public var entityType: SyncEntityType
    public var entityId: String
    public var operation: SyncMutationOperation
    public var changedFields: [String]
    public var payloadJSON: String
    public var baseRev: Int64
    public var clientTimestampMs: Int64
    public var retryCount: Int
    public var nextRetryAtMs: Int64

    public init(
        seq: Int64 = 0,
        mutationId: String = UUID().uuidString,
        entityType: SyncEntityType,
        entityId: String,
        operation: SyncMutationOperation,
        changedFields: [String],
        payloadJSON: String,
        baseRev: Int64 = 0,
        clientTimestampMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        retryCount: Int = 0,
        nextRetryAtMs: Int64 = 0
    ) {
        self.seq = seq
        self.mutationId = mutationId
        self.entityType = entityType
        self.entityId = entityId
        self.operation = operation
        self.changedFields = changedFields
        self.payloadJSON = payloadJSON
        self.baseRev = baseRev
        self.clientTimestampMs = clientTimestampMs
        self.retryCount = retryCount
        self.nextRetryAtMs = nextRetryAtMs
    }
}

// MARK: - Sync Metadata & Cross-Boundary Reference Hints

public struct SyncEntityMeta: Codable, Equatable, Hashable, Sendable {
    public var syncEnabled: Bool
    public var serverRev: Int64
    public var fieldTimestampsMs: [String: Int64]

    public init(
        syncEnabled: Bool = true,
        serverRev: Int64 = 0,
        fieldTimestampsMs: [String: Int64] = [:]
    ) {
        self.syncEnabled = syncEnabled
        self.serverRev = serverRev
        self.fieldTimestampsMs = fieldTimestampsMs
    }
}

/// Optional non-sensitive display hint carried on synced Snippet references targeting a Local-Only card on another machine.
public struct CrossBoundaryReferenceHint: Codable, Equatable, Hashable, Sendable {
    public var occurrenceId: UUID
    public var targetCardId: UUID
    public var lastKnownTitle: String
    public var originDeviceName: String

    public init(occurrenceId: UUID, targetCardId: UUID, lastKnownTitle: String, originDeviceName: String) {
        self.occurrenceId = occurrenceId
        self.targetCardId = targetCardId
        self.lastKnownTitle = lastKnownTitle
        self.originDeviceName = originDeviceName
    }
}

// MARK: - Version History, Trash & Workspace Activity

public enum RevisionKind: String, Codable, CaseIterable, Hashable, Sendable {
    case auto
    case named
    case preRestore = "pre_restore"
    case conflictBackup = "conflict_backup"
    case preDelete = "pre_delete"
}

/// Tracked card content/configuration snapshot stored inside `card_revisions.snapshot_json`.
/// Explicitly excludes spatial layout (`frame`, `zIndex`, `browserExpandedFrame`, `isDedicatedVisible`)
/// so canvas drags/resizes never pollute Version History.
public struct CardRevisionSnapshot: Codable, Equatable, Hashable, Sendable {
    public var cardType: CardType
    public var title: String
    public var cardDescription: String
    public var segments: [ContentSegment]
    public var labelMode: LabelMode
    public var showTitleOnCard: Bool
    public var symbolName: String?
    public var imageAssetId: String?
    public var backgroundColorHex: String
    public var foregroundColorHex: String
    public var darkBackgroundColorHex: String?
    public var darkForegroundColorHex: String?
    public var colorPresetId: String?
    public var terminalDirectory: String
    public var terminalCommand: String
    public var terminalShell: String?
    public var showMiniTerminalOnCard: Bool
    public var browserURL: String
    public var presets: [CardPlaceholderPreset]
    public var typePayload: CardPayload

    public init(card: Card) {
        self.cardType = card.cardType
        self.title = card.title
        self.cardDescription = card.cardDescription
        self.segments = card.segments
        self.labelMode = card.labelMode
        self.showTitleOnCard = card.showTitleOnCard
        self.symbolName = card.symbolName
        self.imageAssetId = card.imageAssetId
        self.backgroundColorHex = card.backgroundColorHex
        self.foregroundColorHex = card.foregroundColorHex
        self.darkBackgroundColorHex = card.darkBackgroundColorHex
        self.darkForegroundColorHex = card.darkForegroundColorHex
        self.colorPresetId = card.colorPresetId
        self.terminalDirectory = card.terminalDirectory
        self.terminalCommand = card.terminalCommand
        self.terminalShell = card.terminalShell
        self.showMiniTerminalOnCard = card.showMiniTerminalOnCard
        self.browserURL = card.browserURL
        self.presets = card.presets
        self.typePayload = card.typePayload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedType = (try? c.decode(CardType.self, forKey: .cardType)) ?? .snippet
        self.cardType = decodedType
        self.title = try c.decode(String.self, forKey: .title)
        self.cardDescription = try c.decodeIfPresent(String.self, forKey: .cardDescription) ?? ""
        self.segments = ContentSegment.normalized(try c.decodeIfPresent([ContentSegment].self, forKey: .segments) ?? [])
        self.labelMode = try c.decodeIfPresent(LabelMode.self, forKey: .labelMode) ?? .text
        self.showTitleOnCard = try c.decodeIfPresent(Bool.self, forKey: .showTitleOnCard) ?? true
        self.symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName)
        self.imageAssetId = try c.decodeIfPresent(String.self, forKey: .imageAssetId)
        self.backgroundColorHex = try c.decodeIfPresent(String.self, forKey: .backgroundColorHex) ?? ColorPalette.themeDefault.backgroundHex
        self.foregroundColorHex = try c.decodeIfPresent(String.self, forKey: .foregroundColorHex) ?? ColorPalette.themeDefault.foregroundHex
        self.darkBackgroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkBackgroundColorHex)
        self.darkForegroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkForegroundColorHex)
        self.colorPresetId = try c.decodeIfPresent(String.self, forKey: .colorPresetId)
        self.terminalDirectory = try c.decodeIfPresent(String.self, forKey: .terminalDirectory) ?? ""
        self.terminalCommand = try c.decodeIfPresent(String.self, forKey: .terminalCommand) ?? ""
        self.terminalShell = try c.decodeIfPresent(String.self, forKey: .terminalShell)
        self.showMiniTerminalOnCard = try c.decodeIfPresent(Bool.self, forKey: .showMiniTerminalOnCard) ?? false
        self.browserURL = try c.decodeIfPresent(String.self, forKey: .browserURL) ?? "https://google.com"
        self.presets = try c.decodeIfPresent([CardPlaceholderPreset].self, forKey: .presets) ?? []
        self.typePayload = CardPayload.decodeFromContainer(c, forKey: .typePayload, cardType: decodedType)
    }

    /// Applies tracked content/config onto an existing `Card`, strictly preserving `id`, `profileId`, and spatial layout.
    public func applying(to existing: Card, now: Date = Date()) -> Card {
        var updated = existing
        updated.title = title
        updated.cardDescription = cardDescription
        updated.segments = ContentSegment.normalized(segments)
        updated.labelMode = labelMode
        updated.showTitleOnCard = showTitleOnCard
        updated.symbolName = symbolName
        updated.imageAssetId = imageAssetId
        updated.backgroundColorHex = backgroundColorHex
        updated.foregroundColorHex = foregroundColorHex
        updated.darkBackgroundColorHex = darkBackgroundColorHex
        updated.darkForegroundColorHex = darkForegroundColorHex
        updated.colorPresetId = colorPresetId
        updated.terminalDirectory = terminalDirectory
        updated.terminalCommand = terminalCommand
        updated.terminalShell = terminalShell
        updated.showMiniTerminalOnCard = showMiniTerminalOnCard
        updated.browserURL = browserURL
        updated.presets = presets
        updated.typePayload = typePayload
        updated.updatedAt = now
        return updated
    }
}

public struct CardRevisionRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var cardId: UUID
    public var profileId: UUID
    public var actorDeviceId: String
    public var actorDeviceName: String
    public var revisionKind: RevisionKind
    public var label: String?
    public var isPinned: Bool
    public var summary: String
    public var contentHash: String
    public var snapshot: CardRevisionSnapshot
    public var conflictDismissed: Bool
    public var syncedToCloud: Bool
    public var createdAtMs: Int64

    public init(
        id: UUID = UUID(),
        cardId: UUID,
        profileId: UUID,
        actorDeviceId: String,
        actorDeviceName: String,
        revisionKind: RevisionKind,
        label: String? = nil,
        isPinned: Bool = false,
        summary: String,
        contentHash: String,
        snapshot: CardRevisionSnapshot,
        conflictDismissed: Bool = false,
        syncedToCloud: Bool = false,
        createdAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.cardId = cardId
        self.profileId = profileId
        self.actorDeviceId = actorDeviceId
        self.actorDeviceName = actorDeviceName
        self.revisionKind = revisionKind
        self.label = label
        self.isPinned = isPinned
        self.summary = summary
        self.contentHash = contentHash
        self.snapshot = snapshot
        self.conflictDismissed = conflictDismissed
        self.syncedToCloud = syncedToCloud
        self.createdAtMs = createdAtMs
    }

    public var createdAt: Date {
        Date(timeIntervalSince1970: Double(createdAtMs) / 1000.0)
    }
}

public enum TrashItemType: String, Codable, Hashable, Sendable {
    case card
    case profile
}

public struct TrashProfileBundle: Codable, Equatable, Sendable {
    public var profile: Profile
    public var zones: [SpatialZone]
    public var cards: [Card]

    public init(profile: Profile, zones: [SpatialZone] = [], cards: [Card]) {
        self.profile = profile
        self.zones = zones
        self.cards = cards
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.profile = try c.decode(Profile.self, forKey: .profile)
        self.zones = try c.decodeIfPresent([SpatialZone].self, forKey: .zones) ?? []
        self.cards = try c.decode([Card].self, forKey: .cards)
    }
}

public struct TrashItemRecord: Codable, Equatable, Identifiable, Sendable {
    public static let retentionDays: Int64 = 30
    public static let retentionMs: Int64 = retentionDays * 86_400 * 1000

    public var id: UUID
    public var itemType: TrashItemType
    public var profileId: UUID
    public var title: String
    public var cardType: CardType?
    public var snapshotJSON: String
    public var deletedByDevice: String
    public var deletedAtMs: Int64
    public var expiresAtMs: Int64
    public var syncedToCloud: Bool

    public init(
        id: UUID,
        itemType: TrashItemType,
        profileId: UUID,
        title: String,
        cardType: CardType? = nil,
        snapshotJSON: String,
        deletedByDevice: String,
        deletedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        expiresAtMs: Int64? = nil,
        syncedToCloud: Bool = false
    ) {
        self.id = id
        self.itemType = itemType
        self.profileId = profileId
        self.title = title
        self.cardType = cardType
        self.snapshotJSON = snapshotJSON
        self.deletedByDevice = deletedByDevice
        self.deletedAtMs = deletedAtMs
        self.expiresAtMs = expiresAtMs ?? (deletedAtMs + Self.retentionMs)
        self.syncedToCloud = syncedToCloud
    }

    public var deletedAt: Date {
        Date(timeIntervalSince1970: Double(deletedAtMs) / 1000.0)
    }

    public var daysRemaining: Int {
        let remainingMs = expiresAtMs - Int64(Date().timeIntervalSince1970 * 1000)
        guard remainingMs > 0 else { return 0 }
        return max(1, Int(ceil(Double(remainingMs) / 86_400_000.0)))
    }
}

public enum WorkspaceActivityEventType: String, Codable, Hashable, Sendable {
    case renamed
    case cardCreated = "card_created"
    case cardDeleted = "card_deleted"
    case cardRestored = "card_restored"
    case conflictSaved = "conflict_saved"
}

public struct WorkspaceActivityRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var profileId: UUID
    public var actorDeviceName: String
    public var eventType: WorkspaceActivityEventType
    public var targetCardId: UUID?
    public var targetTitle: String
    public var createdAtMs: Int64

    public init(
        id: UUID = UUID(),
        profileId: UUID,
        actorDeviceName: String,
        eventType: WorkspaceActivityEventType,
        targetCardId: UUID? = nil,
        targetTitle: String,
        createdAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.profileId = profileId
        self.actorDeviceName = actorDeviceName
        self.eventType = eventType
        self.targetCardId = targetCardId
        self.targetTitle = targetTitle
        self.createdAtMs = createdAtMs
    }

    public var createdAt: Date {
        Date(timeIntervalSince1970: Double(createdAtMs) / 1000.0)
    }

    public var displayActionText: String {
        switch eventType {
        case .renamed: return "Renamed workspace to \(targetTitle)"
        case .cardCreated: return "Created \(targetTitle)"
        case .cardDeleted: return "Deleted \(targetTitle)"
        case .cardRestored: return "Restored \(targetTitle)"
        case .conflictSaved: return "Saved offline conflict for \(targetTitle)"
        }
    }
}

// MARK: - Sync UI Flow Models (Sync-OFF Option B, First Sign-In Merge, Runtime Status)

public enum SyncOffTarget: Equatable, Identifiable, Sendable {
    case card(cardId: UUID, title: String, referencingParentTitles: [String])
    case profile(profileId: UUID, name: String, referencingParentTitles: [String])

    public var id: String {
        switch self {
        case .card(let id, _, _): return "card-\(id.uuidString)"
        case .profile(let id, _, _): return "profile-\(id.uuidString)"
        }
    }

    public var displayTitle: String {
        switch self {
        case .card(_, let title, _): return title
        case .profile(_, let name, _): return name
        }
    }

    public var referencingParentTitles: [String] {
        switch self {
        case .card(_, _, let parents): return parents
        case .profile(_, _, let parents): return parents
        }
    }
}

public enum SyncOffChoice: Equatable, Sendable {
    /// Option B Default: Leaves cloud item intact on other devices and creates an independent `(Local)` duplicate here.
    case keepCloudAndDuplicateLocal
    /// Moves this item to Local Only and removes the cloud copy (moves to 30-day cloud Trash).
    case moveToLocalAndRemoveFromCloud
}

public enum FirstSignInMergeChoice: Equatable, Sendable {
    case mergeBoth
    case keepLocalAsLocalOnlyAndDownloadCloud
    case replaceLocalWithCloud
}

public enum AccountSwitchChoice: Equatable, Sendable {
    case startCleanForNewAccount
    case importAndMergeLocalWorkspaces
}

public struct PendingFirstSignInContext: Equatable, Identifiable, Sendable {
    public var id: String { "\(isAccountSwitch ? "switch" : "merge"):\(newAccountEmail)" }
    public var isAccountSwitch: Bool
    public var newAccountEmail: String
    public var localWorkspaceCount: Int
    public var localCardCount: Int
    public var cloudWorkspaceCount: Int
    public var cloudCardCount: Int

    public init(
        isAccountSwitch: Bool,
        newAccountEmail: String,
        localWorkspaceCount: Int,
        localCardCount: Int,
        cloudWorkspaceCount: Int,
        cloudCardCount: Int
    ) {
        self.isAccountSwitch = isAccountSwitch
        self.newAccountEmail = newAccountEmail
        self.localWorkspaceCount = localWorkspaceCount
        self.localCardCount = localCardCount
        self.cloudWorkspaceCount = cloudWorkspaceCount
        self.cloudCardCount = cloudCardCount
    }
}

public enum SyncRuntimeStatus: Equatable, Sendable {
    case idle
    case syncing(pendingCount: Int)
    case synced(Date)
    case offline(queuedCount: Int)
    case attention(String)

    public var statusLine: String {
        switch self {
        case .idle:
            return "Ready to sync"
        case .syncing(let count):
            return count > 0 ? "Syncing \(count) \(count == 1 ? "change" : "changes")…" : "Syncing…"
        case .synced(let date):
            let elapsed = max(0, Int(Date().timeIntervalSince(date)))
            if elapsed < 45 { return "Synced · Just now" }
            if elapsed < 3600 { return "Synced · \(elapsed / 60)m ago" }
            return "Synced · \(elapsed / 3600)h ago"
        case .offline(let queued):
            return queued > 0 ? "Offline · \(queued) \(queued == 1 ? "edit" : "edits") queued" : "Offline"
        case .attention(let message):
            return message
        }
    }

    public var needsAttention: Bool {
        if case .attention = self { return true }
        return false
    }
}

/// Persisted machine-local sync cursor, identity guard, and cached entitlement metadata stored in `local_device_state`.
public struct LocalSyncDeviceMetadata: Codable, Equatable, Sendable {
    public var deviceId: String
    public var ownerUserId: String?
    public var syncActiveAppearance: Bool
    public var shortcutLocalOverride: Bool
    public var syncCursor: Int64
    public var lastSyncedAtMs: Int64?
    public var entitlement: EntitlementState

    public init(
        deviceId: String = UUID().uuidString,
        ownerUserId: String? = nil,
        syncActiveAppearance: Bool = false,
        shortcutLocalOverride: Bool = false,
        syncCursor: Int64 = 0,
        lastSyncedAtMs: Int64? = nil,
        entitlement: EntitlementState = EntitlementState()
    ) {
        self.deviceId = deviceId
        self.ownerUserId = ownerUserId
        self.syncActiveAppearance = syncActiveAppearance
        self.shortcutLocalOverride = shortcutLocalOverride
        self.syncCursor = syncCursor
        self.lastSyncedAtMs = lastSyncedAtMs
        self.entitlement = entitlement
    }
}
