import SwiftUI

/// Workspace History & 30-Day Recently Deleted (Trash) modal (`560 × 440 pt`) implementing
/// `docs/projects/personal-cloud-sync-ui-design.md` §4.2.
struct WorkspaceTrashModalView: View {
    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    let profileId: UUID
    let store: CanvasStore
    let onDismiss: () -> Void

    private enum Tab: Hashable {
        case trash
        case activity
    }

    @Environment(\.resolvedTheme) private var theme
    @State private var activeTab: Tab = .trash
    @State private var trashItems: [TrashItemRecord] = []
    @State private var activities: [WorkspaceActivityRecord] = []
    @State private var isConfirmingEmptyTrash: Bool = false
    @State private var confirmingDeleteItemId: UUID? = nil
    @State private var reloadTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("History & Trash")
                    .font(LumenFontRegistry.displayFont(size: 15.5, traits: theme.traits, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)

                Spacer()

                SummonSegmentedControl(
                    options: [Tab.trash, Tab.activity],
                    selection: $activeTab,
                    label: { $0 == .trash ? "Recently Deleted" : "Activity Log" },
                    compact: true
                )
                .frame(width: 248)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SummonGhostIconButtonStyle(size: 26))
                .accessibilityLabel("Close History and Trash")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider().overlay(theme.border)

            if activeTab == .trash {
                trashTabContent
            } else {
                activityTabContent
            }
        }
        .frame(width: 560, height: 440)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22, isFocused: true)
        .onAppear { reload() }
        .onDisappear { reloadTask?.cancel() }
        .alert("Empty Recently Deleted?", isPresented: $isConfirmingEmptyTrash) {
            Button("Empty Trash", role: .destructive) {
                store.emptyWorkspaceTrash(items: trashItems)
                reload()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Permanently removes all deleted items shown here and frees cloud storage quota immediately.")
        }
    }

    private var trashTabContent: some View {
        let deletedCards = trashItems.filter { $0.itemType == .card }
        let deletedProfiles = trashItems.filter { $0.itemType == .profile }

        return VStack(spacing: 0) {
            HStack {
                Text("Deleted items are retained for 30 days with original @ reference links intact.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                if !trashItems.isEmpty {
                    Button("Empty Trash…", role: .destructive) {
                        isConfirmingEmptyTrash = true
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)

            Divider().opacity(0.4)

            if trashItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "trash")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(theme.textTertiary)
                    Text("Trash is empty")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(deletedCards) { item in
                            trashRow(item)
                        }
                        if !deletedProfiles.isEmpty {
                            Text("DELETED WORKSPACES")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(theme.textTertiary)
                                .padding(.top, 8)
                            ForEach(deletedProfiles) { item in
                                trashRow(item)
                            }
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    private func trashRow(_ item: TrashItemRecord) -> some View {
        let itemLabel = item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (item.cardType?.displayName ?? "Card")
            : item.title
        return HStack(spacing: 10) {
            Image(systemName: item.cardType?.badgeIconName ?? "square.stack.3d.up")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(itemLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text("Deleted by \(item.deletedByDevice) · \(item.daysRemaining) \(item.daysRemaining == 1 ? "day" : "days") left")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer()

            Button("Restore") {
                confirmingDeleteItemId = nil
                let restored = store.restoreTrashItem(item)
                if restored {
                    store.showToast("Restored \"\(itemLabel)\"")
                } else if store.activePlanLimitPrompt == nil {
                    store.showToast("Could not restore \"\(itemLabel)\"")
                }
                reload()
            }
            .buttonStyle(SummonPrimaryButtonStyle(compact: true))

            if confirmingDeleteItemId == item.id {
                Button("Confirm Delete", role: .destructive) {
                    confirmingDeleteItemId = nil
                    store.deleteTrashItemPermanently(item)
                    reload()
                }
                .buttonStyle(SummonDestructiveButtonStyle(compact: true))

                Button("Cancel") {
                    confirmingDeleteItemId = nil
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
            } else {
                Button(role: .destructive) {
                    confirmingDeleteItemId = item.id
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                .summonTooltip("Delete Permanently")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(theme.subtleFill.opacity(0.55))
        )
    }

    private var activityTabContent: some View {
        Group {
            if activities.isEmpty {
                VStack(spacing: 8) {
                    Text("No recent workspace activity")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(activities) { entry in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(theme.accent.opacity(0.7))
                                    .frame(width: 6, height: 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.displayActionText)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(theme.textPrimary)
                                    Text("\(entry.actorDeviceName) · \(relativeDate(entry.createdAt))")
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8).fill(theme.subtleFill.opacity(0.45)))
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    private func reload() {
        reloadTask?.cancel()
        store.commitPendingSaveAsyncIfDirty()
        let pid = profileId
        reloadTask = Task { @MainActor in
            async let items = store.persistence.fetchTrashItemsAsync(for: pid)
            async let act = store.persistence.fetchWorkspaceActivityAsync(for: pid)
            let (fetchedTrash, fetchedAct) = await (items, act)
            guard !Task.isCancelled else { return }
            self.trashItems = fetchedTrash
            self.activities = fetchedAct
        }
    }

    private func relativeDate(_ date: Date) -> String {
        Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }
}
