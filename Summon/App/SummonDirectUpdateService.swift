#if DIRECT_DISTRIBUTION
import Foundation
import AppKit
import Observation

/// On-demand GitHub Releases update checker exclusively for `Summon Direct` (`OSS04`, matching `WindowsUpdateService`).
/// Completely compiled out of the Mac App Store target (`Summon`) where Apple manages app updates.
@MainActor
@Observable
public final class SummonDirectUpdateService {
    public enum Status: Equatable, Sendable {
        case idle
        case checking
        case upToDate(currentVersion: String)
        case updateAvailable(version: String, releaseURL: URL)
        case failed(String)
    }

    public static let shared = SummonDirectUpdateService()

    public private(set) var status: Status = .idle
    private let latestReleaseEndpoint: URL

    public init(
        latestReleaseEndpoint: URL = URL(string: "https://api.github.com/repos/macrofold/summon/releases/latest")!
    ) {
        self.latestReleaseEndpoint = latestReleaseEndpoint
    }

    public var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    public func checkForUpdates() async {
        status = .checking
        var request = URLRequest(url: latestReleaseEndpoint)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SummonDirect/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                status = .failed(code == 404 ? "No public GitHub releases published yet." : "Update server returned HTTP \(code).")
                return
            }

            struct GitHubRelease: Decodable {
                let tag_name: String
                let html_url: String
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            let remoteVersion = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            if Self.isVersionNewer(remoteVersion, than: currentVersion),
               let url = URL(string: release.html_url),
               url.scheme?.lowercased() == "https" {
                status = .updateAvailable(version: remoteVersion, releaseURL: url)
            } else {
                status = .upToDate(currentVersion: currentVersion)
            }
        } catch {
            status = .failed("Could not check for updates: \(error.localizedDescription)")
        }
    }

    public static func isVersionNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let b = current.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}
#endif
