import SwiftUI
import AppKit

// MARK: - Option-B Sync-OFF Confirmation Modal (380 pt)

struct SyncOffConfirmationModalView: View {
    let target: SyncOffTarget
    let onConfirm: (SyncOffChoice) -> Void
    let onCancel: () -> Void

    @State private var selection: SyncOffChoice = .keepCloudAndDuplicateLocal
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Turn off sync for “\(target.displayTitle)”?")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            VStack(spacing: 8) {
                selectableOption(
                    title: "Keep cloud copy & create local duplicate",
                    badge: "Default",
                    subtitle: "Leaves “\(target.displayTitle)” synced on your other computers and creates an independent “\(target.displayTitle) (Local)” copy here.",
                    isSelected: selection == .keepCloudAndDuplicateLocal
                ) {
                    selection = .keepCloudAndDuplicateLocal
                }

                selectableOption(
                    title: "Move to Local Only (remove from cloud)",
                    badge: nil,
                    subtitle: "Keeps “\(target.displayTitle)” here only and moves the cloud copy to 30-day Trash.",
                    isSelected: selection == .moveToLocalAndRemoveFromCloud
                ) {
                    selection = .moveToLocalAndRemoveFromCloud
                }
            }

            if selection == .moveToLocalAndRemoveFromCloud && !target.referencingParentTitles.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 11.5))
                        .padding(.top, 2)
                    Text("Referenced by synced cards: \(target.referencingParentTitles.prefix(3).joined(separator: ", ")). On other computers those @ references will show as Local Only.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button("Confirm") {
                    onConfirm(selection)
                }
                .buttonStyle(SummonPrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 380)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
    }

    @ViewBuilder
    private func selectableOption(
        title: String,
        badge: String?,
        subtitle: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected ? theme.accent : theme.textTertiary)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(theme.accent.opacity(0.14)))
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? theme.accent.opacity(0.08) : theme.subtleFill.opacity(0.5))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? theme.accent : theme.border, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - First Sign-In Merge (Scenario C) & Account Switch (Scenario D) Modal (440 pt)

struct FirstSignInMergeModalView: View {
    let context: PendingFirstSignInContext
    let onMergeChoice: (FirstSignInMergeChoice) -> Void
    let onSwitchChoice: (AccountSwitchChoice) -> Void
    let onCancel: () -> Void

    @State private var mergeSelection: FirstSignInMergeChoice = .mergeBoth
    @State private var switchSelection: AccountSwitchChoice = .startCleanForNewAccount
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(context.isAccountSwitch ? "Switch to \(context.newAccountEmail)?" : "Combine Local & Cloud Workspaces")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            HStack(spacing: 12) {
                summaryChip(
                    title: "This computer",
                    detail: "\(context.localWorkspaceCount) workspaces · \(context.localCardCount) cards"
                )
                summaryChip(
                    title: "Cloud account",
                    detail: "\(context.cloudWorkspaceCount) workspaces · \(context.cloudCardCount) cards"
                )
            }

            if context.isAccountSwitch {
                VStack(spacing: 8) {
                    radioRow(
                        title: "Start clean for \(context.newAccountEmail) (Recommended)",
                        detail: "Saves a local safety backup (summon.prev-account.sqlite) and loads only \(context.newAccountEmail)'s cloud workspaces.",
                        selected: switchSelection == .startCleanForNewAccount
                    ) { switchSelection = .startCleanForNewAccount }

                    radioRow(
                        title: "Import & merge local workspaces",
                        detail: "Keeps local workspaces from this computer and uploads them into \(context.newAccountEmail).",
                        selected: switchSelection == .importAndMergeLocalWorkspaces
                    ) { switchSelection = .importAndMergeLocalWorkspaces }
                }
            } else {
                VStack(spacing: 8) {
                    radioRow(
                        title: "Merge Both (Recommended)",
                        detail: "Keeps both local and cloud workspaces side by side (renaming any duplicate workspace or theme names cleanly).",
                        selected: mergeSelection == .mergeBoth
                    ) { mergeSelection = .mergeBoth }

                    radioRow(
                        title: "Keep local as Local-Only + download cloud",
                        detail: "Marks existing local workspaces Local Only and downloads your cloud workspaces alongside them.",
                        selected: mergeSelection == .keepLocalAsLocalOnlyAndDownloadCloud
                    ) { mergeSelection = .keepLocalAsLocalOnlyAndDownloadCloud }

                    radioRow(
                        title: "Replace this computer with cloud",
                        detail: "Writes an automatic backup (summon.pre-sync.sqlite) first, then loads only your cloud workspaces.",
                        selected: mergeSelection == .replaceLocalWithCloud
                    ) { mergeSelection = .replaceLocalWithCloud }
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button("Continue") {
                    if context.isAccountSwitch {
                        onSwitchChoice(switchSelection)
                    } else {
                        onMergeChoice(mergeSelection)
                    }
                }
                .buttonStyle(SummonPrimaryButtonStyle())
            }
        }
        .padding(18)
        .frame(width: 440)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
    }

    private func summaryChip(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
            Text(detail)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(theme.subtleFill.opacity(0.6)))
    }

    private func radioRow(title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? theme.accent : theme.textTertiary)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(selected ? theme.accent.opacity(0.08) : theme.subtleFill.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? theme.accent : theme.border, lineWidth: selected ? 1.4 : 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Summon Free Capacity Limit Sheet (400 pt)

struct PlanLimitModalView: View {
    let limitKind: PlanLimitKind
    let onOpenAccount: () -> Void
    let onUnlockProDirect: () -> Void
    let onDismiss: () -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(limitKind.headline)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            #if DIRECT_DISTRIBUTION
            Text("All your existing workspaces and cards stay fully usable and exportable. Unlock Summon Pro ($29 one-time) for unlimited local workspaces and cards forever, or add Personal Cloud Sync ($3.99/mo · $36/yr).")
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Not Now", action: onDismiss)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Spacer()
                Button("Account & Plans", action: onOpenAccount)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button("Unlock Pro — $29", action: onUnlockProDirect)
                    .buttonStyle(SummonPrimaryButtonStyle())
            }
            #else
            Text("All your existing workspaces and cards stay fully usable and exportable. Upgrade in Settings → Account for unlimited workspaces, unlimited cards, Personal Cloud Sync, and 90-day Version History.")
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Not Now", action: onDismiss)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button("View Plans", action: onOpenAccount)
                    .buttonStyle(SummonPrimaryButtonStyle())
            }
            #endif
        }
        .padding(18)
        .frame(width: 400)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
    }
}

// MARK: - Card Editor Conflict Backup Banner & Cross-Boundary Reference Popover

struct CardConflictBannerView: View {
    let deviceName: String
    let onCompare: () -> Void
    let onDismiss: () -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            Text("An offline edit from \(deviceName) was saved in Version History.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
            Spacer()
            Button("Compare", action: onCompare)
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            Button("Dismiss", action: onDismiss)
                .buttonStyle(SummonSecondaryButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
    }
}

struct CrossBoundaryReferencePopoverView: View {
    let hint: CrossBoundaryReferenceHint
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "icloud.slash")
                    .foregroundStyle(.orange)
                Text("@\(hint.lastKnownTitle)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
            Text("This card is set to Local Only on \(hint.originDeviceName), so its content isn't synced to this computer.")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Turn Sync ON for “\(hint.lastKnownTitle)” on \(hint.originDeviceName) to heal this reference automatically.")
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 280)
    }
}

/// Compact strip shown in `CardEditorView` when a synced snippet references one or more Local-Only cards
/// residing on another computer; clicking a chip opens `CrossBoundaryReferencePopoverView`.
struct CrossBoundaryHintsStripView: View {
    let hints: [CrossBoundaryReferenceHint]
    @State private var activeHint: CrossBoundaryReferenceHint?
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "icloud.slash")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
            Text("Local-only @ references:")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            ForEach(hints, id: \.occurrenceId) { hint in
                Button {
                    activeHint = hint
                } label: {
                    Text("@\(hint.lastKnownTitle)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(isPresented: Binding(
                    get: { activeHint?.occurrenceId == hint.occurrenceId },
                    set: { if !$0 { activeHint = nil } }
                )) {
                    CrossBoundaryReferencePopoverView(hint: hint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.08))
    }
}
