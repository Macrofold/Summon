import SwiftUI

/// Multi-agent HUD activity pill.
/// Stays completely invisible when all AI cards are idle; appears calmly in the top HUD bar whenever
/// 1+ AI tasks/chats across any profile are running, waiting for tool approval, or have unread output.
struct ActiveAIRunsHudPill: View {
    let store: CanvasStore

    @State private var isPopoverOpen: Bool = false
    @Environment(\.resolvedTheme) private var theme

    private struct ActiveRunItem: Identifiable {
        let card: Card
        let state: AITaskRunState
        let profileName: String
        var id: UUID { card.id }

        var sortPriority: Int {
            switch state.status {
            case .needsInput: return 0
            case .running: return 1
            case .completed where state.hasUnreadResult: return 2
            case .failed where state.hasUnreadResult: return 3
            default: return 4
            }
        }
    }

    private var activeItems: [ActiveRunItem] {
        var items: [ActiveRunItem] = []
        let states = store.aiTaskManager.statesByCardId
        guard !states.isEmpty else { return [] }

        for (cardId, state) in states {
            let isRelevant = state.status == .running
                || state.status == .needsInput
                || (state.hasUnreadResult && (state.status == .completed || state.status == .failed))
            guard isRelevant, let card = store.card(by: cardId) else { continue }
            let profName = store.profiles.first(where: { $0.id == card.profileId })?.name ?? "Profile"
            items.append(ActiveRunItem(card: card, state: state, profileName: profName))
        }
        return items.sorted {
            if $0.sortPriority != $1.sortPriority { return $0.sortPriority < $1.sortPriority }
            return $0.card.title.localizedCaseInsensitiveCompare($1.card.title) == .orderedAscending
        }
    }

    var body: some View {
        let items = activeItems
        if !items.isEmpty {
            let needsInputCount = items.filter { $0.state.status == .needsInput }.count
            let runningCount = items.filter { $0.state.status == .running }.count
            let failedCount = items.filter { $0.state.hasUnreadResult && $0.state.status == .failed }.count
            let readyCount = items.filter { $0.state.hasUnreadResult && $0.state.status == .completed }.count

            let pillColor: Color = {
                if needsInputCount > 0 { return .orange }
                if runningCount > 0 { return theme.iconAccent }
                if failedCount > 0 && readyCount == 0 { return .red }
                return .green
            }()

            let pillLabel: String = {
                if needsInputCount > 0 {
                    return "\(needsInputCount) approval"
                }
                if runningCount > 0 {
                    return "\(runningCount) AI running"
                }
                if failedCount > 0 && readyCount == 0 {
                    return "\(failedCount) AI failed"
                }
                if failedCount > 0 {
                    return "\(readyCount) ready · \(failedCount) failed"
                }
                return "\(readyCount) AI ready"
            }()

            let controlShape = RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)

            Button {
                isPopoverOpen.toggle()
            } label: {
                HStack(spacing: 5) {
                    if runningCount > 0 && needsInputCount == 0 {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.72)
                            .frame(width: 11, height: 11)
                    } else {
                        Circle()
                            .fill(pillColor)
                            .frame(width: 7, height: 7)
                    }
                    Text(pillLabel)
                        .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                        .foregroundStyle(pillColor)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8.5)
                .frame(height: 33)
                .background(controlShape.fill(pillColor.opacity(theme.isDark ? 0.16 : 0.10)))
                .overlay(controlShape.strokeBorder(pillColor.opacity(0.35), lineWidth: 1))
                .contentShape(controlShape)
            }
            .buttonStyle(.plain)
            .summonTooltip("Active AI Runs", subtitle: "Supervise running agents, approve requests, or open finished results")
            .popover(isPresented: $isPopoverOpen, arrowEdge: .bottom) {
                runsPopover(items: items)
                    .applyAppTheme(store: store)
            }
        }
    }

    @ViewBuilder
    private func runsPopover(items: [ActiveRunItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.iconAccent)
                Text("Active AI Sessions")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text("\(items.count)")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(theme.subtleFill))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            Divider().opacity(0.45)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            statusIcon(for: item.state)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.card.title.isEmpty ? "Untitled AI Card" : item.card.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                HStack(spacing: 5) {
                                    Text(statusText(for: item.state))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(item.state.status == .needsInput ? .orange : theme.textSecondary)
                                        .lineLimit(1)
                                    if item.card.profileId != store.activeProfileId {
                                        Text("· \(item.profileName)")
                                            .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                            .foregroundStyle(theme.textTertiary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            Spacer(minLength: 4)
                            if item.state.status == .running || item.state.status == .needsInput {
                                Button("Stop") {
                                    store.aiTaskManager.stopRun(cardId: item.card.id)
                                }
                                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                            }
                            Button("Open") {
                                isPopoverOpen = false
                                if item.card.profileId != store.activeProfileId {
                                    store.switchProfile(to: item.card.profileId)
                                }
                                store.aiTaskManager.openResultWindow(for: item.card.id)
                                store.focusSurface(.aiTaskWindow(item.card.id))
                            }
                            .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(theme.subtleFill.opacity(0.6))
                        )
                    }
                }
                .padding(10)
            }
            .frame(maxHeight: 280)
        }
        .frame(width: 340)
        .background(theme.panelSurface)
    }

    @ViewBuilder
    private func statusIcon(for state: AITaskRunState) -> some View {
        switch state.status {
        case .needsInput:
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.orange)
        case .running:
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.8)
                .frame(width: 14, height: 14)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.red)
        case .idle:
            Image(systemName: "sparkles")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func statusText(for state: AITaskRunState) -> String {
        switch state.status {
        case .needsInput:
            if let req = state.pendingApprovals.first {
                return "Needs approval: \(req.toolName)"
            }
            return "Needs input"
        case .running:
            return state.statusSubtitle.isEmpty ? "Running…" : state.statusSubtitle
        case .completed:
            return "Finished — unread result"
        case .failed:
            return state.errorMessage ?? "Failed"
        case .idle:
            return "Idle"
        }
    }
}
