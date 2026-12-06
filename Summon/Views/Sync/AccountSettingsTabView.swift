import SwiftUI
import AppKit

/// Fifth tab in `SettingsView` (`Account`) implementing all 5 Account states from
/// `docs/projects/personal-cloud-sync-ui-design.md` §2.1 in a restrained OpenAI/Anthropic/Exa layout
/// harmonized with Summon's 18-theme `ResolvedTheme` system.
struct AccountSettingsTabView: View {
    private static let archiveDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        return f
    }()

    let store: CanvasStore

    @Environment(\.resolvedTheme) private var theme
    @State private var resendCooldownSeconds: Int = 0
    @State private var resendCooldownTask: Task<Void, Never>?
    @State private var isAdvancedExpanded: Bool = false
    @State private var isDeleteAccountSheetOpen: Bool = false
    @State private var isRenamingDevice: Bool = false
    @State private var deviceNameDraft: String = ""
    @State private var statusFeedback: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch store.accountUIState {
                case .signedOut:
                    signedOutSection
                case .verificationPending:
                    verificationPendingSection
                case .activePro:
                    activeProSection
                case .syncPausedBasic:
                    syncPausedBasicSection
                case .sessionExpired:
                    sessionExpiredSection
                }

                if let err = store.accountErrorMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .padding(.top, 2)
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(cardSurface(tint: Color.orange.opacity(0.08), border: Color.orange.opacity(0.28)))
                }

                if let statusFeedback {
                    Label(statusFeedback, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.green)
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 6)
            .padding(.bottom, 16)
        }
        .task {
            if StoreKitBillingManager.isMacAppStoreEdition && store.syncCoordinator.billingManager.products.isEmpty {
                await store.syncCoordinator.billingManager.loadProducts()
            }
        }
        .onDisappear {
            resendCooldownTask?.cancel()
            resendCooldownTask = nil
        }
        .sheet(isPresented: $isDeleteAccountSheetOpen) {
            DeleteAccountConfirmationSheet(store: store) {
                isDeleteAccountSheetOpen = false
            }
            .applyAppTheme(store: store)
        }
        .sheet(item: Binding(
            get: { store.isOverlayVisible ? nil : store.pendingFirstSignIn },
            set: { if $0 == nil { store.pendingFirstSignIn = nil } }
        )) { context in
            FirstSignInMergeModalView(
                context: context,
                onMergeChoice: { choice in
                    Task { await store.applyFirstSignInMergeChoice(choice) }
                },
                onSwitchChoice: { choice in
                    Task { await store.applyAccountSwitchChoice(choice) }
                },
                onCancel: {
                    store.pendingFirstSignIn = nil
                }
            )
            .applyAppTheme(store: store)
        }
    }

    // MARK: - State 1: Signed Out (Guest Mode)

    private var signedOutSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "icloud")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Text("Back up and sync your workspaces")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                }

                Text("Keep workspaces, cards, custom themes, and 90-day version history in sync across Mac and Windows. Includes a 14-day Pro free trial.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    Button("Sign In or Create Account") {
                        Task {
                            await store.syncCoordinator.beginInteractiveSignIn()
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle())
                }
                .padding(.top, 2)

                Text("Optional — Summon works 100% locally without an account.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            // Compact Basic tier usage strip
            VStack(alignment: .leading, spacing: 6) {
                Text("Local Basic Plan Usage")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("\(store.profiles.count) of \(BasicLimitKind.maxBasicWorkspaces) workspaces · \(store.totalCardCount) of \(BasicLimitKind.maxBasicCards) cards")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())
        }
    }

    // MARK: - State 2: Signed In, Verification Pending

    private var verificationPendingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(pillText: "Verify Email", pillColor: .orange, showManagePortal: false)

            VStack(alignment: .leading, spacing: 10) {
                Text("Check your inbox at \(store.signedInUser?.email ?? "your email") and click the verification link to activate Cloud Sync and start your 14-day Pro trial.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button("I've Verified — Refresh") {
                        Task {
                            await store.syncCoordinator.bootstrapAccountAndSync(triggerFirstSignInChecks: true)
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle())

                    Button(resendCooldownSeconds > 0 ? "Resend in \(resendCooldownSeconds)s" : "Resend Email") {
                        startResendCooldown()
                        statusFeedback = nil
                        Task {
                            let res = await store.syncCoordinator.resendVerificationEmail()
                            if case .success = res {
                                statusFeedback = "Verification email sent — check your inbox."
                            }
                        }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle())
                    .disabled(resendCooldownSeconds > 0)

                    Spacer()

                    Button("Delete Account…", role: .destructive) {
                        isDeleteAccountSheetOpen = true
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))

                    Button("Sign Out") {
                        Task { await store.syncCoordinator.signOutCurrentDevice() }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface(tint: Color.orange.opacity(0.08), border: Color.orange.opacity(0.28)))
        }
    }

    // MARK: - State 3: Signed In, Active (Pro or 14-Day Trial)

    private var activeProSection: some View {
        let ent = store.syncMetadata.entitlement
        let planLabel: String = {
            if ent.proUnlockedPermanently && ent.hasCloudSync {
                return "Pro Lifetime + Cloud Sync"
            }
            if let days = ent.remainingTrialDays {
                return "Cloud Sync Trial · \(days) \(days == 1 ? "day" : "days") left"
            }
            return "Cloud Sync + Pro"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(pillText: planLabel, pillColor: theme.accent, showManagePortal: true)

            if ent.status == .gracePeriod {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Payment action needed — Cloud Sync is in a 7-day grace period.")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        #if DIRECT_DISTRIBUTION
                        Text("Update your payment method in the Account Portal to keep Cloud Sync active without interruption.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                        #else
                        Text("Update your payment method in System Settings → Apple Account → Subscriptions to keep Cloud Sync active.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                        #endif
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardSurface(tint: Color.orange.opacity(0.08), border: Color.orange.opacity(0.28)))
            }

            // Sync Status & Preferences Card
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text(store.syncStatus.statusLine)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Button("Sync Now") {
                        Task { await store.syncCoordinator.syncNow() }
                    }
                    .controlSize(.small)
                }

                Divider().opacity(0.5)

                Toggle(isOn: Binding(
                    get: { store.syncMetadata.syncActiveAppearance },
                    set: { store.setSyncActiveAppearance($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sync active appearance across computers")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                        Text("Your saved My Themes always sync. Turn this on to also sync your active theme, blur, tint, and Light/Dark mode.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)

                Divider().opacity(0.5)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Cloud Storage")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                        Spacer()
                        Text("\(formatBytes(store.syncQuota.storageBytesUsed)) of \(formatBytes(store.syncQuota.storageBytesLimit)) · \(store.profiles.count) workspaces · \(store.totalCardCount) cards")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                    }
                    ProgressView(value: store.syncQuota.fractionUsed)
                        .tint(theme.accent)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            // Signed-In Devices Card
            devicesSectionCard

            // Advanced & Danger Zone Disclosure (shared across signed-in states for Apple Guideline 5.1.1(v))
            advancedAndDangerZoneCard(includeSyncCacheReset: true)
        }
    }

    private func advancedAndDangerZoneCard(includeSyncCacheReset: Bool) -> some View {
        DisclosureGroup("Advanced & Danger Zone", isExpanded: $isAdvancedExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                if includeSyncCacheReset {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Reset Local Sync Cache & Re-Sync")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                            Text("Re-downloads synced cloud workspaces while keeping Local Only workspaces untouched.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.textSecondary)
                        }
                        Spacer()
                        Button("Reset & Re-Sync") {
                            Task {
                                await store.resetLocalSyncCacheAndResync()
                                statusFeedback = "Local sync cache refreshed."
                            }
                        }
                        .controlSize(.small)
                    }

                    Divider().opacity(0.5)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Delete Account")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.red)
                        Text("Permanently removes your Summon account and all cloud backups.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    Button("Delete Account…", role: .destructive) {
                        isDeleteAccountSheetOpen = true
                    }
                    .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                }
            }
            .padding(.top, 10)
        }
        .padding(14)
        .background(cardSurface())
    }

    // MARK: - State 4: Signed In, Sync Paused (Basic / Lapsed Pro)

    private var syncPausedBasicSection: some View {
        let ent = store.syncMetadata.entitlement
        let archiveDateStr: String? = ent.cloudArchiveUntil.map {
            Self.archiveDateFormatter.string(from: $0)
        }
        let billing = store.syncCoordinator.billingManager
        let lifetimeProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proLifetimeProductId })
        let annualProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proAnnualProductId })
        let monthlyProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proMonthlyProductId })

        return VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(
                pillText: ent.proUnlockedPermanently
                    ? "Pro Lifetime · Local"
                    : (ent.status == .lapsed ? "Cloud Sync Paused" : "Basic (Free)"),
                pillColor: ent.proUnlockedPermanently ? .green : theme.textSecondary,
                showManagePortal: true
            )

            VStack(alignment: .leading, spacing: 12) {
                let archivePart = archiveDateStr.map { " Your cloud data stays archived and exportable until \($0)." } ?? ""
                let pausedCopy: String = {
                    if ent.proUnlockedPermanently {
                        #if DIRECT_DISTRIBUTION
                        return "Summon Pro ($29 one-time) is unlocked permanently on this device. Optional Cloud Sync ($3.99/mo) is currently paused.\(archivePart)"
                        #else
                        return "Summon Pro is unlocked permanently on this Mac. Optional Cloud Sync is currently paused.\(archivePart)"
                        #endif
                    }
                    return "Cloud Sync is paused. All local workspaces and cards remain fully usable on this computer.\(archivePart)"
                }()
                Text(pausedCopy)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                #if !DIRECT_DISTRIBUTION
                // Mac App Store edition (Apple Guideline 3.1.3(b)): strictly native StoreKit 2 IAP, zero external web checkout URLs compiled in.
                VStack(alignment: .leading, spacing: 8) {
                    if !ent.proUnlockedPermanently {
                        HStack(spacing: 10) {
                            Button(billing.isPurchasing
                                   ? "Purchasing…"
                                   : (lifetimeProduct.map { "Unlock Pro Forever (\($0.displayPrice))" } ?? "Unlock Pro Forever (One-Time)")) {
                                Task {
                                    let userUUID = store.signedInUser.flatMap { UUID(uuidString: $0.id) }
                                    _ = await billing.purchase(
                                        productId: StoreKitBillingManager.proLifetimeProductId,
                                        appAccountToken: userUUID
                                    )
                                }
                            }
                            .buttonStyle(SummonPrimaryButtonStyle())
                            .disabled(billing.isPurchasing)
                        }
                    }

                    HStack(spacing: 10) {
                        Button(billing.isPurchasing
                               ? "Purchasing…"
                               : (annualProduct.map { "Cloud Sync Annual (\($0.displayPrice))" } ?? "Cloud Sync Annual")) {
                            Task {
                                let userUUID = store.signedInUser.flatMap { UUID(uuidString: $0.id) }
                                _ = await billing.purchase(
                                    productId: StoreKitBillingManager.proAnnualProductId,
                                    appAccountToken: userUUID
                                )
                            }
                        }
                        .buttonStyle(SummonSecondaryButtonStyle())
                        .disabled(billing.isPurchasing)

                        Button(monthlyProduct.map { "Cloud Sync Monthly (\($0.displayPrice))" } ?? "Cloud Sync Monthly") {
                            Task {
                                let userUUID = store.signedInUser.flatMap { UUID(uuidString: $0.id) }
                                _ = await billing.purchase(
                                    productId: StoreKitBillingManager.proMonthlyProductId,
                                    appAccountToken: userUUID
                                )
                            }
                        }
                        .buttonStyle(SummonSecondaryButtonStyle())
                        .disabled(billing.isPurchasing)

                        Button("Restore Purchases") {
                            Task {
                                _ = await billing.restorePurchases()
                            }
                        }
                        .buttonStyle(SummonSecondaryButtonStyle())
                    }
                }

                if let billingErr = billing.lastErrorMessage {
                    Text(billingErr)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.orange)
                }
                #else
                // Direct edition: opens hosted account billing portal ($29 one-time Pro + $3.99/mo Cloud Sync)
                HStack(spacing: 10) {
                    Button(
                        ent.proUnlockedPermanently
                            ? "Subscribe to Cloud Sync ($3.99/mo) ↗"
                            : "Buy Pro ($29) or Cloud Sync ($3.99/mo) ↗"
                    ) {
                        if let url = URL(string: "https://account.getsummon.app/billing") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle())

                    Button("Export Cloud Backup (.summon.json)") {
                        if let url = URL(string: "https://account.getsummon.app/data") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle())
                }
                #endif
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            // Always keep Account Deletion reachable in Basic/Lapsed signed-in state (Apple Guideline 5.1.1(v)).
            advancedAndDangerZoneCard(includeSyncCacheReset: false)
        }
    }

    // MARK: - State 5: Session Expired / Revoked

    private var sessionExpiredSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Session Expired")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("Your session expired or was signed out from another device. Local edits are safe.")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Sign In Again") {
                    Task { await store.syncCoordinator.beginInteractiveSignIn() }
                }
                .buttonStyle(SummonPrimaryButtonStyle())

                Button("Sign Out Locally") {
                    Task { await store.syncCoordinator.signOutCurrentDevice() }
                }
                .buttonStyle(SummonSecondaryButtonStyle())
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardSurface(tint: Color.orange.opacity(0.08), border: Color.orange.opacity(0.28)))
    }

    // MARK: - Shared Subviews

    @ViewBuilder
    private func identityHeaderCard(pillText: String, pillColor: Color, showManagePortal: Bool) -> some View {
        let user = store.signedInUser
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(theme.subtleFill)
                    .frame(width: 36, height: 36)
                Text(user?.initials ?? "S")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text((user?.displayName.isEmpty == false ? user?.displayName : user?.email) ?? "Summon Account")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text(pillText)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(pillColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(pillColor.opacity(0.14)))
                }
                if let email = user?.email {
                    Text(email)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            #if DIRECT_DISTRIBUTION
            if showManagePortal {
                Button("Manage Account ↗") {
                    if let url = URL(string: "https://account.getsummon.app") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            #endif

            Button("Sign Out") {
                Task { await store.syncCoordinator.signOutCurrentDevice() }
            }
            .controlSize(.small)
        }
        .padding(16)
        .background(cardSurface())
    }

    private var devicesSectionCard: some View {
        let devices = store.signedInDevices.isEmpty
            ? [SyncCoordinator.currentDeviceInfo(deviceId: store.syncMetadata.deviceId)]
            : store.signedInDevices

        return VStack(alignment: .leading, spacing: 10) {
            Text("Signed-In Devices")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            ForEach(devices) { device in
                let isCurrent = device.id.caseInsensitiveCompare(store.syncMetadata.deviceId) == .orderedSame
                HStack(spacing: 10) {
                    Image(systemName: device.platform == "windows" ? "desktopcomputer" : "laptopcomputer")
                        .font(.system(size: 15))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if isCurrent && isRenamingDevice {
                                TextField("Device name", text: $deviceNameDraft)
                                    .summonInputWell(horizontalPadding: 8, verticalPadding: 4)
                                    .frame(maxWidth: 200)
                                    .onSubmit { commitDeviceRename() }
                                Button("Save") { commitDeviceRename() }
                                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                            } else {
                                Text(device.deviceName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                if isCurrent {
                                    Text("This Mac")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(theme.accent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(theme.accent.opacity(0.14)))
                                }
                            }
                        }
                        Text("\(device.edition) \(device.appVersion) · \(device.osVersion)")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if isCurrent && !isRenamingDevice {
                        Button("Rename") {
                            deviceNameDraft = device.deviceName
                            isRenamingDevice = true
                        }
                        .controlSize(.small)
                    } else if !isCurrent {
                        Button("Sign Out") {
                            Task { await store.syncCoordinator.revokeDevice(targetDeviceId: device.id) }
                        }
                        .controlSize(.small)
                    }
                }
                .frame(minHeight: 40)
            }

            if devices.count > 1 {
                Divider().opacity(0.5)
                Button("Sign out all other devices") {
                    Task { await store.syncCoordinator.revokeOtherDevices() }
                }
                .font(.system(size: 12))
                .buttonStyle(.plain)
                .foregroundStyle(theme.accent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardSurface())
    }

    private func commitDeviceRename() {
        let next = deviceNameDraft
        isRenamingDevice = false
        Task { await store.syncCoordinator.renameCurrentDevice(to: next) }
    }

    private func startResendCooldown() {
        resendCooldownTask?.cancel()
        resendCooldownSeconds = 60
        resendCooldownTask = Task { @MainActor in
            while resendCooldownSeconds > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                resendCooldownSeconds = max(0, resendCooldownSeconds - 1)
            }
        }
    }

    private var statusDotColor: Color {
        switch store.syncStatus {
        case .synced: return .green
        case .syncing: return theme.accent
        case .offline, .attention: return .orange
        case .idle: return theme.textTertiary
        }
    }

    private func cardSurface(tint: Color? = nil, border: Color? = nil) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(tint ?? theme.subtleFill.opacity(0.55))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(border ?? theme.border, lineWidth: 1)
            )
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: - In-App Permanent Account Deletion Sheet (Apple Guideline 5.1.1(v))

private struct DeleteAccountConfirmationSheet: View {
    let store: CanvasStore
    let onDismiss: () -> Void

    @Environment(\.resolvedTheme) private var theme
    @State private var wipeLocalData: Bool = false
    @State private var confirmText: String = ""
    @State private var isDeleting: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Permanently Delete Account", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.red)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Text("This permanently deletes your Summon cloud account, synced workspaces, cards, images, and version history, and revokes connected Apple/Google sign-in tokens. This cannot be undone.")
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if store.syncMetadata.entitlement.source == .appleIAP {
                Text("Note: Cancel your Apple App Store subscription in System Settings → Apple Account → Subscriptions if you do not want it to renew.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Picker("Local workspaces on this computer", selection: $wipeLocalData) {
                Text("Keep local copies on this computer (Recommended)").tag(false)
                Text("Also wipe local data on this computer").tag(true)
            }
            .pickerStyle(.radioGroup)

            VStack(alignment: .leading, spacing: 6) {
                Text("Type DELETE to confirm:")
                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                TextField("DELETE", text: $confirmText)
                    .summonInputWell()
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(LumenFontRegistry.uiFont(size: 11.5))
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onDismiss)
                    .buttonStyle(SummonSecondaryButtonStyle())
                Button(isDeleting ? "Deleting…" : "Permanently Delete Account", role: .destructive) {
                    isDeleting = true
                    errorMessage = nil
                    Task {
                        let result = await store.syncCoordinator.deleteAccountOnServer(wipeLocalData: wipeLocalData)
                        isDeleting = false
                        switch result {
                        case .success:
                            onDismiss()
                        case .failure(let err):
                            errorMessage = err.localizedDescription
                        }
                    }
                }
                .buttonStyle(SummonDestructiveButtonStyle())
                .disabled(confirmText != "DELETE" || isDeleting)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
