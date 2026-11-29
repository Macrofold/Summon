import Foundation
import AppKit
import WebKit
import Observation

/// Live, persistent-cookie `WKWebView` browser session owned per Browser card.
/// Supports expanding to saved window dimensions, minimizing while staying live in the background,
/// closing cleanly back to header-only, persistent sign-in cookies, Back/Forward/Reload, Find in page,
/// Zoom, Desktop/Mobile user-agent toggle, Print, Screenshot-to-clipboard, and Clear browsing data.
@MainActor
@Observable
public final class BrowserSession: NSObject, WKNavigationDelegate, WKUIDelegate {
    public let cardId: UUID

    public var isExpanded: Bool = false
    public private(set) var isSessionAlive: Bool = false
    public var currentURLString: String
    public private(set) var pageTitle: String = ""
    public private(set) var isLoading: Bool = false
    public private(set) var estimatedProgress: Double = 0
    public private(set) var canGoBack: Bool = false
    public private(set) var canGoForward: Bool = false
    public var pageZoom: CGFloat = 1.0
    public var isMobileViewport: Bool = false
    public var isFindBarVisible: Bool = false
    public var findQuery: String = ""
    public var statusToast: String?

    @ObservationIgnored public private(set) var webView: WKWebView?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
    private static let mobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1"

    public init(cardId: UUID, initialURL: String) {
        self.cardId = cardId
        self.currentURLString = Self.normalizedURLString(initialURL)
        super.init()
    }

    /// Expands the browser card; creates & loads the configured home URL if not already live.
    public func expand(homeURL: String) {
        let normalizedHome = Self.normalizedURLString(homeURL)
        if !isSessionAlive || webView == nil {
            createWebView()
            isSessionAlive = true
            navigate(to: normalizedHome)
        }
        isExpanded = true
    }

    /// Minimizes the browser card back to header-only while keeping the live page/session running.
    public func minimize() {
        isExpanded = false
        isFindBarVisible = false
    }

    /// Closes the browser session completely and collapses back to header-only.
    public func close() {
        isExpanded = false
        isFindBarVisible = false
        isSessionAlive = false
        isLoading = false
        estimatedProgress = 0
        canGoBack = false
        canGoForward = false
        teardownWebView()
    }

    public func navigate(to rawInput: String) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if webView == nil {
            createWebView()
            isSessionAlive = true
        }
        let targetURL = Self.resolvedNavigationURL(from: trimmed)
        currentURLString = targetURL.absoluteString
        webView?.load(URLRequest(url: targetURL))
    }

    public func goBack() {
        webView?.goBack()
    }

    public func goForward() {
        webView?.goForward()
    }

    public func reloadOrStop() {
        guard let webView else { return }
        if isLoading {
            webView.stopLoading()
        } else {
            webView.reload()
        }
    }

    public func adjustZoom(delta: CGFloat) {
        setZoom(pageZoom + delta)
    }

    public func setZoom(_ zoom: CGFloat) {
        let clamped = min(max((zoom * 100).rounded() / 100, 0.5), 2.5)
        pageZoom = clamped
        webView?.pageZoom = clamped
    }

    public func setMobileViewport(_ enabled: Bool) {
        guard isMobileViewport != enabled else { return }
        isMobileViewport = enabled
        webView?.customUserAgent = enabled ? Self.mobileUserAgent : Self.desktopUserAgent
        webView?.reload()
    }

    public func findInPage(_ query: String, backwards: Bool = false) {
        findQuery = query
        guard let webView else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webView.find(trimmed, configuration: config) { _ in }
    }

    public func printPage() {
        guard let webView else { return }
        let info = NSPrintInfo.shared
        info.horizontalPagination = .fit
        let op = webView.printOperation(with: info)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        if let window = webView.window {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    public func copyScreenshotToClipboard() {
        guard let webView else { return }
        webView.takeSnapshot(with: nil) { [weak self] image, _ in
            Task { @MainActor [weak self] in
                guard let self, let image else { return }
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.writeObjects([image])
                self.flashToast("Screenshot copied to clipboard")
            }
        }
    }

    public func clearBrowsingData() {
        let dataStore = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.removeData(ofTypes: types, modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor [weak self] in
                self?.flashToast("Browsing data cleared")
                self?.webView?.reload()
            }
        }
    }

    public func openCurrentURLInSystemBrowser(fallbackHomeURL: String) {
        let candidate = isSessionAlive ? currentURLString : fallbackHomeURL
        let url = Self.resolvedNavigationURL(from: candidate)
        NSWorkspace.shared.open(url)
    }

    public var historyBackItems: [WKBackForwardListItem] {
        Array((webView?.backForwardList.backList ?? []).reversed().prefix(12))
    }

    public func navigateToHistoryItem(_ item: WKBackForwardListItem) {
        webView?.go(to: item)
    }

    private func flashToast(_ message: String) {
        statusToast = message
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.statusToast = nil
        }
    }

    // MARK: - WKWebView Lifecycle (Persistent Cookies via WKWebsiteDataStore.default())

    private func createWebView() {
        teardownWebView()

        let config = WKWebViewConfiguration()
        // Persistent on-disk data store preserves cookies, sign-in sessions, and localStorage across launches.
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 820, height: 560), configuration: config)
        wv.navigationDelegate = self
        wv.uiDelegate = self
        wv.allowsBackForwardNavigationGestures = true
        wv.allowsMagnification = true
        wv.pageZoom = pageZoom
        wv.customUserAgent = isMobileViewport ? Self.mobileUserAgent : Self.desktopUserAgent

        observations = [
            wv.observe(\.url, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    if let newURL = view?.url?.absoluteString, !newURL.isEmpty, newURL != "about:blank" {
                        self?.currentURLString = newURL
                    }
                }
            },
            wv.observe(\.title, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    self?.pageTitle = view?.title ?? ""
                }
            },
            wv.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    self?.isLoading = view?.isLoading ?? false
                }
            },
            wv.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    self?.estimatedProgress = view?.estimatedProgress ?? 0
                }
            },
            wv.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    self?.canGoBack = view?.canGoBack ?? false
                }
            },
            wv.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self, weak view] in
                    self?.canGoForward = view?.canGoForward ?? false
                }
            }
        ]

        self.webView = wv
    }

    private func teardownWebView() {
        observations.removeAll()
        webView?.stopLoading()
        webView?.loadHTMLString("", baseURL: nil)
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView = nil
    }

    // MARK: - WKUIDelegate (Open target=_blank links inside this card cleanly)

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    // MARK: - URL Normalization

    nonisolated public static func normalizedURLString(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "https://google.com" }
        if trimmed.contains("://") { return trimmed }
        if trimmed.hasPrefix("localhost") || trimmed.hasPrefix("127.0.0.1") || trimmed.hasPrefix("[::1]") {
            return "http://\(trimmed)"
        }
        return "https://\(trimmed)"
    }

    nonisolated public static func resolvedNavigationURL(from raw: String) -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return URL(string: "https://google.com")!
        }
        if let direct = URL(string: trimmed), let scheme = direct.scheme, !scheme.isEmpty {
            return direct
        }
        // Treat host-like strings (contains '.' or localhost without spaces) as URLs; otherwise search Google
        let looksLikeHost = !trimmed.contains(" ") && (
            trimmed.contains(".") ||
            trimmed.hasPrefix("localhost") ||
            trimmed.hasPrefix("127.0.0.1")
        )
        if looksLikeHost {
            let candidate = normalizedURLString(trimmed)
            if let url = URL(string: candidate) {
                return url
            }
        }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return URL(string: "https://www.google.com/search?q=\(encoded)")!
    }
}

/// Manages all live `BrowserSession` instances keyed by `Card.id`.
@MainActor
@Observable
public final class BrowserSessionManager {
    public private(set) var sessionsByCardId: [UUID: BrowserSession] = [:]

    public init() {}

    public func session(for cardId: UUID) -> BrowserSession? {
        sessionsByCardId[cardId]
    }

    public func getOrCreateSession(for card: Card) -> BrowserSession {
        if let existing = sessionsByCardId[card.id] {
            return existing
        }
        let created = BrowserSession(cardId: card.id, initialURL: card.browserURL)
        sessionsByCardId[card.id] = created
        return created
    }

    public func isSessionRunning(for cardId: UUID) -> Bool {
        sessionsByCardId[cardId]?.isSessionAlive ?? false
    }

    public func isExpanded(for cardId: UUID) -> Bool {
        sessionsByCardId[cardId]?.isExpanded ?? false
    }

    public func expand(card: Card) {
        let session = getOrCreateSession(for: card)
        session.expand(homeURL: card.browserURL)
    }

    public func minimize(cardId: UUID) {
        sessionsByCardId[cardId]?.minimize()
    }

    public func close(cardId: UUID) {
        sessionsByCardId[cardId]?.close()
    }

    public func openInSystemBrowser(card: Card) {
        if let session = sessionsByCardId[card.id], session.isSessionAlive {
            session.openCurrentURLInSystemBrowser(fallbackHomeURL: card.browserURL)
        } else {
            let url = BrowserSession.resolvedNavigationURL(from: card.browserURL)
            NSWorkspace.shared.open(url)
        }
    }

    public func closeAllSessions() {
        for session in sessionsByCardId.values {
            session.close()
        }
        sessionsByCardId.removeAll()
    }
}
