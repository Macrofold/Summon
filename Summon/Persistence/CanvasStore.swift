import Foundation
import CoreGraphics
import Observation
import AppKit

public struct OverlaySafeInsets: Equatable, Sendable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat

    public init(top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }

    public static let zero = OverlaySafeInsets()
}

public enum OverlayFocusedSurface: Equatable, Hashable, Sendable {
    case none
    case zone(UUID)
    case masterList
    case card(UUID)
    case expandedBrowser(UUID)
    case expandedTerminal(UUID)
    case cardEditor(UUID)
    case zoneEditor(UUID)
    case aiTaskWindow(UUID)
    case aiChatWindow(UUID)
    case modal
}

public enum TerminalCardViewState: Equatable, Sendable {
    case hidden
    case mini
    case popout
}

public enum ProfileSwitcherAnchor: Equatable, Sendable {
    case masterList
    case topHudPill
}

public struct EditorHistoryEntry: Equatable, Sendable {
    public let cardId: UUID
    public let profileId: UUID
    public var caretLocation: Int

    public init(cardId: UUID, profileId: UUID, caretLocation: Int = 0) {
        self.cardId = cardId
        self.profileId = profileId
        self.caretLocation = caretLocation
    }
}

public struct CopyToastState: Equatable, Sendable {
    public let id: UUID
    public let cardId: UUID
    public let cardTitle: String
    public let invocationToken: UUID
    public let profileId: UUID
    /// When non-nil, rendered verbatim instead of `"Copied / Pasting “<cardTitle>”"`.
    public let customMessage: String?

    public init(
        id: UUID = UUID(),
        cardId: UUID,
        cardTitle: String,
        invocationToken: UUID,
        profileId: UUID,
        customMessage: String? = nil
    ) {
        self.id = id
        self.cardId = cardId
        self.cardTitle = cardTitle
        self.invocationToken = invocationToken
        self.profileId = profileId
        self.customMessage = customMessage
    }
}

public struct CardDeletionBlockedError: Error, Equatable, Sendable {
    public let blockingParents: [BacklinkEntry]

    public init(blockingParents: [BacklinkEntry]) {
        self.blockingParents = blockingParents
    }
}

public struct PlanLimitReachedError: Error, Equatable, LocalizedError, Sendable {
    public let kind: PlanLimitKind

    public init(kind: PlanLimitKind) {
        self.kind = kind
    }

    public var errorDescription: String? { kind.headline }
}

public enum ProfileValidationError: Equatable, Sendable, LocalizedError {
    case blankName
    case duplicateName(String)
    case cannotDeleteLastProfile
    case profileNotFound
    case planLimitReached(limit: Int)

    public var errorDescription: String? {
        switch self {
        case .blankName:
            return "Profile name cannot be blank."
        case .duplicateName(let name):
            return "A profile named “\(name)” already exists."
        case .cannotDeleteLastProfile:
            return "The last remaining profile cannot be deleted."
        case .profileNotFound:
            return "Profile could not be found."
        case .planLimitReached(let limit):
            return "Summon Free supports up to \(limit) \(limit == 1 ? "workspace" : "workspaces"). Unlock Summon Pro for unlimited workspaces."
        }
    }
}

/// Central @MainActor source of truth for profiles, cards, drafts, settings, editing navigation,
/// non-blocking crash-safe persistence, O(1) derived indexes, and generation-guarded clipboard publishing.
@MainActor
@Observable
public final class CanvasStore {
    // MARK: - Dependencies

    public let persistence: CanvasStorePersistence
    public let imageStore: ImageAssetStore
    public let clipboard: ClipboardPublishing
    public let terminalManager: TerminalSessionManager
    public let browserManager: BrowserSessionManager
    public let runtimeRegistry: ActiveCardRuntimeRegistry
    public let aiAgentRegistry: AIAgentRegistry
    public let aiTaskManager: AITaskSessionManager
    public let aiQuickChatManager: AIQuickChatManager
    public let macroEngine: MacroExecutionEngine
    public let syncCoordinator: SyncCoordinator

    /// Enforces Summon Free capacity caps (`1` workspace / `15` cards total). Defaults to `true` in official signed
    /// builds (and whenever `SUMMON_SIMULATE_TIER=free` is set), and `false` in unsigned open-source dev builds
    /// and XCTest unless explicitly overridden.
    @ObservationIgnored public var enforcePlanLimits: Bool = true

    /// Transient in-memory flag set only when the user clicks an external Stripe checkout/billing link in `SummonDirect`.
    /// Guards focus-return entitlement refresh so ordinary `⌃Space` summons trigger zero network calls.
    @ObservationIgnored public var hasPendingCheckoutInBrowser: Bool = false

    // MARK: - Persistent Data (Single O(1) Source of Truth)

    public internal(set) var profiles: [Profile] = []
    public internal(set) var zonesById: [UUID: SpatialZone] = [:]
    public internal(set) var cardsById: [UUID: Card] = [:]
    public internal(set) var draftsByCardId: [UUID: CardDraft] = [:]
    public internal(set) var settings: AppSettings = AppSettings()

    // MARK: - Sync, Entitlement, History & Trash State (`SYN03`/`SYN05`)

    public internal(set) var syncMetadata: LocalSyncDeviceMetadata = LocalSyncDeviceMetadata()
    public internal(set) var profileSyncMeta: [UUID: SyncEntityMeta] = [:]
    public internal(set) var zoneSyncMeta: [UUID: SyncEntityMeta] = [:]
    public internal(set) var cardSyncMeta: [UUID: SyncEntityMeta] = [:]
    public internal(set) var customThemeSyncMeta: [String: SyncEntityMeta] = [:]
    public internal(set) var portableSettingsSyncMeta: SyncEntityMeta = SyncEntityMeta()
    public internal(set) var crossBoundaryHintsByCardId: [UUID: [CrossBoundaryReferenceHint]] = [:]

    public internal(set) var signedInUser: AccountUserProfile?
    public internal(set) var linkedIdentities: [LinkedAuthIdentity] = []
    public internal(set) var signedInDevices: [SyncDeviceInfo] = []
    public internal(set) var syncQuota: SyncQuotaInfo = SyncQuotaInfo()
    public internal(set) var accountUIState: AccountUIState = .signedOut
    public var syncStatus: SyncRuntimeStatus = .idle
    public var accountErrorMessage: String?
    public internal(set) var unreviewedConflictCardIds: Set<UUID> = []
    public internal(set) var conflictDeviceNameByCardId: [UUID: String] = [:]

    // Sync, History & Trash Modal Triggers (wired into innermost-first `handleEscapeKey()`)
    public var historyModalCardId: UUID?
    public var isWorkspaceTrashOpen: Bool = false
    public var pendingSyncOffTarget: SyncOffTarget?
    public var activePlanLimitPrompt: PlanLimitKind?
    public var pendingFirstSignIn: PendingFirstSignInContext?
    public var requestedSettingsTab: SettingsTab?
    public var billingToastMessage: String?
    public var undoRestoreToast: (cardId: UUID, message: String, preRestoreRevisionId: UUID)?
    public var isAccountSignInInFlight: Bool = false
    public var isSettingsWindowVisible: Bool = false
    public var isExchangeOperationBusy: Bool = false
    @ObservationIgnored internal var billingToastTask: Task<Void, Never>?
    @ObservationIgnored internal var undoRestoreToastTask: Task<Void, Never>?
    @ObservationIgnored internal var editingRevisionIdleTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored internal var editingCardDirtySinceMs: [UUID: Int64] = [:]
    @ObservationIgnored internal var editingCardDirtyFields: [UUID: Set<CardFieldGroup>] = [:]
    @ObservationIgnored internal var latestRevisionCacheByCardId: [UUID: CardRevisionRecord] = [:]
    @ObservationIgnored internal var deferredRemoteCardUpdates: [UUID: PulledCardDelta] = [:]

    // Granular SQLite Dirty Tracking (O(changed rows) commits; zero full-store rewrites on single edits!)
    @ObservationIgnored internal var dirtyProfileIds: Set<UUID> = []
    @ObservationIgnored internal var deletedProfileIds: Set<UUID> = []
    @ObservationIgnored internal var dirtyZoneIds: Set<UUID> = []
    @ObservationIgnored internal var deletedZoneIds: Set<UUID> = []
    @ObservationIgnored internal var dirtyCardIds: Set<UUID> = []
    @ObservationIgnored internal var deletedCardIds: Set<UUID> = []
    @ObservationIgnored internal var dirtyCustomThemeIds: Set<String> = []
    @ObservationIgnored internal var deletedCustomThemeIds: Set<String> = []
    @ObservationIgnored internal var dirtyPortableSettingsFlag: Bool = false
    @ObservationIgnored internal var dirtyLocalDeviceStateFlag: Bool = false
    @ObservationIgnored internal var dirtySyncMetaOnlyFlag: Bool = false
    @ObservationIgnored internal var dirtyOverrideCardIds: Set<UUID> = []
    @ObservationIgnored internal var deletedOverrideCardIds: Set<UUID> = []
    @ObservationIgnored internal var dirtyDraftCardIds: Set<UUID> = []
    @ObservationIgnored internal var deletedDraftCardIds: Set<UUID> = []
    @ObservationIgnored internal var needsFullPortableReplace: Bool = false
    @ObservationIgnored internal var needsFullLocalReplace: Bool = false
    @ObservationIgnored internal var pendingOutboxRecords: [SyncOutboxRecord] = []
    @ObservationIgnored internal var pendingDeletedOutboxEntities: [(entityType: SyncEntityType, entityId: String)] = []
    @ObservationIgnored internal var pendingRevisions: [CardRevisionRecord] = []
    @ObservationIgnored internal var pendingRevisionPruneCardIds: Set<UUID> = []
    @ObservationIgnored internal var pendingTrashItems: [TrashItemRecord] = []
    @ObservationIgnored internal var pendingDeletedTrashIds: [UUID] = []
    @ObservationIgnored internal var pendingActivities: [WorkspaceActivityRecord] = []

    /// Convenience snapshot of all cards across profiles (prefer `cardsById` or `totalCardCount` on hot paths).
    public var cards: [Card] { Array(cardsById.values) }
    public var totalCardCount: Int { cardsById.count }

    // MARK: - Derived O(1) Indexes & Cached Projections (§14.2)

    public internal(set) var activeProfileId: UUID
    public internal(set) var activeProfileCardsSorted: [Card] = []
    public internal(set) var activeDedicatedCardsOrdered: [Card] = []
    /// Cached Browser cards in the active profile so `ExpandedBrowsersLayer` and `Escape` never scan 3,000+ non-browser cards.
    public internal(set) var activeBrowserCards: [Card] = []
    public internal(set) var activeZonesOrdered: [SpatialZone] = []
    /// Monotonic revision bumped ONLY when a card's short title is added, renamed, or removed —
    /// lets referencing cards (`@Card`, Macro steps, Checklist links) observe title changes without
    /// subscribing every canvas card to the entire `cardsById` dictionary on drag/edit/check.
    public private(set) var cardTitleRevision: Int = 0
    /// Monotonic revision bumped ONLY when a profile is added, renamed, or removed.
    public private(set) var profileNameRevision: Int = 0
    @ObservationIgnored private var nonObservedShortTitlesById: [UUID: String] = [:]
    @ObservationIgnored private var nonObservedProfileNamesById: [UUID: String] = [:]
    /// Precomputed O(1)-lookup zone membership map rebuilt inside `rebuildActiveProfileCaches()`
    /// so SwiftUI zone/card views never run O(Z^2 * C) containment scans inside `body`.
    public internal(set) var activeZoneMemberCardIdsByZoneId: [UUID: [UUID]] = [:]

    /// O(1) membership indexes: profileId -> set of owned card / zone IDs.
    @ObservationIgnored internal var cardIdsByProfile: [UUID: Set<UUID>] = [:]
    @ObservationIgnored internal var zoneIdsByProfile: [UUID: Set<UUID>] = [:]
    /// O(1) derived reverse-reference index: targetCardId -> [parentCardId: occurrenceCount] (same-profile only, §13.1).
    @ObservationIgnored internal var backlinksByTarget: [UUID: [UUID: Int]] = [:]
    /// Monotonic token bumped whenever backlinks change so SwiftUI editors observe live backlink updates cheaply.
    public internal(set) var backlinkVersion: Int = 0
    /// Monotonic token bumped when missing cloud images/vault assets finish downloading locally so views re-read thumbnails.
    public internal(set) var assetRefreshVersion: Int = 0
    /// Live set of card IDs currently hosted in floating always-on-top pinned panels (synced by `PinnedCardsWindowManager`).
    public internal(set) var pinnedCardIds: Set<UUID> = []
    /// Asset IDs temporarily shielded from disk pruning while an in-card Undo toast (e.g. File Board Clear All) is active.
    @ObservationIgnored private var undoProtectedAssetIds: Set<String> = []
    /// Set when `pruneUnreferencedImageAssets()` is requested while SQLite writes are still pending or in flight.
    @ObservationIgnored private var pendingPruneAfterCommit: Bool = false
    /// O(1) max z-index for the active profile so drag-start z-ordering never allocates or scans.
    @ObservationIgnored internal var activeMaxZIndex: Int = 0
    /// Lazily cached pre-folded search indexes per profile; stays warm across profile switches!
    @ObservationIgnored internal var searchIndexByProfile: [UUID: [IndexedCardSearchEntry]] = [:]

    // MARK: - Persistence Health & Background Save Coordination (§7.2)

    public private(set) var hasUnsavedChanges: Bool = false
    public private(set) var persistenceError: String?
    public private(set) var isSaving: Bool = false

    // Local per-device overrides & persistence tracking (`STO03` independent dirty flags)
    public internal(set) var localCardOverrides: [UUID: CardLocalOverride] = [:]
    public internal(set) var customCLIAgents: [CustomCLIAgentProfile] = []
    @ObservationIgnored internal var preservedWindowsShortcut: WindowsShortcut?
    @ObservationIgnored internal var preservedPeekWindowsShortcut: WindowsShortcut?
    @ObservationIgnored internal var preservedDefaultTerminalShell: String?
    @ObservationIgnored internal var preservedTerminalCtrlCCopiesWhenSelected: Bool = true
    /// Short-TTL directory existence cache preventing repeated synchronous `stat()` syscalls inside SwiftUI `body`.
    @ObservationIgnored private var directoryExistsCache: [String: (exists: Bool, checkedAt: ContinuousClock.Instant)] = [:]

    @ObservationIgnored private var pendingSaveTask: Task<Void, Never>?
    @ObservationIgnored private var latestPortableGeneration: UInt64 = 0
    @ObservationIgnored private var persistedPortableGeneration: UInt64 = 0
    @ObservationIgnored private var latestLocalGeneration: UInt64 = 0
    @ObservationIgnored private var persistedLocalGeneration: UInt64 = 0
    @ObservationIgnored public var autosaveDebounceNanoseconds: UInt64 = 250_000_000 // 250 ms (<= 300 ms §7.2)

    // MARK: - Overlay Session & Transient UI State

    public var isOverlayVisible: Bool = false
    public private(set) var currentInvocationToken: UUID = UUID()
    public var usableCanvasSize: CGSize = CGSize(width: 1440, height: 900)
    public var overlaySafeInsets: OverlaySafeInsets = .zero
    public var isPresentingAuxiliaryModal: Bool = false
    @ObservationIgnored private var auxiliaryModalDepth: Int = 0

    /// Reference-counted guard for system modals (`ASWebAuthenticationSession`, `NSOpenPanel`, `NSSavePanel`)
    /// so overlapping modal flows can never leave `isPresentingAuxiliaryModal` permanently stuck `true`.
    public func beginAuxiliaryModal() {
        auxiliaryModalDepth += 1
        isPresentingAuxiliaryModal = auxiliaryModalDepth > 0
    }

    public func endAuxiliaryModal() {
        auxiliaryModalDepth = max(0, auxiliaryModalDepth - 1)
        isPresentingAuxiliaryModal = auxiliaryModalDepth > 0
    }

    // Unified Canvas Element Inspector & Back Stack (§7.1, §7.2)
    public var editingTarget: CanvasEditorTarget? = nil

    /// Compatibility facade over `editingTarget` for callers inspecting or clearing the active Card Editor.
    public var editingCardId: UUID? {
        get {
            if case .card(let id) = editingTarget { return id }
            return nil
        }
        set {
            if let id = newValue {
                editingTarget = .card(id)
            } else if case .card = editingTarget {
                editingTarget = nil
            }
        }
    }

    /// Active Spatial Zone currently open in the unified Canvas Element Inspector.
    public var editingZoneId: UUID? {
        get {
            if case .zone(let id) = editingTarget { return id }
            return nil
        }
        set {
            if let id = newValue {
                editingTarget = .zone(id)
            } else if case .zone = editingTarget {
                editingTarget = nil
            }
        }
    }

    /// True whenever the unified Canvas Element Inspector is open for any element (Card, Spatial Zone, etc.).
    public var hasActiveEditor: Bool { editingTarget != nil }

    public var activeEditorAnchorFrame: CGRect?
    public var editorBackStack: [EditorHistoryEntry] = []
    public var currentEditorCaretLocation: Int = 0
    public var editorReloadVersion: Int = 0

    // Transient Picker & Dropdown States (for innermost Escape dismissal §4.2)
    public var isNewCardTypePickerOpen: Bool = false
    public var pendingScratchpadFocusCardId: UUID? = nil
    public var isMasterListDropdownOpen: Bool = false
    public var isAtPickerOpen: Bool = false
    public var isIconPickerOpen: Bool = false
    public var isThemePickerOpen: Bool = false
    public var isProfileSwitcherOpen: Bool = false
    public var profileSwitcherAnchor: ProfileSwitcherAnchor = .masterList
    public var isProfileManagementOpen: Bool = false
    public var isNewProfilePromptOpen: Bool = false
    public var deleteBlockedParents: [BacklinkEntry]?
    public var deleteBlockedCardId: UUID?
    public var deleteConfirmationCardId: UUID?
    public var activeFillerSession: InlineFillerSession?
    public var isQuickJumpOpen: Bool = false
    public var isProfileLocked: Bool = false
    public var autoSwitchedAppName: String?
    public var autoSwitchedAppBundleId: String?
    public var lastExternalAppName: String = ""
    public var isPeekingOverlay: Bool = false
    public var recentActivatedCardIds: [UUID] = []

    // Active Surface Focus, Floating Window Z-Order, Terminal View States, Tooltip Manager & HUD Bar Position
    public internal(set) var focusedSurface: OverlayFocusedSurface = .none
    public internal(set) var browserZOrder: [UUID] = []
    public internal(set) var floatingWindowZOrder: [OverlayFocusedSurface] = []
    public internal(set) var terminalViewStateByCardId: [UUID: TerminalCardViewState] = [:]
    public let tooltipManager = SummonTooltipManager()
    public var hudBarOrigin: CGPoint? = {
        let d = UserDefaults.standard
        if d.object(forKey: "summon.hudBarOriginX") != nil && d.object(forKey: "summon.hudBarOriginY") != nil {
            return CGPoint(x: d.double(forKey: "summon.hudBarOriginX"), y: d.double(forKey: "summon.hudBarOriginY"))
        }
        return nil
    }()
    public var hudBarMeasuredSize: CGSize = CGSize(width: 520, height: 44)
    /// Supplies the live OverlayPanel visible screen frame so Tear-Off Pinning spawns at the exact card position.
    @ObservationIgnored public var overlayScreenFrameProvider: (() -> NSRect?)?

    // Hover, Flash & Highlight State (§6.2, §10, §11)
    public var highlightedCardId: UUID?
    public internal(set) var flashedCardId: UUID?
    public internal(set) var flashPulseVersion: Int = 0
    public var activeDescriptionCardId: UUID?
    /// Tracks whether the subtle 16-pt alignment grid is currently visible (active drag/resize with Shift NOT held).
    public var isShiftSnappingActive: Bool = false
    /// Non-observed live Shift callback registered ONLY by the single actively dragging/resizing surface,
    /// eliminating `@Observable` redraw fan-out across 150 idle cards on every Shift keypress.
    @ObservationIgnored public var activeShiftDragHandler: ((Bool) -> Void)?
    public var activeSnapPoint: CGPoint?
    public var pendingInlineRenameZoneId: UUID? = nil
    @ObservationIgnored private var flashGlowTask: Task<Void, Never>?

    // Whole-Card Copy State, Auto-Dismissing Notice Banner & Cancellation (§12.2, A41, A43)
    public private(set) var isResolvingCopy: Bool = false
    public var copiedToast: CopyToastState?
    public var errorBanner: String? {
        didSet {
            guard errorBanner != oldValue else { return }
            scheduleErrorBannerAutoDismissIfNeeded()
        }
    }
    public internal(set) var errorBannerToken: UUID = UUID()
    public internal(set) var errorBannerDurationSeconds: Double? = nil
    @ObservationIgnored public var noticeAutoDismissDurationSeconds: Double = 10.0
    @ObservationIgnored private var errorBannerDismissTask: Task<Void, Never>?
    @ObservationIgnored private var latestCopyRequestId: UUID?
    @ObservationIgnored private var activeCopyTask: Task<Void, Never>?
    @ObservationIgnored private var toastDismissTask: Task<Void, Never>?
    @ObservationIgnored internal var creationCounterByProfile: [UUID: Int] = [:]

    /// Optional test hook for simulating slow large-card copy resolution (A41).
    @ObservationIgnored public var simulatedCopyDelayNanoseconds: UInt64 = 0

    /// Callbacks bridging store state transitions to AppKit controllers.
    /// `onCopyConfirmedShouldDismiss` receives `(invocationToken, profileId, skipAutoPaste)`.
    @ObservationIgnored public var onCopyConfirmedShouldDismiss: ((UUID, UUID, Bool) -> Void)?
    @ObservationIgnored public var onPersistenceHealthChanged: ((Bool) -> Void)?
    @ObservationIgnored public var onShortcutChanged: ((GlobalShortcut) -> Void)?
    @ObservationIgnored public var onAppearanceChanged: ((AppearancePreference) -> Void)?
    @ObservationIgnored public var onShowInDockChanged: ((Bool) -> Void)?
    @ObservationIgnored public var onTogglePinCard: ((UUID) -> Void)?
    @ObservationIgnored public var onPinCard: ((UUID) -> Void)?
    @ObservationIgnored public var onUnpinCard: ((UUID) -> Void)?
    @ObservationIgnored public var onUnpinAllCards: (() -> Void)?
    @ObservationIgnored public var onSyncPinnedWindowLevel: ((Bool) -> Void)?
    @ObservationIgnored public var onFadeOverlayForFileDrag: (() -> Void)?
    @ObservationIgnored public var onFinishOverlayFileDrag: ((Bool) -> Void)?
    @ObservationIgnored public var onDismissOverlayForLaunch: (() -> Void)?
    @ObservationIgnored public var onRequestShowOverlayInteractive: (() -> Void)?
    @ObservationIgnored public var onDismissAndAutoPaste: (() -> Void)?
    @ObservationIgnored public var onOpenSettings: ((SettingsTab?) -> Void)?
    @ObservationIgnored public var previousFrontmostAppProvider: (() -> NSRunningApplication?)?
    public var activeZoneDrag: ActiveZoneDragState? = nil
    public var pendingLauncherConfirmCardId: UUID? = nil
    public var isStarterBoardsGalleryOpen: Bool = false
    public var pendingExternalImportPayload: ValidatedImportPayload? = nil

    public var hasCompletedOnboarding: Bool {
        get { settings.hasCompletedOnboarding }
        set {
            guard settings.hasCompletedOnboarding != newValue else { return }
            settings.hasCompletedOnboarding = newValue
            markDirtyAndScheduleSave(portable: false, local: true)
        }
    }

    public var shouldShowFirstRunOnboarding: Bool {
        !settings.hasCompletedOnboarding
            && cardsById.isEmpty
            && editingTarget == nil
            && pendingExternalImportPayload == nil
            && !isNewCardTypePickerOpen
    }

    public func markOnboardingCompleted() {
        hasCompletedOnboarding = true
    }

    internal func invalidateProfileBindingCache() {
        cachedBundleIdToProfile = nil
    }
    @ObservationIgnored private var cachedBundleIdToProfile: [String: (profileId: UUID, displayName: String)]?

    // MARK: - Initialization

    public init(
        persistence: CanvasStorePersistence = CanvasStorePersistence(),
        imageStore: ImageAssetStore? = nil,
        clipboard: ClipboardPublishing? = nil,
        terminalManager: TerminalSessionManager? = nil,
        browserManager: BrowserSessionManager? = nil,
        runtimeRegistry: ActiveCardRuntimeRegistry? = nil,
        syncCoordinator: SyncCoordinator? = nil,
        enforcePlanLimits: Bool? = nil,
        startSyncObservers: Bool? = nil
    ) {
        let env = ProcessInfo.processInfo.environment
        let isXCTest = env["XCTestConfigurationFilePath"] != nil
        let simulateFree = env["SUMMON_SIMULATE_TIER"]?.lowercased() == "free"
        let isOfficialSignedBuild = StorageLocationResolver.isValidMacOSAppGroupIdentifier(
            Bundle.main.object(forInfoDictionaryKey: StorageLocationResolver.appGroupInfoPlistKey) as? String
        )
        self.persistence = persistence
        self.imageStore = imageStore ?? ImageAssetStore(baseDirectory: persistence.baseDirectory)
        self.clipboard = clipboard ?? SystemClipboardService()
        self.terminalManager = terminalManager ?? TerminalSessionManager()
        self.browserManager = browserManager ?? BrowserSessionManager()
        let resolvedRuntime = runtimeRegistry ?? ActiveCardRuntimeRegistry()
        self.runtimeRegistry = resolvedRuntime
        let agentReg = AIAgentRegistry()
        self.aiAgentRegistry = agentReg
        let sharedWorktreeMgr = GitWorktreeManager()
        self.aiTaskManager = AITaskSessionManager(registry: agentReg, worktreeManager: sharedWorktreeMgr, runtimeRegistry: resolvedRuntime)
        self.aiQuickChatManager = AIQuickChatManager(registry: agentReg, worktreeManager: sharedWorktreeMgr, runtimeRegistry: resolvedRuntime)
        self.macroEngine = MacroExecutionEngine(runtimeRegistry: resolvedRuntime)
        self.syncCoordinator = syncCoordinator ?? SyncCoordinator()
        self.enforcePlanLimits = enforcePlanLimits ?? (isXCTest ? false : (simulateFree || isOfficialSignedBuild))

        let loaded = persistence.loadWorkspace()
        let snapshot = loaded.snapshot
        let legacyFallbackTheme = ProfileThemeSettings(from: snapshot.settings)
        let sortedProfiles = snapshot.profiles
            .sorted { $0.creationOrder < $1.creationOrder }
            .map { profile -> Profile in
                guard profile.themeSettings == nil else { return profile }
                var migrated = profile
                migrated.themeSettings = legacyFallbackTheme
                return migrated
            }
        self.activeProfileId = snapshot.settings.lastSelectedProfileId
            ?? sortedProfiles.first?.id
            ?? UUID()
        self.profiles = sortedProfiles
        self.zonesById = Dictionary(uniqueKeysWithValues: snapshot.zones.map { ($0.id, $0) })
        self.cardsById = Dictionary(uniqueKeysWithValues: snapshot.cards.map { ($0.id, $0) })
        self.draftsByCardId = Dictionary(uniqueKeysWithValues: snapshot.drafts.map { ($0.cardId, $0) })
        self.settings = snapshot.settings
        self.localCardOverrides = loaded.localSettings.parsedCardOverrides()
        self.customCLIAgents = loaded.localSettings.customCLIAgents
        self.preservedWindowsShortcut = loaded.localSettings.shortcutsByOS.windows
        self.preservedPeekWindowsShortcut = loaded.localSettings.peekShortcutsByOS.windows
        self.preservedDefaultTerminalShell = loaded.localSettings.defaultTerminalShell
        self.preservedTerminalCtrlCCopiesWhenSelected = loaded.localSettings.terminalCtrlCCopiesWhenSelected
        self.syncMetadata = loaded.syncMetadata
        self.profileSyncMeta = loaded.profileSyncMeta
        self.zoneSyncMeta = loaded.zoneSyncMeta
        self.cardSyncMeta = loaded.cardSyncMeta
        self.customThemeSyncMeta = loaded.customThemeSyncMeta
        self.portableSettingsSyncMeta = loaded.portableSettingsSyncMeta
        let conflicts = persistence.fetchUnreviewedConflicts()
        self.conflictDeviceNameByCardId = conflicts
        self.unreviewedConflictCardIds = Set(conflicts.keys)

        if let loadErr = loaded.loadError {
            self.errorBanner = loadErr
        }

        self.aiAgentRegistry.syncCustomCLIAgents(self.customCLIAgents)
        self.aiTaskManager.onAutoCopyOrPasteResult = { [weak self] cardTitle, finalMarkdown, safeToAutoPaste in
            guard let self else { return }
            _ = self.clipboard.publishPlainText(finalMarkdown)
            if safeToAutoPaste && AutoPasteService.isAutoPasteActive(settingEnabled: self.settings.autoPasteEnabled) {
                if let dismissAndPaste = self.onDismissAndAutoPaste {
                    dismissAndPaste()
                } else {
                    AutoPasteService.pasteIntoPreviousApp(self.previousFrontmostAppProvider?())
                }
                self.showToast("“\(cardTitle)” pasted")
            } else {
                self.showToast(
                    safeToAutoPaste
                        ? "“\(cardTitle)” copied to clipboard"
                        : "“\(cardTitle)” copied to clipboard (active window changed)"
                )
            }
        }
        self.aiTaskManager.onShowToast = { [weak self] msg in
            self?.showToast(msg)
        }

        rebuildAllDerivedIndexes()
        rebuildActiveProfileCaches()
        if !isXCTest {
            preloadActiveProfileThumbnailsAsync()
        }

        self.syncCoordinator.attach(to: self, startBackgroundObservers: startSyncObservers ?? !isXCTest)
    }

    /// UI-safe thumbnail lookup: returns immediately from memory cache or kicks off off-main-actor ImageIO decoding
    /// and bumps `assetRefreshVersion` on `@MainActor` when ready. Zero disk I/O ever touches `@MainActor`.
    public func cachedThumbnailOrLoadAsync(for assetId: String, maxPixelSize: Int = 512) -> NSImage? {
        _ = assetRefreshVersion
        return imageStore.cachedThumbnailOrLoadAsync(for: assetId, maxPixelSize: maxPixelSize) { [weak self] in
            Task { @MainActor [weak self] in
                self?.assetRefreshVersion &+= 1
            }
        }
    }

    /// Pre-warms label image thumbnails for the active profile strictly off `@MainActor` (boot & profile switches).
    public func preloadActiveProfileThumbnailsAsync() {
        let assetIds = activeProfileCardsSorted.compactMap { card -> String? in
            guard card.labelMode == .image else { return nil }
            return card.imageAssetId
        }
        guard !assetIds.isEmpty else { return }
        let notify: @Sendable () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                self?.assetRefreshVersion &+= 1
            }
        }
        imageStore.preloadThumbnailsAsync(assetIds: assetIds, maxPixelSize: 512, onBatchLoaded: notify)
        imageStore.preloadThumbnailsAsync(assetIds: assetIds, maxPixelSize: 64, onBatchLoaded: notify)
    }

    // MARK: - Computed Helpers

    public var activeProfile: Profile {
        if let found = profiles.first(where: { $0.id == activeProfileId }) {
            return found
        }
        return profiles[0]
    }

    /// Resolves the effective per-profile theme configuration for `profileId` (falling back to global defaults
    /// only for legacy profiles that have not yet stored per-profile theme settings).
    public func themeSettings(forProfileId profileId: UUID) -> ProfileThemeSettings {
        if let profile = profiles.first(where: { $0.id == profileId }),
           let explicit = profile.themeSettings {
            return explicit
        }
        return ProfileThemeSettings(from: settings)
    }

    /// The currently active profile's theme & surface configuration.
    public var activeThemeSettings: ProfileThemeSettings {
        themeSettings(forProfileId: activeProfileId)
    }

    public func savedCustomTheme(forProfileId profileId: UUID) -> CustomTheme? {
        let targetId = themeSettings(forProfileId: profileId).themeId
        return settings.customThemes.first(where: { $0.id == targetId })
    }

    public func baseBuiltInTheme(forProfileId profileId: UUID) -> AppTheme {
        if let saved = savedCustomTheme(forProfileId: profileId) {
            return ThemeCatalog.theme(id: saved.baseThemeId)
        }
        return ThemeCatalog.theme(id: themeSettings(forProfileId: profileId).themeId)
    }

    public func resolvedAppTheme(forProfileId profileId: UUID) -> AppTheme {
        let profileTheme = themeSettings(forProfileId: profileId)
        let base = baseBuiltInTheme(forProfileId: profileId)
        if let saved = savedCustomTheme(forProfileId: profileId) {
            return base.applying(
                overrides: profileTheme.themeOverrides,
                nameOverride: saved.name,
                idOverride: saved.id,
                taglineOverride: "Custom theme based on \(base.name) · \(profileTheme.backdropBlurStyle.displayName)"
            )
        }
        if profileTheme.themeOverrides.isEmpty {
            return base
        }
        return base.applying(overrides: profileTheme.themeOverrides)
    }

    public var activeSavedCustomTheme: CustomTheme? {
        savedCustomTheme(forProfileId: activeProfileId)
    }

    public var activeBaseBuiltInTheme: AppTheme {
        baseBuiltInTheme(forProfileId: activeProfileId)
    }

    public var activeTheme: AppTheme {
        resolvedAppTheme(forProfileId: activeProfileId)
    }

    public var activeThemeDisplayName: String {
        if let saved = activeSavedCustomTheme {
            return saved.name
        }
        if activeThemeSettings.hasUnsavedThemeEdits {
            return "Custom (\(activeBaseBuiltInTheme.name))"
        }
        return activeBaseBuiltInTheme.name
    }

    public var editingCard: Card? {
        guard let editingCardId else { return nil }
        return cardsById[editingCardId]
    }

    public var editingZone: SpatialZone? {
        guard let editingZoneId else { return nil }
        return zonesById[editingZoneId]
    }

    public var isPersistenceHealthy: Bool {
        persistenceError == nil && !hasUnsavedChanges
    }

    public func card(by id: UUID) -> Card? {
        cardsById[id]
    }

    /// O(1) card count for any profile.
    public func cardCount(for profileId: UUID) -> Int {
        cardIdsByProfile[profileId]?.count ?? 0
    }

    /// O(direct parents) live derived backlinks for `cardId` (§10, §13.1).
    public func directParents(of cardId: UUID) -> [BacklinkEntry] {
        _ = backlinkVersion // Establish fine-grained Observation dependency
        guard let target = cardsById[cardId],
              let parentCounts = backlinksByTarget[cardId],
              !parentCounts.isEmpty else {
            return []
        }
        var entries: [BacklinkEntry] = []
        entries.reserveCapacity(parentCounts.count)
        for (parentId, count) in parentCounts {
            if let parent = cardsById[parentId], parent.profileId == target.profileId, count > 0 {
                entries.append(BacklinkEntry(parentCard: parent, occurrenceCount: count))
            }
        }
        return entries.sorted { Card.compareByTitleAndID($0.parentCard, $1.parentCard) }
    }

    /// High-throughput search operating on a lazily cached per-profile folded index (§8.2, §14.2).
    /// Reuses incremental `backlinksByTarget` to compute cycle ancestors in O(visited) instead of scanning all cards.
    public func searchActiveProfile(query: String, sourceCardId: UUID?) -> [CardSearchResult] {
        let index: [IndexedCardSearchEntry]
        if let cached = searchIndexByProfile[activeProfileId] {
            index = cached
        } else {
            let built = activeProfileCardsSorted.map(IndexedCardSearchEntry.init(card:))
            searchIndexByProfile[activeProfileId] = built
            index = built
        }
        let ancestors: Set<UUID>? = sourceCardId.map { computeAncestorsFromBacklinks(of: $0) }
        return SearchEngine.search(
            query: query,
            in: activeProfileId,
            indexedEntries: index,
            sourceCardId: sourceCardId,
            precomputedAncestors: ancestors
        )
    }

    private func computeAncestorsFromBacklinks(of cardId: UUID) -> Set<UUID> {
        var ancestors = Set<UUID>()
        var queue = Array((backlinksByTarget[cardId] ?? [:]).keys)
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if ancestors.insert(current).inserted, let parents = backlinksByTarget[current] {
                queue.append(contentsOf: parents.keys)
            }
        }
        return ancestors
    }

    /// Returns the draft title text to display in the editor Title field (preserving unfinished empty/whitespace drafts §7.2).
    public func editorTitleInput(for cardId: UUID) -> String {
        if let unfinished = draftsByCardId[cardId]?.unfinishedTitle {
            return unfinished
        }
        return cardsById[cardId]?.title ?? ""
    }

    // MARK: - Overlay Lifecycle

    public func beginOverlayInvocation(
        usableSize: CGSize,
        safeInsets: OverlaySafeInsets = .zero,
        preserveActiveModal: Bool = false
    ) {
        currentInvocationToken = UUID()
        // Guard every @Observable write so summoning on the same screen triggers ZERO spurious card re-evaluations.
        if usableCanvasSize != usableSize {
            usableCanvasSize = usableSize
        }
        if overlaySafeInsets != safeInsets {
            overlaySafeInsets = safeInsets
        }
        if !isOverlayVisible {
            isOverlayVisible = true
        }
        // Showing Summon never closes open editors, floating windows, or modals — only clears stale pointer/tooltip state.
        clearTransientInteractionArtifacts()
        if let persistenceError {
            let msg = "Unsaved changes: \(persistenceError)"
            if errorBanner != msg { errorBanner = msg }
        }
        // Strictly detached background pull — never delays < 150 ms overlay summon.
        syncCoordinator.triggerNonBlockingSummonPull()
    }

    /// Lightweight pre-fade dismissal step: stops any pending copy work without mutating visual SwiftUI
    /// canvas state so the dismiss completes cleanly with zero frame-0 layout stutter.
    public func prepareOverlayDismiss() {
        cancelPendingCopy()
        currentInvocationToken = UUID()
    }

    /// Post-dismissal cleanup executed once the overlay panel is ordered out.
    /// Flushes edits to disk and clears transient hover/drag/toast artifacts while preserving
    /// every open Card Editor, modal, dropdown, and floating card window for the next reopen.
    public func finalizeOverlayDismiss() {
        commitPendingSaveAsyncIfDirty()
        if isOverlayVisible { isOverlayVisible = false }
        clearTransientInteractionArtifacts()
    }

    public func endOverlayInvocation() {
        prepareOverlayDismiss()
        finalizeOverlayDismiss()
    }

    /// Clears only ephemeral gesture, tooltip, and toast artifacts (never closes open editors, popovers, or modals).
    internal func clearTransientInteractionArtifacts() {
        tooltipManager.hideAll()
        if highlightedCardId != nil { highlightedCardId = nil }
        if flashedCardId != nil { flashedCardId = nil }
        flashGlowTask?.cancel()
        flashGlowTask = nil
        if activeDescriptionCardId != nil { activeDescriptionCardId = nil }
        if isShiftSnappingActive { isShiftSnappingActive = false }
        activeShiftDragHandler = nil
        if activeSnapPoint != nil { activeSnapPoint = nil }
        if copiedToast != nil { copiedToast = nil }
        toastDismissTask?.cancel()
        toastDismissTask = nil
    }

    /// Briefly pulses the luminous halo glow around a canvas card (e.g., on Master List click)
    /// so the user immediately spots the card even if the pointer moves off the list row.
    public func flashCardGlow(cardId: UUID) {
        flashGlowTask?.cancel()
        flashedCardId = cardId
        flashPulseVersion &+= 1
        let pulse = flashPulseVersion
        flashGlowTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 560_000_000)
            guard !Task.isCancelled, let self, self.flashPulseVersion == pulse else { return }
            if self.flashedCardId == cardId {
                self.flashedCardId = nil
            }
        }
    }

    private func scheduleErrorBannerAutoDismissIfNeeded() {
        errorBannerDismissTask?.cancel()
        errorBannerDismissTask = nil
        guard let message = errorBanner, !message.isEmpty else {
            if errorBannerDurationSeconds != nil { errorBannerDurationSeconds = nil }
            return
        }
        let token = UUID()
        errorBannerToken = token
        // Never auto-dismiss disk persistence failure banners that require a Retry Save action.
        guard persistenceError == nil else {
            if errorBannerDurationSeconds != nil { errorBannerDurationSeconds = nil }
            return
        }
        let duration = max(0.05, noticeAutoDismissDurationSeconds)
        errorBannerDurationSeconds = duration
        let delayNs = UInt64(duration * 1_000_000_000)
        errorBannerDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNs)
            guard !Task.isCancelled, let self, self.errorBannerToken == token else { return }
            self.errorBanner = nil
        }
    }

    internal func clearTransientStateForOverview() {
        let closingCardId = editingCardId
        if closingCardId != nil {
            sealActiveEditingRevisionIfNeeded()
        }
        if editingTarget != nil {
            editingTarget = nil
        }
        if activeEditorAnchorFrame != nil { activeEditorAnchorFrame = nil }
        if !editorBackStack.isEmpty { editorBackStack.removeAll() }
        if currentEditorCaretLocation != 0 { currentEditorCaretLocation = 0 }
        if isNewCardTypePickerOpen { isNewCardTypePickerOpen = false }
        if isMasterListDropdownOpen { isMasterListDropdownOpen = false }
        if isAtPickerOpen { isAtPickerOpen = false }
        if isIconPickerOpen { isIconPickerOpen = false }
        if isThemePickerOpen { isThemePickerOpen = false }
        if isProfileSwitcherOpen { isProfileSwitcherOpen = false }
        if isProfileManagementOpen { isProfileManagementOpen = false }
        if isNewProfilePromptOpen { isNewProfilePromptOpen = false }
        if focusedSurface != .none { focusedSurface = .none }
        tooltipManager.hideAll()
        if deleteBlockedParents != nil { deleteBlockedParents = nil }
        if deleteBlockedCardId != nil { deleteBlockedCardId = nil }
        if deleteConfirmationCardId != nil { deleteConfirmationCardId = nil }
        if activeFillerSession != nil { activeFillerSession = nil }
        if isQuickJumpOpen { isQuickJumpOpen = false }
        if historyModalCardId != nil { historyModalCardId = nil }
        if isWorkspaceTrashOpen { isWorkspaceTrashOpen = false }
        if pendingSyncOffTarget != nil { pendingSyncOffTarget = nil }
        if activePlanLimitPrompt != nil { activePlanLimitPrompt = nil }
        if highlightedCardId != nil { highlightedCardId = nil }
        if flashedCardId != nil { flashedCardId = nil }
        flashGlowTask?.cancel()
        flashGlowTask = nil
        if activeDescriptionCardId != nil { activeDescriptionCardId = nil }
        if isShiftSnappingActive { isShiftSnappingActive = false }
        activeShiftDragHandler = nil
        if activeSnapPoint != nil { activeSnapPoint = nil }
        if pendingInlineRenameZoneId != nil { pendingInlineRenameZoneId = nil }
        if copiedToast != nil { copiedToast = nil }
        toastDismissTask?.cancel()
        toastDismissTask = nil
        if let closingCardId {
            applyDeferredRemoteUpdateIfAny(for: closingCardId)
        }
    }

    // MARK: - Surface Focus, Popovers, Terminal Modes & Focused-Only Window Close (⌘W)

    /// Tracks which card or floating window inside the overlay currently holds focus.
    /// Returns `true` when focus moved to a different surface.
    @discardableResult
    public func focusSurface(_ surface: OverlayFocusedSurface) -> Bool {
        let changed = (focusedSurface != surface)
        if changed {
            focusedSurface = surface
        }
        switch surface {
        case .expandedBrowser(let cardId):
            if browserZOrder.last != cardId {
                browserZOrder.removeAll { $0 == cardId }
                browserZOrder.append(cardId)
            }
            if floatingWindowZOrder.last != surface {
                floatingWindowZOrder.removeAll { $0 == surface }
                floatingWindowZOrder.append(surface)
            }
        case .expandedTerminal, .aiTaskWindow, .aiChatWindow, .cardEditor, .zoneEditor, .masterList:
            if floatingWindowZOrder.last != surface {
                floatingWindowZOrder.removeAll { $0 == surface }
                floatingWindowZOrder.append(surface)
            }
        default:
            break
        }
        return changed
    }

    public func clearFocusedSurface() {
        guard focusedSurface != .none else { return }
        focusedSurface = .none
    }

    public func browserZOrderIndex(for cardId: UUID) -> Int {
        browserZOrder.firstIndex(of: cardId) ?? 0
    }

    public func floatingWindowZOrderIndex(for surface: OverlayFocusedSurface) -> Int {
        floatingWindowZOrder.firstIndex(of: surface) ?? 0
    }

    /// Expanded browser cards in the active profile sorted back-to-front by most-recent focus order.
    public var activeExpandedBrowserCardsOrdered: [Card] {
        let expanded = activeProfileCardsSorted.filter {
            $0.cardType == .browser && !pinnedCardIds.contains($0.id) && browserManager.isExpanded(for: $0.id)
        }
        return expanded.sorted { lhs, rhs in
            let lIdx = browserZOrder.firstIndex(of: lhs.id) ?? -1
            let rIdx = browserZOrder.firstIndex(of: rhs.id) ?? -1
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// Pop-out floating Terminal cards in the active profile sorted back-to-front by most-recent focus order.
    public var activePopoutTerminalCardsOrdered: [Card] {
        let popouts = activeProfileCardsSorted.filter {
            $0.cardType == .terminal && !pinnedCardIds.contains($0.id) && terminalViewState(for: $0) == .popout
        }
        return popouts.sorted { lhs, rhs in
            let lIdx = floatingWindowZOrderIndex(for: .expandedTerminal(lhs.id))
            let rIdx = floatingWindowZOrderIndex(for: .expandedTerminal(rhs.id))
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// Mutually exclusive Terminal display state: `.mini` (inside card), `.popout` (floating window), or `.hidden`.
    public func terminalViewState(for card: Card) -> TerminalCardViewState {
        guard card.cardType == .terminal else { return .hidden }
        if pinnedCardIds.contains(card.id) { return .hidden }
        if let explicit = terminalViewStateByCardId[card.id] {
            return explicit
        }
        return card.showMiniTerminalOnCard ? .mini : .hidden
    }

    /// Pops a Terminal card out into a movable floating window and remembers Pop-Out as its preferred mode.
    public func popOutTerminal(cardId: UUID) {
        guard let card = cardsById[cardId], card.cardType == .terminal else { return }
        setShowMiniTerminalOnCard(cardId: cardId, show: false)
        terminalViewStateByCardId[cardId] = .popout
        _ = focusSurface(.expandedTerminal(cardId))
    }

    /// Docks a popped-out Terminal back into its card tile and remembers Mini display as its preferred mode.
    public func dockTerminalToCard(cardId: UUID) {
        guard let card = cardsById[cardId], card.cardType == .terminal else { return }
        setShowMiniTerminalOnCard(cardId: cardId, show: true)
        terminalViewStateByCardId[cardId] = .mini
        _ = focusSurface(.card(cardId))
    }

    /// Hides the Terminal display (from either Mini or Pop-Out) WITHOUT stopping its running shell/process
    /// and WITHOUT overwriting the card's remembered Mini vs. Pop-Out preference.
    public func hideTerminalView(cardId: UUID) {
        terminalViewStateByCardId[cardId] = .hidden
        if focusedSurface == .expandedTerminal(cardId) {
            focusedSurface = .card(cardId)
        }
    }

    /// Stops & terminates the Terminal's underlying process to reclaim memory and closes its display,
    /// preserving the card's remembered Mini vs. Pop-Out preference for the next click.
    public func closeAndStopTerminal(cardId: UUID) {
        terminalManager.terminateSession(for: cardId)
        terminalViewStateByCardId[cardId] = .hidden
        if focusedSurface == .expandedTerminal(cardId) {
            focusedSurface = .none
        }
    }

    public func commitHudBarOrigin(_ origin: CGPoint?) {
        hudBarOrigin = origin
        let d = UserDefaults.standard
        if let origin {
            d.set(Double(origin.x), forKey: "summon.hudBarOriginX")
            d.set(Double(origin.y), forKey: "summon.hudBarOriginY")
        } else {
            d.removeObject(forKey: "summon.hudBarOriginX")
            d.removeObject(forKey: "summon.hudBarOriginY")
        }
    }

    public func commitTerminalExpandedFrame(cardId: UUID, frame: CGRect) {
        guard let existing = cardsById[cardId], existing.cardType == .terminal else { return }
        mutateCard(cardId) { card in
            card.browserExpandedFrame = StoredRect(frame)
        }
        commitPendingSaveAsyncIfDirty()
    }

    public func commitAITaskExpandedFrame(cardId: UUID, frame: CGRect) {
        guard let existing = cardsById[cardId], existing.cardType == .aiTask else { return }
        var payload = existing.typePayload.aiTaskPayload ?? AITaskPayload()
        payload.expandedFrame = StoredRect(frame)
        updateCardTypePayload(cardId: cardId, typePayload: .aiTask(payload))
        commitPendingSaveAsyncIfDirty()
    }

    public func commitAIChatExpandedFrame(cardId: UUID, frame: CGRect) {
        guard let existing = cardsById[cardId], existing.cardType == .aiChat else { return }
        var payload = existing.typePayload.aiChatPayload ?? AIChatPayload()
        payload.expandedFrame = StoredRect(frame)
        updateCardTypePayload(cardId: cardId, typePayload: .aiChat(payload))
        commitPendingSaveAsyncIfDirty()
    }

    public func expandBrowser(card: Card, urlOverride: String? = nil) {
        browserManager.expand(card: card, urlOverride: urlOverride)
        _ = focusSurface(.expandedBrowser(card.id))
    }

    public func closeBrowser(cardId: UUID) {
        browserManager.close(cardId: cardId)
        browserZOrder.removeAll { $0 == cardId }
        if focusedSurface == .expandedBrowser(cardId) {
            focusedSurface = .none
        }
    }

    public func minimizeBrowser(cardId: UUID) {
        browserManager.minimize(cardId: cardId)
        browserZOrder.removeAll { $0 == cardId }
        if focusedSurface == .expandedBrowser(cardId) {
            focusedSurface = .card(cardId)
        }
    }

    public func toggleProfileSwitcher(from anchor: ProfileSwitcherAnchor) {
        if isProfileSwitcherOpen && profileSwitcherAnchor == anchor {
            isProfileSwitcherOpen = false
            if focusedSurface == .modal {
                focusedSurface = .none
            }
        } else {
            isThemePickerOpen = false
            isMasterListDropdownOpen = false
            profileSwitcherAnchor = anchor
            isProfileSwitcherOpen = true
            focusedSurface = .modal
        }
    }

    public func toggleMasterListDropdown() {
        if isMasterListDropdownOpen {
            isMasterListDropdownOpen = false
            if focusedSurface == .masterList || focusedSurface == .modal {
                focusedSurface = .none
            }
        } else {
            isProfileSwitcherOpen = false
            isThemePickerOpen = false
            isMasterListDropdownOpen = true
            focusedSurface = .masterList
        }
    }

    public func toggleThemePicker() {
        if isThemePickerOpen {
            isThemePickerOpen = false
            if focusedSurface == .modal {
                focusedSurface = .none
            }
        } else {
            isProfileSwitcherOpen = false
            isMasterListDropdownOpen = false
            isThemePickerOpen = true
            focusedSurface = .modal
        }
    }

    public var hasActiveModalOrPopover: Bool {
        isAtPickerOpen
            || activeFillerSession != nil
            || pendingLauncherConfirmCardId != nil
            || pendingExternalImportPayload != nil
            || isStarterBoardsGalleryOpen
            || shouldShowFirstRunOnboarding
            || isQuickJumpOpen
            || isIconPickerOpen
            || isThemePickerOpen
            || isNewCardTypePickerOpen
            || isMasterListDropdownOpen
            || pendingSyncOffTarget != nil
            || activePlanLimitPrompt != nil
            || pendingFirstSignIn != nil
            || historyModalCardId != nil
            || isWorkspaceTrashOpen
            || deleteBlockedParents != nil
            || deleteConfirmationCardId != nil
            || isNewProfilePromptOpen
            || isProfileManagementOpen
            || isProfileSwitcherOpen
    }

    /// Closes only the topmost open modal or in-overlay popover; leaves floating windows and canvas untouched.
    @discardableResult
    public func closeTopmostModal() -> Bool {
        let closed: Bool = {
            if isAtPickerOpen { isAtPickerOpen = false; return true }
            if let filler = activeFillerSession {
                if filler.isSavingPreset {
                    filler.isSavingPreset = false
                } else {
                    activeFillerSession = nil
                }
                return true
            }
            if pendingLauncherConfirmCardId != nil { pendingLauncherConfirmCardId = nil; return true }
            if pendingExternalImportPayload != nil {
                if isExchangeOperationBusy { return true }
                pendingExternalImportPayload = nil
                return true
            }
            if isStarterBoardsGalleryOpen { isStarterBoardsGalleryOpen = false; return true }
            if shouldShowFirstRunOnboarding { markOnboardingCompleted(); return true }
            // Layer-10 modals sit visually in front of Layer-9 dropdowns (Master List, Theme Picker, Profile Switcher)
            // and must always close first on Escape.
            if pendingSyncOffTarget != nil { pendingSyncOffTarget = nil; return true }
            if activePlanLimitPrompt != nil { activePlanLimitPrompt = nil; return true }
            if pendingFirstSignIn != nil {
                cancelPendingFirstSignIn()
                return true
            }
            if deleteBlockedParents != nil {
                deleteBlockedParents = nil
                deleteBlockedCardId = nil
                return true
            }
            if deleteConfirmationCardId != nil { deleteConfirmationCardId = nil; return true }
            if historyModalCardId != nil { historyModalCardId = nil; return true }
            if isWorkspaceTrashOpen { isWorkspaceTrashOpen = false; return true }
            if isNewProfilePromptOpen { isNewProfilePromptOpen = false; return true }
            if isProfileManagementOpen { isProfileManagementOpen = false; return true }
            if isNewCardTypePickerOpen { isNewCardTypePickerOpen = false; return true }
            if isQuickJumpOpen { isQuickJumpOpen = false; return true }
            if isIconPickerOpen { isIconPickerOpen = false; return true }
            // Layer-9 anchored dropdowns
            if isThemePickerOpen { isThemePickerOpen = false; return true }
            if isMasterListDropdownOpen { isMasterListDropdownOpen = false; return true }
            if isProfileSwitcherOpen { isProfileSwitcherOpen = false; return true }
            return false
        }()
        if closed && !hasActiveModalOrPopover && (focusedSurface == .modal || focusedSurface == .masterList) {
            focusedSurface = .none
        }
        return closed
    }

    /// Closes ONLY the currently focused closable window (`⌘W` / `Ctrl+W`).
    /// Never closes an unfocused Expanded Browser or dismisses the overlay when focus is on Master List or a canvas card.
    @discardableResult
    public func closeFocusedWindow() -> Bool {
        if hasActiveModalOrPopover {
            return closeTopmostModal()
        }
        switch focusedSurface {
        case .expandedBrowser(let cardId):
            guard browserManager.isExpanded(for: cardId) else {
                focusedSurface = .none
                return false
            }
            closeBrowser(cardId: cardId)
            return true
        case .expandedTerminal(let cardId):
            guard let card = cardsById[cardId], terminalViewState(for: card) == .popout else {
                focusedSurface = .none
                return false
            }
            closeAndStopTerminal(cardId: cardId)
            return true
        case .cardEditor(let cardId):
            guard editingCardId == cardId else {
                focusedSurface = .none
                return false
            }
            closeEditor()
            return true
        case .zoneEditor(let zoneId):
            guard editingZoneId == zoneId else {
                focusedSurface = .none
                return false
            }
            closeEditor()
            return true
        case .aiTaskWindow(let cardId):
            guard aiTaskManager.openResultWindowCardId == cardId else {
                focusedSurface = .none
                return false
            }
            aiTaskManager.closeResultWindow()
            focusedSurface = .none
            return true
        case .aiChatWindow(let cardId):
            guard aiQuickChatManager.expandedCardId == cardId else {
                focusedSurface = .none
                return false
            }
            aiQuickChatManager.minimize(cardId: cardId)
            focusedSurface = .card(cardId)
            return true
        case .modal:
            return closeTopmostModal()
        case .none, .zone, .masterList, .card:
            return false
        }
    }

    /// Handles Escape key strictly in innermost-first order (§4.2, UI Blueprint §4.3).
    /// Closes open floating windows (AI, Terminal, Browser) in true `floatingWindowZOrder` top-down order.
    /// Returns `true` if Escape was consumed internally (overlay stays open); `false` if overlay should hide.
    public func handleEscapeKey() -> Bool {
        tooltipManager.hideAll()
        if !macroEngine.activeRunsByCardId.isEmpty { macroEngine.stopAll(); return true }
        if closeTopmostModal() { return true }
        if editingTarget != nil { closeEditor(); return true }

        // Respect actual visual stacking order (`floatingWindowZOrder`) for topmost open floating window.
        for surface in floatingWindowZOrder.reversed() {
            switch surface {
            case .aiTaskWindow(let id) where aiTaskManager.openResultWindowCardId == id:
                aiTaskManager.closeResultWindow()
                if case .aiTaskWindow = focusedSurface { focusedSurface = .none }
                return true
            case .aiChatWindow(let id) where aiQuickChatManager.expandedCardId == id:
                aiQuickChatManager.minimize(cardId: id)
                if case .aiChatWindow = focusedSurface { focusedSurface = .card(id) }
                return true
            case .expandedTerminal(let id) where activePopoutTerminalCardsOrdered.contains(where: { $0.id == id }):
                hideTerminalView(cardId: id)
                return true
            case .expandedBrowser(let id) where activeExpandedBrowserCardsOrdered.contains(where: { $0.id == id }):
                minimizeBrowser(cardId: id)
                return true
            default:
                continue
            }
        }

        // Fallback for any open floating window not yet tracked in `floatingWindowZOrder`.
        if aiTaskManager.openResultWindowCardId != nil {
            aiTaskManager.closeResultWindow()
            if case .aiTaskWindow = focusedSurface { focusedSurface = .none }
            return true
        }
        if let openChatId = aiQuickChatManager.expandedCardId {
            aiQuickChatManager.minimize(cardId: openChatId)
            if case .aiChatWindow = focusedSurface { focusedSurface = .card(openChatId) }
            return true
        }
        if let topPopoutTerminal = activePopoutTerminalCardsOrdered.last {
            hideTerminalView(cardId: topPopoutTerminal.id)
            return true
        }
        if let topBrowser = activeExpandedBrowserCardsOrdered.last {
            minimizeBrowser(cardId: topBrowser.id)
            return true
        }
        return false
    }

    // MARK: - Profiles (§2.2, §2.3, §2.4)

    public func validateProfileName(_ rawName: String, excluding excludedProfileId: UUID? = nil) -> Result<String, ProfileValidationError> {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.blankName)
        }
        let lower = trimmed.lowercased()
        let duplicate = profiles.first { profile in
            profile.id != excludedProfileId &&
            profile.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == lower
        }
        if duplicate != nil {
            return .failure(.duplicateName(trimmed))
        }
        return .success(trimmed)
    }

    /// Orthogonal local Pro entitlement (`EXP11`): unlocked via `$29` one-time Pro purchase
    /// or active `$3.99/mo` / `$36/yr` Cloud Sync subscription. Respects `SUMMON_SIMULATE_TIER=free` for local OSS dev testing (`OQ-DIST-02`).
    public var hasLocalProEntitlement: Bool {
        if ProcessInfo.processInfo.environment["SUMMON_SIMULATE_TIER"]?.lowercased() == "free" {
            return false
        }
        return syncMetadata.entitlement.hasLocalPro
    }

    @discardableResult
    public func createProfile(named rawName: String) -> Result<Profile, ProfileValidationError> {
        if let violation = PlanCapacityPolicy.evaluate(
            hasLocalPro: syncMetadata.entitlement.hasLocalPro,
            enforcePlanLimits: enforcePlanLimits,
            activeWorkspaces: profiles.count,
            activeCards: totalCardCount,
            addWorkspaces: 1
        ) {
            activePlanLimitPrompt = violation
            if case .workspaces(let limit) = violation {
                return .failure(.planLimitReached(limit: limit))
            }
            return .failure(.planLimitReached(limit: PlanCapacityPolicy.maxFreeWorkspaces))
        }
        switch validateProfileName(rawName) {
        case .failure(let err):
            return .failure(err)
        case .success(let validName):
            let nextOrder = (profiles.map(\.creationOrder).max() ?? -1) + 1
            let defaultMasterFrame = GeometryAdapter.defaultMasterListFrame(usableSize: usableCanvasSize)
            let newProfile = Profile(
                id: UUID(),
                name: validName,
                createdAt: Date(),
                creationOrder: nextOrder,
                masterListFrame: StoredRect(defaultMasterFrame),
                masterListScrollOffset: 0,
                themeSettings: .defaultSettings()
            )
            profiles.append(newProfile)
            cardIdsByProfile[newProfile.id] = []
            zoneIdsByProfile[newProfile.id] = []
            profileSyncMeta[newProfile.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
            dirtyProfileIds.insert(newProfile.id)
            enqueueWorkspaceUpsertIfSynced(newProfile, changedFields: ["name", "creationOrder", "masterListFrame", "themeSettings"])
            markPortableDirtyOnly()
            switchProfile(to: newProfile.id)
            return .success(newProfile)
        }
    }

    @discardableResult
    public func renameProfile(id: UUID, to rawName: String) -> Result<Profile, ProfileValidationError> {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else {
            return .failure(.profileNotFound)
        }
        switch validateProfileName(rawName, excluding: id) {
        case .failure(let err):
            return .failure(err)
        case .success(let validName):
            profiles[idx].name = validName
            syncProfileNameCache()
            dirtyProfileIds.insert(id)
            recordActivity(profileId: id, eventType: .renamed, targetCardId: nil, targetTitle: validName)
            enqueueWorkspaceUpsertIfSynced(profiles[idx], changedFields: ["name"])
            markDirtyAndCommitAsync()
            return .success(profiles[idx])
        }
    }

    @discardableResult
    public func deleteProfile(id: UUID) -> Result<Void, ProfileValidationError> {
        guard profiles.count > 1 else {
            return .failure(.cannotDeleteLastProfile)
        }
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else {
            return .failure(.profileNotFound)
        }

        let removedProfile = profiles[idx]
        let wasActive = (id == activeProfileId)
        if wasActive {
            cancelPendingCopy()
            clearTransientStateForOverview()
        }

        profiles.remove(at: idx)
        let removedCardIds = cardIdsByProfile.removeValue(forKey: id) ?? []
        let removedZoneIds = zoneIdsByProfile.removeValue(forKey: id) ?? []
        searchIndexByProfile.removeValue(forKey: id)
        creationCounterByProfile.removeValue(forKey: id)

        var removedZones: [SpatialZone] = []
        removedZones.reserveCapacity(removedZoneIds.count)
        for zoneId in removedZoneIds {
            if let removedZone = zonesById.removeValue(forKey: zoneId) {
                removedZones.append(removedZone)
            }
            zoneSyncMeta.removeValue(forKey: zoneId)
            dirtyZoneIds.remove(zoneId)
            deletedZoneIds.insert(zoneId)
        }

        var removedCards: [Card] = []
        removedCards.reserveCapacity(removedCardIds.count)
        var touchedLocal = wasActive
        for cardId in removedCardIds {
            if let removedCard = cardsById.removeValue(forKey: cardId) {
                removedCards.append(removedCard)
                removeBacklinks(from: removedCard)
            }
            backlinksByTarget.removeValue(forKey: cardId)
            cardSyncMeta.removeValue(forKey: cardId)
            dirtyCardIds.remove(cardId)
            if draftsByCardId.removeValue(forKey: cardId) != nil {
                deletedDraftCardIds.insert(cardId)
                touchedLocal = true
            }
            if localCardOverrides.removeValue(forKey: cardId) != nil {
                deletedOverrideCardIds.insert(cardId)
                touchedLocal = true
            }
        }
        cleanupRemovedCards(removedCardIds)
        invalidateProfileBindingCache()
        backlinkVersion += 1

        stageProfileTrashSnapshot(profile: removedProfile, zones: removedZones, cards: removedCards)
        enqueueWorkspaceDeleteIfSynced(profileId: id)
        profileSyncMeta.removeValue(forKey: id)
        dirtyProfileIds.remove(id)
        deletedProfileIds.insert(id)

        if wasActive {
            let oldest = profiles.sorted { $0.creationOrder < $1.creationOrder }.first!
            activeProfileId = oldest.id
            settings.lastSelectedProfileId = oldest.id
            rebuildActiveProfileCaches()
        }

        if touchedLocal {
            markDirtyAndCommitAsync(portable: true, local: true)
        } else {
            markDirtyAndCommitAsync()
        }
        if removedCards.contains(where: { !CardBehaviorRegistry.referencedAssetIds(in: $0).isEmpty }) {
            pruneUnreferencedImageAssets()
        }
        return .success(())
    }

    /// Switches to another profile following the exact 5-step contract in §2.3 without blocking MainActor on disk I/O.
    /// Writes only `< 1 KB` `local.json` without re-encoding `store.json`.
    public func switchProfile(to targetProfileId: UUID) {
        guard targetProfileId != activeProfileId,
              profiles.contains(where: { $0.id == targetProfileId }) else {
            isProfileSwitcherOpen = false
            return
        }

        // 1. Cancel any copy request that has not yet published its output.
        cancelPendingCopy()

        // 2. Close editor, pickers, hover surfaces, and editor Back history so nothing leaks into destination profile.
        clearTransientStateForOverview()

        // 3. Show destination profile's saved canvas & master list (preserves per-profile search index cache!).
        activeProfileId = targetProfileId
        settings.lastSelectedProfileId = targetProfileId
        rebuildActiveProfileCaches()
        preloadActiveProfileThumbnailsAsync()

        // 4. Persist last selected profile asynchronously to local.json (plus any already-dirty portable state).
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    // MARK: - Last Created Card Color & In-Place Recent Card Types

    public struct SavedCardColorChoice: Equatable, Sendable {
        public let backgroundHex: String
        public let foregroundHex: String
        public let darkBackgroundHex: String?
        public let darkForegroundHex: String?
        public let colorPresetId: String?

        public init(
            backgroundHex: String,
            foregroundHex: String,
            darkBackgroundHex: String? = nil,
            darkForegroundHex: String? = nil,
            colorPresetId: String?
        ) {
            self.backgroundHex = backgroundHex
            self.foregroundHex = foregroundHex
            self.darkBackgroundHex = darkBackgroundHex
            self.darkForegroundHex = darkForegroundHex
            self.colorPresetId = colorPresetId
        }
    }

    public struct NewCardCreationDraft: Sendable {
        public var cardType: CardType
        public var title: String
        public var cardDescription: String
        public var backgroundColorHex: String
        public var foregroundColorHex: String
        public var darkBackgroundColorHex: String?
        public var darkForegroundColorHex: String?
        public var colorPresetId: String?
        public var segments: [ContentSegment]
        public var terminalDirectory: String
        public var terminalCommand: String
        public var showMiniTerminalOnCard: Bool
        public var browserURL: String
        public var typePayload: CardPayload

        public init(
            cardType: CardType,
            title: String,
            cardDescription: String = "",
            backgroundColorHex: String,
            foregroundColorHex: String,
            darkBackgroundColorHex: String? = nil,
            darkForegroundColorHex: String? = nil,
            colorPresetId: String? = nil,
            segments: [ContentSegment] = [],
            terminalDirectory: String = "~",
            terminalCommand: String = "",
            showMiniTerminalOnCard: Bool = false,
            browserURL: String = "https://google.com",
            typePayload: CardPayload? = nil
        ) {
            self.cardType = cardType
            self.title = title
            self.cardDescription = cardDescription
            self.backgroundColorHex = backgroundColorHex
            self.foregroundColorHex = foregroundColorHex
            self.darkBackgroundColorHex = darkBackgroundColorHex
            self.darkForegroundColorHex = darkForegroundColorHex
            self.colorPresetId = colorPresetId
            self.segments = segments
            self.terminalDirectory = terminalDirectory
            self.terminalCommand = terminalCommand
            self.showMiniTerminalOnCard = showMiniTerminalOnCard
            self.browserURL = browserURL
            self.typePayload = typePayload ?? CardPayload.defaultPayload(for: cardType)
        }
    }

    private static let lastCreatedBgHexKey = "summon.lastCreatedCard.bgHex"
    private static let lastCreatedFgHexKey = "summon.lastCreatedCard.fgHex"
    private static let lastCreatedDarkBgHexKey = "summon.lastCreatedCard.darkBgHex"
    private static let lastCreatedDarkFgHexKey = "summon.lastCreatedCard.darkFgHex"
    private static let lastCreatedPresetIdKey = "summon.lastCreatedCard.presetId"
    private static let recentCardTypeTimestampsKey = "summon.recentCardTypeTimestamps"

    /// In-memory mirror of the last color used to create a card (also persisted in `UserDefaults` for live runs).
    public private(set) var lastCreatedCardColor: SavedCardColorChoice? = {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return nil }
        let d = UserDefaults.standard
        guard let bg = d.string(forKey: CanvasStore.lastCreatedBgHexKey),
              let fg = d.string(forKey: CanvasStore.lastCreatedFgHexKey),
              !bg.isEmpty, !fg.isEmpty else {
            return nil
        }
        return SavedCardColorChoice(
            backgroundHex: bg,
            foregroundHex: fg,
            darkBackgroundHex: d.string(forKey: CanvasStore.lastCreatedDarkBgHexKey),
            darkForegroundHex: d.string(forKey: CanvasStore.lastCreatedDarkFgHexKey),
            colorPresetId: d.string(forKey: CanvasStore.lastCreatedPresetIdKey)
        )
    }()

    /// Timestamps (epoch seconds) when each card type was last created — used solely for in-place `"Recent"` pills
    /// without ever reordering the fixed card type picker grid.
    public private(set) var recentCardTypeTimestamps: [String: Double] = {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return [:] }
        return (UserDefaults.standard.dictionary(forKey: CanvasStore.recentCardTypeTimestampsKey) as? [String: Double]) ?? [:]
    }()

    /// Newly created cards always start with `"theme_default"` (dynamic theme-following surface)
    /// with `nil` explicit dark hexes so changing the profile's theme updates every uncustomized card
    /// in both Light and Dark mode.
    public func preferredNewCardColor(for cardType: CardType) -> SavedCardColorChoice {
        let preset = CardBehaviorRegistry.defaultColorPreset(for: cardType)
        let isThemeDefault = (preset.id == ColorPalette.themeDefault.id)
        return SavedCardColorChoice(
            backgroundHex: preset.backgroundHex,
            foregroundHex: preset.foregroundHex,
            darkBackgroundHex: isThemeDefault ? nil : preset.darkBackgroundHex,
            darkForegroundHex: isThemeDefault ? nil : preset.darkForegroundHex,
            colorPresetId: preset.id
        )
    }

    public func recordLastCreatedCardColor(
        backgroundHex: String,
        foregroundHex: String,
        darkBackgroundHex: String? = nil,
        darkForegroundHex: String? = nil,
        colorPresetId: String?
    ) {
        let normalizedBg = ColorPalette.normalizeHex(backgroundHex)
        let normalizedFg = ColorPalette.normalizeHex(foregroundHex)
        let normalizedDarkBg = darkBackgroundHex.map(ColorPalette.normalizeHex)
        let normalizedDarkFg = darkForegroundHex.map(ColorPalette.normalizeHex)
        let choice = SavedCardColorChoice(
            backgroundHex: normalizedBg,
            foregroundHex: normalizedFg,
            darkBackgroundHex: normalizedDarkBg,
            darkForegroundHex: normalizedDarkFg,
            colorPresetId: colorPresetId
        )
        lastCreatedCardColor = choice
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let d = UserDefaults.standard
        d.set(normalizedBg, forKey: Self.lastCreatedBgHexKey)
        d.set(normalizedFg, forKey: Self.lastCreatedFgHexKey)
        if let normalizedDarkBg {
            d.set(normalizedDarkBg, forKey: Self.lastCreatedDarkBgHexKey)
        } else {
            d.removeObject(forKey: Self.lastCreatedDarkBgHexKey)
        }
        if let normalizedDarkFg {
            d.set(normalizedDarkFg, forKey: Self.lastCreatedDarkFgHexKey)
        } else {
            d.removeObject(forKey: Self.lastCreatedDarkFgHexKey)
        }
        if let presetId = colorPresetId {
            d.set(presetId, forKey: Self.lastCreatedPresetIdKey)
        } else {
            d.removeObject(forKey: Self.lastCreatedPresetIdKey)
        }
    }

    /// Returns the set of card types created within the recent window (default 7 days, capped at `maxCount`)
    /// so the New Card modal can label them `"Recent"` in-place without changing their grid position.
    public func recentCardTypeBadgeSet(
        withinDays: Double = 7,
        maxCount: Int = 3,
        now: Date = Date()
    ) -> Set<CardType> {
        let cutoff = now.timeIntervalSince1970 - (withinDays * 86_400)
        let valid = recentCardTypeTimestamps
            .compactMap { rawKey, ts -> (CardType, Double)? in
                guard ts >= cutoff, let type = CardType(rawValue: rawKey) else { return nil }
                return (type, ts)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(maxCount)
        return Set(valid.map(\.0))
    }

    private func recordCardTypeUsedNow(_ cardType: CardType) {
        recentCardTypeTimestamps[cardType.rawValue] = Date().timeIntervalSince1970
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        UserDefaults.standard.set(recentCardTypeTimestamps, forKey: Self.recentCardTypeTimestampsKey)
    }

    // MARK: - Card Lifecycle & Editing

    @discardableResult
    public func createCard(ofType cardType: CardType = .snippet, openInEditor: Bool = true) -> Card {
        let preferredColor = preferredNewCardColor(for: cardType)
        var initialPayload = CardPayload.defaultPayload(for: cardType)
        #if !DIRECT_DISTRIBUTION
        if cardType == .aiTask {
            let def = aiAgentRegistry.preferredDefaultProviderAndModel()
            var p = initialPayload.aiTaskPayload ?? AITaskPayload()
            p.providerId = def.providerId
            p.modelId = def.modelId
            initialPayload = .aiTask(p)
        } else if cardType == .aiChat {
            let def = aiAgentRegistry.preferredDefaultProviderAndModel()
            var p = initialPayload.aiChatPayload ?? AIChatPayload()
            p.providerId = def.providerId
            p.modelId = def.modelId
            initialPayload = .aiChat(p)
        }
        #endif
        let draft = NewCardCreationDraft(
            cardType: cardType,
            title: "",
            cardDescription: "",
            backgroundColorHex: preferredColor.backgroundHex,
            foregroundColorHex: preferredColor.foregroundHex,
            darkBackgroundColorHex: preferredColor.darkBackgroundHex,
            darkForegroundColorHex: preferredColor.darkForegroundHex,
            colorPresetId: preferredColor.colorPresetId,
            segments: [],
            terminalDirectory: cardType == .terminal ? "~" : "",
            terminalCommand: "",
            showMiniTerminalOnCard: false,
            browserURL: "https://google.com",
            typePayload: initialPayload
        )
        return createConfiguredCard(draft: draft, openInEditor: openInEditor)
    }

    @discardableResult
    public func createConfiguredCard(draft: NewCardCreationDraft, openInEditor: Bool = false) -> Card {
        let cardType = draft.cardType
        let count = creationCounterByProfile[activeProfileId, default: activeProfileCardsSorted.count]
        creationCounterByProfile[activeProfileId] = count + 1

        // Record card type as recently used (for in-place "Recent" badge without reordering UI!)
        recordCardTypeUsedNow(cardType)
        var updatedRecents = settings.recentCardTypes.filter { $0 != cardType }
        updatedRecents.insert(cardType, at: 0)
        if settings.recentCardTypes != updatedRecents {
            settings.recentCardTypes = updatedRecents
            dirtyPortableSettingsFlag = true
            enqueuePreferencesUpsertIfSynced()
        }

        let masterFrame = GeometryAdapter.adaptedMasterListFrame(
            stored: activeProfile.masterListFrame.cgRect,
            usableSize: usableCanvasSize
        )
        let initialFrame = GeometryAdapter.nextNewCardFrame(
            creationIndex: count,
            usableSize: usableCanvasSize,
            masterListFrame: masterFrame
        )
        activeMaxZIndex += 1

        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Titles are optional across every card type so creation is never blocked on naming.
        let finalTitle = trimmedTitle
        let normalizedBg = ColorPalette.normalizeHex(draft.backgroundColorHex)
        let normalizedFg = ColorPalette.normalizeHex(draft.foregroundColorHex)
        let isThemeDefault = (draft.colorPresetId == ColorPalette.themeDefault.id)
        let normalizedDarkBg = isThemeDefault ? nil : draft.darkBackgroundColorHex.map(ColorPalette.normalizeHex)
        let normalizedDarkFg = isThemeDefault ? nil : draft.darkForegroundColorHex.map(ColorPalette.normalizeHex)

        let card = Card(
            id: UUID(),
            profileId: activeProfileId,
            cardType: cardType,
            title: finalTitle,
            cardDescription: draft.cardDescription.trimmingCharacters(in: .whitespacesAndNewlines),
            segments: ContentSegment.normalized(draft.segments),
            labelMode: .text,
            showTitleOnCard: true,
            symbolName: nil,
            imageAssetId: nil,
            terminalDirectory: cardType == .terminal ? TerminalPathNormalizer.normalizeForStorage(draft.terminalDirectory) : "",
            terminalCommand: cardType == .terminal ? draft.terminalCommand : "",
            showMiniTerminalOnCard: cardType == .terminal ? draft.showMiniTerminalOnCard : false,
            browserURL: cardType == .browser ? draft.browserURL : "https://google.com",
            browserExpandedFrame: nil,
            backgroundColorHex: normalizedBg,
            foregroundColorHex: normalizedFg,
            darkBackgroundColorHex: normalizedDarkBg,
            darkForegroundColorHex: normalizedDarkFg,
            colorPresetId: draft.colorPresetId,
            isDedicatedVisible: true,
            hasBeenDisplayedOnCanvas: true,
            frame: StoredRect(initialFrame),
            zIndex: activeMaxZIndex,
            presets: [],
            typePayload: draft.typePayload
        )

        cardsById[card.id] = card
        cardIdsByProfile[card.profileId, default: []].insert(card.id)
        addBacklinks(from: card)
        backlinkVersion += 1
        let profileSynced = profileSyncMeta[card.profileId]?.syncEnabled ?? true
        cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: profileSynced, serverRev: 0)
        dirtyCardIds.insert(card.id)
        recordInitialRevisionAndActivity(for: card)
        enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
        searchIndexByProfile.removeValue(forKey: card.profileId)
        rebuildActiveProfileCaches()
        markDirtyAndScheduleSave()

        if openInEditor {
            openEditor(for: card.id, pushCurrentToBackStack: false)
        } else {
            _ = focusSurface(.card(card.id))
            flashCardGlow(cardId: card.id)
        }
        return card
    }

    /// Plan-limit-aware creation entry point used by interactive UI triggers (`New Card`).
    @discardableResult
    public func tryCreateCard(ofType cardType: CardType = .snippet, openInEditor: Bool = true) -> Result<Card, PlanLimitReachedError> {
        if let violation = PlanCapacityPolicy.evaluate(
            hasLocalPro: syncMetadata.entitlement.hasLocalPro,
            enforcePlanLimits: enforcePlanLimits,
            activeWorkspaces: profiles.count,
            activeCards: totalCardCount,
            addCards: 1
        ) {
            activePlanLimitPrompt = violation
            return .failure(PlanLimitReachedError(kind: violation))
        }
        return .success(createCard(ofType: cardType, openInEditor: openInEditor))
    }

    @discardableResult
    public func tryCreateConfiguredCard(draft: NewCardCreationDraft) -> Result<Card, PlanLimitReachedError> {
        if let violation = PlanCapacityPolicy.evaluate(
            hasLocalPro: syncMetadata.entitlement.hasLocalPro,
            enforcePlanLimits: enforcePlanLimits,
            activeWorkspaces: profiles.count,
            activeCards: totalCardCount,
            addCards: 1
        ) {
            activePlanLimitPrompt = violation
            return .failure(PlanLimitReachedError(kind: violation))
        }
        return .success(createConfiguredCard(draft: draft, openInEditor: false))
    }

    public func recordActivatedCard(_ cardId: UUID) {
        recentActivatedCardIds.removeAll { $0 == cardId }
        recentActivatedCardIds.insert(cardId, at: 0)
        if recentActivatedCardIds.count > 12 {
            recentActivatedCardIds.removeLast(recentActivatedCardIds.count - 12)
        }
    }

    public func isPlaceholdersDisabled(for card: Card) -> Bool {
        card.typePayload.disablePlaceholders
    }

    public func isRememberLastUsedEnabled(for card: Card) -> Bool {
        card.typePayload.rememberLastUsedInputs
    }

    public func setRememberLastUsedInputs(cardId: UUID, enabled: Bool) {
        guard let card = cardsById[cardId] else { return }
        let updated = card.typePayload.updatingRememberLastUsedInputs(enabled, for: card.cardType)
        updateCardTypePayload(cardId: cardId, typePayload: updated)
    }

    public func setDisablePlaceholders(cardId: UUID, disabled: Bool) {
        guard let card = cardsById[cardId] else { return }
        let updated = card.typePayload.updatingDisablePlaceholders(disabled, for: card.cardType)
        updateCardTypePayload(cardId: cardId, typePayload: updated)
    }

    public func setTokenBudgetWarning(cardId: UUID, limit: Int?) {
        guard let card = cardsById[cardId] else { return }
        let updated = card.typePayload.updatingTokenBudgetWarning(limit, for: card.cardType)
        updateCardTypePayload(cardId: cardId, typePayload: updated)
    }

    /// Atomically appends one or more `FileBoardItem`s onto live card state so multi-file selects,
    /// pastes, and async drop callbacks never overwrite earlier items.
    public func appendFileBoardItems(cardId: UUID, items: [FileBoardItem]) {
        guard !items.isEmpty, let card = cardsById[cardId], card.cardType == .fileBoard else { return }
        var payload = card.typePayload.fileBoardPayload ?? FileBoardPayload()
        payload.items.append(contentsOf: items)
        updateCardTypePayload(cardId: cardId, typePayload: .fileBoard(payload))
    }

    public func recordPlaceholderSubmission(cardId: UUID, values: [String: String]) {
        var current = localCardOverrides[cardId] ?? CardLocalOverride()
        current.lastPlaceholderValues = values
        for (key, val) in values {
            let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            var recents = current.recentPlaceholderValues[key] ?? []
            recents.removeAll { $0 == trimmed }
            recents.insert(trimmed, at: 0)
            if recents.count > 5 { recents = Array(recents.prefix(5)) }
            current.recentPlaceholderValues[key] = recents
        }
        localCardOverrides[cardId] = current
        deletedOverrideCardIds.remove(cardId)
        dirtyOverrideCardIds.insert(cardId)
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func makePlaceholderContext(shellDialect: PlaceholderShellDialect = .posix) -> PlaceholderContext {
        let clip = NSPasteboard.general.string(forType: .string) ?? ""
        return PlaceholderContext(
            now: Date(),
            calendar: .current,
            clipboardText: clip,
            activeAppName: lastExternalAppName,
            shellDialect: shellDialect
        )
    }

    /// Evaluates placeholders in `template` for `card`. If interactive tags exist, opens `InlineMergeTagFillerPopover`;
    /// otherwise evaluates any live system tokens (`{{clipboard}}`, `{{date}}`, `{{active_app}}`) immediately in 0 clicks.
    public func runTemplateWithPlaceholders(
        for card: Card,
        template: String,
        primaryActionLabel: String,
        skipAutoPaste: Bool = false,
        shellDialect: PlaceholderShellDialect = .posix,
        onResolved: @escaping (_ rendered: String, _ skipAutoPaste: Bool) -> Void
    ) {
        let disabled = isPlaceholdersDisabled(for: card)
        let doc = PlaceholderEngine.parse(template, disabled: disabled)
        let ctx = makePlaceholderContext(shellDialect: shellDialect)

        if !doc.hasInteractiveFields {
            let rendered = PlaceholderEngine.render(document: doc, values: [:], context: ctx)
            onResolved(rendered, skipAutoPaste)
            return
        }

        let defaultPreset = card.presets.first(where: \.isDefaultPreset)
        let remember = isRememberLastUsedEnabled(for: card)
        let lastUsed = localCardOverrides[card.id]?.lastPlaceholderValues
        let initial = PlaceholderEngine.initialValues(
            for: doc,
            context: ctx,
            activePresetValues: defaultPreset?.values,
            lastUsedValues: lastUsed,
            useLastUsed: remember
        )

        activeFillerSession = InlineFillerSession(
            card: card,
            document: doc,
            context: ctx,
            primaryActionLabel: primaryActionLabel,
            skipAutoPasteDefault: skipAutoPaste,
            initialValues: initial,
            initialPresetId: defaultPreset?.id,
            rememberLastUsed: remember,
            onSubmit: { [weak self] rendered, submittedValues, finalSkipAutoPaste in
                guard let self else { return }
                self.activeFillerSession = nil
                self.recordPlaceholderSubmission(cardId: card.id, values: submittedValues)
                onResolved(rendered, finalSkipAutoPaste)
            },
            onCancel: { [weak self] in
                self?.activeFillerSession = nil
            }
        )
        onRequestShowOverlayInteractive?()
    }

    public func showToast(_ message: String) {
        copiedToast = CopyToastState(
            cardId: UUID(),
            cardTitle: message,
            invocationToken: currentInvocationToken,
            profileId: activeProfileId,
            customMessage: message
        )
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            self?.copiedToast = nil
        }
    }

    public func buildRuntimeOutputSnapshot() -> RuntimeOutputSnapshot {
        RuntimeOutputSnapshot(
            terminalLinesByCardId: terminalManager.snapshotTerminalLines(),
            aiTaskOutputByCardId: aiTaskManager.snapshotCompletedOutputs()
        )
    }

    public func addCustomCLIAgent(_ profile: CustomCLIAgentProfile) {
        customCLIAgents.removeAll { $0.id == profile.id }
        customCLIAgents.append(profile)
        aiAgentRegistry.syncCustomCLIAgents(customCLIAgents)
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func removeCustomCLIAgent(id: String) {
        let before = customCLIAgents.count
        customCLIAgents.removeAll { $0.id == id }
        guard customCLIAgents.count != before else { return }
        aiAgentRegistry.syncCustomCLIAgents(customCLIAgents)
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    /// Primary click action on any card (canvas, master list, or floating pinned panel), dispatched by immutable `CardType`.
    /// Passing `skipAutoPaste: true` (e.g., `⌥+Click`) copies a Snippet without sending synthetic `⌘V`.
    public func activateCard(
        cardId: UUID,
        skipAutoPaste: Bool = false,
        forceNewAITaskRun: Bool = false,
        allowInactiveProfile: Bool = false
    ) {
        guard let card = cardsById[cardId], allowInactiveProfile || card.profileId == activeProfileId else { return }
        recordActivatedCard(cardId)
        switch card.cardType {
        case .snippet:
            copyWholeCard(cardId: cardId, skipAutoPaste: skipAutoPaste, allowInactiveProfile: allowInactiveProfile)
        case .terminal:
            let effectiveDir = effectiveTerminalConfig(for: card).effectiveDirectory
            let preferMini = card.showMiniTerminalOnCard
            runTemplateWithPlaceholders(
                for: card,
                template: card.terminalCommand,
                primaryActionLabel: "Run Command ↵",
                shellDialect: .posix
            ) { [weak self] renderedCommand, _ in
                guard let self else { return }
                if !self.pinnedCardIds.contains(card.id) {
                    if preferMini {
                        self.terminalViewStateByCardId[card.id] = .mini
                        _ = self.focusSurface(.card(card.id))
                    } else {
                        self.terminalViewStateByCardId[card.id] = .popout
                        _ = self.focusSurface(.expandedTerminal(card.id))
                    }
                }
                self.terminalManager.runConfiguredCommandIfIdle(
                    for: card,
                    workingDirectoryOverride: effectiveDir,
                    commandOverride: renderedCommand
                )
            }
        case .browser:
            runTemplateWithPlaceholders(
                for: card,
                template: card.browserURL,
                primaryActionLabel: "Open ↵"
            ) { [weak self] renderedURL, _ in
                self?.expandBrowser(card: card, urlOverride: renderedURL)
            }
        case .scratchpad:
            if let md = card.typePayload.scratchpadPayload?.markdown, !md.isEmpty {
                copyWholeCard(cardId: cardId, skipAutoPaste: skipAutoPaste, allowInactiveProfile: allowInactiveProfile)
            } else {
                openEditor(for: cardId, pushCurrentToBackStack: false)
            }
        case .checklist:
            if card.typePayload.checklistPayload?.items.contains(where: \.isChecked) == true {
                copyWholeCard(cardId: cardId, skipAutoPaste: skipAutoPaste, allowInactiveProfile: allowInactiveProfile)
            } else {
                openEditor(for: cardId, pushCurrentToBackStack: false)
            }
        case .aiTask:
            let runState = aiTaskManager.state(for: cardId)
            if !forceNewAITaskRun && (runState.status == .running || runState.status == .needsInput || runState.status == .completed || runState.status == .failed) {
                aiTaskManager.openResultWindow(for: cardId)
                _ = focusSurface(.aiTaskWindow(cardId))
                onRequestShowOverlayInteractive?()
                return
            }
            let runtimeSnapshot = buildRuntimeOutputSnapshot()
            let shouldEscapeUntrusted = !isPlaceholdersDisabled(for: card)
            let resolvedPromptRes = ReferenceResolver.resolveCard(
                cardId: cardId,
                ownerProfileId: card.profileId,
                snapshot: cardsById,
                runtimeOutputs: runtimeSnapshot,
                escapeUntrustedPlaceholders: shouldEscapeUntrusted
            )
            let templatePrompt: String
            switch resolvedPromptRes {
            case .success(let text):
                templatePrompt = text
            case .failure(let err):
                errorBanner = err.localizedDescription
                return
            }
            let dirOverride = localCardOverrides[cardId]?.terminalDirectoryOverride
            if templatePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                aiTaskManager.openChatSession(for: card, workingDirectoryOverride: dirOverride)
                _ = focusSurface(.aiTaskWindow(cardId))
                onRequestShowOverlayInteractive?()
                return
            }
            let deliveryMode = card.typePayload.aiTaskPayload?.deliveryMode ?? .openWindowLive
            runTemplateWithPlaceholders(
                for: card,
                template: templatePrompt,
                primaryActionLabel: "Run Task ↵",
                skipAutoPaste: skipAutoPaste
            ) { [weak self] renderedPrompt, finalSkip in
                guard let self else { return }
                let frontmost = NSWorkspace.shared.frontmostApplication
                let externalApp: NSRunningApplication?
                if let frontmost, frontmost.bundleIdentifier != Bundle.main.bundleIdentifier {
                    externalApp = frontmost
                } else {
                    externalApp = self.previousFrontmostAppProvider?()
                }
                let originatingPid: pid_t? = finalSkip
                    ? nil
                    : (externalApp?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : externalApp?.processIdentifier)
                self.aiTaskManager.startRun(
                    card: card,
                    resolvedPrompt: renderedPrompt,
                    workingDirectoryOverride: dirOverride,
                    originatingExternalPid: originatingPid
                )
                if deliveryMode == .autoCopyPaste {
                    self.onDismissOverlayForLaunch?()
                } else if self.aiTaskManager.openResultWindowCardId == card.id {
                    _ = self.focusSurface(.aiTaskWindow(card.id))
                }
            }
        case .aiChat:
            let dirOverride = localCardOverrides[cardId]?.terminalDirectoryOverride
            let initialPrompt = card.typePayload.aiChatPayload?.initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !initialPrompt.isEmpty && aiTaskManager.shouldAutoSendInitialPrompt(for: cardId) {
                runTemplateWithPlaceholders(
                    for: card,
                    template: initialPrompt,
                    primaryActionLabel: "Start Chat ↵",
                    skipAutoPaste: true
                ) { [weak self] rendered, _ in
                    guard let self else { return }
                    self.aiTaskManager.openChatSession(
                        for: card,
                        workingDirectoryOverride: dirOverride,
                        renderedInitialPrompt: rendered
                    )
                    _ = self.focusSurface(.aiTaskWindow(cardId))
                    self.onRequestShowOverlayInteractive?()
                }
            } else {
                aiTaskManager.openChatSession(for: card, workingDirectoryOverride: dirOverride)
                _ = focusSurface(.aiTaskWindow(cardId))
                onRequestShowOverlayInteractive?()
            }
        case .launcher:
            let lp = card.typePayload.launcherPayload ?? LauncherPayload()
            if lp.confirmBeforeLaunch {
                pendingLauncherConfirmCardId = cardId
                onRequestShowOverlayInteractive?()
            } else {
                executeLauncherCard(cardId: cardId)
            }
        case .macro:
            executeMacroCard(cardId: cardId)
        case .fileBoard:
            openEditor(for: cardId, pushCurrentToBackStack: false)
        }
    }

    public func executeLauncherCard(cardId: UUID) {
        pendingLauncherConfirmCardId = nil
        guard let card = cardsById[cardId], card.cardType == .launcher else { return }
        let lp = card.typePayload.launcherPayload ?? LauncherPayload()
        let runtimeSnap = buildRuntimeOutputSnapshot()
        let shouldEscapeUntrusted = !isPlaceholdersDisabled(for: card)
        let rawInput: String
        if !lp.shortcutInputSegments.isEmpty,
           case .success(let txt) = ReferenceResolver.resolveSelection(
               segments: lp.shortcutInputSegments,
               sourceCardId: card.id,
               sourceCardTitle: card.title,
               ownerProfileId: card.profileId,
               snapshot: cardsById,
               runtimeOutputs: runtimeSnap,
               escapeUntrustedPlaceholders: shouldEscapeUntrusted
           ) {
            rawInput = txt
        } else {
            rawInput = ""
        }
        let combined = rawInput.isEmpty ? lp.target : "\(lp.target)\n\(rawInput)"
        let doc = PlaceholderEngine.parse(combined, disabled: isPlaceholdersDisabled(for: card))
        let ctx = makePlaceholderContext(shellDialect: .posix)

        func runWithValues(_ values: [String: String]) {
            let renderedTarget = PlaceholderEngine.render(document: PlaceholderEngine.parse(lp.target, disabled: isPlaceholdersDisabled(for: card)), values: values, context: ctx)
            let renderedInput = rawInput.isEmpty ? "" : PlaceholderEngine.render(document: PlaceholderEngine.parse(rawInput, disabled: isPlaceholdersDisabled(for: card)), values: values, context: ctx)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let res = await LauncherExecutor.execute(
                    card: card,
                    payload: lp,
                    renderedTarget: renderedTarget,
                    renderedShortcutInput: renderedInput,
                    store: self,
                    onUnpinAll: self.onUnpinAllCards
                )
                switch res {
                case .success(let msg):
                    self.showToast("✓ \(msg)")
                    if lp.dismissOverlayOnLaunch {
                        self.onDismissOverlayForLaunch?()
                    }
                case .failure(let err):
                    self.errorBanner = err.localizedDescription
                }
            }
        }

        if !doc.hasInteractiveFields {
            runWithValues([:])
            return
        }
        let defaultPreset = card.presets.first(where: \.isDefaultPreset)
        let remember = isRememberLastUsedEnabled(for: card)
        let initial = PlaceholderEngine.initialValues(
            for: doc,
            context: ctx,
            activePresetValues: defaultPreset?.values,
            lastUsedValues: localCardOverrides[card.id]?.lastPlaceholderValues,
            useLastUsed: remember
        )
        activeFillerSession = InlineFillerSession(
            card: card,
            document: doc,
            context: ctx,
            primaryActionLabel: "Launch ↵",
            skipAutoPasteDefault: true,
            initialValues: initial,
            initialPresetId: defaultPreset?.id,
            rememberLastUsed: remember,
            onSubmit: { [weak self] _, submittedValues, _ in
                guard let self else { return }
                self.activeFillerSession = nil
                self.recordPlaceholderSubmission(cardId: card.id, values: submittedValues)
                runWithValues(submittedValues)
            },
            onCancel: { [weak self] in
                self?.activeFillerSession = nil
            }
        )
        onRequestShowOverlayInteractive?()
    }

    public func executeMacroCard(cardId: UUID) {
        guard let card = cardsById[cardId], card.cardType == .macro else { return }
        if macroEngine.activeRunsByCardId[cardId] != nil {
            macroEngine.stop(macroCardId: cardId)
            showToast("Stopped Macro “\(card.displayTitle)”")
            return
        }
        switch MacroExecutionEngine.flattenSteps(rootCardId: cardId, snapshot: cardsById) {
        case .failure(let err):
            errorBanner = err.localizedDescription
        case .success(let steps):
            let runtimeSnap = buildRuntimeOutputSnapshot()
            let combinedTemplate = MacroExecutionEngine.combinedPlaceholderTemplate(
                steps: steps,
                snapshot: cardsById,
                ownerProfileId: card.profileId,
                runtimeOutputs: runtimeSnap
            )
            let doc = PlaceholderEngine.parse(combinedTemplate, disabled: isPlaceholdersDisabled(for: card))
            let ctx = makePlaceholderContext(shellDialect: .posix)
            if !doc.hasInteractiveFields {
                macroEngine.execute(macroCard: card, flattenedSteps: steps, placeholderValues: [:], placeholderContext: ctx, store: self)
                return
            }
            let defaultPreset = card.presets.first(where: \.isDefaultPreset)
            let remember = isRememberLastUsedEnabled(for: card)
            let initial = PlaceholderEngine.initialValues(
                for: doc,
                context: ctx,
                activePresetValues: defaultPreset?.values,
                lastUsedValues: localCardOverrides[card.id]?.lastPlaceholderValues,
                useLastUsed: remember
            )
            activeFillerSession = InlineFillerSession(
                card: card,
                document: doc,
                context: ctx,
                primaryActionLabel: "Run Macro ↵",
                skipAutoPasteDefault: true,
                initialValues: initial,
                initialPresetId: defaultPreset?.id,
                rememberLastUsed: remember,
                onSubmit: { [weak self] _, submittedValues, _ in
                    guard let self else { return }
                    self.activeFillerSession = nil
                    self.recordPlaceholderSubmission(cardId: card.id, values: submittedValues)
                    self.macroEngine.execute(
                        macroCard: card,
                        flattenedSteps: steps,
                        placeholderValues: submittedValues,
                        placeholderContext: ctx,
                        store: self
                    )
                },
                onCancel: { [weak self] in
                    self?.activeFillerSession = nil
                }
            )
            onRequestShowOverlayInteractive?()
        }
    }

    public func setLocalBookmark(cardId: UUID, itemKey: String, bookmarkBase64: String) {
        var override = localCardOverrides[cardId] ?? CardLocalOverride()
        override.bookmarksByKey[itemKey] = bookmarkBase64
        localCardOverrides[cardId] = override
        deletedOverrideCardIds.remove(cardId)
        dirtyOverrideCardIds.insert(cardId)
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    /// Semantic mutation owner for per-device Tear-Off Pinned Card state (`local_card_overrides`).
    public func setPinnedCardLocalState(cardId: UUID, state: PinnedCardLocalState?) {
        var override = localCardOverrides[cardId] ?? CardLocalOverride()
        override.pinnedState = state
        if override.isEmpty {
            localCardOverrides.removeValue(forKey: cardId)
            dirtyOverrideCardIds.remove(cardId)
            deletedOverrideCardIds.insert(cardId)
        } else {
            localCardOverrides[cardId] = override
            deletedOverrideCardIds.remove(cardId)
            dirtyOverrideCardIds.insert(cardId)
        }
        markDirtyAndScheduleSave(portable: false, local: true)
    }

    @discardableResult
    public func createSpatialZone(
        title: String = "New Zone",
        tint: SpatialZoneTint = .neutral,
        focusInlineRename: Bool = false
    ) -> SpatialZone {
        let nextZ = (activeZonesOrdered.map(\.zIndex).max() ?? 0) + 1
        let originX = max(40.0, min(usableCanvasSize.width - 460, 120 + Double(activeZonesOrdered.count * 36)))
        let originY = max(60.0, min(usableCanvasSize.height - 360, 100 + Double(activeZonesOrdered.count * 28)))
        let expanded = StoredRect(x: originX, y: originY, width: 420, height: 320)
        let collapsed = StoredRect(x: originX, y: originY, width: 112, height: 112)
        let zone = SpatialZone(
            profileId: activeProfileId,
            title: title,
            tint: tint,
            appearance: .workspaceDefault,
            expandedFrame: expanded,
            collapsedFrame: collapsed,
            isMinimized: false,
            minimizedCardIds: [],
            zIndex: nextZ
        )
        upsertZone(zone)
        _ = focusSurface(.zone(zone.id))
        if focusInlineRename {
            pendingInlineRenameZoneId = zone.id
        }
        return zone
    }

    public func toggleZoneMinimized(zoneId: UUID) {
        guard var zone = zonesById[zoneId] else { return }
        if !zone.isMinimized {
            zone.minimizedCardIds = SpatialZoneContainment.memberCardIds(
                for: zone,
                allZones: activeZonesOrdered,
                cards: activeProfileCardsSorted
            )
            // Preserve the user's saved `collapsedFrame` independently of `expandedFrame`, only clamping inside usable bounds.
            let maxTileX = max(8.0, usableCanvasSize.width - zone.collapsedFrame.width - 8.0)
            let maxTileY = max(8.0, usableCanvasSize.height - zone.collapsedFrame.height - 8.0)
            zone.collapsedFrame.x = max(8.0, min(maxTileX, zone.collapsedFrame.x))
            zone.collapsedFrame.y = max(8.0, min(maxTileY, zone.collapsedFrame.y))
            zone.isMinimized = true
        } else {
            zone.isMinimized = false
            zone.minimizedCardIds = []
        }
        upsertZone(zone)
    }

    public func commitZoneFrame(zoneId: UUID, frame: CGRect, isMinimized: Bool) {
        guard var zone = zonesById[zoneId] else { return }
        if isMinimized {
            zone.collapsedFrame = StoredRect(frame)
        } else {
            zone.expandedFrame = StoredRect(frame)
        }
        upsertZone(zone)
    }

    /// Commits a 120 Hz Spatial Zone drag in a single batched write (`EXP-W3-ZONE-DRAG`: 0 SQLite writes during drag!).
    /// Clamps the expanded group delta once against the bounding union of `expandedFrame` and all member cards
    /// so cards never drift relative to the zone or each other at screen edges, while moving minimized tiles
    /// smoothly carries both `collapsedFrame` and the hidden group in lockstep.
    public func commitZoneDrag(zoneId: UUID, delta: CGSize, memberCardIds: [UUID]) {
        guard abs(delta.width) > 0.5 || abs(delta.height) > 0.5,
              var zone = zonesById[zoneId] else {
            activeZoneDrag = nil
            return
        }

        let idsToMove: [UUID]
        if zone.isMinimized {
            let f = zone.collapsedFrame
            let minX = 8.0 - f.x
            let maxX = max(minX, usableCanvasSize.width - f.width - 8.0 - f.x)
            let minY = 8.0 - f.y
            let maxY = max(minY, usableCanvasSize.height - f.height - 8.0 - f.y)
            zone.collapsedFrame.x += max(minX, min(maxX, delta.width))
            zone.collapsedFrame.y += max(minY, min(maxY, delta.height))
            idsToMove = zone.minimizedCardIds
        } else {
            idsToMove = memberCardIds
        }

        // Compute the bounding union of `expandedFrame` and every member card so one uniform delta keeps all relative offsets exact.
        var unionMinX = zone.expandedFrame.x
        var unionMinY = zone.expandedFrame.y
        var unionMaxX = zone.expandedFrame.x + zone.expandedFrame.width
        var unionMaxY = zone.expandedFrame.y + zone.expandedFrame.height
        for cid in idsToMove {
            if let c = cardsById[cid] {
                unionMinX = min(unionMinX, c.frame.x)
                unionMinY = min(unionMinY, c.frame.y)
                unionMaxX = max(unionMaxX, c.frame.x + c.frame.width)
                unionMaxY = max(unionMaxY, c.frame.y + c.frame.height)
            }
        }

        let minDx = 8.0 - unionMinX
        let maxDx = max(minDx, usableCanvasSize.width - 8.0 - unionMaxX)
        let minDy = 8.0 - unionMinY
        let maxDy = max(minDy, usableCanvasSize.height - 8.0 - unionMaxY)
        let clampedDx = max(minDx, min(maxDx, delta.width))
        let clampedDy = max(minDy, min(maxDy, delta.height))

        zone.expandedFrame.x += clampedDx
        zone.expandedFrame.y += clampedDy

        for cid in idsToMove {
            if var c = cardsById[cid] {
                c.frame.x += clampedDx
                c.frame.y += clampedDy
                c.updatedAt = Date()
                cardsById[cid] = c
                dirtyCardIds.insert(cid)
                deletedCardIds.remove(cid)
                recordCardFieldTimestampsAndSync(c, changedFields: [.frame])
            }
        }
        activeZoneDrag = nil
        upsertZone(zone, changedFields: ["frame"])
    }

    public func runtimeBadgeState(for card: Card) -> CardRuntimeBadgeState {
        runtimeRegistry.badgeState(for: card, terminalManager: terminalManager, browserManager: browserManager)
    }

    public func isCardRunning(_ card: Card) -> Bool {
        runtimeBadgeState(for: card).isActiveOrAttention
    }

    /// Resolves a Terminal card's effective directory and shell on this Mac.
    /// Uses a 5-second TTL `directoryExistsCache` when `directoryExists` is `nil` so SwiftUI `View.body`
    /// evaluations during hover/drag/typing never repeat synchronous `stat()` syscalls on `@MainActor`.
    public func effectiveTerminalConfig(
        for card: Card,
        homeDirectory: String = NSHomeDirectory(),
        directoryExists: ((String) -> Bool)? = nil
    ) -> EffectiveTerminalResolution {
        if let directoryExists {
            return TerminalPathNormalizer.resolveEffectiveConfig(
                for: card,
                localOverride: localCardOverrides[card.id],
                homeDirectory: homeDirectory,
                directoryExists: directoryExists
            )
        }
        return TerminalPathNormalizer.resolveEffectiveConfig(
            for: card,
            localOverride: localCardOverrides[card.id],
            homeDirectory: homeDirectory,
            directoryExists: { path in
                cachedDirectoryExists(path)
            }
        )
    }

    private func cachedDirectoryExists(_ path: String) -> Bool {
        let now = ContinuousClock.now
        if let cached = directoryExistsCache[path],
           cached.checkedAt.duration(to: now) < .seconds(5) {
            return cached.exists
        }
        let exists = TerminalPathNormalizer.defaultDirectoryExists(path)
        if directoryExistsCache.count > 128 {
            directoryExistsCache.removeAll(keepingCapacity: true)
        }
        directoryExistsCache[path] = (exists, now)
        return exists
    }

    public func updateTerminalDirectory(cardId: UUID, directory: String) {
        let normalized = TerminalPathNormalizer.normalizeForStorage(directory)
        guard let existing = cardsById[cardId], existing.cardType == .terminal, existing.terminalDirectory != normalized else { return }
        directoryExistsCache.removeAll(keepingCapacity: true)
        mutateCard(cardId) { card in
            card.terminalDirectory = normalized
        }
    }

    /// Sets or clears a device-local working directory override for `cardId` in `local.json`
    /// without altering the portable `Card.terminalDirectory`.
    public func setLocalTerminalDirectoryOverride(cardId: UUID, directory: String?) {
        guard let existing = cardsById[cardId], existing.cardType == .terminal else { return }
        let trimmed = directory?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var current = localCardOverrides[cardId] ?? CardLocalOverride()
        let nextValue: String? = trimmed.isEmpty ? nil : trimmed
        guard current.terminalDirectoryOverride != nextValue else { return }
        directoryExistsCache.removeAll(keepingCapacity: true)
        current.terminalDirectoryOverride = nextValue
        if current.isEmpty {
            localCardOverrides.removeValue(forKey: cardId)
            dirtyOverrideCardIds.remove(cardId)
            deletedOverrideCardIds.insert(cardId)
        } else {
            localCardOverrides[cardId] = current
            deletedOverrideCardIds.remove(cardId)
            dirtyOverrideCardIds.insert(cardId)
        }
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func updateTerminalCommand(cardId: UUID, command: String) {
        guard let existing = cardsById[cardId], existing.cardType == .terminal, existing.terminalCommand != command else { return }
        mutateCard(cardId) { card in
            card.terminalCommand = command
        }
    }

    public func setShowMiniTerminalOnCard(cardId: UUID, show: Bool) {
        guard let existing = cardsById[cardId], existing.cardType == .terminal else { return }
        if existing.showMiniTerminalOnCard != show {
            mutateCard(cardId) { card in
                card.showMiniTerminalOnCard = show
            }
        }
    }

    public func updateBrowserURL(cardId: UUID, url: String) {
        guard let existing = cardsById[cardId], existing.cardType == .browser, existing.browserURL != url else { return }
        mutateCard(cardId) { card in
            card.browserURL = url
        }
    }

    public func commitBrowserExpandedFrame(cardId: UUID, frame: CGRect) {
        guard let existing = cardsById[cardId], existing.cardType == .browser else { return }
        mutateCard(cardId) { card in
            card.browserExpandedFrame = StoredRect(frame)
        }
        commitPendingSaveAsyncIfDirty()
    }

    private func markPortableSettingsDirty(syncAppearance: Bool = true, immediate: Bool = true) {
        dirtyPortableSettingsFlag = true
        if syncAppearance && syncMetadata.syncActiveAppearance {
            enqueuePreferencesUpsertIfSynced()
        }
        if immediate {
            markDirtyAndCommitAsync()
        } else {
            markDirtyAndScheduleSave()
        }
    }

    /// Single owner for mutating the active profile's theme settings so theme & surface changes
    /// remain strictly isolated to that profile and commit only that single profile row to SQLite.
    private func mutateActiveProfileTheme(
        immediate: Bool = true,
        _ mutate: (inout ProfileThemeSettings) -> Void
    ) {
        guard let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }
        var current = profiles[idx].themeSettings ?? ProfileThemeSettings(from: settings)
        let before = current
        mutate(&current)
        guard current != before || profiles[idx].themeSettings == nil else { return }
        profiles[idx].themeSettings = current
        dirtyProfileIds.insert(profiles[idx].id)
        enqueueWorkspaceUpsertIfSynced(profiles[idx], changedFields: ["themeSettings"])
        if immediate {
            markDirtyAndCommitAsync(portable: true, local: false)
        } else {
            markDirtyAndScheduleSave(portable: true, local: false)
        }
    }

    public func updateBackdropTintLight(_ value: Double) {
        let clamped = max(0.0, min(0.60, (value * 1000).rounded() / 1000))
        guard abs(activeThemeSettings.backdropTintLight - clamped) > 0.0005 else { return }
        mutateActiveProfileTheme(immediate: false) { theme in
            theme.backdropTintLight = clamped
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateBackdropTintDark(_ value: Double) {
        let clamped = max(0.0, min(0.60, (value * 1000).rounded() / 1000))
        guard abs(activeThemeSettings.backdropTintDark - clamped) > 0.0005 else { return }
        mutateActiveProfileTheme(immediate: false) { theme in
            theme.backdropTintDark = clamped
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateBackdropBlurStyle(_ style: BackdropBlurStyle) {
        guard activeThemeSettings.backdropBlurStyle != style else { return }
        mutateActiveProfileTheme { theme in
            theme.backdropBlurStyle = style
            if style != .none && theme.backdropBlurIntensity < 0.02 {
                theme.backdropBlurIntensity = AppSettings.defaultBackdropBlurIntensity
            }
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateBackdropBlurIntensity(_ value: Double) {
        let clamped = max(0.0, min(1.0, (value * 1000).rounded() / 1000))
        guard abs(activeThemeSettings.backdropBlurIntensity - clamped) > 0.0005 else { return }
        mutateActiveProfileTheme(immediate: false) { theme in
            theme.backdropBlurIntensity = clamped
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateRunningGlowColor(hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        guard activeThemeSettings.runningGlowColorHex != normalized else { return }
        mutateActiveProfileTheme { theme in
            theme.runningGlowColorHex = normalized
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateThemeOverrides(_ mutate: (inout ThemeOverrides) -> Void) {
        var copy = activeThemeSettings.themeOverrides
        mutate(&copy)
        guard copy != activeThemeSettings.themeOverrides else { return }
        mutateActiveProfileTheme { theme in
            theme.themeOverrides = copy
            theme.hasUnsavedThemeEdits = true
        }
    }

    /// Saves the active profile's current edited theme configuration either back into its active
    /// "My Themes" entry (when `saveAsNewName == nil` and a custom theme is active) or as a brand-new
    /// saved theme in the shared "My Themes" library, binding only the active profile to the new entry.
    @discardableResult
    public func saveCurrentTheme(asNewName saveAsNewName: String? = nil) -> CustomTheme {
        let now = Date()
        let current = activeThemeSettings
        if let newName = saveAsNewName?.trimmingCharacters(in: .whitespacesAndNewlines), !newName.isEmpty {
            let created = CustomTheme(
                name: newName,
                baseThemeId: activeBaseBuiltInTheme.id,
                surfaceEffect: current.surfaceEffect,
                backdropBlurStyle: current.backdropBlurStyle,
                backdropBlurIntensity: current.backdropBlurIntensity,
                backdropTintLight: current.backdropTintLight,
                backdropTintDark: current.backdropTintDark,
                runningGlowColorHex: current.runningGlowColorHex,
                overrides: current.themeOverrides,
                createdAt: now,
                updatedAt: now
            )
            settings.customThemes.insert(created, at: 0)
            dirtyCustomThemeIds.insert(created.id)
            enqueueCustomThemeUpsertIfSignedIn(created)
            if let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) {
                profiles[idx].themeSettings = ProfileThemeSettings(from: created)
                dirtyProfileIds.insert(profiles[idx].id)
                enqueueWorkspaceUpsertIfSynced(profiles[idx], changedFields: ["themeSettings"])
            }
            markDirtyAndCommitAsync(portable: true, local: false)
            return created
        }

        if let idx = settings.customThemes.firstIndex(where: { $0.id == current.themeId }) {
            var existing = settings.customThemes[idx]
            existing.surfaceEffect = current.surfaceEffect
            existing.backdropBlurStyle = current.backdropBlurStyle
            existing.backdropBlurIntensity = current.backdropBlurIntensity
            existing.backdropTintLight = current.backdropTintLight
            existing.backdropTintDark = current.backdropTintDark
            existing.runningGlowColorHex = current.runningGlowColorHex
            existing.overrides = current.themeOverrides
            existing.updatedAt = now
            settings.customThemes[idx] = existing
            dirtyCustomThemeIds.insert(existing.id)
            enqueueCustomThemeUpsertIfSignedIn(existing)

            let refreshed = ProfileThemeSettings(from: existing)
            for pIdx in profiles.indices {
                let pTheme = profiles[pIdx].themeSettings ?? ProfileThemeSettings(from: settings)
                if profiles[pIdx].id == activeProfileId
                    || (pTheme.themeId == existing.id && !pTheme.hasUnsavedThemeEdits) {
                    profiles[pIdx].themeSettings = refreshed
                    dirtyProfileIds.insert(profiles[pIdx].id)
                    enqueueWorkspaceUpsertIfSynced(profiles[pIdx], changedFields: ["themeSettings"])
                }
            }
            markDirtyAndCommitAsync(portable: true, local: false)
            return existing
        }

        // Fallback if called without a name on a built-in theme
        let fallbackName = "My \(activeBaseBuiltInTheme.name)"
        return saveCurrentTheme(asNewName: fallbackName)
    }

    public func renameCustomTheme(id: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = settings.customThemes.firstIndex(where: { $0.id == id }) else { return }
        settings.customThemes[idx].name = trimmed
        settings.customThemes[idx].updatedAt = Date()
        dirtyCustomThemeIds.insert(id)
        enqueueCustomThemeUpsertIfSignedIn(settings.customThemes[idx])
        markDirtyAndCommitAsync()
    }

    public func deleteCustomTheme(id: String) {
        guard let idx = settings.customThemes.firstIndex(where: { $0.id == id }) else { return }
        let removed = settings.customThemes.remove(at: idx)
        dirtyCustomThemeIds.remove(id)
        deletedCustomThemeIds.insert(id)
        enqueueCustomThemeDeleteIfSignedIn(themeId: id)

        for pIdx in profiles.indices {
            let pTheme = profiles[pIdx].themeSettings ?? ProfileThemeSettings(from: settings)
            if pTheme.themeId == removed.id {
                profiles[pIdx].themeSettings = ProfileThemeSettings.forBuiltInTheme(
                    id: removed.baseThemeId,
                    backdropBlurStyle: pTheme.backdropBlurStyle,
                    backdropBlurIntensity: pTheme.backdropBlurIntensity,
                    backdropTintLight: pTheme.backdropTintLight,
                    backdropTintDark: pTheme.backdropTintDark
                )
                dirtyProfileIds.insert(profiles[pIdx].id)
                enqueueWorkspaceUpsertIfSynced(profiles[pIdx], changedFields: ["themeSettings"])
            }
        }
        if settings.themeId == removed.id {
            settings.themeId = ThemeCatalog.theme(id: removed.baseThemeId).id
            dirtyPortableSettingsFlag = true
        }
        cascadeDeletedCustomThemeFallback(removed: removed)
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    public func revertUnsavedThemeEdits() {
        if let saved = activeSavedCustomTheme {
            applySavedCustomTheme(saved)
        } else {
            let baseTheme = activeBaseBuiltInTheme
            mutateActiveProfileTheme { theme in
                theme = ProfileThemeSettings.forBuiltInTheme(id: baseTheme.id)
            }
        }
    }

    private func applySavedCustomTheme(_ custom: CustomTheme) {
        mutateActiveProfileTheme { theme in
            theme = ProfileThemeSettings(from: custom)
        }
    }

    /// Inserts a pre-constructed card (used for tests / benchmarks).
    public func insertCard(_ card: Card) {
        cardsById[card.id] = card
        cardIdsByProfile[card.profileId, default: []].insert(card.id)
        cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: profileSyncMeta[card.profileId]?.syncEnabled ?? true, serverRev: 0)
        dirtyCardIds.insert(card.id)
        addBacklinks(from: card)
        backlinkVersion += 1
        searchIndexByProfile.removeValue(forKey: card.profileId)
        if card.profileId == activeProfileId {
            rebuildActiveProfileCaches()
        }
        markDirtyAndScheduleSave()
    }

    /// Bulk-inserts cards efficiently without repeated sorting/saving (used for 3,000+ card benchmarks).
    public func insertCardsBulk(_ newCards: [Card]) {
        var affectedProfiles = Set<UUID>()
        for card in newCards {
            cardsById[card.id] = card
            cardIdsByProfile[card.profileId, default: []].insert(card.id)
            cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: profileSyncMeta[card.profileId]?.syncEnabled ?? true, serverRev: 0)
            dirtyCardIds.insert(card.id)
            addBacklinks(from: card)
            affectedProfiles.insert(card.profileId)
        }
        backlinkVersion += 1
        for pid in affectedProfiles {
            searchIndexByProfile.removeValue(forKey: pid)
        }
        if affectedProfiles.contains(activeProfileId) {
            rebuildActiveProfileCaches()
        }
        markDirtyAndScheduleSave()
    }

    public func openEditor(
        for cardId: UUID,
        pushCurrentToBackStack: Bool = false,
        allowProfileSwitch: Bool = false
    ) {
        guard let target = cardsById[cardId] else { return }
        if target.profileId != activeProfileId {
            guard allowProfileSwitch else { return }
            switchProfile(to: target.profileId)
        }
        let previousEditingId = editingCardId
        sealActiveEditingRevisionIfNeeded()
        commitPendingSaveAsyncIfDirty()
        isNewCardTypePickerOpen = false
        isMasterListDropdownOpen = false
        isAtPickerOpen = false
        isIconPickerOpen = false
        deleteBlockedParents = nil
        deleteBlockedCardId = nil
        deleteConfirmationCardId = nil

        if pushCurrentToBackStack, let currentId = previousEditingId, currentId != cardId {
            editorBackStack.append(EditorHistoryEntry(
                cardId: currentId,
                profileId: activeProfileId,
                caretLocation: currentEditorCaretLocation
            ))
        } else if !pushCurrentToBackStack {
            editorBackStack.removeAll()
        }

        // Compute contextual placement right next to the target card whenever opening fresh (or switching cards).
        activeEditorAnchorFrame = computeContextualEditorFrame(for: target)

        editingCardId = cardId
        currentEditorCaretLocation = 0
        editorReloadVersion += 1
        _ = focusSurface(.cardEditor(cardId))
        if let previousEditingId, previousEditingId != cardId {
            applyDeferredRemoteUpdateIfAny(for: previousEditingId)
        }
        warmLatestRevisionCacheAsync(for: cardId)
    }

    internal func computeContextualEditorFrame(
        near targetDisplayFrame: CGRect?,
        preferredSizeOverride: CGSize? = nil
    ) -> CGRect {
        let preferredSize = preferredSizeOverride
            ?? settings.editorFrame.map { CGSize(width: $0.width, height: $0.height) }
            ?? CGSize(width: 500, height: 580)
        if let targetDisplayFrame {
            return GeometryAdapter.contextualEditorFrame(
                near: targetDisplayFrame,
                preferredSize: preferredSize,
                usableSize: usableCanvasSize,
                gap: 14,
                margin: 12
            )
        }
        return GeometryAdapter.adaptedEditorFrame(
            stored: CGRect(
                x: (usableCanvasSize.width - preferredSize.width) / 2,
                y: (usableCanvasSize.height - preferredSize.height) / 2,
                width: preferredSize.width,
                height: preferredSize.height
            ),
            usableSize: usableCanvasSize
        )
    }

    private func computeContextualEditorFrame(for target: Card) -> CGRect {
        let displayFrame: CGRect? = (target.isDedicatedVisible && !pinnedCardIds.contains(target.id))
            ? GeometryAdapter.adaptedCardFrame(stored: target.frame.cgRect, usableSize: usableCanvasSize)
            : nil
        return computeContextualEditorFrame(near: displayFrame)
    }

    public func navigateEditorBack() {
        guard let previous = editorBackStack.popLast() else { return }
        guard previous.profileId == activeProfileId, let previousCard = cardsById[previous.cardId] else {
            editorBackStack.removeAll()
            return
        }
        let leavingCardId = editingCardId
        sealActiveEditingRevisionIfNeeded()
        commitPendingSaveAsyncIfDirty()
        isNewCardTypePickerOpen = false
        isAtPickerOpen = false
        isIconPickerOpen = false
        activeEditorAnchorFrame = computeContextualEditorFrame(for: previousCard)
        editingCardId = previous.cardId
        currentEditorCaretLocation = previous.caretLocation
        editorReloadVersion += 1
        _ = focusSurface(.cardEditor(previous.cardId))
        if let leavingCardId, leavingCardId != previous.cardId {
            applyDeferredRemoteUpdateIfAny(for: leavingCardId)
        }
        warmLatestRevisionCacheAsync(for: previous.cardId)
    }

    public func closeEditor() {
        let closingCardId = editingCardId
        sealActiveEditingRevisionIfNeeded()
        commitPendingSaveAsyncIfDirty()
        editingTarget = nil
        activeEditorAnchorFrame = nil
        editorBackStack.removeAll()
        currentEditorCaretLocation = 0
        isNewCardTypePickerOpen = false
        isAtPickerOpen = false
        isIconPickerOpen = false
        deleteBlockedParents = nil
        deleteBlockedCardId = nil
        deleteConfirmationCardId = nil
        highlightedCardId = nil
        switch focusedSurface {
        case .cardEditor, .zoneEditor:
            focusedSurface = .none
        default:
            break
        }
        if let closingCardId {
            applyDeferredRemoteUpdateIfAny(for: closingCardId)
        }
    }

    /// Updates card title; titles are optional across every card type so users can leave a card untitled
    /// and name it later in-place or in the Card Editor.
    public func updateCardTitle(cardId: UUID, rawInput: String) {
        guard let existing = cardsById[cardId] else { return }
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)

        let hadDraft = draftsByCardId.removeValue(forKey: cardId) != nil
        if hadDraft {
            dirtyDraftCardIds.remove(cardId)
            deletedDraftCardIds.insert(cardId)
            markLocalDirtyOnly()
        }
        let targetTitle = trimmed.isEmpty ? "" : rawInput
        if existing.title == targetTitle {
            if hadDraft {
                markDirtyAndScheduleSave(portable: false, local: true)
            }
            return
        }
        mutateCard(cardId) { card in
            card.title = targetTitle
        }
    }

    public func updateCardDescription(cardId: UUID, description: String) {
        guard let existing = cardsById[cardId], existing.cardDescription != description else { return }
        mutateCard(cardId) { card in
            card.cardDescription = description
        }
    }

    /// Validates and updates card segments (rejects invalid self-reference, cycle, missing target, or cross-profile link §8.3).
    @discardableResult
    public func updateCardSegments(cardId: UUID, segments: [ContentSegment]) -> ReferenceRejectionReason? {
        guard let existing = cardsById[cardId] else { return .sourceCardMissing }
        let normalized = ContentSegment.normalized(segments)
        if existing.segments == normalized { return nil }
        if let rejection = ReferenceGraph.validateSegments(
            normalized,
            for: cardId,
            in: existing.profileId,
            cardsById: cardsById
        ) {
            errorBanner = rejection.detailedMessage
            return rejection
        }
        mutateCard(cardId) { card in
            card.segments = normalized
        }
        return nil
    }

    /// Updates saved placeholder presets on a card and persists + syncs them (`EXP01`).
    public func updateCardPresets(cardId: UUID, presets: [CardPlaceholderPreset]) {
        guard let existing = cardsById[cardId], existing.presets != presets else { return }
        mutateCard(cardId) { card in
            card.presets = presets
        }
    }

    /// Updates the typed card payload (Checklist, Scratchpad, File Board, Launcher, Macro, AI Task, AI Chat) (`EXP00`).
    /// Validates any newly added outgoing `@`-references / linked cards against self-references, cycles, and cross-profile links.
    public func updateCardTypePayload(cardId: UUID, typePayload: CardPayload) {
        guard let existing = cardsById[cardId], existing.typePayload != typePayload else { return }

        var probeCard = existing
        probeCard.typePayload = typePayload
        let oldRefs = Set(CardBehaviorRegistry.outgoingReferencedCardIds(in: existing))
        let newRefs = CardBehaviorRegistry.outgoingReferencedCardIds(in: probeCard)
        let addedRefs = newRefs.filter { !oldRefs.contains($0) }
        if !addedRefs.isEmpty {
            let requireProse = (existing.cardType == .aiTask || existing.cardType == .launcher)
            if let rejection = ReferenceGraph.validateOutgoingReferences(
                addedRefs,
                for: cardId,
                in: existing.profileId,
                cardsById: cardsById,
                requireProseReferenceTarget: requireProse
            ) {
                errorBanner = rejection.detailedMessage
                return
            }
        }

        let hadFileBoard = existing.cardType == .fileBoard
        mutateCard(cardId) { card in
            card.typePayload = typePayload
        }
        if hadFileBoard {
            pruneUnreferencedImageAssets()
        }
    }

    /// Updates App Auto-Profile Switching bindings on a profile (`EXP08a`).
    public func updateProfileAppBindings(profileId: UUID, appBindings: [AppBindingRule]) {
        guard let idx = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        guard profiles[idx].appBindings != appBindings else { return }
        profiles[idx].appBindings = appBindings
        cachedBundleIdToProfile = nil
        dirtyProfileIds.insert(profileId)
        enqueueWorkspaceUpsertIfSynced(profiles[idx], changedFields: ["appBindings"])
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    /// Evaluates pre-paint App-Aware Auto-Profile Switching synchronously before overlay paint (`< 0.2 ms`, `EXP08a`).
    @discardableResult
    public func applyAutoProfileSwitchIfNeeded(bundleId: String?, appName: String?) -> Bool {
        lastExternalAppName = appName ?? ""
        guard settings.autoSwitchProfiles, !isProfileLocked else {
            autoSwitchedAppName = nil
            autoSwitchedAppBundleId = nil
            return false
        }
        guard let bundleId = bundleId?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !bundleId.isEmpty else {
            autoSwitchedAppName = nil
            autoSwitchedAppBundleId = nil
            return false
        }
        if cachedBundleIdToProfile == nil {
            cachedBundleIdToProfile = CrossPlatformAppCatalog.buildBundleIdIndex(profiles: profiles)
        }
        guard let match = cachedBundleIdToProfile?[bundleId],
              profiles.contains(where: { $0.id == match.profileId }) else {
            autoSwitchedAppName = nil
            autoSwitchedAppBundleId = nil
            return false
        }
        if activeProfileId != match.profileId {
            switchProfile(to: match.profileId)
        }
        autoSwitchedAppName = appName?.isEmpty == false ? appName : match.displayName
        autoSwitchedAppBundleId = bundleId
        return true
    }

    public func switchProfileByIndex(_ zeroBasedIndex: Int) {
        guard zeroBasedIndex >= 0, zeroBasedIndex < profiles.count else { return }
        switchProfile(to: profiles[zeroBasedIndex].id)
        autoSwitchedAppName = nil
    }

    public func cycleProfile(delta: Int) {
        guard profiles.count > 1,
              let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }
        let nextIdx = (idx + delta + profiles.count) % profiles.count
        switchProfile(to: profiles[nextIdx].id)
        autoSwitchedAppName = nil
    }

    public func searchProfile(profileId: UUID, query: String) -> [CardSearchResult] {
        let index: [IndexedCardSearchEntry]
        if let cached = searchIndexByProfile[profileId] {
            index = cached
        } else {
            let ids = cardIdsByProfile[profileId] ?? []
            let cards = ids.compactMap { cardsById[$0] }
            let built = SearchEngine.buildIndex(for: profileId, cards: cards)
            searchIndexByProfile[profileId] = built
            index = built
        }
        return SearchEngine.search(query: query, in: profileId, indexedEntries: index, sourceCardId: nil)
    }

    public func updateHoldToPeek(enabled: Bool, thresholdMs: Int) {
        settings.holdToPeekEnabled = enabled
        settings.holdToPeekMs = max(350, min(1000, thresholdMs))
        markDirtyAndScheduleSave(portable: false, local: true)
    }

    public func updateAutoSwitchProfiles(_ enabled: Bool) {
        settings.autoSwitchProfiles = enabled
        if !enabled { autoSwitchedAppName = nil }
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func updateRestorePinsOnLaunch(_ enabled: Bool) {
        settings.restorePinsOnLaunch = enabled
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func updateDeveloperMode(_ enabled: Bool) {
        guard settings.developerMode != enabled else { return }
        settings.developerMode = enabled
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    /// Updates live AI chat / task session configuration directly from the unified chat window bar.
    public func updateCardAIOptions(
        cardId: UUID,
        providerId: String? = nil,
        modelId: String? = nil,
        permissionMode: AITaskPermissionMode? = nil,
        reasoningEffort: AIReasoningEffort? = nil,
        workingDirectory: String? = nil
    ) {
        guard let existing = cardsById[cardId] else { return }
        switch existing.cardType {
        case .aiTask:
            var payload = existing.typePayload.aiTaskPayload ?? AITaskPayload()
            let previousProvider = canonicalizeAIProviderId(payload.providerId)
            if let providerId { payload.providerId = canonicalizeAIProviderId(providerId) }
            if let modelId { payload.modelId = modelId }
            if let permissionMode { payload.permissionMode = permissionMode }
            if let reasoningEffort { payload.reasoningEffort = reasoningEffort }
            if let workingDirectory { payload.workingDirectory = TerminalPathNormalizer.normalizeForStorage(workingDirectory) }
            let cap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
            payload.permissionMode = cap.clampPermissionMode(payload.permissionMode)
            payload.reasoningEffort = cap.clampReasoningEffort(payload.reasoningEffort)
            if canonicalizeAIProviderId(payload.providerId) != previousProvider {
                aiTaskManager.clearSessionId(for: cardId)
            }
            updateCardTypePayload(cardId: cardId, typePayload: .aiTask(payload))
        case .aiChat:
            var payload = existing.typePayload.aiChatPayload ?? AIChatPayload()
            let previousProvider = canonicalizeAIProviderId(payload.providerId)
            if let providerId { payload.providerId = canonicalizeAIProviderId(providerId) }
            if let modelId { payload.modelId = modelId }
            if let permissionMode { payload.permissionMode = permissionMode }
            if let reasoningEffort { payload.reasoningEffort = reasoningEffort }
            if let workingDirectory { payload.workingDirectory = TerminalPathNormalizer.normalizeForStorage(workingDirectory) }
            let cap = AIProviderCapability.forProvider(payload.providerId, modelId: payload.modelId)
            payload.permissionMode = cap.clampPermissionMode(payload.permissionMode)
            payload.reasoningEffort = cap.clampReasoningEffort(payload.reasoningEffort)
            if canonicalizeAIProviderId(payload.providerId) != previousProvider {
                aiTaskManager.clearSessionId(for: cardId)
            }
            updateCardTypePayload(cardId: cardId, typePayload: .aiChat(payload))
        default:
            break
        }
    }

    /// Creates or updates a Spatial Zone on the canvas (`EXP08b`).
    public func upsertZone(
        _ zone: SpatialZone,
        changedFields: [String] = ["title", "zoneDescription", "tint", "appearance", "frame", "minimized"]
    ) {
        guard profiles.contains(where: { $0.id == zone.profileId }) else { return }
        var clean = zone
        clean.title = clean.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.title.isEmpty { clean.title = "Zone" }
        clean.updatedAt = Date()
        zonesById[clean.id] = clean
        zoneIdsByProfile[clean.profileId, default: []].insert(clean.id)
        if zoneSyncMeta[clean.id] == nil {
            zoneSyncMeta[clean.id] = SyncEntityMeta(syncEnabled: isProfileSyncEnabled(clean.profileId), serverRev: 0)
        }
        if clean.profileId == activeProfileId {
            rebuildActiveProfileCaches()
        }
        dirtyZoneIds.insert(clean.id)
        deletedZoneIds.remove(clean.id)
        enqueueZoneUpsertIfSynced(clean, changedFields: changedFields)
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    /// Removes a Spatial Zone, optionally deleting contained cards (strictly respecting highest-z zone ownership)
    /// or restoring minimized cards (`EXP08b`).
    public func deleteZone(zoneId: UUID, deleteContainedCards: Bool = false) {
        guard let existing = zonesById[zoneId] else { return }
        var affectedIds = Set(existing.minimizedCardIds)
        if deleteContainedCards {
            let profileZones = (zoneIdsByProfile[existing.profileId] ?? []).compactMap { zonesById[$0] }
            let profileCards = (cardIdsByProfile[existing.profileId] ?? []).compactMap { cardsById[$0] }
            let ownedIds = SpatialZoneContainment.memberCardIds(
                for: existing,
                allZones: profileZones,
                cards: profileCards
            )
            affectedIds.formUnion(ownedIds)
            // Delete in fixed-point topological passes so deleting referencing parent cards unblocks their children inside the same zone.
            var remaining = affectedIds
            while !remaining.isEmpty {
                var deletedInPass: [UUID] = []
                for cid in remaining {
                    if case .success = deleteCard(cardId: cid) {
                        deletedInPass.append(cid)
                    }
                }
                if deletedInPass.isEmpty {
                    break
                }
                for cid in deletedInPass {
                    remaining.remove(cid)
                }
            }
        } else if existing.isMinimized {
            for cid in affectedIds {
                if let card = cardsById[cid], !card.isDedicatedVisible {
                    setDedicatedVisibility(cardId: cid, isVisible: true)
                }
            }
        }

        enqueueZoneDeleteIfSynced(zone: existing)
        if editingZoneId == zoneId {
            closeEditor()
        }
        if case .zone(zoneId) = focusedSurface {
            focusedSurface = .none
        }
        zonesById.removeValue(forKey: zoneId)
        zoneIdsByProfile[existing.profileId]?.remove(zoneId)
        zoneSyncMeta.removeValue(forKey: zoneId)
        if existing.profileId == activeProfileId {
            rebuildActiveProfileCaches()
        }
        dirtyZoneIds.remove(zoneId)
        deletedZoneIds.insert(zoneId)
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    public func setCardLabelMode(cardId: UUID, mode: LabelMode) {
        mutateCard(cardId) { card in
            card.labelMode = mode
            if mode == .icon && (card.symbolName == nil || card.symbolName?.isEmpty == true) {
                card.symbolName = SymbolCatalog.preferredDefaultSymbol()
            }
            if mode == .text {
                card.showTitleOnCard = true
            }
        }
    }

    public func setCardShowTitleOnCard(cardId: UUID, showTitle: Bool) {
        mutateCard(cardId) { card in
            card.showTitleOnCard = showTitle
        }
    }

    public func setCardSymbol(cardId: UUID, symbolName: String) {
        mutateCard(cardId) { card in
            card.symbolName = symbolName
            card.labelMode = .icon
        }
    }

    public func setCardImageAsset(cardId: UUID, assetId: String) {
        let previousAssetId = cardsById[cardId]?.imageAssetId
        mutateCard(cardId) { card in
            card.imageAssetId = assetId
            card.labelMode = .image
        }
        if let previousAssetId, previousAssetId != assetId {
            pruneUnreferencedImageAssets()
        }
    }

    /// Removes label image and returns label mode to Text (§6.5).
    public func removeCardImageAsset(cardId: UUID) {
        mutateCard(cardId) { card in
            card.imageAssetId = nil
            card.labelMode = .text
        }
        pruneUnreferencedImageAssets()
    }

    public func applyColorPreset(cardId: UUID, preset: CardColorPreset) {
        if preset.id == ColorPalette.themeDefault.id {
            setCardAppearanceSource(cardId: cardId, source: .workspace)
            return
        }
        guard let existing = cardsById[cardId] else { return }
        var spec = (existing.effectiveAppearanceBinding.source == .custom ? existing.appearance?.customStyle : nil)
            ?? resolvedCardAppearance(for: existing, colorScheme: .light).fullSpec
        spec.light.backgroundColorHex = ColorPalette.normalizeHex(preset.backgroundHex)
        spec.light.foregroundColorHex = ColorPalette.normalizeHex(preset.foregroundHex)
        spec.dark.backgroundColorHex = ColorPalette.normalizeHex(preset.darkBackgroundHex)
        spec.dark.foregroundColorHex = ColorPalette.normalizeHex(preset.darkForegroundHex)
        mutateCard(cardId) { card in
            card.appearance = .custom(spec)
            syncLegacyCardColors(&card, from: spec, explicitPresetId: preset.id)
        }
    }

    public func setCardBackgroundColor(cardId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateCardCustomAppearance(cardId: cardId) { spec in
            spec.light.backgroundColorHex = normalized
        }
    }

    public func setCardForegroundColor(cardId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateCardCustomAppearance(cardId: cardId) { spec in
            spec.light.foregroundColorHex = normalized
        }
    }

    public func setCardDarkBackgroundColor(cardId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateCardCustomAppearance(cardId: cardId) { spec in
            spec.dark.backgroundColorHex = normalized
        }
    }

    public func setCardDarkForegroundColor(cardId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateCardCustomAppearance(cardId: cardId) { spec in
            spec.dark.foregroundColorHex = normalized
        }
    }

    /// Directly toggles dedicated canvas visibility without copying, deleting, or opening Edit (§11, A25).
    public func toggleDedicatedVisibility(cardId: UUID) {
        guard let current = cardsById[cardId] else { return }
        setDedicatedVisibility(cardId: cardId, isVisible: !current.isDedicatedVisible)
    }

    public func setDedicatedVisibility(cardId: UUID, isVisible: Bool) {
        guard cardsById[cardId] != nil else { return }
        mutateCard(cardId) { card in
            card.isDedicatedVisible = isVisible
            if isVisible {
                if !card.hasBeenDisplayedOnCanvas {
                    let masterFrame = GeometryAdapter.adaptedMasterListFrame(
                        stored: activeProfile.masterListFrame.cgRect,
                        usableSize: usableCanvasSize
                    )
                    let idx = creationCounterByProfile[card.profileId, default: 0]
                    creationCounterByProfile[card.profileId] = idx + 1
                    card.frame = StoredRect(GeometryAdapter.nextNewCardFrame(
                        creationIndex: idx,
                        usableSize: usableCanvasSize,
                        masterListFrame: masterFrame
                    ))
                    card.hasBeenDisplayedOnCanvas = true
                }
                activeMaxZIndex += 1
                card.zIndex = activeMaxZIndex
            }
        }
        if !isVisible && highlightedCardId == cardId {
            highlightedCardId = nil
        }
        if !isVisible && activeDescriptionCardId == cardId {
            activeDescriptionCardId = nil
        }
        commitPendingSaveAsyncIfDirty()
    }

    public func bringCardToFront(cardId: UUID) {
        guard let current = cardsById[cardId], current.profileId == activeProfileId else { return }
        guard current.zIndex < activeMaxZIndex || activeMaxZIndex == 0 else { return }
        activeMaxZIndex += 1
        let nextZ = activeMaxZIndex
        mutateCard(cardId) { card in
            card.zIndex = nextZ
        }
    }

    public func commitCardFrame(cardId: UUID, frame: CGRect) {
        mutateCard(cardId) { card in
            card.frame = StoredRect(frame)
            card.hasBeenDisplayedOnCanvas = true
        }
        commitPendingSaveAsyncIfDirty()
    }

    public func commitMasterListFrame(_ frame: CGRect) {
        guard let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }
        profiles[idx].masterListFrame = StoredRect(frame)
        dirtyProfileIds.insert(profiles[idx].id)
        enqueueWorkspaceUpsertIfSynced(profiles[idx], changedFields: ["masterListFrame"])
        markDirtyAndCommitAsync()
    }

    public func commitMasterListScrollOffset(_ offset: Double) {
        guard let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) else { return }
        if abs(profiles[idx].masterListScrollOffset - offset) > 1.0 {
            profiles[idx].masterListScrollOffset = max(0, offset)
            dirtyProfileIds.insert(profiles[idx].id)
            markDirtyAndScheduleSave()
        }
    }

    public func commitEditorFrame(_ frame: CGRect) {
        activeEditorAnchorFrame = frame
        settings.editorFrame = StoredRect(frame)
        dirtyPortableSettingsFlag = true
        enqueuePreferencesUpsertIfSynced()
        markDirtyAndScheduleSave()
    }

    // MARK: - Deletion (§13.2, A28)

    public func requestDeleteCard(cardId: UUID) {
        let parents = directParents(of: cardId)
        if !parents.isEmpty {
            deleteBlockedParents = parents
            deleteBlockedCardId = cardId
            deleteConfirmationCardId = nil
        } else {
            deleteBlockedParents = nil
            deleteBlockedCardId = nil
            deleteConfirmationCardId = cardId
        }
    }

    /// Centralized runtime & pin teardown invoked by `deleteCard`, `deleteProfile`, and `commitReplaceWorkspace`
    /// so deleted cards never leave orphaned PTYs, AI tasks, running macros, floating pins, or stale minimized-zone IDs.
    internal func cleanupRemovedCards(_ removedIds: Set<UUID>) {
        guard !removedIds.isEmpty else { return }
        var removedTitleAny = false
        for cardId in removedIds {
            if nonObservedShortTitlesById.removeValue(forKey: cardId) != nil {
                removedTitleAny = true
            }
            terminalManager.terminateSession(for: cardId)
            terminalViewStateByCardId.removeValue(forKey: cardId)
            closeBrowser(cardId: cardId)
            aiTaskManager.evictCardState(for: cardId)
            aiQuickChatManager.stopAndReset(cardId: cardId)
            macroEngine.stop(macroCardId: cardId)
            runtimeRegistry.clearState(for: cardId)
            onUnpinCard?(cardId)
            editingRevisionIdleTasks.removeValue(forKey: cardId)?.cancel()
            editingCardDirtySinceMs.removeValue(forKey: cardId)
            editingCardDirtyFields.removeValue(forKey: cardId)
            latestRevisionCacheByCardId.removeValue(forKey: cardId)
            deferredRemoteCardUpdates.removeValue(forKey: cardId)
            if unreviewedConflictCardIds.remove(cardId) != nil {
                conflictDeviceNameByCardId.removeValue(forKey: cardId)
                persistence.dismissConflicts(for: cardId)
            } else {
                conflictDeviceNameByCardId.removeValue(forKey: cardId)
            }
            if historyModalCardId == cardId { historyModalCardId = nil }
            if activeDescriptionCardId == cardId { activeDescriptionCardId = nil }
            if highlightedCardId == cardId { highlightedCardId = nil }
            if flashedCardId == cardId { flashedCardId = nil }
            if deleteConfirmationCardId == cardId { deleteConfirmationCardId = nil }
            if deleteBlockedCardId == cardId {
                deleteBlockedCardId = nil
                deleteBlockedParents = nil
            }
            if pendingLauncherConfirmCardId == cardId { pendingLauncherConfirmCardId = nil }
            if editingCardId == cardId { editingCardId = nil }
            if activeFillerSession?.cardId == cardId { activeFillerSession = nil }
            browserZOrder.removeAll { $0 == cardId }
            floatingWindowZOrder.removeAll { surface in
                switch surface {
                case .card(cardId), .expandedBrowser(cardId), .expandedTerminal(cardId), .cardEditor(cardId), .aiTaskWindow(cardId), .aiChatWindow(cardId):
                    return true
                default:
                    return false
                }
            }
            switch focusedSurface {
            case .card(cardId), .expandedBrowser(cardId), .expandedTerminal(cardId), .cardEditor(cardId), .aiTaskWindow(cardId), .aiChatWindow(cardId):
                focusedSurface = .none
            default:
                break
            }
        }
        if removedTitleAny {
            cardTitleRevision += 1
        }
        // Prune removed card IDs from any surviving Spatial Zones' `minimizedCardIds`.
        for (zoneId, zone) in zonesById where !zone.minimizedCardIds.isEmpty {
            let filtered = zone.minimizedCardIds.filter { !removedIds.contains($0) }
            if filtered.count != zone.minimizedCardIds.count {
                var updated = zone
                updated.minimizedCardIds = filtered
                updated.updatedAt = Date()
                zonesById[zoneId] = updated
                dirtyZoneIds.insert(zoneId)
                enqueueZoneUpsertIfSynced(updated, changedFields: ["minimized"])
            }
        }
    }

    @discardableResult
    public func deleteCard(cardId: UUID) -> Result<Void, CardDeletionBlockedError> {
        guard let target = cardsById[cardId] else { return .success(()) }
        let parents = directParents(of: cardId)
        if !parents.isEmpty {
            deleteBlockedParents = parents
            deleteBlockedCardId = cardId
            return .failure(CardDeletionBlockedError(blockingParents: parents))
        }

        cleanupRemovedCards([cardId])

        // Capture pre_delete revision + 30-day Trash snapshot BEFORE removing live card
        stageCardTrashAndPreDeleteRevision(for: target)
        enqueueCardDeleteIfSynced(card: target)

        cardsById.removeValue(forKey: cardId)
        cardIdsByProfile[target.profileId]?.remove(cardId)
        cardSyncMeta.removeValue(forKey: cardId)
        dirtyCardIds.remove(cardId)
        deletedCardIds.insert(cardId)
        removeBacklinks(from: target)
        backlinksByTarget.removeValue(forKey: cardId)
        backlinkVersion += 1
        let removedDraft = draftsByCardId.removeValue(forKey: cardId) != nil
        if removedDraft {
            dirtyDraftCardIds.remove(cardId)
            deletedDraftCardIds.insert(cardId)
        }
        let removedOverride = localCardOverrides.removeValue(forKey: cardId) != nil
        if removedOverride {
            dirtyOverrideCardIds.remove(cardId)
            deletedOverrideCardIds.insert(cardId)
        }
        searchIndexByProfile.removeValue(forKey: target.profileId)

        if editingCardId == cardId {
            editingCardId = nil
        }
        editorBackStack.removeAll { $0.cardId == cardId }
        if highlightedCardId == cardId { highlightedCardId = nil }
        if activeDescriptionCardId == cardId { activeDescriptionCardId = nil }
        deleteConfirmationCardId = nil
        deleteBlockedParents = nil
        deleteBlockedCardId = nil

        if target.profileId == activeProfileId {
            rebuildActiveProfileCaches()
        }
        markDirtyAndCommitAsync(portable: true, local: removedDraft || removedOverride)
        if !CardBehaviorRegistry.referencedAssetIds(in: target).isEmpty {
            pruneUnreferencedImageAssets()
        }
        return .success(())
    }

    // MARK: - Whole-Card Copy with Coherent Snapshot, Async Resolution & Cancellation (§12, A41, A43)

    public func cancelPendingCopy() {
        activeCopyTask?.cancel()
        activeCopyTask = nil
        latestCopyRequestId = nil
        isResolvingCopy = false
    }

    /// Initiates a whole-card copy from a dedicated card, master-list row, editor Copy button, or pinned panel.
    public func copyWholeCard(cardId: UUID, skipAutoPaste: Bool = false, allowInactiveProfile: Bool = false) {
        // Trigger non-blocking persistence if dirty; copy always resolves from validated coherent in-memory snapshot (§7.2, §9.2)
        commitPendingSaveAsyncIfDirty()

        guard let targetCard = cardsById[cardId], allowInactiveProfile || targetCard.profileId == activeProfileId else {
            errorBanner = "That card is not available in the active profile."
            return
        }

        cancelPendingCopy()

        let requestId = UUID()
        let originatingInvocation = currentInvocationToken
        let originatingProfileId = activeProfileId
        let ownerProfileId = targetCard.profileId
        let cardTitle = targetCard.title
        let hasReferences = !targetCard.allOutgoingReferencedCardIds.isEmpty
        let snapshotCards = cardsById
        let runtimeOutputs = hasReferences ? buildRuntimeOutputSnapshot() : RuntimeOutputSnapshot()
        let shouldEscapeUntrusted = !isPlaceholdersDisabled(for: targetCard)
        let delayNanos = simulatedCopyDelayNanoseconds

        latestCopyRequestId = requestId
        errorBanner = nil

        if !hasReferences && delayNanos == 0 {
            let result = ReferenceResolver.resolveCard(
                cardId: cardId,
                ownerProfileId: ownerProfileId,
                snapshot: snapshotCards,
                runtimeOutputs: runtimeOutputs,
                escapeUntrustedPlaceholders: shouldEscapeUntrusted
            )
            finalizeCopyRequest(
                requestId: requestId,
                originatingInvocation: originatingInvocation,
                originatingProfileId: originatingProfileId,
                cardId: cardId,
                cardTitle: cardTitle,
                skipAutoPaste: skipAutoPaste,
                result: result
            )
            return
        }

        isResolvingCopy = true
        let task = Task.detached(priority: .userInitiated) { [snapshotCards, runtimeOutputs, cardId, ownerProfileId, shouldEscapeUntrusted, delayNanos] in
            if delayNanos > 0 {
                try? await Task.sleep(nanoseconds: delayNanos)
            }
            if Task.isCancelled {
                return
            }
            let result = ReferenceResolver.resolveCard(
                cardId: cardId,
                ownerProfileId: ownerProfileId,
                snapshot: snapshotCards,
                runtimeOutputs: runtimeOutputs,
                escapeUntrustedPlaceholders: shouldEscapeUntrusted
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.finalizeCopyRequest(
                    requestId: requestId,
                    originatingInvocation: originatingInvocation,
                    originatingProfileId: originatingProfileId,
                    cardId: cardId,
                    cardTitle: cardTitle,
                    skipAutoPaste: skipAutoPaste,
                    result: result
                )
            }
        }
        activeCopyTask = task
    }

    private func finalizeCopyRequest(
        requestId: UUID,
        originatingInvocation: UUID,
        originatingProfileId: UUID,
        cardId: UUID,
        cardTitle: String,
        skipAutoPaste: Bool,
        result: Result<String, ResolutionError>
    ) {
        guard latestCopyRequestId == requestId,
              currentInvocationToken == originatingInvocation,
              activeProfileId == originatingProfileId else {
            return
        }

        isResolvingCopy = false
        activeCopyTask = nil
        latestCopyRequestId = nil

        switch result {
        case .failure(let error):
            if error == .cancelled { return }
            errorBanner = error.errorDescription

        case .success(let resolvedText):
            if let card = cardsById[cardId],
               (card.cardType == .snippet || card.cardType == .checklist || card.cardType == .scratchpad) {
                let willAutoPaste = AutoPasteService.isAutoPasteActive(settingEnabled: settings.autoPasteEnabled)
                    && !skipAutoPaste
                let primaryLabel = willAutoPaste ? "Paste ↵" : "Copy ↵"
                runTemplateWithPlaceholders(
                    for: card,
                    template: resolvedText,
                    primaryActionLabel: primaryLabel,
                    skipAutoPaste: skipAutoPaste
                ) { [weak self] finalRendered, finalSkip in
                    guard let self else { return }
                    self.publishResolvedTextAndDismiss(
                        originatingInvocation: self.currentInvocationToken,
                        originatingProfileId: originatingProfileId,
                        cardId: cardId,
                        cardTitle: cardTitle,
                        resolvedText: finalRendered,
                        skipAutoPaste: finalSkip
                    )
                }
                return
            }

            publishResolvedTextAndDismiss(
                originatingInvocation: originatingInvocation,
                originatingProfileId: originatingProfileId,
                cardId: cardId,
                cardTitle: cardTitle,
                resolvedText: resolvedText,
                skipAutoPaste: skipAutoPaste
            )
        }
    }

    private func publishResolvedTextAndDismiss(
        originatingInvocation: UUID,
        originatingProfileId: UUID,
        cardId: UUID,
        cardTitle: String,
        resolvedText: String,
        skipAutoPaste: Bool
    ) {
        let published = clipboard.publishPlainText(resolvedText)
        guard published else {
            errorBanner = "Could not copy to the macOS clipboard. Please try again."
            return
        }

        // Confirmed success! Note: NEVER clear persistenceError / hasUnsavedChanges here (§7.2)!
        copiedToast = CopyToastState(
            cardId: cardId,
            cardTitle: cardTitle,
            invocationToken: originatingInvocation,
            profileId: originatingProfileId
        )

        let dismissCallback = onCopyConfirmedShouldDismiss
        let willAutoPaste = !skipAutoPaste && AutoPasteService.isAutoPasteActive(settingEnabled: settings.autoPasteEnabled)

        // When triggered directly from a desktop Pinned Card while the overlay is hidden,
        // run Auto-Paste immediately without waiting for an overlay dismiss cycle.
        if !isOverlayVisible {
            if willAutoPaste {
                onDismissAndAutoPaste?()
            }
            return
        }

        let dismissDelayNs: UInt64 = willAutoPaste ? 55_000_000 : 120_000_000
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: dismissDelayNs)
            guard let self else { return }
            guard self.currentInvocationToken == originatingInvocation,
                  self.activeProfileId == originatingProfileId,
                  self.isOverlayVisible else {
                return
            }
            dismissCallback?(originatingInvocation, originatingProfileId, skipAutoPaste)
        }
    }

    // MARK: - Settings

    public func updateShortcut(_ shortcut: GlobalShortcut) {
        settings.shortcut = shortcut
        if !syncMetadata.shortcutLocalOverride {
            enqueuePreferencesUpsertIfSynced()
        }
        markDirtyAndCommitAsync(portable: false, local: true)
        onShortcutChanged?(shortcut)
    }

    public func updateAppearance(_ preference: AppearancePreference) {
        settings.appearancePreference = preference
        markPortableSettingsDirty()
        onAppearanceChanged?(preference)
    }

    public func updateTheme(id: String) {
        if let saved = settings.customThemes.first(where: { $0.id == id }) {
            applySavedCustomTheme(saved)
            return
        }
        let chosenTheme = ThemeCatalog.theme(id: id)
        let validId = chosenTheme.id
        let pairedGlow = chosenTheme.defaultRunningGlowHex
        let current = activeThemeSettings
        // Preset-Sync: choosing a built-in theme applies its palette, signature surface finish,
        // paired glow indicator color, and clears any unsaved per-theme custom overrides for ONLY the active profile.
        guard current.themeId != validId
                || current.surfaceEffect != .themeDefault
                || current.runningGlowColorHex != pairedGlow
                || !current.themeOverrides.isEmpty
                || current.hasUnsavedThemeEdits else { return }
        mutateActiveProfileTheme { theme in
            theme.themeId = validId
            theme.surfaceEffect = .themeDefault
            theme.runningGlowColorHex = pairedGlow
            theme.themeOverrides = ThemeOverrides()
            theme.hasUnsavedThemeEdits = false
        }
    }

    public func updateSurfaceEffect(_ effect: SurfaceEffectPreference) {
        let baseMaterial = activeBaseBuiltInTheme.traits.materialStyle
        let resolved = effect.resolvedMaterial(for: activeBaseBuiltInTheme)
        // Store `.themeDefault` when the chosen material matches the base theme's native finish
        // so Preset-Sync stays canonical.
        let canonical: SurfaceEffectPreference = (resolved == baseMaterial)
            ? .themeDefault
            : SurfaceEffectPreference.from(material: resolved)
        guard activeThemeSettings.surfaceEffect != canonical else { return }
        mutateActiveProfileTheme { theme in
            theme.surfaceEffect = canonical
            theme.hasUnsavedThemeEdits = true
        }
    }

    public func updateSurfaceMaterial(_ material: ThemeMaterialStyle) {
        updateSurfaceEffect(SurfaceEffectPreference.from(material: material))
    }

    public func updateReadingTextScale(_ scale: ReadingTextScale) {
        settings.readingTextScale = scale
        markPortableSettingsDirty()
    }

    public func updateLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func updateShowInDock(_ show: Bool) {
        settings.showInDock = show
        markDirtyAndCommitAsync(portable: false, local: true)
        onShowInDockChanged?(show)
    }

    public func updateAutoPasteEnabled(_ enabled: Bool) {
        settings.autoPasteEnabled = enabled
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    // MARK: - Portable Export Snapshot & Atomic Import Commit (STO04)

    public struct ExportSnapshot: Sendable {
        public let profiles: [Profile]
        public let zones: [SpatialZone]
        public let cards: [Card]
        public let portableSettings: PortableSettings
    }

    /// Captures an immutable snapshot of portable state synchronously on `@MainActor` (`< 1 ms`)
    /// so `WorkspaceExchangeService.buildExportData(...)` can encode JSON & Base64 images off the UI thread.
    public func makeExportSnapshot() -> ExportSnapshot {
        var exportedSettings = PortableSettings(from: settings)
        let active = activeThemeSettings
        exportedSettings.themeId = active.themeId
        exportedSettings.surfaceEffect = active.surfaceEffect
        exportedSettings.backdropTintLight = active.backdropTintLight
        exportedSettings.backdropTintDark = active.backdropTintDark
        exportedSettings.backdropBlurStyle = active.backdropBlurStyle
        exportedSettings.backdropBlurIntensity = active.backdropBlurIntensity
        exportedSettings.runningGlowColorHex = active.runningGlowColorHex
        exportedSettings.themeOverrides = active.themeOverrides
        exportedSettings.hasUnsavedThemeEdits = active.hasUnsavedThemeEdits
        return ExportSnapshot(
            profiles: profiles,
            zones: Array(zonesById.values),
            cards: Array(cardsById.values),
            portableSettings: exportedSettings
        )
    }

    internal func shouldReplaceEmptyDefaultWorkspaceOnImport(
        envelope: SummonExportEnvelope,
        mode: ImportMode
    ) -> Bool {
        mode == .importAsNewProfiles
            && enforcePlanLimits
            && !syncMetadata.entitlement.hasLocalPro
            && envelope.profiles.count == 1
            && PlanCapacityPolicy.shouldReplaceEmptySingleWorkspace(
                profileCount: profiles.count,
                activeCardCount: totalCardCount,
                zoneCount: zonesById.count
            )
    }

    /// Checks Summon Free capacity caps (`1` workspace / `15` cards total) via `PlanCapacityPolicy`
    /// before staging images or mutating live state.
    public func importPlanLimitViolation(
        for payload: ValidatedImportPayload,
        mode: ImportMode
    ) -> PlanLimitKind? {
        let envelope = payload.envelope
        switch mode {
        case .importAsNewProfiles:
            if shouldReplaceEmptyDefaultWorkspaceOnImport(envelope: envelope, mode: mode) {
                return PlanCapacityPolicy.evaluate(
                    hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                    enforcePlanLimits: enforcePlanLimits,
                    activeWorkspaces: 0,
                    activeCards: 0,
                    addWorkspaces: envelope.profiles.count,
                    addCards: envelope.cards.count
                )
            }
            return PlanCapacityPolicy.evaluate(
                hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                enforcePlanLimits: enforcePlanLimits,
                activeWorkspaces: profiles.count,
                activeCards: totalCardCount,
                addWorkspaces: envelope.profiles.count,
                addCards: envelope.cards.count
            )
        case .addIntoActiveProfile:
            return PlanCapacityPolicy.evaluate(
                hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                enforcePlanLimits: enforcePlanLimits,
                activeWorkspaces: profiles.count,
                activeCards: totalCardCount,
                addWorkspaces: 0,
                addCards: envelope.cards.count
            )
        case .replaceWorkspace:
            return PlanCapacityPolicy.evaluate(
                hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                enforcePlanLimits: enforcePlanLimits,
                activeWorkspaces: 0,
                activeCards: 0,
                addWorkspaces: envelope.profiles.count,
                addCards: envelope.cards.count
            )
        }
    }

    /// Stage 3 atomic import commit on `@MainActor` after Stage 1 validation and Stage 3A off-main-actor image staging.
    /// For `.replaceWorkspace`, saves `summon.pre-import.sqlite` first and aborts with zero state change if backup fails.
    @discardableResult
    public func commitValidatedImport(
        _ payload: ValidatedImportPayload,
        options: ImportOptions,
        stagedAssets: StagedImportAssets = .empty,
        preImportBackupAlreadySaved: Bool = false
    ) throws -> ImportCommitResult {
        let envelope = payload.envelope
        guard !envelope.profiles.isEmpty else {
            throw WorkspaceExchangeError.emptyProfiles
        }

        // Enforce Summon Free caps (`1` workspace / `15` cards total) before mutating any state.
        if let limitViolation = importPlanLimitViolation(for: payload, mode: options.mode) {
            activePlanLimitPrompt = limitViolation
            throw WorkspaceExchangeError.basicPlanLimitReached(limitViolation.headline)
        }

        switch options.mode {
        case .importAsNewProfiles:
            return commitImportAsNewProfiles(
                envelope: envelope,
                skippedInvalidAssetCount: payload.summary.skippedInvalidAssetCount,
                options: options,
                stagedAssets: stagedAssets
            )
        case .addIntoActiveProfile:
            return commitAddIntoActiveProfile(
                envelope: envelope,
                skippedInvalidAssetCount: payload.summary.skippedInvalidAssetCount,
                options: options,
                stagedAssets: stagedAssets
            )
        case .replaceWorkspace:
            return try commitReplaceWorkspace(
                envelope: envelope,
                skippedInvalidAssetCount: payload.summary.skippedInvalidAssetCount,
                options: options,
                stagedAssets: stagedAssets,
                preImportBackupAlreadySaved: preImportBackupAlreadySaved
            )
        }
    }

    private func commitImportAsNewProfiles(
        envelope: SummonExportEnvelope,
        skippedInvalidAssetCount: Int,
        options: ImportOptions,
        stagedAssets: StagedImportAssets
    ) -> ImportCommitResult {
        // Under Summon Free (1-workspace cap), importing a 1-workspace Starter Board or `.summon.json`
        // onto a single empty default workspace replaces the empty placeholder cleanly in place.
        if shouldReplaceEmptyDefaultWorkspaceOnImport(envelope: envelope, mode: .importAsNewProfiles),
           let placeholder = profiles.first {
            let orphanedZoneIds = zoneIdsByProfile.removeValue(forKey: placeholder.id) ?? []
            for zoneId in orphanedZoneIds {
                zonesById.removeValue(forKey: zoneId)
                zoneSyncMeta.removeValue(forKey: zoneId)
                deletedZoneIds.insert(zoneId)
            }
            enqueueWorkspaceDeleteIfSynced(profileId: placeholder.id)
            profiles.removeAll()
            cardIdsByProfile.removeValue(forKey: placeholder.id)
            profileSyncMeta.removeValue(forKey: placeholder.id)
            searchIndexByProfile.removeValue(forKey: placeholder.id)
            deletedProfileIds.insert(placeholder.id)
        }

        let themeMerge = mergeImportedCustomThemes(envelope: envelope, options: options)
        let onlyImportedCustomThemeId = themeMerge.importedCount == 1 ? themeMerge.themeIdRemap.values.first : nil

        var existingNamesLower = Set(profiles.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        var nextOrder = (profiles.map(\.creationOrder).max() ?? -1) + 1
        var profileIdMap: [UUID: UUID] = [:]
        var newProfiles: [Profile] = []

        for imported in envelope.profiles.sorted(by: { $0.creationOrder < $1.creationOrder }) {
            let newId = UUID()
            profileIdMap[imported.id] = newId
            let finalName = Self.uniqueDisambiguatedName(imported.name, existingLowercased: &existingNamesLower)
            var copy = imported
            copy.id = newId
            copy.name = finalName
            copy.creationOrder = nextOrder
            copy.themeSettings = resolvedImportedProfileTheme(
                importedProfileTheme: imported.themeSettings,
                envelopeAppearance: envelope.appearance,
                onlyImportedCustomThemeId: onlyImportedCustomThemeId,
                themeIdRemap: themeMerge.themeIdRemap,
                applyImportedTheme: options.applyImportedActiveTheme
            )
            nextOrder += 1
            newProfiles.append(copy)
        }

        let cardIdMap = Dictionary(envelope.cards.map { ($0.id, UUID()) }, uniquingKeysWith: { first, _ in first })
        var importedCards: [Card] = []
        importedCards.reserveCapacity(envelope.cards.count)

        for imported in envelope.cards {
            guard let mappedProfileId = profileIdMap[imported.profileId],
                  let mappedCardId = cardIdMap[imported.id] else { continue }
            var copy = imported
            copy.id = mappedCardId
            copy.profileId = mappedProfileId
            copy.imageAssetId = resolvedImportedAssetId(copy.imageAssetId, remap: stagedAssets.assetIdRemap)
            if copy.labelMode == .image && copy.imageAssetId == nil {
                copy.labelMode = .text
            }
            remapImportedVaultAssets(in: &copy, remap: stagedAssets.assetIdRemap)
            CardBehaviorRegistry.remapCardReferences(in: &copy, using: cardIdMap, profileIdMap: profileIdMap)
            importedCards.append(copy)
        }

        var importedZones: [SpatialZone] = []
        importedZones.reserveCapacity(envelope.zones.count)
        for importedZone in envelope.zones {
            guard let mappedProfileId = profileIdMap[importedZone.profileId] else { continue }
            var copy = importedZone
            copy.id = UUID()
            copy.profileId = mappedProfileId
            copy.minimizedCardIds = importedZone.minimizedCardIds.compactMap { cardIdMap[$0] }
            importedZones.append(copy)
        }

        profiles.append(contentsOf: newProfiles)
        invalidateProfileBindingCache()
        for profile in newProfiles {
            cardIdsByProfile[profile.id] = []
            zoneIdsByProfile[profile.id] = []
            profileSyncMeta[profile.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
            dirtyProfileIds.insert(profile.id)
            enqueueWorkspaceUpsertIfSynced(profile, changedFields: ["name", "creationOrder", "masterListFrame", "appBindings", "themeSettings"])
        }
        for zone in importedZones {
            zonesById[zone.id] = zone
            zoneIdsByProfile[zone.profileId, default: []].insert(zone.id)
            zoneSyncMeta[zone.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
            dirtyZoneIds.insert(zone.id)
            enqueueZoneUpsertIfSynced(zone)
        }
        for card in importedCards {
            cardsById[card.id] = card
            cardIdsByProfile[card.profileId, default: []].insert(card.id)
            cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
            dirtyCardIds.insert(card.id)
            enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
            addBacklinks(from: card)
        }
        backlinkVersion += 1

        if options.applyImportedActiveTheme, let appearance = envelope.appearance {
            settings.appearancePreference = appearance.appearancePreference
            dirtyPortableSettingsFlag = true
            if syncMetadata.syncActiveAppearance {
                enqueuePreferencesUpsertIfSynced()
            }
            onAppearanceChanged?(settings.appearancePreference)
        }

        // Incrementally indexed above: existing profiles keep their warm searchIndexByProfile caches intact!
        let firstImportedProfileId = newProfiles.first?.id
        if let firstId = firstImportedProfileId {
            cancelPendingCopy()
            clearTransientStateForOverview()
            activeProfileId = firstId
            settings.lastSelectedProfileId = firstId
        }
        rebuildActiveProfileCaches()
        markDirtyAndCommitAsync(portable: true, local: true)

        return ImportCommitResult(
            importedProfileCount: newProfiles.count,
            importedCardCount: importedCards.count,
            importedImageCount: stagedAssets.importedCount,
            skippedImageCount: stagedAssets.skippedCount + skippedInvalidAssetCount,
            importedThemeCount: themeMerge.importedCount,
            firstImportedProfileId: firstImportedProfileId
        )
    }

    private func commitAddIntoActiveProfile(
        envelope: SummonExportEnvelope,
        skippedInvalidAssetCount: Int,
        options: ImportOptions,
        stagedAssets: StagedImportAssets
    ) -> ImportCommitResult {
        let cardIdMap = Dictionary(envelope.cards.map { ($0.id, UUID()) }, uniquingKeysWith: { first, _ in first })
        let baseZ = activeMaxZIndex
        var importedCards: [Card] = []
        importedCards.reserveCapacity(envelope.cards.count)

        let sortedSourceCards = envelope.cards.sorted { $0.zIndex < $1.zIndex }
        for (offset, imported) in sortedSourceCards.enumerated() {
            guard let mappedCardId = cardIdMap[imported.id] else { continue }
            var copy = imported
            copy.id = mappedCardId
            copy.profileId = activeProfileId
            copy.zIndex = baseZ + offset + 1
            copy.imageAssetId = resolvedImportedAssetId(copy.imageAssetId, remap: stagedAssets.assetIdRemap)
            if copy.labelMode == .image && copy.imageAssetId == nil {
                copy.labelMode = .text
            }
            remapImportedVaultAssets(in: &copy, remap: stagedAssets.assetIdRemap)
            CardBehaviorRegistry.remapCardReferences(in: &copy, using: cardIdMap)
            importedCards.append(copy)
        }

        for importedZone in envelope.zones {
            var zCopy = importedZone
            zCopy.id = UUID()
            zCopy.profileId = activeProfileId
            zCopy.minimizedCardIds = importedZone.minimizedCardIds.compactMap { cardIdMap[$0] }
            zonesById[zCopy.id] = zCopy
            zoneIdsByProfile[activeProfileId, default: []].insert(zCopy.id)
            let profileSynced = profileSyncMeta[activeProfileId]?.syncEnabled ?? true
            zoneSyncMeta[zCopy.id] = SyncEntityMeta(syncEnabled: profileSynced, serverRev: 0)
            dirtyZoneIds.insert(zCopy.id)
            enqueueZoneUpsertIfSynced(zCopy)
        }

        for card in importedCards {
            cardsById[card.id] = card
            cardIdsByProfile[activeProfileId, default: []].insert(card.id)
            let profileSynced = profileSyncMeta[activeProfileId]?.syncEnabled ?? true
            cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: profileSynced, serverRev: 0)
            dirtyCardIds.insert(card.id)
            enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
            addBacklinks(from: card)
        }
        backlinkVersion += 1
        searchIndexByProfile.removeValue(forKey: activeProfileId)

        let themeMerge = mergeImportedCustomThemes(envelope: envelope, options: options)
        if options.applyImportedActiveTheme {
            let onlyImportedCustomThemeId = themeMerge.importedCount == 1 ? themeMerge.themeIdRemap.values.first : nil
            let targetTheme = resolvedImportedProfileTheme(
                importedProfileTheme: envelope.profiles.first?.themeSettings,
                envelopeAppearance: envelope.appearance,
                onlyImportedCustomThemeId: onlyImportedCustomThemeId,
                themeIdRemap: themeMerge.themeIdRemap,
                applyImportedTheme: true
            )
            if let activeIdx = profiles.firstIndex(where: { $0.id == activeProfileId }) {
                profiles[activeIdx].themeSettings = targetTheme
                dirtyProfileIds.insert(activeProfileId)
                enqueueWorkspaceUpsertIfSynced(profiles[activeIdx], changedFields: ["themeSettings"])
            }
            if let appearance = envelope.appearance {
                settings.appearancePreference = appearance.appearancePreference
                dirtyPortableSettingsFlag = true
                if syncMetadata.syncActiveAppearance {
                    enqueuePreferencesUpsertIfSynced()
                }
                onAppearanceChanged?(settings.appearancePreference)
            }
        }
        rebuildActiveProfileCaches()
        markDirtyAndCommitAsync(portable: true, local: false)

        return ImportCommitResult(
            importedProfileCount: 0,
            importedCardCount: importedCards.count,
            importedImageCount: stagedAssets.importedCount,
            skippedImageCount: stagedAssets.skippedCount + skippedInvalidAssetCount,
            importedThemeCount: themeMerge.importedCount,
            firstImportedProfileId: activeProfileId
        )
    }

    private func commitReplaceWorkspace(
        envelope: SummonExportEnvelope,
        skippedInvalidAssetCount: Int,
        options: ImportOptions,
        stagedAssets: StagedImportAssets,
        preImportBackupAlreadySaved: Bool
    ) throws -> ImportCommitResult {
        // Safety gate: write summon.pre-import.sqlite BEFORE mutating any live workspace state
        // (skipped only when the caller already completed the backup off-main-actor).
        if !preImportBackupAlreadySaved {
            do {
                try persistence.writePreImportBackup()
            } catch {
                throw WorkspaceExchangeError.preImportBackupFailed(error.localizedDescription)
            }
        }

        cancelPendingCopy()
        clearTransientStateForOverview()
        cleanupRemovedCards(Set(cardsById.keys))
        terminalManager.terminateAllSessions()
        browserManager.closeAllSessions()
        invalidateProfileBindingCache()

        let previousProfiles = profiles
        let previousActiveTheme = activeThemeSettings
        let previousZones = Array(zonesById.values)
        let previousCards = Array(cardsById.values)
        let previousCustomThemeIds = settings.customThemes.map(\.id)

        let sortedProfiles = envelope.profiles.sorted { $0.creationOrder < $1.creationOrder }
        var replacedZonesById: [UUID: SpatialZone] = [:]
        var replacedCardsById: [UUID: Card] = [:]
        replacedCardsById.reserveCapacity(envelope.cards.count)
        let validProfileIds = Set(sortedProfiles.map(\.id))

        for importedZone in envelope.zones where validProfileIds.contains(importedZone.profileId) {
            replacedZonesById[importedZone.id] = importedZone
        }
        for imported in envelope.cards where validProfileIds.contains(imported.profileId) {
            var copy = imported
            copy.imageAssetId = resolvedImportedAssetId(copy.imageAssetId, remap: stagedAssets.assetIdRemap)
            if copy.labelMode == .image && copy.imageAssetId == nil {
                copy.labelMode = .text
            }
            remapImportedVaultAssets(in: &copy, remap: stagedAssets.assetIdRemap)
            replacedCardsById[copy.id] = copy
        }

        // Enqueue cloud deletes for removed synced entities while old sync metadata still holds serverRev.
        let survivingCardIds = Set(replacedCardsById.keys)
        let survivingZoneIds = Set(replacedZonesById.keys)
        for oldCard in previousCards where !survivingCardIds.contains(oldCard.id) {
            enqueueCardDeleteIfSynced(card: oldCard)
        }
        for oldZone in previousZones where !survivingZoneIds.contains(oldZone.id) {
            enqueueZoneDeleteIfSynced(zone: oldZone)
        }
        for oldProfile in previousProfiles where !validProfileIds.contains(oldProfile.id) {
            enqueueWorkspaceDeleteIfSynced(profileId: oldProfile.id)
        }

        profiles = sortedProfiles
        zonesById = replacedZonesById
        cardsById = replacedCardsById

        // Rebuild entity sync metadata (preserving serverRev for matching UUIDs) and enqueue replaced workspace upserts.
        var nextProfileSyncMeta: [UUID: SyncEntityMeta] = [:]
        for profile in sortedProfiles {
            nextProfileSyncMeta[profile.id] = profileSyncMeta[profile.id] ?? SyncEntityMeta(syncEnabled: true, serverRev: 0)
        }
        profileSyncMeta = nextProfileSyncMeta

        var nextZoneSyncMeta: [UUID: SyncEntityMeta] = [:]
        for zoneId in replacedZonesById.keys {
            nextZoneSyncMeta[zoneId] = zoneSyncMeta[zoneId] ?? SyncEntityMeta(syncEnabled: true, serverRev: 0)
        }
        zoneSyncMeta = nextZoneSyncMeta

        var nextCardSyncMeta: [UUID: SyncEntityMeta] = [:]
        for cardId in replacedCardsById.keys {
            nextCardSyncMeta[cardId] = cardSyncMeta[cardId] ?? SyncEntityMeta(syncEnabled: true, serverRev: 0)
        }
        cardSyncMeta = nextCardSyncMeta

        // Apply portable appearance settings while strictly preserving machine-local preferences
        var importedThemeCount = 0
        if let appearance = envelope.appearance {
            var updatedAppearance = appearance
            if options.importCustomThemes {
                let mergedCustomThemes = envelope.customThemes.isEmpty ? appearance.customThemes : envelope.customThemes
                updatedAppearance.customThemes = mergedCustomThemes
                importedThemeCount = mergedCustomThemes.count
            } else {
                updatedAppearance.customThemes = settings.customThemes
            }
            if !options.applyImportedActiveTheme {
                updatedAppearance.themeId = settings.themeId
                updatedAppearance.appearancePreference = settings.appearancePreference
                updatedAppearance.surfaceEffect = settings.surfaceEffect
                updatedAppearance.backdropTintLight = settings.backdropTintLight
                updatedAppearance.backdropTintDark = settings.backdropTintDark
                updatedAppearance.backdropBlurStyle = settings.backdropBlurStyle
                updatedAppearance.backdropBlurIntensity = settings.backdropBlurIntensity
                updatedAppearance.runningGlowColorHex = settings.runningGlowColorHex
                updatedAppearance.themeOverrides = settings.themeOverrides
                updatedAppearance.hasUnsavedThemeEdits = settings.hasUnsavedThemeEdits
            } else if !updatedAppearance.customThemes.contains(where: { $0.id == updatedAppearance.themeId }) {
                updatedAppearance.themeId = ThemeCatalog.theme(id: updatedAppearance.themeId).id
            }
            settings = updatedAppearance.applying(to: settings)
        } else if options.importCustomThemes && !envelope.customThemes.isEmpty {
            settings.customThemes = envelope.customThemes
            importedThemeCount = envelope.customThemes.count
        }

        // Resolve per-profile theme settings on each replaced profile after custom themes are finalized.
        for idx in profiles.indices {
            if options.applyImportedActiveTheme {
                profiles[idx].themeSettings = resolvedImportedProfileTheme(
                    importedProfileTheme: profiles[idx].themeSettings,
                    envelopeAppearance: envelope.appearance,
                    onlyImportedCustomThemeId: nil,
                    themeIdRemap: [:],
                    applyImportedTheme: true
                )
            } else {
                profiles[idx].themeSettings = previousActiveTheme
            }
        }

        let survivingThemeIds = Set(settings.customThemes.map(\.id))
        for oldThemeId in previousCustomThemeIds where !survivingThemeIds.contains(oldThemeId) {
            enqueueCustomThemeDeleteIfSignedIn(themeId: oldThemeId)
        }
        var nextCustomThemeSyncMeta: [String: SyncEntityMeta] = [:]
        for theme in settings.customThemes {
            nextCustomThemeSyncMeta[theme.id] = customThemeSyncMeta[theme.id] ?? SyncEntityMeta(syncEnabled: true, serverRev: 0)
        }
        customThemeSyncMeta = nextCustomThemeSyncMeta

        for profile in profiles {
            enqueueWorkspaceUpsertIfSynced(profile, changedFields: ["name", "creationOrder", "masterListFrame", "appBindings", "themeSettings"])
        }
        for zone in replacedZonesById.values {
            enqueueZoneUpsertIfSynced(zone)
        }
        for card in replacedCardsById.values {
            enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
        }
        if options.importCustomThemes {
            for theme in settings.customThemes {
                enqueueCustomThemeUpsertIfSignedIn(theme)
            }
        }
        if options.applyImportedActiveTheme && syncMetadata.syncActiveAppearance {
            enqueuePreferencesUpsertIfSynced()
        }

        // Preserve machine-local preferences, pruning only card overrides & drafts for removed cards
        localCardOverrides = localCardOverrides.filter { survivingCardIds.contains($0.key) }
        draftsByCardId = draftsByCardId.filter { survivingCardIds.contains($0.key) }

        let oldestProfileId = sortedProfiles[0].id
        activeProfileId = oldestProfileId
        settings.lastSelectedProfileId = oldestProfileId

        searchIndexByProfile.removeAll(keepingCapacity: true)
        creationCounterByProfile.removeAll(keepingCapacity: true)
        rebuildAllDerivedIndexes()
        rebuildActiveProfileCaches()

        needsFullPortableReplace = true
        needsFullLocalReplace = true
        markPortableDirtyOnly()
        markLocalDirtyOnly()
        _ = flushPendingSave()
        pruneUnreferencedImageAssets()
        onAppearanceChanged?(settings.appearancePreference)

        return ImportCommitResult(
            importedProfileCount: sortedProfiles.count,
            importedCardCount: cardsById.count,
            importedImageCount: stagedAssets.importedCount,
            skippedImageCount: stagedAssets.skippedCount + skippedInvalidAssetCount,
            importedThemeCount: importedThemeCount,
            firstImportedProfileId: oldestProfileId
        )
    }

    private func mergeImportedCustomThemes(
        envelope: SummonExportEnvelope,
        options: ImportOptions
    ) -> (themeIdRemap: [String: String], importedCount: Int) {
        var themeIdRemap: [String: String] = [:]
        var importedCount = 0

        if options.importCustomThemes && !envelope.customThemes.isEmpty {
            var existingNamesLower = Set(settings.customThemes.map {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            })
            for theme in envelope.customThemes {
                let newId = "custom-\(UUID().uuidString)"
                themeIdRemap[theme.id] = newId
                let finalName = Self.uniqueDisambiguatedName(theme.name, existingLowercased: &existingNamesLower)
                let copy = CustomTheme(
                    id: newId,
                    name: finalName,
                    baseThemeId: theme.baseThemeId,
                    surfaceEffect: theme.surfaceEffect,
                    backdropBlurStyle: theme.backdropBlurStyle,
                    backdropBlurIntensity: theme.backdropBlurIntensity,
                    backdropTintLight: theme.backdropTintLight,
                    backdropTintDark: theme.backdropTintDark,
                    runningGlowColorHex: theme.runningGlowColorHex,
                    overrides: theme.overrides,
                    createdAt: theme.createdAt,
                    updatedAt: Date()
                )
                settings.customThemes.append(copy)
                customThemeSyncMeta[copy.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
                dirtyCustomThemeIds.insert(copy.id)
                enqueueCustomThemeUpsertIfSignedIn(copy)
                importedCount += 1
            }
        }

        return (themeIdRemap, importedCount)
    }

    private func resolvedImportedProfileTheme(
        importedProfileTheme: ProfileThemeSettings?,
        envelopeAppearance: PortableSettings?,
        onlyImportedCustomThemeId: String?,
        themeIdRemap: [String: String],
        applyImportedTheme: Bool
    ) -> ProfileThemeSettings {
        guard applyImportedTheme else {
            return .defaultSettings()
        }
        var candidate: ProfileThemeSettings
        if let importedProfileTheme {
            candidate = importedProfileTheme
        } else if let envelopeAppearance {
            candidate = ProfileThemeSettings(from: envelopeAppearance)
        } else if let onlyId = onlyImportedCustomThemeId,
                  let matchedCustom = settings.customThemes.first(where: { $0.id == onlyId }) {
            return ProfileThemeSettings(from: matchedCustom)
        } else {
            return .defaultSettings()
        }

        let remappedId = themeIdRemap[candidate.themeId] ?? candidate.themeId
        if let matchedCustom = settings.customThemes.first(where: { $0.id == remappedId }) {
            candidate.themeId = matchedCustom.id
            if !candidate.hasUnsavedThemeEdits {
                return ProfileThemeSettings(from: matchedCustom)
            }
            return candidate
        }
        candidate.themeId = ThemeCatalog.theme(id: remappedId).id
        return candidate
    }

    private func resolvedImportedAssetId(_ original: String?, remap: [String: String]) -> String? {
        guard let original, ImageAssetStore.isValidAssetId(original) else { return nil }
        if let mapped = remap[original] {
            return mapped
        }
        return imageStore.assetExists(original) ? original : nil
    }

    private func remapImportedVaultAssets(in card: inout Card, remap: [String: String]) {
        guard card.cardType == .fileBoard, var payload = card.typePayload.fileBoardPayload else { return }
        var changed = false
        for i in payload.items.indices where payload.items[i].mode == .managed {
            guard let oldSha = payload.items[i].assetSha256 else { continue }
            if let mapped = remap[oldSha], mapped != oldSha {
                payload.items[i].assetSha256 = mapped
                changed = true
            }
        }
        if changed {
            card.typePayload = .fileBoard(payload)
        }
    }

    private static func uniqueDisambiguatedName(_ base: String, existingLowercased: inout Set<String>) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateBase = trimmed.isEmpty ? "Imported" : trimmed
        if existingLowercased.insert(candidateBase.lowercased()).inserted {
            return candidateBase
        }
        let firstImported = "\(candidateBase) (Imported)"
        if existingLowercased.insert(firstImported.lowercased()).inserted {
            return firstImported
        }
        var n = 2
        while true {
            let numbered = "\(candidateBase) (Imported \(n))"
            if existingLowercased.insert(numbered.lowercased()).inserted {
                return numbered
            }
            n += 1
        }
    }

    // MARK: - Persistence Scheduling (Independent Portable/Local Dirty Flags + Synchronous Quit Flush §7.2, STO03)

    public func retrySave() {
        flushPendingSave()
    }

    internal func markPortableDirtyOnly() {
        hasUnsavedChanges = true
        latestPortableGeneration &+= 1
    }

    internal func markLocalDirtyOnly() {
        hasUnsavedChanges = true
        latestLocalGeneration &+= 1
    }

    public func markDirtyAndScheduleSave(portable: Bool = true, local: Bool = false) {
        if portable { latestPortableGeneration &+= 1 }
        if local {
            latestLocalGeneration &+= 1
            dirtyLocalDeviceStateFlag = true
        }
        guard portable || local else { return }
        hasUnsavedChanges = true
        pendingSaveTask?.cancel()
        let debounce = autosaveDebounceNanoseconds
        pendingSaveTask = Task { @MainActor [weak self] in
            if debounce > 0 {
                try? await Task.sleep(nanoseconds: debounce)
            }
            guard let self, !Task.isCancelled else { return }
            self.enqueueBackgroundSave()
        }
    }

    internal func markDirtyAndCommitAsync(portable: Bool = true, local: Bool = false) {
        if portable { latestPortableGeneration &+= 1 }
        if local {
            latestLocalGeneration &+= 1
            dirtyLocalDeviceStateFlag = true
        }
        guard portable || local else { return }
        hasUnsavedChanges = true
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        enqueueBackgroundSave()
    }

    internal func commitPendingSaveAsyncIfDirty() {
        let hasPendingColdRecords = !pendingRevisions.isEmpty
            || !pendingTrashItems.isEmpty
            || !pendingDeletedTrashIds.isEmpty
            || !pendingOutboxRecords.isEmpty
            || !pendingActivities.isEmpty
        guard hasUnsavedChanges || hasPendingColdRecords || persistenceError != nil else { return }
        if hasPendingColdRecords {
            latestPortableGeneration &+= 1
        }
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        enqueueBackgroundSave()
    }

    internal func makeCurrentPortableSnapshot() -> PortableStoreSnapshot {
        PortableStoreSnapshot(
            schemaVersion: CanvasStoreSnapshot.currentSchemaVersion,
            profiles: profiles,
            zones: Array(zonesById.values),
            cards: Array(cardsById.values),
            settings: PortableSettings(from: settings)
        )
    }

    internal func makeCurrentLocalSettings() -> LocalDeviceSettings {
        LocalDeviceSettings(
            schemaVersion: LocalDeviceSettings.currentSchemaVersion,
            shortcutsByOS: ShortcutsByOS(
                macos: settings.shortcut,
                windows: preservedWindowsShortcut
            ),
            launchAtLogin: settings.launchAtLogin,
            showInDockOrTaskbar: settings.showInDock,
            autoPasteEnabled: settings.autoPasteEnabled,
            defaultTerminalShell: preservedDefaultTerminalShell,
            terminalCtrlCCopiesWhenSelected: preservedTerminalCtrlCCopiesWhenSelected,
            lastSelectedProfileId: settings.lastSelectedProfileId ?? activeProfileId,
            holdToPeekEnabled: settings.holdToPeekEnabled,
            holdToPeekMs: settings.holdToPeekMs,
            peekShortcutsByOS: ShortcutsByOS(
                macos: settings.peekShortcut,
                windows: preservedPeekWindowsShortcut
            ),
            autoSwitchProfiles: settings.autoSwitchProfiles,
            restorePinsOnLaunch: settings.restorePinsOnLaunch,
            customCLIAgents: customCLIAgents,
            hasCompletedOnboarding: settings.hasCompletedOnboarding,
            developerMode: settings.developerMode,
            cardLocalOverrides: LocalDeviceSettings.encodedCardOverrides(localCardOverrides),
            drafts: Array(draftsByCardId.values)
        )
    }

    private func enqueueBackgroundSave() {
        let targetPortableGen = latestPortableGeneration
        let targetLocalGen = latestLocalGeneration
        let needPortable = targetPortableGen > persistedPortableGeneration
        let needLocal = targetLocalGen > persistedLocalGeneration
        let batch = drainGranularSQLiteWriteBatch(needPortable: needPortable, needLocal: needLocal)
        guard !batch.isEmpty else {
            hasUnsavedChanges = false
            isSaving = false
            if pendingPruneAfterCommit {
                pendingPruneAfterCommit = false
                executePruneUnreferencedImageAssetsNow()
            }
            return
        }

        isSaving = true
        let hadOutbox = !batch.enqueueOutbox.isEmpty

        persistence.commitBatchAsync(batch) { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success:
                    if needPortable && targetPortableGen > self.persistedPortableGeneration {
                        self.persistedPortableGeneration = targetPortableGen
                    }
                    if needLocal && targetLocalGen > self.persistedLocalGeneration {
                        self.persistedLocalGeneration = targetLocalGen
                    }
                    let allCaughtUp = self.persistedPortableGeneration >= self.latestPortableGeneration
                        && self.persistedLocalGeneration >= self.latestLocalGeneration
                        && !self.needsFullPortableReplace
                        && !self.needsFullLocalReplace
                    if allCaughtUp {
                        self.hasUnsavedChanges = false
                        self.persistenceError = nil
                        self.isSaving = false
                        self.onPersistenceHealthChanged?(true)
                        if self.pendingPruneAfterCommit && self.pendingSaveTask == nil {
                            self.pendingPruneAfterCommit = false
                            self.executePruneUnreferencedImageAssetsNow()
                        }
                    }
                    if hadOutbox {
                        self.syncCoordinator.scheduleDebouncedPush()
                    }
                case .failure(let error):
                    // Preserve full-replace fallback AND failed cold/outbox queues so retries never drop data,
                    // and bump generations so any already-in-flight subsequent batch cannot erroneously clear `hasUnsavedChanges`.
                    self.requeueFailedBatchQueues(batch)
                    self.needsFullPortableReplace = true
                    self.needsFullLocalReplace = true
                    self.latestPortableGeneration &+= 1
                    self.latestLocalGeneration &+= 1
                    self.isSaving = false
                    self.hasUnsavedChanges = true
                    self.persistenceError = error.localizedDescription
                    self.errorBanner = "Unsaved changes: \(error.localizedDescription)"
                    self.onPersistenceHealthChanged?(false)
                }
            }
        }
    }

    /// Synchronous blocking save flush used on orderly Quit, Retry Save, Replace Workspace import, and persistence tests.
    @discardableResult
    public func flushPendingSave(checkpointForQuit: Bool = false) -> Bool {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil

        if checkpointForQuit {
            sealActiveEditingRevisionIfNeeded()
        }

        let targetPortableGen = latestPortableGeneration
        let targetLocalGen = latestLocalGeneration
        let needPortable = targetPortableGen > persistedPortableGeneration
        let needLocal = targetLocalGen > persistedLocalGeneration
        let batch = drainGranularSQLiteWriteBatch(needPortable: needPortable || persistenceError != nil, needLocal: needLocal || persistenceError != nil)

        guard !batch.isEmpty else {
            persistence.drainPendingWrites(checkpoint: checkpointForQuit)
            return true
        }

        isSaving = true
        defer { isSaving = false }

        do {
            try persistence.commitBatch(batch)
            if checkpointForQuit {
                persistence.drainPendingWrites(checkpoint: true)
            }
            if needPortable { persistedPortableGeneration = targetPortableGen }
            if needLocal { persistedLocalGeneration = targetLocalGen }
            hasUnsavedChanges = false
            persistenceError = nil
            onPersistenceHealthChanged?(true)
            if pendingPruneAfterCommit {
                pendingPruneAfterCommit = false
                executePruneUnreferencedImageAssetsNow()
            }
            return true
        } catch {
            requeueFailedBatchQueues(batch)
            needsFullPortableReplace = true
            needsFullLocalReplace = true
            hasUnsavedChanges = true
            persistenceError = error.localizedDescription
            errorBanner = "Unsaved changes: \(error.localizedDescription)"
            onPersistenceHealthChanged?(false)
            return false
        }
    }

    // MARK: - Private O(1) Mutation & Index Maintenance

    internal func mutateCard(_ cardId: UUID, _ mutation: (inout Card) -> Void) {
        guard let previous = cardsById[cardId] else { return }
        var updated = previous
        mutation(&updated)
        updated.updatedAt = Date()
        cardsById[cardId] = updated

        let changedFields = detectChangedCardFieldGroups(from: previous, to: updated)
        if !changedFields.isEmpty {
            dirtyCardIds.insert(cardId)
            deletedCardIds.remove(cardId)
            recordCardFieldTimestampsAndSync(updated, changedFields: changedFields)
        }

        // Incrementally maintain derived backlink index if any outgoing references changed
        if previous.allOutgoingReferencedCardIds != updated.allOutgoingReferencedCardIds {
            removeBacklinks(from: previous)
            addBacklinks(from: updated)
            backlinkVersion += 1
        }

        let titleChanged = previous.title != updated.title
        if titleChanged {
            let short = updated.displayShortTitle
            if nonObservedShortTitlesById[cardId] != short {
                nonObservedShortTitlesById[cardId] = short
                cardTitleRevision += 1
            }
        }
        let visibilityChanged = previous.isDedicatedVisible != updated.isDedicatedVisible
        let zChanged = previous.zIndex != updated.zIndex
        let frameChanged = previous.frame != updated.frame
        let searchFieldsChanged = titleChanged
            || previous.cardDescription != updated.cardDescription
            || previous.segments != updated.segments
            || previous.typePayload != updated.typePayload
            || previous.terminalCommand != updated.terminalCommand
            || previous.terminalDirectory != updated.terminalDirectory
            || previous.browserURL != updated.browserURL

        if updated.profileId == activeProfileId {
            if titleChanged || visibilityChanged || zChanged {
                rebuildActiveProfileCaches()
                if titleChanged {
                    searchIndexByProfile.removeValue(forKey: activeProfileId)
                }
            } else {
                // O(log N) binary-search in-place cache update keeps typing & drag commits instant at 3,000+ cards
                if let sortedIdx = Self.sortedIndex(of: previous, in: activeProfileCardsSorted, orderedBefore: Card.compareByTitleAndID) {
                    activeProfileCardsSorted[sortedIdx] = updated
                    if searchFieldsChanged, var cached = searchIndexByProfile[activeProfileId],
                       sortedIdx < cached.count, cached[sortedIdx].card.id == cardId {
                        cached[sortedIdx] = IndexedCardSearchEntry(card: updated)
                        searchIndexByProfile[activeProfileId] = cached
                    } else if searchFieldsChanged {
                        searchIndexByProfile.removeValue(forKey: activeProfileId)
                    }
                }
                if previous.isDedicatedVisible,
                   let dedIdx = Self.sortedIndex(of: previous, in: activeDedicatedCardsOrdered, orderedBefore: Self.compareByZIndexAndID) {
                    activeDedicatedCardsOrdered[dedIdx] = updated
                }
                if updated.cardType == .browser,
                   let browserIdx = Self.sortedIndex(of: previous, in: activeBrowserCards, orderedBefore: Card.compareByTitleAndID) {
                    activeBrowserCards[browserIdx] = updated
                }
                if frameChanged && !activeZonesOrdered.isEmpty {
                    activeZoneMemberCardIdsByZoneId = SpatialZoneContainment.membershipMap(
                        zones: activeZonesOrdered,
                        cards: activeProfileCardsSorted
                    )
                }
            }
        } else if searchFieldsChanged {
            searchIndexByProfile.removeValue(forKey: updated.profileId)
        }

        markDirtyAndScheduleSave()
    }

    internal func rebuildAllDerivedIndexes() {
        cardIdsByProfile.removeAll(keepingCapacity: true)
        zoneIdsByProfile.removeAll(keepingCapacity: true)
        for profile in profiles {
            cardIdsByProfile[profile.id] = []
            zoneIdsByProfile[profile.id] = []
        }
        for zone in zonesById.values {
            zoneIdsByProfile[zone.profileId, default: []].insert(zone.id)
        }
        backlinksByTarget.removeAll(keepingCapacity: true)
        var nextShortTitles: [UUID: String] = [:]
        nextShortTitles.reserveCapacity(cardsById.count)
        for card in cardsById.values {
            cardIdsByProfile[card.profileId, default: []].insert(card.id)
            nextShortTitles[card.id] = card.displayShortTitle
            addBacklinks(from: card)
        }
        if nonObservedShortTitlesById != nextShortTitles {
            nonObservedShortTitlesById = nextShortTitles
            cardTitleRevision += 1
        }
        syncProfileNameCache()
        backlinkVersion += 1
    }

    /// O(1) short-title lookup for canvas card previews (`@Card`, Macro steps, Checklist links).
    /// Subscribes callers only to `cardTitleRevision` instead of the full `cardsById` map.
    public func cachedCardShortTitle(for cardId: UUID) -> String? {
        _ = cardTitleRevision
        return nonObservedShortTitlesById[cardId]
    }

    /// O(1) profile name lookup for Macro step previews without observing `profiles`.
    public func cachedProfileName(for profileId: UUID) -> String? {
        _ = profileNameRevision
        return nonObservedProfileNamesById[profileId]
    }

    internal func syncProfileNameCache() {
        var nextNames: [UUID: String] = [:]
        nextNames.reserveCapacity(profiles.count)
        for profile in profiles {
            nextNames[profile.id] = profile.name
        }
        if nonObservedProfileNamesById != nextNames {
            nonObservedProfileNamesById = nextNames
            profileNameRevision += 1
        }
    }

    internal func addBacklinks(from parent: Card) {
        var counts: [UUID: Int] = [:]
        for targetId in parent.allOutgoingReferencedCardIds {
            counts[targetId, default: 0] += 1
        }
        for (targetId, count) in counts {
            backlinksByTarget[targetId, default: [:]][parent.id] = count
        }
    }

    internal func removeBacklinks(from parent: Card) {
        var seen = Set<UUID>()
        for targetId in parent.allOutgoingReferencedCardIds where seen.insert(targetId).inserted {
            backlinksByTarget[targetId]?.removeValue(forKey: parent.id)
            if backlinksByTarget[targetId]?.isEmpty == true {
                backlinksByTarget.removeValue(forKey: targetId)
            }
        }
    }

    private static func compareByZIndexAndID(_ lhs: Card, _ rhs: Card) -> Bool {
        if lhs.zIndex != rhs.zIndex {
            return lhs.zIndex < rhs.zIndex
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    /// O(log N) lookup in a strictly totally ordered `[Card]` cache, falling back safely to linear scan if ever unsorted.
    private static func sortedIndex(
        of target: Card,
        in array: [Card],
        orderedBefore: (Card, Card) -> Bool
    ) -> Int? {
        var low = 0
        var high = array.count
        while low < high {
            let mid = low + (high - low) / 2
            let candidate = array[mid]
            if candidate.id == target.id {
                return mid
            }
            if orderedBefore(candidate, target) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return array.firstIndex(where: { $0.id == target.id })
    }

    internal func rebuildActiveProfileCaches() {
        let ids = cardIdsByProfile[activeProfileId] ?? []
        var profileCards: [Card] = []
        profileCards.reserveCapacity(ids.count)
        var maxZ = 0
        var titleCacheChanged = false
        for id in ids {
            if let card = cardsById[id] {
                profileCards.append(card)
                let short = card.displayShortTitle
                if nonObservedShortTitlesById[id] != short {
                    nonObservedShortTitlesById[id] = short
                    titleCacheChanged = true
                }
                if card.zIndex > maxZ { maxZ = card.zIndex }
            }
        }
        if titleCacheChanged {
            cardTitleRevision += 1
        }
        syncProfileNameCache()
        activeMaxZIndex = maxZ
        let sortedByTitle = profileCards.sorted(by: Card.compareByTitleAndID)
        activeProfileCardsSorted = sortedByTitle
        activeBrowserCards = sortedByTitle.filter { $0.cardType == .browser }
        let zIds = zoneIdsByProfile[activeProfileId] ?? []
        activeZonesOrdered = zIds.compactMap { zonesById[$0] }.sorted { lhs, rhs in
            if lhs.zIndex != rhs.zIndex { return lhs.zIndex < rhs.zIndex }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        // Hide cards currently tucked inside minimized Spatial Zones from the canvas layer
        // (they remain 100% accessible in Master List, Search & Quick-Jump!)
        var hiddenByMinimizedZones = Set<UUID>()
        for zone in activeZonesOrdered where zone.isMinimized {
            hiddenByMinimizedZones.formUnion(zone.minimizedCardIds)
        }

        // Precompute zone membership once per active-profile rebuild in O(Z log Z + C·Z)
        // so SwiftUI zone/card `body` lookups are O(1) on every frame.
        activeZoneMemberCardIdsByZoneId = SpatialZoneContainment.membershipMap(
            zones: activeZonesOrdered,
            cards: activeProfileCardsSorted
        )

        activeDedicatedCardsOrdered = profileCards
            .filter { $0.isDedicatedVisible && !hiddenByMinimizedZones.contains($0.id) }
            .sorted(by: Self.compareByZIndexAndID)
    }

    /// Temporarily pins managed vault asset SHAs against disk pruning while an in-card Undo toast is active.
    public func protectAssetsForUndo(_ items: [FileBoardItem]) {
        for item in items where item.mode == .managed {
            if let sha = item.assetSha256, ImageAssetStore.isValidAssetId(sha) {
                undoProtectedAssetIds.insert(sha)
            }
        }
    }

    /// Releases previously undo-protected vault asset SHAs and triggers a deferred prune check.
    public func releaseUndoProtectedAssets(for items: [FileBoardItem]) {
        var removedAny = false
        for item in items where item.mode == .managed {
            if let sha = item.assetSha256, undoProtectedAssetIds.remove(sha) != nil {
                removedAny = true
            }
        }
        if removedAny {
            pruneUnreferencedImageAssets()
        }
    }

    /// Prunes unused PNG and Managed Vault files off `@MainActor` keeping the union of committed SQLite refs
    /// (`cards` ∪ `card_revisions` ∪ `trash_items` ∪ `sync_outbox`), active undo-protected assets, and unflushed refs.
    /// Defers until pending SQLite commits finish so pruning never races with the 250 ms save debounce.
    internal func pruneUnreferencedImageAssets() {
        if hasUnsavedChanges || isSaving || pendingSaveTask != nil {
            pendingPruneAfterCommit = true
            return
        }
        executePruneUnreferencedImageAssetsNow()
    }

    private func executePruneUnreferencedImageAssetsNow() {
        var protectedIds = undoProtectedAssetIds
        for card in cardsById.values {
            protectedIds.formUnion(CardBehaviorRegistry.referencedAssetIds(in: card))
        }
        for rev in pendingRevisions {
            if let assetId = rev.snapshot.imageAssetId {
                protectedIds.insert(assetId)
            }
            if let vaultPayload = rev.snapshot.typePayload.fileBoardPayload {
                for item in vaultPayload.items where item.mode == .managed {
                    if let sha = item.assetSha256, ImageAssetStore.isValidAssetId(sha) {
                        protectedIds.insert(sha)
                    }
                }
            }
        }
        for trash in pendingTrashItems where trash.snapshotJSON.contains("imageAssetId") || trash.snapshotJSON.contains("assetSha256") {
            SummonSQLiteStore.extractValidAssetIds(fromJSONString: trash.snapshotJSON, into: &protectedIds)
        }
        persistence.pruneUnreferencedAssetsAsync(in: imageStore, extraProtectedIds: protectedIds)
    }
}
