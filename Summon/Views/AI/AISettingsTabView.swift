import SwiftUI
import AppKit

/// Unified `Settings → AI & Agents` hub (`EXP07`, `ai-models-and-agent-settings.md`).
/// Surfaces Subscription CLI Agents (`#if DIRECT_DISTRIBUTION`), Keychain BYOK API Keys,
/// localhost Ollama models, Apple Intelligence availability, Custom CLI profiles, and Active Git Worktrees.
struct AISettingsTabView: View {
    let store: CanvasStore
    @State private var draftKeys: [BYOKProviderKind: String] = [:]
    @State private var ollamaURLInput: String = ""
    @State private var customOpenAIURLInput: String = ""
    @State private var newCustomName: String = ""
    @State private var newCustomExe: String = ""
    @State private var newCustomArgs: String = "-p {prompt}"
    @State private var worktreeDirs: [URL] = []
    @State private var statusBanner: String? = nil
    @State private var statusBannerIsError: Bool = false
    @State private var testingProvider: BYOKProviderKind? = nil
    @Environment(\.resolvedTheme) private var theme

    private var registry: AIAgentRegistry { store.aiAgentRegistry }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        SummonMonoEyebrow(text: "AI & Subscription Agents")
                        Text("AI Models & Providers")
                            .font(LumenFontRegistry.displayFont(size: 16, traits: theme.traits, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text("Configure once here — every AI Task and AI Quick Chat card shares this unified picker. API keys stay strictly in macOS Keychain.")
                            .font(LumenFontRegistry.uiFont(size: 12))
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        Task {
                            await registry.refreshAll(customProfiles: store.customCLIAgents)
                            worktreeDirs = await store.aiTaskManager.worktreeManager.listManagedWorktreeDirectories()
                        }
                    } label: {
                        Label(registry.isRefreshing ? "Scanning…" : "Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .disabled(registry.isRefreshing)
                }

                if let statusBanner {
                    HStack(spacing: 7) {
                        Image(systemName: statusBannerIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(statusBannerIsError ? .orange : .green)
                        Text(statusBanner)
                            .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                            .fill(statusBannerIsError ? Color.orange.opacity(0.10) : theme.subtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                            .strokeBorder((statusBannerIsError ? Color.orange : theme.iconAccent).opacity(0.42), lineWidth: 1)
                    )
                }

                // 1. Subscription CLI Agents
                SummonSectionCard(
                    eyebrow: "Subscription CLI Agents",
                    title: "Claude Code, Codex & Gemini CLI"
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(registry.detectedCLIAgents) { agent in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(badgeColor(for: agent.availability))
                                    .frame(width: 8, height: 8)
                                PlatformBrandLogoView(providerId: agent.id, size: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(agent.name)
                                            .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                            .foregroundStyle(theme.textPrimary)
                                        SummonTagPill(
                                            text: badgeLabel(for: agent.availability),
                                            tintColor: badgeColor(for: agent.availability)
                                        )
                                    }
                                    Text(agent.statusDetail)
                                        .font(LumenFontRegistry.uiFont(size: 11.5))
                                        .foregroundStyle(theme.textSecondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                #if DIRECT_DISTRIBUTION
                                if agent.availability == .signInNeeded {
                                    Button("Sign In…") {
                                        launchSignInInTerminal(command: agent.loginCommand)
                                    }
                                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                } else if agent.availability == .notInstalled && !agent.isCustom {
                                    Button("Copy Install") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(agent.installCommand, forType: .string)
                                        statusBanner = "Copied install command: \(agent.installCommand)"
                                    }
                                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                }
                                if agent.isCustom {
                                    Button("Remove", role: .destructive) {
                                        let customId = agent.id.replacingOccurrences(of: "agent:custom:", with: "")
                                        store.removeCustomCLIAgent(id: customId)
                                        statusBanner = "Removed custom CLI agent “\(agent.name)”."
                                        Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
                                    }
                                    .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                                }
                                #endif
                            }
                            if agent.id != registry.detectedCLIAgents.last?.id {
                                Divider().overlay(theme.border)
                            }
                        }

                        #if DIRECT_DISTRIBUTION
                        SummonAdvancedDisclosureWell(
                            title: "Add Custom CLI Agent (Local Only)",
                            subtitle: "Connect any local executable accepting {prompt}"
                        ) {
                            HStack(spacing: 8) {
                                TextField("Name (e.g. Aider)", text: $newCustomName)
                                    .textFieldStyle(.plain)
                                    .font(LumenFontRegistry.uiFont(size: 12))
                                    .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                TextField("Executable (e.g. aider)", text: $newCustomExe)
                                    .textFieldStyle(.plain)
                                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                                    .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                TextField("Args ({prompt})", text: $newCustomArgs)
                                    .textFieldStyle(.plain)
                                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                                    .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                    .onSubmit { addCustomCLIAgent() }
                                Button("Add") {
                                    addCustomCLIAgent()
                                }
                                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                .disabled(newCustomName.trimmingCharacters(in: .whitespaces).isEmpty || newCustomExe.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }
                        #endif
                    }
                }

                // 2. Direct API Key Providers (BYOK — Keychain Only)
                SummonSectionCard(
                    eyebrow: "API Key Providers (BYOK)",
                    title: "Stored in macOS Keychain Only"
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(BYOKProviderKind.allCases) { kind in
                            let configured = registry.configuredBYOKProviders.contains(kind.rawValue)
                            HStack(spacing: 8) {
                                PlatformBrandLogoView(providerId: kind.rawValue, size: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(kind.displayName)
                                            .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                            .foregroundStyle(theme.textPrimary)
                                        if configured {
                                            SummonTagPill(text: "Saved", icon: "checkmark", tintColor: .green)
                                        }
                                    }
                                    Text(kind.defaultModels.joined(separator: ", "))
                                        .font(LumenFontRegistry.monoFont(size: 10.5, weight: .regular))
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                SecureField(configured ? "•••••••• (replace key)" : "Paste API key…", text: Binding(
                                    get: { draftKeys[kind] ?? "" },
                                    set: { draftKeys[kind] = $0 }
                                ))
                                .textFieldStyle(.plain)
                                .font(LumenFontRegistry.uiFont(size: 12))
                                .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                .frame(width: 176)
                                .onSubmit { saveBYOKKey(kind) }

                                Button("Save") {
                                    saveBYOKKey(kind)
                                }
                                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                .disabled((draftKeys[kind] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                if configured {
                                    Button(testingProvider == kind ? "Testing…" : "Test") {
                                        runBYOKTest(kind)
                                    }
                                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                    .disabled(testingProvider != nil)

                                    Button("Remove", role: .destructive) {
                                        registry.removeAPIKey(for: kind)
                                        setBanner("Removed \(kind.displayName) key from Keychain.", isError: false)
                                    }
                                    .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                                }
                            }
                        }

                        Divider().overlay(theme.border)

                        HStack(spacing: 8) {
                            PlatformBrandLogoView(providerId: "openrouter", size: 16)
                            Text("OpenRouter / Custom Base URL")
                                .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                                .foregroundStyle(theme.textSecondary)
                            TextField("https://openrouter.ai/api/v1", text: $customOpenAIURLInput)
                                .textFieldStyle(.plain)
                                .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                                .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                .onSubmit { applyCustomOpenAIURL() }
                            Button("Apply") {
                                applyCustomOpenAIURL()
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                        }
                    }
                }

                // 3. On-Device Apple Intelligence & Local Ollama
                SummonSectionCard(
                    eyebrow: "Local & On-Device",
                    title: "Apple Intelligence & Ollama"
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            PlatformBrandLogoView(providerId: "apple:foundation", size: 20)
                            Text("Apple Intelligence (Foundation Models)")
                                .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            switch registry.appleIntelligenceStatus {
                            case .ready:
                                SummonTagPill(text: "Ready (On-Device)", icon: "checkmark", tintColor: .green)
                            case .unavailable(let reason):
                                Text(reason)
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(.orange)
                            case .hidden:
                                Text("Requires macOS 26+ on Apple Silicon")
                                    .font(LumenFontRegistry.uiFont(size: 11.5))
                                    .foregroundStyle(theme.textSecondary)
                            }
                        }

                        Divider().overlay(theme.border)

                        HStack(spacing: 8) {
                            PlatformBrandLogoView(providerId: "ollama:", size: 20)
                            Text("Ollama Server")
                                .font(LumenFontRegistry.uiFont(size: 12.5, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                            TextField("http://127.0.0.1:11434", text: $ollamaURLInput)
                                .textFieldStyle(.plain)
                                .font(LumenFontRegistry.monoFont(size: 11.5, weight: .regular))
                                .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                                .onSubmit { detectOllamaModels() }
                            Button(registry.isRefreshing ? "Scanning…" : "Detect Models") {
                                detectOllamaModels()
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            .disabled(registry.isRefreshing)
                        }
                        switch registry.ollamaProbeStatus {
                        case .connected(let models):
                            Text("Detected models: \(models.joined(separator: ", "))")
                                .font(LumenFontRegistry.monoFont(size: 11, weight: .medium))
                                .foregroundStyle(.green)
                        case .connectedNoModels:
                            Text("Ollama is running at \(registry.ollamaBaseURL), but no models are pulled yet. Run `ollama pull llama3.2` in Terminal.")
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(.orange)
                        case .unreachable(let reason):
                            Text(reason)
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                        case .notChecked:
                            Text("Click Detect Models to scan \(registry.ollamaBaseURL).")
                                .font(LumenFontRegistry.uiFont(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }

                // 4. Active Managed Git Worktrees (`OQ-AI-04`)
                #if DIRECT_DISTRIBUTION
                SummonSectionCard(
                    eyebrow: "Isolated Branches",
                    title: "Active Summon Git Worktrees"
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        if worktreeDirs.isEmpty {
                            Text("No active managed worktrees on disk.")
                                .font(LumenFontRegistry.uiFont(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        } else {
                            ForEach(worktreeDirs, id: \.path) { dir in
                                HStack {
                                    Image(systemName: "arrow.triangle.branch")
                                        .foregroundStyle(theme.iconAccent)
                                    Text(dir.lastPathComponent)
                                        .font(LumenFontRegistry.monoFont(size: 11.5, weight: .medium))
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                    Button("Reveal") {
                                        NSWorkspace.shared.activateFileViewerSelecting([dir])
                                    }
                                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                                    Button("Remove", role: .destructive) {
                                        Task {
                                            do {
                                                try await store.aiTaskManager.worktreeManager.removeManagedWorktreeDirectory(dir)
                                                worktreeDirs = await store.aiTaskManager.worktreeManager.listManagedWorktreeDirectories()
                                                statusBanner = "Removed worktree “\(dir.lastPathComponent)”."
                                            } catch {
                                                statusBanner = "Could not remove worktree: \(error.localizedDescription)"
                                            }
                                        }
                                    }
                                    .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                                }
                            }
                        }
                    }
                }
                #endif
            }
            .padding(.bottom, 10)
        }
        .onAppear {
            ollamaURLInput = registry.ollamaBaseURL
            customOpenAIURLInput = registry.customOpenAIBaseURL
            Task {
                await registry.refreshAll(customProfiles: store.customCLIAgents)
                worktreeDirs = await store.aiTaskManager.worktreeManager.listManagedWorktreeDirectories()
            }
        }
    }

    private func badgeColor(for availability: CLIAgentAvailability) -> Color {
        switch availability {
        case .ready: return .green
        case .signInNeeded: return .orange
        case .notInstalled: return .secondary
        case .directEditionRequired: return .blue
        }
    }

    private func badgeLabel(for availability: CLIAgentAvailability) -> String {
        switch availability {
        case .ready: return "Ready"
        case .signInNeeded: return "Sign-In Needed"
        case .notInstalled: return "Not Installed"
        case .directEditionRequired: return "Summon Direct"
        }
    }

    private func addCustomCLIAgent() {
        let name = newCustomName.trimmingCharacters(in: .whitespacesAndNewlines)
        let exe = newCustomExe.trimmingCharacters(in: .whitespacesAndNewlines)
        let args = newCustomArgs
            .split(separator: " ")
            .map(String.init)
        guard !name.isEmpty, !exe.isEmpty else { return }
        let profile = CustomCLIAgentProfile(
            id: UUID().uuidString.lowercased(),
            name: name,
            executable: exe,
            interactiveArgs: [],
            headlessTemplateArgs: args.isEmpty ? ["-p", "{prompt}"] : args
        )
        store.addCustomCLIAgent(profile)
        newCustomName = ""
        newCustomExe = ""
        Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
    }

    private func setBanner(_ message: String, isError: Bool) {
        statusBanner = message
        statusBannerIsError = isError
    }

    private func saveBYOKKey(_ kind: BYOKProviderKind) {
        let val = (draftKeys[kind] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !val.isEmpty else { return }
        if registry.saveAPIKey(val, for: kind) {
            draftKeys[kind] = ""
            setBanner("Saved \(kind.displayName) API key in macOS Keychain.", isError: false)
        } else {
            setBanner("Could not save \(kind.displayName) key to macOS Keychain. Check Keychain access permissions.", isError: true)
        }
    }

    private func runBYOKTest(_ kind: BYOKProviderKind) {
        guard testingProvider == nil else { return }
        testingProvider = kind
        Task {
            let result = await registry.testBYOKConnection(for: kind)
            testingProvider = nil
            switch result {
            case .success(let message):
                setBanner(message, isError: false)
            case .failure(let error):
                setBanner(error.localizedDescription, isError: true)
            }
        }
    }

    private func applyCustomOpenAIURL() {
        switch registry.updateCustomOpenAIBaseURL(customOpenAIURLInput) {
        case .success(let normalized):
            customOpenAIURLInput = normalized
            setBanner("Updated custom OpenAI-compatible base URL to \(normalized).", isError: false)
        case .failure(let error):
            setBanner(error.localizedDescription, isError: true)
        }
    }

    private func detectOllamaModels() {
        switch registry.updateOllamaBaseURL(ollamaURLInput) {
        case .success(let normalized):
            ollamaURLInput = normalized
            Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
        case .failure(let error):
            setBanner(error.localizedDescription, isError: true)
        }
    }

    #if DIRECT_DISTRIBUTION
    /// Opens an interactive Terminal window via a temporary executable `.command` file (no AppleEvents/osascript
    /// entitlement required under Hardened Runtime). Falls back to copying the command if Terminal launch fails.
    private func launchSignInInTerminal(command: String) {
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("summon-cli-login-\(UUID().uuidString.prefix(8)).command")
        let scriptBody = """
        #!/bin/zsh -l
        clear
        echo "Summon — Running: \(command)"
        echo ""
        \(command)
        echo ""
        echo "You can close this window and click Refresh in Summon Settings."
        rm -f "$0"
        """
        do {
            try scriptBody.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
            if NSWorkspace.shared.open(scriptURL) {
                setBanner("Opened Terminal to complete `\(command)`. Click Refresh when signed in.", isError: false)
            } else {
                try? FileManager.default.removeItem(at: scriptURL)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                setBanner("Could not open Terminal automatically. Copied `\(command)` to clipboard.", isError: true)
            }
        } catch {
            try? FileManager.default.removeItem(at: scriptURL)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            setBanner("Could not launch Terminal (\(error.localizedDescription)). Copied `\(command)` to clipboard.", isError: true)
        }
    }
    #endif
}
