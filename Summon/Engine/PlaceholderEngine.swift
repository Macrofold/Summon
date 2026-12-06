import Foundation

// MARK: - Placeholder AST & Resolution Types (`EXP01`)

public enum PlaceholderSafetyTransform: String, Codable, Equatable, Hashable, Sendable {
    case none
    case shellQuote = "shellquote"
    case urlEncode = "urlencode"
}

public enum PlaceholderShellDialect: String, Codable, Equatable, Hashable, Sendable {
    case posix
    case powershell
    case cmd
}

public enum PlaceholderDateOffsetUnit: String, Equatable, Hashable, Sendable {
    case days
    case businessDays
    case weeks
}

public struct PlaceholderDateOffset: Equatable, Hashable, Sendable {
    public let amount: Int
    public let unit: PlaceholderDateOffsetUnit

    public init(amount: Int, unit: PlaceholderDateOffsetUnit) {
        self.amount = amount
        self.unit = unit
    }
}

public enum SystemTokenKind: Equatable, Hashable, Sendable {
    case clipboard
    case date(offset: PlaceholderDateOffset?, format: String?)
    case time(format: String?)
    case datetime
    case activeApp
}

public enum PlaceholderControlKind: Equatable, Hashable, Sendable {
    case text(isOptional: Bool, defaultValueRaw: String)
    case multiline(defaultValueRaw: String)
    case select(options: [String], defaultOption: String)
    case toggle(clauseText: String, defaultOn: Bool)

    public var kindName: String {
        switch self {
        case .text: return "text"
        case .multiline: return "multiline"
        case .select: return "select"
        case .toggle: return "toggle"
        }
    }

    public var richnessRank: Int {
        switch self {
        case .text: return 1
        case .multiline: return 3
        case .select, .toggle: return 4
        }
    }

    public var isOptional: Bool {
        switch self {
        case .text(let opt, _): return opt
        case .multiline: return false
        case .select: return true
        case .toggle: return true
        }
    }

    public var hasNonEmptyDefault: Bool {
        switch self {
        case .text(_, let def): return !def.isEmpty
        case .multiline(let def): return !def.isEmpty
        case .select(_, let def): return !def.isEmpty
        case .toggle: return true
        }
    }
}

public struct PlaceholderTagSpec: Identifiable, Equatable, Hashable, Sendable {
    /// Unique per-occurrence ID in the rendered flow surface.
    public let id: String
    /// Canonical deduplication key: trimmed lowercase label.
    public let canonicalKey: String
    /// Original display label preserving first-occurrence casing.
    public let displayLabel: String
    public let control: PlaceholderControlKind
    public let transform: PlaceholderSafetyTransform
    public let rawSyntax: String

    public init(
        id: String,
        canonicalKey: String,
        displayLabel: String,
        control: PlaceholderControlKind,
        transform: PlaceholderSafetyTransform = .none,
        rawSyntax: String
    ) {
        self.id = id
        self.canonicalKey = canonicalKey
        self.displayLabel = displayLabel
        self.control = control
        self.transform = transform
        self.rawSyntax = rawSyntax
    }
}

public struct SystemTokenSpec: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: SystemTokenKind
    public let transform: PlaceholderSafetyTransform
    public let rawSyntax: String

    public init(id: String, kind: SystemTokenKind, transform: PlaceholderSafetyTransform = .none, rawSyntax: String) {
        self.id = id
        self.kind = kind
        self.transform = transform
        self.rawSyntax = rawSyntax
    }
}

public enum ResolvedPiece: Equatable, Hashable, Sendable {
    case literal(String)
    case interactive(PlaceholderTagSpec)
    case system(SystemTokenSpec)
}

public struct PlaceholderContext: Equatable, Sendable {
    public var now: Date
    public var calendar: Calendar
    public var clipboardText: String
    public var activeAppName: String
    public var shellDialect: PlaceholderShellDialect

    public init(
        now: Date = Date(),
        calendar: Calendar = .current,
        clipboardText: String = "",
        activeAppName: String = "",
        shellDialect: PlaceholderShellDialect = .posix
    ) {
        self.now = now
        self.calendar = calendar
        self.clipboardText = clipboardText
        self.activeAppName = activeAppName
        self.shellDialect = shellDialect
    }
}

public struct PlaceholderDocument: Equatable, Sendable {
    public let pieces: [ResolvedPiece]
    /// Deduplicated interactive fields in first-appearance order (capped at `PlaceholderEngine.maxInteractiveKeys`).
    public let fields: [PlaceholderTagSpec]
    /// Canonical key -> merged `PlaceholderTagSpec`.
    public let fieldsByKey: [String: PlaceholderTagSpec]

    public var hasInteractiveFields: Bool { !fields.isEmpty }
}

// MARK: - Single-Pass O(N) Deterministic Placeholder Engine (`EXP01`)

public enum PlaceholderEngine {
    public static let maxInteractiveKeys = 50
    public static let maxTagSpanChars = 512

    /// Parses a resolved string into `ResolvedPiece`s plus deduplicated interactive fields.
    /// Zero catastrophic backtracking; `\{{` escapes literal `{{`; React JSX `{{ color: 'red' }}` stays literal.
    public static func parse(_ template: String, disabled: Bool = false) -> PlaceholderDocument {
        if disabled || template.isEmpty {
            return PlaceholderDocument(
                pieces: template.isEmpty ? [] : [.literal(template)],
                fields: [],
                fieldsByKey: [:]
            )
        }

        let chars = Array(template)
        let count = chars.count
        var pieces: [ResolvedPiece] = []
        var literalBuf: [Character] = []
        var occurrenceCounter = 0

        func flushLiteral() {
            if !literalBuf.isEmpty {
                let s = String(literalBuf)
                if case .literal(let prev) = pieces.last {
                    pieces[pieces.count - 1] = .literal(prev + s)
                } else {
                    pieces.append(.literal(s))
                }
                literalBuf.removeAll(keepingCapacity: true)
            }
        }

        var i = 0
        while i < count {
            // Escape rule: `\{{` -> literal `{{`
            if chars[i] == "\\", i + 2 < count, chars[i + 1] == "{", chars[i + 2] == "{" {
                literalBuf.append("{")
                literalBuf.append("{")
                i += 3
                continue
            }

            // Potential `{{ ... }}` start
            if chars[i] == "{", i + 1 < count, chars[i + 1] == "{" {
                if let span = scanTagSpan(chars: chars, startIndex: i),
                   let parsedPiece = parseTagInner(
                    span.inner,
                    rawSyntax: span.raw,
                    occurrenceId: "occ-\(occurrenceCounter)"
                   ) {
                    occurrenceCounter += 1
                    flushLiteral()
                    pieces.append(parsedPiece)
                    i = span.endIndex
                    continue
                }
                // Not a valid Summon tag -> emit `{{` verbatim and advance 2
                literalBuf.append("{")
                literalBuf.append("{")
                i += 2
                continue
            }

            literalBuf.append(chars[i])
            i += 1
        }
        flushLiteral()

        // Graph-wide deduplication (case-insensitive trimmed key, richer control wins, max 50 distinct keys)
        var order: [String] = []
        var mergedByKey: [String: PlaceholderTagSpec] = [:]

        for piece in pieces {
            guard case .interactive(let spec) = piece else { continue }
            if let existing = mergedByKey[spec.canonicalKey] {
                mergedByKey[spec.canonicalKey] = mergeSpecs(existing: existing, incoming: spec)
            } else if order.count < maxInteractiveKeys {
                order.append(spec.canonicalKey)
                mergedByKey[spec.canonicalKey] = spec
            }
        }

        // Normalize pieces: upgrade duplicate occurrences to the merged control spec while keeping
        // each occurrence's own transform (so `{{branch}}` and `{{shellquote:branch}}` do not bleed).
        // Demote keys beyond 50-key cap to literal.
        let normalizedPieces: [ResolvedPiece] = pieces.map { piece in
            guard case .interactive(let spec) = piece else { return piece }
            guard let merged = mergedByKey[spec.canonicalKey] else {
                return .literal(spec.rawSyntax)
            }
            return .interactive(PlaceholderTagSpec(
                id: spec.id,
                canonicalKey: merged.canonicalKey,
                displayLabel: merged.displayLabel,
                control: merged.control,
                transform: spec.transform,
                rawSyntax: spec.rawSyntax
            ))
        }

        let orderedFields = order.compactMap { mergedByKey[$0] }
        return PlaceholderDocument(pieces: normalizedPieces, fields: orderedFields, fieldsByKey: mergedByKey)
    }

    /// Computes initial interactive field values following canonical precedence:
    /// 1. Selected / Default Named Preset
    /// 2. Last Used values (when `rememberLastUsed == true` or explicitly requested)
    /// 3. Inline tag default (with nested system tokens like `{{clipboard}}` evaluated once)
    /// 4. Empty / default select option / default toggle state
    public static func initialValues(
        for document: PlaceholderDocument,
        context: PlaceholderContext,
        activePresetValues: [String: String]? = nil,
        lastUsedValues: [String: String]? = nil,
        useLastUsed: Bool = false
    ) -> [String: String] {
        var presetLower: [String: String] = [:]
        if let activePresetValues {
            for (k, v) in activePresetValues {
                presetLower[k.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = v
            }
        }
        var lastLower: [String: String] = [:]
        if useLastUsed, let lastUsedValues {
            for (k, v) in lastUsedValues {
                lastLower[k.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = v
            }
        }

        var result: [String: String] = [:]
        for field in document.fields {
            if let presetVal = presetLower[field.canonicalKey] {
                result[field.canonicalKey] = presetVal
                continue
            }
            if let lastVal = lastLower[field.canonicalKey] {
                result[field.canonicalKey] = lastVal
                continue
            }
            result[field.canonicalKey] = evaluateDefault(for: field.control, context: context)
        }
        return result
    }

    /// Evaluates the parsed document with provided interactive values (case-insensitive keys) + live system context.
    /// NEVER re-parses substituted user or clipboard strings.
    public static func render(
        document: PlaceholderDocument,
        values: [String: String],
        context: PlaceholderContext
    ) -> String {
        var normalizedValues: [String: String] = [:]
        normalizedValues.reserveCapacity(values.count)
        for (k, v) in values {
            normalizedValues[k.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = v
        }

        var output = ""
        output.reserveCapacity(document.pieces.count * 16)

        for piece in document.pieces {
            switch piece {
            case .literal(let text):
                output.append(text)
            case .system(let token):
                let resolved = resolveSystemToken(token.kind, context: context)
                output.append(applyTransform(resolved, transform: token.transform, dialect: context.shellDialect))
            case .interactive(let spec):
                let rawValue: String
                if let provided = normalizedValues[spec.canonicalKey] {
                    rawValue = provided
                } else {
                    rawValue = evaluateDefault(for: spec.control, context: context)
                }

                let finalValue: String
                switch spec.control {
                case .toggle(let clauseText, _):
                    let on = parseToggleBool(rawValue)
                    finalValue = on ? clauseText : ""
                case .text, .multiline, .select:
                    finalValue = rawValue
                }
                output.append(applyTransform(finalValue, transform: spec.transform, dialect: context.shellDialect))
            }
        }
        return output
    }

    /// Evaluates a single system token to its display/output string.
    public static func resolveSystemToken(_ kind: SystemTokenKind, context: PlaceholderContext) -> String {
        switch kind {
        case .clipboard:
            return context.clipboardText
        case .activeApp:
            return context.activeAppName
        case .date(let offset, let format):
            let adjusted = applyDateOffset(offset, to: context.now, calendar: context.calendar)
            return formatDate(adjusted, pattern: format ?? "YYYY-MM-DD", calendar: context.calendar)
        case .time(let format):
            return formatDate(context.now, pattern: format ?? "HH:mm", calendar: context.calendar)
        case .datetime:
            return formatDate(context.now, pattern: "YYYY-MM-DD HH:mm", calendar: context.calendar)
        }
    }

    /// Checks whether a value contains shell metacharacters that warrant a caution badge on Terminal cards.
    public static func containsShellControlCharacters(_ value: String) -> Bool {
        if value.contains("&&") || value.contains("||") || value.contains("$(") {
            return true
        }
        for ch in value {
            if ch == ";" || ch == "|" || ch == "`" || ch == "\n" || ch == "\r" {
                return true
            }
        }
        return false
    }

    public static func applyTransform(
        _ value: String,
        transform: PlaceholderSafetyTransform,
        dialect: PlaceholderShellDialect = .posix
    ) -> String {
        switch transform {
        case .none:
            return value
        case .shellQuote:
            return shellQuote(value, dialect: dialect)
        case .urlEncode:
            return urlEncodeRFC3986(value)
        }
    }

    public static func shellQuote(_ value: String, dialect: PlaceholderShellDialect) -> String {
        switch dialect {
        case .posix:
            return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
        case .powershell:
            return "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
        case .cmd:
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
    }

    public static func urlEncodeRFC3986(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.utf8.count)
        let hex = Array("0123456789ABCDEF")
        for byte in value.utf8 {
            let isUnreserved =
                (byte >= 0x41 && byte <= 0x5A) || // A-Z
                (byte >= 0x61 && byte <= 0x7A) || // a-z
                (byte >= 0x30 && byte <= 0x39) || // 0-9
                byte == 0x2D || byte == 0x5F || byte == 0x2E || byte == 0x7E // - _ . ~
            if isUnreserved {
                out.append(Character(UnicodeScalar(byte)))
            } else {
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 0x0F)])
            }
        }
        return out
    }

    public static func parseToggleBool(_ raw: String) -> Bool {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower == "true" || lower == "1" || lower == "yes" || lower == "on"
    }

    // MARK: - Internal Scanning & Parsing

    private struct ScannedSpan {
        let inner: String
        let raw: String
        let endIndex: Int
    }

    private static func scanTagSpan(chars: [Character], startIndex: Int) -> ScannedSpan? {
        let count = chars.count
        var j = startIndex + 2
        let limit = min(count, startIndex + 2 + maxTagSpanChars)
        var depth = 1

        while j < limit {
            let ch = chars[j]
            if ch == "\n" || ch == "\r" {
                return nil
            }
            if ch == "{", j + 1 < limit, chars[j + 1] == "{" {
                // Allow at most 1 nested system token (e.g., {{Ticket={{clipboard}}}})
                if depth >= 2 { return nil }
                depth += 1
                j += 2
                continue
            }
            if ch == "}", j + 1 < limit, chars[j + 1] == "}" {
                depth -= 1
                if depth == 0 {
                    let inner = String(chars[(startIndex + 2)..<j])
                    let raw = String(chars[startIndex..<(j + 2)])
                    return ScannedSpan(inner: inner, raw: raw, endIndex: j + 2)
                }
                j += 2
                continue
            }
            j += 1
        }
        return nil
    }

    private static func parseTagInner(_ innerRaw: String, rawSyntax: String, occurrenceId: String) -> ResolvedPiece? {
        let trimmed = innerRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Direct system tokens
        if let sysKind = parseSystemTokenKind(trimmed) {
            return .system(SystemTokenSpec(id: occurrenceId, kind: sysKind, transform: .none, rawSyntax: rawSyntax))
        }

        // 2. Known typed/modifier prefixes before first `:`
        if let colonIdx = trimmed.firstIndex(of: ":") {
            let prefix = String(trimmed[..<colonIdx]).trimmingCharacters(in: .whitespaces).lowercased()
            let rest = String(trimmed[trimmed.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)

            switch prefix {
            case "multiline":
                let (name, defRaw) = splitNameAndDefault(rest)
                guard isValidLabel(name) else { return nil }
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: name.lowercased(),
                    displayLabel: name,
                    control: .multiline(defaultValueRaw: defRaw),
                    transform: .none,
                    rawSyntax: rawSyntax
                ))

            case "optional":
                let (name, defRaw) = splitNameAndDefault(rest)
                guard isValidLabel(name) else { return nil }
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: name.lowercased(),
                    displayLabel: name,
                    control: .text(isOptional: true, defaultValueRaw: defRaw),
                    transform: .none,
                    rawSyntax: rawSyntax
                ))

            case "shellquote":
                if let sysKind = parseSystemTokenKind(rest) {
                    return .system(SystemTokenSpec(id: occurrenceId, kind: sysKind, transform: .shellQuote, rawSyntax: rawSyntax))
                }
                let (name, defRaw) = splitNameAndDefault(rest)
                guard isValidLabel(name) else { return nil }
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: name.lowercased(),
                    displayLabel: name,
                    control: .text(isOptional: false, defaultValueRaw: defRaw),
                    transform: .shellQuote,
                    rawSyntax: rawSyntax
                ))

            case "urlencode":
                if let sysKind = parseSystemTokenKind(rest) {
                    return .system(SystemTokenSpec(id: occurrenceId, kind: sysKind, transform: .urlEncode, rawSyntax: rawSyntax))
                }
                let (name, defRaw) = splitNameAndDefault(rest)
                guard isValidLabel(name) else { return nil }
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: name.lowercased(),
                    displayLabel: name,
                    control: .text(isOptional: false, defaultValueRaw: defRaw),
                    transform: .urlEncode,
                    rawSyntax: rawSyntax
                ))

            case "select":
                guard let pipeIdx = rest.firstIndex(of: "|") else { return nil }
                let label = String(rest[..<pipeIdx]).trimmingCharacters(in: .whitespaces)
                guard isValidLabel(label) else { return nil }
                let optionsRaw = String(rest[rest.index(after: pipeIdx)...])
                var options: [String] = []
                var defaultOpt: String?
                for piece in optionsRaw.split(separator: ",", omittingEmptySubsequences: false) {
                    var item = piece.trimmingCharacters(in: .whitespaces)
                    guard !item.isEmpty else { continue }
                    if item.hasPrefix("*") {
                        item = String(item.dropFirst()).trimmingCharacters(in: .whitespaces)
                        if !item.isEmpty && defaultOpt == nil {
                            defaultOpt = item
                        }
                    }
                    if !item.isEmpty {
                        options.append(item)
                    }
                }
                guard let firstOpt = options.first else { return nil }
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: label.lowercased(),
                    displayLabel: label,
                    control: .select(options: options, defaultOption: defaultOpt ?? firstOpt),
                    transform: .none,
                    rawSyntax: rawSyntax
                ))

            case "toggle", "toggle+":
                guard let pipeIdx = rest.firstIndex(of: "|") else { return nil }
                let label = String(rest[..<pipeIdx]).trimmingCharacters(in: .whitespaces)
                guard isValidLabel(label) else { return nil }
                let clause = String(rest[rest.index(after: pipeIdx)...]).trimmingCharacters(in: .whitespaces)
                return .interactive(PlaceholderTagSpec(
                    id: occurrenceId,
                    canonicalKey: label.lowercased(),
                    displayLabel: label,
                    control: .toggle(clauseText: clause, defaultOn: prefix == "toggle+"),
                    transform: .none,
                    rawSyntax: rawSyntax
                ))

            default:
                // Unknown colon expression (e.g. React JSX `style={{ color: 'red' }}`) -> must remain literal!
                // Note: allow `{{Name=http://...}}` only when `=` appears BEFORE `:`.
                if let eqIdx = trimmed.firstIndex(of: "="), eqIdx < colonIdx {
                    break
                }
                return nil
            }
        }

        // 3. Plain text placeholder: `{{Name}}` or `{{Name=default}}`
        let (name, defRaw) = splitNameAndDefault(trimmed)
        guard isValidLabel(name) else { return nil }
        return .interactive(PlaceholderTagSpec(
            id: occurrenceId,
            canonicalKey: name.lowercased(),
            displayLabel: name,
            control: .text(isOptional: false, defaultValueRaw: defRaw),
            transform: .none,
            rawSyntax: rawSyntax
        ))
    }

    private static func splitNameAndDefault(_ input: String) -> (name: String, defaultRaw: String) {
        if let eqIdx = input.firstIndex(of: "=") {
            let name = String(input[..<eqIdx]).trimmingCharacters(in: .whitespaces)
            let defRaw = String(input[input.index(after: eqIdx)...]).trimmingCharacters(in: .whitespaces)
            return (name, defRaw)
        }
        return (input.trimmingCharacters(in: .whitespaces), "")
    }

    private static func isValidLabel(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 64 else { return false }
        let scalars = Array(name.unicodeScalars)
        guard let first = scalars.first else { return false }
        let isFirstValid =
            (first.value >= 0x41 && first.value <= 0x5A) || // A-Z
            (first.value >= 0x61 && first.value <= 0x7A) || // a-z
            (first.value >= 0x30 && first.value <= 0x39) || // 0-9
            first == "_"
        guard isFirstValid else { return false }

        for s in scalars {
            let ok =
                (s.value >= 0x41 && s.value <= 0x5A) ||
                (s.value >= 0x61 && s.value <= 0x7A) ||
                (s.value >= 0x30 && s.value <= 0x39) ||
                s == "_" || s == " " || s == "-" || s == "/" || s == "?" || s == "#"
            if !ok { return false }
        }
        return true
    }

    private static func parseSystemTokenKind(_ trimmed: String) -> SystemTokenKind? {
        let lower = trimmed.lowercased()
        if lower == "clipboard" { return .clipboard }
        if lower == "active_app" { return .activeApp }
        if lower == "datetime" { return .datetime }
        if lower == "date" { return .date(offset: nil, format: nil) }
        if lower == "time" { return .time(format: nil) }

        if lower.hasPrefix("date:") {
            let spec = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            guard !spec.isEmpty else { return .date(offset: nil, format: nil) }
            if let pipeIdx = spec.firstIndex(of: "|") {
                let left = String(spec[..<pipeIdx]).trimmingCharacters(in: .whitespaces)
                let fmt = String(spec[spec.index(after: pipeIdx)...]).trimmingCharacters(in: .whitespaces)
                if let offset = parseDateOffset(left) {
                    return .date(offset: offset, format: fmt.isEmpty ? nil : fmt)
                }
                return .date(offset: nil, format: spec)
            }
            if let offset = parseDateOffset(spec) {
                return .date(offset: offset, format: nil)
            }
            return .date(offset: nil, format: spec)
        }

        if lower.hasPrefix("time:") {
            let fmt = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            return .time(format: fmt.isEmpty ? nil : fmt)
        }

        return nil
    }

    /// Escapes every `{{` opener as `\{{` so untrusted text (`@Terminal`, `@AITask`, or cards with
    /// `disablePlaceholders == true`) round-trips verbatim through `PlaceholderEngine.parse` with zero live evaluation.
    public static func escapeLiteralText(_ text: String) -> String {
        guard text.contains("{{") else { return text }
        return text.replacingOccurrences(of: "{{", with: "\\{{")
    }

    private static let maxDateOffsetDays = 3650
    private static let maxDateOffsetWeeks = 520

    private static func parseDateOffset(_ raw: String) -> PlaceholderDateOffset? {
        let parts = raw.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        guard parts[0].hasPrefix("+") || parts[0].hasPrefix("-"),
              let rawAmount = Int(parts[0]) else { return nil }

        if parts.count == 2 {
            if parts[1] == "day" || parts[1] == "days" {
                let clamped = max(-maxDateOffsetDays, min(maxDateOffsetDays, rawAmount))
                return PlaceholderDateOffset(amount: clamped, unit: .days)
            }
            if parts[1] == "week" || parts[1] == "weeks" {
                let clamped = max(-maxDateOffsetWeeks, min(maxDateOffsetWeeks, rawAmount))
                return PlaceholderDateOffset(amount: clamped, unit: .weeks)
            }
        } else if parts.count == 3 {
            if parts[1] == "business", (parts[2] == "day" || parts[2] == "days") {
                let clamped = max(-maxDateOffsetDays, min(maxDateOffsetDays, rawAmount))
                return PlaceholderDateOffset(amount: clamped, unit: .businessDays)
            }
        }
        return nil
    }

    private static func mergeSpecs(existing: PlaceholderTagSpec, incoming: PlaceholderTagSpec) -> PlaceholderTagSpec {
        let chosenControl: PlaceholderControlKind
        if incoming.control.richnessRank > existing.control.richnessRank {
            chosenControl = incoming.control
        } else if incoming.control.richnessRank == existing.control.richnessRank {
            if case .text(let exOpt, let exDef) = existing.control,
               case .text(let inOpt, let inDef) = incoming.control {
                let mergedDefault = existing.control.hasNonEmptyDefault ? exDef : (incoming.control.hasNonEmptyDefault ? inDef : exDef)
                chosenControl = .text(isOptional: exOpt && inOpt, defaultValueRaw: mergedDefault)
            } else if !existing.control.hasNonEmptyDefault && incoming.control.hasNonEmptyDefault {
                chosenControl = incoming.control
            } else {
                chosenControl = existing.control
            }
        } else {
            chosenControl = existing.control
        }

        let chosenTransform = existing.transform != .none ? existing.transform : incoming.transform
        return PlaceholderTagSpec(
            id: existing.id,
            canonicalKey: existing.canonicalKey,
            displayLabel: existing.displayLabel,
            control: chosenControl,
            transform: chosenTransform,
            rawSyntax: existing.rawSyntax
        )
    }

    private static func evaluateDefault(for control: PlaceholderControlKind, context: PlaceholderContext) -> String {
        switch control {
        case .text(_, let raw), .multiline(let raw):
            return evaluateNestedSystemTokensOnly(in: raw, context: context)
        case .select(_, let defOpt):
            return defOpt
        case .toggle(_, let defaultOn):
            return defaultOn ? "true" : "false"
        }
    }

    /// Evaluates ONLY system tokens inside a tag's default value (e.g., `{{Ticket={{clipboard}}}}`), non-recursively.
    private static func evaluateNestedSystemTokensOnly(in raw: String, context: PlaceholderContext) -> String {
        guard raw.contains("{{") else { return raw }
        let chars = Array(raw)
        let count = chars.count
        var out = ""
        var i = 0
        while i < count {
            if chars[i] == "{", i + 1 < count, chars[i + 1] == "{" {
                if let span = scanTagSpan(chars: chars, startIndex: i) {
                    let trimmed = span.inner.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let sys = parseSystemTokenKind(trimmed) {
                        out.append(resolveSystemToken(sys, context: context))
                        i = span.endIndex
                        continue
                    }
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    private static func applyDateOffset(_ offset: PlaceholderDateOffset?, to date: Date, calendar: Calendar) -> Date {
        guard let offset, offset.amount != 0 else { return date }
        switch offset.unit {
        case .days:
            return calendar.date(byAdding: .day, value: offset.amount, to: date) ?? date
        case .weeks:
            return calendar.date(byAdding: .day, value: offset.amount * 7, to: date) ?? date
        case .businessDays:
            var remaining = abs(offset.amount)
            let step = offset.amount > 0 ? 1 : -1
            var cursor = date
            while remaining > 0 {
                guard let next = calendar.date(byAdding: .day, value: step, to: cursor) else { break }
                cursor = next
                let weekday = calendar.component(.weekday, from: cursor) // 1 = Sun, 7 = Sat
                if weekday != 1 && weekday != 7 {
                    remaining -= 1
                }
            }
            return cursor
        }
    }

    private static let monthNamesFull = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
    private static let monthNamesShort = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]
    private static let weekdayNamesFull = [
        "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
    ]
    private static let weekdayNamesShort = [
        "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat",
    ]

    /// Deterministic token formatter guaranteeing 100% cross-OS parity between macOS & Windows.
    private static func formatDate(_ date: Date, pattern: String, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: date)
        let year = comps.year ?? 2026
        let month = max(1, min(12, comps.month ?? 1))
        let day = max(1, min(31, comps.day ?? 1))
        let weekday = max(1, min(7, comps.weekday ?? 1))
        let hour24 = max(0, min(23, comps.hour ?? 0))
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let minute = max(0, min(59, comps.minute ?? 0))
        let second = max(0, min(59, comps.second ?? 0))

        let tokens: [(String, String)] = [
            ("YYYY", String(format: "%04d", year)),
            ("YY", String(format: "%02d", year % 100)),
            ("MMMM", monthNamesFull[month - 1]),
            ("MMM", monthNamesShort[month - 1]),
            ("MM", String(format: "%02d", month)),
            ("M", "\(month)"),
            ("dddd", weekdayNamesFull[weekday - 1]),
            ("ddd", weekdayNamesShort[weekday - 1]),
            ("DD", String(format: "%02d", day)),
            ("D", "\(day)"),
            ("HH", String(format: "%02d", hour24)),
            ("H", "\(hour24)"),
            ("hh", String(format: "%02d", hour12)),
            ("h", "\(hour12)"),
            ("mm", String(format: "%02d", minute)),
            ("ss", String(format: "%02d", second)),
            ("A", hour24 >= 12 ? "PM" : "AM"),
            ("a", hour24 >= 12 ? "pm" : "am"),
        ]

        var out = ""
        var idx = pattern.startIndex
        while idx < pattern.endIndex {
            var matched = false
            let tail = pattern[idx...]
            for (tok, rep) in tokens {
                if tail.hasPrefix(tok) {
                    out.append(rep)
                    idx = pattern.index(idx, offsetBy: tok.count)
                    matched = true
                    break
                }
            }
            if !matched {
                out.append(pattern[idx])
                idx = pattern.index(after: idx)
            }
        }
        return out
    }
}
