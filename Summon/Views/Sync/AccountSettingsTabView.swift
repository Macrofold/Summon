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
    @State private var isResettingSyncCache: Bool = false
    @State private var isRestoringPurchases: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch store.accountUIState {
                case .signedOut:
                    signedOutSection
                case .verificationPending:
                    verificationPendingSection
                case .activeCloudSync:
                    activeCloudSyncSection
                case .localProOnly:
                    localProOnlySection
                case .freeOrLapsed:
                    freeOrLapsedSection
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

                if let confirmation = store.billingToastMessage ?? statusFeedback {
                    Label(confirmation, systemImage: "checkmark.circle.fill")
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
            get: { store.isSettingsWindowVisible ? store.pendingFirstSignIn : nil },
            set: { if $0 == nil { store.cancelPendingFirstSignIn() } }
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
                    store.cancelPendingFirstSignIn()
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

                Text("Keep workspaces, cards, custom themes, and 90-day version history in sync across Mac and Windows, or unlock unlimited local workspaces permanently with Summon Pro.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    Button(store.isAccountSignInInFlight ? "Signing In…" : "Sign In or Create Account") {
                        Task {
                            await store.syncCoordinator.beginInteractiveSignIn()
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle())
                    .disabled(store.isAccountSignInInFlight)

                    #if DIRECT_DISTRIBUTION
                    Button("Unlock Summon Pro — $29") {
                        openDirectBillingURL("https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop")
                    }
                    .buttonStyle(SummonSecondaryButtonStyle())
                    #endif
                }
                .padding(.top, 2)

                Text("Optional — Summon works 100% locally without an account.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            // Compact Summon Free tier usage strip
            VStack(alignment: .leading, spacing: 6) {
                Text("Summon Free Local Usage")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("\(store.profiles.count) of \(PlanCapacityPolicy.maxFreeWorkspaces) workspace · \(store.totalCardCount) of \(PlanCapacityPolicy.maxFreeCards) cards")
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
            identityHeaderCard(
                pillText: store.syncMetadata.entitlement.proUnlockedPermanently ? "Pro · Verify Email" : "Verify Email",
                pillColor: .orange,
                showManagePortal: false
            )

            VStack(alignment: .leading, spacing: 10) {
                let proPrefix = store.syncMetadata.entitlement.proUnlockedPermanently
                    ? "Summon Pro is already unlocked locally on this computer. "
                    : ""
                Text("\(proPrefix)Check your inbox at \(store.signedInUser?.email ?? "your email") and click the verification link to activate cross-device Personal Cloud Sync.")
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

    // MARK: - State 3: Signed In, Active Cloud Sync

    private var activeCloudSyncSection: some View {
        let ent = store.syncMetadata.entitlement
        let planLabel: String = {
            if ent.status == .gracePeriod {
                return "Cloud Sync · Grace Period"
            }
            if ent.cancelAtPeriodEnd, let end = ent.currentPeriodEnd {
                return "Cloud Sync · Ends \(Self.archiveDateFormatter.string(from: end))"
            }
            if ent.proUnlockedPermanently {
                return ent.billingInterval == .annual ? "Pro + Cloud Sync (Annual)" : "Pro + Cloud Sync"
            }
            return ent.billingInterval == .annual ? "Cloud Sync · Annual" : "Cloud Sync"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(
                pillText: planLabel,
                pillColor: ent.status == .gracePeriod ? .orange : theme.accent,
                showManagePortal: true
            )

            if store.needsFirstSignInSetupResolution && store.pendingFirstSignIn == nil {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cloud Sync setup incomplete")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                        Text("Choose how to handle local workspaces before syncing with this account.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    Button("Finish Setup") {
                        Task { await store.syncCoordinator.bootstrapAccountAndSync(triggerFirstSignInChecks: true) }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardSurface(tint: Color.orange.opacity(0.08), border: Color.orange.opacity(0.28)))
            }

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
                    let isSyncRunning: Bool = {
                        if case .syncing = store.syncStatus { return true }
                        return false
                    }()
                    Button(isSyncRunning ? "Syncing…" : "Sync Now") {
                        Task { await store.syncCoordinator.syncNow() }
                    }
                    .controlSize(.small)
                    .disabled(isSyncRunning || isResettingSyncCache || store.needsFirstSignInSetupResolution)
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
        SummonDisclosureSection(
            "Advanced & Danger Zone",
            isExpanded: $isAdvancedExpanded,
            headerPadding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14),
            contentPadding: EdgeInsets(top: 0, leading: 14, bottom: 14, trailing: 14)
        ) {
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
                        Button(isResettingSyncCache ? "Resetting…" : "Reset & Re-Sync") {
                            isResettingSyncCache = true
                            statusFeedback = nil
                            Task {
                                let ok = await store.resetLocalSyncCacheAndResync()
                                isResettingSyncCache = false
                                if ok {
                                    statusFeedback = "Local sync cache refreshed."
                                }
                            }
                        }
                        .controlSize(.small)
                        .disabled(isResettingSyncCache)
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
        }
        .background(cardSurface())
    }

    // MARK: - State 4: Signed In, Summon Pro Unlocked Permanently (Local Pro, No Cloud Sync)

    private var localProOnlySection: some View {
        let archiveDateStr: String? = store.syncMetadata.entitlement.cloudArchiveUntil.map {
            Self.archiveDateFormatter.string(from: $0)
        }
        return VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(
                pillText: "Summon Pro",
                pillColor: .green,
                showManagePortal: true
            )

            VStack(alignment: .leading, spacing: 12) {
                Text("Summon Pro is permanently unlocked on this account — unlimited workspaces, unlimited cards, and up to 500 local revisions per card with zero recurring fees.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let archiveDateStr, store.syncMetadata.entitlement.status == .lapsed {
                    Text("Previous Cloud Sync data remains archived and exportable until \(archiveDateStr).")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("Optional: Add Personal Cloud Sync for continuous sync across Mac and Windows plus 90-day Cloud Version History.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                cloudSyncUpgradeButtons(includeProOneTime: false, includeCloudExport: store.syncMetadata.entitlement.cloudArchiveUntil != nil)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            advancedAndDangerZoneCard(includeSyncCacheReset: false)
        }
    }

    // MARK: - State 5: Signed In, Summon Free or Cloud Sync Lapsed

    private var freeOrLapsedSection: some View {
        let archiveDateStr: String? = store.syncMetadata.entitlement.cloudArchiveUntil.map {
            Self.archiveDateFormatter.string(from: $0)
        }
        let isLapsed = store.syncMetadata.entitlement.status == .lapsed

        return VStack(alignment: .leading, spacing: 14) {
            identityHeaderCard(
                pillText: isLapsed ? "Sync Lapsed · Free" : "Summon Free",
                pillColor: theme.textSecondary,
                showManagePortal: true
            )

            VStack(alignment: .leading, spacing: 12) {
                if isLapsed {
                    let archivePart = archiveDateStr.map { " Your cloud data stays archived and exportable until \($0)." } ?? ""
                    Text("Cloud Sync is paused. All local workspaces and cards remain fully usable on this computer.\(archivePart)")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Summon Free includes 1 workspace and 15 cards locally with every card type, theme, and local Version History unlocked. Unlock Summon Pro once for unlimited local boards, or add Personal Cloud Sync.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("Usage: \(store.profiles.count) of \(PlanCapacityPolicy.maxFreeWorkspaces) workspace · \(store.totalCardCount) of \(PlanCapacityPolicy.maxFreeCards) cards")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)

                cloudSyncUpgradeButtons(includeProOneTime: true, includeCloudExport: isLapsed && archiveDateStr != nil)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface())

            // Always keep Account Deletion reachable in signed-in state (Apple Guideline 5.1.1(v)).
            advancedAndDangerZoneCard(includeSyncCacheReset: false)
        }
    }

    @ViewBuilder
    private func cloudSyncUpgradeButtons(includeProOneTime: Bool, includeCloudExport: Bool) -> some View {
        #if DIRECT_DISTRIBUTION
        HStack(spacing: 10) {
            if includeProOneTime {
                Button("Unlock Summon Pro — $29") {
                    openDirectBillingURL("https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop")
                }
                .buttonStyle(SummonPrimaryButtonStyle())
            }

            Button(includeProOneTime ? "Add Cloud Sync ($3.99/mo · $36/yr) ↗" : "Subscribe Cloud Sync ($3.99/mo · $36/yr) ↗") {
                openDirectBillingURL("https://account.getsummon.app/billing?source=desktop")
            }
            .buttonStyle(SummonSecondaryButtonStyle())

            if includeCloudExport {
                Button("Export Cloud Backup") {
                    openDirectBillingURL("https://account.getsummon.app/data")
                }
                .buttonStyle(SummonSecondaryButtonStyle())
            }
        }
        #else
        // Mac App Store edition (Apple Guideline 3.1.3(b)): native StoreKit 2 IAP only, zero external web checkout links.
        let billing = store.syncCoordinator.billingManager
        let lifetimeProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proLifetimeProductId })
        let annualProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proAnnualProductId })
        let monthlyProduct = billing.products.first(where: { $0.id == StoreKitBillingManager.proMonthlyProductId })

        VStack(alignment: .leading, spacing: 8) {
            if includeProOneTime {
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

                Button(monthlyProduct.map { "Monthly (\($0.displayPrice))" } ?? "Cloud Sync Monthly") {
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

                Button(isRestoringPurchases ? "Restoring…" : "Restore Purchases") {
                    isRestoringPurchases = true
                    statusFeedback = nil
                    Task {
                        let restored = await billing.restorePurchases()
                        isRestoringPurchases = false
                        if restored {
                            statusFeedback = "Previous App Store purchases restored."
                        } else if billing.lastErrorMessage == nil {
                            statusFeedback = "No active App Store purchases were found for this Apple Account."
                        }
                    }
                }
                .buttonStyle(SummonSecondaryButtonStyle())
                .disabled(billing.isPurchasing || isRestoringPurchases)
            }

            if let billingErr = billing.lastErrorMessage {
                Text(billingErr)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.orange)
            }
        }
        #endif
    }

    #if DIRECT_DISTRIBUTION
    private func openDirectBillingURL(_ urlString: String) {
        store.hasPendingCheckoutInBrowser = true
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
    #endif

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
                Button(store.isAccountSignInInFlight ? "Signing In…" : "Sign In Again") {
                    Task { await store.syncCoordinator.beginInteractiveSignIn() }
                }
                .buttonStyle(SummonPrimaryButtonStyle())
                .disabled(store.isAccountSignInInFlight)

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
                    openDirectBillingURL("https://account.getsummon.app")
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
                                    .frame(maxWidth: 180)
                                    .onSubmit {
                                        if !deviceNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            commitDeviceRename()
                                        }
                                    }
                                Button("Save") { commitDeviceRename() }
                                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                                    .disabled(deviceNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                Button("Cancel") { isRenamingDevice = false }
                                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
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

            if store.syncMetadata.entitlement.source == .appleIAP && store.syncMetadata.entitlement.hasCloudSync {
                Text("Note: Cancel your Apple App Store subscription in System Settings → Apple Account → Subscriptions if you do not want it to renew.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.syncMetadata.entitlement.proUnlockedPermanently {
                Text("Warning: Deleting your account permanently forfeits the one-time Summon Pro ($29) unlock attached to this account. If you only want to stop syncing, cancel Cloud Sync instead.")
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
