import Foundation
import AppKit
import AuthenticationServices
import CryptoKit
import Security

public struct Auth0Configuration: Sendable {
    public let domain: String
    public let clientId: String
    public let audience: String
    public let callbackScheme: String
    public let redirectURI: String

    public static let production = Auth0Configuration(
        domain: "auth.getsummon.app",
        clientId: ProcessInfo.processInfo.environment["SUMMON_AUTH0_CLIENT_ID"] ?? "rvYEXnIQOAJMXlwsCNqoB117OH18IPSs",
        audience: "https://api.getsummon.app",
        callbackScheme: "summon",
        redirectURI: "summon://auth/callback"
    )

    public init(domain: String, clientId: String, audience: String, callbackScheme: String, redirectURI: String) {
        self.domain = domain
        self.clientId = clientId
        self.audience = audience
        self.callbackScheme = callbackScheme
        self.redirectURI = redirectURI
    }
}

public enum AuthError: LocalizedError, Sendable {
    case cancelled
    case stateMismatch
    case missingAuthorizationCode
    case accountLinkRequired(email: String?, existingProvider: String?)
    case tokenExchangeFailed(String)
    case refreshFailed(String)
    case missingPresentationWindow

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Sign-in was cancelled."
        case .stateMismatch:
            return "Sign-in security state check failed. Please try again."
        case .missingAuthorizationCode:
            return "Authentication callback did not include an authorization code."
        case .accountLinkRequired(let email, let provider):
            let target = email ?? "this email"
            let method = provider ?? "your existing sign-in method"
            return "An account for \(target) already exists. Sign in with \(method) first, then link additional providers in Account Security."
        case .tokenExchangeFailed(let detail):
            return "Could not complete sign-in: \(detail)"
        case .refreshFailed(let detail):
            return "Your session expired: \(detail)"
        case .missingPresentationWindow:
            return "Could not find an active window to present sign-in."
        }
    }
}

/// Zero-SDK Auth0 Universal Login PKCE manager using Apple's native `ASWebAuthenticationSession` + `CryptoKit`.
/// Guards `store.isPresentingAuxiliaryModal = true` and activates the app so Summon's `.accessory`
/// menu-bar overlay never fights or dismisses the system authentication sheet.
@MainActor
public final class AuthSessionManager: NSObject, ASWebAuthenticationPresentationContextProviding {
    public let config: Auth0Configuration
    public let tokenStore: SessionTokenStoring
    private let urlSession: URLSession
    private var activeAuthSession: ASWebAuthenticationSession?
    private var isInteractiveSignInActive: Bool = false
    private weak var presentationAnchorWindow: NSWindow?
    private var inFlightRefreshTask: Task<StoredAuthSession, Error>?
    private var sessionEpoch: UInt64 = 0

    public init(
        config: Auth0Configuration = .production,
        tokenStore: SessionTokenStoring = KeychainSessionStore(),
        urlSession: URLSession = .shared
    ) {
        self.config = config
        self.tokenStore = tokenStore
        self.urlSession = urlSession
        super.init()
    }

    public var hasStoredSession: Bool {
        tokenStore.loadSession() != nil
    }

    /// Generates a 32-byte RFC 7636 PKCE verifier and matching S256 challenge.
    public nonisolated static func generatePKCEPair() -> (verifier: String, challenge: String) {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = base64URLEncode(Data(bytes))
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = base64URLEncode(Data(digest))
        return (verifier, challenge)
    }

    public nonisolated static func randomURLSafeToken(byteCount: Int = 24) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    public nonisolated static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public func buildAuthorizeURL(
        codeChallenge: String,
        state: String,
        nonce: String,
        forceFreshAuth: Bool = false,
        screenHint: String? = nil
    ) -> URL {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = config.domain
        comps.path = "/authorize"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: config.clientId),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "scope", value: "openid profile email offline_access"),
            URLQueryItem(name: "audience", value: config.audience),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: nonce)
        ]
        if forceFreshAuth {
            items.append(URLQueryItem(name: "max_age", value: "0"))
            items.append(URLQueryItem(name: "prompt", value: "login"))
        }
        if let screenHint {
            items.append(URLQueryItem(name: "screen_hint", value: screenHint))
        }
        comps.queryItems = items
        return comps.url!
    }

    /// Presents Auth0 Universal Login in `ASWebAuthenticationSession` anchored to `anchorWindow`
    /// (typically Settings or OverlayPanel) while guarding `store.isPresentingAuxiliaryModal`.
    public func signIn(
        store: CanvasStore,
        anchorWindow: NSWindow? = nil,
        forceFreshAuth: Bool = false,
        screenHint: String? = nil
    ) async throws -> StoredAuthSession {
        guard !isInteractiveSignInActive && activeAuthSession == nil else {
            throw AuthError.cancelled
        }
        let pkce = Self.generatePKCEPair()
        let state = Self.randomURLSafeToken()
        let nonce = Self.randomURLSafeToken()
        let authorizeURL = buildAuthorizeURL(
            codeChallenge: pkce.challenge,
            state: state,
            nonce: nonce,
            forceFreshAuth: forceFreshAuth,
            screenHint: screenHint
        )

        let window = anchorWindow
            ?? NSApp.keyWindow
            ?? NSApp.windows.first(where: { $0.isVisible })
        guard let window else {
            throw AuthError.missingPresentationWindow
        }
        self.presentationAnchorWindow = window

        isInteractiveSignInActive = true
        store.beginAuxiliaryModal()
        NSApp.activate(ignoringOtherApps: true)
        defer {
            store.endAuxiliaryModal()
            self.activeAuthSession = nil
            self.isInteractiveSignInActive = false
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authorizeURL,
                callbackURLScheme: config.callbackScheme
            ) { url, error in
                if let err = error as? ASWebAuthenticationSessionError, err.code == .canceledLogin {
                    continuation.resume(throwing: AuthError.cancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: AuthError.tokenExchangeFailed(error.localizedDescription))
                    return
                }
                guard let url else {
                    continuation.resume(throwing: AuthError.missingAuthorizationCode)
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = forceFreshAuth
            self.activeAuthSession = session
            session.start()
        }

        let code = try parseCallbackCode(from: callbackURL, expectedState: state)
        let session = try await exchangeAuthorizationCode(code: code, codeVerifier: pkce.verifier)
        try tokenStore.saveSession(session)
        return session
    }

    /// Parses and validates callback query parameters, including pre-hijacking `account_link_required` redirects.
    public nonisolated func parseCallbackCode(from callbackURL: URL, expectedState: String) throws -> String {
        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false) else {
            throw AuthError.missingAuthorizationCode
        }
        let items = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, last in last }
        )
        if items["error"] == "account_link_required" || items["error_description"]?.contains("account_link_required") == true {
            throw AuthError.accountLinkRequired(email: items["email"], existingProvider: items["existing_provider"])
        }
        if let err = items["error"], !err.isEmpty {
            throw AuthError.tokenExchangeFailed(items["error_description"] ?? err)
        }
        guard items["state"] == expectedState else {
            throw AuthError.stateMismatch
        }
        guard let code = items["code"], !code.isEmpty else {
            throw AuthError.missingAuthorizationCode
        }
        return code
    }

    /// Returns a valid bearer access token, coalescing concurrent rotating-refresh-token requests so
    /// Auth0 refresh-token reuse detection is never triggered by overlapping sync/heartbeat calls.
    public func validAccessToken() async throws -> String {
        guard let existing = tokenStore.loadSession() else {
            throw AuthError.refreshFailed("No saved session.")
        }
        if !existing.isAccessTokenNearExpiry {
            return existing.accessToken
        }
        if let activeRefresh = inFlightRefreshTask {
            return try await activeRefresh.value.accessToken
        }
        guard let refreshToken = existing.refreshToken, !refreshToken.isEmpty else {
            throw AuthError.refreshFailed("Missing refresh token.")
        }
        let capturedEpoch = sessionEpoch
        let refreshTask = Task { @MainActor in
            let refreshed = try await self.refreshAccessToken(refreshToken: refreshToken)
            try Task.checkCancellation()
            guard self.sessionEpoch == capturedEpoch else {
                throw AuthError.cancelled
            }
            try self.tokenStore.saveSession(refreshed)
            return refreshed
        }
        inFlightRefreshTask = refreshTask
        defer {
            if self.sessionEpoch == capturedEpoch {
                inFlightRefreshTask = nil
            }
        }
        return try await refreshTask.value.accessToken
    }

    public func signOutLocally() {
        sessionEpoch &+= 1
        inFlightRefreshTask?.cancel()
        inFlightRefreshTask = nil
        tokenStore.clearSession()
    }

    // MARK: - OAuth Token Exchange

    private func exchangeAuthorizationCode(code: String, codeVerifier: String) async throws -> StoredAuthSession {
        let body: [String: String] = [
            "grant_type": "authorization_code",
            "client_id": config.clientId,
            "code": code,
            "code_verifier": codeVerifier,
            "redirect_uri": config.redirectURI
        ]
        return try await postTokenEndpoint(body: body, fallbackRefreshToken: nil)
    }

    private func refreshAccessToken(refreshToken: String) async throws -> StoredAuthSession {
        let body: [String: String] = [
            "grant_type": "refresh_token",
            "client_id": config.clientId,
            "refresh_token": refreshToken
        ]
        return try await postTokenEndpoint(body: body, fallbackRefreshToken: refreshToken)
    }

    private func postTokenEndpoint(body: [String: String], fallbackRefreshToken: String?) async throws -> StoredAuthSession {
        let tokenURL = URL(string: "https://\(config.domain)/oauth/token")!
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AuthError.tokenExchangeFailed("Invalid response")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(decoding: data, as: UTF8.self)
            if fallbackRefreshToken != nil {
                throw AuthError.refreshFailed("HTTP \(http.statusCode): \(msg)")
            }
            throw AuthError.tokenExchangeFailed("HTTP \(http.statusCode): \(msg)")
        }

        struct TokenResponse: Decodable {
            let access_token: String
            let refresh_token: String?
            let id_token: String?
            let expires_in: Double?
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        let ttl = decoded.expires_in ?? 900
        return StoredAuthSession(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token ?? fallbackRefreshToken,
            idToken: decoded.id_token,
            expiresAt: Date().addingTimeInterval(ttl)
        )
    }

    // MARK: - ASWebAuthenticationPresentationContextProviding

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        if let anchor = presentationAnchorWindow {
            return anchor
        }
        return NSApp.keyWindow ?? NSApp.windows.first ?? NSWindow()
    }
}
