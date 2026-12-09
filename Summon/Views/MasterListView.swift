import SwiftUI
import AppKit

/// Dropdown card list anchored to the top Control Bar (replaces the always-on-screen floating Master List).
/// Supports live filtering, click-to-focus + canvas glow flash, canvas show/hide eye toggles, `+ Zone`, and `+ New`.
struct MasterListDropdownView: View {
    let store: CanvasStore
    let maxHeight: CGFloat

    @State private var searchQuery: String = ""
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var filteredCards: [Card] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = store.activeProfileCardsSorted
        guard !trimmed.isEmpty else { return all }
        return all.filter { card in
            card.title.lowercased().contains(trimmed)
                || card.cardDescription.lowercased().contains(trimmed)
                || card.cardType.displayName.lowercased().contains(trimmed)
        }
    }

    var body: some View {
        let scale = store.settings.readingTextScale
        let cards = filteredCards
        let totalCount = store.activeProfileCardsSorted.count

        VStack(spacing: 0) {
            // Header bar with title, count, + Zone, and + New Card
            headerBar(scale: scale, totalCount: totalCount)

            // Instant filter input
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                TextField("Filter cards in \(store.activeProfile.name)…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(LumenFontRegistry.uiFont(size: 12.5))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isSearchFocused)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .summonInputWell(isFocused: isSearchFocused, horizontalPadding: 9, verticalPadding: 6)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Divider().overlay(theme.border)

            // Scrollable virtualized card list preserving per-profile scroll position when unfiltered
            if totalCount == 0 {
                emptyProfileState(scale: scale)
                    .frame(height: 184)
            } else if cards.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20))
                        .foregroundStyle(theme.textTertiary)
                    Text("No cards match “\(searchQuery)”")
                        .font(AppTypography.secondary(scale))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(cards) { card in
                            MasterListRowView(card: card, store: store)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background {
                        if searchQuery.isEmpty {
                            ScrollPositionBridge(
                                profileId: store.activeProfileId,
                                savedOffset: store.activeProfile.masterListScrollOffset,
                                onOffsetChanged: { newOffset in
                                    store.commitMasterListScrollOffset(newOffset)
                                }
                            )
                        }
                    }
                }
                .frame(maxHeight: max(180, maxHeight - 104))
            }
        }
        .frame(width: 356)
        .fixedSize(horizontal: false, vertical: true)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
        .onDisappear {
            if store.highlightedCardId != nil {
                store.highlightedCardId = nil
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cards list for profile \(store.activeProfile.name)")
    }

    // MARK: - Header

    @ViewBuilder
    private func headerBar(scale: ReadingTextScale, totalCount: Int) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.iconAccent)
                Text("Cards")
                    .font(AppTypography.title(scale, traits: theme.traits))
                    .foregroundStyle(theme.textPrimary)
                Text("\(totalCount)")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .fill(theme.subtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .strokeBorder(theme.border, lineWidth: 1)
                    )
            }

            Spacer(minLength: 8)

            // + Zone quick button (`EXP08b`)
            Button {
                store.isMasterListDropdownOpen = false
                _ = store.createSpatialZone()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.dashed")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("Zone")
                }
            }
            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
            .summonTooltip("New Spatial Zone", subtitle: "Create an organizing backdrop container on the canvas")
            .accessibilityLabel("New Spatial Zone")

            // Single New Card action — opens unified Create New Card modal
            Button {
                store.isMasterListDropdownOpen = false
                store.isNewCardTypePickerOpen = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("New")
                }
            }
            .buttonStyle(SummonPrimaryButtonStyle(compact: true))
            .summonTooltip("New Card", subtitle: "Create a new card in \(store.activeProfile.name)")
            .accessibilityLabel("New Card")
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func emptyProfileState(scale: ReadingTextScale) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "square.on.square.dashed")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(theme.textTertiary)
            Text("No cards in \(store.activeProfile.name)")
                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                .foregroundStyle(theme.textPrimary)
            Text("Create a card to place on the canvas or manage from this list.")
                .font(AppTypography.secondary(scale, traits: theme.traits))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            Button {
                store.isMasterListDropdownOpen = false
                store.isNewCardTypePickerOpen = true
            } label: {
                Label("New Card", systemImage: "plus")
            }
            .buttonStyle(SummonPrimaryButtonStyle(compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(14)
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
        let isPinned = store.pinnedCardIds.contains(card.id)
        let glowColor = ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex)
        let displayTitle: String = {
            let trimmed = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Untitled \(card.cardType.displayName)" : trimmed
        }()
        let aiProviderId: String? = {
            switch card.cardType {
            case .aiTask: return card.typePayload.aiTaskPayload?.providerId ?? "agent:claude-code"
            case .aiChat: return card.typePayload.aiChatPayload?.providerId ?? "agent:claude-code"
            default: return nil
            }
        }()

        HStack(alignment: .center, spacing: 8) {
            // Clicking a card in the Cards dropdown brings it forward (raising its pinned window if pinned,
            // or showing it on canvas if hidden) and flashes its glow so clicking never silently does nothing.
            Button {
                if isPinned {
                    store.onPinCard?(card.id)
                } else {
                    if !card.isDedicatedVisible {
                        store.setDedicatedVisibility(cardId: card.id, isVisible: true)
                    }
                    store.bringCardToFront(cardId: card.id)
                    store.flashCardGlow(cardId: card.id)
                    _ = store.focusSurface(.card(card.id))
                }
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    CardVisualBadgeView(card: card, store: store, style: .listRow)
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: card.cardType.badgeIconName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isRunning ? glowColor : theme.textTertiary)

                            if let aiProviderId {
                                PlatformBrandLogoView(providerId: aiProviderId, size: 13)
                            }

                            Text(displayTitle)
                                .font(AppTypography.bodyMedium(scale, traits: theme.traits))
                                .foregroundStyle(card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? theme.textSecondary : theme.textPrimary)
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
                .padding(.leading, 8)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .summonTooltip(card.displayTitle, subtitle: card.hasDescription ? card.cardDescription : "Click to focus this card on the canvas")

            // Edit button: visible on hover/focus and always reachable by VoiceOver/keyboard (§11, §14.1)
            Button {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isHovering || isRowFocused ? 0.08 : 0.0))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isRowFocused || isEditing ? 1.0 : 0.001)
            .summonTooltip("Edit “\(card.displayTitle)”")
            .accessibilityLabel("Edit \(card.displayTitle)")

            if !store.isCardEffectivelySynced(card) {
                Image(systemName: "icloud.slash")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                    .summonTooltip("Sync to the cloud (Off)", subtitle: "Stored locally on this Mac only")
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
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 8)
            .summonTooltip(card.isDedicatedVisible ? "Hide from canvas" : "Show on canvas", subtitle: card.isDedicatedVisible ? "Keep in list only" : "Display dedicated card on canvas")
            .accessibilityLabel("Show dedicated card for \(card.displayTitle)")
            .accessibilityValue(card.isDedicatedVisible ? "Visible on canvas" : "List only")
        }
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(rowBackground(isEditing: isEditing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isRowFocused || isEditing || store.focusedSurface == .card(card.id) ? theme.accent.opacity(0.55) : Color.clear,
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
        .accessibilityLabel(card.hasDescription ? "\(card.displayTitle). \(card.cardDescription)" : card.displayTitle)
        .contextMenu {
            Button(isPinned ? "Unpin from Desktop" : "Pin to Desktop") {
                store.onTogglePinCard?(card.id)
            }
            Button("Edit Card…") {
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            }
            Divider()
            Button("Version History…") {
                store.historyModalCardId = card.id
            }
            Button(store.isCardSyncEnabled(card.id) ? "Turn Off Cloud Sync…" : "Sync to the Cloud") {
                store.requestToggleCardSync(cardId: card.id, enabled: !store.isCardSyncEnabled(card.id))
            }
            .disabled(!store.isProfileSyncEnabled(card.profileId))
            Divider()
            Button("Delete Card", role: .destructive) {
                store.requestDeleteCard(cardId: card.id)
            }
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
            SummonMonoEyebrow(text: "Profiles")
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
                                    .foregroundStyle(theme.iconAccent)
                                    .frame(width: 14)
                                Text(profile.name)
                                    .font(LumenFontRegistry.uiFont(size: 12.5, weight: isActive ? .semibold : .regular))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(store.cardCount(for: profile.id))")
                                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .fill(isSelected ? theme.subtleFill : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                    .strokeBorder(isSelected ? theme.border : Color.clear, lineWidth: 1)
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

            Divider().overlay(theme.border)

            Button {
                store.isProfileSwitcherOpen = false
                store.isNewProfilePromptOpen = true
            } label: {
                Label("New Profile…", systemImage: "plus")
                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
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
                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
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
                    .font(LumenFontRegistry.uiFont(size: 12, weight: .medium))
                    .foregroundStyle(theme.iconAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .frame(width: 248)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 22)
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
