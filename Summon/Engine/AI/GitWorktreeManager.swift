import Foundation
#if DIRECT_DISTRIBUTION
import Darwin
#endif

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
        setupCommand: String = "",
        pathEntries: [String] = []
    ) async throws -> ManagedWorktreeInfo {
        #if DIRECT_DISTRIBUTION
        let expandedDir = (projectDirectory as NSString).expandingTildeInPath
        let topLevel = try await runGit(in: expandedDir, args: ["rev-parse", "--show-toplevel"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !topLevel.isEmpty else {
            throw GitWorktreeError.notAGitRepository(expandedDir)
        }

        let resolvedBase: String
        let trimmedBase = baseBranch.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedBase.isEmpty || trimmedBase.lowercased() == "current" {
            resolvedBase = (try? await runGit(in: topLevel, args: ["rev-parse", "--abbrev-ref", "HEAD"])
                .trimmingCharacters(in: .whitespacesAndNewlines)) ?? "HEAD"
        } else {
            guard !trimmedBase.hasPrefix("-") else {
                throw GitWorktreeError.gitCommandFailed("Invalid base branch name “\(trimmedBase)”.")
            }
            resolvedBase = trimmedBase
        }

        let baseSHA = try? await runGit(in: topLevel, args: ["rev-parse", "--verify", "\(resolvedBase)^{commit}"])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let slug = Self.slugify(cardTitle)
        let randHex = String(UUID().uuidString.prefix(4)).lowercased()
        let ts = "\(Int(Date().timeIntervalSince1970) % 100_000)\(randHex)"
        var branchName = branchPattern
            .replacingOccurrences(of: "{slug}", with: slug)
            .replacingOccurrences(of: "{ts}", with: ts)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if branchName.isEmpty || branchName.hasPrefix("-") {
            branchName = "summon/\(slug)-\(ts)"
        }
        // Validate via git check-ref-format so malformed or option-like branch names are rejected safely.
        _ = try await runGit(in: topLevel, args: ["check-ref-format", "--branch", branchName])

        let repoSlug = Self.slugify(URL(fileURLWithPath: topLevel).lastPathComponent)
        let cardShort = String(cardId.uuidString.prefix(8)).lowercased()
        let runShort = String(UUID().uuidString.prefix(6)).lowercased()
        let folderName = "\(repoSlug)-\(cardShort)-\(runShort)"

        try FileManager.default.createDirectory(at: worktreesRootURL, withIntermediateDirectories: true)
        let targetURL = worktreesRootURL.appendingPathComponent(folderName, isDirectory: true)

        _ = try await runGit(in: topLevel, args: ["worktree", "add", "-b", branchName, "--", targetURL.path, resolvedBase])

        var copiedEnv: [String] = []
        if copyUntrackedEnv {
            copiedEnv = await copyUntrackedEnvFiles(fromRepoRoot: topLevel, toWorktreePath: targetURL.path)
        }

        let trimmedSetup = setupCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSetup.isEmpty {
            do {
                try await runShellSetup(command: trimmedSetup, workingDirectory: targetURL.path, pathEntries: pathEntries)
            } catch {
                // Roll back the newly created worktree and branch cleanly on setup failure.
                _ = try? await runGit(in: topLevel, args: ["worktree", "remove", "--force", "--", targetURL.path])
                _ = try? await runGit(in: topLevel, args: ["branch", "-D", "--", branchName])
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
        let porcelain = (try? await runGit(in: info.worktreePath, args: ["status", "--porcelain"])) ?? ""
        let dirty = porcelain
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // Anchor against the exact base commit SHA when available so detached-HEAD bases never compare `HEAD..HEAD`.
        let logBase = info.baseCommitSHA ?? info.baseBranch
        let logOut = (try? await runGit(in: info.worktreePath, args: ["log", "\(logBase)..HEAD", "--oneline"])) ?? ""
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
        _ = try await runGit(in: info.repoRoot, args: removeArgs)

        if !keepBranch, !info.branchName.hasPrefix("-") {
            let deleteFlag = force ? "-D" : "-d"
            _ = try? await runGit(in: info.repoRoot, args: ["branch", deleteFlag, "--", info.branchName])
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

    /// Reads the current Git branch name for `directory` strictly off `@MainActor`.
    /// Returns `nil` outside a Git repository or in Mac App Store builds.
    public func currentBranch(in directory: String) async -> String? {
        #if DIRECT_DISTRIBUTION
        let expanded = (directory as NSString).expandingTildeInPath
        guard !expanded.isEmpty, FileManager.default.fileExists(atPath: expanded) else { return nil }
        guard let raw = try? await runGit(in: expanded, args: ["rev-parse", "--abbrev-ref", "HEAD"]) else {
            return nil
        }
        let branch = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !branch.isEmpty else { return nil }
        if branch == "HEAD",
           let shortSha = try? await runGit(in: expanded, args: ["rev-parse", "--short", "HEAD"])
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !shortSha.isEmpty {
            return "detached@\(shortSha)"
        }
        return branch
        #else
        return nil
        #endif
    }

    /// Removes a managed worktree directory discovered from Settings (pruning Git worktree metadata if its repo is known).
    public func removeManagedWorktreeDirectory(_ url: URL) async throws {
        #if DIRECT_DISTRIBUTION
        guard url.resolvingSymlinksInPath().standardizedFileURL.path
            .hasPrefix(worktreesRootURL.resolvingSymlinksInPath().standardizedFileURL.path + "/") else {
            throw GitWorktreeError.gitCommandFailed("Refusing to remove directory outside Summon managed worktrees.")
        }
        let path = url.path
        // Best-effort `git worktree remove --force` via its parent common git dir, then ensure folder is gone.
        if let commonDir = try? await runGit(in: path, args: ["rev-parse", "--git-common-dir"]).trimmingCharacters(in: .whitespacesAndNewlines),
           !commonDir.isEmpty {
            let repoDir = URL(fileURLWithPath: commonDir, relativeTo: url).deletingLastPathComponent().standardizedFileURL.path
            _ = try? await runGit(in: repoDir, args: ["worktree", "remove", "--force", "--", path])
            _ = try? await runGit(in: repoDir, args: ["worktree", "prune"])
        }
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(at: url)
        }
        #else
        throw GitWorktreeError.directEditionRequired
        #endif
    }

    // MARK: - Private Git & .env* Helpers (`#if DIRECT_DISTRIBUTION`)

    #if DIRECT_DISTRIBUTION
    private func copyUntrackedEnvFiles(fromRepoRoot repoRoot: String, toWorktreePath dstPath: String) async -> [String] {
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: repoRoot) else {
            return []
        }
        var copied: [String] = []
        for name in items where Self.matchesUntrackedEnvFilename(name) {
            // Confirm file is NOT tracked by Git (`git ls-files --error-unmatch` fails for untracked/ignored files)
            if (try? await runGit(in: repoRoot, args: ["ls-files", "--error-unmatch", name])) != nil {
                continue
            }
            let src = (repoRoot as NSString).appendingPathComponent(name)
            let dst = (dstPath as NSString).appendingPathComponent(name)
            let srcURL = URL(fileURLWithPath: src)
            // Fail closed: require verified non-symlink regular file so `.env.local -> ~/.ssh/id_rsa` can never be copied.
            guard let values = try? srcURL.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true else {
                continue
            }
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

    /// Runs a Git subprocess strictly off Swift's cooperative thread pool with concurrent pipe draining,
    /// `GIT_TERMINAL_PROMPT=0` (never hangs waiting for credentials), and a 30 s timeout.
    private func runGit(in directory: String, args: [String], timeoutSeconds: TimeInterval = 30) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
                proc.arguments = ["-C", directory] + args
                var env = ProcessInfo.processInfo.environment
                env["GIT_TERMINAL_PROMPT"] = "0"
                proc.environment = env
                proc.standardInput = FileHandle.nullDevice
                let stdout = Pipe()
                let stderr = Pipe()
                proc.standardOutput = stdout
                proc.standardError = stderr
                let sem = DispatchSemaphore(value: 0)
                proc.terminationHandler = { _ in sem.signal() }
                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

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
                if sem.wait(timeout: .now() + timeoutSeconds) == .timedOut {
                    proc.terminate()
                    _ = sem.wait(timeout: .now() + 1.0)
                    if proc.isRunning { kill(proc.processIdentifier, SIGKILL) }
                    continuation.resume(throwing: GitWorktreeError.gitCommandFailed("Git command timed out after \(Int(timeoutSeconds))s."))
                    return
                }
                _ = group.wait(timeout: .now() + 2.0)

                let outStr = String(data: outBox.get(), encoding: .utf8) ?? ""
                let errStr = String(data: errBox.get(), encoding: .utf8) ?? ""
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: outStr)
                } else {
                    continuation.resume(throwing: GitWorktreeError.gitCommandFailed(errStr.isEmpty ? outStr : errStr))
                }
            }
        }
    }

    /// Runs an optional worktree setup command off Swift's cooperative pool with `/dev/null` stdin and a 120 s timeout.
    private func runShellSetup(command: String, workingDirectory: String, pathEntries: [String] = [], timeoutSeconds: TimeInterval = 120) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = ["-lc", command]
                proc.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
                if !pathEntries.isEmpty {
                    var env = ProcessInfo.processInfo.environment
                    env["PATH"] = pathEntries.joined(separator: ":")
                    proc.environment = env
                }
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = FileHandle.nullDevice
                let stderr = Pipe()
                proc.standardError = stderr
                let sem = DispatchSemaphore(value: 0)
                proc.terminationHandler = { _ in sem.signal() }
                do {
                    try proc.run()
                    // Put setup shell in its own process group so timeout kills nested npm/cargo children cleanly.
                    _ = setpgid(proc.processIdentifier, proc.processIdentifier)
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let errBox = PipeDataBox()
                let drainGroup = DispatchGroup()
                drainGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    errBox.set(stderr.fileHandleForReading.readDataToEndOfFile())
                    drainGroup.leave()
                }

                let timedOut = sem.wait(timeout: .now() + timeoutSeconds) == .timedOut
                if timedOut {
                    let pid = proc.processIdentifier
                    kill(-pid, SIGTERM)
                    proc.terminate()
                    _ = sem.wait(timeout: .now() + 2.0)
                    if proc.isRunning {
                        kill(-pid, SIGKILL)
                        kill(pid, SIGKILL)
                    }
                    _ = drainGroup.wait(timeout: .now() + 2.0)
                    continuation.resume(throwing: GitWorktreeError.gitCommandFailed("Setup command timed out after \(Int(timeoutSeconds))s."))
                    return
                }

                _ = drainGroup.wait(timeout: .now() + 2.0)
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: ())
                } else {
                    let errStr = String(data: errBox.get(), encoding: .utf8) ?? ""
                    continuation.resume(throwing: GitWorktreeError.gitCommandFailed("Setup command failed: \(errStr)"))
                }
            }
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
