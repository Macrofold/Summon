import Foundation
#if DIRECT_DISTRIBUTION
import Darwin
#endif

// MARK: - Lightweight On-Demand Git Diff Review Models (Off-Main-Actor)

public struct AIGitChangedFile: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    /// Short Git porcelain status (`M`, `A`, `D`, `R`, `?`).
    public let statusCode: String
    public let additions: Int
    public let deletions: Int
    public let isUntracked: Bool

    public var fileName: String {
        (path as NSString).lastPathComponent
    }

    public init(
        path: String,
        statusCode: String,
        additions: Int = 0,
        deletions: Int = 0,
        isUntracked: Bool = false
    ) {
        self.path = path
        self.statusCode = statusCode
        self.additions = additions
        self.deletions = deletions
        self.isUntracked = isUntracked
    }
}

public struct AIGitDiffSnapshot: Equatable, Sendable {
    public let directory: String
    public let branchName: String?
    public let files: [AIGitChangedFile]
    /// Per-file unified diff keyed by relative path (bounded to keep UI instant).
    public let diffByPath: [String: String]
    public let rawDiff: String
    public let isTruncated: Bool

    public var totalAdditions: Int {
        files.reduce(0) { $0 + $1.additions }
    }

    public var totalDeletions: Int {
        files.reduce(0) { $0 + $1.deletions }
    }

    public var hasChanges: Bool { !files.isEmpty }

    public init(
        directory: String,
        branchName: String? = nil,
        files: [AIGitChangedFile] = [],
        diffByPath: [String: String] = [:],
        rawDiff: String = "",
        isTruncated: Bool = false
    ) {
        self.directory = directory
        self.branchName = branchName
        self.files = files
        self.diffByPath = diffByPath
        self.rawDiff = rawDiff
        self.isTruncated = isTruncated
    }
}

public struct AIGitAnnotatedDiffLine: Identifiable, Equatable, Sendable {
    public let id: Int
    public let text: String
    public let oldLineNumber: Int?
    public let newLineNumber: Int?
    public let isAddition: Bool
    public let isDeletion: Bool
    public let isHunkHeader: Bool
    public let isMetaHeader: Bool

    public var targetLineNumber: Int? {
        newLineNumber ?? oldLineNumber
    }
}

/// Pure, unit-testable Git status & unified diff parsers + Canvas-native AI output transformers.
public enum AIGitDiffParser {
    private static let hunkHeaderRegex = try! NSRegularExpression(pattern: #"^@@\s+-(\d+)(?:,\d+)?\s+\+(\d+)(?:,\d+)?\s+@@"#)

    /// Annotates unified diff lines with old/new file line numbers parsed from `@@ -a,b +c,d @@` hunks.
    public static func annotateDiffLines(_ diffText: String, maxLines: Int = 600) -> [AIGitAnnotatedDiffLine] {
        var out: [AIGitAnnotatedDiffLine] = []
        var oldLine: Int?
        var newLine: Int?

        let rawLines = diffText.components(separatedBy: .newlines).prefix(maxLines)
        out.reserveCapacity(rawLines.count)

        for (idx, line) in rawLines.enumerated() {
            let isMeta = line.hasPrefix("diff --git") || line.hasPrefix("index ")
                || line.hasPrefix("---") || line.hasPrefix("+++")
            let isHunk = line.hasPrefix("@@")
            if isHunk {
                let ns = line as NSString
                if let match = hunkHeaderRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                   match.numberOfRanges >= 3 {
                    oldLine = Int(ns.substring(with: match.range(at: 1)))
                    newLine = Int(ns.substring(with: match.range(at: 2)))
                }
                out.append(AIGitAnnotatedDiffLine(
                    id: idx, text: line, oldLineNumber: nil, newLineNumber: nil,
                    isAddition: false, isDeletion: false, isHunkHeader: true, isMetaHeader: false
                ))
                continue
            }

            if isMeta {
                oldLine = nil
                newLine = nil
                out.append(AIGitAnnotatedDiffLine(
                    id: idx, text: line, oldLineNumber: nil, newLineNumber: nil,
                    isAddition: false, isDeletion: false, isHunkHeader: false, isMetaHeader: true
                ))
                continue
            }

            let isAdd = line.hasPrefix("+")
            let isDel = line.hasPrefix("-")
            if isAdd {
                let n = newLine
                if let cur = newLine { newLine = cur + 1 }
                out.append(AIGitAnnotatedDiffLine(
                    id: idx, text: line, oldLineNumber: nil, newLineNumber: n,
                    isAddition: true, isDeletion: false, isHunkHeader: false, isMetaHeader: false
                ))
            } else if isDel {
                let o = oldLine
                if let cur = oldLine { oldLine = cur + 1 }
                out.append(AIGitAnnotatedDiffLine(
                    id: idx, text: line, oldLineNumber: o, newLineNumber: nil,
                    isAddition: false, isDeletion: true, isHunkHeader: false, isMetaHeader: false
                ))
            } else {
                let o = oldLine
                let n = newLine
                if let cur = oldLine { oldLine = cur + 1 }
                if let cur = newLine { newLine = cur + 1 }
                out.append(AIGitAnnotatedDiffLine(
                    id: idx, text: line, oldLineNumber: o, newLineNumber: n,
                    isAddition: false, isDeletion: false, isHunkHeader: false, isMetaHeader: false
                ))
            }
        }
        return out
    }

    /// Parses `git status --porcelain=v1` output into `(path, statusCode, isUntracked)` tuples.
    public static func parsePorcelainStatus(_ raw: String) -> [(path: String, statusCode: String, isUntracked: Bool)] {
        var results: [(String, String, Bool)] = []
        for line in raw.components(separatedBy: .newlines) {
            guard line.count >= 4 else { continue }
            let idx2 = line.index(line.startIndex, offsetBy: 2)
            let codeRaw = String(line[..<idx2])
            let pathStart = line.index(line.startIndex, offsetBy: 3)
            var pathPart = String(line[pathStart...]).trimmingCharacters(in: .whitespaces)
            // Handle renamed entries: `old -> new`
            if let arrowRange = pathPart.range(of: " -> ") {
                pathPart = String(pathPart[arrowRange.upperBound...])
            }
            // Strip surrounding quotes git emits for paths with spaces
            if pathPart.hasPrefix("\""), pathPart.hasSuffix("\""), pathPart.count >= 2 {
                pathPart = String(pathPart.dropFirst().dropLast())
            }
            guard !pathPart.isEmpty else { continue }

            let isUntracked = codeRaw == "??"
            let code: String = {
                if isUntracked { return "?" }
                let trimmed = codeRaw.trimmingCharacters(in: .whitespaces)
                return trimmed.isEmpty ? "M" : String(trimmed.prefix(1))
            }()
            results.append((pathPart, code, isUntracked))
        }
        return results
    }

    /// Parses `git diff --numstat` output into `[relativePath: (additions, deletions)]`.
    public static func parseNumstat(_ raw: String) -> [String: (additions: Int, deletions: Int)] {
        var stats: [String: (Int, Int)] = [:]
        for line in raw.components(separatedBy: .newlines) {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            let adds = Int(parts[0]) ?? 0
            let dels = Int(parts[1]) ?? 0
            var path = String(parts[2]).trimmingCharacters(in: .whitespaces)
            if let arrow = path.range(of: " => ") {
                // Handle brace-style rename `dir/{a => b}` conservatively
                let after = String(path[arrow.upperBound...]).replacingOccurrences(of: "}", with: "")
                if let braceStart = path.firstIndex(of: "{") {
                    path = String(path[..<braceStart]) + after
                } else {
                    path = after
                }
            }
            guard !path.isEmpty else { continue }
            let prev = stats[path] ?? (0, 0)
            stats[path] = (prev.0 + adds, prev.1 + dels)
        }
        return stats
    }

    /// Splits a multi-file `git diff` string into a `[relativePath: fileUnifiedDiff]` lookup table.
    public static func splitUnifiedDiffByFile(_ rawDiff: String) -> [String: String] {
        var result: [String: String] = [:]
        var currentPath: String?
        var currentLines: [String] = []

        func flush() {
            if let path = currentPath, !currentLines.isEmpty {
                result[path] = currentLines.joined(separator: "\n")
            }
            currentLines.removeAll(keepingCapacity: true)
        }

        for line in rawDiff.components(separatedBy: .newlines) {
            if line.hasPrefix("diff --git ") {
                flush()
                // Format: `diff --git a/path/to/file b/path/to/file`
                if let bRange = line.range(of: " b/", options: .backwards) {
                    currentPath = String(line[bRange.upperBound...])
                } else {
                    currentPath = nil
                }
                currentLines.append(line)
            } else if currentPath != nil {
                currentLines.append(line)
            }
        }
        flush()
        return result
    }
}

/// Off-main-actor Git Diff inspection service for floating AI chats & worktrees (`#if DIRECT_DISTRIBUTION`).
/// Keeps all Git subprocesses strictly off `@MainActor` with a 6 s timeout and 250 KB diff cap so the
/// floating overlay never hitches even on large repositories.
public enum AIGitDiffReviewService {
    public static let maxDiffBytes = 250_000

    public static func inspectChanges(in directory: String) async -> AIGitDiffSnapshot? {
        #if DIRECT_DISTRIBUTION
        let expanded = directory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSHomeDirectory()
            : (directory as NSString).expandingTildeInPath

        return await Task.detached(priority: .utility) {
            guard FileManager.default.fileExists(atPath: expanded) else { return nil }
            guard let topLevel = runGit(["rev-parse", "--show-toplevel"], in: expanded, timeout: 3.0)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !topLevel.isEmpty else {
                return nil
            }

            let branch = runGit(["rev-parse", "--abbrev-ref", "HEAD"], in: topLevel, timeout: 2.0)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let porcelain = runGit(["status", "--porcelain=v1", "-uall"], in: topLevel, timeout: 4.0) ?? ""
            let parsedStatus = AIGitDiffParser.parsePorcelainStatus(porcelain)
            guard !parsedStatus.isEmpty else {
                return AIGitDiffSnapshot(directory: topLevel, branchName: branch, files: [])
            }

            // Combine staged + unstaged numstat against HEAD (fallback to plain `git diff --numstat` on unborn HEAD)
            let numstatRaw = runGit(["diff", "--numstat", "HEAD"], in: topLevel, timeout: 4.0)
                ?? runGit(["diff", "--numstat"], in: topLevel, timeout: 4.0)
                ?? ""
            let statsByPath = AIGitDiffParser.parseNumstat(numstatRaw)

            let fullDiffRaw = runGit(["diff", "HEAD"], in: topLevel, timeout: 6.0)
                ?? runGit(["diff"], in: topLevel, timeout: 6.0)
                ?? ""
            let isTruncated = fullDiffRaw.utf8.count > maxDiffBytes
            let boundedDiff = isTruncated
                ? String(fullDiffRaw.prefix(maxDiffBytes)) + "\n… (diff truncated at 250 KB for fast floating review)"
                : fullDiffRaw

            var diffByPath = AIGitDiffParser.splitUnifiedDiffByFile(boundedDiff)
            var files: [AIGitChangedFile] = []

            for entry in parsedStatus.prefix(200) {
                let stat = statsByPath[entry.path]
                var additions = stat?.additions ?? 0
                let deletions = stat?.deletions ?? 0

                // For untracked text files, synthesize a clean preview diff so reviewers can read new files too!
                if entry.isUntracked && diffByPath[entry.path] == nil {
                    let fileURL = URL(fileURLWithPath: topLevel).appendingPathComponent(entry.path)
                    if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
                       let byteSize = attrs[.size] as? Int,
                       byteSize <= 48_000,
                       let content = try? String(contentsOf: fileURL, encoding: .utf8) {
                        let lines = content.components(separatedBy: .newlines)
                        additions = lines.count
                        let preview = (["--- /dev/null", "+++ b/\(entry.path)", "@@ -0,0 +1,\(lines.count) @@"]
                            + lines.prefix(300).map { "+\($0)" })
                            .joined(separator: "\n")
                        diffByPath[entry.path] = preview
                    }
                }

                files.append(
                    AIGitChangedFile(
                        path: entry.path,
                        statusCode: entry.statusCode,
                        additions: additions,
                        deletions: deletions,
                        isUntracked: entry.isUntracked
                    )
                )
            }

            return AIGitDiffSnapshot(
                directory: topLevel,
                branchName: branch,
                files: files,
                diffByPath: diffByPath,
                rawDiff: boundedDiff,
                isTruncated: isTruncated
            )
        }.value
        #else
        return nil
        #endif
    }

    /// Safely reverts unstaged/staged changes for one file inside `repoRoot` (or removes an untracked file).
    /// Canonicalizes paths off `@MainActor` to reject any traversal outside `repoRoot` and fails closed if git fails.
    public static func discardFileChanges(relativePath: String, isUntracked: Bool, in repoRoot: String) async -> Bool {
        #if DIRECT_DISTRIBUTION
        let cleaned = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !cleaned.hasPrefix("/"), !cleaned.contains("..") else { return false }

        return await Task.detached(priority: .utility) {
            let rootURL = URL(fileURLWithPath: repoRoot, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
            let targetURL = rootURL.appendingPathComponent(cleaned).standardizedFileURL.resolvingSymlinksInPath()
            guard targetURL.path.hasPrefix(rootURL.path + "/") else { return false }

            if isUntracked {
                do {
                    if FileManager.default.fileExists(atPath: targetURL.path) {
                        try FileManager.default.removeItem(at: targetURL)
                    }
                    return true
                } catch {
                    return false
                }
            }

            // Check HEAD before modifying working tree: fail closed on git timeout / spawn error so a tracked file is NEVER unlinked!
            guard let catResult = runGitWithStatus(["cat-file", "-e", "HEAD:\(cleaned)"], in: rootURL.path, timeout: 2.0) else {
                return false
            }
            if catResult.status == 0 {
                _ = runGit(["reset", "HEAD", "--", cleaned], in: rootURL.path, timeout: 4.0)
                return runGit(["checkout", "--", cleaned], in: rootURL.path, timeout: 4.0) != nil
            }
            // Only unstage + remove newly staged files when git explicitly confirmed object absence (exit 128) and git itself is healthy.
            guard catResult.status == 128,
                  runGitWithStatus(["rev-parse", "--verify", "HEAD"], in: rootURL.path, timeout: 2.0) != nil else {
                return false
            }
            _ = runGit(["reset", "HEAD", "--", cleaned], in: rootURL.path, timeout: 4.0)
            do {
                if FileManager.default.fileExists(atPath: targetURL.path) {
                    try FileManager.default.removeItem(at: targetURL)
                }
                return true
            } catch {
                return false
            }
        }.value
        #else
        return false
        #endif
    }

    #if DIRECT_DISTRIBUTION
    private static func runGitWithStatus(
        _ args: [String],
        in directory: String,
        timeout: TimeInterval
    ) -> (status: Int32, stdout: String)? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = args
        proc.currentDirectoryURL = URL(fileURLWithPath: directory)
        proc.standardInput = FileHandle.nullDevice
        let stdout = Pipe()
        proc.standardOutput = stdout
        proc.standardError = FileHandle.nullDevice

        let sem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in sem.signal() }
        do {
            try proc.run()
        } catch {
            return nil
        }

        let box = DiffPipeBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            box.set(stdout.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            proc.terminate()
            _ = sem.wait(timeout: .now() + 0.5)
            if proc.isRunning { kill(proc.processIdentifier, SIGKILL) }
            return nil
        }
        _ = group.wait(timeout: .now() + 1.0)
        let text = String(data: box.get(), encoding: .utf8) ?? ""
        return (proc.terminationStatus, text)
    }

    private static func runGit(_ args: [String], in directory: String, timeout: TimeInterval) -> String? {
        guard let result = runGitWithStatus(args, in: directory, timeout: timeout),
              result.status == 0 else {
            return nil
        }
        return result.stdout
    }

    private final class DiffPipeBox: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func set(_ next: Data) { lock.lock(); data = next; lock.unlock() }
        func get() -> Data { lock.lock(); defer { lock.unlock() }; return data }
    }
    #endif
}

// MARK: - Canvas-Native AI Output Actions & Multi-Role Starter Prompts

public struct AIRoleStarterPrompt: Identifiable, Equatable, Sendable {
    public var id: String { title }
    public let title: String
    public let iconName: String
    public let prompt: String

    public init(title: String, iconName: String, prompt: String) {
        self.title = title
        self.iconName = iconName
        self.prompt = prompt
    }
}

/// Pure helpers converting floating AI answers into live Summon canvas cards (`Scratchpad`, `Checklist`)
/// and curating high-signal on-demand starter prompts across Builders and every Summon role.
public enum AIOutputCanvasActions {
    /// Extracts clean checklist item strings from Markdown bullets, task lists, or numbered lists.
    /// Falls back to concise non-empty lines if the response has no explicit list markers.
    public static func extractChecklistItems(from markdown: String, limit: Int = ChecklistPayload.maxItems) -> [String] {
        let lines = markdown.components(separatedBy: .newlines)
        var listItems: [String] = []
        var inCodeFence = false

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence || trimmed.isEmpty { continue }

            if let extracted = stripListPrefix(trimmed), !extracted.isEmpty {
                listItems.append(cleanInlineMarkdown(extracted))
            }
        }

        if !listItems.isEmpty {
            return Array(listItems.prefix(limit))
        }

        // Fallback: split short non-heading lines if user asked for steps without bullet syntax
        let fallback = lines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("```") && !$0.hasPrefix("---") }
            .map { cleanInlineMarkdown($0) }
            .filter { !$0.isEmpty }
        return Array(fallback.prefix(min(limit, 20)))
    }

    /// Derives a concise, readable card title from the first heading or sentence of a Markdown response.
    public static func suggestedCardTitle(from markdown: String, fallback: String) -> String {
        for rawLine in markdown.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("```") { continue }
            while line.hasPrefix("#") { line.removeFirst() }
            line = cleanInlineMarkdown(line.trimmingCharacters(in: .whitespacesAndNewlines))
            if !line.isEmpty {
                return line.count > 48 ? String(line.prefix(47)) + "…" : line
            }
        }
        return fallback
    }

    /// Returns context-aware starter prompts tailored for Builders in Git repos AND every other Summon role
    /// (Life, Marketer, Designer, Seller, Writer, Leader, Gamer).
    public static func starterPrompts(profileName: String, isGitRepo: Bool) -> [AIRoleStarterPrompt] {
        let lower = profileName.lowercased()

        if lower.contains("writer") || lower.contains("editorial") || lower.contains("blog") {
            return [
                AIRoleStarterPrompt(title: "Tighten clipboard draft", iconName: "wand.and.stars", prompt: "Tighten the draft from my clipboard for clarity, rhythm, and punch without losing my voice."),
                AIRoleStarterPrompt(title: "Outline & angles", iconName: "list.bullet.indent", prompt: "Give me 3 sharp angles and a tight outline for this topic: "),
                AIRoleStarterPrompt(title: "Headline variants", iconName: "textformat", prompt: "Write 8 crisp, non-clickbait headline options for this piece: ")
            ]
        }
        if lower.contains("design") || lower.contains("studio") || lower.contains("taste") {
            return [
                AIRoleStarterPrompt(title: "Critique hierarchy", iconName: "eye", prompt: "Critique this layout or screenshot for visual hierarchy, spacing rhythm, typography, and WCAG contrast."),
                AIRoleStarterPrompt(title: "Microcopy polish", iconName: "text.bubble", prompt: "Rewrite these UI labels, empty states, and button copy so they feel effortless and unambiguous:"),
                AIRoleStarterPrompt(title: "Edge-case audit", iconName: "checklist", prompt: "List the visual & interaction edge cases (long text, dark mode, keyboard, empty/error states) for:")
            ]
        }
        if lower.contains("market") || lower.contains("brand") || lower.contains("launch") {
            return [
                AIRoleStarterPrompt(title: "Repurpose into channels", iconName: "megaphone", prompt: "Turn this announcement into a crisp changelog note, X/LinkedIn thread, and 3-sentence email."),
                AIRoleStarterPrompt(title: "Sharpen positioning", iconName: "target", prompt: "Sharpen this value proposition so a skeptical reader immediately sees why it matters:"),
                AIRoleStarterPrompt(title: "Launch checklist", iconName: "checklist", prompt: "Build a concise, sequenced launch-day checklist for:")
            ]
        }
        if lower.contains("sell") || lower.contains("sales") || lower.contains("deal") {
            return [
                AIRoleStarterPrompt(title: "Handle objection", iconName: "shield.lefthalf.filled", prompt: "Draft a calm, honest, high-trust response to this buyer objection:"),
                AIRoleStarterPrompt(title: "Follow-up recap", iconName: "envelope", prompt: "Turn my rough call notes into a crisp 5-line follow-up email with clear next steps:"),
                AIRoleStarterPrompt(title: "Prep discovery Qs", iconName: "questionmark.bubble", prompt: "Give me 5 sharp discovery questions to uncover urgency and blockers for:")
            ]
        }
        if lower.contains("lead") || lower.contains("exec") || lower.contains("decision") || lower.contains("compass") {
            return [
                AIRoleStarterPrompt(title: "Frame decision memo", iconName: "scale.3d", prompt: "Help me structure a 1-page decision memo (context, options, tradeoffs, recommendation) for:"),
                AIRoleStarterPrompt(title: "Extract action items", iconName: "checklist", prompt: "Extract owners, decisions, open risks, and next actions from these meeting notes:"),
                AIRoleStarterPrompt(title: "Stress-test plan", iconName: "exclamationmark.triangle", prompt: "Red-team this plan: what are the top 3 assumptions most likely to fail?")
            ]
        }
        if lower.contains("game") || lower.contains("tabletop") || lower.contains("gm") || lower.contains("quest") {
            return [
                AIRoleStarterPrompt(title: "Improvise NPC", iconName: "person.fill.questionmark", prompt: "Generate a memorable NPC on the spot (appearance, vocal quirk, secret motive, 1-line hook) for:"),
                AIRoleStarterPrompt(title: "Encounter twist", iconName: "flame", prompt: "Give me 3 tactical or narrative twists to escalate this scene without stalling momentum:"),
                AIRoleStarterPrompt(title: "Recap session log", iconName: "book.pages", prompt: "Turn these raw session notes into a crisp 'Previously on…' recap and open quest threads:")
            ]
        }
        if lower.contains("life") || lower.contains("home") || lower.contains("personal") {
            return [
                AIRoleStarterPrompt(title: "Plan my day", iconName: "sun.max", prompt: "Turn my rough brain-dump into a calm, realistic top-3 priority checklist for today:"),
                AIRoleStarterPrompt(title: "Draft quick reply", iconName: "paperplane", prompt: "Draft a warm, concise reply to this message:"),
                AIRoleStarterPrompt(title: "Break down a task", iconName: "checklist", prompt: "Break this intimidating task into tiny 10-minute next steps:")
            ]
        }

        if isGitRepo || lower.contains("code") || lower.contains("dev") || lower.contains("build") || lower.contains("cockpit") {
            return [
                AIRoleStarterPrompt(title: "Review my diff", iconName: "doc.text.magnifyingglass", prompt: "Review the current git diff for bugs, edge cases, concurrency issues, and missing tests."),
                AIRoleStarterPrompt(title: "Plan before editing", iconName: "map", prompt: "Inspect the relevant files and propose a concise step-by-step plan before making edits for:"),
                AIRoleStarterPrompt(title: "Explain this repo", iconName: "folder.badge.questionmark", prompt: "Briefly map the architecture, entry points, and conventions of this workspace."),
                AIRoleStarterPrompt(title: "Write tests", iconName: "checkmark.seal", prompt: "Write focused unit/regression tests covering the trickiest edge cases for:")
            ]
        }

        return [
            AIRoleStarterPrompt(title: "Summarize & extract actions", iconName: "checklist", prompt: "Summarize the key points and extract a clear action checklist from:"),
            AIRoleStarterPrompt(title: "Draft or rewrite", iconName: "pencil.and.outline", prompt: "Help me write or sharpen this clearly and concisely:"),
            AIRoleStarterPrompt(title: "Plan a task", iconName: "map", prompt: "Help me break this down into a clear, practical step-by-step plan:")
        ]
    }

    private static func stripListPrefix(_ line: String) -> String? {
        // Task list: `- [ ] foo`, `* [x] foo`
        if line.count >= 6 {
            let prefix6 = String(line.prefix(6)).lowercased()
            if prefix6 == "- [ ] " || prefix6 == "- [x] " || prefix6 == "* [ ] " || prefix6 == "* [x] " {
                return String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            }
        }
        // Unordered bullet: `- foo`, `* foo`, `• foo`
        for bullet in ["- ", "* ", "• "] {
            if line.hasPrefix(bullet) {
                return String(line.dropFirst(bullet.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        // Numbered list: `1. foo`, `12) foo`
        var idx = line.startIndex
        while idx < line.endIndex && line[idx].isNumber {
            idx = line.index(after: idx)
        }
        if idx > line.startIndex, idx < line.endIndex, (line[idx] == "." || line[idx] == ")") {
            let afterDelim = line.index(after: idx)
            if afterDelim < line.endIndex && line[afterDelim] == " " {
                return String(line[line.index(after: afterDelim)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func cleanInlineMarkdown(_ text: String) -> String {
        var s = text
        s = s.replacingOccurrences(of: "**", with: "")
        s = s.replacingOccurrences(of: "__", with: "")
        s = s.replacingOccurrences(of: "`", with: "")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
