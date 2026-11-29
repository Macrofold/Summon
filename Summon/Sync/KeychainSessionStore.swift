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
        if let data = readItem(useAccessGroup: resolvedAccessGroup != nil) {
            return try? SummonJSONCoding.makeDecoder().decode(StoredAuthSession.self, from: data)
        }
        // Fallback for unsigned / restricted local dev environments where Data Protection Keychain is unavailable.
        if resolvedAccessGroup != nil, let data = readItem(useAccessGroup: false) {
            return try? SummonJSONCoding.makeDecoder().decode(StoredAuthSession.self, from: data)
        }
        return nil
    }

    public func saveSession(_ session: StoredAuthSession) throws {
        guard let data = try? SummonJSONCoding.makeEncoder().encode(session) else {
            throw KeychainStoreError.encodingFailed
        }

        let primaryStatus = upsertItem(data: data, useAccessGroup: resolvedAccessGroup != nil)
        if primaryStatus == errSecSuccess {
            return
        }
        if resolvedAccessGroup != nil && primaryStatus == errSecMissingEntitlement {
            let fallbackStatus = upsertItem(data: data, useAccessGroup: false)
            if fallbackStatus == errSecSuccess {
                return
            }
            throw KeychainStoreError.osStatus(fallbackStatus)
        }
        throw KeychainStoreError.osStatus(primaryStatus)
    }

    public func clearSession() {
        if resolvedAccessGroup != nil {
            SecItemDelete(baseQuery(useAccessGroup: true) as CFDictionary)
        }
        SecItemDelete(baseQuery(useAccessGroup: false) as CFDictionary)
    }

    private func readItem(useAccessGroup: Bool) -> Data? {
        var query = baseQuery(useAccessGroup: useAccessGroup)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }

    private func upsertItem(data: Data, useAccessGroup: Bool) -> OSStatus {
        let query = baseQuery(useAccessGroup: useAccessGroup)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return errSecSuccess
        }
        if updateStatus != errSecItemNotFound {
            // If update failed for another reason besides not-found, return that status (e.g. errSecMissingEntitlement).
            return updateStatus
        }
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func baseQuery(useAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        if useAccessGroup, let group = resolvedAccessGroup {
            // Data Protection Keychain is required on macOS for cross-app shared Keychain Access Groups.
            query[kSecUseDataProtectionKeychain as String] = kCFBooleanTrue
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
