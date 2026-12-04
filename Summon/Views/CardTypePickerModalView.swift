import SwiftUI

private struct CardTypeTileFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CardType: CGRect] { [:] }

    static func reduce(value: inout [CardType: CGRect], nextValue: () -> [CardType: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct CardPickerHoverBubbleSizeKey: PreferenceKey {
    static var defaultValue: CGSize { CGSize(width: 268, height: 84) }

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

private struct HoverPopoverCaretShape: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

/// Compact 3-column floating Card Type selector shown when creating a new card.
/// Ordered by Most Recent within categories with instant typeahead filtering, 2D keyboard navigation,
/// zero border clipping, and an instant custom-designed hover preview card for descriptions.
struct CardTypePickerModalView: View {
    let store: CanvasStore
    let onSelectType: (CardType) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredType: CardType?
    @State private var tileFrames: [CardType: CGRect] = [:]
    @State private var modalSize: CGSize = CGSize(width: 536, height: 420)
    @State private var hoverBubbleSize: CGSize = CGSize(width: 268, height: 84)
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columnsPerRow: Int = 3
    private let gridColumns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let pickerCoordinateSpace = "cardTypePickerModalSpace"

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

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Grouped sections matching visual row structure so 3-column Up/Down navigation matches what is on screen.
    private var visualSections: [(id: String, title: String?, types: [CardType])] {
        if !trimmedQuery.isEmpty {
            let matches = orderedTypes.filter { type in
                type.displayName.lowercased().contains(trimmedQuery)
                    || type.subtitle.lowercased().contains(trimmedQuery)
                    || type.searchKeywords.contains(trimmedQuery)
            }
            return matches.isEmpty ? [] : [(id: "matches", title: nil, types: matches)]
        }
        return CardPickerCategory.allCases.compactMap { category in
            let types = orderedTypes.filter { CardBehaviorRegistry.descriptor(for: $0).pickerCategory == category }
            return types.isEmpty ? nil : (id: category.id, title: category.displayName, types: types)
        }
    }

    private var visualRows: [[CardType]] {
        visualSections.flatMap { section in
            stride(from: 0, to: section.types.count, by: columnsPerRow).map { start in
                Array(section.types[start..<min(start + columnsPerRow, section.types.count)])
            }
        }
    }

    private var filteredTypes: [CardType] {
        visualSections.flatMap(\.types)
    }

    var body: some View {
        let items = filteredTypes
        let sections = visualSections
        let mostRecent = orderedTypes.first
        let modalWidth = min(536, max(380, store.usableCanvasSize.width - 48))
        let maxScrollHeight = min(460, max(220, store.usableCanvasSize.height - 210))

        VStack(alignment: .leading, spacing: 12) {
            // Compact Header + Integrated Search Row
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("New Card")
                        .font(.system(size: 15, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                    Text("Choose a card type for \(store.activeProfile.name)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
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
                        .frame(width: 132)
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

            // 3-Per-Row Compact Card Type Grid (padded inside ScrollView so strokes and shadows never clip)
            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.textTertiary)
                    Text("No card types match “\(query)”")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .background(
                    RoundedRectangle(cornerRadius: max(10, theme.traits.cardCornerRadius - 2), style: .continuous)
                        .fill(theme.subtleFill.opacity(0.45))
                )
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(sections, id: \.id) { section in
                            VStack(alignment: .leading, spacing: 6) {
                                if let title = section.title {
                                    Text(title.uppercased())
                                        .font(.system(size: 10, weight: .semibold))
                                        .tracking(0.4)
                                        .foregroundStyle(theme.textTertiary)
                                        .padding(.horizontal, 2)
                                }
                                LazyVGrid(columns: gridColumns, spacing: 8) {
                                    ForEach(section.types) { type in
                                        let flatIndex = items.firstIndex(of: type) ?? 0
                                        cardTypeOptionTile(
                                            type: type,
                                            isSelected: flatIndex == selectedIndex,
                                            isHovered: hoveredType == type,
                                            isRecent: type == mostRecent
                                        )
                                        .background(
                                            GeometryReader { geo in
                                                Color.clear.preference(
                                                    key: CardTypeTileFramePreferenceKey.self,
                                                    value: [type: geo.frame(in: .named(pickerCoordinateSpace))]
                                                )
                                            }
                                        )
                                        .onHover { hovering in
                                            if hovering {
                                                hoveredType = type
                                                selectedIndex = flatIndex
                                            } else if hoveredType == type {
                                                hoveredType = nil
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // Generous inner margin inside ScrollView prevents left/right/vertical border clipping.
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: maxScrollHeight)
                .padding(.horizontal, -4)
            }

            // Clean Footer with Keyboard Keycap Hints
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    keycap("←")
                    keycap("→")
                    keycap("↑")
                    keycap("↓")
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

                Text("Hover a card for details")
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textTertiary)
            }
        }
        .padding(18)
        .frame(width: modalWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { modalSize = geo.size }
                    .onChange(of: geo.size) { _, newSize in modalSize = newSize }
            }
        )
        .contentPanelSurface(cornerRadius: max(16, theme.traits.panelCornerRadius), elevation: 24)
        // Instant custom UI hover-over placed OUTSIDE the clipped panel & ScrollView so it never clips
        .overlay(alignment: .topLeading) {
            if let hoveredType, let tileRect = tileFrames[hoveredType] {
                instantHoverCard(for: hoveredType, tileRect: tileRect)
            }
        }
        .coordinateSpace(name: pickerCoordinateSpace)
        .onPreferenceChange(CardTypeTileFramePreferenceKey.self) { frames in
            tileFrames = frames
        }
        .onPreferenceChange(CardPickerHoverBubbleSizeKey.self) { size in
            hoverBubbleSize = size
        }
        .onAppear {
            selectedIndex = 0
            hoveredType = nil
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
            hoveredType = nil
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
            moveVertical(deltaRow: 1, items: items)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveVertical(deltaRow: -1, items: items)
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

    private func moveVertical(deltaRow: Int, items: [CardType]) {
        guard !items.isEmpty, items.indices.contains(selectedIndex) else { return }
        let rows = visualRows
        guard !rows.isEmpty else { return }
        let currentType = items[selectedIndex]
        var currentRowIdx = 0
        var currentColIdx = 0
        for (rIdx, row) in rows.enumerated() {
            if let cIdx = row.firstIndex(of: currentType) {
                currentRowIdx = rIdx
                currentColIdx = cIdx
                break
            }
        }
        let targetRowIdx = (currentRowIdx + deltaRow + rows.count) % rows.count
        let targetRow = rows[targetRowIdx]
        let targetColIdx = min(currentColIdx, targetRow.count - 1)
        if let nextIndex = items.firstIndex(of: targetRow[targetColIdx]) {
            selectedIndex = nextIndex
        }
    }

    @ViewBuilder
    private func cardTypeOptionTile(
        type: CardType,
        isSelected: Bool,
        isHovered: Bool,
        isRecent: Bool
    ) -> some View {
        let corner = max(10, theme.traits.cardCornerRadius - 3)
        let active = isSelected || isHovered

        Button {
            onSelectType(type)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 6) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(active ? theme.accent : theme.accent.opacity(0.13))
                            .frame(width: 28, height: 28)
                        Image(systemName: type.badgeIconName)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(active ? theme.accentText : theme.accent)
                    }

                    Spacer(minLength: 2)

                    if isRecent {
                        Text("Recent")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(theme.accent.opacity(0.13)))
                    }
                }

                Text(type.displayName)
                    .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 74, maxHeight: 74, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(active ? theme.accent.opacity(theme.isDark ? 0.16 : 0.10) : theme.subtleFill.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accent : (isHovered ? theme.accent.opacity(0.55) : theme.border),
                        lineWidth: isSelected ? 1.5 : (isHovered ? 1.1 : 0.85)
                    )
            )
            .shadow(
                color: active ? theme.accent.opacity(theme.isDark ? 0.18 : 0.10) : .clear,
                radius: 6,
                y: 2
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.045), value: active)
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(type.displayName). \(type.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Instant (0 ms delay) floating custom hover card displaying the card type's full description.
    /// Non-hit-testing so moving the cursor across adjacent tiles transitions immediately without interruption.
    @ViewBuilder
    private func instantHoverCard(for type: CardType, tileRect: CGRect) -> some View {
        let bubbleWidth: CGFloat = min(272, max(220, modalSize.width - 24))
        let caretWidth: CGFloat = 12
        let caretHeight: CGFloat = 6
        let gap: CGFloat = 6
        let categoryLabel = CardBehaviorRegistry.descriptor(for: type).pickerCategory.displayName

        // Prefer placing above the hovered tile; flip cleanly below only if very close to top edge.
        let estimatedHeight = max(72, hoverBubbleSize.height)
        let placeBelow = (tileRect.minY - estimatedHeight - gap) < -24
        let rawX = tileRect.midX - bubbleWidth / 2
        let clampedX = max(12, min(modalSize.width - bubbleWidth - 12, rawX))
        let caretCenterX = max(18, min(bubbleWidth - 18, tileRect.midX - clampedX))
        let yPos = placeBelow
            ? (tileRect.maxY + gap)
            : (tileRect.minY - estimatedHeight - gap)

        VStack(alignment: .leading, spacing: 0) {
            if placeBelow {
                HoverPopoverCaretShape(pointsDown: false)
                    .fill(theme.panelSurface)
                    .overlay(
                        HoverPopoverCaretShape(pointsDown: false)
                            .stroke(theme.accent.opacity(0.42), lineWidth: 1)
                    )
                    .frame(width: caretWidth, height: caretHeight)
                    .offset(x: caretCenterX - caretWidth / 2, y: 1)
                    .zIndex(1)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(theme.accent.opacity(0.16))
                            .frame(width: 22, height: 22)
                        Image(systemName: type.badgeIconName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.accent)
                    }

                    Text(type.displayName)
                        .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(categoryLabel)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(theme.accent.opacity(0.12)))
                }

                Text(type.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(width: bubbleWidth, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(theme.panelSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.42), lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(theme.isDark ? 0.45 : 0.16), radius: 14, y: 6)
            .shadow(color: theme.accent.opacity(theme.isDark ? 0.14 : 0.08), radius: 6, y: 2)

            if !placeBelow {
                HoverPopoverCaretShape(pointsDown: true)
                    .fill(theme.panelSurface)
                    .overlay(
                        HoverPopoverCaretShape(pointsDown: true)
                            .stroke(theme.accent.opacity(0.42), lineWidth: 1)
                    )
                    .frame(width: caretWidth, height: caretHeight)
                    .offset(x: caretCenterX - caretWidth / 2, y: -1)
                    .zIndex(1)
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: CardPickerHoverBubbleSizeKey.self, value: geo.size)
            }
        )
        .offset(x: clampedX, y: yPos)
        .allowsHitTesting(false)
        .zIndex(100)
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
