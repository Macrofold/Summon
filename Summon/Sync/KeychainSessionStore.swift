import Foundation
import Security

public struct StoredAuthSession: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var idToken: String?
    public var expiresAt: Date

    public init(
        accessToken: String,
        refreshToken: String? = nil,
        idToken: String? = nil,
        expiresAt: Date
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.idToken = idToken
        self.expiresAt = expiresAt
    }

    public var isAccessTokenNearExpiry: Bool {
        expiresAt.timeIntervalSinceNow <= 90
    }
}

public protocol SessionTokenStoring: Sendable {
    func loadSession() -> StoredAuthSession?
    func saveSession(_ session: StoredAuthSession) throws
    func clearSession()
}

public enum KeychainStoreError: LocalizedError, Sendable {
    case encodingFailed
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode auth session for Keychain."
        case .osStatus(let status):
            return "Keychain operation failed with status \(status)."
        }
    }
}

/// Hardened macOS Keychain session store sharing one signed session across `Summon` (Mac App Store)
/// and `SummonDirect` via `$(AppIdentifierPrefix)com.summon.shared` when properly signed, falling back
/// transparently to the app-local Keychain on unsigned local dev/CI builds.
///
/// Always enforces `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and `kSecAttrSynchronizable = false`
/// so rotating refresh tokens are NEVER synced via iCloud Keychain across computers.
public final class KeychainSessionStore: SessionTokenStoring, @unchecked Sendable {
    public static let defaultService = "com.summon.cloud.session"
    public static let defaultAccount = "primary"

    private let service: String
    private let account: String
    public let resolvedAccessGroup: String?

    public init(
        service: String = KeychainSessionStore.defaultService,
        account: String = KeychainSessionStore.defaultAccount,
        bundle: Bundle = .main,
        accessGroupOverride: String? = nil
    ) {
        self.service = service
        self.account = account
        let candidate = accessGroupOverride
            ?? (bundle.object(forInfoDictionaryKey: StorageLocationResolver.appGroupInfoPlistKey) as? String)
        // Reuse the exact 10-character Apple Team ID prefix guard so unsigned builds omit kSecAttrAccessGroup cleanly.
        self.resolvedAccessGroup = StorageLocationResolver.isValidMacOSAppGroupIdentifier(candidate) ? candidate : nil
    }

    public func loadSession() -> StoredAuthSession? {
        var query = baseQuery()
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return try? SummonJSONCoding.makeDecoder().decode(StoredAuthSession.self, from: data)
    }

    public func saveSession(_ session: StoredAuthSession) throws {
        guard let data = try? SummonJSONCoding.makeEncoder().encode(session) else {
            throw KeychainStoreError.encodingFailed
        }

        let deleteQuery = baseQuery()
        SecItemDelete(deleteQuery as CFDictionary)

        var addQuery = baseQuery()
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainStoreError.osStatus(status)
        }
    }

    public func clearSession() {
        let query = baseQuery()
        SecItemDelete(query as CFDictionary)
    }

    private func baseQuery() -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        if let group = resolvedAccessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }
}

/// Thread-safe in-memory session store for automated XCTests (never touches the developer's macOS Keychain).
public final class InMemorySessionStore: SessionTokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var session: StoredAuthSession?

    public init(initial: StoredAuthSession? = nil) {
        self.session = initial
    }

    public func loadSession() -> StoredAuthSession? {
        lock.lock()
        defer { lock.unlock() }
        return session
    }

    public func saveSession(_ session: StoredAuthSession) throws {
        lock.lock()
        defer { lock.unlock() }
        self.session = session
    }

    public func clearSession() {
        lock.lock()
        defer { lock.unlock() }
        self.session = nil
    }
}
