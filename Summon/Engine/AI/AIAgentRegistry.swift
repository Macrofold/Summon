import Foundation
import Security
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Unified AI Provider Models (`EXP07`, `OQ-AI-01`, `OQ-AI-02`)

public enum AIProviderCategory: String, Codable, CaseIterable, Sendable {
    case cliAgent = "cli_agent"
    case localAndOnDevice = "local"
    case byokApi = "byok"

    public var displayTitle: String {
        switch self {
        case .cliAgent: return "Coding & Desktop Agents (Subscriptions)"
        case .localAndOnDevice: return "On-Device & Local Models"
        case .byokApi: return "API Key Models (BYOK)"
        }
    }
}

public enum CLIAgentAvailability: Equatable, Sendable {
    case ready
    case signInNeeded
    case notInstalled
    case directEditionRequired
}

public struct DetectedCLIAgent: Identifiable, Equatable, Sendable {
    public let id: String // e.g. "agent:claude-code", "agent:codex", "agent:gemini", "agent:custom:<id>"
    public let name: String
    public let executableName: String
    public let resolvedExecutablePath: String?
    public let availability: CLIAgentAvailability
    public let statusDetail: String
    public let installCommand: String
    public let loginCommand: String
    public let modelAliases: [String]
    public let isCustom: Bool

    public init(
        id: String,
        name: String,
        executableName: String,
        resolvedExecutablePath: String?,
        availability: CLIAgentAvailability,
        statusDetail: String,
        installCommand: String,
        loginCommand: String,
        modelAliases: [String],
        isCustom: Bool = false
    ) {
        self.id = id
        self.name = name
        self.executableName = executableName
        self.resolvedExecutablePath = resolvedExecutablePath
        self.availability = availability
        self.statusDetail = statusDetail
        self.installCommand = installCommand
        self.loginCommand = loginCommand
        self.modelAliases = modelAliases
        self.isCustom = isCustom
    }
}

public enum AppleIntelligenceStatus: Equatable, Sendable {
    case ready
    case unavailable(String)
    case hidden // Intel Mac or macOS < 26
}

public struct AIProviderOption: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { "\(providerId)|\(modelId)" }
    public let providerId: String
    public let modelId: String
    public let displayName: String
    public let category: AIProviderCategory
    public let supportsTerminalChat: Bool
    public let isReady: Bool
    public let unavailableReason: String?

    public init(
        providerId: String,
        modelId: String,
        displayName: String,
        category: AIProviderCategory,
        supportsTerminalChat: Bool,
        isReady: Bool = true,
        unavailableReason: String? = nil
    ) {
        self.providerId = providerId
        self.modelId = modelId
        self.displayName = displayName
        self.category = category
        self.supportsTerminalChat = supportsTerminalChat
        self.isReady = isReady
        self.unavailableReason = unavailableReason
    }
}

public enum BYOKProviderKind: String, CaseIterable, Identifiable, Sendable {
    case anthropic = "byok:anthropic"
    case openai = "byok:openai"
    case gemini = "byok:gemini"
    case grok = "byok:grok"
    case openrouter = "byok:openrouter"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .anthropic: return "Anthropic (Claude)"
        case .openai: return "OpenAI"
        case .gemini: return "Google Gemini"
        case .grok: return "xAI Grok"
        case .openrouter: return "OpenRouter / OpenAI-Compatible"
        }
    }

    public var defaultModels: [String] {
        switch self {
        case .anthropic: return ["claude-sonnet-4-5", "claude-opus-4-1", "claude-3-5-haiku-latest"]
        case .openai: return ["gpt-5", "gpt-5-mini", "o3"]
        case .gemini: return ["gemini-2.5-pro", "gemini-2.5-flash"]
        case .grok: return ["grok-4", "grok-3", "grok-3-mini"]
        case .openrouter: return ["anthropic/claude-sonnet-4.5", "openai/gpt-5"]
        }
    }
}

/// Capabilities exposed per AI provider & model so the unified chat composer shows only real, supported options
/// (permission modes, reasoning effort levels, context window ceiling, worktrees, and slash commands).
public struct AIProviderCapability: Equatable, Sendable {
    public let supportedPermissionModes: [AITaskPermissionMode]
    public let supportedEffortLevels: [AIReasoningEffort]
    public let defaultContextWindowTokens: Int
    public let supportsWorktrees: Bool
    public let supportsSlashCommands: Bool
    public let isCLIAgent: Bool

    public static func forProvider(_ providerId: String, modelId: String = "default") -> AIProviderCapability {
        let canonical = canonicalizeAIProviderId(providerId).lowercased()
        let lowModel = modelId.lowercased()
        switch canonical {
        case "agent:claude-code":
            let ctx = lowModel.contains("1m") ? 1_000_000 : 200_000
            return AIProviderCapability(
                supportedPermissionModes: [.interactive, .autoEdit, .auto, .plan, .autonomousInWorktree],
                supportedEffortLevels: [.default, .low, .medium, .high, .max],
                defaultContextWindowTokens: ctx,
                supportsWorktrees: true,
                supportsSlashCommands: true,
                isCLIAgent: true
            )
        case "agent:codex":
            return AIProviderCapability(
                supportedPermissionModes: [.interactive, .autoEdit, .autonomousInWorktree],
                supportedEffortLevels: [.default, .low, .medium, .high],
                defaultContextWindowTokens: 272_000,
                supportsWorktrees: true,
                supportsSlashCommands: true,
                isCLIAgent: true
            )
        case "agent:grok":
            let ctx = lowModel.contains("grok-4") ? 256_000 : 131_072
            return AIProviderCapability(
                supportedPermissionModes: [.interactive, .autoEdit, .auto, .plan, .autonomousInWorktree],
                supportedEffortLevels: [.default, .low, .medium, .high],
                defaultContextWindowTokens: ctx,
                supportsWorktrees: true,
                supportsSlashCommands: true,
                isCLIAgent: true
            )
        case "agent:gemini":
            return AIProviderCapability(
                supportedPermissionModes: [.interactive, .autoEdit, .autonomousInWorktree],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 1_000_000,
                supportsWorktrees: true,
                supportsSlashCommands: true,
                isCLIAgent: true
            )
        case _ where canonical.hasPrefix("agent:"):
            return AIProviderCapability(
                supportedPermissionModes: [.interactive, .autoEdit, .autonomousInWorktree],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 128_000,
                supportsWorktrees: true,
                supportsSlashCommands: true,
                isCLIAgent: true
            )
        case "byok:anthropic":
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 200_000,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        case "byok:openai":
            let supportsReasoning = lowModel.hasPrefix("o3") || lowModel.hasPrefix("o4") || lowModel.contains("gpt-5")
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: supportsReasoning ? [.default, .low, .medium, .high] : [],
                defaultContextWindowTokens: 200_000,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        case "byok:grok":
            let ctx = lowModel.contains("grok-4") ? 256_000 : 131_072
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: lowModel.contains("mini") ? [.default, .low, .high] : [],
                defaultContextWindowTokens: ctx,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        case "byok:gemini":
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 1_000_000,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        case "apple:foundation":
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 4_096,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        default:
            return AIProviderCapability(
                supportedPermissionModes: [],
                supportedEffortLevels: [],
                defaultContextWindowTokens: 128_000,
                supportsWorktrees: false,
                supportsSlashCommands: true,
                isCLIAgent: false
            )
        }
    }
}

// MARK: - Hardened Keychain BYOK API Key Store (Never Synced, Never Exported)

public final class BYOKKeychainStore: @unchecked Sendable {
    public static let serviceName = "com.summon.ai.byok"
    private let service: String
    private let resolvedAccessGroup: String?

    public init(service: String = BYOKKeychainStore.serviceName, bundle: Bundle = .main) {
        self.service = service
        let candidate = bundle.object(forInfoDictionaryKey: StorageLocationResolver.appGroupInfoPlistKey) as? String
        self.resolvedAccessGroup = StorageLocationResolver.isValidMacOSAppGroupIdentifier(candidate) ? candidate : nil
    }

    public func readKey(for providerId: String) -> String? {
        if let data = readRaw(account: providerId, useAccessGroup: resolvedAccessGroup != nil),
           let str = String(data: data, encoding: .utf8), !str.isEmpty {
            return str
        }
        if resolvedAccessGroup != nil,
           let data = readRaw(account: providerId, useAccessGroup: false),
           let str = String(data: data, encoding: .utf8), !str.isEmpty {
            return str
        }
        return nil
    }

    @discardableResult
    public func saveKey(_ apiKey: String, for providerId: String) -> Bool {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            deleteKey(for: providerId)
            return true
        }
        let status = upsertRaw(data: data, account: providerId, useAccessGroup: resolvedAccessGroup != nil)
        if status == errSecSuccess { return true }
        if resolvedAccessGroup != nil && status == errSecMissingEntitlement {
            return upsertRaw(data: data, account: providerId, useAccessGroup: false) == errSecSuccess
        }
        return false
    }

    public func deleteKey(for providerId: String) {
        if resolvedAccessGroup != nil {
            SecItemDelete(baseQuery(account: providerId, useAccessGroup: true) as CFDictionary)
        }
        SecItemDelete(baseQuery(account: providerId, useAccessGroup: false) as CFDictionary)
    }

    private func baseQuery(account: String, useAccessGroup: Bool) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        if useAccessGroup, let group = resolvedAccessGroup {
            // Data Protection Keychain is required on macOS for cross-app shared Keychain Access Groups.
            q[kSecUseDataProtectionKeychain as String] = kCFBooleanTrue
            q[kSecAttrAccessGroup as String] = group
        }
        return q
    }

    private func readRaw(account: String, useAccessGroup: Bool) -> Data? {
        var q = baseQuery(account: account, useAccessGroup: useAccessGroup)
        q[kSecReturnData as String] = kCFBooleanTrue
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        return status == errSecSuccess ? (item as? Data) : nil
    }

    private func upsertRaw(data: Data, account: String, useAccessGroup: Bool) -> OSStatus {
        let q = baseQuery(account: account, useAccessGroup: useAccessGroup)
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(q as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(add as CFDictionary, nil)
        }
        return status
    }
}

// MARK: - Central Unified AIAgentRegistry

@MainActor
@Observable
public final class AIAgentRegistry {
    public private(set) var detectedCLIAgents: [DetectedCLIAgent] = []
    public private(set) var cachedLoginPathEntries: [String] = []
    public private(set) var ollamaModels: [String] = []
    public private(set) var ollamaBaseURL: String = "http://127.0.0.1:11434"
    public private(set) var customOpenAIBaseURL: String = "https://openrouter.ai/api/v1"
    public private(set) var configuredBYOKProviders: Set<String> = []
    public private(set) var appleIntelligenceStatus: AppleIntelligenceStatus = .hidden
    public private(set) var isRefreshing: Bool = false
    public private(set) var lastRefreshedAt: Date?

    @ObservationIgnored public let keychainStore: BYOKKeychainStore
    @ObservationIgnored private var customCLIAgents: [CustomCLIAgentProfile] = []
    @ObservationIgnored private var byokStateVersion: UInt64 = 0

    public static var isDirectEdition: Bool {
        #if DIRECT_DISTRIBUTION
        return true
        #else
        return false
        #endif
    }

    private static let ollamaURLDefaultsKey = "summon.ai.ollamaBaseURL"
    private static let customOpenAIURLDefaultsKey = "summon.ai.customOpenAIBaseURL"

    public init(keychainStore: BYOKKeychainStore = BYOKKeychainStore()) {
        self.keychainStore = keychainStore
        if let savedOllama = UserDefaults.standard.string(forKey: Self.ollamaURLDefaultsKey),
           !savedOllama.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.ollamaBaseURL = savedOllama
        }
        if let savedCustom = UserDefaults.standard.string(forKey: Self.customOpenAIURLDefaultsKey),
           !savedCustom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.customOpenAIBaseURL = savedCustom
        }
        self.appleIntelligenceStatus = Self.probeAppleIntelligenceStatus()
        // Avoid blocking `@MainActor` launch with 5 synchronous Keychain IPC lookups;
        // populate asynchronously off-main-actor with a monotonic version guard.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            refreshBYOKFlags()
        } else {
            refreshBYOKFlagsAsync()
        }
    }

    public func syncCustomCLIAgents(_ profiles: [CustomCLIAgentProfile]) {
        customCLIAgents = profiles
    }

    public func refreshBYOKFlags() {
        byokStateVersion &+= 1
        var configured = Set<String>()
        for kind in BYOKProviderKind.allCases {
            if let key = keychainStore.readKey(for: kind.rawValue), !key.isEmpty {
                configured.insert(kind.rawValue)
            }
        }
        configuredBYOKProviders = configured
    }

    public func refreshBYOKFlagsAsync() {
        let version = byokStateVersion
        let store = keychainStore
        Task.detached(priority: .utility) {
            var configured = Set<String>()
            for kind in BYOKProviderKind.allCases {
                if let key = store.readKey(for: kind.rawValue), !key.isEmpty {
                    configured.insert(kind.rawValue)
                }
            }
            await MainActor.run { [weak self] in
                guard let self, self.byokStateVersion == version else { return }
                if self.configuredBYOKProviders != configured {
                    self.configuredBYOKProviders = configured
                }
            }
        }
    }

    public func saveAPIKey(_ key: String, for kind: BYOKProviderKind) -> Bool {
        let ok = keychainStore.saveKey(key, for: kind.rawValue)
        refreshBYOKFlags()
        return ok
    }

    public func removeAPIKey(for kind: BYOKProviderKind) {
        keychainStore.deleteKey(for: kind.rawValue)
        refreshBYOKFlags()
    }

    public func apiKey(for providerId: String) -> String? {
        keychainStore.readKey(for: providerId)
    }

    public func updateOllamaBaseURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
            ollamaBaseURL = normalized
            UserDefaults.standard.set(normalized, forKey: Self.ollamaURLDefaultsKey)
        }
    }

    public func updateCustomOpenAIBaseURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
            customOpenAIBaseURL = normalized
            UserDefaults.standard.set(normalized, forKey: Self.customOpenAIURLDefaultsKey)
        }
    }

    /// Runs off-main-actor CLI discovery (`#if DIRECT_DISTRIBUTION`), localhost Ollama probe, and Apple Intelligence check.
    public func refreshAll(customProfiles: [CustomCLIAgentProfile]? = nil) async {
        if let customProfiles {
            customCLIAgents = customProfiles
        }
        isRefreshing = true
        defer {
            isRefreshing = false
            lastRefreshedAt = Date()
        }

        let byokVersion = byokStateVersion
        let kcStore = keychainStore
        let baseOllama = ollamaBaseURL
        let customs = customCLIAgents

        async let fetchedBYOK: Set<String> = Task.detached(priority: .utility) {
            var configured = Set<String>()
            for kind in BYOKProviderKind.allCases {
                if let key = kcStore.readKey(for: kind.rawValue), !key.isEmpty {
                    configured.insert(kind.rawValue)
                }
            }
            return configured
        }.value
        async let fetchedOllama = Self.probeOllamaModels(baseURL: baseOllama)
        async let fetchedCLIs = Self.discoverCLIAgentsOffMainActor(customProfiles: customs)

        appleIntelligenceStatus = Self.probeAppleIntelligenceStatus()
        let (configuredBYOK, models, cliResult) = await (fetchedBYOK, fetchedOllama, fetchedCLIs)
        if byokStateVersion == byokVersion {
            configuredBYOKProviders = configuredBYOK
        }
        ollamaModels = models
        cachedLoginPathEntries = cliResult.pathEntries
        detectedCLIAgents = cliResult.agents
    }

    /// Returns one unified, grouped list of available models & agents for every picker across Summon (`ai-models-and-agent-settings.md` §4.2).
    public func groupedOptions(for cardType: CardType) -> [(category: AIProviderCategory, options: [AIProviderOption])] {
        var groups: [(AIProviderCategory, [AIProviderOption])] = []

        // Group 1: Subscription CLI Agents
        var cliOptions: [AIProviderOption] = []
        for agent in detectedCLIAgents {
            let ready = agent.availability == .ready
            let reason: String? = switch agent.availability {
            case .ready: nil
            case .signInNeeded: "Sign in needed in Settings → AI & Agents"
            case .notInstalled: "Not installed (\(agent.executableName))"
            case .directEditionRequired: "CLI Agents require Summon Direct"
            }
            for alias in agent.modelAliases {
                let label = alias == "default" ? "\(agent.name) (Default)" : "\(agent.name) · \(alias)"
                cliOptions.append(AIProviderOption(
                    providerId: agent.id,
                    modelId: alias,
                    displayName: label,
                    category: .cliAgent,
                    supportsTerminalChat: true,
                    isReady: ready,
                    unavailableReason: reason
                ))
            }
        }
        if !cliOptions.isEmpty {
            groups.append((.cliAgent, cliOptions))
        }

        // Both AI Task and AI Quick Chat share the unified Native AI Chat experience across CLI Agents,
        // local/on-device models, and BYOK API keys.
        _ = cardType

        // Group 2: On-Device & Local Models
        var localOptions: [AIProviderOption] = []
        switch appleIntelligenceStatus {
        case .ready:
            localOptions.append(AIProviderOption(
                providerId: "apple:foundation",
                modelId: "default",
                displayName: "Apple Intelligence (On-Device)",
                category: .localAndOnDevice,
                supportsTerminalChat: false,
                isReady: true
            ))
        case .unavailable(let msg):
            localOptions.append(AIProviderOption(
                providerId: "apple:foundation",
                modelId: "default",
                displayName: "Apple Intelligence (On-Device)",
                category: .localAndOnDevice,
                supportsTerminalChat: false,
                isReady: false,
                unavailableReason: msg
            ))
        case .hidden:
            break
        }

        for model in ollamaModels {
            localOptions.append(AIProviderOption(
                providerId: "ollama:local",
                modelId: model,
                displayName: "Ollama · \(model)",
                category: .localAndOnDevice,
                supportsTerminalChat: false,
                isReady: true
            ))
        }
        if !localOptions.isEmpty {
            groups.append((.localAndOnDevice, localOptions))
        }

        // Group 3: BYOK API Key Models
        var byokOptions: [AIProviderOption] = []
        for kind in BYOKProviderKind.allCases {
            let hasKey = configuredBYOKProviders.contains(kind.rawValue)
            for model in kind.defaultModels {
                byokOptions.append(AIProviderOption(
                    providerId: kind.rawValue,
                    modelId: model,
                    displayName: "\(model) (\(kind.displayName))",
                    category: .byokApi,
                    supportsTerminalChat: false,
                    isReady: hasKey,
                    unavailableReason: hasKey ? nil : "Add \(kind.displayName) key in Settings → AI & Agents"
                ))
            }
        }
        if !byokOptions.isEmpty {
            groups.append((.byokApi, byokOptions))
        }

        return groups
    }

    public func resolvedExecutablePath(for providerId: String) -> String? {
        detectedCLIAgents.first(where: { $0.id == providerId })?.resolvedExecutablePath
    }

    public func customProfile(for providerId: String) -> CustomCLIAgentProfile? {
        guard providerId.hasPrefix("agent:custom:") else { return nil }
        let suffix = String(providerId.dropFirst("agent:custom:".count))
        return customCLIAgents.first(where: { $0.id == suffix })
    }

    public func availabilityBanner(for providerId: String) -> String? {
        let canonical = canonicalizeAIProviderId(providerId)
        if canonical.hasPrefix("agent:") {
            if !Self.isDirectEdition {
                return "CLI subscription agents require Summon Direct. Switch to an API Key, Ollama, or Apple Intelligence model to run on this Mac."
            }
            if let agent = detectedCLIAgents.first(where: { $0.id == canonical }) {
                switch agent.availability {
                case .ready: return nil
                case .signInNeeded: return "\(agent.name) needs sign-in. Open Settings → AI & Agents to sign in."
                case .notInstalled: return "\(agent.name) (`\(agent.executableName)`) was not found in your PATH."
                case .directEditionRequired: return "CLI subscription agents require Summon Direct."
                }
            }
            return nil
        }
        if canonical == "apple:foundation" {
            switch appleIntelligenceStatus {
            case .ready: return nil
            case .unavailable(let reason): return reason
            case .hidden: return "Apple Intelligence requires macOS 26+ on Apple Silicon. Pick another configured model in the dropdown."
            }
        }
        if canonical.hasPrefix("byok:") {
            if !configuredBYOKProviders.contains(canonical) {
                let friendlyName = BYOKProviderKind(rawValue: canonical)?.displayName ?? canonical
                return "Set up your \(friendlyName) API key in Settings → AI & Agents."
            }
        }
        return nil
    }

    // MARK: - Apple Intelligence Check (`OQ-AI-02`)

    public static func probeAppleIntelligenceStatus() -> AppleIntelligenceStatus {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .ready
            case .unavailable(.appleIntelligenceNotEnabled):
                return .unavailable("Enable Apple Intelligence in macOS System Settings.")
            case .unavailable(.modelNotReady):
                return .unavailable("Apple Intelligence model is still downloading.")
            case .unavailable(.deviceNotEligible):
                return .hidden
            @unknown default:
                return .unavailable("On-device model currently unavailable.")
            }
        }
        #endif
        return .hidden
    }

    // MARK: - Localhost Ollama Probe

    public static func probeOllamaModels(baseURL: String) async -> [String] {
        guard let url = URL(string: "\(baseURL)/api/tags") else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.5
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
            struct OllamaTag: Decodable { let name: String }
            struct OllamaTagsResponse: Decodable { let models: [OllamaTag] }
            let decoded = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
            return decoded.models.map(\.name).sorted()
        } catch {
            return []
        }
    }

    // MARK: - Off-Main-Actor Login-Shell PATH & CLI Discovery (`#if DIRECT_DISTRIBUTION`)

    private static func discoverCLIAgentsOffMainActor(
        customProfiles: [CustomCLIAgentProfile]
    ) async -> (pathEntries: [String], agents: [DetectedCLIAgent]) {
        #if DIRECT_DISTRIBUTION
        return await Task.detached(priority: .utility) {
            let pathEntries = resolveLoginShellPath()
            var results: [DetectedCLIAgent] = []

            let builtIns: [(id: String, name: String, exe: String, install: String, login: String, aliases: [String], authProbe: ([String])?)] = [
                (
                    "agent:claude-code", "Claude Code", "claude",
                    "npm install -g @anthropic-ai/claude-code", "claude login",
                    ["default", "sonnet", "opus", "haiku"],
                    ["auth", "status"]
                ),
                (
                    "agent:codex", "OpenAI Codex", "codex",
                    "npm install -g @openai/codex", "codex login",
                    ["default", "gpt-5-codex", "o3"],
                    ["login", "status"]
                ),
                (
                    "agent:gemini", "Gemini CLI", "gemini",
                    "npm install -g @google/gemini-cli", "gemini",
                    ["default", "gemini-2.5-pro", "gemini-2.5-flash"],
                    nil
                ),
                (
                    "agent:grok", "Grok CLI", "grok",
                    "npm install -g @xai/grok", "grok login",
                    ["default", "grok-4", "grok-3", "grok-3-mini"],
                    nil
                )
            ]

            for spec in builtIns {
                let foundPath = findExecutable(named: spec.exe, in: pathEntries)
                let availability: CLIAgentAvailability
                let detail: String
                if let path = foundPath {
                    if let probeArgs = spec.authProbe {
                        let signedIn = probeAuthStatus(executablePath: path, args: probeArgs, pathEntries: pathEntries)
                        availability = signedIn ? .ready : .signInNeeded
                        detail = signedIn ? "Ready (\(path))" : "Installed — sign in to use your subscription"
                    } else {
                        availability = .ready
                        detail = "Ready (\(path))"
                    }
                } else {
                    availability = .notInstalled
                    detail = "Install with: \(spec.install)"
                }

                results.append(DetectedCLIAgent(
                    id: spec.id,
                    name: spec.name,
                    executableName: spec.exe,
                    resolvedExecutablePath: foundPath,
                    availability: availability,
                    statusDetail: detail,
                    installCommand: spec.install,
                    loginCommand: spec.login,
                    modelAliases: spec.aliases
                ))
            }

            for custom in customProfiles {
                let foundPath = findExecutable(named: custom.executable, in: pathEntries)
                let customAgentId = custom.id.hasPrefix("agent:") ? custom.id : "agent:custom:\(custom.id)"
                results.append(DetectedCLIAgent(
                    id: customAgentId,
                    name: custom.name,
                    executableName: custom.executable,
                    resolvedExecutablePath: foundPath,
                    availability: foundPath != nil ? .ready : .notInstalled,
                    statusDetail: foundPath ?? "Executable not found: \(custom.executable)",
                    installCommand: custom.executable,
                    loginCommand: custom.executable,
                    modelAliases: ["default"],
                    isCustom: true
                ))
            }

            return (pathEntries, results)
        }.value
        #else
        let noticeAgents: [DetectedCLIAgent] = [
            DetectedCLIAgent(
                id: "agent:claude-code",
                name: "Claude Code",
                executableName: "claude",
                resolvedExecutablePath: nil,
                availability: .directEditionRequired,
                statusDetail: "Available in Summon Direct (macOS App Sandbox restricts spawning external CLIs).",
                installCommand: "npm install -g @anthropic-ai/claude-code",
                loginCommand: "claude login",
                modelAliases: ["default", "sonnet", "opus"]
            ),
            DetectedCLIAgent(
                id: "agent:codex",
                name: "OpenAI Codex",
                executableName: "codex",
                resolvedExecutablePath: nil,
                availability: .directEditionRequired,
                statusDetail: "Available in Summon Direct.",
                installCommand: "npm install -g @openai/codex",
                loginCommand: "codex login",
                modelAliases: ["default", "gpt-5-codex"]
            ),
            DetectedCLIAgent(
                id: "agent:gemini",
                name: "Gemini CLI",
                executableName: "gemini",
                resolvedExecutablePath: nil,
                availability: .directEditionRequired,
                statusDetail: "Available in Summon Direct.",
                installCommand: "npm install -g @google/gemini-cli",
                loginCommand: "gemini",
                modelAliases: ["default", "gemini-2.5-pro", "gemini-2.5-flash"]
            ),
            DetectedCLIAgent(
                id: "agent:grok",
                name: "Grok CLI",
                executableName: "grok",
                resolvedExecutablePath: nil,
                availability: .directEditionRequired,
                statusDetail: "Available in Summon Direct.",
                installCommand: "npm install -g @xai/grok",
                loginCommand: "grok login",
                modelAliases: ["default", "grok-4", "grok-3", "grok-3-mini"]
            )
        ]
        return ([], noticeAgents)
        #endif
    }

    #if DIRECT_DISTRIBUTION
    nonisolated private static func resolveLoginShellPath() -> [String] {
        let home = NSHomeDirectory()
        var candidates: [String] = []
        let startMarker = "__SUMMON_PATH_START__"
        let endMarker = "__SUMMON_PATH_END__"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-l", "-c", "printf '%s%s%s' '\(startMarker)' \"$PATH\" '\(endMarker)'"]
        proc.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        let sem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in sem.signal() }
        do {
            try proc.run()
            // Drain stdout concurrently on a background thread so >64 KB login-shell output never deadlocks before exit.
            let outputBox = LockedDataBox()
            let readGroup = DispatchGroup()
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outputBox.set(pipe.fileHandleForReading.readDataToEndOfFile())
                readGroup.leave()
            }
            if sem.wait(timeout: .now() + 2.0) == .timedOut {
                proc.terminate()
            } else {
                _ = readGroup.wait(timeout: .now() + 0.5)
                let data = outputBox.get()
                if let str = String(data: data, encoding: .utf8),
                   let startRange = str.range(of: startMarker),
                   let endRange = str.range(of: endMarker, range: startRange.upperBound..<str.endIndex) {
                    let extractedPath = str[startRange.upperBound..<endRange.lowerBound]
                    candidates.append(contentsOf: extractedPath.split(separator: ":").map(String.init))
                }
            }
        } catch {
            // Fall through to standard paths
        }

        candidates.append(contentsOf: [
            "\(home)/.local/bin",
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "\(home)/.bun/bin",
            "\(home)/.cargo/bin",
            "\(home)/.npm-global/bin",
            "/usr/bin",
            "/bin"
        ])

        var seen = Set<String>()
        return candidates.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    nonisolated private static func findExecutable(named exe: String, in pathEntries: [String]) -> String? {
        let expanded = (exe as NSString).expandingTildeInPath
        if expanded.contains("/") {
            return FileManager.default.isExecutableFile(atPath: expanded) ? expanded : nil
        }
        for dir in pathEntries {
            let full = (dir as NSString).appendingPathComponent(exe)
            if FileManager.default.isExecutableFile(atPath: full) {
                return full
            }
        }
        return nil
    }

    nonisolated private static func probeAuthStatus(executablePath: String, args: [String], pathEntries: [String]) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executablePath)
        proc.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = pathEntries.joined(separator: ":")
        proc.environment = env
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = outPipe

        let sem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in sem.signal() }
        do {
            try proc.run()
            let outputBox = LockedDataBox()
            let readGroup = DispatchGroup()
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outputBox.set(outPipe.fileHandleForReading.readDataToEndOfFile())
                readGroup.leave()
            }
            if sem.wait(timeout: .now() + 1.5) == .timedOut {
                proc.terminate()
                // Treat timeout optimistically as ready if binary exists (avoid false negative offline)
                return true
            }
            _ = readGroup.wait(timeout: .now() + 0.5)
            if proc.terminationStatus == 0 {
                let output = String(data: outputBox.get(), encoding: .utf8)?.lowercased() ?? ""
                if output.contains("not logged in") || output.contains("unauthenticated") || output.contains("\"loggedin\":false") {
                    return false
                }
                return true
            }
            return false
        } catch {
            return false
        }
    }

    private final class LockedDataBox: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func set(_ d: Data) { lock.lock(); data = d; lock.unlock() }
        func get() -> Data { lock.lock(); defer { lock.unlock() }; return data }
    }
    #endif
}
