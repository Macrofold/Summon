import Foundation
import AppKit
import os

public enum SymbolCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case writing = "Writing"
    case code = "Code"
    case research = "Research"
    case planning = "Planning"
    case people = "People"
    case personal = "Personal"
    case communication = "Communication"
    case media = "Media"
    case tools = "Tools"

    public var id: String { rawValue }
}

public struct SymbolItem: Identifiable, Equatable, Hashable, Sendable {
    public let name: String
    public let label: String
    public let category: SymbolCategory
    public let keywords: [String]

    public var id: String { name }

    public init(name: String, label: String, category: SymbolCategory, keywords: [String] = []) {
        self.name = name
        self.label = label
        self.category = category
        self.keywords = keywords
    }

    public func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if label.range(of: trimmed, options: options) != nil { return true }
        if name.range(of: trimmed, options: options) != nil { return true }
        if category.rawValue.range(of: trimmed, options: options) != nil { return true }
        return keywords.contains { $0.range(of: trimmed, options: options) != nil }
    }
}

public enum SymbolCatalog {
    public static let defaultSymbolName = "doc.text"

    private static let availabilityCache = OSAllocatedUnfairLock<[String: Bool]>(initialState: [:])

    /// Checks whether an SF Symbol exists on the currently running macOS version (§6.3).
    /// Memoized in an O(1) cache so SwiftUI card renders never allocate `NSImage` per hover/frame.
    public static func isSymbolAvailable(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        if let cached = availabilityCache.withLock({ $0[name] }) {
            return cached
        }
        let exists = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        availabilityCache.withLock { dict in
            if dict.count > 1024 { dict.removeAll(keepingCapacity: true) }
            dict[name] = exists
        }
        return exists
    }

    /// Cached list of all curated symbols filtered to those supported on the running OS.
    public static let availableSymbols: [SymbolItem] = {
        allCuratedSymbols.filter { isSymbolAvailable($0.name) }
    }()

    public static func symbols(in category: SymbolCategory, matching query: String = "") -> [SymbolItem] {
        let base = category == .all
            ? availableSymbols
            : availableSymbols.filter { $0.category == category }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return base }
        return base.filter { $0.matches(query: trimmed) }
    }

    public static func item(for name: String?) -> SymbolItem? {
        guard let name else { return nil }
        return availableSymbols.first { $0.name == name }
    }

    public static func preferredDefaultSymbol() -> String {
        if isSymbolAvailable(defaultSymbolName) { return defaultSymbolName }
        return availableSymbols.first?.name ?? "square.text.square"
    }

    private static let allCuratedSymbols: [SymbolItem] = [
        // MARK: Writing
        SymbolItem(name: "doc.text", label: "Document", category: .writing, keywords: ["snippet", "text", "note", "prompt", "page"]),
        SymbolItem(name: "doc.plaintext", label: "Plain Text", category: .writing, keywords: ["markdown", "draft", "copy"]),
        SymbolItem(name: "doc.richtext", label: "Rich Text", category: .writing, keywords: ["article", "formatted", "report"]),
        SymbolItem(name: "doc.append", label: "Append Document", category: .writing, keywords: ["add", "section", "compose"]),
        SymbolItem(name: "doc.on.doc", label: "Copy Pages", category: .writing, keywords: ["duplicate", "template", "snippet"]),
        SymbolItem(name: "doc.on.clipboard", label: "Clipboard", category: .writing, keywords: ["paste", "copy", "buffer"]),
        SymbolItem(name: "note.text", label: "Note", category: .writing, keywords: ["memo", "reminder", "quick"]),
        SymbolItem(name: "pencil", label: "Pencil", category: .writing, keywords: ["edit", "write", "draft", "author"]),
        SymbolItem(name: "pencil.line", label: "Writing Line", category: .writing, keywords: ["compose", "revise", "copyedit"]),
        SymbolItem(name: "pencil.and.outline", label: "Outline", category: .writing, keywords: ["structure", "plan", "draft"]),
        SymbolItem(name: "highlighter", label: "Highlighter", category: .writing, keywords: ["emphasize", "review", "annotate"]),
        SymbolItem(name: "text.alignleft", label: "Paragraph", category: .writing, keywords: ["prose", "format", "copy"]),
        SymbolItem(name: "text.quote", label: "Quote", category: .writing, keywords: ["citation", "excerpt", "callout"]),
        SymbolItem(name: "list.bullet", label: "Bullet List", category: .writing, keywords: ["points", "summary", "items"]),
        SymbolItem(name: "list.number", label: "Numbered List", category: .writing, keywords: ["steps", "procedure", "instructions"]),
        SymbolItem(name: "text.book.closed", label: "Handbook", category: .writing, keywords: ["guide", "manual", "reference", "rules"]),
        SymbolItem(name: "book", label: "Book", category: .writing, keywords: ["reading", "story", "lore", "chapter"]),
        SymbolItem(name: "book.pages", label: "Pages", category: .writing, keywords: ["manuscript", "chapters", "notes"]),
        SymbolItem(name: "character.book.closed", label: "Dictionary", category: .writing, keywords: ["glossary", "terms", "vocabulary"]),
        SymbolItem(name: "signature", label: "Signature", category: .writing, keywords: ["signoff", "closing", "email"]),
        SymbolItem(name: "textformat", label: "Typography", category: .writing, keywords: ["style", "tone", "voice"]),
        SymbolItem(name: "newspaper", label: "Newsletter", category: .writing, keywords: ["briefing", "update", "press"]),
        SymbolItem(name: "scroll", label: "Scroll", category: .writing, keywords: ["lore", "legend", "script", "rpg"]),

        // MARK: Code
        SymbolItem(name: "chevron.left.forwardslash.chevron.right", label: "Code", category: .code, keywords: ["programming", "dev", "source", "script"]),
        SymbolItem(name: "terminal", label: "Terminal", category: .code, keywords: ["cli", "shell", "bash", "zsh", "command"]),
        SymbolItem(name: "apple.terminal", label: "Console", category: .code, keywords: ["command", "prompt", "shell"]),
        SymbolItem(name: "curlybraces", label: "JSON / Braces", category: .code, keywords: ["schema", "object", "api", "code"]),
        SymbolItem(name: "curlybraces.square", label: "Block Code", category: .code, keywords: ["syntax", "module", "package"]),
        SymbolItem(name: "cpu", label: "CPU", category: .code, keywords: ["compute", "performance", "system", "architecture"]),
        SymbolItem(name: "memorychip", label: "Memory", category: .code, keywords: ["ram", "cache", "hardware"]),
        SymbolItem(name: "server.rack", label: "Server", category: .code, keywords: ["backend", "infra", "cloud", "deploy"]),
        SymbolItem(name: "externaldrive", label: "Database", category: .code, keywords: ["storage", "disk", "sql", "persistence"]),
        SymbolItem(name: "cylinder.split.1x2", label: "Data Store", category: .code, keywords: ["database", "table", "sql", "schema"]),
        SymbolItem(name: "ladybug", label: "Bug", category: .code, keywords: ["debug", "fix", "issue", "qa", "error"]),
        SymbolItem(name: "ant", label: "Inspect Bug", category: .code, keywords: ["triage", "defect", "trace"]),
        SymbolItem(name: "hammer", label: "Build", category: .code, keywords: ["compile", "tool", "refactor"]),
        SymbolItem(name: "wrench.and.screwdriver", label: "Engineering", category: .code, keywords: ["fix", "maintain", "config", "setup"]),
        SymbolItem(name: "gearshape", label: "Settings", category: .code, keywords: ["config", "options", "preferences"]),
        SymbolItem(name: "gearshape.2", label: "Automation", category: .code, keywords: ["pipeline", "workflow", "ci", "cd"]),
        SymbolItem(name: "arrow.triangle.branch", label: "Git Branch", category: .code, keywords: ["git", "pr", "merge", "version"]),
        SymbolItem(name: "arrow.triangle.pull", label: "Pull Request", category: .code, keywords: ["review", "git", "diff", "code review"]),
        SymbolItem(name: "shippingbox", label: "Package", category: .code, keywords: ["release", "bundle", "dependency", "ship"]),
        SymbolItem(name: "lock.shield", label: "Security", category: .code, keywords: ["auth", "hardening", "audit", "privacy"]),
        SymbolItem(name: "checkmark.shield", label: "Verified", category: .code, keywords: ["safe", "compliance", "test", "pass"]),
        SymbolItem(name: "network", label: "Network", category: .code, keywords: ["http", "api", "web", "rest", "graphql"]),
        SymbolItem(name: "bolt", label: "Performance", category: .code, keywords: ["fast", "optimize", "speed", "latency"]),
        SymbolItem(name: "gauge.with.dots.needle.67percent", label: "Benchmark", category: .code, keywords: ["metrics", "speed", "profiling"]),
        SymbolItem(name: "testtube.2", label: "Tests", category: .code, keywords: ["unit", "spec", "qa", "experiment"]),

        // MARK: Research
        SymbolItem(name: "magnifyingglass", label: "Search", category: .research, keywords: ["find", "lookup", "query", "explore"]),
        SymbolItem(name: "sparkle.magnifyingglass", label: "Deep Research", category: .research, keywords: ["investigate", "discover", "analysis"]),
        SymbolItem(name: "binoculars", label: "Explore", category: .research, keywords: ["scout", "review", "survey"]),
        SymbolItem(name: "scope", label: "Focus", category: .research, keywords: ["target", "precision", "objective"]),
        SymbolItem(name: "lightbulb", label: "Idea", category: .research, keywords: ["brainstorm", "insight", "concept", "hypothesis"]),
        SymbolItem(name: "brain", label: "Thinking", category: .research, keywords: ["reasoning", "strategy", "mental model"]),
        SymbolItem(name: "atom", label: "Science", category: .research, keywords: ["physics", "lab", "theory", "model"]),
        SymbolItem(name: "flask", label: "Experiment", category: .research, keywords: ["chemistry", "test", "prototype"]),
        SymbolItem(name: "chart.bar", label: "Bar Chart", category: .research, keywords: ["data", "analytics", "metrics", "stats"]),
        SymbolItem(name: "chart.xyaxis.line", label: "Trend", category: .research, keywords: ["growth", "graph", "report", "forecast"]),
        SymbolItem(name: "chart.pie", label: "Breakdown", category: .research, keywords: ["distribution", "share", "ratio"]),
        SymbolItem(name: "tablecells", label: "Table", category: .research, keywords: ["matrix", "spreadsheet", "comparison"]),
        SymbolItem(name: "globe", label: "Web / Global", category: .research, keywords: ["world", "sources", "internet", "market"]),
        SymbolItem(name: "graduationcap", label: "Study", category: .research, keywords: ["learn", "academic", "paper", "course"]),
        SymbolItem(name: "books.vertical", label: "Library", category: .research, keywords: ["archive", "collection", "knowledge"]),
        SymbolItem(name: "bookmark", label: "Bookmark", category: .research, keywords: ["save", "reference", "favorite"]),
        SymbolItem(name: "link", label: "Link", category: .research, keywords: ["reference", "url", "citation", "connect"]),
        SymbolItem(name: "eye", label: "Review", category: .research, keywords: ["inspect", "observe", "audit", "check"]),

        // MARK: Planning
        SymbolItem(name: "checklist", label: "Checklist", category: .planning, keywords: ["tasks", "todo", "acceptance", "criteria"]),
        SymbolItem(name: "checkmark.circle", label: "Done", category: .planning, keywords: ["complete", "approve", "verified"]),
        SymbolItem(name: "calendar", label: "Calendar", category: .planning, keywords: ["schedule", "date", "sprint", "deadline"]),
        SymbolItem(name: "clock", label: "Clock", category: .planning, keywords: ["time", "duration", "estimate", "timer"]),
        SymbolItem(name: "flag", label: "Milestone", category: .planning, keywords: ["goal", "priority", "marker"]),
        SymbolItem(name: "target", label: "Goal", category: .planning, keywords: ["okr", "objective", "kpi", "aim"]),
        SymbolItem(name: "map", label: "Roadmap", category: .planning, keywords: ["journey", "strategy", "plan", "direction"]),
        SymbolItem(name: "signpost.right", label: "Decision", category: .planning, keywords: ["direction", "choice", "tradeoff"]),
        SymbolItem(name: "square.grid.2x2", label: "Matrix", category: .planning, keywords: ["canvas", "board", "quadrant", "layout"]),
        SymbolItem(name: "rectangle.3.group", label: "Kanban", category: .planning, keywords: ["columns", "board", "workflow", "project"]),
        SymbolItem(name: "folder", label: "Project", category: .planning, keywords: ["collection", "workspace", "files"]),
        SymbolItem(name: "tray.full", label: "Backlog", category: .planning, keywords: ["inbox", "queue", "triage"]),
        SymbolItem(name: "briefcase", label: "Work", category: .planning, keywords: ["business", "client", "project", "enterprise"]),
        SymbolItem(name: "building.2", label: "Organization", category: .planning, keywords: ["company", "team", "office"]),
        SymbolItem(name: "dollarsign.circle", label: "Budget", category: .planning, keywords: ["finance", "pricing", "cost", "revenue"]),
        SymbolItem(name: "exclamationmark.triangle", label: "Risk", category: .planning, keywords: ["warning", "blocker", "caution"]),
        SymbolItem(name: "star", label: "Priority", category: .planning, keywords: ["favorite", "important", "featured"]),
        SymbolItem(name: "pin", label: "Pinned", category: .planning, keywords: ["sticky", "important", "keep"]),

        // MARK: People
        SymbolItem(name: "person", label: "Person", category: .people, keywords: ["user", "persona", "profile", "author"]),
        SymbolItem(name: "person.2", label: "Team", category: .people, keywords: ["collaborate", "group", "meeting", "pair"]),
        SymbolItem(name: "person.3", label: "Audience", category: .people, keywords: ["community", "customers", "stakeholders"]),
        SymbolItem(name: "person.crop.circle", label: "Role", category: .people, keywords: ["persona", "system prompt", "identity"]),
        SymbolItem(name: "person.text.rectangle", label: "Bio / Card", category: .people, keywords: ["contact", "profile", "character"]),
        SymbolItem(name: "figure.walk", label: "User Flow", category: .people, keywords: ["journey", "walkthrough", "onboarding"]),
        SymbolItem(name: "hand.raised", label: "Guardrail", category: .people, keywords: ["stop", "constraint", "policy", "rule"]),
        SymbolItem(name: "hand.thumbsup", label: "Approval", category: .people, keywords: ["good", "positive", "feedback"]),
        SymbolItem(name: "theatermasks", label: "Persona", category: .people, keywords: ["roleplay", "voice", "character", "acting"]),
        SymbolItem(name: "crown", label: "Leader", category: .people, keywords: ["executive", "vip", "king", "game master"]),
        SymbolItem(name: "shield", label: "Defense", category: .people, keywords: ["rpg", "guard", "protect", "legend"]),

        // MARK: Personal
        SymbolItem(name: "house", label: "Home", category: .personal, keywords: ["personal", "life", "daily"]),
        SymbolItem(name: "heart", label: "Heart", category: .personal, keywords: ["love", "favorite", "health", "care"]),
        SymbolItem(name: "sun.max", label: "Morning", category: .personal, keywords: ["daily", "bright", "energy", "day"]),
        SymbolItem(name: "moon.stars", label: "Evening", category: .personal, keywords: ["night", "journal", "reflect", "sleep"]),
        SymbolItem(name: "cup.and.saucer", label: "Coffee", category: .personal, keywords: ["break", "casual", "chat", "morning"]),
        SymbolItem(name: "leaf", label: "Calm", category: .personal, keywords: ["nature", "growth", "wellness", "fresh"]),
        SymbolItem(name: "flame", label: "Focus / Streak", category: .personal, keywords: ["hot", "urgent", "passion", "fire"]),
        SymbolItem(name: "sparkles", label: "Polish", category: .personal, keywords: ["magic", "enhance", "refine", "shine"]),
        SymbolItem(name: "wand.and.stars", label: "Transform", category: .personal, keywords: ["magic", "create", "style", "rpg"]),
        SymbolItem(name: "dice", label: "Dice / Game", category: .personal, keywords: ["rpg", "open legend", "tabletop", "random"]),
        SymbolItem(name: "gamecontroller", label: "Gaming", category: .personal, keywords: ["play", "campaign", "quest"]),
        SymbolItem(name: "airplane", label: "Travel", category: .personal, keywords: ["trip", "flight", "itinerary"]),
        SymbolItem(name: "cart", label: "Shopping", category: .personal, keywords: ["buy", "groceries", "list"]),
        SymbolItem(name: "fork.knife", label: "Food / Recipe", category: .personal, keywords: ["cooking", "meal", "dinner"]),
        SymbolItem(name: "figure.run", label: "Fitness", category: .personal, keywords: ["workout", "health", "exercise"]),
        SymbolItem(name: "gift", label: "Gift", category: .personal, keywords: ["present", "celebration", "idea"]),
        SymbolItem(name: "music.note", label: "Music", category: .personal, keywords: ["song", "audio", "playlist"]),

        // MARK: Communication
        SymbolItem(name: "bubble.left", label: "Message", category: .communication, keywords: ["chat", "reply", "comment", "prompt"]),
        SymbolItem(name: "bubble.left.and.bubble.right", label: "Conversation", category: .communication, keywords: ["dialogue", "interview", "discussion"]),
        SymbolItem(name: "envelope", label: "Email", category: .communication, keywords: ["mail", "outreach", "letter", "template"]),
        SymbolItem(name: "paperplane", label: "Send", category: .communication, keywords: ["publish", "deliver", "share"]),
        SymbolItem(name: "megaphone", label: "Announcement", category: .communication, keywords: ["launch", "marketing", "broadcast"]),
        SymbolItem(name: "bell", label: "Reminder", category: .communication, keywords: ["alert", "notify", "ping"]),
        SymbolItem(name: "phone", label: "Call", category: .communication, keywords: ["meeting", "voice", "support"]),
        SymbolItem(name: "video", label: "Video Call", category: .communication, keywords: ["demo", "zoom", "presentation"]),
        SymbolItem(name: "questionmark.circle", label: "Question", category: .communication, keywords: ["faq", "help", "ask", "clarify"]),
        SymbolItem(name: "info.circle", label: "Info", category: .communication, keywords: ["context", "details", "about"]),

        // MARK: Media
        SymbolItem(name: "photo", label: "Image", category: .media, keywords: ["picture", "visual", "design", "asset"]),
        SymbolItem(name: "paintbrush", label: "Design", category: .media, keywords: ["ui", "ux", "art", "style", "theme"]),
        SymbolItem(name: "paintpalette", label: "Palette", category: .media, keywords: ["color", "brand", "visual"]),
        SymbolItem(name: "camera", label: "Camera", category: .media, keywords: ["screenshot", "photo", "capture"]),
        SymbolItem(name: "film", label: "Video", category: .media, keywords: ["movie", "storyboard", "script"]),
        SymbolItem(name: "waveform", label: "Audio", category: .media, keywords: ["podcast", "voice", "transcript"]),
        SymbolItem(name: "rectangle.on.rectangle", label: "Layout", category: .media, keywords: ["window", "cards", "overlay", "ui"]),
        SymbolItem(name: "square.stack.3d.up", label: "Layers", category: .media, keywords: ["architecture", "stack", "components"]),
        SymbolItem(name: "cube", label: "Component", category: .media, keywords: ["3d", "block", "object", "module"]),
        SymbolItem(name: "puzzlepiece", label: "Module", category: .media, keywords: ["plugin", "extension", "compose", "part"]),

        // MARK: Tools
        SymbolItem(name: "scissors", label: "Trim / Cut", category: .tools, keywords: ["shorten", "condense", "edit"]),
        SymbolItem(name: "slider.horizontal.3", label: "Controls", category: .tools, keywords: ["tune", "parameters", "adjust"]),
        SymbolItem(name: "dial.medium", label: "Tone / Level", category: .tools, keywords: ["temperature", "intensity", "balance"]),
        SymbolItem(name: "key", label: "Key", category: .tools, keywords: ["access", "secret", "important", "unlock"]),
        SymbolItem(name: "tag", label: "Label", category: .tools, keywords: ["category", "metadata", "classify"]),
        SymbolItem(name: "paperclip", label: "Attachment", category: .tools, keywords: ["file", "embed", "include"]),
        SymbolItem(name: "compass.drawing", label: "Blueprint", category: .tools, keywords: ["spec", "design", "plan", "draft"]),
        SymbolItem(name: "ruler", label: "Measure", category: .tools, keywords: ["grid", "align", "sizing", "spacing"]),
        SymbolItem(name: "archivebox", label: "Archive", category: .tools, keywords: ["store", "backup", "vault"]),
        SymbolItem(name: "arrow.2.squarepath", label: "Iterate", category: .tools, keywords: ["loop", "refine", "cycle", "repeat"])
    ]
}
