import SwiftUI
import AppKit

/// Visual style of the trigger button for `AIAgentModelPickerView`.
enum AIAgentModelPickerTriggerStyle {
    /// Full-width Lumen form control used inside `New AI Task`, `New AI Chat`, and the Card Editor.
    case formField
    /// Compact capsule pill used inside the live AI Chat / Task floating window composer bar.
    case compactPill
}

/// Filter segment inside the `AIAgentModelPickerView` popover so users can immediately narrow
/// down to ready-to-use agents/models or browse a specific category.
private enum AIAgentPickerFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case ready = "Ready"
    case agents = "Agents"
    case local = "Local"
    case byok = "API Keys"

    var id: String { rawValue }
}

/// One grouped provider card inside the AI picker popover (e.g., `Claude Code` with its
/// `[Default] [sonnet] [opus] [haiku]` chips, instead of 30 repetitive flat menu rows).
private struct AIAgentProviderGroupCard: Identifiable {
    let id: String
    let providerId: String
    let providerName: String
    let category: AIProviderCategory
    let isReady: Bool
    let statusBadge: String
    let statusDetail: String?
    let capabilityTags: [String]
    let options: [AIProviderOption]
}

/// Searchable, brand-logo, Lumen-styled Agent & Model Picker Popover.
/// Replaces the 30+ item raw native menu across New AI Task, New AI Chat, Card Editor, and
/// the floating AI window's live switcher with grouped provider cards, inline model chips,
/// live readiness indicators, and 1-click access to `Settings → AI & Agents`.
struct AIAgentModelPickerView: View {
    let cardType: CardType
    let selectedProviderId: String
    let selectedModelId: String
    let store: CanvasStore
    var triggerStyle: AIAgentModelPickerTriggerStyle = .formField
    var isDisabled: Bool = false
    let onSelect: (_ providerId: String, _ modelId: String) -> Void

    @State private var isPresented: Bool = false
    @State private var searchQuery: String = ""
    @State private var customModelDraft: String = ""
    @State private var activeFilter: AIAgentPickerFilter = .all
    @State private var isHoveringTrigger: Bool = false
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var canonicalSelectedProvider: String {
        canonicalizeAIProviderId(selectedProviderId)
    }

    private var allGroupedOptions: [(category: AIProviderCategory, options: [AIProviderOption])] {
        store.aiAgentRegistry.groupedOptions(for: cardType)
    }

    private var selectedOption: AIProviderOption? {
        allGroupedOptions
            .flatMap(\.options)
            .first {
                canonicalizeAIProviderId($0.providerId) == canonicalSelectedProvider
                    && $0.modelId == selectedModelId
            }
    }

    private var currentDisplayLabel: String {
        formatAIProviderDisplayName(
            providerId: selectedProviderId,
            modelId: selectedModelId,
            registry: store.aiAgentRegistry
        )
    }

    private var currentIsReady: Bool {
        if let opt = selectedOption { return opt.isReady }
        return store.aiAgentRegistry.availabilityBanner(for: canonicalSelectedProvider) == nil
    }

    var body: some View {
        Button {
            guard !isDisabled else { return }
            isPresented.toggle()
        } label: {
            triggerContent
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            isHoveringTrigger = hovering
        }
        .summonTooltip(
            triggerStyle == .compactPill ? "Switch AI agent or model" : "Choose AI agent or model",
            subtitle: currentIsReady ? "Ready to run" : "Setup needed in Settings → AI & Agents"
        )
        .popover(isPresented: $isPresented, arrowEdge: triggerStyle == .compactPill ? .top : .bottom) {
            pickerPopoverContent
        }
    }

    // MARK: - Trigger Chrome

    @ViewBuilder
    private var triggerContent: some View {
        switch triggerStyle {
        case .formField:
            HStack(spacing: 8) {
                PlatformBrandLogoView(providerId: selectedProviderId, size: 17)

                VStack(alignment: .leading, spacing: 1) {
                    Text(currentDisplayLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if !currentIsReady {
                        Text("Setup needed")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.orange)
                    }
                }

                Spacer(minLength: 4)

                Circle()
                    .fill(currentIsReady ? Color.green : Color.orange)
                    .frame(width: 6.5, height: 6.5)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .fill(theme.inputBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .strokeBorder(
                        isPresented
                            ? theme.accent.opacity(0.75)
                            : (isHoveringTrigger ? theme.textSecondary.opacity(0.32) : theme.border),
                        lineWidth: isPresented ? 1.2 : 0.9
                    )
            )

        case .compactPill:
            HStack(spacing: 5) {
                PlatformBrandLogoView(providerId: selectedProviderId, size: 13)
                Text(currentDisplayLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                if !currentIsReady {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 5.5, height: 5.5)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isPresented ? theme.accent.opacity(0.14) : theme.subtleFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isPresented ? theme.accent.opacity(0.6) : theme.border.opacity(0.55),
                        lineWidth: 0.8
                    )
            )
        }
    }

    // MARK: - Popover Content

    private var pickerPopoverContent: some View {
        let sections = filteredProviderSections()
        let readyCount = allGroupedOptions.flatMap(\.options).filter(\.isReady).count

        return VStack(spacing: 0) {
            // 1. Search + Quick Filter Bar
            VStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textTertiary)
                    TextField("Search agents, providers, or models…", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.textPrimary)
                        .focused($isSearchFocused)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                        .fill(theme.inputBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 0.9)
                )

                // Category filter chips
                HStack(spacing: 5) {
                    ForEach(AIAgentPickerFilter.allCases) { filter in
                        let isSelected = activeFilter == filter
                        let label: String = filter == .ready && readyCount > 0
                            ? "Ready (\(readyCount))"
                            : filter.rawValue
                        Button {
                            activeFilter = filter
                        } label: {
                            Text(label)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? theme.accentText : theme.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? theme.accent : theme.subtleFill)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider().opacity(0.45)

            // 2. Scrollable Grouped Provider Cards
            ScrollView(.vertical, showsIndicators: true) {
                if sections.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: activeFilter == .ready ? "key.fill" : "magnifyingglass")
                            .font(.system(size: 20))
                            .foregroundStyle(theme.textTertiary)
                        Text(activeFilter == .ready ? "No ready agents or API keys yet" : "No matching agents or models")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text(
                            activeFilter == .ready
                                ? "Install a CLI agent, start Ollama, or add an API key in Settings → AI & Agents."
                                : "Try another search term or switch back to All."
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)

                        if activeFilter != .all || !searchQuery.isEmpty {
                            Button("Show All Models") {
                                searchQuery = ""
                                activeFilter = .all
                            }
                            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .padding(.horizontal, 16)
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(sections, id: \.category) { section in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 6) {
                                    Text(section.category.displayTitle.uppercased())
                                        .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                        .tracking(0.6)
                                        .foregroundStyle(theme.textTertiary)
                                    Spacer()
                                }
                                .padding(.horizontal, 2)

                                ForEach(section.providers) { provider in
                                    providerCard(provider)
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }
            .frame(maxHeight: 356)

            Divider().opacity(0.45)

            // 2.5 Custom Model ID entry for the currently selected provider (any snapshot, OpenRouter slug, or local model)
            if canonicalSelectedProvider != "apple:foundation" {
                let activeProviderTitle = formatAIProviderDisplayName(
                    providerId: canonicalSelectedProvider,
                    modelId: "default",
                    registry: store.aiAgentRegistry
                )
                HStack(spacing: 6) {
                    TextField("Custom model ID for \(activeProviderTitle)…", text: $customModelDraft)
                        .textFieldStyle(.plain)
                        .font(LumenFontRegistry.monoFont(size: 11, weight: .regular))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.inputBackground))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.border, lineWidth: 0.8))
                        .onSubmit {
                            let trimmed = customModelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            onSelect(canonicalSelectedProvider, trimmed)
                            customModelDraft = ""
                            isPresented = false
                        }
                    Button("Use") {
                        let trimmed = customModelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onSelect(canonicalSelectedProvider, trimmed)
                        customModelDraft = ""
                        isPresented = false
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .disabled(customModelDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)

                Divider().opacity(0.45)
            }

            // 3. Footer: Direct link to Settings → AI & Agents + Refresh
            HStack(spacing: 8) {
                Button {
                    isPresented = false
                    store.requestedSettingsTab = .ai
                    store.onOpenSettings?(.ai)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Configure Agents & API Keys…")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(theme.iconAccent)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    Task {
                        await store.aiAgentRegistry.refreshAll(customProfiles: store.customCLIAgents)
                    }
                } label: {
                    HStack(spacing: 4) {
                        if store.aiAgentRegistry.isRefreshing {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        Text(store.aiAgentRegistry.isRefreshing ? "Checking…" : "Refresh")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .disabled(store.aiAgentRegistry.isRefreshing)
                .summonTooltip("Re-scan local CLI agents, Ollama, and API keys")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 448)
        .background(theme.panelSurface)
        .onAppear {
            searchQuery = ""
            DispatchQueue.main.async {
                isSearchFocused = true
            }
            let registry = store.aiAgentRegistry
            let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
            if stale && !registry.isRefreshing {
                Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
            }
        }
        .onExitCommand {
            isPresented = false
        }
    }

    @ViewBuilder
    private func providerCard(_ provider: AIAgentProviderGroupCard) -> some View {
        let isProviderSelected = canonicalizeAIProviderId(provider.providerId) == canonicalSelectedProvider

        VStack(alignment: .leading, spacing: 7) {
            // Provider Header Row
            HStack(spacing: 8) {
                PlatformBrandLogoView(providerId: provider.providerId, size: 18)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 6) {
                        Text(provider.providerName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)

                        ForEach(provider.capabilityTags, id: \.self) { tag in
                            Text(tag)
                                .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                                .foregroundStyle(theme.textTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(theme.subtleFill)
                                )
                        }
                    }

                    if !provider.isReady, let detail = provider.statusDetail {
                        Text(detail)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 6)

                // Readiness Status Pill
                HStack(spacing: 4) {
                    Circle()
                        .fill(provider.isReady ? Color.green : Color.orange)
                        .frame(width: 5.5, height: 5.5)
                    Text(provider.statusBadge)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(provider.isReady ? Color.green : Color.orange)
                }
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(
                    Capsule()
                        .fill((provider.isReady ? Color.green : Color.orange).opacity(theme.isDark ? 0.16 : 0.11))
                )
            }

            // Inline Model Chips
            FlowWrapLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(provider.options) { opt in
                    let isSelected = canonicalizeAIProviderId(opt.providerId) == canonicalSelectedProvider
                        && opt.modelId == selectedModelId
                    let chipLabel = shortModelChipLabel(for: opt)

                    Button {
                        onSelect(opt.providerId, opt.modelId)
                        isPresented = false
                    } label: {
                        HStack(spacing: 4) {
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            Text(chipLabel)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(
                            isSelected
                                ? theme.accentText
                                : (provider.isReady ? theme.textPrimary : theme.textSecondary)
                        )
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                .fill(
                                    isSelected
                                        ? theme.accent
                                        : (provider.isReady ? theme.subtleFill : theme.subtleFill.opacity(0.55))
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.clear : theme.border.opacity(provider.isReady ? 0.8 : 0.45),
                                    lineWidth: 0.75
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                .fill(isProviderSelected ? theme.accent.opacity(theme.isDark ? 0.10 : 0.06) : theme.subtleFill.opacity(0.42))
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                .strokeBorder(
                    isProviderSelected ? theme.accent.opacity(0.55) : theme.border.opacity(0.75),
                    lineWidth: isProviderSelected ? 1.1 : 0.8
                )
        )
    }

    // MARK: - Grouping & Filtering

    private func filteredProviderSections() -> [(category: AIProviderCategory, providers: [AIAgentProviderGroupCard])] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let registry = store.aiAgentRegistry
        var result: [(AIProviderCategory, [AIAgentProviderGroupCard])] = []

        for group in allGroupedOptions {
            switch activeFilter {
            case .agents where group.category != .cliAgent: continue
            case .local where group.category != .localAndOnDevice: continue
            case .byok where group.category != .byokApi: continue
            default: break
            }

            // Preserve original provider ordering while grouping model options per providerId.
            var orderedProviderIds: [String] = []
            var optionsByProvider: [String: [AIProviderOption]] = [:]
            for opt in group.options {
                if activeFilter == .ready && !opt.isReady { continue }
                if optionsByProvider[opt.providerId] == nil {
                    orderedProviderIds.append(opt.providerId)
                }
                optionsByProvider[opt.providerId, default: []].append(opt)
            }

            var cards: [AIAgentProviderGroupCard] = []
            for pid in orderedProviderIds {
                guard let allOpts = optionsByProvider[pid], let first = allOpts.first else { continue }
                let providerName = friendlyProviderName(for: pid, registry: registry)
                let matchingOpts: [AIProviderOption]
                if query.isEmpty {
                    matchingOpts = allOpts
                } else {
                    let providerMatches = providerName.lowercased().contains(query) || pid.lowercased().contains(query)
                    if providerMatches {
                        matchingOpts = allOpts
                    } else {
                        matchingOpts = allOpts.filter {
                            $0.modelId.lowercased().contains(query) || $0.displayName.lowercased().contains(query)
                        }
                    }
                }
                guard !matchingOpts.isEmpty else { continue }

                let (badge, detail) = readinessSummary(for: pid, option: first, registry: registry)
                let tags = capabilityBadges(for: pid, category: group.category)
                cards.append(
                    AIAgentProviderGroupCard(
                        id: pid,
                        providerId: pid,
                        providerName: providerName,
                        category: group.category,
                        isReady: first.isReady,
                        statusBadge: badge,
                        statusDetail: detail,
                        capabilityTags: tags,
                        options: matchingOpts
                    )
                )
            }

            if !cards.isEmpty {
                result.append((group.category, cards))
            }
        }

        return result
    }

    private func shortModelChipLabel(for option: AIProviderOption) -> String {
        if option.providerId == "apple:foundation" {
            return "On-Device"
        }
        if option.modelId == "default" || option.modelId.isEmpty {
            return "Default"
        }
        return option.modelId
    }

    private func friendlyProviderName(for providerId: String, registry: AIAgentRegistry) -> String {
        let canonical = canonicalizeAIProviderId(providerId)
        if let detected = registry.detectedCLIAgents.first(where: { $0.id == canonical }) {
            return detected.name
        }
        if canonical == "apple:foundation" { return "Apple Intelligence" }
        if canonical.hasPrefix("ollama:") { return "Ollama (Local)" }
        if let byok = BYOKProviderKind(rawValue: canonical) { return byok.displayName }
        return formatAIProviderDisplayName(providerId: providerId, modelId: "default", registry: registry)
    }

    private func readinessSummary(
        for providerId: String,
        option: AIProviderOption,
        registry: AIAgentRegistry
    ) -> (badge: String, detail: String?) {
        if option.isReady {
            return ("Ready", nil)
        }
        let canonical = canonicalizeAIProviderId(providerId)
        if let agent = registry.detectedCLIAgents.first(where: { $0.id == canonical }) {
            switch agent.availability {
            case .ready: return ("Ready", nil)
            case .signInNeeded: return ("Sign in", "Sign in via Settings → AI & Agents")
            case .notInstalled: return ("Not installed", "Install `\(agent.executableName)` or configure in Settings")
            case .directEditionRequired: return ("Direct only", "CLI agents require Summon Direct")
            }
        }
        if canonical.hasPrefix("byok:") {
            return ("API key", option.unavailableReason ?? "Add API key in Settings → AI & Agents")
        }
        return ("Setup", option.unavailableReason)
    }

    private func capabilityBadges(for providerId: String, category: AIProviderCategory) -> [String] {
        let cap = AIProviderCapability.forProvider(providerId)
        var tags: [String] = []
        if cap.supportsWorktrees { tags.append("Worktrees") }
        if !cap.supportedEffortLevels.isEmpty { tags.append("Reasoning") }
        if providerId == "apple:foundation" { tags.append("Private") }
        if providerId.hasPrefix("ollama:") { tags.append("Local") }
        if cap.defaultContextWindowTokens >= 1_000_000 { tags.append("1M ctx") }
        if tags.isEmpty && category == .byokApi { tags.append("Direct API") }
        return Array(tags.prefix(2))
    }
}
