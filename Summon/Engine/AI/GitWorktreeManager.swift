import Foundation

// MARK: - Managed Git Worktree Models (`EXP07`, `OQ-AI-04`)

public struct ManagedWorktreeInfo: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { worktreePath }
    public let repoRoot: String
    public let worktreePath: String
    public let branchName: String
    public let baseBranch: String
    public let baseCommitSHA: String?
    public let copiedEnvFiles: [String]
    public let createdAt: Date

    public init(
        repoRoot: String,
        worktreePath: String,
        branchName: String,
        baseBranch: String,
        baseCommitSHA: String? = nil,
        copiedEnvFiles: [String] = [],
        createdAt: Date = Date()
    ) {
        self.repoRoot = repoRoot
        self.worktreePath = worktreePath
        self.branchName = branchName
        self.baseBranch = baseBranch
        self.baseCommitSHA = baseCommitSHA
        self.copiedEnvFiles = copiedEnvFiles
        self.createdAt = createdAt
    }
}

public struct WorktreeDirtyStatus: Equatable, Sendable {
    public let dirtyFiles: [String]
    public let unmergedCommits: [String]

    public var isClean: Bool {
        dirtyFiles.isEmpty && unmergedCommits.isEmpty
    }

    public init(dirtyFiles: [String] = [], unmergedCommits: [String] = []) {
        self.dirtyFiles = dirtyFiles
        self.unmergedCommits = unmergedCommits
    }
}

public enum GitWorktreeError: LocalizedError, Sendable {
    case directEditionRequired
    case notAGitRepository(String)
    case gitCommandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .directEditionRequired:
            return "Isolated Git worktrees require Summon Direct."
        case .notAGitRepository(let dir):
            return "“\(dir)” is not inside a Git repository."
        case .gitCommandFailed(let details):
            return "Git worktree operation failed: \(details)"
        }
    }
}

/// Manages isolated per-task Git worktrees under Summon's local application-support `worktrees/` directory (`OQ-AI-04`).
/// All Git operations execute strictly off `@MainActor` so the floating overlay maintains 0 dropped frames (`EXP-AI-WORKTREE-PERF`).
public actor GitWorktreeManager {
    public let worktreesRootURL: URL

    public init(worktreesRootURL: URL? = nil) {
        if let worktreesRootURL {
            self.worktreesRootURL = worktreesRootURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.worktreesRootURL = appSupport
                .appendingPathComponent("SummonDirect", isDirectory: true)
                .appendingPathComponent("worktrees", isDirectory: true)
        }
    }

    public static func slugify(_ raw: String) -> String {
        let lower = raw.lowercased()
        let mapped = lower.map { ch -> Character in
            (ch.isASCII && (ch.isLetter || ch.isNumber)) ? ch : "-"
        }
        let collapsed = String(mapped)
            .split(separator: "-")
            .joined(separator: "-")
        let trimmed = String(collapsed.prefix(28))
        return trimmed.isEmpty ? "task" : trimmed
    }

    public static func matchesUntrackedEnvFilename(_ filename: String) -> Bool {
        guard filename.hasPrefix(".env") else { return false }
        if filename == ".env" { return true }
        guard filename.dropFirst(4).first == "." else { return false }
        let suffix = filename.dropFirst(5)
        guard !suffix.isEmpty else { return false }
        return suffix.allSatisfy { ch in
            ch.isASCII && (ch.isLetter || ch.isNumber || ch == "." || ch == "_" || ch == "-")
        }
    }

    public func createWorktree(
        projectDirectory: String,
        cardId: UUID,
        cardTitle: String,
        baseBranch: String = "main",
        branchPattern: String = "summon/{slug}-{ts}",
        copyUntrackedEnv: Bool = true,
        setupCommand: String = ""
    ) async throws -> ManagedWorktreeInfo {
        #if DIRECT_DISTRIBUTION
        let expandedDir = (projectDirectory as NSString).expandingTildeInPath
        let topLevel = try runGit(in: expandedDir, args: ["rev-parse", "--show-toplevel"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !topLevel.isEmpty else {
            throw GitWorktreeError.notAGitRepository(expandedDir)
        }

        let resolvedBase: String
        let trimmedBase = baseBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedBase.isEmpty || trimmedBase.lowercased() == "current" {
            resolvedBase = (try? runGit(in: topLevel, args: ["rev-parse", "--abbrev-ref", "HEAD"])
                .trimmingCharacters(in: .whitespacesAndNewlines)) ?? "HEAD"
        } else {
            guard !trimmedBase.hasPrefix("-") else {
                throw GitWorktreeError.gitCommandFailed("Invalid base branch name “\(trimmedBase)”.")
            }
            resolvedBase = trimmedBase
        }

        let baseSHA = try? runGit(in: topLevel, args: ["rev-parse", "--verify", "\(resolvedBase)^{commit}"])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let slug = Self.slugify(cardTitle)
        let ts = String(Int(Date().timeIntervalSince1970) % 100_000)
        var branchName = branchPattern
            .replacingOccurrences(of: "{slug}", with: slug)
            .replacingOccurrences(of: "{ts}", with: ts)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if branchName.isEmpty || branchName.hasPrefix("-") {
            branchName = "summon/\(slug)-\(ts)"
        }
        // Validate via git check-ref-format so malformed or option-like branch names are rejected safely.
        _ = try runGit(in: topLevel, args: ["check-ref-format", "--branch", branchName])

        let repoSlug = Self.slugify(URL(fileURLWithPath: topLevel).lastPathComponent)
        let cardShort = String(cardId.uuidString.prefix(8)).lowercased()
        let runShort = String(UUID().uuidString.prefix(6)).lowercased()
        let folderName = "\(repoSlug)-\(cardShort)-\(runShort)"

        try FileManager.default.createDirectory(at: worktreesRootURL, withIntermediateDirectories: true)
        let targetURL = worktreesRootURL.appendingPathComponent(folderName, isDirectory: true)

        _ = try runGit(in: topLevel, args: ["worktree", "add", "-b", branchName, "--", targetURL.path, resolvedBase])

        var copiedEnv: [String] = []
        if copyUntrackedEnv {
            copiedEnv = copyUntrackedEnvFiles(fromRepoRoot: topLevel, toWorktreePath: targetURL.path)
        }

        let trimmedSetup = setupCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSetup.isEmpty {
            do {
                try runShellSetup(command: trimmedSetup, workingDirectory: targetURL.path)
            } catch {
                // Roll back the newly created worktree and branch cleanly on setup failure.
                _ = try? runGit(in: topLevel, args: ["worktree", "remove", "--force", "--", targetURL.path])
                _ = try? runGit(in: topLevel, args: ["branch", "-D", "--", branchName])
                throw error
            }
        }

        return ManagedWorktreeInfo(
            repoRoot: topLevel,
            worktreePath: targetURL.path,
            branchName: branchName,
            baseBranch: resolvedBase,
            baseCommitSHA: (baseSHA?.isEmpty == false) ? baseSHA : nil,
            copiedEnvFiles: copiedEnv,
            createdAt: Date()
        )
        #else
        throw GitWorktreeError.directEditionRequired
        #endif
    }

    public func inspectStatus(of info: ManagedWorktreeInfo) async -> WorktreeDirtyStatus {
        #if DIRECT_DISTRIBUTION
        guard FileManager.default.fileExists(atPath: info.worktreePath) else {
            return WorktreeDirtyStatus()
        }
        let porcelain = (try? runGit(in: info.worktreePath, args: ["status", "--porcelain"])) ?? ""
        let dirty = porcelain
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // Anchor against the exact base commit SHA when available so detached-HEAD bases never compare `HEAD..HEAD`.
        let logBase = info.baseCommitSHA ?? info.baseBranch
        let logOut = (try? runGit(in: info.worktreePath, args: ["log", "\(logBase)..HEAD", "--oneline"])) ?? ""
        let unmerged = logOut
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        return WorktreeDirtyStatus(dirtyFiles: dirty, unmergedCommits: unmerged)
        #else
        return WorktreeDirtyStatus()
        #endif
    }

    public func removeWorktree(_ info: ManagedWorktreeInfo, force: Bool, keepBranch: Bool) async throws {
        #if DIRECT_DISTRIBUTION
        var removeArgs = ["worktree", "remove"]
        if force { removeArgs.append("--force") }
        removeArgs.append("--")
        removeArgs.append(info.worktreePath)
        _ = try runGit(in: info.repoRoot, args: removeArgs)

        if !keepBranch, !info.branchName.hasPrefix("-") {
            let deleteFlag = force ? "-D" : "-d"
            _ = try? runGit(in: info.repoRoot, args: ["branch", deleteFlag, "--", info.branchName])
        }
        #else
        throw GitWorktreeError.directEditionRequired
        #endif
    }

    public func listManagedWorktreeDirectories() -> [URL] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: worktreesRootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    // MARK: - Private Git & .env* Helpers (`#if DIRECT_DISTRIBUTION`)

    #if DIRECT_DISTRIBUTION
    private func copyUntrackedEnvFiles(fromRepoRoot repoRoot: String, toWorktreePath dstPath: String) -> [String] {
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: repoRoot) else {
            return []
        }
        var copied: [String] = []
        for name in items where Self.matchesUntrackedEnvFilename(name) {
            // Confirm file is NOT tracked by Git (`git ls-files --error-unmatch` fails for untracked/ignored files)
            if (try? runGit(in: repoRoot, args: ["ls-files", "--error-unmatch", name])) != nil {
                continue
            }
            let src = (repoRoot as NSString).appendingPathComponent(name)
            let dst = (dstPath as NSString).appendingPathComponent(name)
            let srcURL = URL(fileURLWithPath: src)
            // Strictly reject symlinks (preventing `.env.local -> ~/.ssh/id_rsa` secret exfiltration) and directories.
            if let values = try? srcURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
               values.isSymbolicLink == true || values.isRegularFile != true {
                continue
            }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: src, isDirectory: &isDir), !isDir.boolValue else { continue }
            do {
                if FileManager.default.fileExists(atPath: dst) {
                    try FileManager.default.removeItem(atPath: dst)
                }
                try FileManager.default.copyItem(atPath: src, toPath: dst)
                // Enforce owner-only 0600 permissions so secrets never become world-readable
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst)
                copied.append(name)
            } catch {
                continue
            }
        }
        return copied.sorted()
    }

    private func runGit(in directory: String, args: [String]) throws -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = ["-C", directory] + args
        let stdout = Pipe()
        let stderr = Pipe()
        proc.standardOutput = stdout
        proc.standardError = stderr
        try proc.run()

        // Drain stdout and stderr concurrently BEFORE `waitUntilExit()` to avoid >64 KB pipe buffer deadlocks.
        let group = DispatchGroup()
        let outBox = PipeDataBox()
        let errBox = PipeDataBox()
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outBox.set(stdout.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errBox.set(stderr.fileHandleForReading.readDataToEndOfFile())
            group.leave()
        }
        proc.waitUntilExit()
        group.wait()

        let outStr = String(data: outBox.get(), encoding: .utf8) ?? ""
        let errStr = String(data: errBox.get(), encoding: .utf8) ?? ""
        guard proc.terminationStatus == 0 else {
            throw GitWorktreeError.gitCommandFailed(errStr.isEmpty ? outStr : errStr)
        }
        return outStr
    }

    private func runShellSetup(command: String, workingDirectory: String) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-lc", command]
        proc.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
        let stderr = Pipe()
        proc.standardError = stderr
        proc.standardOutput = FileHandle.nullDevice
        try proc.run()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            let errStr = String(data: errData, encoding: .utf8) ?? ""
            throw GitWorktreeError.gitCommandFailed("Setup command failed: \(errStr)")
        }
    }
    #endif
}

#if DIRECT_DISTRIBUTION
private final class PipeDataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func set(_ newData: Data) {
        lock.lock()
        data = newData
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
#endif
