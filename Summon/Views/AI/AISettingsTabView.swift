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

    private var registry: AIAgentRegistry { store.aiAgentRegistry }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI Models & Subscription Agents")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Configure once here — every AI Task and AI Quick Chat card shares this unified picker. API keys stay strictly in macOS Keychain (never synced or exported).")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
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
                    .disabled(registry.isRefreshing)
                }

                if let statusBanner {
                    Text(statusBanner)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
                }

                // 1. Subscription CLI Agents
                GroupBox("1. Subscription CLI Agents (Claude Code, Codex, Gemini CLI)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(registry.detectedCLIAgents) { agent in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(badgeColor(for: agent.availability))
                                    .frame(width: 9, height: 9)
                                PlatformBrandLogoView(providerId: agent.id, size: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(agent.name)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(badgeLabel(for: agent.availability))
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(badgeColor(for: agent.availability))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(badgeColor(for: agent.availability).opacity(0.14)))
                                    }
                                    Text(agent.statusDetail)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                #if DIRECT_DISTRIBUTION
                                if agent.availability == .signInNeeded {
                                    Button("Sign In…") {
                                        launchSignInInTerminal(command: agent.loginCommand)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                } else if agent.availability == .notInstalled && !agent.isCustom {
                                    Button("Copy Install") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(agent.installCommand, forType: .string)
                                        statusBanner = "Copied install command: \(agent.installCommand)"
                                    }
                                    .controlSize(.small)
                                }
                                if agent.isCustom {
                                    Button("Remove", role: .destructive) {
                                        let customId = agent.id.replacingOccurrences(of: "agent:custom:", with: "")
                                        store.removeCustomCLIAgent(id: customId)
                                        statusBanner = "Removed custom CLI agent “\(agent.name)”."
                                        Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
                                    }
                                    .controlSize(.small)
                                }
                                #endif
                            }
                            if agent.id != registry.detectedCLIAgents.last?.id {
                                Divider().opacity(0.35)
                            }
                        }

                        #if DIRECT_DISTRIBUTION
                        Divider().opacity(0.45)
                        Text("Add Custom CLI Agent (Local Only)")
                            .font(.system(size: 12, weight: .semibold))
                        HStack(spacing: 8) {
                            TextField("Name (e.g. Aider)", text: $newCustomName)
                                .textFieldStyle(.roundedBorder)
                            TextField("Executable (e.g. aider)", text: $newCustomExe)
                                .textFieldStyle(.roundedBorder)
                            TextField("Headless args ({prompt})", text: $newCustomArgs)
                                .textFieldStyle(.roundedBorder)
                            Button("Add") {
                                addCustomCLIAgent()
                            }
                            .disabled(newCustomName.trimmingCharacters(in: .whitespaces).isEmpty || newCustomExe.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        #endif
                    }
                    .padding(8)
                }

                // 2. Direct API Key Providers (BYOK — Keychain Only)
                GroupBox("2. API Key Providers (BYOK — Stored in macOS Keychain Only)") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(BYOKProviderKind.allCases) { kind in
                            let configured = registry.configuredBYOKProviders.contains(kind.rawValue)
                            HStack(spacing: 8) {
                                PlatformBrandLogoView(providerId: kind.rawValue, size: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(kind.displayName)
                                            .font(.system(size: 13, weight: .semibold))
                                        if configured {
                                            Label("Key Saved", systemImage: "checkmark.seal.fill")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.green)
                                        }
                                    }
                                    Text(kind.defaultModels.joined(separator: ", "))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                SecureField(configured ? "•••••••• (replace key)" : "Paste API key…", text: Binding(
                                    get: { draftKeys[kind] ?? "" },
                                    set: { draftKeys[kind] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 200)

                                Button("Save") {
                                    let val = draftKeys[kind] ?? ""
                                    if registry.saveAPIKey(val, for: kind) {
                                        draftKeys[kind] = ""
                                        statusBanner = "Saved \(kind.displayName) API key in macOS Keychain."
                                    } else {
                                        statusBanner = "Could not save \(kind.displayName) key to macOS Keychain. Check Keychain access permissions."
                                    }
                                }
                                .disabled((draftKeys[kind] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                if configured {
                                    Button("Remove", role: .destructive) {
                                        registry.removeAPIKey(for: kind)
                                        statusBanner = "Removed \(kind.displayName) key from Keychain."
                                    }
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            PlatformBrandLogoView(providerId: "openrouter", size: 16)
                            Text("OpenRouter / Custom Base URL:")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            TextField("https://openrouter.ai/api/v1", text: $customOpenAIURLInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Apply") {
                                registry.updateCustomOpenAIBaseURL(customOpenAIURLInput)
                                statusBanner = "Updated custom OpenAI-compatible base URL."
                            }
                        }
                    }
                    .padding(8)
                }

                // 3. On-Device Apple Intelligence & Local Ollama
                GroupBox("3. Local Model Servers & On-Device Apple Intelligence") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            PlatformBrandLogoView(providerId: "apple:foundation", size: 20)
                            Text("Apple Intelligence (Foundation Models)")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            switch registry.appleIntelligenceStatus {
                            case .ready:
                                Label("Ready (On-Device)", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.green)
                            case .unavailable(let reason):
                                Text(reason)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.orange)
                            case .hidden:
                                Text("Requires macOS 26+ on Apple Silicon")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Divider().opacity(0.35)

                        HStack(spacing: 8) {
                            PlatformBrandLogoView(providerId: "ollama:", size: 20)
                            Text("Ollama Server:")
                                .font(.system(size: 12.5, weight: .semibold))
                            TextField("http://127.0.0.1:11434", text: $ollamaURLInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Detect Models") {
                                registry.updateOllamaBaseURL(ollamaURLInput)
                                Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
                            }
                        }
                        if registry.ollamaModels.isEmpty {
                            Text("No local Ollama models detected at \(registry.ollamaBaseURL).")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Detected models: \(registry.ollamaModels.joined(separator: ", "))")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(8)
                }

                // 4. Active Managed Git Worktrees (`OQ-AI-04`)
                #if DIRECT_DISTRIBUTION
                GroupBox("4. Active Summon Git Worktrees") {
                    VStack(alignment: .leading, spacing: 8) {
                        if worktreeDirs.isEmpty {
                            Text("No active managed worktrees on disk.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(worktreeDirs, id: \.path) { dir in
                                HStack {
                                    Image(systemName: "arrow.triangle.branch")
                                        .foregroundStyle(.secondary)
                                    Text(dir.lastPathComponent)
                                        .font(.system(size: 12, design: .monospaced))
                                    Spacer()
                                    Button("Reveal") {
                                        NSWorkspace.shared.activateFileViewerSelecting([dir])
                                    }
                                    .controlSize(.small)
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
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                    .padding(8)
                }
                #endif
            }
            .padding(16)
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
                statusBanner = "Opened Terminal to complete `\(command)`. Click Refresh when signed in."
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                statusBanner = "Could not open Terminal automatically. Copied `\(command)` to clipboard."
            }
        } catch {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            statusBanner = "Could not launch Terminal (\(error.localizedDescription)). Copied `\(command)` to clipboard."
        }
    }
    #endif
}
