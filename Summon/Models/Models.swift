import Foundation
import CoreGraphics

// MARK: - Geometry

public struct StoredRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ rect: CGRect) {
        self.x = Double(rect.origin.x)
        self.y = Double(rect.origin.y)
        self.width = Double(rect.size.width)
        self.height = Double(rect.size.height)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public var origin: CGPoint {
        get { CGPoint(x: x, y: y) }
        set {
            x = Double(newValue.x)
            y = Double(newValue.y)
        }
    }

    public var size: CGSize {
        get { CGSize(width: width, height: height) }
        set {
            width = Double(newValue.width)
            height = Double(newValue.height)
        }
    }
}

// MARK: - Content & References

public struct CardReference: Codable, Equatable, Hashable, Sendable {
    public var occurrenceId: UUID
    public var targetCardId: UUID
    public var options: CardReferenceOptions?

    public init(
        occurrenceId: UUID = UUID(),
        targetCardId: UUID,
        options: CardReferenceOptions? = nil
    ) {
        self.occurrenceId = occurrenceId
        self.targetCardId = targetCardId
        self.options = options?.isEmpty == true ? nil : options
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.occurrenceId = try c.decode(UUID.self, forKey: .occurrenceId)
        self.targetCardId = try c.decode(UUID.self, forKey: .targetCardId)
        let decodedOpts = try c.decodeIfPresent(CardReferenceOptions.self, forKey: .options)
        self.options = decodedOpts?.isEmpty == true ? nil : decodedOpts
    }
}

public enum ContentSegment: Codable, Equatable, Hashable, Sendable {
    case text(String)
    case reference(CardReference)

    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case reference
    }

    private enum SegmentType: String, Codable {
        case text
        case reference
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(SegmentType.self, forKey: .type)
        switch type {
        case .text:
            let value = try container.decode(String.self, forKey: .text)
            self = .text(value)
        case .reference:
            let ref = try container.decode(CardReference.self, forKey: .reference)
            self = .reference(ref)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let value):
            try container.encode(SegmentType.text, forKey: .type)
            try container.encode(value, forKey: .text)
        case .reference(let ref):
            try container.encode(SegmentType.reference, forKey: .type)
            try container.encode(ref, forKey: .reference)
        }
    }

    /// Coalesces adjacent text segments and strips empty text segments while preserving exact character sequences.
    public static func normalized(_ segments: [ContentSegment]) -> [ContentSegment] {
        var result: [ContentSegment] = []
        result.reserveCapacity(segments.count)
        for segment in segments {
            switch segment {
            case .text(let value):
                guard !value.isEmpty else { continue }
                if case .text(let previous) = result.last {
                    result[result.count - 1] = .text(previous + value)
                } else {
                    result.append(.text(value))
                }
            case .reference(let ref):
                result.append(.reference(ref))
            }
        }
        return result
    }
}

// MARK: - Card Type, Label Mode & Card

/// Immutable card type chosen at creation time (cannot be changed afterward).
/// Strictly limited to the 10 active MVP types (`reference` and `timer` are deferred post-MVP).
public enum CardType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case snippet
    case terminal
    case browser
    case checklist
    case scratchpad
    case fileBoard = "file_board"
    case launcher
    case macro
    case aiTask = "ai_task"
    case aiChat = "ai_chat"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .snippet: return "Snippet"
        case .terminal: return "Terminal"
        case .browser: return "Browser"
        case .checklist: return "Checklist"
        case .scratchpad: return "Scratchpad"
        case .fileBoard: return "File Board"
        case .launcher: return "Launcher"
        case .macro: return "Macro"
        case .aiTask: return "AI Task"
        case .aiChat: return "AI Quick Chat"
        }
    }

    public var subtitle: String {
        switch self {
        case .snippet: return "Composable text snippet with live @ references, {{tags}}, and 1-click copy"
        case .terminal: return "Embedded interactive shell & 1-click command runner (servers, Claude, CLIs)"
        case .browser: return "Expandable persistent-cookie web browser card with saved home URL"
        case .checklist: return "Resettable on-canvas checklist & conditional @ clause builder"
        case .scratchpad: return "Rich-Markdown inline notes with 1-click Read-Only lock and Raw Markdown toggle"
        case .fileBoard: return "Cross-Space staging board for files, screenshots, logos, and PDFs"
        case .launcher: return "1-click URL, deep link, Apple Shortcut, app/folder, or workspace action"
        case .macro: return "Multi-step automation chaining cards, delays, pins, and AI Tasks"
        case .aiTask: return "1-click or inline-input AI/Agent workflow with worktrees & live Markdown results"
        case .aiChat: return "Floating AI chat with Claude Code, Codex, Gemini, Grok, and API models"
        }
    }

    public var badgeIconName: String {
        switch self {
        case .snippet: return "doc.on.doc"
        case .terminal: return "terminal"
        case .browser: return "globe"
        case .checklist: return "checklist"
        case .scratchpad: return "note.text"
        case .fileBoard: return "tray.and.arrow.down"
        case .launcher: return "bolt.fill"
        case .macro: return "square.stack.3d.up"
        case .aiTask: return "sparkles"
        case .aiChat: return "bubble.left.and.text.bubble.right"
        }
    }

    public var defaultTitle: String {
        switch self {
        case .snippet: return "Untitled Snippet"
        case .terminal: return "Terminal Action"
        case .browser: return "Web Page"
        case .checklist: return "Checklist"
        case .scratchpad: return "Scratchpad"
        case .fileBoard: return "File Board"
        case .launcher: return "Launcher"
        case .macro: return "Macro"
        case .aiTask: return "AI Task"
        case .aiChat: return "AI Quick Chat"
        }
    }

    public var searchKeywords: String {
        switch self {
        case .snippet: return "snippet copy paste text prompt template note"
        case .terminal: return "terminal shell command cli bash zsh server npm python claude script run"
        case .browser: return "browser web url chrome safari site page localhost docs"
        case .checklist: return "checklist todo toggle task preflight checkbox clause"
        case .scratchpad: return "scratchpad note markdown memo lock"
        case .fileBoard: return "file board drop screenshot brand logo pdf asset vault drag"
        case .launcher: return "launcher shortcut link url deep open app folder workflow"
        case .macro: return "macro sequence chain workflow automation stream deck multi step"
        case .aiTask: return "ai task agent claude codex gemini ollama worktree prompt rewrite"
        case .aiChat: return "ai quick chat agent claude codex gemini terminal interactive session"
        }
    }
}

public enum LabelMode: String, Codable, CaseIterable, Hashable, Sendable {
    case text
    case icon
    case image

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .icon: return "Icon"
        case .image: return "Image"
        }
    }
}

public struct Card: Identifiable, Codable, Equatable, Hashable, Sendable {
    public static let defaultSize = CGSize(width: 240, height: 144)
    public static let minimumSize = CGSize(width: 64, height: 48)
    public static let defaultBrowserExpandedSize = CGSize(width: 860, height: 620)
    public static let minimumBrowserExpandedSize = CGSize(width: 440, height: 340)

    public var id: UUID
    public var profileId: UUID
    public var cardType: CardType
    public var title: String
    public var cardDescription: String
    public var segments: [ContentSegment]

    public var labelMode: LabelMode
    public var showTitleOnCard: Bool
    public var symbolName: String?
    public var imageAssetId: String?

    // Terminal card configuration
    public var terminalDirectory: String
    public var terminalCommand: String
    /// Optional portable cross-OS shell hint (`nil` / `"default"`, `"powershell"`, `"wsl"`, `"wsl:<distro>"`, `"git-bash"`, `"cmd"`, `"zsh"`, `"bash"`, `"fish"`).
    /// Preserved losslessly on macOS while execution uses the macOS login shell.
    public var terminalShell: String?
    public var showMiniTerminalOnCard: Bool

    // Browser card configuration
    public var browserURL: String
    public var browserExpandedFrame: StoredRect?

    public var backgroundColorHex: String
    public var foregroundColorHex: String
    public var darkBackgroundColorHex: String?
    public var darkForegroundColorHex: String?
    public var colorPresetId: String?
    /// Unified 3-state appearance binding (`workspace`, `theme(id)`, or `custom(spec)`).
    /// When `nil` (pre-unified stores), `effectiveAppearanceBinding` migrates legacy color fields cleanly.
    public var appearance: ElementAppearanceConfig?

    public var isDedicatedVisible: Bool
    public var hasBeenDisplayedOnCanvas: Bool
    public var frame: StoredRect
    public var zIndex: Int

    // Composable expansion (`EXP00`): portable placeholder presets & polymorphic card payload
    public var presets: [CardPlaceholderPreset]
    public var typePayload: CardPayload

    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        profileId: UUID,
        cardType: CardType = .snippet,
        title: String,
        cardDescription: String = "",
        segments: [ContentSegment] = [],
        labelMode: LabelMode = .text,
        showTitleOnCard: Bool = true,
        symbolName: String? = nil,
        imageAssetId: String? = nil,
        terminalDirectory: String = "",
        terminalCommand: String = "",
        terminalShell: String? = nil,
        showMiniTerminalOnCard: Bool = false,
        browserURL: String = "https://google.com",
        browserExpandedFrame: StoredRect? = nil,
        backgroundColorHex: String = ColorPalette.themeDefault.backgroundHex,
        foregroundColorHex: String = ColorPalette.themeDefault.foregroundHex,
        darkBackgroundColorHex: String? = nil,
        darkForegroundColorHex: String? = nil,
        colorPresetId: String? = ColorPalette.themeDefault.id,
        appearance: ElementAppearanceConfig? = nil,
        isDedicatedVisible: Bool = true,
        hasBeenDisplayedOnCanvas: Bool = true,
        frame: StoredRect = StoredRect(x: 48, y: 48, width: 240, height: 144),
        zIndex: Int = 0,
        presets: [CardPlaceholderPreset] = [],
        typePayload: CardPayload? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.profileId = profileId
        self.cardType = cardType
        self.title = title
        self.cardDescription = cardDescription
        self.segments = ContentSegment.normalized(segments)
        self.labelMode = labelMode
        self.showTitleOnCard = showTitleOnCard
        self.symbolName = symbolName
        self.imageAssetId = imageAssetId
        self.terminalDirectory = terminalDirectory
        self.terminalCommand = terminalCommand
        self.terminalShell = terminalShell
        self.showMiniTerminalOnCard = showMiniTerminalOnCard
        self.browserURL = browserURL
        self.browserExpandedFrame = browserExpandedFrame
        self.backgroundColorHex = backgroundColorHex
        self.foregroundColorHex = foregroundColorHex
        self.darkBackgroundColorHex = darkBackgroundColorHex
        self.darkForegroundColorHex = darkForegroundColorHex
        self.colorPresetId = colorPresetId
        self.appearance = appearance
        self.isDedicatedVisible = isDedicatedVisible
        self.hasBeenDisplayedOnCanvas = hasBeenDisplayedOnCanvas
        self.frame = frame
        self.zIndex = zIndex
        self.presets = Array(presets.prefix(CardPlaceholderPreset.maxPresetsPerCard))
        self.typePayload = typePayload ?? CardPayload.defaultPayload(for: cardType)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, profileId, cardType, title, cardDescription, segments
        case labelMode, showTitleOnCard, symbolName, imageAssetId
        case terminalDirectory, terminalCommand, terminalShell, showMiniTerminalOnCard
        case browserURL, browserExpandedFrame
        case backgroundColorHex, foregroundColorHex, darkBackgroundColorHex, darkForegroundColorHex, colorPresetId, appearance
        case isDedicatedVisible, hasBeenDisplayedOnCanvas, frame, zIndex
        case presets, typePayload
        case createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.profileId = try c.decode(UUID.self, forKey: .profileId)
        let decodedCardType = (try? c.decodeIfPresent(CardType.self, forKey: .cardType)) ?? .snippet
        self.cardType = decodedCardType
        self.title = try c.decode(String.self, forKey: .title)
        self.cardDescription = try c.decodeIfPresent(String.self, forKey: .cardDescription) ?? ""
        self.segments = ContentSegment.normalized(try c.decodeIfPresent([ContentSegment].self, forKey: .segments) ?? [])
        self.labelMode = try c.decodeIfPresent(LabelMode.self, forKey: .labelMode) ?? .text
        self.showTitleOnCard = try c.decodeIfPresent(Bool.self, forKey: .showTitleOnCard) ?? true
        self.symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName)
        self.imageAssetId = try c.decodeIfPresent(String.self, forKey: .imageAssetId)
        self.terminalDirectory = try c.decodeIfPresent(String.self, forKey: .terminalDirectory) ?? ""
        self.terminalCommand = try c.decodeIfPresent(String.self, forKey: .terminalCommand) ?? ""
        self.terminalShell = try c.decodeIfPresent(String.self, forKey: .terminalShell)
        self.showMiniTerminalOnCard = try c.decodeIfPresent(Bool.self, forKey: .showMiniTerminalOnCard) ?? false
        self.browserURL = try c.decodeIfPresent(String.self, forKey: .browserURL) ?? "https://google.com"
        self.browserExpandedFrame = try c.decodeIfPresent(StoredRect.self, forKey: .browserExpandedFrame)
        self.backgroundColorHex = try c.decodeIfPresent(String.self, forKey: .backgroundColorHex) ?? ColorPalette.themeDefault.backgroundHex
        self.foregroundColorHex = try c.decodeIfPresent(String.self, forKey: .foregroundColorHex) ?? ColorPalette.themeDefault.foregroundHex
        self.darkBackgroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkBackgroundColorHex)
        self.darkForegroundColorHex = try c.decodeIfPresent(String.self, forKey: .darkForegroundColorHex)
        self.colorPresetId = try c.decodeIfPresent(String.self, forKey: .colorPresetId)
        self.appearance = try c.decodeIfPresent(ElementAppearanceConfig.self, forKey: .appearance)
        self.isDedicatedVisible = try c.decodeIfPresent(Bool.self, forKey: .isDedicatedVisible) ?? true
        self.hasBeenDisplayedOnCanvas = try c.decodeIfPresent(Bool.self, forKey: .hasBeenDisplayedOnCanvas) ?? true
        self.frame = try c.decode(StoredRect.self, forKey: .frame)
        self.zIndex = try c.decodeIfPresent(Int.self, forKey: .zIndex) ?? 0
        self.presets = Array((try c.decodeIfPresent([CardPlaceholderPreset].self, forKey: .presets) ?? []).prefix(CardPlaceholderPreset.maxPresetsPerCard))
        self.typePayload = CardPayload.decodeFromContainer(c, forKey: .typePayload, cardType: decodedCardType)
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public var literalTextRuns: [String] {
        CardBehaviorRegistry.searchableLiteralRuns(in: self)
    }

    public var referencedCardIds: [UUID] {
        allOutgoingReferencedCardIds
    }

    /// Single canonical source for all outgoing references across Snippets, AI Tasks, Checklists, Launchers, and Macros.
    public var allOutgoingReferencedCardIds: [UUID] {
        CardBehaviorRegistry.outgoingReferencedCardIds(in: self)
    }

    public var hasDescription: Bool {
        !cardDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Canonical non-empty display title for any card, falling back to its card-type display name
    /// when the user leaves the optional title blank.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? cardType.displayName : trimmed
    }

    /// True when this card dynamically follows the active theme's Light/Dark default surface palette
    /// rather than a custom colored card preset or custom hex override (`colorPresetId == nil`).
    public var usesThemeDefaultSurface: Bool {
        surfaceColors.usesThemeDefaultSurface
    }

    /// Resolves the active Light or Dark background/foreground hex pair for this card under the active `ResolvedTheme`.
    public func resolvedColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        surfaceColors.resolvedColors(for: theme)
    }

    public func effectiveDarkColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        surfaceColors.effectiveDarkColors(for: theme)
    }

    public func effectiveLightColors(for theme: ResolvedTheme) -> (backgroundHex: String, foregroundHex: String) {
        surfaceColors.effectiveLightColors(for: theme)
    }

    /// Short display title truncated to 32 grapheme clusters without altering canonical title.
    /// Falls back to `cardType.displayName` when the user leaves a card intentionally untitled.
    public var displayShortTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return cardType.displayName }
        return UnicodeDisplayLimiter.truncate(trimmed, maxGraphemes: 32)
    }

    /// Fallback description text for embedded reference presentation (§9.1).
    public var embeddedReferenceSubtitle: String {
        let trimmed = cardDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return cardDescription }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle.isEmpty ? cardType.displayName : title
    }

    /// Canonical case-insensitive title comparator with stable UUID tie-breaker (§8.2, §10, §11).
    public static func compareByTitleAndID(_ lhs: Card, _ rhs: Card) -> Bool {
        let cmp = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
        if cmp != .orderedSame {
            return cmp == .orderedAscending
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

extension Card: CanvasColorCustomizable {
    public var elementDescription: String { cardDescription }
    public var canvasFrame: StoredRect { frame }
    public var elementDisplayTitle: String { displayTitle }
    public var elementTypeBadge: (symbol: String, label: String) {
        (cardType.badgeIconName, cardType.displayName)
    }

    public var surfaceColors: SurfaceColorAppearance {
        get {
            SurfaceColorAppearance(
                backgroundColorHex: backgroundColorHex,
                foregroundColorHex: foregroundColorHex,
                darkBackgroundColorHex: darkBackgroundColorHex,
                darkForegroundColorHex: darkForegroundColorHex,
                colorPresetId: colorPresetId
            )
        }
        set {
            backgroundColorHex = newValue.backgroundColorHex
            foregroundColorHex = newValue.foregroundColorHex
            darkBackgroundColorHex = newValue.darkBackgroundColorHex
            darkForegroundColorHex = newValue.darkForegroundColorHex
            colorPresetId = newValue.colorPresetId
        }
    }

    /// Canonical 3-state appearance binding (`workspace`, `theme(id)`, or `custom(spec)`).
    /// Seamlessly migrates pre-unified cards whose `appearance == nil` using legacy `colorPresetId`.
    public var effectiveAppearanceBinding: ElementAppearanceConfig {
        if let appearance { return appearance }
        return usesThemeDefaultSurface
            ? .workspaceDefault
            : ElementAppearanceConfig(source: .custom, customStyle: nil)
    }
}

// MARK: - Per-Profile Theme Configuration

/// Portable theme & surface configuration scoped to an individual `Profile` / workspace
/// so changing or customizing a theme affects only that profile.
public struct ProfileThemeSettings: Codable, Equatable, Hashable, Sendable {
    public var themeId: String
    public var surfaceEffect: SurfaceEffectPreference
    public var backdropTintLight: Double
    public var backdropTintDark: Double
    public var backdropBlurStyle: BackdropBlurStyle
    public var backdropBlurIntensity: Double
    public var runningGlowColorHex: String
    public var themeOverrides: ThemeOverrides
    public var hasUnsavedThemeEdits: Bool

    public init(
        themeId: String = ThemeCatalog.defaultThemeId,
        surfaceEffect: SurfaceEffectPreference = .themeDefault,
        backdropTintLight: Double = AppSettings.defaultBackdropTintLight,
        backdropTintDark: Double = AppSettings.defaultBackdropTintDark,
        backdropBlurStyle: BackdropBlurStyle = AppSettings.defaultBackdropBlurStyle,
        backdropBlurIntensity: Double = AppSettings.defaultBackdropBlurIntensity,
        runningGlowColorHex: String? = nil,
        themeOverrides: ThemeOverrides = ThemeOverrides(),
        hasUnsavedThemeEdits: Bool = false
    ) {
        self.themeId = themeId
        self.surfaceEffect = surfaceEffect
        self.backdropTintLight = max(0.0, min(0.60, backdropTintLight))
        self.backdropTintDark = max(0.0, min(0.60, backdropTintDark))
        self.backdropBlurStyle = backdropBlurStyle
        self.backdropBlurIntensity = max(0.0, min(1.0, backdropBlurIntensity))
        let fallbackGlow = runningGlowColorHex ?? ThemeCatalog.theme(id: themeId).defaultRunningGlowHex
        self.runningGlowColorHex = ColorPalette.normalizeHex(fallbackGlow)
        self.themeOverrides = themeOverrides
        self.hasUnsavedThemeEdits = hasUnsavedThemeEdits
    }

    public static func defaultSettings() -> ProfileThemeSettings {
        ProfileThemeSettings()
    }

    public static func forBuiltInTheme(
        id: String,
        backdropBlurStyle: BackdropBlurStyle = AppSettings.defaultBackdropBlurStyle,
        backdropBlurIntensity: Double = AppSettings.defaultBackdropBlurIntensity,
        backdropTintLight: Double = AppSettings.defaultBackdropTintLight,
        backdropTintDark: Double = AppSettings.defaultBackdropTintDark
    ) -> ProfileThemeSettings {
        let theme = ThemeCatalog.theme(id: id)
        return ProfileThemeSettings(
            themeId: theme.id,
            surfaceEffect: .themeDefault,
            backdropTintLight: backdropTintLight,
            backdropTintDark: backdropTintDark,
            backdropBlurStyle: backdropBlurStyle,
            backdropBlurIntensity: backdropBlurIntensity,
            runningGlowColorHex: theme.defaultRunningGlowHex,
            themeOverrides: ThemeOverrides(),
            hasUnsavedThemeEdits: false
        )
    }

    public init(from custom: CustomTheme) {
        self.init(
            themeId: custom.id,
            surfaceEffect: custom.surfaceEffect,
            backdropTintLight: custom.backdropTintLight,
            backdropTintDark: custom.backdropTintDark,
            backdropBlurStyle: custom.backdropBlurStyle,
            backdropBlurIntensity: custom.backdropBlurIntensity,
            runningGlowColorHex: custom.runningGlowColorHex,
            themeOverrides: custom.overrides,
            hasUnsavedThemeEdits: false
        )
    }

    public init(from settings: AppSettings) {
        self.init(
            themeId: settings.themeId,
            surfaceEffect: settings.surfaceEffect,
            backdropTintLight: settings.backdropTintLight,
            backdropTintDark: settings.backdropTintDark,
            backdropBlurStyle: settings.backdropBlurStyle,
            backdropBlurIntensity: settings.backdropBlurIntensity,
            runningGlowColorHex: settings.runningGlowColorHex,
            themeOverrides: settings.themeOverrides,
            hasUnsavedThemeEdits: settings.hasUnsavedThemeEdits
        )
    }

    public init(from portable: PortableSettings) {
        self.init(
            themeId: portable.themeId,
            surfaceEffect: portable.surfaceEffect,
            backdropTintLight: portable.backdropTintLight,
            backdropTintDark: portable.backdropTintDark,
            backdropBlurStyle: portable.backdropBlurStyle,
            backdropBlurIntensity: portable.backdropBlurIntensity,
            runningGlowColorHex: portable.runningGlowColorHex,
            themeOverrides: portable.themeOverrides,
            hasUnsavedThemeEdits: portable.hasUnsavedThemeEdits
        )
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let themeId = try c.decodeIfPresent(String.self, forKey: .themeId) ?? ThemeCatalog.defaultThemeId
        let surfaceEffect = try c.decodeIfPresent(SurfaceEffectPreference.self, forKey: .surfaceEffect) ?? .themeDefault
        let backdropTintLight = try c.decodeIfPresent(Double.self, forKey: .backdropTintLight) ?? AppSettings.defaultBackdropTintLight
        let backdropTintDark = try c.decodeIfPresent(Double.self, forKey: .backdropTintDark) ?? AppSettings.defaultBackdropTintDark
        let backdropBlurStyle = try c.decodeIfPresent(BackdropBlurStyle.self, forKey: .backdropBlurStyle) ?? AppSettings.defaultBackdropBlurStyle
        let backdropBlurIntensity = try c.decodeIfPresent(Double.self, forKey: .backdropBlurIntensity) ?? AppSettings.defaultBackdropBlurIntensity
        let runningGlowColorHex = try c.decodeIfPresent(String.self, forKey: .runningGlowColorHex)
        let themeOverrides = try c.decodeIfPresent(ThemeOverrides.self, forKey: .themeOverrides) ?? ThemeOverrides()
        let hasUnsavedThemeEdits = try c.decodeIfPresent(Bool.self, forKey: .hasUnsavedThemeEdits) ?? false
        self.init(
            themeId: themeId,
            surfaceEffect: surfaceEffect,
            backdropTintLight: backdropTintLight,
            backdropTintDark: backdropTintDark,
            backdropBlurStyle: backdropBlurStyle,
            backdropBlurIntensity: backdropBlurIntensity,
            runningGlowColorHex: runningGlowColorHex,
            themeOverrides: themeOverrides,
            hasUnsavedThemeEdits: hasUnsavedThemeEdits
        )
    }
}

// MARK: - Profile

public struct Profile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public static let defaultMasterListSize = CGSize(width: 320, height: 520)
    public static let minimumMasterListSize = CGSize(width: 260, height: 200)

    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var creationOrder: Int
    public var masterListFrame: StoredRect
    public var masterListScrollOffset: Double
    public var appBindings: [AppBindingRule]
    public var themeSettings: ProfileThemeSettings?

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        creationOrder: Int = 0,
        masterListFrame: StoredRect = StoredRect(x: 920, y: 48, width: 320, height: 520),
        masterListScrollOffset: Double = 0,
        appBindings: [AppBindingRule] = [],
        themeSettings: ProfileThemeSettings? = nil
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.creationOrder = creationOrder
        self.masterListFrame = masterListFrame
        self.masterListScrollOffset = masterListScrollOffset
        self.appBindings = appBindings
        self.themeSettings = themeSettings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.creationOrder = try c.decodeIfPresent(Int.self, forKey: .creationOrder) ?? 0
        self.masterListFrame = try c.decodeIfPresent(StoredRect.self, forKey: .masterListFrame)
            ?? StoredRect(x: 920, y: 48, width: 320, height: 520)
        self.masterListScrollOffset = try c.decodeIfPresent(Double.self, forKey: .masterListScrollOffset) ?? 0
        self.appBindings = try c.decodeIfPresent([AppBindingRule].self, forKey: .appBindings) ?? []
        self.themeSettings = try c.decodeIfPresent(ProfileThemeSettings.self, forKey: .themeSettings)
    }
}

// MARK: - Recoverable Editing Drafts

public struct CardDraft: Codable, Equatable, Hashable, Sendable {
    public var cardId: UUID
    public var profileId: UUID
    /// Stores an unfinished / invalid title draft (e.g. empty or whitespace-only) without corrupting Card.title.
    public var unfinishedTitle: String?
    public var updatedAt: Date

    public init(
        cardId: UUID,
        profileId: UUID,
        unfinishedTitle: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.cardId = cardId
        self.profileId = profileId
        self.unfinishedTitle = unfinishedTitle
        self.updatedAt = updatedAt
    }

    public var isEmpty: Bool {
        unfinishedTitle == nil
    }
}

// MARK: - Global Shortcut & App Settings

public struct GlobalShortcut: Codable, Equatable, Hashable, Sendable {
    /// Virtual key code (Carbon/CGKeyCode), e.g., 49 = Space.
    public var keyCode: UInt32
    /// Carbon modifier mask (controlKey=4096, optionKey=2048, shiftKey=512, cmdKey=256).
    public var carbonModifiers: UInt32

    public static let controlMask: UInt32 = 1 << 12 // Carbon controlKey (0x1000 = 4096)
    public static let optionMask: UInt32  = 1 << 11 // Carbon optionKey  (0x0800 = 2048)
    public static let shiftMask: UInt32   = 1 << 9  // Carbon shiftKey   (0x0200 = 512)
    public static let commandMask: UInt32 = 1 << 8  // Carbon cmdKey     (0x0100 = 256)

    /// Default Control–Space (suggested in spec §4.1).
    public static let defaultShortcut = GlobalShortcut(
        keyCode: 49,
        carbonModifiers: controlMask
    )

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    public var hasControl: Bool { (carbonModifiers & Self.controlMask) != 0 }
    public var hasOption: Bool  { (carbonModifiers & Self.optionMask) != 0 }
    public var hasShift: Bool   { (carbonModifiers & Self.shiftMask) != 0 }
    public var hasCommand: Bool { (carbonModifiers & Self.commandMask) != 0 }

    public var isDefaultControlSpace: Bool {
        keyCode == 49 && carbonModifiers == Self.controlMask
    }

    public var isCommandSpace: Bool {
        keyCode == 49 && carbonModifiers == Self.commandMask
    }
}

public enum AppearancePreference: String, Codable, CaseIterable, Hashable, Sendable {
    case system
    case light
    case dark

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

public enum BackdropBlurStyle: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case none
    case clearFrost
    case appleVibrancy
    case softMist
    case cinemaBokeh
    case etchedGlass

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .clearFrost: return "Clear Frost"
        case .appleVibrancy: return "Vibrant Glass"
        case .softMist: return "Soft Mist"
        case .cinemaBokeh: return "Cinema Bokeh"
        case .etchedGlass: return "Etched Glass"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "eye"
        case .clearFrost: return "sparkles.rectangle.stack"
        case .appleVibrancy: return "wand.and.rays"
        case .softMist: return "cloud.fog"
        case .cinemaBokeh: return "camera.aperture"
        case .etchedGlass: return "square.dotted"
        }
    }

    public var shortDescription: String {
        switch self {
        case .none: return "Crisp unblurred desktop with tint only"
        case .clearFrost: return "Pure tint-free optical frosted glass blur"
        case .appleVibrancy: return "Vivid color-boosted luminous glass blur"
        case .softMist: return "Light 5 px soft-focus atmospheric veil"
        case .cinemaBokeh: return "Deep 35 px painterly blur with subtle vignette"
        case .etchedGlass: return "Matte sandblasted frost with tactile micro-grain"
        }
    }

    public var detailedDescription: String {
        switch self {
        case .none:
            return "Leaves desktop windows razor-sharp behind your cards, applying only your Light or Dark tint slider."
        case .clearFrost:
            return "Balanced, neutral optical glass blur that melts background text cleanly without shifting desktop colors."
        case .appleVibrancy:
            return "Boosts underlying wallpaper and window color saturation with a luminous glass sheen that pops through the tint veil."
        case .softMist:
            return "Delicate, low-radius soft focus with an airy atmospheric haze—calms visual clutter while keeping window structure recognizable."
        case .cinemaBokeh:
            return "Wide, deep painterly blur with a gentle edge vignette that melts entire desktop windows into calm abstract color pools."
        case .etchedGlass:
            return "Architectural matte sandblasted glass layered with crisp Retina micro-etch grain and muted color saturation."
        }
    }

    public var tags: [String] {
        switch self {
        case .none: return ["0 px Blur", "Sharp Desktop", "Zero GPU Blur"]
        case .clearFrost: return ["Balanced Blur", "True Color", "Crisp Glass"]
        case .appleVibrancy: return ["2× Color Boost", "Luminous Sheen", "Rich Vibrancy"]
        case .softMist: return ["Light Soft-Focus", "Airy Haze", "Fastest Blur"]
        case .cinemaBokeh: return ["Deep Melt", "Lens Vignette", "Max Separation"]
        case .etchedGlass: return ["Sandblasted Grain", "Matte Frost", "Architectural"]
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "clearFrost"
        switch raw {
        case "none": self = .none
        case "clearFrost", "frostedGlass": self = .clearFrost
        case "appleVibrancy", "liquidGlass": self = .appleVibrancy
        case "softMist": self = .softMist
        case "cinemaBokeh", "cinemaGlass": self = .cinemaBokeh
        case "etchedGlass": self = .etchedGlass
        default: self = .clearFrost
        }
    }
}

/// Optional live or saved per-theme visual overrides layered cleanly over a base `AppTheme`.
/// Includes dedicated composable defaults for Cards (`cardDefaults`) and Spatial Zones (`zoneDefaults`).
public struct ThemeOverrides: Codable, Equatable, Hashable, Sendable {
    public var lightAccentHex: String?
    public var darkAccentHex: String?
    public var lightPanelSurfaceHex: String?
    public var darkPanelSurfaceHex: String?
    public var lightBackdropScrimHex: String?
    public var darkBackdropScrimHex: String?
    public var cardCornerRadius: Double?
    public var titleFontStyle: ThemeFontStyle?
    public var cardDefaults: ComponentAppearanceSpec?
    public var zoneDefaults: ComponentAppearanceSpec?

    public init(
        lightAccentHex: String? = nil,
        darkAccentHex: String? = nil,
        lightPanelSurfaceHex: String? = nil,
        darkPanelSurfaceHex: String? = nil,
        lightBackdropScrimHex: String? = nil,
        darkBackdropScrimHex: String? = nil,
        cardCornerRadius: Double? = nil,
        titleFontStyle: ThemeFontStyle? = nil,
        cardDefaults: ComponentAppearanceSpec? = nil,
        zoneDefaults: ComponentAppearanceSpec? = nil
    ) {
        self.lightAccentHex = lightAccentHex
        self.darkAccentHex = darkAccentHex
        self.lightPanelSurfaceHex = lightPanelSurfaceHex
        self.darkPanelSurfaceHex = darkPanelSurfaceHex
        self.lightBackdropScrimHex = lightBackdropScrimHex
        self.darkBackdropScrimHex = darkBackdropScrimHex
        self.cardCornerRadius = cardCornerRadius
        self.titleFontStyle = titleFontStyle
        self.cardDefaults = cardDefaults
        self.zoneDefaults = zoneDefaults
    }

    public var isEmpty: Bool {
        lightAccentHex == nil &&
        darkAccentHex == nil &&
        lightPanelSurfaceHex == nil &&
        darkPanelSurfaceHex == nil &&
        lightBackdropScrimHex == nil &&
        darkBackdropScrimHex == nil &&
        cardCornerRadius == nil &&
        titleFontStyle == nil &&
        (cardDefaults?.isEmpty ?? true) &&
        (zoneDefaults?.isEmpty ?? true)
    }
}

/// User-authored saved theme stored in "My Themes" (`AppSettings.customThemes`).
public struct CustomTheme: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var baseThemeId: String
    public var surfaceEffect: SurfaceEffectPreference
    public var backdropBlurStyle: BackdropBlurStyle
    public var backdropBlurIntensity: Double
    public var backdropTintLight: Double
    public var backdropTintDark: Double
    public var runningGlowColorHex: String
    public var overrides: ThemeOverrides
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = "custom-\(UUID().uuidString)",
        name: String,
        baseThemeId: String,
        surfaceEffect: SurfaceEffectPreference = .themeDefault,
        backdropBlurStyle: BackdropBlurStyle = AppSettings.defaultBackdropBlurStyle,
        backdropBlurIntensity: Double = AppSettings.defaultBackdropBlurIntensity,
        backdropTintLight: Double = AppSettings.defaultBackdropTintLight,
        backdropTintDark: Double = AppSettings.defaultBackdropTintDark,
        runningGlowColorHex: String = "#3B82F6",
        overrides: ThemeOverrides = ThemeOverrides(),
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.baseThemeId = baseThemeId
        self.surfaceEffect = surfaceEffect
        self.backdropBlurStyle = backdropBlurStyle
        self.backdropBlurIntensity = max(0.0, min(1.0, backdropBlurIntensity))
        self.backdropTintLight = max(0.0, min(0.60, backdropTintLight))
        self.backdropTintDark = max(0.0, min(0.60, backdropTintDark))
        self.runningGlowColorHex = ColorPalette.normalizeHex(runningGlowColorHex)
        self.overrides = overrides
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum ReadingTextScale: String, Codable, CaseIterable, Hashable, Sendable {
    case standard
    case large
    case extraLarge

    public var displayName: String {
        switch self {
        case .standard: return "Standard"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    public var multiplier: Double {
        switch self {
        case .standard: return 1.0
        case .large: return 1.18
        case .extraLarge: return 1.36
        }
    }
}

public struct AppSettings: Codable, Equatable, Hashable, Sendable {
    public var lastSelectedProfileId: UUID?
    public var shortcut: GlobalShortcut
    public var launchAtLogin: Bool
    public var showInDock: Bool
    public var autoPasteEnabled: Bool
    public var appearancePreference: AppearancePreference
    public var themeId: String
    public var surfaceEffect: SurfaceEffectPreference
    public var backdropTintLight: Double
    public var backdropTintDark: Double
    public var backdropBlurStyle: BackdropBlurStyle
    public var backdropBlurIntensity: Double
    public var runningGlowColorHex: String
    public var themeOverrides: ThemeOverrides
    public var customThemes: [CustomTheme]
    public var hasUnsavedThemeEdits: Bool
    public var recentCardTypes: [CardType]
    public var readingTextScale: ReadingTextScale
    public var editorFrame: StoredRect?

    // Machine-local Wave 1–3 mirrors (persisted strictly in `local_device_state`, never synced/exported)
    public var holdToPeekEnabled: Bool
    public var holdToPeekMs: Int
    public var peekShortcut: GlobalShortcut?
    public var autoSwitchProfiles: Bool
    public var restorePinsOnLaunch: Bool
    public var customCLIAgents: [CustomCLIAgentProfile]
    public var hasCompletedOnboarding: Bool
    public var developerMode: Bool

    public static let defaultBackdropTintLight: Double = 0.20
    public static let defaultBackdropTintDark: Double = 0.25
    public static let defaultBackdropBlurStyle: BackdropBlurStyle = .none
    public static let defaultBackdropBlurIntensity: Double = 0.50

    public init(
        lastSelectedProfileId: UUID? = nil,
        shortcut: GlobalShortcut = .defaultShortcut,
        launchAtLogin: Bool = false,
        showInDock: Bool = false,
        autoPasteEnabled: Bool = true,
        appearancePreference: AppearancePreference = .system,
        themeId: String = ThemeCatalog.defaultThemeId,
        surfaceEffect: SurfaceEffectPreference = .themeDefault,
        backdropTintLight: Double = AppSettings.defaultBackdropTintLight,
        backdropTintDark: Double = AppSettings.defaultBackdropTintDark,
        backdropBlurStyle: BackdropBlurStyle = AppSettings.defaultBackdropBlurStyle,
        backdropBlurIntensity: Double = AppSettings.defaultBackdropBlurIntensity,
        runningGlowColorHex: String = "#3B82F6",
        themeOverrides: ThemeOverrides = ThemeOverrides(),
        customThemes: [CustomTheme] = [],
        hasUnsavedThemeEdits: Bool = false,
        recentCardTypes: [CardType] = CardType.allCases,
        readingTextScale: ReadingTextScale = .standard,
        editorFrame: StoredRect? = nil,
        holdToPeekEnabled: Bool = true,
        holdToPeekMs: Int = 550,
        peekShortcut: GlobalShortcut? = nil,
        autoSwitchProfiles: Bool = true,
        restorePinsOnLaunch: Bool = true,
        customCLIAgents: [CustomCLIAgentProfile] = [],
        hasCompletedOnboarding: Bool = false,
        developerMode: Bool = false
    ) {
        self.lastSelectedProfileId = lastSelectedProfileId
        self.shortcut = shortcut
        self.launchAtLogin = launchAtLogin
        self.showInDock = showInDock
        self.autoPasteEnabled = autoPasteEnabled
        self.appearancePreference = appearancePreference
        self.themeId = themeId
        self.surfaceEffect = surfaceEffect
        self.backdropTintLight = max(0.0, min(0.60, backdropTintLight))
        self.backdropTintDark = max(0.0, min(0.60, backdropTintDark))
        self.backdropBlurStyle = backdropBlurStyle
        self.backdropBlurIntensity = max(0.0, min(1.0, backdropBlurIntensity))
        self.runningGlowColorHex = runningGlowColorHex
        self.themeOverrides = themeOverrides
        self.customThemes = customThemes
        self.hasUnsavedThemeEdits = hasUnsavedThemeEdits
        self.recentCardTypes = recentCardTypes
        self.readingTextScale = readingTextScale
        self.editorFrame = editorFrame
        self.holdToPeekEnabled = holdToPeekEnabled
        self.holdToPeekMs = max(350, min(1000, holdToPeekMs))
        self.peekShortcut = peekShortcut
        self.autoSwitchProfiles = autoSwitchProfiles
        self.restorePinsOnLaunch = restorePinsOnLaunch
        self.customCLIAgents = customCLIAgents
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.developerMode = developerMode
    }

    private enum CodingKeys: String, CodingKey {
        case lastSelectedProfileId, shortcut, launchAtLogin, showInDock, autoPasteEnabled
        case appearancePreference, themeId, surfaceEffect
        case backdropTintLight, backdropTintDark, backdropBlurStyle, backdropBlurIntensity
        case runningGlowColorHex, themeOverrides, customThemes, hasUnsavedThemeEdits
        case recentCardTypes, readingTextScale, editorFrame
        case holdToPeekEnabled, holdToPeekMs, peekShortcut, autoSwitchProfiles, restorePinsOnLaunch
        case customCLIAgents, hasCompletedOnboarding, developerMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lastSelectedProfileId = try c.decodeIfPresent(UUID.self, forKey: .lastSelectedProfileId)
        self.shortcut = try c.decodeIfPresent(GlobalShortcut.self, forKey: .shortcut) ?? .defaultShortcut
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        self.showInDock = try c.decodeIfPresent(Bool.self, forKey: .showInDock) ?? false
        self.autoPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPasteEnabled) ?? true
        self.appearancePreference = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearancePreference) ?? .system
        self.themeId = try c.decodeIfPresent(String.self, forKey: .themeId) ?? ThemeCatalog.defaultThemeId
        self.surfaceEffect = try c.decodeIfPresent(SurfaceEffectPreference.self, forKey: .surfaceEffect) ?? .themeDefault
        let decodedLight = try c.decodeIfPresent(Double.self, forKey: .backdropTintLight) ?? AppSettings.defaultBackdropTintLight
        let decodedDark = try c.decodeIfPresent(Double.self, forKey: .backdropTintDark) ?? AppSettings.defaultBackdropTintDark
        let decodedBlurStyle = try c.decodeIfPresent(BackdropBlurStyle.self, forKey: .backdropBlurStyle) ?? AppSettings.defaultBackdropBlurStyle
        let decodedBlur = try c.decodeIfPresent(Double.self, forKey: .backdropBlurIntensity) ?? AppSettings.defaultBackdropBlurIntensity
        self.backdropTintLight = max(0.0, min(0.60, decodedLight))
        self.backdropTintDark = max(0.0, min(0.60, decodedDark))
        self.backdropBlurStyle = decodedBlurStyle
        self.backdropBlurIntensity = max(0.0, min(1.0, decodedBlur))
        self.runningGlowColorHex = try c.decodeIfPresent(String.self, forKey: .runningGlowColorHex) ?? "#3B82F6"
        self.themeOverrides = try c.decodeIfPresent(ThemeOverrides.self, forKey: .themeOverrides) ?? ThemeOverrides()
        self.customThemes = try c.decodeIfPresent([CustomTheme].self, forKey: .customThemes) ?? []
        self.hasUnsavedThemeEdits = try c.decodeIfPresent(Bool.self, forKey: .hasUnsavedThemeEdits) ?? false
        let decodedRecents = (try? c.decodeIfPresent([CardType].self, forKey: .recentCardTypes)) ?? CardType.allCases
        self.recentCardTypes = decodedRecents.isEmpty ? CardType.allCases : decodedRecents
        self.readingTextScale = try c.decodeIfPresent(ReadingTextScale.self, forKey: .readingTextScale) ?? .standard
        self.editorFrame = try c.decodeIfPresent(StoredRect.self, forKey: .editorFrame)
        self.holdToPeekEnabled = try c.decodeIfPresent(Bool.self, forKey: .holdToPeekEnabled) ?? true
        let peekMs = try c.decodeIfPresent(Int.self, forKey: .holdToPeekMs) ?? 550
        self.holdToPeekMs = max(350, min(1000, peekMs))
        self.peekShortcut = try c.decodeIfPresent(GlobalShortcut.self, forKey: .peekShortcut)
        self.autoSwitchProfiles = try c.decodeIfPresent(Bool.self, forKey: .autoSwitchProfiles) ?? true
        self.restorePinsOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .restorePinsOnLaunch) ?? true
        self.customCLIAgents = try c.decodeIfPresent([CustomCLIAgentProfile].self, forKey: .customCLIAgents) ?? []
        self.hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        self.developerMode = try c.decodeIfPresent(Bool.self, forKey: .developerMode) ?? false
    }
}

// MARK: - Root Store Snapshot & Portable / Machine-Local Split (STO03)

/// Portable visual & workspace preferences persisted inside `store.json` and `.summon.json` exports.
/// Excludes strictly machine-local settings (`shortcut`, `launchAtLogin`, `showInDock`, `autoPasteEnabled`, `lastSelectedProfileId`).
public struct PortableSettings: Codable, Equatable, Hashable, Sendable {
    public var appearancePreference: AppearancePreference
    public var themeId: String
    public var surfaceEffect: SurfaceEffectPreference
    public var backdropTintLight: Double
    public var backdropTintDark: Double
    public var backdropBlurStyle: BackdropBlurStyle
    public var backdropBlurIntensity: Double
    public var runningGlowColorHex: String
    public var themeOverrides: ThemeOverrides
    public var customThemes: [CustomTheme]
    public var hasUnsavedThemeEdits: Bool
    public var recentCardTypes: [CardType]
    public var readingTextScale: ReadingTextScale
    public var editorFrame: StoredRect?

    public init(
        appearancePreference: AppearancePreference = .system,
        themeId: String = ThemeCatalog.defaultThemeId,
        surfaceEffect: SurfaceEffectPreference = .themeDefault,
        backdropTintLight: Double = AppSettings.defaultBackdropTintLight,
        backdropTintDark: Double = AppSettings.defaultBackdropTintDark,
        backdropBlurStyle: BackdropBlurStyle = AppSettings.defaultBackdropBlurStyle,
        backdropBlurIntensity: Double = AppSettings.defaultBackdropBlurIntensity,
        runningGlowColorHex: String = "#3B82F6",
        themeOverrides: ThemeOverrides = ThemeOverrides(),
        customThemes: [CustomTheme] = [],
        hasUnsavedThemeEdits: Bool = false,
        recentCardTypes: [CardType] = CardType.allCases,
        readingTextScale: ReadingTextScale = .standard,
        editorFrame: StoredRect? = nil
    ) {
        self.appearancePreference = appearancePreference
        self.themeId = themeId
        self.surfaceEffect = surfaceEffect
        self.backdropTintLight = max(0.0, min(0.60, backdropTintLight))
        self.backdropTintDark = max(0.0, min(0.60, backdropTintDark))
        self.backdropBlurStyle = backdropBlurStyle
        self.backdropBlurIntensity = max(0.0, min(1.0, backdropBlurIntensity))
        self.runningGlowColorHex = runningGlowColorHex
        self.themeOverrides = themeOverrides
        self.customThemes = customThemes
        self.hasUnsavedThemeEdits = hasUnsavedThemeEdits
        self.recentCardTypes = recentCardTypes.isEmpty ? CardType.allCases : recentCardTypes
        self.readingTextScale = readingTextScale
        self.editorFrame = editorFrame
    }

    public init(from settings: AppSettings) {
        self.init(
            appearancePreference: settings.appearancePreference,
            themeId: settings.themeId,
            surfaceEffect: settings.surfaceEffect,
            backdropTintLight: settings.backdropTintLight,
            backdropTintDark: settings.backdropTintDark,
            backdropBlurStyle: settings.backdropBlurStyle,
            backdropBlurIntensity: settings.backdropBlurIntensity,
            runningGlowColorHex: settings.runningGlowColorHex,
            themeOverrides: settings.themeOverrides,
            customThemes: settings.customThemes,
            hasUnsavedThemeEdits: settings.hasUnsavedThemeEdits,
            recentCardTypes: settings.recentCardTypes,
            readingTextScale: settings.readingTextScale,
            editorFrame: settings.editorFrame
        )
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let appearancePreference = try c.decodeIfPresent(AppearancePreference.self, forKey: .appearancePreference) ?? .system
        let themeId = try c.decodeIfPresent(String.self, forKey: .themeId) ?? ThemeCatalog.defaultThemeId
        let surfaceEffect = try c.decodeIfPresent(SurfaceEffectPreference.self, forKey: .surfaceEffect) ?? .themeDefault
        let backdropTintLight = try c.decodeIfPresent(Double.self, forKey: .backdropTintLight) ?? AppSettings.defaultBackdropTintLight
        let backdropTintDark = try c.decodeIfPresent(Double.self, forKey: .backdropTintDark) ?? AppSettings.defaultBackdropTintDark
        let backdropBlurStyle = try c.decodeIfPresent(BackdropBlurStyle.self, forKey: .backdropBlurStyle) ?? AppSettings.defaultBackdropBlurStyle
        let backdropBlurIntensity = try c.decodeIfPresent(Double.self, forKey: .backdropBlurIntensity) ?? AppSettings.defaultBackdropBlurIntensity
        let runningGlowColorHex = try c.decodeIfPresent(String.self, forKey: .runningGlowColorHex) ?? "#3B82F6"
        let themeOverrides = try c.decodeIfPresent(ThemeOverrides.self, forKey: .themeOverrides) ?? ThemeOverrides()
        let customThemes = try c.decodeIfPresent([CustomTheme].self, forKey: .customThemes) ?? []
        let hasUnsavedThemeEdits = try c.decodeIfPresent(Bool.self, forKey: .hasUnsavedThemeEdits) ?? false
        let decodedRecents = (try? c.decodeIfPresent([CardType].self, forKey: .recentCardTypes)) ?? CardType.allCases
        let recentCardTypes = decodedRecents.isEmpty ? CardType.allCases : decodedRecents
        let readingTextScale = try c.decodeIfPresent(ReadingTextScale.self, forKey: .readingTextScale) ?? .standard
        let editorFrame = try c.decodeIfPresent(StoredRect.self, forKey: .editorFrame)
        self.init(
            appearancePreference: appearancePreference,
            themeId: themeId,
            surfaceEffect: surfaceEffect,
            backdropTintLight: backdropTintLight,
            backdropTintDark: backdropTintDark,
            backdropBlurStyle: backdropBlurStyle,
            backdropBlurIntensity: backdropBlurIntensity,
            runningGlowColorHex: runningGlowColorHex,
            themeOverrides: themeOverrides,
            customThemes: customThemes,
            hasUnsavedThemeEdits: hasUnsavedThemeEdits,
            recentCardTypes: recentCardTypes,
            readingTextScale: readingTextScale,
            editorFrame: editorFrame
        )
    }

    public func applying(to base: AppSettings) -> AppSettings {
        var copy = base
        copy.appearancePreference = appearancePreference
        copy.themeId = themeId
        copy.surfaceEffect = surfaceEffect
        copy.backdropTintLight = backdropTintLight
        copy.backdropTintDark = backdropTintDark
        copy.backdropBlurStyle = backdropBlurStyle
        copy.backdropBlurIntensity = backdropBlurIntensity
        copy.runningGlowColorHex = runningGlowColorHex
        copy.themeOverrides = themeOverrides
        copy.customThemes = customThemes
        copy.hasUnsavedThemeEdits = hasUnsavedThemeEdits
        copy.recentCardTypes = recentCardTypes
        copy.readingTextScale = readingTextScale
        copy.editorFrame = editorFrame
        return copy
    }
}

/// Portable workspace payload written to `store.json` (omits strictly machine-local settings and drafts).
public struct PortableStoreSnapshot: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var profiles: [Profile]
    public var zones: [SpatialZone]
    public var cards: [Card]
    public var settings: PortableSettings

    public init(
        schemaVersion: Int = CanvasStoreSnapshot.currentSchemaVersion,
        profiles: [Profile],
        zones: [SpatialZone] = [],
        cards: [Card],
        settings: PortableSettings = PortableSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
        self.zones = zones
        self.cards = cards
        self.settings = settings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? CanvasStoreSnapshot.currentSchemaVersion
        self.profiles = try c.decode([Profile].self, forKey: .profiles)
        self.zones = try c.decodeIfPresent([SpatialZone].self, forKey: .zones) ?? []
        self.cards = try c.decode([Card].self, forKey: .cards)
        self.settings = try c.decodeIfPresent(PortableSettings.self, forKey: .settings) ?? PortableSettings()
    }
}

public struct WindowsShortcut: Codable, Equatable, Hashable, Sendable {
    public var accelerator: String

    public init(accelerator: String = "Control+Space") {
        self.accelerator = accelerator
    }
}

public struct ShortcutsByOS: Codable, Equatable, Hashable, Sendable {
    public var macos: GlobalShortcut?
    public var windows: WindowsShortcut?

    public init(macos: GlobalShortcut? = .defaultShortcut, windows: WindowsShortcut? = nil) {
        self.macos = macos
        self.windows = windows
    }
}

/// Per-device local overrides & machine-local state for an individual card (never synced or exported).
public struct CardLocalOverride: Codable, Equatable, Hashable, Sendable {
    public var terminalDirectoryOverride: String?
    public var terminalShellOverride: String?
    /// Security-scoped bookmarks keyed by `"workingDir"` or `FileBoardItem.id.uuidString` (base64).
    public var bookmarksByKey: [String: String]
    /// Last-used placeholder values keyed by canonical lowercase placeholder key.
    public var lastPlaceholderValues: [String: String]
    /// Last 5 distinct recent values per canonical placeholder key.
    public var recentPlaceholderValues: [String: [String]]
    /// Tear-Off Pinned window geometry, opacity, Click-Through, and capture-exclusion state.
    public var pinnedState: PinnedCardLocalState?

    public init(
        terminalDirectoryOverride: String? = nil,
        terminalShellOverride: String? = nil,
        bookmarksByKey: [String: String] = [:],
        lastPlaceholderValues: [String: String] = [:],
        recentPlaceholderValues: [String: [String]] = [:],
        pinnedState: PinnedCardLocalState? = nil
    ) {
        self.terminalDirectoryOverride = terminalDirectoryOverride
        self.terminalShellOverride = terminalShellOverride
        self.bookmarksByKey = bookmarksByKey
        self.lastPlaceholderValues = lastPlaceholderValues
        self.recentPlaceholderValues = recentPlaceholderValues
        self.pinnedState = pinnedState
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.terminalDirectoryOverride = try c.decodeIfPresent(String.self, forKey: .terminalDirectoryOverride)
        self.terminalShellOverride = try c.decodeIfPresent(String.self, forKey: .terminalShellOverride)
        self.bookmarksByKey = try c.decodeIfPresent([String: String].self, forKey: .bookmarksByKey) ?? [:]
        self.lastPlaceholderValues = try c.decodeIfPresent([String: String].self, forKey: .lastPlaceholderValues) ?? [:]
        self.recentPlaceholderValues = try c.decodeIfPresent([String: [String]].self, forKey: .recentPlaceholderValues) ?? [:]
        self.pinnedState = try c.decodeIfPresent(PinnedCardLocalState.self, forKey: .pinnedState)
    }

    public var isEmpty: Bool {
        let dirEmpty = terminalDirectoryOverride?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        let shellEmpty = terminalShellOverride?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        return dirEmpty && shellEmpty && bookmarksByKey.isEmpty && lastPlaceholderValues.isEmpty && recentPlaceholderValues.isEmpty && pinnedState == nil
    }
}

/// Strictly machine-local preferences, per-device card overrides, and unfinished drafts persisted in `local_device_state`.
/// Never exported in `.summon.json` and written independently from portable tables.
public struct LocalDeviceSettings: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var shortcutsByOS: ShortcutsByOS
    public var launchAtLogin: Bool
    public var showInDockOrTaskbar: Bool
    public var autoPasteEnabled: Bool
    public var defaultTerminalShell: String?
    public var terminalCtrlCCopiesWhenSelected: Bool
    public var lastSelectedProfileId: UUID?
    public var holdToPeekEnabled: Bool
    public var holdToPeekMs: Int
    public var peekShortcutsByOS: ShortcutsByOS
    public var autoSwitchProfiles: Bool
    public var restorePinsOnLaunch: Bool
    public var cachedProUnlocked: Bool
    public var customCLIAgents: [CustomCLIAgentProfile]
    public var hasCompletedOnboarding: Bool
    public var developerMode: Bool
    /// Keyed by canonical uppercase `Card.id.uuidString` for 1:1 Swift ↔ TypeScript JSON compatibility.
    public var cardLocalOverrides: [String: CardLocalOverride]
    public var drafts: [CardDraft]

    public init(
        schemaVersion: Int = LocalDeviceSettings.currentSchemaVersion,
        shortcutsByOS: ShortcutsByOS = ShortcutsByOS(macos: .defaultShortcut, windows: nil),
        launchAtLogin: Bool = false,
        showInDockOrTaskbar: Bool = false,
        autoPasteEnabled: Bool = true,
        defaultTerminalShell: String? = nil,
        terminalCtrlCCopiesWhenSelected: Bool = true,
        lastSelectedProfileId: UUID? = nil,
        holdToPeekEnabled: Bool = true,
        holdToPeekMs: Int = 550,
        peekShortcutsByOS: ShortcutsByOS = ShortcutsByOS(macos: nil, windows: nil),
        autoSwitchProfiles: Bool = true,
        restorePinsOnLaunch: Bool = true,
        cachedProUnlocked: Bool = false,
        customCLIAgents: [CustomCLIAgentProfile] = [],
        hasCompletedOnboarding: Bool = false,
        developerMode: Bool = false,
        cardLocalOverrides: [String: CardLocalOverride] = [:],
        drafts: [CardDraft] = []
    ) {
        self.schemaVersion = schemaVersion
        self.shortcutsByOS = shortcutsByOS
        self.launchAtLogin = launchAtLogin
        self.showInDockOrTaskbar = showInDockOrTaskbar
        self.autoPasteEnabled = autoPasteEnabled
        self.defaultTerminalShell = defaultTerminalShell
        self.terminalCtrlCCopiesWhenSelected = terminalCtrlCCopiesWhenSelected
        self.lastSelectedProfileId = lastSelectedProfileId
        self.holdToPeekEnabled = holdToPeekEnabled
        self.holdToPeekMs = max(350, min(1000, holdToPeekMs))
        self.peekShortcutsByOS = peekShortcutsByOS
        self.autoSwitchProfiles = autoSwitchProfiles
        self.restorePinsOnLaunch = restorePinsOnLaunch
        self.cachedProUnlocked = cachedProUnlocked
        self.customCLIAgents = customCLIAgents
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.developerMode = developerMode
        self.cardLocalOverrides = cardLocalOverrides
        self.drafts = drafts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.shortcutsByOS = try c.decodeIfPresent(ShortcutsByOS.self, forKey: .shortcutsByOS) ?? ShortcutsByOS(macos: .defaultShortcut, windows: nil)
        self.launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        self.showInDockOrTaskbar = try c.decodeIfPresent(Bool.self, forKey: .showInDockOrTaskbar) ?? false
        self.autoPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPasteEnabled) ?? true
        self.defaultTerminalShell = try c.decodeIfPresent(String.self, forKey: .defaultTerminalShell)
        self.terminalCtrlCCopiesWhenSelected = try c.decodeIfPresent(Bool.self, forKey: .terminalCtrlCCopiesWhenSelected) ?? true
        self.lastSelectedProfileId = try c.decodeIfPresent(UUID.self, forKey: .lastSelectedProfileId)
        self.holdToPeekEnabled = try c.decodeIfPresent(Bool.self, forKey: .holdToPeekEnabled) ?? true
        self.holdToPeekMs = max(350, min(1000, try c.decodeIfPresent(Int.self, forKey: .holdToPeekMs) ?? 550))
        self.peekShortcutsByOS = try c.decodeIfPresent(ShortcutsByOS.self, forKey: .peekShortcutsByOS) ?? ShortcutsByOS(macos: nil, windows: nil)
        self.autoSwitchProfiles = try c.decodeIfPresent(Bool.self, forKey: .autoSwitchProfiles) ?? true
        self.restorePinsOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .restorePinsOnLaunch) ?? true
        self.cachedProUnlocked = try c.decodeIfPresent(Bool.self, forKey: .cachedProUnlocked) ?? false
        self.customCLIAgents = try c.decodeIfPresent([CustomCLIAgentProfile].self, forKey: .customCLIAgents) ?? []
        self.hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        self.developerMode = try c.decodeIfPresent(Bool.self, forKey: .developerMode) ?? false
        self.cardLocalOverrides = try c.decodeIfPresent([String: CardLocalOverride].self, forKey: .cardLocalOverrides) ?? [:]
        self.drafts = try c.decodeIfPresent([CardDraft].self, forKey: .drafts) ?? []
    }

    /// Seeds `LocalDeviceSettings` from a pre-split legacy `store.json` snapshot without losing any existing macOS preference.
    public static func seeded(from legacy: CanvasStoreSnapshot) -> LocalDeviceSettings {
        LocalDeviceSettings(
            schemaVersion: currentSchemaVersion,
            shortcutsByOS: ShortcutsByOS(macos: legacy.settings.shortcut, windows: nil),
            launchAtLogin: legacy.settings.launchAtLogin,
            showInDockOrTaskbar: legacy.settings.showInDock,
            autoPasteEnabled: legacy.settings.autoPasteEnabled,
            defaultTerminalShell: nil,
            terminalCtrlCCopiesWhenSelected: true,
            lastSelectedProfileId: legacy.settings.lastSelectedProfileId,
            holdToPeekEnabled: legacy.settings.holdToPeekEnabled,
            holdToPeekMs: legacy.settings.holdToPeekMs,
            peekShortcutsByOS: ShortcutsByOS(macos: legacy.settings.peekShortcut, windows: nil),
            autoSwitchProfiles: legacy.settings.autoSwitchProfiles,
            restorePinsOnLaunch: legacy.settings.restorePinsOnLaunch,
            cachedProUnlocked: false,
            customCLIAgents: legacy.settings.customCLIAgents,
            hasCompletedOnboarding: legacy.settings.hasCompletedOnboarding,
            developerMode: legacy.settings.developerMode,
            cardLocalOverrides: [:],
            drafts: legacy.drafts
        )
    }

    public func parsedCardOverrides() -> [UUID: CardLocalOverride] {
        var result: [UUID: CardLocalOverride] = [:]
        result.reserveCapacity(cardLocalOverrides.count)
        for (key, value) in cardLocalOverrides where !value.isEmpty {
            if let uuid = UUID(uuidString: key) {
                result[uuid] = value
            }
        }
        return result
    }

    public static func encodedCardOverrides(_ map: [UUID: CardLocalOverride]) -> [String: CardLocalOverride] {
        var result: [String: CardLocalOverride] = [:]
        result.reserveCapacity(map.count)
        for (id, value) in map where !value.isEmpty {
            result[id.uuidString] = value
        }
        return result
    }
}

/// Shared cross-OS JSON encoder/decoder factory enforcing whole-second UTC ISO-8601 on write
/// and accepting both whole-second and fractional-second ISO-8601 dates (e.g., JS `Date.toISOString()`) on read.
public enum SummonJSONCoding {
    public static func makeEncoder(prettyPrinted: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let parsed = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(raw) {
                return parsed
            }
            if let parsed = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(raw) {
                return parsed
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO-8601 date string: \(raw)"
            )
        }
        return decoder
    }
}

public struct CanvasStoreSnapshot: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var profiles: [Profile]
    public var zones: [SpatialZone]
    public var cards: [Card]
    public var drafts: [CardDraft]
    public var settings: AppSettings

    public init(
        schemaVersion: Int = CanvasStoreSnapshot.currentSchemaVersion,
        profiles: [Profile],
        zones: [SpatialZone] = [],
        cards: [Card],
        drafts: [CardDraft] = [],
        settings: AppSettings = AppSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
        self.zones = zones
        self.cards = cards
        self.drafts = drafts
        self.settings = settings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.profiles = try c.decode([Profile].self, forKey: .profiles)
        self.zones = try c.decodeIfPresent([SpatialZone].self, forKey: .zones) ?? []
        self.cards = try c.decode([Card].self, forKey: .cards)
        self.drafts = try c.decodeIfPresent([CardDraft].self, forKey: .drafts) ?? []
        self.settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
    }

    public static func makeFirstLaunchSnapshot() -> CanvasStoreSnapshot {
        let personal = Profile(
            id: UUID(),
            name: "Personal",
            createdAt: Date(),
            creationOrder: 0,
            themeSettings: .defaultSettings()
        )
        let settings = AppSettings(lastSelectedProfileId: personal.id)
        return CanvasStoreSnapshot(
            schemaVersion: currentSchemaVersion,
            profiles: [personal],
            zones: [],
            cards: [],
            drafts: [],
            settings: settings
        )
    }
}
