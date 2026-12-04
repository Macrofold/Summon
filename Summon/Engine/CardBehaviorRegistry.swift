import Foundation

public enum CardTier: String, Equatable, Hashable, Sendable {
    case basic
    case pro
}

public struct CardTypeDescriptor: Equatable, Sendable {
    public let cardType: CardType
    public let tier: CardTier
    public let requiresDirectRuntime: Bool
    public let isProseReferenceTarget: Bool
    public let supportsRunningGlow: Bool
    public let pickerCategory: CardPickerCategory
    public let defaultColorPresetId: String
}

/// Single exhaustive, compiler-checked behavior owner for all 10 active MVP `CardType`s (`EXP00`).
/// Centralizes tiering, `@` reference graph traversal, search text extraction, asset GC ownership
/// (including `File Board` Managed Vault hashes), reference UUID remapping, and export sanitization
/// so adding or evolving card types never creates scattered `if/else` chains.
public enum CardBehaviorRegistry {

    public static func descriptor(for cardType: CardType) -> CardTypeDescriptor {
        switch cardType {
        case .snippet:
            return CardTypeDescriptor(
                cardType: .snippet,
                tier: .basic,
                requiresDirectRuntime: false,
                isProseReferenceTarget: true,
                supportsRunningGlow: false,
                pickerCategory: .composeAndVisuals,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .terminal:
            return CardTypeDescriptor(
                cardType: .terminal,
                tier: .basic,
                requiresDirectRuntime: true,
                isProseReferenceTarget: true,
                supportsRunningGlow: true,
                pickerCategory: .runAndStage,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .browser:
            return CardTypeDescriptor(
                cardType: .browser,
                tier: .basic,
                requiresDirectRuntime: false,
                isProseReferenceTarget: false,
                supportsRunningGlow: true,
                pickerCategory: .runAndStage,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .checklist:
            return CardTypeDescriptor(
                cardType: .checklist,
                tier: .basic,
                requiresDirectRuntime: false,
                isProseReferenceTarget: true,
                supportsRunningGlow: false,
                pickerCategory: .composeAndVisuals,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .scratchpad:
            return CardTypeDescriptor(
                cardType: .scratchpad,
                tier: .basic,
                requiresDirectRuntime: false,
                isProseReferenceTarget: true,
                supportsRunningGlow: false,
                pickerCategory: .composeAndVisuals,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .fileBoard:
            return CardTypeDescriptor(
                cardType: .fileBoard,
                tier: .pro,
                requiresDirectRuntime: false,
                isProseReferenceTarget: false,
                supportsRunningGlow: false,
                pickerCategory: .runAndStage,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .launcher:
            return CardTypeDescriptor(
                cardType: .launcher,
                tier: .pro,
                requiresDirectRuntime: false,
                isProseReferenceTarget: false,
                supportsRunningGlow: false,
                pickerCategory: .runAndStage,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .macro:
            return CardTypeDescriptor(
                cardType: .macro,
                tier: .pro,
                requiresDirectRuntime: false,
                isProseReferenceTarget: false,
                supportsRunningGlow: true,
                pickerCategory: .runAndStage,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .aiTask:
            return CardTypeDescriptor(
                cardType: .aiTask,
                tier: .pro,
                requiresDirectRuntime: false,
                isProseReferenceTarget: true,
                supportsRunningGlow: true,
                pickerCategory: .aiAndAgents,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        case .aiChat:
            return CardTypeDescriptor(
                cardType: .aiChat,
                tier: .pro,
                requiresDirectRuntime: false,
                isProseReferenceTarget: false,
                supportsRunningGlow: true,
                pickerCategory: .aiAndAgents,
                defaultColorPresetId: ColorPalette.themeDefault.id
            )
        }
    }

    public static func isProseReferenceTarget(_ cardType: CardType) -> Bool {
        descriptor(for: cardType).isProseReferenceTarget
    }

    public static func defaultColorPreset(for cardType: CardType) -> CardColorPreset {
        let presetId = descriptor(for: cardType).defaultColorPresetId
        return ColorPalette.preset(id: presetId) ?? ColorPalette.themeDefault
    }

    /// Returns all outgoing referenced card IDs (with duplicates preserved for occurrence counts)
    /// across Snippets, AI Tasks, Checklists, Launchers, and Macros.
    public static func outgoingReferencedCardIds(in card: Card) -> [UUID] {
        switch card.cardType {
        case .snippet:
            return extractSegmentReferenceIds(card.segments)
        case .aiTask:
            if let payload = card.typePayload.aiTaskPayload {
                return extractSegmentReferenceIds(payload.promptSegments)
            }
            return extractSegmentReferenceIds(card.segments)
        case .checklist:
            guard let payload = card.typePayload.checklistPayload else { return [] }
            return payload.items.compactMap(\.linkedCardId)
        case .launcher:
            guard let payload = card.typePayload.launcherPayload else { return [] }
            return extractSegmentReferenceIds(payload.shortcutInputSegments)
        case .macro:
            guard let payload = card.typePayload.macroPayload else { return [] }
            return payload.steps.compactMap { step in
                (step.kind == .card || step.kind == .pinToggle) ? step.targetCardId : nil
            }
        case .terminal, .browser, .scratchpad, .fileBoard, .aiChat:
            return []
        }
    }

    /// Returns own literal searchable text runs for `SearchEngine` Tier 3 and `⌘K` Quick-Jump.
    /// References remain strict search boundaries (never expanded here).
    public static func searchableLiteralRuns(in card: Card) -> [String] {
        switch card.cardType {
        case .snippet:
            return extractSegmentLiteralRuns(card.segments)
        case .terminal:
            return [card.terminalCommand, card.terminalDirectory].filter { !$0.isEmpty }
        case .browser:
            return card.browserURL.isEmpty ? [] : [card.browserURL]
        case .checklist:
            guard let payload = card.typePayload.checklistPayload else { return [] }
            return payload.items.map(\.text).filter { !$0.isEmpty }
        case .scratchpad:
            guard let payload = card.typePayload.scratchpadPayload, !payload.markdown.isEmpty else { return [] }
            return [payload.markdown]
        case .fileBoard:
            guard let payload = card.typePayload.fileBoardPayload else { return [] }
            return payload.items.flatMap { item -> [String] in
                var runs = [item.name]
                if let url = item.webUrl, !url.isEmpty { runs.append(url) }
                return runs
            }.filter { !$0.isEmpty }
        case .launcher:
            guard let payload = card.typePayload.launcherPayload else { return [] }
            var runs = payload.target.isEmpty ? [] : [payload.target]
            runs.append(contentsOf: extractSegmentLiteralRuns(payload.shortcutInputSegments))
            return runs
        case .macro:
            return []
        case .aiTask:
            guard let payload = card.typePayload.aiTaskPayload else {
                return extractSegmentLiteralRuns(card.segments)
            }
            var runs = extractSegmentLiteralRuns(payload.promptSegments)
            if !payload.systemInstructions.isEmpty { runs.append(payload.systemInstructions) }
            if !payload.workingDirectory.isEmpty { runs.append(payload.workingDirectory) }
            return runs
        case .aiChat:
            guard let payload = card.typePayload.aiChatPayload else { return [] }
            return [payload.initialPrompt, payload.workingDirectory, payload.modelId].filter { !$0.isEmpty }
        }
    }

    /// Returns the union of every content-addressed SHA-256 asset ID owned by `card`:
    /// its label `imageAssetId` plus all Managed Vault `File Board` item `assetSha256` hashes.
    public static func referencedAssetIds(in card: Card) -> Set<String> {
        var ids = Set<String>()
        if let imageId = card.imageAssetId, ImageAssetStore.isValidAssetId(imageId) {
            ids.insert(imageId)
        }
        switch card.cardType {
        case .fileBoard:
            if let payload = card.typePayload.fileBoardPayload {
                for item in payload.items where item.mode == .managed {
                    if let sha = item.assetSha256, ImageAssetStore.isValidAssetId(sha) {
                        ids.insert(sha)
                    }
                }
            }
        case .snippet, .terminal, .browser, .checklist, .scratchpad, .launcher, .macro, .aiTask, .aiChat:
            break
        }
        return ids
    }

    /// Atomically remaps all card UUID references (and optional Macro profile targets) inside `card`
    /// using `cardIdMap` / `profileIdMap` (generating fresh `occurrenceId`s).
    /// Shared by both `.summon.json` additive import and Sync-OFF Option-B duplication.
    public static func remapCardReferences(
        in card: inout Card,
        using cardIdMap: [UUID: UUID],
        profileIdMap: [UUID: UUID] = [:]
    ) {
        if !card.segments.isEmpty {
            card.segments = remapSegments(card.segments, using: cardIdMap)
        }
        switch card.typePayload {
        case .none, .baseOptions, .scratchpad, .fileBoard, .aiChat:
            break
        case .checklist(var payload):
            for idx in payload.items.indices {
                if let oldId = payload.items[idx].linkedCardId, let mapped = cardIdMap[oldId] {
                    payload.items[idx].linkedCardId = mapped
                }
            }
            card.typePayload = .checklist(payload)
        case .launcher(var payload):
            payload.shortcutInputSegments = remapSegments(payload.shortcutInputSegments, using: cardIdMap)
            card.typePayload = .launcher(payload)
        case .macro(var payload):
            for idx in payload.steps.indices {
                if let oldId = payload.steps[idx].targetCardId, let mapped = cardIdMap[oldId] {
                    payload.steps[idx].targetCardId = mapped
                }
                if let oldPid = payload.steps[idx].targetProfileId, let mappedPid = profileIdMap[oldPid] {
                    payload.steps[idx].targetProfileId = mappedPid
                }
            }
            card.typePayload = .macro(payload)
        case .aiTask(var payload):
            payload.promptSegments = remapSegments(payload.promptSegments, using: cardIdMap)
            card.typePayload = .aiTask(payload)
        }
    }

    /// Sanitizes local paths, localhost/private URLs, and optional presets/commands for `.summon.json` sharing.
    public static func sanitizeForSharing(_ card: Card, options: ExportOptions) -> Card {
        var copy = card
        if options.sanitizeForSharing && options.stripPresets {
            copy.presets = []
        }

        switch copy.cardType {
        case .snippet:
            break
        case .terminal:
            if options.sanitizeForSharing {
                copy.terminalDirectory = ""
                if options.clearTerminalCommands {
                    copy.terminalCommand = ""
                }
            } else {
                copy.terminalDirectory = TerminalPathNormalizer.normalizeForStorage(copy.terminalDirectory)
            }
        case .browser:
            if options.sanitizeForSharing && options.clearPrivateBrowserURLs && WorkspaceExchangeService.isPrivateOrLocalURL(copy.browserURL) {
                copy.browserURL = ""
            }
        case .checklist, .scratchpad, .macro:
            break
        case .fileBoard:
            if var payload = copy.typePayload.fileBoardPayload {
                if options.sanitizeForSharing {
                    payload.items = payload.items.compactMap { item in
                        var cleaned = item
                        if cleaned.mode == .shortcut {
                            cleaned.shortcutPath = nil
                        } else if cleaned.mode == .url,
                                  options.clearPrivateBrowserURLs,
                                  let webUrl = cleaned.webUrl,
                                  WorkspaceExchangeService.isPrivateOrLocalURL(webUrl) {
                            cleaned.webUrl = nil
                        }
                        if options.omitImages && cleaned.mode == .managed {
                            return nil
                        }
                        return cleaned
                    }
                } else {
                    for idx in payload.items.indices {
                        if let p = payload.items[idx].shortcutPath, !p.isEmpty {
                            payload.items[idx].shortcutPath = TerminalPathNormalizer.normalizeForStorage(p)
                        }
                    }
                }
                copy.typePayload = .fileBoard(payload)
            }
        case .launcher:
            if var payload = copy.typePayload.launcherPayload {
                if options.sanitizeForSharing {
                    if payload.kind == .openTarget {
                        payload.target = ""
                    } else if payload.kind == .url && options.clearPrivateBrowserURLs && WorkspaceExchangeService.isPrivateOrLocalURL(payload.target) {
                        payload.target = ""
                    }
                } else if payload.kind == .openTarget && !payload.target.isEmpty {
                    payload.target = TerminalPathNormalizer.normalizeForStorage(payload.target)
                }
                copy.typePayload = .launcher(payload)
            }
        case .aiTask:
            if var payload = copy.typePayload.aiTaskPayload {
                if options.sanitizeForSharing {
                    payload.workingDirectory = ""
                    payload.setupCommand = ""
                } else {
                    payload.workingDirectory = TerminalPathNormalizer.normalizeForStorage(payload.workingDirectory)
                }
                copy.typePayload = .aiTask(payload)
            }
        case .aiChat:
            if var payload = copy.typePayload.aiChatPayload {
                if options.sanitizeForSharing {
                    payload.workingDirectory = ""
                } else {
                    payload.workingDirectory = TerminalPathNormalizer.normalizeForStorage(payload.workingDirectory)
                }
                copy.typePayload = .aiChat(payload)
            }
        }
        return copy
    }

    /// Exhaustive human-readable primary action verb & accessibility hint shared by Canvas cards, Master List rows, and Card Editor.
    public static func primaryActionAccessibilityLabel(for cardType: CardType) -> String {
        switch cardType {
        case .snippet: return "Copy snippet"
        case .terminal: return "Run terminal command"
        case .browser: return "Open browser"
        case .checklist: return "Copy checked items"
        case .scratchpad: return "Copy scratchpad"
        case .fileBoard: return "Open file board"
        case .launcher: return "Run launcher"
        case .macro: return "Run macro"
        case .aiTask: return "Run AI task"
        case .aiChat: return "Open AI Quick Chat"
        }
    }

    /// Exhaustive deterministic textual projection for Version History diffs & copy-version preview across all 10 card types.
    public static func revisionDiffText(for snapshot: CardRevisionSnapshot, titleLookup: [UUID: String]) -> String {
        func formatSegments(_ segments: [ContentSegment]) -> String {
            segments.map { seg in
                switch seg {
                case .text(let s): return s
                case .reference(let ref): return "@[\(titleLookup[ref.targetCardId] ?? ref.targetCardId.uuidString.prefix(8).description)]"
                }
            }.joined()
        }

        switch snapshot.cardType {
        case .snippet:
            return formatSegments(snapshot.segments)
        case .terminal:
            return "Directory: \(snapshot.terminalDirectory)\nCommand: \(snapshot.terminalCommand)"
        case .browser:
            return "URL: \(snapshot.browserURL)"
        case .scratchpad:
            let p = snapshot.typePayload.scratchpadPayload ?? ScratchpadPayload()
            return (p.isLocked ? "[Read-Only Note]\n" : "") + p.markdown
        case .checklist:
            let p = snapshot.typePayload.checklistPayload ?? ChecklistPayload()
            return p.items.map { item in
                let box = item.isChecked ? "[x]" : "[ ]"
                let link = item.linkedCardId.map { " -> @[\(titleLookup[$0] ?? String($0.uuidString.prefix(8)))]" } ?? ""
                return "\(box) \(item.text)\(link)"
            }.joined(separator: "\n")
        case .fileBoard:
            let p = snapshot.typePayload.fileBoardPayload ?? FileBoardPayload()
            return p.items.map { item in
                "[\(item.mode.rawValue)] \(item.name) (\(item.byteSize) B)"
            }.joined(separator: "\n")
        case .launcher:
            let p = snapshot.typePayload.launcherPayload ?? LauncherPayload()
            let input = formatSegments(p.shortcutInputSegments)
            return "Kind: \(p.kind.rawValue)\nTarget: \(p.target)" + (input.isEmpty ? "" : "\nInput:\n\(input)")
        case .macro:
            let p = snapshot.typePayload.macroPayload ?? MacroPayload()
            return p.steps.enumerated().map { idx, step in
                let target = step.targetCardId.map { titleLookup[$0] ?? String($0.uuidString.prefix(8)) } ?? ""
                return "\(idx + 1). \(step.kind.rawValue)\(target.isEmpty ? "" : " (\(target))")"
            }.joined(separator: "\n")
        case .aiTask:
            let p = snapshot.typePayload.aiTaskPayload ?? AITaskPayload()
            var lines = ["Provider: \(p.providerId) (\(p.modelId))"]
            if !p.systemInstructions.isEmpty { lines.append("System: \(p.systemInstructions)") }
            lines.append("Prompt:\n\(formatSegments(p.promptSegments))")
            return lines.joined(separator: "\n")
        case .aiChat:
            let p = snapshot.typePayload.aiChatPayload ?? AIChatPayload()
            return "Provider: \(p.providerId) (\(p.modelId))\nDirectory: \(p.workingDirectory)" +
                (p.initialPrompt.isEmpty ? "" : "\nInitial Prompt: \(p.initialPrompt)")
        }
    }

    /// Exhaustive helper extracting outgoing card UUIDs from a `CardRevisionSnapshot` (used for Version History title lookup).
    public static func outgoingReferencedCardIds(in snapshot: CardRevisionSnapshot) -> [UUID] {
        var ids: [UUID] = []
        for seg in snapshot.segments {
            if case .reference(let ref) = seg { ids.append(ref.targetCardId) }
        }
        switch snapshot.typePayload {
        case .none, .baseOptions, .scratchpad, .fileBoard, .aiChat:
            break
        case .checklist(let p):
            ids.append(contentsOf: p.items.compactMap(\.linkedCardId))
        case .launcher(let p):
            for seg in p.shortcutInputSegments {
                if case .reference(let ref) = seg { ids.append(ref.targetCardId) }
            }
        case .macro(let p):
            ids.append(contentsOf: p.steps.compactMap(\.targetCardId))
        case .aiTask(let p):
            for seg in p.promptSegments {
                if case .reference(let ref) = seg { ids.append(ref.targetCardId) }
            }
        }
        return ids
    }

    // MARK: - Private Segment Helpers

    private static func extractSegmentReferenceIds(_ segments: [ContentSegment]) -> [UUID] {
        segments.compactMap { segment in
            if case .reference(let ref) = segment { return ref.targetCardId }
            return nil
        }
    }

    private static func extractSegmentLiteralRuns(_ segments: [ContentSegment]) -> [String] {
        segments.compactMap { segment in
            if case .text(let value) = segment, !value.isEmpty { return value }
            return nil
        }
    }

    private static func remapSegments(_ segments: [ContentSegment], using cardIdMap: [UUID: UUID]) -> [ContentSegment] {
        segments.map { segment in
            switch segment {
            case .text(let value):
                return .text(value)
            case .reference(let ref):
                return .reference(CardReference(
                    occurrenceId: UUID(),
                    targetCardId: cardIdMap[ref.targetCardId] ?? ref.targetCardId,
                    options: ref.options
                ))
            }
        }
    }
}
