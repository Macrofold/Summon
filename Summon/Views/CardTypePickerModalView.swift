import SwiftUI

/// Compact, Raycast-inspired floating Card Type selector shown when creating a new card.
/// Ordered by Most Recent with instant typeahead filtering, keyboard navigation, and crisp visual cards.
struct CardTypePickerModalView: View {
    let store: CanvasStore
    let onSelectType: (CardType) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredIndex: Int?
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var orderedTypes: [CardType] {
        var result: [CardType] = []
        for recent in store.settings.recentCardTypes {
            if !result.contains(recent) {
                result.append(recent)
            }
        }
        for fallback in CardType.allCases where !result.contains(fallback) {
            result.append(fallback)
        }
        return result
    }

    private var filteredTypes: [CardType] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else {
            // Follow visual category order top-to-bottom so arrow keys never jump unpredictably across categories.
            return CardPickerCategory.allCases.flatMap { cat in
                orderedTypes.filter { CardBehaviorRegistry.descriptor(for: $0).pickerCategory == cat }
            }
        }
        return orderedTypes.filter { type in
            type.displayName.lowercased().contains(trimmed)
                || type.subtitle.lowercased().contains(trimmed)
                || type.searchKeywords.contains(trimmed)
        }
    }

    var body: some View {
        let items = filteredTypes
        let mostRecent = orderedTypes.first

        VStack(alignment: .leading, spacing: 14) {
            // Compact Header + Integrated Search Row
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("New Card")
                        .font(.system(size: 15, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                    Text("Choose a card type for \(store.activeProfile.name)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                }

                Spacer(minLength: 8)

                // Compact search filter pill
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.textTertiary)

                    TextField("Filter…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 126)
                        .focused($isSearchFocused)
                        .onSubmit {
                            if items.indices.contains(selectedIndex) {
                                onSelectType(items[selectedIndex])
                            }
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: max(7, theme.traits.controlCornerRadius - 1), style: .continuous)
                        .fill(theme.inputBackground.opacity(theme.isDark ? 0.72 : 0.88))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: max(7, theme.traits.controlCornerRadius - 1), style: .continuous)
                        .strokeBorder(theme.border, lineWidth: 0.9)
                )

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel new card")
            }

            // Crisp Fixed-Height Option Cards (never stretches vertically!)
            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.textTertiary)
                    Text("No card types match “\(query)”")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 126)
                .background(
                    RoundedRectangle(cornerRadius: max(10, theme.traits.cardCornerRadius - 2), style: .continuous)
                        .fill(theme.subtleFill.opacity(0.45))
                )
            } else {
                // Grouped 3-category responsive grid covering all 10 active MVP card types
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 10)], spacing: 10) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, type in
                                    cardTypeOptionTile(
                                        type: type,
                                        isSelected: index == selectedIndex,
                                        isHovered: index == hoveredIndex,
                                        isRecent: type == mostRecent
                                    )
                                    .onHover { hovering in
                                        hoveredIndex = hovering ? index : (hoveredIndex == index ? nil : hoveredIndex)
                                        if hovering { selectedIndex = index }
                                    }
                                }
                            }
                        } else {
                            ForEach(CardPickerCategory.allCases) { category in
                                let categoryTypes = items.filter { CardBehaviorRegistry.descriptor(for: $0).pickerCategory == category }
                                if !categoryTypes.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(category.displayName.uppercased())
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(theme.textTertiary)
                                            .padding(.horizontal, 2)
                                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 10)], spacing: 10) {
                                            ForEach(categoryTypes) { type in
                                                let flatIndex = items.firstIndex(of: type) ?? 0
                                                cardTypeOptionTile(
                                                    type: type,
                                                    isSelected: flatIndex == selectedIndex,
                                                    isHovered: flatIndex == hoveredIndex,
                                                    isRecent: type == mostRecent
                                                )
                                                .onHover { hovering in
                                                    hoveredIndex = hovering ? flatIndex : (hoveredIndex == flatIndex ? nil : hoveredIndex)
                                                    if hovering { selectedIndex = flatIndex }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 420)
            }

            // Clean Footer with Keyboard Keycap Hints
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    keycap("←")
                    keycap("→")
                    Text("Navigate")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                    keycap("↵")
                        .padding(.leading, 4)
                    Text("Create")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                    keycap("Esc")
                        .padding(.leading, 4)
                    Text("Close")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                }

                Spacer()

                Text("Card type is permanent")
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .padding(18)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .contentPanelSurface(cornerRadius: max(16, theme.traits.panelCornerRadius), elevation: 24)
        .onAppear {
            selectedIndex = 0
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.rightArrow) {
            guard !items.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard !items.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !items.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !items.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
            return .handled
        }
        .onKeyPress(.return) {
            if items.indices.contains(selectedIndex) {
                onSelectType(items[selectedIndex])
                return .handled
            }
            return .ignored
        }
    }

    @ViewBuilder
    private func cardTypeOptionTile(
        type: CardType,
        isSelected: Bool,
        isHovered: Bool,
        isRecent: Bool
    ) -> some View {
        let corner = max(11, theme.traits.cardCornerRadius - 2)
        let active = isSelected || isHovered

        Button {
            onSelectType(type)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? theme.accent : theme.accent.opacity(0.13))
                            .frame(width: 34, height: 34)
                        Image(systemName: type.badgeIconName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isSelected ? theme.accentText : theme.accent)
                    }

                    Spacer(minLength: 4)

                    if isRecent {
                        Text("Recent")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(theme.accent.opacity(0.13)))
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(type.displayName)
                        .font(.system(size: 13.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Text(type.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 126, maxHeight: 126, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(isSelected ? theme.accent.opacity(0.11) : theme.subtleFill.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accent : (isHovered ? theme.accent.opacity(0.45) : theme.border),
                        lineWidth: isSelected ? 1.6 : 0.85
                    )
            )
            .shadow(
                color: isSelected ? theme.accent.opacity(theme.isDark ? 0.22 : 0.12) : .clear,
                radius: 10,
                y: 4
            )
            .scaleEffect(reduceMotion ? 1.0 : (active ? 1.015 : 1.0))
            .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.82), value: active)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(type.displayName). \(type.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func keycap(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(theme.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(theme.border, lineWidth: 0.6)
            )
    }
}
