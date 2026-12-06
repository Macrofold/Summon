import Foundation

public enum DiffToken: Equatable, Hashable, Sendable {
    case word(String)
    case reference(targetCardId: UUID, displayTitle: String)
}

public enum DiffChangeKind: Equatable, Sendable {
    case unchanged
    case added
    case removed
}

public struct DiffChunk: Equatable, Identifiable, Sendable {
    public let id: Int
    public let kind: DiffChangeKind
    public let token: DiffToken

    public init(id: Int, kind: DiffChangeKind, token: DiffToken) {
        self.id = id
        self.kind = kind
        self.token = token
    }
}

public struct FieldDiffRow: Equatable, Identifiable, Sendable {
    public let id: String
    public let fieldName: String
    public let oldValue: String
    public let newValue: String

    public init(id: String, fieldName: String, oldValue: String, newValue: String) {
        self.id = id
        self.fieldName = fieldName
        self.oldValue = oldValue
        self.newValue = newValue
    }
}

public struct CardDiffResult: Equatable, Sendable {
    public let usedLineFallback: Bool
    public let snippetChunks: [DiffChunk]
    public let fieldChanges: [FieldDiffRow]
    public let appearanceChanges: [String]
}

/// Off-main-actor Myers word + `@`-reference token diff engine with automatic `> 100 KB` or `maxD > 2000`
/// line-level fallback (`EXP-SYNC-DIFF-SCALE`) so Version History never stalls `@MainActor`.
public enum SnippetDiffEngine {
    public static let lineFallbackByteThreshold: Int = 100 * 1024
    public static let maxMyersEditDistance: Int = 2000

    /// Computes a full structured diff off the caller's actor via `Task.detached`.
    public static func diffAsync(
        older: CardRevisionSnapshot,
        newer: CardRevisionSnapshot,
        titleLookup: [UUID: String]
    ) async -> CardDiffResult {
        await Task.detached(priority: .userInitiated) {
            diff(older: older, newer: newer, titleLookup: titleLookup)
        }.value
    }

    /// Synchronous pure diff core (callable directly in background tasks and benchmarks).
    public static func diff(
        older: CardRevisionSnapshot,
        newer: CardRevisionSnapshot,
        titleLookup: [UUID: String]
    ) -> CardDiffResult {
        var fieldChanges: [FieldDiffRow] = []
        if older.title != newer.title {
            fieldChanges.append(FieldDiffRow(id: "title", fieldName: "Title", oldValue: older.title, newValue: newer.title))
        }
        if older.cardDescription != newer.cardDescription {
            fieldChanges.append(FieldDiffRow(id: "description", fieldName: "Description", oldValue: older.cardDescription, newValue: newer.cardDescription))
        }
        if older.cardType == .terminal || newer.cardType == .terminal {
            if older.terminalCommand != newer.terminalCommand {
                fieldChanges.append(FieldDiffRow(id: "terminalCommand", fieldName: "Command", oldValue: older.terminalCommand, newValue: newer.terminalCommand))
            }
            if older.terminalDirectory != newer.terminalDirectory {
                fieldChanges.append(FieldDiffRow(id: "terminalDirectory", fieldName: "Working Directory", oldValue: older.terminalDirectory, newValue: newer.terminalDirectory))
            }
            if older.terminalShell != newer.terminalShell {
                fieldChanges.append(FieldDiffRow(id: "terminalShell", fieldName: "Shell", oldValue: older.terminalShell ?? "System Default", newValue: newer.terminalShell ?? "System Default"))
            }
            if older.showMiniTerminalOnCard != newer.showMiniTerminalOnCard {
                fieldChanges.append(FieldDiffRow(id: "miniTerminal", fieldName: "Mini-Terminal", oldValue: older.showMiniTerminalOnCard ? "On" : "Off", newValue: newer.showMiniTerminalOnCard ? "On" : "Off"))
            }
        }
        if older.cardType == .browser || newer.cardType == .browser {
            if older.browserURL != newer.browserURL {
                fieldChanges.append(FieldDiffRow(id: "browserURL", fieldName: "Home URL", oldValue: older.browserURL, newValue: newer.browserURL))
            }
        }

        var appearanceChanges: [String] = []
        if older.labelMode != newer.labelMode {
            appearanceChanges.append("Label Mode (\(newer.labelMode.displayName))")
        }
        if older.backgroundColorHex != newer.backgroundColorHex
            || older.foregroundColorHex != newer.foregroundColorHex
            || older.darkBackgroundColorHex != newer.darkBackgroundColorHex
            || older.darkForegroundColorHex != newer.darkForegroundColorHex
            || older.colorPresetId != newer.colorPresetId {
            appearanceChanges.append("Color")
        }
        if older.symbolName != newer.symbolName {
            appearanceChanges.append("Icon")
        }
        if older.imageAssetId != newer.imageAssetId {
            appearanceChanges.append("Image")
        }
        if older.showTitleOnCard != newer.showTitleOnCard {
            appearanceChanges.append("Title Visibility")
        }

        let olderSegments: [ContentSegment]
        let newerSegments: [ContentSegment]
        switch newer.cardType {
        case .snippet:
            olderSegments = older.segments
            newerSegments = newer.segments
        case .terminal, .browser:
            return CardDiffResult(
                usedLineFallback: false,
                snippetChunks: [],
                fieldChanges: fieldChanges,
                appearanceChanges: appearanceChanges
            )
        case .aiTask:
            let oldP = older.typePayload.aiTaskPayload ?? AITaskPayload()
            let newP = newer.typePayload.aiTaskPayload ?? AITaskPayload()
            if oldP.providerId != newP.providerId || oldP.modelId != newP.modelId {
                fieldChanges.append(FieldDiffRow(
                    id: "aiModel",
                    fieldName: "Model",
                    oldValue: "\(oldP.providerId) (\(oldP.modelId))",
                    newValue: "\(newP.providerId) (\(newP.modelId))"
                ))
            }
            if oldP.systemInstructions != newP.systemInstructions {
                fieldChanges.append(FieldDiffRow(
                    id: "systemInstructions",
                    fieldName: "System Instructions",
                    oldValue: oldP.systemInstructions,
                    newValue: newP.systemInstructions
                ))
            }
            olderSegments = oldP.promptSegments.isEmpty ? older.segments : oldP.promptSegments
            newerSegments = newP.promptSegments.isEmpty ? newer.segments : newP.promptSegments
        case .scratchpad, .checklist, .fileBoard, .launcher, .macro, .aiChat:
            let oldText = CardBehaviorRegistry.revisionDiffText(for: older, titleLookup: titleLookup)
            let newText = CardBehaviorRegistry.revisionDiffText(for: newer, titleLookup: titleLookup)
            olderSegments = oldText.isEmpty ? [] : [.text(oldText)]
            newerSegments = newText.isEmpty ? [] : [.text(newText)]
        }

        let totalBytes = utf8Size(of: olderSegments) + utf8Size(of: newerSegments)
        let forceLineLevel = totalBytes > lineFallbackByteThreshold

        if !forceLineLevel {
            let oldTokens = tokenizeWords(olderSegments, titleLookup: titleLookup)
            let newTokens = tokenizeWords(newerSegments, titleLookup: titleLookup)
            if let chunks = myersDiff(old: oldTokens, new: newTokens, maxD: maxMyersEditDistance) {
                return CardDiffResult(
                    usedLineFallback: false,
                    snippetChunks: chunks,
                    fieldChanges: fieldChanges,
                    appearanceChanges: appearanceChanges
                )
            }
        }

        // Line-level fallback for very large (>100 KB) or highly divergent edits
        let oldLines = tokenizeLines(olderSegments, titleLookup: titleLookup)
        let newLines = tokenizeLines(newerSegments, titleLookup: titleLookup)
        let chunks = myersDiff(old: oldLines, new: newLines, maxD: maxMyersEditDistance)
            ?? fallbackLinearDiff(old: oldLines, new: newLines)

        return CardDiffResult(
            usedLineFallback: true,
            snippetChunks: chunks,
            fieldChanges: fieldChanges,
            appearanceChanges: appearanceChanges
        )
    }

    // MARK: - Tokenizers

    public static func tokenizeWords(_ segments: [ContentSegment], titleLookup: [UUID: String]) -> [DiffToken] {
        var tokens: [DiffToken] = []
        for segment in segments {
            switch segment {
            case .reference(let ref):
                let title = titleLookup[ref.targetCardId] ?? "Deleted Card"
                tokens.append(.reference(targetCardId: ref.targetCardId, displayTitle: title))
            case .text(let value):
                var start = value.startIndex
                var idx = start
                var currentIsSpace: Bool?
                while idx < value.endIndex {
                    let ch = value[idx]
                    let isSpace = ch.isWhitespace
                    if ch == "\n" {
                        if start < idx {
                            tokens.append(.word(String(value[start..<idx])))
                        }
                        let next = value.index(after: idx)
                        tokens.append(.word(String(value[idx..<next])))
                        start = next
                        idx = next
                        currentIsSpace = nil
                        continue
                    }
                    if let prev = currentIsSpace, prev != isSpace {
                        if start < idx {
                            tokens.append(.word(String(value[start..<idx])))
                        }
                        start = idx
                    }
                    currentIsSpace = isSpace
                    idx = value.index(after: idx)
                }
                if start < value.endIndex {
                    tokens.append(.word(String(value[start..<value.endIndex])))
                }
            }
        }
        return tokens
    }

    private static func tokenizeLines(_ segments: [ContentSegment], titleLookup: [UUID: String]) -> [DiffToken] {
        var tokens: [DiffToken] = []
        for segment in segments {
            switch segment {
            case .reference(let ref):
                let title = titleLookup[ref.targetCardId] ?? "Deleted Card"
                tokens.append(.reference(targetCardId: ref.targetCardId, displayTitle: title))
            case .text(let value):
                var start = value.startIndex
                var idx = start
                while idx < value.endIndex {
                    if value[idx] == "\n" {
                        let next = value.index(after: idx)
                        tokens.append(.word(String(value[start..<next])))
                        start = next
                    }
                    idx = value.index(after: idx)
                }
                if start < value.endIndex {
                    tokens.append(.word(String(value[start..<value.endIndex])))
                }
            }
        }
        return tokens
    }

    // MARK: - O(ND) Myers Shortest Edit Script

    private static func myersDiff(old a: [DiffToken], new b: [DiffToken], maxD: Int) -> [DiffChunk]? {
        let n = a.count
        let m = b.count
        if n == 0 && m == 0 { return [] }
        if n == 0 {
            return b.enumerated().map { DiffChunk(id: $0.offset, kind: .added, token: $0.element) }
        }
        if m == 0 {
            return a.enumerated().map { DiffChunk(id: $0.offset, kind: .removed, token: $0.element) }
        }

        // Fast common prefix / suffix trim shrinks O(ND) dramatically on typical edits!
        var prefix = 0
        while prefix < n && prefix < m && a[prefix] == b[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < (n - prefix) && suffix < (m - prefix) && a[n - 1 - suffix] == b[m - 1 - suffix] {
            suffix += 1
        }

        let midA = Array(a[prefix..<(n - suffix)])
        let midB = Array(b[prefix..<(m - suffix)])
        let midN = midA.count
        let midM = midB.count

        var middleOps: [(DiffChangeKind, DiffToken)] = []
        if midN == 0 {
            middleOps = midB.map { (.added, $0) }
        } else if midM == 0 {
            middleOps = midA.map { (.removed, $0) }
        } else {
            guard let computed = myersCore(a: midA, b: midB, maxD: min(maxD, midN + midM)) else {
                return nil
            }
            middleOps = computed
        }

        var chunks: [DiffChunk] = []
        chunks.reserveCapacity(prefix + middleOps.count + suffix)
        var nextId = 0
        for i in 0..<prefix {
            chunks.append(DiffChunk(id: nextId, kind: .unchanged, token: a[i]))
            nextId += 1
        }
        for (kind, tok) in middleOps {
            chunks.append(DiffChunk(id: nextId, kind: kind, token: tok))
            nextId += 1
        }
        if suffix > 0 {
            for i in (n - suffix)..<n {
                chunks.append(DiffChunk(id: nextId, kind: .unchanged, token: a[i]))
                nextId += 1
            }
        }
        return chunks
    }

    private static func myersCore(a: [DiffToken], b: [DiffToken], maxD: Int) -> [(DiffChangeKind, DiffToken)]? {
        let n = a.count
        let m = b.count
        let offset = maxD
        var v = Array(repeating: 0, count: 2 * maxD + 1)
        // Store only the active `[-d ... d]` diagonal slice per step (2*d+1 ints instead of 2*maxD+1),
        // cutting memory allocation ~200x on typical edits and 4x in the worst case.
        var trace: [[Int]] = []
        trace.reserveCapacity(min(maxD + 1, 128))

        for d in 0...maxD {
            trace.append(Array(v[(offset - d)...(offset + d)]))
            var k = -d
            while k <= d {
                var x: Int
                if k == -d || (k != d && v[k - 1 + offset] < v[k + 1 + offset]) {
                    x = v[k + 1 + offset]
                } else {
                    x = v[k - 1 + offset] + 1
                }
                var y = x - k
                while x < n && y < m && a[x] == b[y] {
                    x += 1
                    y += 1
                }
                v[k + offset] = x
                if x >= n && y >= m {
                    return backtrack(trace: trace, a: a, b: b, dFinal: d)
                }
                k += 2
            }
        }
        return nil
    }

    private static func backtrack(
        trace: [[Int]],
        a: [DiffToken],
        b: [DiffToken],
        dFinal: Int
    ) -> [(DiffChangeKind, DiffToken)] {
        var x = a.count
        var y = b.count
        var reversed: [(DiffChangeKind, DiffToken)] = []

        for d in stride(from: dFinal, through: 0, by: -1) {
            let v = trace[d] // indexed by `k + d` for `k in -d...d`
            let k = x - y
            let prevK: Int
            if d == 0 {
                prevK = 0
            } else if k == -d || (k != d && v[k - 1 + d] < v[k + 1 + d]) {
                prevK = k + 1
            } else {
                prevK = k - 1
            }
            let prevX = d == 0 ? 0 : v[prevK + d]
            let prevY = prevX - prevK

            while x > prevX && y > prevY {
                x -= 1
                y -= 1
                reversed.append((.unchanged, a[x]))
            }
            if d > 0 {
                if x == prevX {
                    y -= 1
                    reversed.append((.added, b[y]))
                } else {
                    x -= 1
                    reversed.append((.removed, a[x]))
                }
            }
        }
        return reversed.reversed()
    }

    private static func fallbackLinearDiff(old: [DiffToken], new: [DiffToken]) -> [DiffChunk] {
        var chunks: [DiffChunk] = []
        var nextId = 0
        for tok in old {
            chunks.append(DiffChunk(id: nextId, kind: .removed, token: tok))
            nextId += 1
        }
        for tok in new {
            chunks.append(DiffChunk(id: nextId, kind: .added, token: tok))
            nextId += 1
        }
        return chunks
    }

    private static func utf8Size(of segments: [ContentSegment]) -> Int {
        segments.reduce(into: 0) { acc, seg in
            if case .text(let str) = seg { acc += str.utf8.count }
            else { acc += 24 }
        }
    }
}
