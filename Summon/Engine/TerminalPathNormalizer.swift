import Foundation

/// Outcome of resolving a Terminal card's effective working directory and shell on the current device.
public struct EffectiveTerminalResolution: Equatable, Sendable {
    /// Absolute directory path ready for shell launch / `cd` (falls back to `homeDirectory` when missing).
    public let effectiveDirectory: String
    /// Raw configured path that was evaluated (local override if active, else portable `card.terminalDirectory`).
    public let configuredPath: String
    /// `true` when `configuredPath` is non-empty yet does not exist as a directory on this machine.
    public let isFallbackToHome: Bool
    /// Non-nil when `isFallbackToHome` is true; contains the missing path for the amber UI advisory.
    public let missingConfiguredPath: String?
    /// `true` when this card is using a device-local directory override from `local.json`.
    public let hasLocalDirectoryOverride: Bool
    /// Effective portable/local shell hint (or `nil` for OS default).
    public let effectiveShell: String?
    /// `true` when `effectiveShell` targets a Windows-only shell not native to macOS.
    public let isUnsupportedOnCurrentOS: Bool

    public init(
        effectiveDirectory: String,
        configuredPath: String,
        isFallbackToHome: Bool,
        missingConfiguredPath: String?,
        hasLocalDirectoryOverride: Bool,
        effectiveShell: String?,
        isUnsupportedOnCurrentOS: Bool
    ) {
        self.effectiveDirectory = effectiveDirectory
        self.configuredPath = configuredPath
        self.isFallbackToHome = isFallbackToHome
        self.missingConfiguredPath = missingConfiguredPath
        self.hasLocalDirectoryOverride = hasLocalDirectoryOverride
        self.effectiveShell = effectiveShell
        self.isUnsupportedOnCurrentOS = isUnsupportedOnCurrentOS
    }
}

/// Pure, cross-OS path normalization and runtime resolution helper for Terminal cards (`STO03`).
///
/// Portable card records store home-relative paths as `~/...` with forward slashes so workspaces move
/// cleanly between macOS and Windows, while non-home paths (`/opt/...`, `D:\work\...`) are preserved verbatim.
public enum TerminalPathNormalizer {
    private static let windowsOnlyShellPrefixes = [
        "powershell",
        "windows-powershell",
        "wsl",
        "git-bash",
        "cmd"
    ]

    /// Normalizes a user-entered working directory for portable storage in `Card.terminalDirectory`.
    /// - Parameters:
    ///   - rawPath: Raw path entered by the user or returned by a folder picker.
    ///   - homeDirectory: Home directory prefix to fold into `~/` (defaults to `NSHomeDirectory()`).
    ///   - caseInsensitiveHomeMatch: Set `true` when normalizing Windows home paths (`C:\Users\...`).
    public static func normalizeForStorage(
        _ rawPath: String,
        homeDirectory: String = NSHomeDirectory(),
        caseInsensitiveHomeMatch: Bool? = nil
    ) -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        // Already home-relative (`~`, `~/...`, `~\...`) -> canonical forward slashes, no trailing slash
        if trimmed == "~" {
            return "~"
        }
        if trimmed.hasPrefix("~/") || trimmed.hasPrefix("~\\") {
            let normalized = trimmed.replacingOccurrences(of: "\\", with: "/")
            return stripTrailingSlashes(normalized, keepRoot: false)
        }

        let trimmedHome = stripTrailingSlashes(
            homeDirectory.trimmingCharacters(in: .whitespacesAndNewlines),
            keepRoot: true
        )
        guard !trimmedHome.isEmpty else { return trimmed }

        let isWindowsStyle = caseInsensitiveHomeMatch
            ?? (looksLikeWindowsDrivePath(trimmed) || looksLikeWindowsDrivePath(trimmedHome))

        let unifiedPath = stripTrailingSlashes(
            trimmed.replacingOccurrences(of: "\\", with: "/"),
            keepRoot: true
        )
        let unifiedHome = stripTrailingSlashes(
            trimmedHome.replacingOccurrences(of: "\\", with: "/"),
            keepRoot: true
        )

        let matchesExact: Bool
        let matchesPrefix: Bool
        if isWindowsStyle {
            matchesExact = unifiedPath.caseInsensitiveCompare(unifiedHome) == .orderedSame
            matchesPrefix = unifiedPath.lowercased().hasPrefix(unifiedHome.lowercased() + "/")
        } else {
            matchesExact = unifiedPath == unifiedHome
            matchesPrefix = unifiedPath.hasPrefix(unifiedHome + "/")
        }

        if matchesExact {
            return "~"
        }
        if matchesPrefix {
            let dropCount = unifiedHome.count + 1
            let relative = String(unifiedPath.dropFirst(dropCount))
            return relative.isEmpty ? "~" : "~/\(relative)"
        }

        return trimmed
    }

    /// Expands leading `~` or `~/` (or `~\`) against `homeDirectory` using POSIX `/` separators.
    public static func expandHome(
        _ path: String,
        homeDirectory: String = NSHomeDirectory()
    ) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleanHome = stripTrailingSlashes(homeDirectory, keepRoot: true)
        if trimmed == "~" {
            return cleanHome
        }
        if trimmed.hasPrefix("~/") || trimmed.hasPrefix("~\\") {
            let suffix = trimmed.dropFirst(2).replacingOccurrences(of: "\\", with: "/")
            return "\(cleanHome)/\(suffix)"
        }
        return trimmed
    }

    /// Translates a Windows drive path (`C:\Users\alex\repo`) to WSL mount syntax (`/mnt/c/Users/alex/repo`).
    /// Leaves POSIX (`/home/...`) and tilde (`~/...`) paths untouched.
    public static func translateToWSLPath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return trimmed }
        let chars = Array(trimmed)
        let drive = chars[0]
        guard drive.isASCII && drive.isLetter, chars[1] == ":" else {
            return trimmed
        }
        let driveLower = String(drive).lowercased()
        if chars.count == 2 {
            return "/mnt/\(driveLower)"
        }
        guard chars[2] == "\\" || chars[2] == "/" else {
            return trimmed
        }
        let rest = String(chars.dropFirst(3)).replacingOccurrences(of: "\\", with: "/")
        let cleanedRest = stripTrailingSlashes(rest, keepRoot: false)
        return cleanedRest.isEmpty ? "/mnt/\(driveLower)" : "/mnt/\(driveLower)/\(cleanedRest)"
    }

    /// Returns `true` when `shellHint` identifies a Windows-only shell that cannot launch natively on macOS.
    public static func isWindowsOnlyShell(_ shellHint: String?) -> Bool {
        guard let raw = shellHint?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty,
              raw != "default" else {
            return false
        }
        if raw.hasPrefix("wsl:") {
            return true
        }
        return windowsOnlyShellPrefixes.contains(raw)
    }

    /// Resolves the effective working directory and shell advisory for a Terminal card on macOS.
    /// Does not mutate the card; caller surfaces `isFallbackToHome` and `isUnsupportedOnCurrentOS` in the editor.
    public static func resolveEffectiveConfig(
        for card: Card,
        localOverride: CardLocalOverride?,
        homeDirectory: String = NSHomeDirectory(),
        directoryExists: (String) -> Bool = defaultDirectoryExists
    ) -> EffectiveTerminalResolution {
        let trimmedOverride = localOverride?.terminalDirectoryOverride?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasLocalDir = !trimmedOverride.isEmpty
        let rawCandidate = hasLocalDir
            ? trimmedOverride
            : card.terminalDirectory.trimmingCharacters(in: .whitespacesAndNewlines)

        let effectiveShell: String? = {
            if let overrideShell = localOverride?.terminalShellOverride?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !overrideShell.isEmpty {
                return overrideShell
            }
            if let portableShell = card.terminalShell?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !portableShell.isEmpty,
               portableShell.lowercased() != "default" {
                return portableShell
            }
            return nil
        }()

        let unsupportedShell = isWindowsOnlyShell(effectiveShell)

        if rawCandidate.isEmpty {
            return EffectiveTerminalResolution(
                effectiveDirectory: homeDirectory,
                configuredPath: "",
                isFallbackToHome: false,
                missingConfiguredPath: nil,
                hasLocalDirectoryOverride: hasLocalDir,
                effectiveShell: effectiveShell,
                isUnsupportedOnCurrentOS: unsupportedShell
            )
        }

        let expanded = expandHome(rawCandidate, homeDirectory: homeDirectory)
        if !looksLikeWindowsDrivePath(expanded) && directoryExists(expanded) {
            return EffectiveTerminalResolution(
                effectiveDirectory: expanded,
                configuredPath: rawCandidate,
                isFallbackToHome: false,
                missingConfiguredPath: nil,
                hasLocalDirectoryOverride: hasLocalDir,
                effectiveShell: effectiveShell,
                isUnsupportedOnCurrentOS: unsupportedShell
            )
        }

        return EffectiveTerminalResolution(
            effectiveDirectory: homeDirectory,
            configuredPath: rawCandidate,
            isFallbackToHome: true,
            missingConfiguredPath: rawCandidate,
            hasLocalDirectoryOverride: hasLocalDir,
            effectiveShell: effectiveShell,
            isUnsupportedOnCurrentOS: unsupportedShell
        )
    }

    public static func defaultDirectoryExists(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    private static func looksLikeWindowsDrivePath(_ path: String) -> Bool {
        let chars = Array(path)
        guard chars.count >= 2, chars[0].isASCII && chars[0].isLetter, chars[1] == ":" else {
            return false
        }
        return chars.count == 2 || chars[2] == "\\" || chars[2] == "/"
    }

    private static func stripTrailingSlashes(_ path: String, keepRoot: Bool) -> String {
        var result = path
        while result.count > (keepRoot ? 1 : 0), result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }
}
