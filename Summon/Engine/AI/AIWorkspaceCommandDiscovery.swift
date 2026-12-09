import Foundation

/// Source of a discovered slash command or agent skill shown in the unified AI composer `/` menu.
public enum AISlashCommandSource: String, Equatable, Hashable, Sendable {
    case builtIn = "Built-in"
    case project = "Project"
    case global = "Global"
    case session = "Agent"
}

/// One autocompleteable `/` command or reusable skill discovered from local configs, project files, or active agent session.
public struct AISlashCommandItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { "\(source.rawValue):\(name)" }
    /// Command token without leading slash (e.g. `"review"`, `"compact"`, `"grill-me"`).
    public let name: String
    public let description: String
    public let source: AISlashCommandSource
    /// Optional raw Markdown prompt body for local `.md` commands/skills so non-CLI providers can expand them too.
    public let promptBody: String?

    public init(name: String, description: String, source: AISlashCommandSource, promptBody: String? = nil) {
        self.name = name
        self.description = description
        self.source = source
        self.promptBody = promptBody
    }
}

/// Off-main-actor discovery of local project & global slash commands/skills and project `@file` candidates.
/// Keeps disk traversal strictly off `@MainActor` with hard bounds so large workspaces stay snappy.
public enum AIWorkspaceCommandDiscovery {
    public static let maxIndexedFiles = 3_000

    public static let builtInCommands: [AISlashCommandItem] = [
        AISlashCommandItem(name: "clear", description: "Start a fresh conversation in this window", source: .builtIn),
        AISlashCommandItem(name: "diff", description: "Attach current Git workspace diff into this prompt", source: .builtIn),
        AISlashCommandItem(name: "clipboard", description: "Attach current clipboard text or screenshot", source: .builtIn),
        AISlashCommandItem(
            name: "checklist",
            description: "Respond as an actionable Markdown checklist (1-click → Checklist card)",
            source: .builtIn,
            promptBody: "Respond as a concise, actionable Markdown checklist (`- [ ] ...`) ordered by priority. Avoid extra preamble."
        ),
        AISlashCommandItem(
            name: "summarize",
            description: "Distill into key takeaways, decisions, and next steps",
            source: .builtIn,
            promptBody: "Summarize cleanly into: 1) Key Takeaways (3–5 bullets), 2) Decisions/Risks, and 3) Concrete Next Steps."
        ),
        AISlashCommandItem(
            name: "snippet",
            description: "Draft a reusable template with {{placeholders}} (1-click → Snippet card)",
            source: .builtIn,
            promptBody: "Write a clean, reusable template using `{{placeholder}}` merge tags for variable fields so I can save it directly as a Summon Snippet card."
        ),
        AISlashCommandItem(
            name: "compact",
            description: "Summarize history to free up context window",
            source: .builtIn,
            promptBody: "Provide a compact summary of our conversation so far (goals, decisions made, files touched, and open next steps) so we can continue cleanly."
        ),
        AISlashCommandItem(name: "cost", description: "Show current token & context window usage", source: .builtIn),
        AISlashCommandItem(
            name: "review",
            description: "Review recent code changes for bugs & regressions",
            source: .builtIn,
            promptBody: "Review the current changes or context for correctness bugs, edge cases, concurrency issues, security gaps, and missing tests."
        ),
        AISlashCommandItem(
            name: "plan",
            description: "Propose a step-by-step plan before editing files",
            source: .builtIn,
            promptBody: "Inspect the relevant context and propose a concise, step-by-step implementation plan with tradeoffs before making edits."
        ),
        AISlashCommandItem(
            name: "init",
            description: "Inspect project structure and summarize conventions",
            source: .builtIn,
            promptBody: "Inspect the project structure, key entry points, build/test commands, and coding conventions, and summarize them concisely."
        )
    ]

    /// Discovers project + global slash commands and skills off `@MainActor`.
    public static func discoverSlashCommands(
        workingDirectory: String,
        sessionCommands: [String] = [],
        homeDirectory: String = NSHomeDirectory()
    ) async -> [AISlashCommandItem] {
        await Task.detached(priority: .utility) {
            discoverSlashCommandsSync(
                workingDirectory: workingDirectory,
                sessionCommands: sessionCommands,
                homeDirectory: homeDirectory
            )
        }.value
    }

    public static func discoverSlashCommandsSync(
        workingDirectory: String,
        sessionCommands: [String] = [],
        homeDirectory: String = NSHomeDirectory()
    ) -> [AISlashCommandItem] {
        var byName: [String: AISlashCommandItem] = [:]
        var orderedNames: [String] = []

        func register(_ item: AISlashCommandItem) {
            let key = item.name.lowercased()
            guard !key.isEmpty else { return }
            if byName[key] == nil {
                orderedNames.append(key)
                byName[key] = item
            }
        }

        let expandedDir = (workingDirectory as NSString).expandingTildeInPath
        let expandedHome = (homeDirectory as NSString).expandingTildeInPath

        // 1. Project-local commands & skills (highest priority)
        if !expandedDir.isEmpty {
            let projectURL = URL(fileURLWithPath: expandedDir, isDirectory: true)
            for item in scanCommandsDirectory(projectURL.appendingPathComponent(".claude/commands"), source: .project) {
                register(item)
            }
            for item in scanCommandsDirectory(projectURL.appendingPathComponent(".grok/commands"), source: .project) {
                register(item)
            }
            for rel in [".claude/skills", ".agents/skills", ".codex/skills"] {
                for item in scanSkillsDirectory(projectURL.appendingPathComponent(rel), source: .project) {
                    register(item)
                }
            }
        }

        // 2. User-global commands & skills (~/.claude, ~/.codex, ~/.agents, ~/.grok)
        if !expandedHome.isEmpty {
            let homeURL = URL(fileURLWithPath: expandedHome, isDirectory: true)
            for item in scanCommandsDirectory(homeURL.appendingPathComponent(".claude/commands"), source: .global) {
                register(item)
            }
            for item in scanCommandsDirectory(homeURL.appendingPathComponent(".grok/commands"), source: .global) {
                register(item)
            }
            for rel in [".claude/skills", ".agents/skills", ".codex/skills"] {
                for item in scanSkillsDirectory(homeURL.appendingPathComponent(rel), source: .global) {
                    register(item)
                }
            }
        }

        // 3. Live session-reported slash commands from the running CLI agent
        for raw in sessionCommands {
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !cleaned.isEmpty else { continue }
            register(AISlashCommandItem(
                name: cleaned,
                description: "Agent command",
                source: .session
            ))
        }

        // 4. Built-in commands
        for builtIn in builtInCommands {
            register(builtIn)
        }

        return orderedNames.compactMap { byName[$0] }
    }

    /// Indexes relative workspace files for `@file` autocomplete strictly off `@MainActor` (capped at `maxIndexedFiles`).
    public static func discoverWorkspaceFiles(workingDirectory: String) async -> [String] {
        await Task.detached(priority: .utility) {
            let expanded = (workingDirectory as NSString).expandingTildeInPath
            guard !expanded.isEmpty, FileManager.default.fileExists(atPath: expanded) else { return [] }
            let home = NSHomeDirectory()
            // Avoid recursively walking the entire home directory if workingDirectory is `~`!
            if expanded == home || expanded == "/" {
                let entries = (try? FileManager.default.contentsOfDirectory(atPath: expanded)) ?? []
                return entries
                    .filter { !$0.hasPrefix(".") }
                    .sorted()
                    .prefix(120)
                    .map { $0 }
            }

            #if DIRECT_DISTRIBUTION
            if let gitFiles = runGitListFiles(in: expanded), !gitFiles.isEmpty {
                return Array(gitFiles.prefix(maxIndexedFiles))
            }
            #endif

            return walkDirectoryBounded(rootPath: expanded, limit: min(maxIndexedFiles, 1_500))
        }.value
    }

    /// Fast case-insensitive fuzzy filter for `@file` paths (filename match prioritized over subpath match).
    public static func filterFiles(_ files: [String], query: String, limit: Int = 18) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(files.prefix(limit)) }

        var prefixFilename: [String] = []
        var containsFilename: [String] = []
        var containsPath: [String] = []

        for path in files {
            let lower = path.lowercased()
            let lastComp = (lower as NSString).lastPathComponent
            if lastComp.hasPrefix(q) {
                prefixFilename.append(path)
            } else if lastComp.contains(q) {
                containsFilename.append(path)
            } else if lower.contains(q) {
                containsPath.append(path)
            }
            if prefixFilename.count >= limit { break }
        }
        return Array((prefixFilename + containsFilename + containsPath).prefix(limit))
    }

    /// Fast case-insensitive filter for `/` slash commands.
    public static func filterCommands(_ commands: [AISlashCommandItem], query: String, limit: Int = 14) -> [AISlashCommandItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()
        guard !q.isEmpty else { return Array(commands.prefix(limit)) }

        let prefixMatches = commands.filter { $0.name.lowercased().hasPrefix(q) }
        let containsMatches = commands.filter {
            !$0.name.lowercased().hasPrefix(q)
                && ($0.name.lowercased().contains(q) || $0.description.lowercased().contains(q))
        }
        return Array((prefixMatches + containsMatches).prefix(limit))
    }

    // MARK: - Private Scanners

    private static func scanCommandsDirectory(_ dirURL: URL, source: AISlashCommandSource) -> [AISlashCommandItem] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var items: [AISlashCommandItem] = []
        for url in entries where url.pathExtension.lowercased() == "md" {
            let name = url.deletingPathExtension().lastPathComponent
            guard !name.isEmpty else { continue }
            let content = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            let (desc, body) = parseFrontmatterAndSummary(from: content, fallback: "\(source.rawValue) command")
            items.append(AISlashCommandItem(name: name, description: desc, source: source, promptBody: body))
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func scanSkillsDirectory(_ dirURL: URL, source: AISlashCommandSource) -> [AISlashCommandItem] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var items: [AISlashCommandItem] = []
        for subURL in entries {
            let skillFile = subURL.appendingPathComponent("SKILL.md")
            guard FileManager.default.fileExists(atPath: skillFile.path) else { continue }
            let content = (try? String(contentsOf: skillFile, encoding: .utf8)) ?? ""
            let (fmName, desc, body) = parseSkillFrontmatter(from: content, folderName: subURL.lastPathComponent, source: source)
            items.append(AISlashCommandItem(name: fmName, description: desc, source: source, promptBody: body))
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func parseFrontmatterAndSummary(from raw: String, fallback: String) -> (String, String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (fallback, nil) }
        var body = trimmed
        var desc: String?

        if trimmed.hasPrefix("---") {
            let lines = trimmed.components(separatedBy: .newlines)
            if let endIdx = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                for line in lines[1..<endIdx] {
                    let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
                    if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "description" {
                        desc = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    }
                }
                body = lines[(endIdx + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if desc == nil || desc?.isEmpty == true {
            let firstMeaningful = body
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#-* ")) }
                .first { !$0.isEmpty }
            desc = firstMeaningful.map { String($0.prefix(96)) } ?? fallback
        }
        return (desc ?? fallback, body.isEmpty ? nil : String(body.prefix(16_000)))
    }

    private static func parseSkillFrontmatter(from raw: String, folderName: String, source: AISlashCommandSource) -> (String, String, String?) {
        var name = folderName
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("---") {
            let lines = trimmed.components(separatedBy: .newlines)
            if let endIdx = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                for line in lines[1..<endIdx] {
                    let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
                    if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "name" {
                        let parsed = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                        if !parsed.isEmpty { name = parsed }
                    }
                }
            }
        }
        let (desc, body) = parseFrontmatterAndSummary(from: raw, fallback: "\(source.rawValue) skill")
        return (name, desc, body)
    }

    #if DIRECT_DISTRIBUTION
    private static func runGitListFiles(in directory: String) -> [String]? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = ["-C", directory, "ls-files", "--cached", "--others", "--exclude-standard"]
        proc.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        let sem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in sem.signal() }
        do {
            try proc.run()
            final class Box: @unchecked Sendable {
                let lock = NSLock()
                var data = Data()
            }
            let box = Box()
            let readGroup = DispatchGroup()
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                let read = pipe.fileHandleForReading.readDataToEndOfFile()
                box.lock.lock()
                box.data = read
                box.lock.unlock()
                readGroup.leave()
            }
            if sem.wait(timeout: .now() + 2.0) == .timedOut {
                proc.terminate()
                return nil
            }
            _ = readGroup.wait(timeout: .now() + 0.5)
            box.lock.lock()
            let data = box.data
            box.lock.unlock()
            guard proc.terminationStatus == 0, let out = String(data: data, encoding: .utf8) else { return nil }
            return out.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }
        } catch {
            return nil
        }
    }
    #endif

    private static func walkDirectoryBounded(rootPath: String, limit: Int) -> [String] {
        let skipDirs: Set<String> = [
            ".git", "node_modules", ".build", "DerivedData", "dist", "build", ".next",
            "__pycache__", ".venv", "venv", "target", "Pods", ".swiftpm"
        ]
        let rootURL = URL(fileURLWithPath: rootPath, isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var results: [String] = []
        results.reserveCapacity(min(limit, 512))
        let prefixLen = rootURL.path.hasSuffix("/") ? rootURL.path.count : rootURL.path.count + 1

        while let item = enumerator.nextObject() as? URL {
            let name = item.lastPathComponent
            if skipDirs.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { continue }
            let full = item.path
            if full.count > prefixLen {
                results.append(String(full.dropFirst(prefixLen)))
                if results.count >= limit { break }
            }
        }
        return results
    }
}
