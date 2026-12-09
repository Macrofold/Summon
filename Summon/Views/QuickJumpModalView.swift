import SwiftUI
import AppKit

/// Overlay Quick-Jump Command Palette (`⌘K`, `EXP08a`) searching across `Current Profile` or `All Profiles`
/// in `< 15 ms` at 3,000 cards with recency boost and instant `Enter`/`⌥Enter`/`⌘E`/`⌘P`/`⌘L`/`Esc` actions.
struct QuickJumpModalView: View {
    let store: CanvasStore
    let onPinCard: (UUID) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var searchAllProfiles: Bool = false
    @State private var selectedIndex: Int = 0
    @State private var cachedResults: [QuickJumpEntry] = []
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    struct QuickJumpEntry: Identifiable {
        let card: Card
        let profileName: String
        let isOtherProfile: Bool
        var id: UUID { card.id }
    }

    private func recomputeResults() -> [QuickJumpEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let profileNames = Dictionary(uniqueKeysWithValues: store.profiles.map { ($0.id, $0.name) })

        if trimmed.isEmpty {
            let scopedCards: [Card] = searchAllProfiles
                ? Array(store.cardsById.values)
                : store.activeProfileCardsSorted

            // Boost up to 6 most recently activated cards at the top when query is empty (single sort pass).
            let recentRank = Dictionary(uniqueKeysWithValues: store.recentActivatedCardIds.prefix(6).enumerated().map { ($1, $0) })
            let ordered = scopedCards.sorted { a, b in
                let ra = recentRank[a.id] ?? Int.max
                let rb = recentRank[b.id] ?? Int.max
                if ra != rb { return ra < rb }
                return Card.compareByTitleAndID(a, b)
            }
            return ordered.prefix(40).map { card in
                QuickJumpEntry(
                    card: card,
                    profileName: profileNames[card.profileId] ?? "Profile",
                    isOtherProfile: card.profileId != store.activeProfileId
                )
            }
        }

        if !searchAllProfiles {
            let matches = store.searchActiveProfile(query: trimmed, sourceCardId: nil)
            return matches.prefix(40).map { m in
                QuickJumpEntry(
                    card: m.card,
                    profileName: store.activeProfile.name,
                    isOtherProfile: false
                )
            }
        }

        // Cross-profile search reusing cached per-profile SearchEngine indexes (< 12 ms at 3,000 cards)
        var combined: [(rank: CardSearchResult, entry: QuickJumpEntry)] = []
        for profile in store.profiles {
            let matches = store.searchProfile(profileId: profile.id, query: trimmed)
            for m in matches {
                combined.append((
                    m,
                    QuickJumpEntry(
                        card: m.card,
                        profileName: profile.name,
                        isOtherProfile: profile.id != store.activeProfileId
                    )
                ))
            }
        }
        combined.sort { a, b in
            let ta = a.rank.tier?.rawValue ?? 99
            let tb = b.rank.tier?.rawValue ?? 99
            if ta != tb { return ta < tb }
            if a.entry.isOtherProfile != b.entry.isOtherProfile { return !a.entry.isOtherProfile }
            return Card.compareByTitleAndID(a.rank.card, b.rank.card)
        }
        return combined.prefix(40).map(\.entry)
    }

    var body: some View {
        let items = cachedResults
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(theme.iconAccent)
                TextField("Jump to any card…", text: $query)
                    .textFieldStyle(.plain)
                    .font(LumenFontRegistry.uiFont(size: 14))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isSearchFocused)
                    .onSubmit {
                        if let entry = items[safe: selectedIndex] {
                            execute(entry: entry, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                        }
                    }

                SummonSegmentedControl(
                    options: [false, true],
                    selection: $searchAllProfiles,
                    label: { $0 ? "All Profiles" : "Current" },
                    compact: true
                )
                .frame(width: 158)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().overlay(theme.border)

            if items.isEmpty {
                Text("No matching cards")
                    .font(LumenFontRegistry.uiFont(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                                let selected = idx == selectedIndex
                                Button {
                                    execute(entry: entry, skipAutoPaste: NSEvent.modifierFlags.contains(.option))
                                } label: {
                                    HStack(spacing: 10) {
                                        LumenCardTypeIcon(
                                            cardType: entry.card.cardType,
                                            size: 14,
                                            color: selected ? theme.iconAccent : theme.textSecondary
                                        )
                                        .frame(width: 20)

                                        if entry.card.cardType == .aiTask || entry.card.cardType == .aiChat {
                                            let pid = entry.card.typePayload.aiTaskPayload?.providerId
                                                ?? entry.card.typePayload.aiChatPayload?.providerId
                                                ?? "agent:claude-code"
                                            PlatformBrandLogoView(providerId: pid, size: 15)
                                        }

                                        VStack(alignment: .leading, spacing: 1.5) {
                                            let trimmedTitle = entry.card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                                            Text(trimmedTitle.isEmpty ? "Untitled \(entry.card.cardType.displayName)" : trimmedTitle)
                                                .font(LumenFontRegistry.uiFont(size: 13, weight: .semibold))
                                                .foregroundStyle(trimmedTitle.isEmpty ? theme.textSecondary : theme.textPrimary)
                                                .lineLimit(1)
                                            if !entry.card.cardDescription.isEmpty {
                                                Text(entry.card.cardDescription)
                                                    .font(LumenFontRegistry.uiFont(size: 11))
                                                    .foregroundStyle(theme.textSecondary)
                                                    .lineLimit(1)
                                            }
                                        }

                                        Spacer()

                                        if entry.isOtherProfile {
                                            SummonTagPill(text: entry.profileName)
                                        }

                                        Text(entry.card.cardType.displayName.uppercased())
                                            .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                            .tracking(0.5)
                                            .foregroundStyle(theme.textTertiary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                                            .fill(selected ? theme.subtleFill : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                                            .strokeBorder(selected ? theme.border : Color.clear, lineWidth: 1)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(entry.id)
                                .onHover { inside in
                                    if inside { selectedIndex = idx }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 300)
                    .onChange(of: selectedIndex) { _, newIdx in
                        if let entry = items[safe: newIdx] {
                            proxy.scrollTo(entry.id, anchor: .center)
                        }
                    }
                }
            }

            Divider().overlay(theme.border)
            HStack(spacing: 12) {
                Text("↵ Activate · ⌥↵ Copy · ⌘E Edit · ⌘P Pin · ⌘L Lock Profile")
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .regular))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                SummonKeycapView(label: "Esc", height: 19)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(theme.panelHeader)
        }
        .frame(width: 540)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
        .onAppear {
            selectedIndex = 0
            cachedResults = recomputeResults()
            DispatchQueue.main.async { isSearchFocused = true }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
            cachedResults = recomputeResults()
        }
        .onChange(of: searchAllProfiles) { _, _ in
            selectedIndex = 0
            cachedResults = recomputeResults()
        }
        .onChange(of: store.activeProfileId) { _, _ in
            cachedResults = recomputeResults()
        }
        .onChange(of: store.totalCardCount) { _, _ in
            cachedResults = recomputeResults()
        }
        .onKeyPress(.downArrow) {
            if !items.isEmpty { selectedIndex = (selectedIndex + 1) % items.count }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !items.isEmpty { selectedIndex = (selectedIndex - 1 + items.count) % items.count }
            return .handled
        }
        .onKeyPress(keys: [.return]) { press in
            // SwiftUI `TextField.onSubmit` does not fire on Option+Return (`⌥↵`), so intercept it here.
            guard press.modifiers.contains(.option), let entry = items[safe: selectedIndex] else {
                return .ignored
            }
            execute(entry: entry, skipAutoPaste: true)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "eEpPlL")) { press in
            guard press.modifiers.contains(.command) else { return .ignored }
            let ch = press.characters.lowercased()
            if ch == "l" {
                store.isProfileLocked.toggle()
                return .handled
            }
            guard let entry = items[safe: selectedIndex] else { return .ignored }
            if ch == "e" {
                if entry.isOtherProfile { store.switchProfile(to: entry.card.profileId) }
                onDismiss()
                store.openEditor(for: entry.card.id, pushCurrentToBackStack: false)
                return .handled
            }
            if ch == "p" {
                onDismiss()
                onPinCard(entry.card.id)
                return .handled
            }
            return .ignored
        }
    }

    private func execute(entry: QuickJumpEntry, skipAutoPaste: Bool) {
        if entry.isOtherProfile {
            store.switchProfile(to: entry.card.profileId)
        }
        onDismiss()
        store.activateCard(cardId: entry.card.id, skipAutoPaste: skipAutoPaste)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
