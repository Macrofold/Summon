import Foundation
import CoreGraphics

// MARK: - Reference Options & Placeholder Presets (`EXP00` / `EXP01`)

public enum ChecklistOutputSeparator: String, Codable, CaseIterable, Hashable, Sendable {
    case doubleNewline = "double_newline"
    case singleNewline = "single_newline"
    case markdownBullets = "markdown_bullets"

    public var displayName: String {
        switch self {
        case .doubleNewline: return "Double Newline"
        case .singleNewline: return "Single Newline"
        case .markdownBullets: return "Markdown Bullets"
        }
    }
}

/// Optional per-occurrence configuration attached to an inline `@Card` chip inside Snippet or AI Task editors.
public struct CardReferenceOptions: Codable, Equatable, Hashable, Sendable {
    /// Output formatting when targeting a `checklist` card.
    public var checklistSeparator: ChecklistOutputSeparator?
    /// Number of trailing ANSI-stripped lines when targeting a `terminal` card (default 50, clamped 1...500).
    public var terminalLineCount: Int?
    /// Wraps `@Terminal` output in triple-backtick code fences when `true` (default `true`).
    public var wrapInCodeFence: Bool?
    /// Permits empty `@Terminal` / `@AITask` output without raising an empty-resolution notice.
    public var allowEmpty: Bool?
    /// When triggered inside a Macro, runs an `ai_task` target first if no cached final output exists.
    public var autoRunIfNoResult: Bool?

    public init(
        checklistSeparator: ChecklistOutputSeparator? = nil,
        terminalLineCount: Int? = nil,
        wrapInCodeFence: Bool? = nil,
        allowEmpty: Bool? = nil,
        autoRunIfNoResult: Bool? = nil
    ) {
        self.checklistSeparator = checklistSeparator
        self.terminalLineCount = terminalLineCount.map { max(1, min(500, $0)) }
        self.wrapInCodeFence = wrapInCodeFence
        self.allowEmpty = allowEmpty
        self.autoRunIfNoResult = autoRunIfNoResult
    }

    public var isEmpty: Bool {
        checklistSeparator == nil &&
        terminalLineCount == nil &&
        wrapInCodeFence == nil &&
        allowEmpty == nil &&
        autoRunIfNoResult == nil
    }
}

/// Named placeholder preset stored portably on a card (`presets_json` / `.summon.json`).
public struct CardPlaceholderPreset: Identifiable, Codable, Equatable, Hashable, Sendable {
    public static let maxPresetsPerCard = 25

    public var id: UUID
    public var name: String
    /// Keyed by canonical case-insensitive trimmed placeholder key -> value string.
    public var values: [String: String]
    public var isDefaultPreset: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        values: [String: String] = [:],
        isDefaultPreset: Bool = false
    ) {
        self.id = id
        self.name = name
        self.values = values
        self.isDefaultPreset = isDefaultPreset
    }
}

// MARK: - Polymorphic Card Payloads (`type_payload_json`, 7 New MVP Card Types)

public struct ChecklistItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var text: String
    public var isChecked: Bool
    public var defaultChecked: Bool
    public var linkedCardId: UUID?
    public var updatedAtMs: Int64

    public init(
        id: UUID = UUID(),
        text: String,
        isChecked: Bool = false,
        defaultChecked: Bool = false,
        linkedCardId: UUID? = nil,
        updatedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.text = text
        self.isChecked = isChecked
        self.defaultChecked = defaultChecked
        self.linkedCardId = linkedCardId
        self.updatedAtMs = updatedAtMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        self.isChecked = try c.decodeIfPresent(Bool.self, forKey: .isChecked) ?? false
        self.defaultChecked = try c.decodeIfPresent(Bool.self, forKey: .defaultChecked) ?? false
        self.linkedCardId = try c.decodeIfPresent(UUID.self, forKey: .linkedCardId)
        self.updatedAtMs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtMs) ?? Int64(Date().timeIntervalSince1970 * 1000)
    }
}

public struct ChecklistPayload: Codable, Equatable, Hashable, Sendable {
    public static let maxItems = 200

    public var items: [ChecklistItem]
    public var outputSeparator: ChecklistOutputSeparator

    public init(
        items: [ChecklistItem] = [],
        outputSeparator: ChecklistOutputSeparator = .doubleNewline
    ) {
        self.items = Array(items.prefix(Self.maxItems))
        self.outputSeparator = outputSeparator
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedItems = try c.decodeIfPresent([ChecklistItem].self, forKey: .items) ?? []
        self.items = Array(decodedItems.prefix(Self.maxItems))
        self.outputSeparator = try c.decodeIfPresent(ChecklistOutputSeparator.self, forKey: .outputSeparator) ?? .doubleNewline
    }
}

public struct ScratchpadPayload: Codable, Equatable, Hashable, Sendable {
    public var markdown: String
    public var isLocked: Bool
    public var tokenBudgetWarning: Int?

    public init(markdown: String = "", isLocked: Bool = false, tokenBudgetWarning: Int? = nil) {
        self.markdown = markdown
        self.isLocked = isLocked
        self.tokenBudgetWarning = tokenBudgetWarning
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.markdown = try c.decodeIfPresent(String.self, forKey: .markdown) ?? ""
        self.isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        self.tokenBudgetWarning = try c.decodeIfPresent(Int.self, forKey: .tokenBudgetWarning)
    }
}

public enum FileBoardViewMode: String, Codable, CaseIterable, Hashable, Sendable {
    case grid
    case list
}

public enum FileBoardStorageMode: String, Codable, CaseIterable, Hashable, Sendable {
    case managed
    case shortcut
}

public enum FileBoardItemMode: String, Codable, CaseIterable, Hashable, Sendable {
    case managed
    case shortcut
    case url
}

public struct FileBoardItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var mode: FileBoardItemMode
    public var assetSha256: String?
    public var fileExt: String
    public var mimeType: String
    public var byteSize: Int64
    public var shortcutPath: String?
    public var webUrl: String?
    public var addedAtMs: Int64

    public init(
        id: UUID = UUID(),
        name: String,
        mode: FileBoardItemMode = .managed,
        assetSha256: String? = nil,
        fileExt: String = "bin",
        mimeType: String = "application/octet-stream",
        byteSize: Int64 = 0,
        shortcutPath: String? = nil,
        webUrl: String? = nil,
        addedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.assetSha256 = assetSha256
        self.fileExt = fileExt
        self.mimeType = mimeType
        self.byteSize = byteSize
        self.shortcutPath = shortcutPath
        self.webUrl = webUrl
        self.addedAtMs = addedAtMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled File"
        self.mode = try c.decodeIfPresent(FileBoardItemMode.self, forKey: .mode) ?? .managed
        self.assetSha256 = try c.decodeIfPresent(String.self, forKey: .assetSha256)
        self.fileExt = try c.decodeIfPresent(String.self, forKey: .fileExt) ?? "bin"
        self.mimeType = try c.decodeIfPresent(String.self, forKey: .mimeType) ?? "application/octet-stream"
        self.byteSize = try c.decodeIfPresent(Int64.self, forKey: .byteSize) ?? 0
        self.shortcutPath = try c.decodeIfPresent(String.self, forKey: .shortcutPath)
        self.webUrl = try c.decodeIfPresent(String.self, forKey: .webUrl)
        self.addedAtMs = try c.decodeIfPresent(Int64.self, forKey: .addedAtMs) ?? Int64(Date().timeIntervalSince1970 * 1000)
    }
}

public struct FileBoardPayload: Codable, Equatable, Hashable, Sendable {
    public static let maxSingleFileBytes: Int64 = 25 * 1024 * 1024
    public static let maxBoardTotalBytes: Int64 = 100 * 1024 * 1024

    public var viewMode: FileBoardViewMode
    public var defaultStorageMode: FileBoardStorageMode
    public var items: [FileBoardItem]

    public init(
        viewMode: FileBoardViewMode = .grid,
        defaultStorageMode: FileBoardStorageMode = .managed,
        items: [FileBoardItem] = []
    ) {
        self.viewMode = viewMode
        self.defaultStorageMode = defaultStorageMode
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.viewMode = try c.decodeIfPresent(FileBoardViewMode.self, forKey: .viewMode) ?? .grid
        self.defaultStorageMode = try c.decodeIfPresent(FileBoardStorageMode.self, forKey: .defaultStorageMode) ?? .managed
        self.items = try c.decodeIfPresent([FileBoardItem].self, forKey: .items) ?? []
    }

    public var totalManagedBytes: Int64 {
        items.reduce(into: 0) { sum, item in
            if item.mode == .managed { sum += max(0, item.byteSize) }
        }
    }
}

public enum LauncherKind: String, Codable, CaseIterable, Hashable, Sendable {
    case url
    case appleShortcut = "apple_shortcut"
    case openTarget = "open_target"
    case systemPreset = "system_preset"

    public var displayName: String {
        switch self {
        case .url: return "URL / Deep Link"
        case .appleShortcut: return "Apple Shortcut"
        case .openTarget: return "Open App / File / Folder"
        case .systemPreset: return "Workspace Action"
        }
    }
}

public struct LauncherPayload: Codable, Equatable, Hashable, Sendable {
    public var kind: LauncherKind
    public var target: String
    public var shortcutInputSegments: [ContentSegment]
    public var confirmBeforeLaunch: Bool
    public var dismissOverlayOnLaunch: Bool
    public var disablePlaceholders: Bool
    public var rememberLastUsedInputs: Bool

    public init(
        kind: LauncherKind = .url,
        target: String = "",
        shortcutInputSegments: [ContentSegment] = [],
        confirmBeforeLaunch: Bool = false,
        dismissOverlayOnLaunch: Bool? = nil,
        disablePlaceholders: Bool = false,
        rememberLastUsedInputs: Bool = false
    ) {
        self.kind = kind
        self.target = target
        self.shortcutInputSegments = ContentSegment.normalized(shortcutInputSegments)
        self.confirmBeforeLaunch = confirmBeforeLaunch
        self.dismissOverlayOnLaunch = dismissOverlayOnLaunch ?? (kind != .systemPreset)
        self.disablePlaceholders = disablePlaceholders
        self.rememberLastUsedInputs = rememberLastUsedInputs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decodeIfPresent(LauncherKind.self, forKey: .kind) ?? .url
        self.kind = kind
        self.target = try c.decodeIfPresent(String.self, forKey: .target) ?? ""
        self.shortcutInputSegments = ContentSegment.normalized(
            try c.decodeIfPresent([ContentSegment].self, forKey: .shortcutInputSegments) ?? []
        )
        self.confirmBeforeLaunch = try c.decodeIfPresent(Bool.self, forKey: .confirmBeforeLaunch) ?? false
        self.dismissOverlayOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .dismissOverlayOnLaunch) ?? (kind != .systemPreset)
        self.disablePlaceholders = try c.decodeIfPresent(Bool.self, forKey: .disablePlaceholders) ?? false
        self.rememberLastUsedInputs = try c.decodeIfPresent(Bool.self, forKey: .rememberLastUsedInputs) ?? false
    }
}

public enum MacroStepKind: String, Codable, CaseIterable, Hashable, Sendable {
    case card
    case delay
    case pinToggle = "pin_toggle"
    case switchProfile = "switch_profile"
}

public enum MacroAIRunMode: String, Codable, CaseIterable, Hashable, Sendable {
    case wait
    case background
}

public enum MacroBrowserAction: String, Codable, CaseIterable, Hashable, Sendable {
    case open
    case minimize
    case close
}

public enum MacroPinAction: String, Codable, CaseIterable, Hashable, Sendable {
    case pin
    case unpin
}

public enum MacroErrorPolicy: String, Codable, CaseIterable, Hashable, Sendable {
    case stopOnError = "stop_on_error"
    case `continue` = "continue"
}

public struct MacroStep: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var kind: MacroStepKind
    public var targetCardId: UUID?
    public var aiRunMode: MacroAIRunMode
    public var browserAction: MacroBrowserAction
    public var pinAction: MacroPinAction
    public var delaySeconds: Double
    public var targetProfileId: UUID?

    public init(
        id: UUID = UUID(),
        kind: MacroStepKind = .card,
        targetCardId: UUID? = nil,
        aiRunMode: MacroAIRunMode = .wait,
        browserAction: MacroBrowserAction = .open,
        pinAction: MacroPinAction = .pin,
        delaySeconds: Double = 1.0,
        targetProfileId: UUID? = nil
    ) {
        self.id = id
        self.kind = kind
        self.targetCardId = targetCardId
        self.aiRunMode = aiRunMode
        self.browserAction = browserAction
        self.pinAction = pinAction
        self.delaySeconds = max(0.5, min(30.0, delaySeconds))
        self.targetProfileId = targetProfileId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.kind = try c.decodeIfPresent(MacroStepKind.self, forKey: .kind) ?? .card
        self.targetCardId = try c.decodeIfPresent(UUID.self, forKey: .targetCardId)
        self.aiRunMode = try c.decodeIfPresent(MacroAIRunMode.self, forKey: .aiRunMode) ?? .wait
        self.browserAction = try c.decodeIfPresent(MacroBrowserAction.self, forKey: .browserAction) ?? .open
        self.pinAction = try c.decodeIfPresent(MacroPinAction.self, forKey: .pinAction) ?? .pin
        let delay = try c.decodeIfPresent(Double.self, forKey: .delaySeconds) ?? 1.0
        self.delaySeconds = max(0.5, min(30.0, delay))
        self.targetProfileId = try c.decodeIfPresent(UUID.self, forKey: .targetProfileId)
    }
}

public struct MacroPayload: Codable, Equatable, Hashable, Sendable {
    public static let maxFlattenedSteps = 25

    public var steps: [MacroStep]
    public var errorPolicy: MacroErrorPolicy
    public var dismissOverlayOnComplete: Bool
    public var rememberLastUsedInputs: Bool

    public init(
        steps: [MacroStep] = [],
        errorPolicy: MacroErrorPolicy = .stopOnError,
        dismissOverlayOnComplete: Bool = false,
        rememberLastUsedInputs: Bool = false
    ) {
        self.steps = steps
        self.errorPolicy = errorPolicy
        self.dismissOverlayOnComplete = dismissOverlayOnComplete
        self.rememberLastUsedInputs = rememberLastUsedInputs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.steps = try c.decodeIfPresent([MacroStep].self, forKey: .steps) ?? []
        self.errorPolicy = try c.decodeIfPresent(MacroErrorPolicy.self, forKey: .errorPolicy) ?? .stopOnError
        self.dismissOverlayOnComplete = try c.decodeIfPresent(Bool.self, forKey: .dismissOverlayOnComplete) ?? false
        self.rememberLastUsedInputs = try c.decodeIfPresent(Bool.self, forKey: .rememberLastUsedInputs) ?? false
    }
}

public enum AITaskNotifyMode: String, Codable, CaseIterable, Hashable, Sendable {
    case off
    case finishedOrInput = "finished_or_input"
    case inputOnly = "input_only"

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .finishedOrInput: return "Finished or Needs Input"
        case .inputOnly: return "Needs Input Only"
        }
    }
}

public enum AITaskDeliveryMode: String, Codable, CaseIterable, Hashable, Sendable {
    case saveInCard = "save_in_card"
    case openWindowLive = "open_window_live"
    case autoCopyPaste = "auto_copy_paste"

    public var displayName: String {
        switch self {
        case .saveInCard: return "Save in Card (Background)"
        case .openWindowLive: return "Open Result Window Live"
        case .autoCopyPaste:
            #if DIRECT_DISTRIBUTION
            return "Copy / Auto-Paste When Done"
            #else
            return "Copy When Done"
            #endif
        }
    }
}

public enum AITaskWorktreeMode: String, Codable, CaseIterable, Hashable, Sendable {
    case direct
    case isolatedWorktree = "isolated_worktree"

    public var displayName: String {
        switch self {
        case .direct: return "Direct in Folder"
        case .isolatedWorktree: return "Isolated Git Worktree"
        }
    }
}

public enum AIReasoningEffort: String, Codable, CaseIterable, Hashable, Sendable {
    case `default` = "default"
    case low
    case medium
    case high
    case max

    public var displayName: String {
        switch self {
        case .default: return "Default Effort"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .max: return "Max"
        }
    }

    public var shortLabel: String {
        switch self {
        case .default: return "Auto"
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .max: return "Max"
        }
    }
}

public enum AITaskPermissionMode: String, Codable, CaseIterable, Hashable, Sendable {
    case interactive
    case autoEdit = "auto_edit"
    case auto = "auto"
    case plan = "plan"
    case autonomousInWorktree = "autonomous_in_worktree"

    public var displayName: String {
        switch self {
        case .interactive: return "Ask Before Actions"
        case .autoEdit: return "Auto-Approve Edits"
        case .auto: return "Auto (Safe Actions)"
        case .plan: return "Plan Mode (Read-Only)"
        case .autonomousInWorktree: return "Full Auto / Bypass"
        }
    }

    public var shortLabel: String {
        switch self {
        case .interactive: return "Ask"
        case .autoEdit: return "Auto-Edit"
        case .auto: return "Auto"
        case .plan: return "Plan"
        case .autonomousInWorktree: return "Bypass"
        }
    }

    public var iconName: String {
        switch self {
        case .interactive: return "hand.raised"
        case .autoEdit: return "pencil.and.outline"
        case .auto: return "bolt.shield"
        case .plan: return "map"
        case .autonomousInWorktree: return "bolt.fill"
        }
    }
}

/// Normalizes legacy/shorthand AI provider IDs (e.g., `"claude"` -> `"agent:claude-code"`) consistently across macOS & Windows.
public func canonicalizeAIProviderId(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    switch trimmed.lowercased() {
    case "claude", "claude-code", "agent:claude":
        return "agent:claude-code"
    case "codex":
        return "agent:codex"
    case "gemini":
        return "agent:gemini"
    case "grok", "grok-cli", "xai":
        return "agent:grok"
    case "opencode":
        return "agent:opencode"
    default:
        return trimmed.isEmpty ? "agent:claude-code" : trimmed
    }
}

public struct AITaskPayload: Codable, Equatable, Hashable, Sendable {
    public static let defaultExpandedSize = CGSize(width: 720, height: 560)

    public var providerId: String
    public var modelId: String
    public var promptSegments: [ContentSegment]
    public var systemInstructions: String
    public var rememberLastUsedInputs: Bool
    public var disablePlaceholders: Bool
    public var tokenBudgetWarning: Int?
    public var notifyMode: AITaskNotifyMode
    public var deliveryMode: AITaskDeliveryMode
    public var workingDirectory: String
    public var worktreeMode: AITaskWorktreeMode
    public var baseBranch: String
    public var branchPattern: String
    public var copyUntrackedEnv: Bool
    public var setupCommand: String
    public var permissionMode: AITaskPermissionMode
    public var reasoningEffort: AIReasoningEffort
    public var expandedFrame: StoredRect?

    public init(
        providerId: String = "agent:claude-code",
        modelId: String = "default",
        promptSegments: [ContentSegment] = [],
        systemInstructions: String = "",
        rememberLastUsedInputs: Bool = false,
        disablePlaceholders: Bool = false,
        tokenBudgetWarning: Int? = nil,
        notifyMode: AITaskNotifyMode = .finishedOrInput,
        deliveryMode: AITaskDeliveryMode = .openWindowLive,
        workingDirectory: String = "~",
        worktreeMode: AITaskWorktreeMode = .direct,
        baseBranch: String = "main",
        branchPattern: String = "summon/{slug}-{ts}",
        copyUntrackedEnv: Bool = true,
        setupCommand: String = "",
        permissionMode: AITaskPermissionMode = .interactive,
        reasoningEffort: AIReasoningEffort = .default,
        expandedFrame: StoredRect? = nil
    ) {
        self.providerId = canonicalizeAIProviderId(providerId)
        self.modelId = modelId
        self.promptSegments = ContentSegment.normalized(promptSegments)
        self.systemInstructions = systemInstructions
        self.rememberLastUsedInputs = rememberLastUsedInputs
        self.disablePlaceholders = disablePlaceholders
        self.tokenBudgetWarning = tokenBudgetWarning
        self.notifyMode = notifyMode
        self.deliveryMode = deliveryMode
        self.workingDirectory = workingDirectory
        self.worktreeMode = worktreeMode
        self.baseBranch = baseBranch
        self.branchPattern = branchPattern
        self.copyUntrackedEnv = copyUntrackedEnv
        self.setupCommand = setupCommand
        self.permissionMode = permissionMode
        self.reasoningEffort = reasoningEffort
        self.expandedFrame = expandedFrame
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.providerId = canonicalizeAIProviderId(try c.decodeIfPresent(String.self, forKey: .providerId) ?? "agent:claude-code")
        self.modelId = try c.decodeIfPresent(String.self, forKey: .modelId) ?? "default"
        self.promptSegments = ContentSegment.normalized(
            try c.decodeIfPresent([ContentSegment].self, forKey: .promptSegments) ?? []
        )
        self.systemInstructions = try c.decodeIfPresent(String.self, forKey: .systemInstructions) ?? ""
        self.rememberLastUsedInputs = try c.decodeIfPresent(Bool.self, forKey: .rememberLastUsedInputs) ?? false
        self.disablePlaceholders = try c.decodeIfPresent(Bool.self, forKey: .disablePlaceholders) ?? false
        self.tokenBudgetWarning = try c.decodeIfPresent(Int.self, forKey: .tokenBudgetWarning)
        self.notifyMode = try c.decodeIfPresent(AITaskNotifyMode.self, forKey: .notifyMode) ?? .finishedOrInput
        self.deliveryMode = try c.decodeIfPresent(AITaskDeliveryMode.self, forKey: .deliveryMode) ?? .openWindowLive
        self.workingDirectory = try c.decodeIfPresent(String.self, forKey: .workingDirectory) ?? "~"
        self.worktreeMode = try c.decodeIfPresent(AITaskWorktreeMode.self, forKey: .worktreeMode) ?? .direct
        self.baseBranch = try c.decodeIfPresent(String.self, forKey: .baseBranch) ?? "main"
        self.branchPattern = try c.decodeIfPresent(String.self, forKey: .branchPattern) ?? "summon/{slug}-{ts}"
        self.copyUntrackedEnv = try c.decodeIfPresent(Bool.self, forKey: .copyUntrackedEnv) ?? true
        self.setupCommand = try c.decodeIfPresent(String.self, forKey: .setupCommand) ?? ""
        self.permissionMode = try c.decodeIfPresent(AITaskPermissionMode.self, forKey: .permissionMode) ?? .interactive
        self.reasoningEffort = try c.decodeIfPresent(AIReasoningEffort.self, forKey: .reasoningEffort) ?? .default
        self.expandedFrame = try c.decodeIfPresent(StoredRect.self, forKey: .expandedFrame)
    }
}

public enum AIChatWorktreeMode: String, Codable, CaseIterable, Hashable, Sendable {
    case off
    case isolatedWorktree = "isolated_worktree"
}

public struct AIChatPayload: Codable, Equatable, Hashable, Sendable {
    public static let defaultExpandedSize = CGSize(width: 760, height: 580)
    public static let minimumExpandedSize = CGSize(width: 460, height: 340)

    public var providerId: String
    public var modelId: String
    public var workingDirectory: String
    public var worktreeMode: AIChatWorktreeMode
    public var baseBranch: String
    public var copyUntrackedEnv: Bool
    public var initialPrompt: String
    public var systemInstructions: String
    public var permissionMode: AITaskPermissionMode
    public var reasoningEffort: AIReasoningEffort
    public var notifyOnIdlePrompt: Bool
    public var expandedFrame: StoredRect?

    public init(
        providerId: String = "agent:claude-code",
        modelId: String = "default",
        workingDirectory: String = "~",
        worktreeMode: AIChatWorktreeMode = .off,
        baseBranch: String = "main",
        copyUntrackedEnv: Bool = true,
        initialPrompt: String = "",
        systemInstructions: String = "",
        permissionMode: AITaskPermissionMode = .interactive,
        reasoningEffort: AIReasoningEffort = .default,
        notifyOnIdlePrompt: Bool = true,
        expandedFrame: StoredRect? = nil
    ) {
        self.providerId = canonicalizeAIProviderId(providerId)
        self.modelId = modelId
        self.workingDirectory = workingDirectory
        self.worktreeMode = worktreeMode
        self.baseBranch = baseBranch
        self.copyUntrackedEnv = copyUntrackedEnv
        self.initialPrompt = initialPrompt
        self.systemInstructions = systemInstructions
        self.permissionMode = permissionMode
        self.reasoningEffort = reasoningEffort
        self.notifyOnIdlePrompt = notifyOnIdlePrompt
        self.expandedFrame = expandedFrame
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.providerId = canonicalizeAIProviderId(try c.decodeIfPresent(String.self, forKey: .providerId) ?? "agent:claude-code")
        self.modelId = try c.decodeIfPresent(String.self, forKey: .modelId) ?? "default"
        self.workingDirectory = try c.decodeIfPresent(String.self, forKey: .workingDirectory) ?? "~"
        self.worktreeMode = try c.decodeIfPresent(AIChatWorktreeMode.self, forKey: .worktreeMode) ?? .off
        self.baseBranch = try c.decodeIfPresent(String.self, forKey: .baseBranch) ?? "main"
        self.copyUntrackedEnv = try c.decodeIfPresent(Bool.self, forKey: .copyUntrackedEnv) ?? true
        self.initialPrompt = try c.decodeIfPresent(String.self, forKey: .initialPrompt) ?? ""
        self.systemInstructions = try c.decodeIfPresent(String.self, forKey: .systemInstructions) ?? ""
        self.permissionMode = try c.decodeIfPresent(AITaskPermissionMode.self, forKey: .permissionMode) ?? .interactive
        self.reasoningEffort = try c.decodeIfPresent(AIReasoningEffort.self, forKey: .reasoningEffort) ?? .default
        self.notifyOnIdlePrompt = try c.decodeIfPresent(Bool.self, forKey: .notifyOnIdlePrompt) ?? true
        self.expandedFrame = try c.decodeIfPresent(StoredRect.self, forKey: .expandedFrame)
    }

    /// Converts an `AIChatPayload` into an equivalent `AITaskPayload` so both card types share one unified Native AI Chat engine.
    public func asUnifiedTaskPayload() -> AITaskPayload {
        AITaskPayload(
            providerId: providerId,
            modelId: modelId,
            promptSegments: initialPrompt.isEmpty ? [] : [.text(initialPrompt)],
            systemInstructions: systemInstructions,
            notifyMode: notifyOnIdlePrompt ? .finishedOrInput : .off,
            deliveryMode: .openWindowLive,
            workingDirectory: workingDirectory,
            worktreeMode: worktreeMode == .isolatedWorktree ? .isolatedWorktree : .direct,
            baseBranch: baseBranch,
            copyUntrackedEnv: copyUntrackedEnv,
            permissionMode: permissionMode,
            reasoningEffort: reasoningEffort,
            expandedFrame: expandedFrame
        )
    }
}

/// Optional shared options encoded inside `type_payload_json` for `snippet`, `terminal`, and `browser` cards
/// without adding extra nullable SQL columns.
public struct BaseCardOptionsPayload: Codable, Equatable, Hashable, Sendable {
    public var disablePlaceholders: Bool
    public var rememberLastUsedInputs: Bool
    public var tokenBudgetWarning: Int?

    public init(
        disablePlaceholders: Bool = false,
        rememberLastUsedInputs: Bool = false,
        tokenBudgetWarning: Int? = nil
    ) {
        self.disablePlaceholders = disablePlaceholders
        self.rememberLastUsedInputs = rememberLastUsedInputs
        self.tokenBudgetWarning = tokenBudgetWarning
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.disablePlaceholders = try c.decodeIfPresent(Bool.self, forKey: .disablePlaceholders) ?? false
        self.rememberLastUsedInputs = try c.decodeIfPresent(Bool.self, forKey: .rememberLastUsedInputs) ?? false
        self.tokenBudgetWarning = try c.decodeIfPresent(Int.self, forKey: .tokenBudgetWarning)
    }

    public var isDefault: Bool {
        !disablePlaceholders && !rememberLastUsedInputs && tokenBudgetWarning == nil
    }
}

/// Strongly typed sum type for `cards.type_payload_json`, encoded flat alongside `Card.cardType` as discriminator.
public enum CardPayload: Equatable, Hashable, Sendable {
    case none
    case baseOptions(BaseCardOptionsPayload)
    case checklist(ChecklistPayload)
    case scratchpad(ScratchpadPayload)
    case fileBoard(FileBoardPayload)
    case launcher(LauncherPayload)
    case macro(MacroPayload)
    case aiTask(AITaskPayload)
    case aiChat(AIChatPayload)

    public static func defaultPayload(for cardType: CardType) -> CardPayload {
        switch cardType {
        case .snippet, .terminal, .browser:
            return .none
        case .checklist:
            return .checklist(ChecklistPayload())
        case .scratchpad:
            return .scratchpad(ScratchpadPayload())
        case .fileBoard:
            return .fileBoard(FileBoardPayload())
        case .launcher:
            return .launcher(LauncherPayload())
        case .macro:
            return .macro(MacroPayload())
        case .aiTask:
            return .aiTask(AITaskPayload())
        case .aiChat:
            return .aiChat(AIChatPayload())
        }
    }

    /// Decodes flat JSON payload data using `cardType` as the discriminator.
    public static func decode(for cardType: CardType, from data: Data, using decoder: JSONDecoder = SummonJSONCoding.makeDecoder()) -> CardPayload {
        guard !data.isEmpty else { return defaultPayload(for: cardType) }
        switch cardType {
        case .snippet, .terminal, .browser:
            if let opts = try? decoder.decode(BaseCardOptionsPayload.self, from: data), !opts.isDefault {
                return .baseOptions(opts)
            }
            return .none
        case .checklist:
            return .checklist((try? decoder.decode(ChecklistPayload.self, from: data)) ?? ChecklistPayload())
        case .scratchpad:
            return .scratchpad((try? decoder.decode(ScratchpadPayload.self, from: data)) ?? ScratchpadPayload())
        case .fileBoard:
            return .fileBoard((try? decoder.decode(FileBoardPayload.self, from: data)) ?? FileBoardPayload())
        case .launcher:
            return .launcher((try? decoder.decode(LauncherPayload.self, from: data)) ?? LauncherPayload())
        case .macro:
            return .macro((try? decoder.decode(MacroPayload.self, from: data)) ?? MacroPayload())
        case .aiTask:
            return .aiTask((try? decoder.decode(AITaskPayload.self, from: data)) ?? AITaskPayload())
        case .aiChat:
            return .aiChat((try? decoder.decode(AIChatPayload.self, from: data)) ?? AIChatPayload())
        }
    }

    public static func decodeFromContainer<Key: CodingKey>(
        _ container: KeyedDecodingContainer<Key>,
        forKey key: Key,
        cardType: CardType
    ) -> CardPayload {
        switch cardType {
        case .snippet, .terminal, .browser:
            if let opts = try? container.decodeIfPresent(BaseCardOptionsPayload.self, forKey: key), !opts.isDefault {
                return .baseOptions(opts)
            }
            return .none
        case .checklist:
            let val = (try? container.decodeIfPresent(ChecklistPayload.self, forKey: key)) ?? ChecklistPayload()
            return .checklist(val)
        case .scratchpad:
            let val = (try? container.decodeIfPresent(ScratchpadPayload.self, forKey: key)) ?? ScratchpadPayload()
            return .scratchpad(val)
        case .fileBoard:
            let val = (try? container.decodeIfPresent(FileBoardPayload.self, forKey: key)) ?? FileBoardPayload()
            return .fileBoard(val)
        case .launcher:
            let val = (try? container.decodeIfPresent(LauncherPayload.self, forKey: key)) ?? LauncherPayload()
            return .launcher(val)
        case .macro:
            let val = (try? container.decodeIfPresent(MacroPayload.self, forKey: key)) ?? MacroPayload()
            return .macro(val)
        case .aiTask:
            let val = (try? container.decodeIfPresent(AITaskPayload.self, forKey: key)) ?? AITaskPayload()
            return .aiTask(val)
        case .aiChat:
            let val = (try? container.decodeIfPresent(AIChatPayload.self, forKey: key)) ?? AIChatPayload()
            return .aiChat(val)
        }
    }

    public func encodeToJSONString(using encoder: JSONEncoder = SummonJSONCoding.makeEncoder(prettyPrinted: false)) -> String {
        guard let data = try? encoder.encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    public var checklistPayload: ChecklistPayload? {
        if case .checklist(let p) = self { return p }
        return nil
    }

    public var scratchpadPayload: ScratchpadPayload? {
        if case .scratchpad(let p) = self { return p }
        return nil
    }

    public var fileBoardPayload: FileBoardPayload? {
        if case .fileBoard(let p) = self { return p }
        return nil
    }

    public var launcherPayload: LauncherPayload? {
        if case .launcher(let p) = self { return p }
        return nil
    }

    public var macroPayload: MacroPayload? {
        if case .macro(let p) = self { return p }
        return nil
    }

    public var aiTaskPayload: AITaskPayload? {
        if case .aiTask(let p) = self { return p }
        return nil
    }

    public var aiChatPayload: AIChatPayload? {
        if case .aiChat(let p) = self { return p }
        return nil
    }

    public var baseOptionsPayload: BaseCardOptionsPayload {
        if case .baseOptions(let p) = self { return p }
        return BaseCardOptionsPayload()
    }

    /// Exhaustive read accessors for shared card-level placeholder & token-budget options so no card type
    /// ever overwrites another type's payload with `.baseOptions`.
    public var disablePlaceholders: Bool {
        switch self {
        case .baseOptions(let opts): return opts.disablePlaceholders
        case .aiTask(let p): return p.disablePlaceholders
        case .launcher(let p): return p.disablePlaceholders
        case .none, .checklist, .scratchpad, .fileBoard, .macro, .aiChat:
            return false
        }
    }

    public var rememberLastUsedInputs: Bool {
        switch self {
        case .baseOptions(let opts): return opts.rememberLastUsedInputs
        case .aiTask(let p): return p.rememberLastUsedInputs
        case .launcher(let p): return p.rememberLastUsedInputs
        case .macro(let p): return p.rememberLastUsedInputs
        case .none, .checklist, .scratchpad, .fileBoard, .aiChat:
            return false
        }
    }

    public var tokenBudgetWarning: Int? {
        switch self {
        case .baseOptions(let opts): return opts.tokenBudgetWarning
        case .aiTask(let p): return p.tokenBudgetWarning
        case .scratchpad(let p): return p.tokenBudgetWarning
        case .none, .checklist, .fileBoard, .launcher, .macro, .aiChat:
            return nil
        }
    }

    public func updatingDisablePlaceholders(_ disabled: Bool, for cardType: CardType) -> CardPayload {
        switch self {
        case .none, .baseOptions:
            guard cardType == .snippet || cardType == .terminal || cardType == .browser else { return self }
            var opts = baseOptionsPayload
            opts.disablePlaceholders = disabled
            return opts.isDefault ? .none : .baseOptions(opts)
        case .aiTask(var p):
            p.disablePlaceholders = disabled
            return .aiTask(p)
        case .launcher(var p):
            p.disablePlaceholders = disabled
            return .launcher(p)
        case .checklist, .scratchpad, .fileBoard, .macro, .aiChat:
            return self
        }
    }

    public func updatingRememberLastUsedInputs(_ enabled: Bool, for cardType: CardType) -> CardPayload {
        switch self {
        case .none, .baseOptions:
            guard cardType == .snippet || cardType == .terminal || cardType == .browser else { return self }
            var opts = baseOptionsPayload
            opts.rememberLastUsedInputs = enabled
            return opts.isDefault ? .none : .baseOptions(opts)
        case .aiTask(var p):
            p.rememberLastUsedInputs = enabled
            return .aiTask(p)
        case .launcher(var p):
            p.rememberLastUsedInputs = enabled
            return .launcher(p)
        case .macro(var p):
            p.rememberLastUsedInputs = enabled
            return .macro(p)
        case .checklist, .scratchpad, .fileBoard, .aiChat:
            return self
        }
    }

    public func updatingTokenBudgetWarning(_ limit: Int?, for cardType: CardType) -> CardPayload {
        switch self {
        case .none, .baseOptions:
            guard cardType == .snippet || cardType == .terminal || cardType == .browser else { return self }
            var opts = baseOptionsPayload
            opts.tokenBudgetWarning = limit
            return opts.isDefault ? .none : .baseOptions(opts)
        case .aiTask(var p):
            p.tokenBudgetWarning = limit
            return .aiTask(p)
        case .scratchpad(var p):
            p.tokenBudgetWarning = limit
            return .scratchpad(p)
        case .checklist, .fileBoard, .launcher, .macro, .aiChat:
            return self
        }
    }
}

extension CardPayload: Codable {
    private struct EmptyObject: Codable {}

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .none:
            try EmptyObject().encode(to: encoder)
        case .baseOptions(let payload):
            if payload.isDefault {
                try EmptyObject().encode(to: encoder)
            } else {
                try payload.encode(to: encoder)
            }
        case .checklist(let payload):
            try payload.encode(to: encoder)
        case .scratchpad(let payload):
            try payload.encode(to: encoder)
        case .fileBoard(let payload):
            try payload.encode(to: encoder)
        case .launcher(let payload):
            try payload.encode(to: encoder)
        case .macro(let payload):
            try payload.encode(to: encoder)
        case .aiTask(let payload):
            try payload.encode(to: encoder)
        case .aiChat(let payload):
            try payload.encode(to: encoder)
        }
    }

    public init(from decoder: Decoder) throws {
        // Standalone fallback decoder (Card.init(from:) and CardRevisionSnapshot.init(from:) prefer decodeFromContainer with cardType).
        if let container = try? decoder.singleValueContainer(),
           let raw = try? container.decode([String: AnyCodableProbe].self) {
            if raw.isEmpty { self = .none; return }
            if raw["markdown"] != nil || raw["isLocked"] != nil {
                self = .scratchpad((try? ScratchpadPayload(from: decoder)) ?? ScratchpadPayload())
            } else if raw["outputSeparator"] != nil {
                self = .checklist((try? ChecklistPayload(from: decoder)) ?? ChecklistPayload())
            } else if raw["viewMode"] != nil || raw["defaultStorageMode"] != nil {
                self = .fileBoard((try? FileBoardPayload(from: decoder)) ?? FileBoardPayload())
            } else if raw["steps"] != nil {
                self = .macro((try? MacroPayload(from: decoder)) ?? MacroPayload())
            } else if raw["promptSegments"] != nil || raw["deliveryMode"] != nil {
                self = .aiTask((try? AITaskPayload(from: decoder)) ?? AITaskPayload())
            } else if raw["notifyOnIdlePrompt"] != nil || raw["initialPrompt"] != nil {
                self = .aiChat((try? AIChatPayload(from: decoder)) ?? AIChatPayload())
            } else if raw["kind"] != nil && raw["target"] != nil {
                self = .launcher((try? LauncherPayload(from: decoder)) ?? LauncherPayload())
            } else if raw["disablePlaceholders"] != nil || raw["rememberLastUsedInputs"] != nil || raw["tokenBudgetWarning"] != nil {
                self = .baseOptions((try? BaseCardOptionsPayload(from: decoder)) ?? BaseCardOptionsPayload())
            } else {
                self = .none
            }
        } else {
            self = .none
        }
    }

    private struct AnyCodableProbe: Decodable {
        init(from decoder: Decoder) throws {
            _ = try? decoder.singleValueContainer()
        }
    }
}

// MARK: - Spatial Zones (`EXP00` / `EXP08b`)

public enum SpatialZoneTint: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case neutral
    case slate
    case blue
    case teal
    case green
    case amber
    case rose
    case violet

    public var id: String { rawValue }

    public var displayName: String {
        rawValue.capitalized
    }

    public var accentHex: String {
        switch self {
        case .neutral: return "#8E8E93"
        case .slate: return "#64748B"
        case .blue: return "#3B82F6"
        case .teal: return "#14B8A6"
        case .green: return "#22C55E"
        case .amber: return "#F59E0B"
        case .rose: return "#F43F5E"
        case .violet: return "#8B5CF6"
        }
    }
}

/// Visual grouping frame rendered at Layer 2.5 strictly behind dedicated cards, supporting independent
/// 8-edge-resizable expanded and collapsed geometries, frosted blur by default, and full shared Appearance customization.
public struct SpatialZone: Identifiable, Codable, Equatable, Hashable, Sendable, CanvasColorCustomizable {
    public static let defaultExpandedSize = CGSize(width: 420, height: 320)
    public static let minimumExpandedSize = CGSize(width: 180, height: 120)
    public static let defaultCollapsedSize = CGSize(width: 112, height: 112)
    public static let minimumCollapsedSize = CGSize(width: 72, height: 48)

    public var id: UUID
    public var profileId: UUID
    public var title: String
    public var zoneDescription: String
    public var tint: SpatialZoneTint
    public var surfaceStyle: SpatialZoneSurfaceStyle
    public var backgroundColorHex: String?
    public var foregroundColorHex: String?
    public var darkBackgroundColorHex: String?
    public var darkForegroundColorHex: String?
    public var colorPresetId: String?
    /// Unified 3-state appearance binding (`workspace`, `theme(id)`, or `custom(spec)`).
    public var appearance: ElementAppearanceConfig?
    public var expandedFrame: StoredRect
    public var collapsedFrame: StoredRect
    public var isMinimized: Bool
    public var minimizedCardIds: [UUID]
    public var zIndex: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        profileId: UUID,
        title: String = "Zone",
        zoneDescription: String = "",
        tint: SpatialZoneTint = .neutral,
        surfaceStyle: SpatialZoneSurfaceStyle = .frostedBlur,
        backgroundColorHex: String? = nil,
        foregroundColorHex: String? = nil,
        darkBackgroundColorHex: String? = nil,
        darkForegroundColorHex: String? = nil,
        colorPresetId: String? = nil,
        appearance: ElementAppearanceConfig? = nil,
        expandedFrame: StoredRect = StoredRect(x: 60, y: 80, width: 420, height: 320),
        collapsedFrame: StoredRect? = nil,
        isMinimized: Bool = false,
        minimizedCardIds: [UUID] = [],
        zIndex: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.profileId = profileId
        self.title = title
        self.zoneDescription = zoneDescription
        self.tint = tint
        self.surfaceStyle = surfaceStyle
        self.backgroundColorHex = backgroundColorHex
        self.foregroundColorHex = foregroundColorHex
        self.darkBackgroundColorHex = darkBackgroundColorHex
        self.darkForegroundColorHex = darkForegroundColorHex
        self.colorPresetId = colorPresetId
        self.appearance = appearance
        self.expandedFrame = expandedFrame
        self.collapsedFrame = collapsedFrame ?? StoredRect(
            x: expandedFrame.x,
            y: expandedFrame.y,
            width: Double(Self.defaultCollapsedSize.width),
            height: Double(Self.defaultCollapsedSize.height)
        )
        self.isMinimized = isMinimized
        self.minimizedCardIds = minimizedCardIds
        self.zIndex = zIndex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.profileId = try c.decode(UUID.self, forKey: .profileId)
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Zone"
        self.zoneDescription = try c.decodeIfPresent(String.self, forKey: .zoneDescription) ?? ""
        self.tint = try c.decodeIfPresent(SpatialZoneTint.self, forKey: .tint) ?? .neutral
        self.surfaceStyle = try c.decodeIfPresent(SpatialZoneSurfaceStyle.self, forKey: .surfaceStyle) ?? .frostedBlur
        self.backgroundColorHex = try c.decodeIfPresent(String.self, forKey: .backgroundColorHex)
        self.foregroundColorHex = try c.decodeIfPresent(String.self, forKey: .foregroundColorHex)
        self.darkBackgroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkBackgroundColorHex)
        self.darkForegroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkForegroundColorHex)
        self.colorPresetId = try c.decodeIfPresent(String.self, forKey: .colorPresetId)
        self.appearance = try c.decodeIfPresent(ElementAppearanceConfig.self, forKey: .appearance)
        let expanded = try c.decodeIfPresent(StoredRect.self, forKey: .expandedFrame)
            ?? StoredRect(x: 60, y: 80, width: 420, height: 320)
        self.expandedFrame = expanded
        self.collapsedFrame = try c.decodeIfPresent(StoredRect.self, forKey: .collapsedFrame)
            ?? StoredRect(x: expanded.x, y: expanded.y, width: 112, height: 112)
        self.isMinimized = try c.decodeIfPresent(Bool.self, forKey: .isMinimized) ?? false
        self.minimizedCardIds = try c.decodeIfPresent([UUID].self, forKey: .minimizedCardIds) ?? []
        self.zIndex = try c.decodeIfPresent(Int.self, forKey: .zIndex) ?? 0
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public var activeFrame: StoredRect {
        isMinimized ? collapsedFrame : expandedFrame
    }

    public var hasCustomSurfaceColors: Bool {
        if colorPresetId == ColorPalette.themeDefault.id { return false }
        return colorPresetId != nil
            || backgroundColorHex != nil
            || foregroundColorHex != nil
            || darkBackgroundColorHex != nil
            || darkForegroundColorHex != nil
    }

    public var elementDescription: String { zoneDescription }
    public var canvasFrame: StoredRect { activeFrame }
    public var elementDisplayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Zone" : trimmed
    }
    public var elementTypeBadge: (symbol: String, label: String) {
        ("rectangle.dashed", "Spatial Zone")
    }

    public var surfaceColors: SurfaceColorAppearance {
        get {
            if !hasCustomSurfaceColors {
                return SurfaceColorAppearance()
            }
            return SurfaceColorAppearance(
                backgroundColorHex: backgroundColorHex ?? ColorPalette.themeDefault.backgroundHex,
                foregroundColorHex: foregroundColorHex ?? ColorPalette.themeDefault.foregroundHex,
                darkBackgroundColorHex: darkBackgroundColorHex,
                darkForegroundColorHex: darkForegroundColorHex,
                colorPresetId: colorPresetId
            )
        }
        set {
            if newValue.usesThemeDefaultSurface {
                backgroundColorHex = nil
                foregroundColorHex = nil
                darkBackgroundColorHex = nil
                darkForegroundColorHex = nil
                colorPresetId = nil
            } else {
                backgroundColorHex = newValue.backgroundColorHex
                foregroundColorHex = newValue.foregroundColorHex
                darkBackgroundColorHex = newValue.darkBackgroundColorHex
                darkForegroundColorHex = newValue.darkForegroundColorHex
                colorPresetId = newValue.colorPresetId
            }
        }
    }

    /// Canonical 3-state appearance binding (`workspace`, `theme(id)`, or `custom(spec)`).
    /// Seamlessly migrates pre-unified zones with custom colors, flat surface style, or accent tint.
    public var effectiveAppearanceBinding: ElementAppearanceConfig {
        if let appearance { return appearance }
        if hasCustomSurfaceColors || surfaceStyle == .cleanFlat || (tint != .neutral && tint != .slate) {
            return ElementAppearanceConfig(source: .custom, customStyle: nil)
        }
        return .workspaceDefault
    }
}

// MARK: - App Auto-Profile Binding Rules & Cross-OS Catalog (`EXP08a`)

public struct AppBindingRule: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String {
        if let canonical = canonicalAppId, !canonical.isEmpty { return canonical }
        if let firstMac = macBundleIds.first, !firstMac.isEmpty { return "mac:\(firstMac.lowercased())" }
        if let firstWin = windowsExeNames.first, !firstWin.isEmpty { return "win:\(firstWin.lowercased())" }
        return displayName.lowercased()
    }

    public var canonicalAppId: String?
    public var macBundleIds: [String]
    public var windowsExeNames: [String]
    public var displayName: String

    public init(
        canonicalAppId: String? = nil,
        macBundleIds: [String] = [],
        windowsExeNames: [String] = [],
        displayName: String
    ) {
        self.canonicalAppId = canonicalAppId
        self.macBundleIds = macBundleIds
        self.windowsExeNames = windowsExeNames.map { $0.lowercased() }
        self.displayName = displayName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.canonicalAppId = try c.decodeIfPresent(String.self, forKey: .canonicalAppId)
        self.macBundleIds = try c.decodeIfPresent([String].self, forKey: .macBundleIds) ?? []
        self.windowsExeNames = (try c.decodeIfPresent([String].self, forKey: .windowsExeNames) ?? []).map { $0.lowercased() }
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "App"
    }
}

// MARK: - Machine-Local Pinning, Custom CLI Agents & Vault Export Envelopes

public struct PinnedCardLocalState: Codable, Equatable, Hashable, Sendable {
    public var isPinned: Bool
    public var frame: StoredRect
    public var opacity: Double
    public var clickThrough: Bool
    public var hideFromCapture: Bool

    public init(
        isPinned: Bool = true,
        frame: StoredRect,
        opacity: Double = 0.95,
        clickThrough: Bool = false,
        hideFromCapture: Bool = false
    ) {
        self.isPinned = isPinned
        self.frame = frame
        self.opacity = max(0.30, min(1.0, opacity))
        self.clickThrough = clickThrough
        self.hideFromCapture = hideFromCapture
    }
}

public struct CustomCLIAgentProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var executable: String
    public var interactiveArgs: [String]
    public var headlessTemplateArgs: [String]

    public init(
        id: String = "agent:custom-\(UUID().uuidString.prefix(8).lowercased())",
        name: String,
        executable: String,
        interactiveArgs: [String] = [],
        headlessTemplateArgs: [String] = []
    ) {
        self.id = id
        self.name = name
        self.executable = executable
        self.interactiveArgs = interactiveArgs
        self.headlessTemplateArgs = headlessTemplateArgs
    }
}

public struct EmbeddedVaultAsset: Codable, Equatable, Hashable, Sendable {
    public var base64: String
    public var mimeType: String
    public var fileExt: String

    public init(base64: String, mimeType: String, fileExt: String) {
        self.base64 = base64
        self.mimeType = mimeType
        self.fileExt = fileExt
    }
}

/// Unified runtime status badge state rendered consistently on Canvas cards, Master List rows,
/// Pinned panels, and Minimized `SpatialZone` tiles.
public enum CardRuntimeBadgeState: Int, Comparable, Equatable, Hashable, Sendable {
    case idle = 0
    case finishedUnread = 1
    case running = 2
    case needsInput = 3

    public static func < (lhs: CardRuntimeBadgeState, rhs: CardRuntimeBadgeState) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var isActiveOrAttention: Bool {
        self != .idle
    }
}

public enum CardPickerCategory: String, CaseIterable, Identifiable, Sendable {
    case composeAndVisuals
    case runAndStage
    case aiAndAgents

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .composeAndVisuals: return "Compose & Notes"
        case .runAndStage: return "Run & Stage"
        case .aiAndAgents: return "AI & Agents"
        }
    }
}
