import SwiftUI
import AppKit

/// Root full-screen overlay compositor assembling isolated `@Observable` layers so 60/120 Hz Shift-drag guides,
/// hover descriptions, soft ambient highlights, and toasts never re-evaluate all dedicated canvas cards.
struct OverlayRootView: View {
    let store: CanvasStore
    let onDismissBackdrop: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        OverlayThemedCanvasView(
            store: store,
            onDismissBackdrop: onDismissBackdrop,
            onOpenSettings: onOpenSettings
        )
        .applyAppTheme(store: store)
    }
}

private struct OverlayThemedCanvasView: View {
    let store: CanvasStore
    let onDismissBackdrop: () -> Void
    let onOpenSettings: () -> Void

    @State private var hoverDelayTask: Task<Void, Never>?
    @State private var hoverCloseTask: Task<Void, Never>?
    @State private var isPointerInsideDescription: Bool = false

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let usableSize = store.usableCanvasSize

        ZStack(alignment: .topLeading) {
            // 1. Live behind-window frosted-glass blur (respecting macOS Reduce Transparency) + Light/Dark backdrop tint
            ZStack {
                if !reduceTransparency {
                    BackdropBlurLayer(
                        style: store.settings.backdropBlurStyle,
                        intensity: store.settings.backdropBlurIntensity,
                        isDark: theme.isDark
                    )
                    .allowsHitTesting(false)
                }

                theme.backdropScrim(
                    lightIntensity: store.settings.backdropTintLight,
                    darkIntensity: store.settings.backdropTintDark
                )
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismissBackdrop)
                .accessibilityLabel("Dismiss Summon backdrop")
            }
            .ignoresSafeArea()

            // 2. Subtle 16-point Shift-to-grid visual guides — isolated so 60 Hz drag moves don't redraw cards
            ShiftGridOverlayLayer(store: store)
                .allowsHitTesting(false)

            // 2.5 Dual-Shape Minimizable Spatial Zones (strictly behind Dedicated Cards; pass-through interior!)
            SpatialZonesLayerView(store: store)

            // 3. Dedicated Canvas Cards — positioned via .offset so hit-testing & focus never bleed outside card bounds
            DedicatedCardsLayer(
                store: store,
                onHoverCardChanged: handleCardHover,
                onFocusCardChanged: handleCardFocus
            )

            // 4. Soft Ambient Glow Highlight — radiates cleanly around referenced/hovered target cards
            TargetHighlightLayer(store: store)
                .allowsHitTesting(false)

            // 5. Floating Hover Description surface (below/above card; non-blocking for compact descriptions)
            HoverDescriptionLayer(
                store: store,
                onHoverPopoverChanged: handleDescriptionHover
            )

            // 6. Movable, 8-edge-resizable Master List Panel
            MasterListLayer(store: store)

            // 7. Expanded Embedded Browser Cards (float cleanly above canvas & Master List; remember last expanded size)
            ExpandedBrowsersLayer(store: store)

            // 8. Floating Shared Card Editor
            EditorLayer(store: store)

            // 9. Top HUD Pill, Copy Confirmation & Status Banners
            OverlayTopChromeLayer(store: store, onOpenSettings: onOpenSettings)

            // 9.5 In-Overlay Anchored Popovers (Profile Switcher & Theme Studio — reliable inside non-activating NSPanel)
            ProfileSwitcherOverlayLayer(store: store)
            ThemePickerOverlayLayer(store: store, onOpenSettings: onOpenSettings)

            // 10. Floating Modals (Card Type Picker, New Profile, Manage Profiles, Delete, History, Trash, Sync)
            OverlayModalsLayer(store: store, onOpenSettings: onOpenSettings)
        }
        .frame(width: usableSize.width, height: usableSize.height, alignment: .topLeading)
        .coordinateSpace(name: "canvasSpace")
    }

    // MARK: - Hover Description Timing (§6.2, A08)

    private func shouldShowHoverTooltip(for card: Card) -> Bool {
        card.hasDescription || (!card.showTitleOnCard && card.labelMode != .text)
    }

    private func handleCardHover(cardId: UUID, hovering: Bool) {
        if hovering {
            hoverCloseTask?.cancel()
            hoverDelayTask?.cancel()

            guard let card = store.card(by: cardId), shouldShowHoverTooltip(for: card) else {
                store.activeDescriptionCardId = nil
                return
            }

            hoverDelayTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
                store.activeDescriptionCardId = cardId
            }
        } else {
            hoverDelayTask?.cancel()
            scheduleDescriptionDismiss(for: cardId)
        }
    }

    private func handleCardFocus(cardId: UUID, focused: Bool) {
        if focused, let card = store.card(by: cardId), shouldShowHoverTooltip(for: card) {
            hoverDelayTask?.cancel()
            hoverCloseTask?.cancel()
            store.activeDescriptionCardId = cardId
        } else if !focused && store.activeDescriptionCardId == cardId && !isPointerInsideDescription {
            store.activeDescriptionCardId = nil
        }
    }

    private func handleDescriptionHover(hovering: Bool) {
        isPointerInsideDescription = hovering
        if hovering {
            hoverCloseTask?.cancel()
        } else if let activeId = store.activeDescriptionCardId {
            scheduleDescriptionDismiss(for: activeId)
        }
    }

    private func scheduleDescriptionDismiss(for cardId: UUID) {
        hoverCloseTask?.cancel()
        hoverCloseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            if !isPointerInsideDescription && store.activeDescriptionCardId == cardId {
                store.activeDescriptionCardId = nil
            }
        }
    }
}

// MARK: - Fine-Grained Isolated @Observable Layers

private struct ShiftGridOverlayLayer: View {
    let store: CanvasStore
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        if store.isShiftSnappingActive, let snap = store.activeSnapPoint {
            let usableSize = store.usableCanvasSize
            Canvas { context, size in
                let step = GeometryAdapter.gridSpacing
                let dotColor = theme.gridDot.opacity(theme.isDark ? 0.18 : 0.14)

                var x: CGFloat = step
                while x < size.width {
                    var y: CGFloat = step
                    while y < size.height {
                        let dot = CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)
                        context.fill(Path(ellipseIn: dot), with: .color(dotColor))
                        y += step
                    }
                    x += step
                }

                let guideColor = theme.accent.opacity(0.45)
                var hLine = Path()
                hLine.move(to: CGPoint(x: 0, y: snap.y))
                hLine.addLine(to: CGPoint(x: size.width, y: snap.y))
                context.stroke(hLine, with: .color(guideColor), style: StrokeStyle(lineWidth: 0.9, dash: [4, 4]))

                var vLine = Path()
                vLine.move(to: CGPoint(x: snap.x, y: 0))
                vLine.addLine(to: CGPoint(x: snap.x, y: size.height))
                context.stroke(vLine, with: .color(guideColor), style: StrokeStyle(lineWidth: 0.9, dash: [4, 4]))
            }
            .frame(width: usableSize.width, height: usableSize.height)
            .transition(.opacity)
        }
    }
}

private struct DedicatedCardsLayer: View {
    let store: CanvasStore
    let onHoverCardChanged: (UUID, Bool) -> Void
    let onFocusCardChanged: (UUID, Bool) -> Void

    var body: some View {
        let usableSize = store.usableCanvasSize
        let activeDrag = store.activeZoneDrag
        let copiedCardId = store.copiedToast?.cardId
        ForEach(store.activeDedicatedCardsOrdered) { card in
            let displayFrame = GeometryAdapter.adaptedCardFrame(
                stored: card.frame.cgRect,
                usableSize: usableSize
            )
            let zoneDelta: CGSize = (activeDrag != nil && activeDrag!.memberCardIds.contains(card.id))
                ? activeDrag!.delta
                : .zero
            DedicatedCardView(
                card: card,
                displayFrame: displayFrame,
                zoneDragOffset: zoneDelta,
                isJustCopied: copiedCardId == card.id,
                store: store,
                onHoverCardChanged: onHoverCardChanged,
                onFocusCardChanged: onFocusCardChanged
            )
        }
    }
}

private struct HoverDescriptionLayer: View {
    let store: CanvasStore
    let onHoverPopoverChanged: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let descCardId = store.activeDescriptionCardId,
               let descCard = store.card(by: descCardId),
               descCard.isDedicatedVisible,
               (descCard.hasDescription || (!descCard.showTitleOnCard && descCard.labelMode != .text)),
               store.editingCardId == nil {
                let cardFrame = GeometryAdapter.adaptedCardFrame(
                    stored: descCard.frame.cgRect,
                    usableSize: store.usableCanvasSize
                )
                FloatingCardDescriptionView(
                    card: descCard,
                    cardFrame: cardFrame,
                    store: store,
                    onHoverPopoverChanged: onHoverPopoverChanged
                )
                .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: store.activeDescriptionCardId)
    }
}

private struct MasterListLayer: View {
    let store: CanvasStore

    var body: some View {
        let adaptedMasterFrame = GeometryAdapter.adaptedMasterListFrame(
            stored: store.activeProfile.masterListFrame.cgRect,
            usableSize: store.usableCanvasSize
        )
        MasterListView(store: store, displayFrame: adaptedMasterFrame)
    }
}

private struct EditorLayer: View {
    let store: CanvasStore

    var body: some View {
        if let editingCard = store.editingCard {
            CardEditorView(card: editingCard, store: store)
        }
    }
}

private struct ExpandedBrowsersLayer: View {
    let store: CanvasStore

    var body: some View {
        ForEach(store.activeExpandedBrowserCardsOrdered) { card in
            if let session = store.browserManager.session(for: card.id), session.isExpanded {
                ExpandedBrowserCardView(card: card, session: session, store: store)
            }
        }
    }
}

private struct TargetHighlightLayer: View {
    let store: CanvasStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let highlightedCards: [Card] = {
            guard let highlightId = store.highlightedCardId,
                  let targetCard = store.card(by: highlightId),
                  targetCard.isDedicatedVisible else {
                return []
            }
            return [targetCard]
        }()

        ZStack(alignment: .topLeading) {
            // Keying each highlight by card.id guarantees in-place fade-in/fade-out on the selected card
            // instead of sliding/morphing one shared rectangle from window to window.
            ForEach(highlightedCards) { targetCard in
                let targetFrame = GeometryAdapter.adaptedCardFrame(
                    stored: targetCard.frame.cgRect,
                    usableSize: store.usableCanvasSize
                )
                TargetHighlightOverlayView(
                    frame: targetFrame,
                    glowColorHex: store.settings.runningGlowColorHex
                )
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: store.highlightedCardId)
    }
}

/// Soft ambient halo glow fading in cleanly right around the highlighted card using the configured glow color.
private struct TargetHighlightOverlayView: View {
    let frame: CGRect
    let glowColorHex: String
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let cornerRadius = min(theme.traits.cardCornerRadius, min(frame.width, frame.height) * 0.28)
        let glowColor = ColorPalette.color(fromHex: glowColorHex)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            // Wide soft atmospheric bloom
            shape
                .stroke(glowColor.opacity(theme.isDark ? 0.62 : 0.48), lineWidth: 7)
                .blur(radius: 14)

            // Tighter inner halo glow
            shape
                .stroke(glowColor.opacity(theme.isDark ? 0.78 : 0.64), lineWidth: 2.6)
                .blur(radius: 4)

            // Crisp luminous directional rim
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(theme.isDark ? 0.48 : 0.72),
                            glowColor.opacity(theme.isDark ? 0.90 : 0.82),
                            glowColor.opacity(theme.isDark ? 0.55 : 0.48)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.75
                )
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }
}

// MARK: - Top HUD Pill, Progress, Toast & Error Banners

private struct OverlayTopChromeLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 10) {
                    Button {
                        store.toggleProfileSwitcher(from: .topHudPill)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 6.5, height: 6.5)
                            Text(store.activeProfile.name)
                                .font(.system(size: 12, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                                .foregroundStyle(theme.textPrimary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(store.isProfileSwitcherOpen && store.profileSwitcherAnchor == .topHudPill
                                ? theme.accent.opacity(0.14)
                                : Color.clear)
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Switch or manage profiles")
                    .accessibilityLabel("Profile switcher, active profile \(store.activeProfile.name)")

                    Text("•")
                        .foregroundStyle(theme.textTertiary)

                    Text("\(KeyCodeTranslator.displayString(for: store.settings.shortcut)) or Esc")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)

                    // Quick live Theme, Surface Effect & Light/Dark/System Switcher right on the floating canvas
                    Button {
                        store.toggleThemePicker()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: theme.effectiveMaterialStyle.symbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(store.activeThemeDisplayName)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(theme.accent.opacity(store.isThemePickerOpen ? 0.22 : 0.13))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Change theme or Light/Dark mode")
                    .accessibilityLabel("Theme and appearance switcher, current theme \(theme.theme.name)")

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Open Settings")
                    .accessibilityLabel("Settings")

                    // Direct build: quick 1-click Accessibility setup pill when Auto-Paste is enabled but not yet granted
                    if AutoPasteService.isSupportedInBuild && store.settings.autoPasteEnabled && !AutoPasteService.hasAccessibilityPermission {
                        Button {
                            AutoPasteService.requestAccessibilityPermission(openSystemSettings: true)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.raised.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text("Enable Auto-Paste")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.orange.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("Grant macOS Accessibility permission so clicking a card automatically pastes (⌘V) into the app underneath")
                    }

                    // Direct Quit / App menu right in the HUD pill (always reachable even on notched MacBooks)
                    Menu {
                        if store.accountUIState != .signedOut {
                            Text(store.syncStatus.statusLine)
                            if store.hasSyncAttentionIndicator {
                                Button("Review in Settings…", action: onOpenSettings)
                            } else if store.canRunCloudSync {
                                Button("Sync Now") {
                                    Task { await store.syncCoordinator.syncNow() }
                                }
                            }
                            Divider()
                        }
                        Button("History & Trash…") {
                            store.isWorkspaceTrashOpen = true
                        }
                        Button("Settings…", action: onOpenSettings)
                        if AutoPasteService.isSupportedInBuild {
                            Toggle("Auto-Paste into Active App", isOn: Binding(
                                get: { store.settings.autoPasteEnabled },
                                set: { store.updateAutoPasteEnabled($0) }
                            ))
                        }
                        Toggle("Show App in Dock", isOn: Binding(
                            get: { store.settings.showInDock },
                            set: { store.updateShowInDock($0) }
                        ))
                        Divider()
                        Button("Quit Summon", role: .destructive) {
                            NSApp.terminate(nil)
                        }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Circle())
                            if store.hasSyncAttentionIndicator {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 6, height: 6)
                                    .offset(x: -1, y: 1)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(store.hasSyncAttentionIndicator ? "App menu (sync attention needed)" : "App menu")
                    .accessibilityLabel("Summon menu")
                    .accessibilityValue(store.hasSyncAttentionIndicator ? "Sync attention needed" : "")
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .adaptiveGlassControl(cornerRadius: 999)

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if store.isResolvingCopy {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Preparing snippet text…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .adaptiveGlassControl(cornerRadius: 999)
            }

            if store.isPeekingOverlay {
                HStack(spacing: 6) {
                    Image(systemName: "eye")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.accent)
                    Text("Peeking · release to hide")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .adaptiveGlassControl(cornerRadius: 999)
            }

            if store.isProfileLocked || !(store.autoSwitchedAppName ?? "").isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: store.isProfileLocked ? "lock.fill" : "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(store.isProfileLocked ? .orange : theme.accent)
                    Text(
                        store.isProfileLocked
                            ? "Profile Locked"
                            : "Auto · \(store.autoSwitchedAppName ?? "")"
                    )
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Button {
                        store.isProfileLocked.toggle()
                    } label: {
                        Label(store.isProfileLocked ? "Unlock" : "Lock Profile", systemImage: store.isProfileLocked ? "lock.open" : "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(store.isProfileLocked ? .orange : theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .adaptiveGlassControl(cornerRadius: 999)
            }

            if let toast = store.copiedToast {
                let willAutoPaste = AutoPasteService.isSupportedInBuild
                    && store.settings.autoPasteEnabled
                    && AutoPasteService.hasAccessibilityPermission
                let displayMessage = toast.customMessage
                    ?? "\(willAutoPaste ? "Pasting" : "Copied") “\(UnicodeDisplayLimiter.truncate(toast.cardTitle, maxGraphemes: 32))”"
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.accent)
                    Text(displayMessage)
                        .font(.system(size: 13, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .adaptiveGlassControl(cornerRadius: 999)
                .accessibilityLabel(toast.customMessage ?? "\(willAutoPaste ? "Pasting" : "Copied") \(toast.cardTitle)")
            }

            if let undoToast = store.undoRestoreToast {
                HStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(theme.accent)
                    Text(undoToast.message)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Button("Undo") {
                        store.undoLastRevisionRestore()
                    }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .adaptiveGlassControl(cornerRadius: 999)
            }

            if let errorBanner = store.errorBanner {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(errorBanner)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(3)
                    if store.persistenceError != nil {
                        Button("Retry Save") {
                            store.retrySave()
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    }
                    Button {
                        store.errorBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss notice")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: 580)
                .contentPanelSurface(cornerRadius: 12, elevation: 14)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - In-Overlay Anchored Popovers (Profile Switcher & Theme Studio)

private struct ProfileSwitcherOverlayLayer: View {
    let store: CanvasStore

    var body: some View {
        if store.isProfileSwitcherOpen {
            let usable = store.usableCanvasSize
            let popoverWidth: CGFloat = 248
            let estimatedHeight: CGFloat = 310
            let anchorOrigin: CGPoint = {
                switch store.profileSwitcherAnchor {
                case .topHudPill:
                    return CGPoint(x: 16, y: 50)
                case .masterList:
                    let masterFrame = GeometryAdapter.adaptedMasterListFrame(
                        stored: store.activeProfile.masterListFrame.cgRect,
                        usableSize: usable
                    )
                    let x = max(12, min(usable.width - popoverWidth - 12, masterFrame.minX + 12))
                    let belowY = masterFrame.minY + 48
                    let y = (belowY + estimatedHeight <= usable.height - 12)
                        ? belowY
                        : max(12, usable.height - estimatedHeight - 12)
                    return CGPoint(x: x, y: y)
                }
            }()

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .trackOverlayFocusSurface(.none, layerPriority: 52)
                    .onTapGesture {
                        store.isProfileSwitcherOpen = false
                        if store.focusedSurface == .modal {
                            store.clearFocusedSurface()
                        }
                    }

                ProfileSwitcherPopoverView(store: store)
                    .trackOverlayFocusSurface(.modal, layerPriority: 54)
                    .offset(x: anchorOrigin.x, y: anchorOrigin.y)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private struct ThemePickerOverlayLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void

    var body: some View {
        if store.isThemePickerOpen {
            let usable = store.usableCanvasSize
            let popoverWidth = min(396, max(300, usable.width - 32))
            let maxHeight = min(640, max(260, usable.height - 72))
            let x = max(16, min(usable.width - popoverWidth - 16, 132))
            let y: CGFloat = 50

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .trackOverlayFocusSurface(.none, layerPriority: 52)
                    .onTapGesture {
                        store.isThemePickerOpen = false
                        if store.focusedSurface == .modal {
                            store.clearFocusedSurface()
                        }
                    }

                ScrollView(.vertical, showsIndicators: true) {
                    OverlayThemeQuickPopoverView(store: store, onOpenSettings: onOpenSettings)
                }
                .frame(width: popoverWidth)
                .frame(maxHeight: maxHeight)
                .fixedSize(horizontal: false, vertical: true)
                .contentPanelSurface(cornerRadius: 16, elevation: 24)
                .trackOverlayFocusSurface(.modal, layerPriority: 54)
                .offset(x: x, y: y)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Modals Layer

private struct OverlayModalsLayer: View {
    let store: CanvasStore
    let onOpenSettings: () -> Void

    var body: some View {
        Group {
            if store.isNewCardTypePickerOpen {
                modalScrim {
                    store.isNewCardTypePickerOpen = false
                } content: {
                    CardTypePickerModalView(
                        store: store,
                        onSelectType: { selectedType in
                            store.isNewCardTypePickerOpen = false
                            _ = store.tryCreateCard(ofType: selectedType, openInEditor: true)
                        },
                        onDismiss: {
                            store.isNewCardTypePickerOpen = false
                        }
                    )
                }
            }

            if store.isNewProfilePromptOpen {
                modalScrim {
                    store.isNewProfilePromptOpen = false
                } content: {
                    NewProfileModalView(store: store) {
                        store.isNewProfilePromptOpen = false
                    }
                }
            }

            if store.isProfileManagementOpen {
                modalScrim {
                    store.isProfileManagementOpen = false
                } content: {
                    ManageProfilesModalView(store: store) {
                        store.isProfileManagementOpen = false
                    }
                }
            }

            if let blockedParents = store.deleteBlockedParents {
                modalScrim {
                    store.deleteBlockedParents = nil
                } content: {
                    DeleteBlockedModalView(
                        cardTitle: store.editingCard?.title ?? "this card",
                        parents: blockedParents,
                        onOpenParent: { parentId in
                            store.deleteBlockedParents = nil
                            store.openEditor(for: parentId, pushCurrentToBackStack: true)
                        },
                        onHideInstead: {
                            if let cardId = store.editingCardId {
                                store.setDedicatedVisibility(cardId: cardId, isVisible: false)
                            }
                            store.deleteBlockedParents = nil
                        },
                        onDismiss: {
                            store.deleteBlockedParents = nil
                        }
                    )
                }
            }

            if let confirmCardId = store.deleteConfirmationCardId,
               let targetCard = store.card(by: confirmCardId) {
                modalScrim {
                    store.deleteConfirmationCardId = nil
                } content: {
                    DeleteCardConfirmationModalView(
                        card: targetCard,
                        onConfirm: {
                            _ = store.deleteCard(cardId: targetCard.id)
                        },
                        onCancel: {
                            store.deleteConfirmationCardId = nil
                        }
                    )
                }
            }

            if store.isWorkspaceTrashOpen {
                modalScrim {
                    store.isWorkspaceTrashOpen = false
                } content: {
                    WorkspaceTrashModalView(
                        profileId: store.activeProfileId,
                        store: store,
                        onDismiss: { store.isWorkspaceTrashOpen = false }
                    )
                }
            }

            if let historyCardId = store.historyModalCardId {
                modalScrim {
                    store.historyModalCardId = nil
                } content: {
                    VersionHistoryModalView(
                        cardId: historyCardId,
                        store: store,
                        onDismiss: { store.historyModalCardId = nil }
                    )
                }
            }

            if let syncOffTarget = store.pendingSyncOffTarget {
                modalScrim {
                    store.pendingSyncOffTarget = nil
                } content: {
                    SyncOffConfirmationModalView(
                        target: syncOffTarget,
                        onConfirm: { choice in
                            store.confirmSyncOffChoice(choice)
                        },
                        onCancel: {
                            store.pendingSyncOffTarget = nil
                        }
                    )
                }
            }

            if store.isQuickJumpOpen {
                modalScrim {
                    store.isQuickJumpOpen = false
                } content: {
                    QuickJumpModalView(
                        store: store,
                        onPinCard: { cardId in
                            store.onTogglePinCard?(cardId)
                        },
                        onDismiss: {
                            store.isQuickJumpOpen = false
                        }
                    )
                }
            }

            if let aiTaskId = store.aiTaskManager.openResultWindowCardId,
               let aiTaskCard = store.card(by: aiTaskId) {
                modalScrim(surface: .aiTaskWindow(aiTaskCard.id)) {
                    store.aiTaskManager.closeResultWindow()
                    if case .aiTaskWindow = store.focusedSurface { store.clearFocusedSurface() }
                } content: {
                    AITaskResultWindowView(
                        card: aiTaskCard,
                        store: store,
                        onPinCard: { id in store.onTogglePinCard?(id) },
                        onDismiss: {
                            store.aiTaskManager.closeResultWindow()
                            if case .aiTaskWindow = store.focusedSurface { store.clearFocusedSurface() }
                        }
                    )
                }
            }

            if let aiChatId = store.aiQuickChatManager.expandedCardId,
               let aiChatCard = store.card(by: aiChatId) {
                modalScrim(surface: .aiChatWindow(aiChatCard.id)) {
                    store.aiQuickChatManager.minimize(cardId: aiChatId)
                    if case .aiChatWindow = store.focusedSurface { store.focusSurface(.card(aiChatId)) }
                } content: {
                    AIQuickChatWindowView(
                        card: aiChatCard,
                        store: store,
                        onPinCard: { id in store.onTogglePinCard?(id) }
                    )
                }
            }

            if let filler = store.activeFillerSession {
                modalScrim {
                    store.activeFillerSession = nil
                } content: {
                    InlineMergeTagFillerPopover(session: filler, store: store)
                }
            }

            if let launcherCardId = store.pendingLauncherConfirmCardId,
               let launcherCard = store.card(by: launcherCardId) {
                modalScrim {
                    store.pendingLauncherConfirmCardId = nil
                } content: {
                    LauncherConfirmModalView(
                        card: launcherCard,
                        onLaunch: {
                            store.pendingLauncherConfirmCardId = nil
                            store.executeLauncherCard(cardId: launcherCard.id)
                        },
                        onCancel: {
                            store.pendingLauncherConfirmCardId = nil
                        }
                    )
                }
            }

            if let limitKind = store.activeBasicLimitPrompt {
                modalScrim {
                    store.activeBasicLimitPrompt = nil
                } content: {
                    BasicLimitModalView(
                        limitKind: limitKind,
                        isSignedOut: store.accountUIState == .signedOut,
                        onUpgrade: {
                            store.activeBasicLimitPrompt = nil
                            onOpenSettings()
                        },
                        onDismiss: {
                            store.activeBasicLimitPrompt = nil
                        }
                    )
                }
            }

            if store.isStarterBoardsGalleryOpen || store.shouldShowFirstRunOnboarding {
                modalScrim {
                    store.markOnboardingCompleted()
                    store.isStarterBoardsGalleryOpen = false
                } content: {
                    OnboardingStarterBoardView(
                        store: store,
                        isFirstRun: !store.isStarterBoardsGalleryOpen && store.shouldShowFirstRunOnboarding,
                        onOpenSettings: onOpenSettings,
                        onDismiss: {
                            store.markOnboardingCompleted()
                            store.isStarterBoardsGalleryOpen = false
                        }
                    )
                }
            }

            if let externalImport = store.pendingExternalImportPayload {
                modalScrim {
                    store.pendingExternalImportPayload = nil
                } content: {
                    ImportPreviewSheet(
                        store: store,
                        payload: externalImport,
                        onCompleted: { res in
                            store.pendingExternalImportPayload = nil
                            store.showToast("Imported \(res.importedCardCount) cards")
                        },
                        onDismiss: {
                            store.pendingExternalImportPayload = nil
                        }
                    )
                }
            }

            if let firstSignIn = store.pendingFirstSignIn {
                modalScrim {
                    store.pendingFirstSignIn = nil
                } content: {
                    FirstSignInMergeModalView(
                        context: firstSignIn,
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
                }
            }
        }
    }

    @ViewBuilder
    private func modalScrim<Content: View>(
        surface: OverlayFocusedSurface = .modal,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .trackOverlayFocusSurface(.none, layerPriority: 55)
                .onTapGesture(perform: onDismiss)
            content()
                .trackOverlayFocusSurface(surface, layerPriority: 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Delete Confirmation & Delete-Blocked Modals (§13.2, A28)

private struct DeleteCardConfirmationModalView: View {
    let card: Card
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Delete “\(card.title)”?", systemImage: "trash")
                .font(.system(size: 15, weight: .semibold))
            Text("This removes the card and its canvas layout from this profile. Referenced child cards remain intact.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Delete Card", role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
        }
        .padding(18)
        .frame(width: 360)
        .contentPanelSurface(cornerRadius: 16, elevation: 22)
    }
}

private struct DeleteBlockedModalView: View {
    let cardTitle: String
    let parents: [BacklinkEntry]
    let onOpenParent: (UUID) -> Void
    let onHideInstead: () -> Void
    let onDismiss: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Cannot Delete Referenced Card", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.orange)

            Text("“\(cardTitle)” is referenced by \(parents.count) \(parents.count == 1 ? "card" : "cards"). Remove or replace those references first, or hide its dedicated card from the canvas instead.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(parents) { entry in
                        Button {
                            onOpenParent(entry.parentCard.id)
                        } label: {
                            HStack {
                                Text(entry.parentCard.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary)
                                if entry.occurrenceCount > 1 {
                                    Text("×\(entry.occurrenceCount)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(theme.accent)
                                }
                                Spacer()
                                Text("Open")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(theme.accent)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 160)

            HStack {
                Button("Hide Dedicated Card", action: onHideInstead)
                Spacer()
                Button("Close", action: onDismiss)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 420)
        .contentPanelSurface(cornerRadius: 16, elevation: 22)
    }
}

private struct LauncherConfirmModalView: View {
    let card: Card
    let onLaunch: () -> Void
    let onCancel: () -> Void

    var body: some View {
        let target = card.typePayload.launcherPayload?.target ?? ""
        VStack(alignment: .leading, spacing: 14) {
            Label("Launch “\(card.title)”?", systemImage: "arrow.up.forward.app")
                .font(.system(size: 15, weight: .semibold))
            Text("This launcher will open:\n\(target)")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .lineLimit(4)
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Launch", action: onLaunch)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 380)
        .contentPanelSurface(cornerRadius: 16, elevation: 22)
    }
}
