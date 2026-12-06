import Foundation

public enum ResolutionError: Equatable, Sendable, LocalizedError {
    case cardNotFound(cardId: UUID)
    case missingReferencedCard(parentTitle: String, targetCardId: UUID)
    case crossProfileReference(parentTitle: String, targetTitle: String, targetCardId: UUID)
    case circularReference(chainTitles: [String])
    case emptyResolvedOutput(cardTitle: String)
    case runtimeOutputUnavailable(cardTitle: String, reason: String)
    case outputSizeLimitExceeded(maxBytes: Int)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .cardNotFound:
            return "The selected card could not be found."
        case .missingReferencedCard(let parentTitle, let targetId):
            return "Cannot copy “\(parentTitle)”: referenced card (\(targetId.uuidString.prefix(8))) is missing."
        case .crossProfileReference(let parentTitle, let targetTitle, _):
            return "Cannot copy “\(parentTitle)”: “\(targetTitle)” belongs to a different profile."
        case .circularReference(let chain):
            let formatted = chain.joined(separator: " → ")
            return "Cannot copy due to a circular reference: \(formatted)."
        case .emptyResolvedOutput(let title):
            return "“\(title)” has no text to copy."
        case .runtimeOutputUnavailable(let title, let reason):
            return "“\(title)”: \(reason)"
        case .outputSizeLimitExceeded(let maxBytes):
            let mb = maxBytes / (1024 * 1024)
            return "Resolved text exceeds the \(mb) MB safety limit. Reduce nested repetitions and try again."
        case .cancelled:
            return "Copy was cancelled."
        }
    }
}

/// Immutable runtime output snapshot captured right before graph resolution so `@Terminal` and `@AITask`
/// cards expand deterministically off `@MainActor` without mutating or touching live sessions.
public struct RuntimeOutputSnapshot: Sendable {
    public var terminalLinesByCardId: [UUID: [String]]
    public var aiTaskOutputByCardId: [UUID: String]
    public var isDirectEdition: Bool

    public init(
        terminalLinesByCardId: [UUID: [String]] = [:],
        aiTaskOutputByCardId: [UUID: String] = [:],
        isDirectEdition: Bool = {
            #if DIRECT_DISTRIBUTION
            return true
            #else
            return false
            #endif
        }()
    ) {
        self.terminalLinesByCardId = terminalLinesByCardId
        self.aiTaskOutputByCardId = aiTaskOutputByCardId
        self.isDirectEdition = isDirectEdition
    }
}

public enum ReferenceResolver {
    /// Generous 50 MB UTF-8 budget: easily supports §14.2's >= 1 MB resolved outputs
    /// while defending against exponential DAG ("billion laughs") memory exhaustion (§9.3).
    public static let defaultMaxOutputBytes = 50 * 1024 * 1024

    private struct StackFrame {
        let cardId: UUID
        let cardTitle: String
        let segments: [ContentSegment]
        var nextIndex: Int
        /// Optional separator emitted lazily before the first non-empty output of each item (used for `@Checklist`).
        let joinSeparator: String?
        let itemPrefix: String?
        var emittedItemCount: Int = 0
        var needsDelimiterBeforeNextEmission: Bool = false
        /// When `true`, literal text emitted inside this frame escapes `{{` as `\{{` so downstream
        /// placeholder parsing treats it strictly as literal data.
        let escapePlaceholders: Bool
    }

    /// Resolves a complete card from an immutable coherent snapshot (§9.2, §9.3, EXP00).
    /// Supports `Snippet`, `Scratchpad`, `Checklist`, `Terminal`, and `AI Task` cards uniformly.
    /// When `escapeUntrustedPlaceholders` is `true`, untrusted runtime outputs (`@Terminal`, `@AITask`) and
    /// referenced cards with `disablePlaceholders == true` have `{{` escaped as `\{{` before returning.
    /// Returns `.failure(.emptyResolvedOutput)` when final resolved output has zero characters (§6.5).
    public static func resolveCard(
        cardId: UUID,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        runtimeOutputs: RuntimeOutputSnapshot = RuntimeOutputSnapshot(),
        maxOutputBytes: Int = defaultMaxOutputBytes,
        escapeUntrustedPlaceholders: Bool = false,
        cancellationCheck: (@Sendable () -> Bool)? = nil
    ) -> Result<String, ResolutionError> {
        guard let root = snapshot[cardId] else {
            return .failure(.cardNotFound(cardId: cardId))
        }
        guard root.profileId == ownerProfileId else {
            return .failure(.crossProfileReference(
                parentTitle: root.title,
                targetTitle: root.title,
                targetCardId: root.id
            ))
        }

        let initialSegments: [ContentSegment]
        var initialSeparator: String?
        var initialItemPrefix: String?
        var rootEscapePlaceholders = escapeUntrustedPlaceholders && root.typePayload.disablePlaceholders

        switch root.cardType {
        case .snippet:
            initialSegments = root.segments
        case .scratchpad:
            let md = root.typePayload.scratchpadPayload?.markdown ?? ""
            initialSegments = md.isEmpty ? [] : [.text(md)]
        case .aiTask:
            if let payload = root.typePayload.aiTaskPayload {
                initialSegments = payload.promptSegments
            } else {
                initialSegments = root.segments
            }
        case .checklist:
            let (segs, sep, prefix) = checklistExpansion(for: root, options: nil)
            initialSegments = segs
            initialSeparator = sep
            initialItemPrefix = prefix
        case .terminal:
            switch resolveTerminalOutput(for: root, options: nil, runtimeOutputs: runtimeOutputs) {
            case .success(let text):
                initialSegments = text.isEmpty ? [] : [.text(text)]
                rootEscapePlaceholders = escapeUntrustedPlaceholders
            case .failure(let err):
                return .failure(err)
            }
        default:
            initialSegments = root.segments
        }

        return resolveSegments(
            initialSegments,
            rootCardId: root.id,
            rootTitle: root.title,
            ownerProfileId: ownerProfileId,
            snapshot: snapshot,
            runtimeOutputs: runtimeOutputs,
            maxOutputBytes: maxOutputBytes,
            allowEmptyResult: false,
            initialJoinSeparator: initialSeparator,
            initialItemPrefix: initialItemPrefix,
            escapeUntrustedPlaceholders: escapeUntrustedPlaceholders,
            rootEscapePlaceholders: rootEscapePlaceholders,
            cancellationCheck: cancellationCheck
        )
    }

    /// Resolves an arbitrary segment slice (used for selected-text Command–C copying in §7.3,
    /// `AI Task` prompt previews, and `Launcher` Shortcut input resolution).
    public static func resolveSelection(
        segments: [ContentSegment],
        sourceCardId: UUID,
        sourceCardTitle: String,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        runtimeOutputs: RuntimeOutputSnapshot = RuntimeOutputSnapshot(),
        maxOutputBytes: Int = defaultMaxOutputBytes,
        escapeUntrustedPlaceholders: Bool = false,
        cancellationCheck: (@Sendable () -> Bool)? = nil
    ) -> Result<String, ResolutionError> {
        resolveSegments(
            segments,
            rootCardId: sourceCardId,
            rootTitle: sourceCardTitle,
            ownerProfileId: ownerProfileId,
            snapshot: snapshot,
            runtimeOutputs: runtimeOutputs,
            maxOutputBytes: maxOutputBytes,
            allowEmptyResult: true,
            initialJoinSeparator: nil,
            initialItemPrefix: nil,
            escapeUntrustedPlaceholders: escapeUntrustedPlaceholders,
            rootEscapePlaceholders: false,
            cancellationCheck: cancellationCheck
        )
    }

    /// Strips ANSI CSI/OSC/escape sequences and normalizes carriage returns in O(N) time.
    public static func stripANSI(_ raw: String) -> String {
        guard raw.utf8.contains(0x1B) || raw.utf8.contains(0x0D) else { return raw }
        var out = String()
        out.reserveCapacity(raw.count)
        let scalars = Array(raw.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if s.value == 0x1B { // ESC
                i += 1
                guard i < scalars.count else { break }
                let next = scalars[i].value
                if next == 0x5B { // CSI: ESC [ ... final byte 0x40..0x7E
                    i += 1
                    while i < scalars.count {
                        let v = scalars[i].value
                        i += 1
                        if v >= 0x40 && v <= 0x7E { break }
                    }
                } else if next == 0x5D { // OSC: ESC ] ... BEL (0x07) or ST (ESC \)
                    i += 1
                    while i < scalars.count {
                        let v = scalars[i].value
                        if v == 0x07 {
                            i += 1
                            break
                        }
                        if v == 0x1B && i + 1 < scalars.count && scalars[i + 1].value == 0x5C {
                            i += 2
                            break
                        }
                        i += 1
                    }
                } else {
                    // 2-byte escape sequence
                    i += 1
                }
                continue
            }
            if s.value == 0x0D { // \r
                i += 1
                continue
            }
            out.unicodeScalars.append(s)
            i += 1
        }
        return out
    }

    // MARK: - Private Resolution Helpers

    private static func checklistExpansion(
        for card: Card,
        options: CardReferenceOptions?
    ) -> (segments: [ContentSegment], joinSeparator: String, itemPrefix: String?) {
        guard let payload = card.typePayload.checklistPayload else {
            return ([], "\n\n", nil)
        }
        let separatorChoice = options?.checklistSeparator ?? payload.outputSeparator
        let joinSep: String
        let itemPrefix: String?
        switch separatorChoice {
        case .singleNewline:
            joinSep = "\n"
            itemPrefix = nil
        case .doubleNewline:
            joinSep = "\n\n"
            itemPrefix = nil
        case .markdownBullets:
            joinSep = "\n"
            itemPrefix = "- "
        }

        var segments: [ContentSegment] = []
        for item in payload.items where item.isChecked {
            if let linkedId = item.linkedCardId {
                segments.append(.reference(CardReference(targetCardId: linkedId)))
            } else if !item.text.isEmpty {
                segments.append(.text(item.text))
            }
        }
        return (segments, joinSep, itemPrefix)
    }

    private static func resolveTerminalOutput(
        for card: Card,
        options: CardReferenceOptions?,
        runtimeOutputs: RuntimeOutputSnapshot
    ) -> Result<String, ResolutionError> {
        let allowEmpty = options?.allowEmpty ?? false
        if !runtimeOutputs.isDirectEdition {
            if allowEmpty { return .success("") }
            return .failure(.runtimeOutputUnavailable(
                cardTitle: card.title,
                reason: "Live Terminal output requires Summon Direct."
            ))
        }
        guard let rawLines = runtimeOutputs.terminalLinesByCardId[card.id] else {
            if allowEmpty { return .success("") }
            return .failure(.runtimeOutputUnavailable(
                cardTitle: card.title,
                reason: "Terminal is not running. Start it first or enable “Allow empty output”."
            ))
        }

        var cleaned = rawLines.map { stripANSI($0) }
        while let last = cleaned.last, last.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            cleaned.removeLast()
        }
        let limit = min(max(options?.terminalLineCount ?? 50, 1), 500)
        let tail = cleaned.suffix(limit)
        let joined = tail.joined(separator: "\n")
        if joined.isEmpty {
            if allowEmpty { return .success("") }
            return .failure(.runtimeOutputUnavailable(
                cardTitle: card.title,
                reason: "Terminal has no output yet."
            ))
        }
        if options?.wrapInCodeFence ?? true {
            return .success("```\n\(joined)\n```")
        }
        return .success(joined)
    }

    private static func resolveAITaskOutput(
        for card: Card,
        options: CardReferenceOptions?,
        runtimeOutputs: RuntimeOutputSnapshot
    ) -> Result<String, ResolutionError> {
        let allowEmpty = options?.allowEmpty ?? false
        let liveOutput = runtimeOutputs.aiTaskOutputByCardId[card.id]
        guard let resolved = liveOutput, !resolved.isEmpty else {
            if allowEmpty { return .success("") }
            return .failure(.runtimeOutputUnavailable(
                cardTitle: card.title,
                reason: "Run this AI Task first or enable “Allow empty output”."
            ))
        }
        return .success(resolved)
    }

    /// Iterative depth-first expansion with exact order preservation, zero artificial depth cap,
    /// cycle detection, cross-profile validation, and UTF-8 memory ceiling.
    private static func resolveSegments(
        _ initialSegments: [ContentSegment],
        rootCardId: UUID,
        rootTitle: String,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        runtimeOutputs: RuntimeOutputSnapshot,
        maxOutputBytes: Int,
        allowEmptyResult: Bool,
        initialJoinSeparator: String?,
        initialItemPrefix: String?,
        escapeUntrustedPlaceholders: Bool,
        rootEscapePlaceholders: Bool,
        cancellationCheck: (@Sendable () -> Bool)?
    ) -> Result<String, ResolutionError> {
        var output = String()
        var currentUTF8Bytes = 0

        func appendRaw(_ text: String) -> ResolutionError? {
            guard !text.isEmpty else { return nil }
            let chunkBytes = text.utf8.count
            if currentUTF8Bytes + chunkBytes > maxOutputBytes {
                return .outputSizeLimitExceeded(maxBytes: maxOutputBytes)
            }
            output.append(text)
            currentUTF8Bytes += chunkBytes
            return nil
        }

        var stack: [StackFrame] = [
            StackFrame(
                cardId: rootCardId,
                cardTitle: rootTitle,
                segments: initialSegments,
                nextIndex: 0,
                joinSeparator: initialJoinSeparator,
                itemPrefix: initialItemPrefix,
                escapePlaceholders: rootEscapePlaceholders
            )
        ]

        func appendContent(_ text: String, escapePlaceholders: Bool) -> ResolutionError? {
            guard !text.isEmpty else { return nil }
            // Flush any deferred checklist item separators/prefixes strictly once non-empty output is emitted.
            for idx in stack.indices where stack[idx].needsDelimiterBeforeNextEmission {
                stack[idx].needsDelimiterBeforeNextEmission = false
                if let sep = stack[idx].joinSeparator {
                    if stack[idx].emittedItemCount > 0, let err = appendRaw(sep) {
                        return err
                    }
                    if let prefix = stack[idx].itemPrefix, let err = appendRaw(prefix) {
                        return err
                    }
                    stack[idx].emittedItemCount += 1
                }
            }
            let payload = escapePlaceholders ? PlaceholderEngine.escapeLiteralText(text) : text
            return appendRaw(payload)
        }

        var activePath: [UUID] = [rootCardId]
        var activePathSet: Set<UUID> = [rootCardId]
        var stepCounter = 0

        while !stack.isEmpty {
            stepCounter += 1
            if stepCounter & 0x3FF == 0 {
                if Task.isCancelled || (cancellationCheck?() == true) {
                    return .failure(.cancelled)
                }
            }

            let topIndex = stack.count - 1
            // Any previous item in this frame that emitted nothing must clear its pending delimiter flag.
            stack[topIndex].needsDelimiterBeforeNextEmission = false

            if stack[topIndex].nextIndex >= stack[topIndex].segments.count {
                let finished = stack.removeLast()
                activePath.removeLast()
                activePathSet.remove(finished.cardId)
                continue
            }

            let segment = stack[topIndex].segments[stack[topIndex].nextIndex]
            let parentTitle = stack[topIndex].cardTitle
            let hasChecklistDelimiter = stack[topIndex].joinSeparator != nil
            let frameEscapePlaceholders = stack[topIndex].escapePlaceholders
            stack[topIndex].nextIndex += 1

            switch segment {
            case .text(let literal):
                if hasChecklistDelimiter, !literal.isEmpty {
                    stack[topIndex].needsDelimiterBeforeNextEmission = true
                }
                if let err = appendContent(literal, escapePlaceholders: frameEscapePlaceholders) {
                    return .failure(err)
                }

            case .reference(let ref):
                guard let child = snapshot[ref.targetCardId] else {
                    return .failure(.missingReferencedCard(
                        parentTitle: parentTitle,
                        targetCardId: ref.targetCardId
                    ))
                }

                guard child.profileId == ownerProfileId else {
                    return .failure(.crossProfileReference(
                        parentTitle: parentTitle,
                        targetTitle: child.title,
                        targetCardId: child.id
                    ))
                }

                if activePathSet.contains(child.id) {
                    var chainTitles: [String] = []
                    if let cycleStartIdx = activePath.firstIndex(of: child.id) {
                        for id in activePath[cycleStartIdx...] {
                            chainTitles.append(snapshot[id]?.title ?? id.uuidString)
                        }
                    } else {
                        chainTitles.append(parentTitle)
                    }
                    chainTitles.append(child.title)
                    return .failure(.circularReference(chainTitles: chainTitles))
                }

                let childEscape = frameEscapePlaceholders || (escapeUntrustedPlaceholders && child.typePayload.disablePlaceholders)

                switch child.cardType {
                case .snippet:
                    // An existing empty child contributes an empty string cleanly (§6.5).
                    if child.segments.isEmpty {
                        continue
                    }
                    if hasChecklistDelimiter {
                        stack[topIndex].needsDelimiterBeforeNextEmission = true
                    }
                    activePath.append(child.id)
                    activePathSet.insert(child.id)
                    stack.append(StackFrame(
                        cardId: child.id,
                        cardTitle: child.title,
                        segments: child.segments,
                        nextIndex: 0,
                        joinSeparator: nil,
                        itemPrefix: nil,
                        escapePlaceholders: childEscape
                    ))

                case .scratchpad:
                    let md = child.typePayload.scratchpadPayload?.markdown ?? ""
                    guard !md.isEmpty else { continue }
                    if hasChecklistDelimiter {
                        stack[topIndex].needsDelimiterBeforeNextEmission = true
                    }
                    if let err = appendContent(md, escapePlaceholders: childEscape) {
                        return .failure(err)
                    }

                case .checklist:
                    let (segs, sep, prefix) = checklistExpansion(for: child, options: ref.options)
                    guard !segs.isEmpty else { continue }
                    if hasChecklistDelimiter {
                        stack[topIndex].needsDelimiterBeforeNextEmission = true
                    }
                    activePath.append(child.id)
                    activePathSet.insert(child.id)
                    stack.append(StackFrame(
                        cardId: child.id,
                        cardTitle: child.title,
                        segments: segs,
                        nextIndex: 0,
                        joinSeparator: sep,
                        itemPrefix: prefix,
                        escapePlaceholders: childEscape
                    ))

                case .terminal:
                    switch resolveTerminalOutput(for: child, options: ref.options, runtimeOutputs: runtimeOutputs) {
                    case .failure(let err):
                        return .failure(err)
                    case .success(let text):
                        guard !text.isEmpty else { continue }
                        if hasChecklistDelimiter {
                            stack[topIndex].needsDelimiterBeforeNextEmission = true
                        }
                        if let err = appendContent(text, escapePlaceholders: escapeUntrustedPlaceholders || childEscape) {
                            return .failure(err)
                        }
                    }

                case .aiTask:
                    switch resolveAITaskOutput(for: child, options: ref.options, runtimeOutputs: runtimeOutputs) {
                    case .failure(let err):
                        return .failure(err)
                    case .success(let text):
                        guard !text.isEmpty else { continue }
                        if hasChecklistDelimiter {
                            stack[topIndex].needsDelimiterBeforeNextEmission = true
                        }
                        if let err = appendContent(text, escapePlaceholders: escapeUntrustedPlaceholders || childEscape) {
                            return .failure(err)
                        }
                    }

                case .browser, .fileBoard, .launcher, .macro, .aiChat:
                    continue
                }
            }
        }

        if Task.isCancelled || (cancellationCheck?() == true) {
            return .failure(.cancelled)
        }

        if !allowEmptyResult && output.isEmpty {
            return .failure(.emptyResolvedOutput(cardTitle: rootTitle))
        }

        return .success(output)
    }
}
