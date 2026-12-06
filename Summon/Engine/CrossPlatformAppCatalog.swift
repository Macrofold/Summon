import Foundation

/// Curated 25-app cross-OS catalog (`EXP08a`) so binding "Cursor", "VS Code", "Figma", etc.
/// on macOS automatically populates both `macBundleIds` and `windowsExeNames` for seamless Cloud Sync.
public enum CrossPlatformAppCatalog {
    public static let curatedApps: [AppBindingRule] = [
        AppBindingRule(canonicalAppId: "cursor", macBundleIds: ["com.todesktop.230313mzl4w4u92"], windowsExeNames: ["cursor.exe"], displayName: "Cursor"),
        AppBindingRule(canonicalAppId: "vscode", macBundleIds: ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders"], windowsExeNames: ["code.exe", "code - insiders.exe"], displayName: "VS Code"),
        AppBindingRule(canonicalAppId: "xcode", macBundleIds: ["com.apple.dt.Xcode"], windowsExeNames: [], displayName: "Xcode"),
        AppBindingRule(canonicalAppId: "figma", macBundleIds: ["com.figma.Desktop"], windowsExeNames: ["figma.exe"], displayName: "Figma"),
        AppBindingRule(canonicalAppId: "chrome", macBundleIds: ["com.google.Chrome"], windowsExeNames: ["chrome.exe"], displayName: "Google Chrome"),
        AppBindingRule(canonicalAppId: "safari", macBundleIds: ["com.apple.Safari"], windowsExeNames: [], displayName: "Safari"),
        AppBindingRule(canonicalAppId: "arc", macBundleIds: ["company.thebrowser.Browser"], windowsExeNames: ["arc.exe"], displayName: "Arc"),
        AppBindingRule(canonicalAppId: "firefox", macBundleIds: ["org.mozilla.firefox"], windowsExeNames: ["firefox.exe"], displayName: "Firefox"),
        AppBindingRule(canonicalAppId: "slack", macBundleIds: ["com.tinyspeck.slackmacgap"], windowsExeNames: ["slack.exe"], displayName: "Slack"),
        AppBindingRule(canonicalAppId: "discord", macBundleIds: ["com.hnc.Discord"], windowsExeNames: ["discord.exe"], displayName: "Discord"),
        AppBindingRule(canonicalAppId: "zoom", macBundleIds: ["us.zoom.xos"], windowsExeNames: ["zoom.exe"], displayName: "Zoom"),
        AppBindingRule(canonicalAppId: "teams", macBundleIds: ["com.microsoft.teams2", "com.microsoft.teams"], windowsExeNames: ["ms-teams.exe", "teams.exe"], displayName: "Microsoft Teams"),
        AppBindingRule(canonicalAppId: "notion", macBundleIds: ["notion.id"], windowsExeNames: ["notion.exe"], displayName: "Notion"),
        AppBindingRule(canonicalAppId: "linear", macBundleIds: ["com.linear"], windowsExeNames: ["linear.exe"], displayName: "Linear"),
        AppBindingRule(canonicalAppId: "obsidian", macBundleIds: ["md.obsidian"], windowsExeNames: ["obsidian.exe"], displayName: "Obsidian"),
        AppBindingRule(canonicalAppId: "terminal", macBundleIds: ["com.apple.Terminal"], windowsExeNames: ["windowsterminal.exe", "wt.exe"], displayName: "Terminal"),
        AppBindingRule(canonicalAppId: "iterm", macBundleIds: ["com.googlecode.iterm2"], windowsExeNames: ["windowsterminal.exe"], displayName: "iTerm2"),
        AppBindingRule(canonicalAppId: "warp", macBundleIds: ["dev.warp.Warp-Stable"], windowsExeNames: ["warp.exe"], displayName: "Warp"),
        AppBindingRule(canonicalAppId: "ghostty", macBundleIds: ["com.mitchellh.ghostty"], windowsExeNames: ["ghostty.exe"], displayName: "Ghostty"),
        AppBindingRule(canonicalAppId: "postman", macBundleIds: ["com.postmanlabs.mac"], windowsExeNames: ["postman.exe"], displayName: "Postman"),
        AppBindingRule(canonicalAppId: "docker", macBundleIds: ["com.docker.docker"], windowsExeNames: ["docker desktop.exe"], displayName: "Docker Desktop"),
        AppBindingRule(canonicalAppId: "finder", macBundleIds: ["com.apple.finder"], windowsExeNames: ["explorer.exe"], displayName: "Finder / Explorer"),
        AppBindingRule(canonicalAppId: "mail", macBundleIds: ["com.apple.mail"], windowsExeNames: ["olk.exe", "outlook.exe"], displayName: "Mail / Outlook"),
        AppBindingRule(canonicalAppId: "notes", macBundleIds: ["com.apple.Notes"], windowsExeNames: ["onenote.exe"], displayName: "Notes"),
        AppBindingRule(canonicalAppId: "spotify", macBundleIds: ["com.spotify.client"], windowsExeNames: ["spotify.exe"], displayName: "Spotify"),
    ]

    public static var entries: [AppBindingRule] { curatedApps }

    public static func match(macBundleId: String, displayName: String? = nil) -> AppBindingRule {
        if let known = curatedRule(matchingMacBundleId: macBundleId) {
            return known
        }
        return AppBindingRule(
            canonicalAppId: nil,
            macBundleIds: [macBundleId],
            windowsExeNames: [],
            displayName: displayName ?? macBundleId
        )
    }

    public static func curatedRule(matchingMacBundleId bundleId: String) -> AppBindingRule? {
        let lower = bundleId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return nil }
        return curatedApps.first { rule in
            rule.macBundleIds.contains { $0.lowercased() == lower }
        }
    }

    public static func buildBundleIdIndex(profiles: [Profile]) -> [String: (profileId: UUID, displayName: String)] {
        var map: [String: (UUID, String)] = [:]
        for profile in profiles.sorted(by: { $0.creationOrder < $1.creationOrder }) {
            for rule in profile.appBindings {
                for bundleId in rule.macBundleIds {
                    let key = bundleId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !key.isEmpty && map[key] == nil {
                        map[key] = (profile.id, rule.displayName)
                    }
                }
            }
        }
        return map
    }
}
