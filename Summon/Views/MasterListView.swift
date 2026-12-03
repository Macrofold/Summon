import SwiftUI
import AppKit

/// Movable, independently resizable floating master list containing every card in the active profile (§11, §2.3).
struct MasterListView: View {
    let store: CanvasStore
    let displayFrame: CGRect

    @State private var isDragging = false
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?
    @State private var liveOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?

    @Environment(\.resolvedTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    private var currentFrame: CGRect {
        if let liveFrame { return liveFrame }
        return CGRect(
            origin: liveOrigin ?? displayFrame.origin,
            size: displayFrame.size
        )
    }

    var body: some View {
        let frame = currentFrame
        let scale = store.settings.readingTextScale

        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                // Header: adaptive glass navigation surface + drag area + Profile Switcher + New Card (§6.1, §11)
                headerBar(scale: scale)

                Divider()
                    .opacity(theme.isDark ? 0.5 : 0.7)

                // Scrollable virtualized card list preserving per-profile scroll position (§11, §14.2)
                if store.activeProfileCardsSorted.isEmpty {
                    emptyProfileState(scale: scale)
                } else {
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(store.activeProfileCardsSorted) { card in
                                MasterListRowView(card: card, store: store)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            ScrollPositionBridge(
                                profileId: store.activeProfileId,
                                savedOffset: store.activeProfile.masterListScrollOffset,
                                onOffsetChanged: { newOffset in
                                    store.commitMasterListScrollOffset(newOffset)
                                }
                            )
                        )
                    }
                }
            }
            .frame(width: frame.width, height: frame.height)
            .contentPanelSurface(elevation: 20, isFocused: store.focusedSurface == .masterList)

            // Native macOS 8-edge & corner invisible window resize perimeter (with Shift-to-grid snap)
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if !isResizing {
                        isResizing = true
                        resizeStartFrame = frame
                        activeResizeEdge = edge
                    }
                    lastResizeDelta = delta
                    applyMasterResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveFrame {
                        store.commitMasterListFrame(finalFrame)
                    }
                    isResizing = false
                    resizeStartFrame = nil
                    activeResizeEdge = nil
                    liveFrame = nil
                    store.activeSnapPoint = nil
                    store.isShiftSnappingActive = false
                }
            )
        }
        .frame(width: frame.width, height: frame.height)
        .trackOverlayFocusSurface(.masterList, layerPriority: 20)
        .onChange(of: store.isShiftSnappingActive) { _, shiftHeld in
            if isDragging, let raw = rawDragOrigin {
                let snapped = shiftHeld ? GeometryAdapter.snapToGrid(raw) : raw
                let clamped = GeometryAdapter.clampedDragOrigin(
                    snapped,
                    size: currentFrame.size,
                    usableSize: store.usableCanvasSize
                )
                liveOrigin = clamped
                store.activeSnapPoint = shiftHeld ? clamped : nil
            } else if isResizing, let edge = activeResizeEdge {
                applyMasterResize(edge: edge, delta: lastResizeDelta, shiftHeld: shiftHeld)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Master list for profile \(store.activeProfile.name)")
        .offset(x: frame.minX, y: frame.minY)
    }

    // MARK: - Header & Profile Switcher (§2.3, §11)

    @ViewBuilder
    private func headerBar(scale: ReadingTextScale) -> some View {
        HStack(spacing: 8) {
            // Active profile switcher button (clicking does NOT start a drag; renders via in-overlay popover layer)
            Button {
                store.toggleProfileSwitcher(from: .masterList)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(store.activeProfile.name)
                        .font(AppTypography.title(scale, traits: theme.traits))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .adaptiveGlassControl()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            .help("Switch or manage profiles")
            .accessibilityLabel("Profile switcher, active profile \(store.activeProfile.name)")

            // Unoccupied draggable grip space (§11) — fixed height so it never steals vertical space from the card list
            Color.clear
                .frame(minWidth: 8, maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                .contentShape(Rectangle())
                .gesture(masterListDragGesture(baseFrame: currentFrame))

            // + Zone quick button (`EXP08b`)
            Button {
                _ = store.createSpatialZone()
            } label: {
                Image(systemName: "rectangle.dashed.badge.record")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .adaptiveGlassControl(cornerRadius: 8)
            }
            .buttonStyle(.plain)
            .help("Create a new Spatial Zone on the canvas")
            .accessibilityLabel("New Spatial Zone")

            // Single New Card action — opens Card Type selector (§6.5, §11)
            Button {
                store.isNewCardTypePickerOpen = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                    Text("New")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .adaptiveGlassControl(cornerRadius: 8)
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            .help("Create a new card in \(store.activeProfile.name)")
            .accessibilityLabel("New Card")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            theme.panelHeader.opacity(theme.effectiveMaterialStyle.usesFrostedBackdrop ? 0.42 : 0.96)
                .gesture(masterListDragGesture(baseFrame: currentFrame))
        )
    }

    @ViewBuilder
    private func emptyProfileState(scale: ReadingTextScale) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "square.on.square.dashed")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No cards in \(store.activeProfile.name)")
                .font(AppTypography.bodyMedium(scale))
                .foregroundStyle(.primary)
            Text("Create a card to place on the canvas or keep in this list.")
                .font(AppTypography.secondary(scale))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            Button {
                store.isNewCardTypePickerOpen = true
            } label: {
                Label("New Card", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    // MARK: - Drag & Shift-Snap / Resize Gestures (§5.2, §11)

    private func applyMasterResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        if store.isShiftSnappingActive != shiftHeld {
            store.isShiftSnappingActive = shiftHeld
        }
        let resized = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: Profile.minimumMasterListSize,
            usableSize: store.usableCanvasSize,
            snapToGrid: shiftHeld
        )
        liveFrame = resized
        store.activeSnapPoint = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
    }

    private func masterListDragGesture(baseFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartOrigin = baseFrame.origin
                }
                if let start = dragStartOrigin {
                    let raw = CGPoint(
                        x: start.x + value.translation.width,
                        y: start.y + value.translation.height
                    )
                    rawDragOrigin = raw
                    let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                    if store.isShiftSnappingActive != shiftHeld {
                        store.isShiftSnappingActive = shiftHeld
                    }
                    let snapped = shiftHeld ? GeometryAdapter.snapToGrid(raw) : raw
                    let clamped = GeometryAdapter.clampedDragOrigin(
                        snapped,
                        size: baseFrame.size,
                        usableSize: store.usableCanvasSize
                    )
                    liveOrigin = clamped
                    store.activeSnapPoint = shiftHeld ? clamped : nil
                }
            }
            .onEnded { _ in
                if let finalOrigin = liveOrigin {
                    store.commitMasterListFrame(CGRect(origin: finalOrigin, size: baseFrame.size))
                }
                isDragging = false
                dragStartOrigin = nil
                rawDragOrigin = nil
                liveOrigin = nil
                store.activeSnapPoint = nil
                store.isShiftSnappingActive = false
            }
    }
}

/// Attaches to SwiftUI's underlying `NSScrollView` to accurately persist and restore each profile's scroll position (§2.2, §11).
private struct ScrollPositionBridge: NSViewRepresentable {
    let profileId: UUID
    let savedOffset: Double
    let onOffsetChanged: (Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onOffsetChanged: onOffsetChanged)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            context.coordinator.attachIfNeeded(from: view, profileId: profileId, savedOffset: savedOffset)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onOffsetChanged = onOffsetChanged
        DispatchQueue.main.async {
            context.coordinator.attachIfNeeded(from: nsView, profileId: profileId, savedOffset: savedOffset)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var onOffsetChanged: (Double) -> Void
        private weak var observedClipView: NSClipView?
        nonisolated(unsafe) private var observer: NSObjectProtocol?
        private var lastRestoredProfileId: UUID?
        private var isRestoring = false

        init(onOffsetChanged: @escaping (Double) -> Void) {
            self.onOffsetChanged = onOffsetChanged
        }

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func attachIfNeeded(from anchorView: NSView, profileId: UUID, savedOffset: Double) {
            guard let scrollView = anchorView.enclosingScrollView else { return }
            let clipView = scrollView.contentView

            if observedClipView !== clipView {
                if let observer {
                    NotificationCenter.default.removeObserver(observer)
                }
                observedClipView = clipView
                clipView.postsBoundsChangedNotifications = true
                observer = NotificationCenter.default.addObserver(
                    forName: NSView.boundsDidChangeNotification,
                    object: clipView,
                    queue: .main
                ) { [weak self, weak clipView] _ in
                    Task { @MainActor [weak self, weak clipView] in
                        guard let self, let clipView, !self.isRestoring else { return }
                        let y = Double(max(0, clipView.bounds.origin.y))
                        self.onOffsetChanged(y)
                    }
                }
            }

            if lastRestoredProfileId != profileId {
                lastRestoredProfileId = profileId
                isRestoring = true
                let docHeight = scrollView.documentView?.frame.height ?? 0
                let maxScroll = max(0, docHeight - clipView.bounds.height)
                let clampedY = min(max(0, CGFloat(savedOffset)), maxScroll)
                clipView.scroll(to: NSPoint(x: 0, y: clampedY))
                scrollView.reflectScrolledClipView(clipView)
                DispatchQueue.main.async { [weak self] in
                    self?.isRestoring = false
                }
            }
        }
    }
}

// MARK: - Master List Row (§11, §12, A22, A25)

private struct MasterListRowView: View {
    let card: Card
    let store: CanvasStore

    @State private var isHovering = false
    @FocusState private var isRowFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let scale = store.settings.readingTextScale
        let isEditing = (store.editingCardId == card.id)
        let isJustCopied = (store.copiedToast?.cardId == card.id)
        let runtimeBadge = store.runtimeBadgeState(for: card)
        let isRunning = (runtimeBadge == .running)
        let isPinned = (store.localCardOverrides[card.id]?.pinnedState?.isPinned == true)
        let glowColor = ColorPalette.color(fromHex: store.settings.runningGlowColorHex)
        let actionLabel = CardBehaviorRegistry.primaryActionAccessibilityLabel(for: card.cardType)

        HStack(alignment: .center, spacing: 8) {
            // Clickable body activates the card according to its CardType
            Button {
                store.activateCard(cardId: card.id, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    CardVisualBadgeView(card: card, imageStore: store.imageStore, style: .listRow)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: card.cardType.badgeIconName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isRunning ? glowColor : theme.textTertiary)

                            Text(card.title)
                                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)

                            switch runtimeBadge {
                            case .running:
                                Circle()
                                    .fill(glowColor)
                                    .frame(width: 6, height: 6)
                                    .shadow(color: glowColor.opacity(0.75), radius: 3)
                            case .needsInput:
                                Text("Needs input")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                            case .finishedUnread:
                                Text("✓ Ready")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.green.opacity(0.16)))
                            case .idle:
                                EmptyView()
                            }

                            if isJustCopied {
                                Label("Copied", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(theme.accent)
                            }
                        }

                        if card.hasDescription {
                            Text(card.cardDescription)
                                .font(AppTypography.secondary(scale, traits: theme.traits))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(card.hasDescription ? "\(card.title)\n\(card.cardDescription)" : "\(actionLabel): “\(card.title)”")

            // Edit button: visible on hover/focus and always reachable by VoiceOver/keyboard (§11, §14.1)
            Button {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isHovering || isRowFocused ? 0.08 : 0.0))
                    )
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isRowFocused || isEditing ? 1.0 : 0.001)
            .help("Edit “\(card.title)”")
            .accessibilityLabel("Edit \(card.title)")

            if !store.isCardEffectivelySynced(card) {
                Image(systemName: "icloud.slash")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                    .help("Local Only — stays on this computer")
                    .accessibilityLabel("Local Only")
            }

            // Persistent in-row Show dedicated card toggle — never copies, deletes, or opens Edit (§11, A25)
            Button {
                store.toggleDedicatedVisibility(cardId: card.id)
            } label: {
                Image(systemName: card.isDedicatedVisible ? "eye" : "eye.slash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(card.isDedicatedVisible ? theme.accent : theme.textTertiary)
                    .frame(width: 26, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(card.isDedicatedVisible ? theme.accent.opacity(0.14) : theme.subtleFill)
                    )
            }
            .buttonStyle(.plain)
            .help(card.isDedicatedVisible ? "Hide dedicated card on canvas" : "Show dedicated card on canvas")
            .accessibilityLabel("Show dedicated card for \(card.title)")
            .accessibilityValue(card.isDedicatedVisible ? "Visible on canvas" : "List only")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(rowBackground(isEditing: isEditing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isRowFocused || isEditing ? theme.accent.opacity(0.55) : Color.clear,
                    lineWidth: 1.2
                )
        )
        .onHover { hovering in
            isHovering = hovering
            updateCanvasHighlight(active: hovering || isRowFocused)
        }
        .focusEffectDisabled()
        .focused($isRowFocused)
        .onChange(of: isRowFocused) { _, focused in
            updateCanvasHighlight(active: isHovering || focused)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(card.hasDescription ? "\(card.title). \(card.cardDescription)" : card.title)
        .contextMenu {
            Button(isPinned ? "Unpin Floating Window" : "Pin as Floating Window") {
                store.onTogglePinCard?(card.id)
            }
            Button("Edit Card…") {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            }
            Divider()
            Button("Version History…") {
                store.historyModalCardId = card.id
            }
            Button(store.isCardSyncEnabled(card.id) ? "Turn Off Sync…" : "Turn On Sync") {
                store.requestToggleCardSync(cardId: card.id, enabled: !store.isCardSyncEnabled(card.id))
            }
            .disabled(!store.isProfileSyncEnabled(card.profileId))
        }
    }

    private func updateCanvasHighlight(active: Bool) {
        // Highlight ONLY displayed dedicated cards; list-only rows stay list-only (§11, A22, A23)
        if active && card.isDedicatedVisible {
            store.highlightedCardId = card.id
        } else if !active && store.highlightedCardId == card.id {
            store.highlightedCardId = nil
        }
    }

    private func rowBackground(isEditing: Bool) -> Color {
        if isEditing { return theme.accent.opacity(0.14) }
        if isHovering || isRowFocused { return theme.subtleFill }
        return Color.clear
    }
}

// MARK: - Scrollable Keyboard-Navigable Profile Switcher Popover (§2.3)

struct ProfileSwitcherPopoverView: View {
    let store: CanvasStore
    @State private var selectedIndex: Int = 0
    @FocusState private var isListFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let profiles = store.profiles

        VStack(alignment: .leading, spacing: 4) {
            Text("Profiles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.top, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(profiles.enumerated()), id: \.element.id) { index, profile in
                        let isActive = (profile.id == store.activeProfileId)
                        let isSelected = (index == selectedIndex)
                        Button {
                            store.isProfileSwitcherOpen = false
                            store.switchProfile(to: profile.id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isActive ? "checkmark" : "")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 14)
                                Text(profile.name)
                                    .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(store.cardCount(for: profile.id))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? theme.accent.opacity(0.14) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering { selectedIndex = index }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .frame(maxHeight: 210)

            Divider()

            Button {
                store.isProfileSwitcherOpen = false
                store.isNewProfilePromptOpen = true
            } label: {
                Label("New Profile…", systemImage: "plus")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.isProfileSwitcherOpen = false
                store.isProfileManagementOpen = true
            } label: {
                Label("Manage Profiles…", systemImage: "slider.horizontal.3")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                store.isProfileSwitcherOpen = false
                store.isStarterBoardsGalleryOpen = true
            } label: {
                Label("Browse Starter Boards…", systemImage: "sparkles.rectangle.stack")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .frame(width: 248)
        .contentPanelSurface(cornerRadius: 13, elevation: 22)
        .focusable()
        .focusEffectDisabled()
        .focused($isListFocused)
        .onAppear {
            if let activeIdx = profiles.firstIndex(where: { $0.id == store.activeProfileId }) {
                selectedIndex = activeIdx
            }
            DispatchQueue.main.async {
                isListFocused = true
            }
        }
        .onKeyPress(.downArrow) {
            if !profiles.isEmpty {
                selectedIndex = (selectedIndex + 1) % profiles.count
            }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !profiles.isEmpty {
                selectedIndex = (selectedIndex - 1 + profiles.count) % profiles.count
            }
            return .handled
        }
        .onKeyPress(.return) {
            if profiles.indices.contains(selectedIndex) {
                store.isProfileSwitcherOpen = false
                store.switchProfile(to: profiles[selectedIndex].id)
            }
            return .handled
        }
    }
}
