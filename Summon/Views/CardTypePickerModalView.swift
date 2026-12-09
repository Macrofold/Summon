import SwiftUI
import AppKit

/// Unified selectable item inside the 1-click "New Card" modal (any `CardType` plus `Spatial Zone`).
public enum CardPickerOption: Hashable, Identifiable {
    case card(CardType)
    case spatialZone

    public var id: String {
        switch self {
        case .card(let type): return "card:\(type.rawValue)"
        case .spatialZone: return "spatial_zone"
        }
    }

    public var displayName: String {
        switch self {
        case .card(let type): return type.displayName
        case .spatialZone: return "Spatial Zone"
        }
    }

    public var subtitle: String {
        switch self {
        case .card(let type): return type.subtitle
        case .spatialZone: return "Tinted collapsible frame that groups and moves cards together on your canvas"
        }
    }

    public var iconName: String {
        switch self {
        case .card(let type): return type.badgeIconName
        case .spatialZone: return "rectangle.dashed"
        }
    }

    public var categoryLabel: String {
        switch self {
        case .card(let type): return CardBehaviorRegistry.descriptor(for: type).pickerCategory.displayName
        case .spatialZone: return "Organize"
        }
    }

    public var searchKeywords: String {
        switch self {
        case .card(let type): return type.searchKeywords
        case .spatialZone: return "zone spatial group section frame container box folder organize layout"
        }
    }
}

private struct CardPickerOptionFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CardPickerOption: CGRect] { [:] }

    static func reduce(value: inout [CardPickerOption: CGRect], nextValue: () -> [CardPickerOption: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct CardPickerHoverBubbleSizeKey: PreferenceKey {
    static var defaultValue: CGSize { CGSize(width: 268, height: 84) }

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

/// Pure deterministic card-type ordering helper for the New Card modal.
/// Card types NEVER shift position based on recency — preserving spatial muscle memory.
/// Recently created types instead receive a subtle in-place `"Recent"` pill.
public enum CardTypePickerCatalog {
    public static var fixedOrderedTypes: [CardType] {
        CardType.allCases
    }

    public static func sections(matching query: String) -> [(id: String, title: String?, types: [CardType])] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmed.isEmpty {
            let matches = fixedOrderedTypes.filter { type in
                type.displayName.lowercased().contains(trimmed)
                    || type.subtitle.lowercased().contains(trimmed)
                    || type.searchKeywords.contains(trimmed)
            }
            return matches.isEmpty ? [] : [(id: "matches", title: nil, types: matches)]
        }
        return CardPickerCategory.allCases.compactMap { category in
            let types = fixedOrderedTypes.filter { CardBehaviorRegistry.descriptor(for: $0).pickerCategory == category }
            return types.isEmpty ? nil : (id: category.id, title: category.displayName, types: types)
        }
    }

    /// Full picker sections including `Spatial Zone` under `"Organize"`, used by `CardTypePickerModalView`.
    public static func optionSections(matching query: String) -> [(id: String, title: String?, options: [CardPickerOption])] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmed.isEmpty {
            let cardMatches = fixedOrderedTypes
                .map { CardPickerOption.card($0) }
                .filter { option in
                    option.displayName.lowercased().contains(trimmed)
                        || option.subtitle.lowercased().contains(trimmed)
                        || option.searchKeywords.contains(trimmed)
                }
            var matches = cardMatches
            let zoneOption = CardPickerOption.spatialZone
            if zoneOption.displayName.lowercased().contains(trimmed)
                || zoneOption.subtitle.lowercased().contains(trimmed)
                || zoneOption.searchKeywords.contains(trimmed) {
                matches.append(zoneOption)
            }
            return matches.isEmpty ? [] : [(id: "matches", title: nil, options: matches)]
        }

        var result = sections(matching: "").map { section in
            (id: section.id, title: section.title, options: section.types.map { CardPickerOption.card($0) })
        }
        result.append((id: "organize", title: "Organize", options: [.spatialZone]))
        return result
    }
}

/// Instant 1-click "New Card" modal ("Create First, Edit Next To It"):
/// - Clicking `Spatial Zone` creates a zone on canvas immediately and focuses its inline title.
/// - Clicking inline workbench cards (`Scratchpad`, `Checklist`, `File Board`) creates them right on canvas.
/// - Clicking configurable cards (`Snippet`, `Terminal`, `Browser`, `Launcher`, `Macro`, `AI Task`, `AI Quick Chat`)
///   creates the card immediately on canvas with optional blank title and opens the contextual Card Editor right beside it.
struct CardTypePickerModalView: View {
    let store: CanvasStore
    let onCreatedCard: (Card) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredOption: CardPickerOption?
    @State private var tileFrames: [CardPickerOption: CGRect] = [:]
    @State private var modalSize: CGSize = CGSize(width: 548, height: 460)
    @State private var hoverBubbleSize: CGSize = CGSize(width: 268, height: 84)
    @FocusState private var isSearchFocused: Bool

    @Environment(\.resolvedTheme) private var theme

    private let columnsPerRow: Int = 3
    private let gridColumns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let pickerCoordinateSpace = "cardTypePickerModalSpace"

    private var visualSections: [(id: String, title: String?, options: [CardPickerOption])] {
        CardTypePickerCatalog.optionSections(matching: query)
    }

    private var visualRows: [[CardPickerOption]] {
        visualSections.flatMap { section in
            stride(from: 0, to: section.options.count, by: columnsPerRow).map { start in
                Array(section.options[start..<min(start + columnsPerRow, section.options.count)])
            }
        }
    }

    private var filteredOptions: [CardPickerOption] {
        visualSections.flatMap(\.options)
    }

    var body: some View {
        let modalWidth = min(556, max(410, store.usableCanvasSize.width - 48))
        let maxScrollHeight = min(540, max(260, store.usableCanvasSize.height - 170))
        let items = filteredOptions
        let sections = visualSections
        let recentBadges = store.recentCardTypeBadgeSet(withinDays: 7, maxCount: 3)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("New Card")
                        .font(LumenFontRegistry.displayFont(size: 16, traits: theme.traits, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text("Click any card or zone to add it to \(store.activeProfile.name)")
                        .font(LumenFontRegistry.uiFont(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.textTertiary)

                    TextField("Filter…", text: $query)
                        .textFieldStyle(.plain)
                        .font(LumenFontRegistry.uiFont(size: 12.5))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 132)
                        .focused($isSearchFocused)
                        .onSubmit {
                            if items.indices.contains(selectedIndex) {
                                createOptionImmediately(items[selectedIndex])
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
                .summonInputWell(isFocused: isSearchFocused, horizontalPadding: 9, verticalPadding: 6)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .buttonStyle(SummonGhostIconButtonStyle(size: 26))
                .accessibilityLabel("Cancel new card")
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.textTertiary)
                    Text("No cards or zones match “\(query)”")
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
                    VStack(alignment: .leading, spacing: 11) {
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
                                    ForEach(section.options) { option in
                                        let flatIndex = items.firstIndex(of: option) ?? 0
                                        let isRecent: Bool = {
                                            if case .card(let type) = option {
                                                return recentBadges.contains(type)
                                            }
                                            return false
                                        }()
                                        optionTile(
                                            option: option,
                                            isSelected: flatIndex == selectedIndex,
                                            isHovered: hoveredOption == option,
                                            isRecent: isRecent
                                        )
                                        .background(
                                            GeometryReader { geo in
                                                Color.clear.preference(
                                                    key: CardPickerOptionFramePreferenceKey.self,
                                                    value: [option: geo.frame(in: .named(pickerCoordinateSpace))]
                                                )
                                            }
                                        )
                                        .onHover { hovering in
                                            if hovering {
                                                hoveredOption = option
                                                selectedIndex = flatIndex
                                            } else if hoveredOption == option {
                                                hoveredOption = nil
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: maxScrollHeight)
                .padding(.horizontal, -4)
            }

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

                Text("Hover any option for details")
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
        .contentPanelSurface(cornerRadius: max(16, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
        .overlay(alignment: .topLeading) {
            if let hoveredOption, let tileRect = tileFrames[hoveredOption] {
                instantHoverCard(for: hoveredOption, tileRect: tileRect)
            }
        }
        .coordinateSpace(name: pickerCoordinateSpace)
        .onPreferenceChange(CardPickerOptionFramePreferenceKey.self) { frames in
            tileFrames = frames
        }
        .onPreferenceChange(CardPickerHoverBubbleSizeKey.self) { size in
            hoverBubbleSize = size
        }
        .onAppear {
            selectedIndex = 0
            hoveredOption = nil
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
            hoveredOption = nil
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
                createOptionImmediately(items[selectedIndex])
                return .handled
            }
            return .ignored
        }
    }

    // MARK: - Instant 1-Click Creation ("Create First, Edit Next To It")

    private func createOptionImmediately(_ option: CardPickerOption) {
        hoveredOption = nil
        switch option {
        case .spatialZone:
            _ = store.createSpatialZone(focusInlineRename: true)
            onDismiss()

        case .card(let type):
            let opensEditorBesideCard = (type != .scratchpad && type != .checklist && type != .fileBoard)
            switch store.tryCreateCard(ofType: type, openInEditor: opensEditorBesideCard) {
            case .success(let created):
                if type == .scratchpad {
                    store.pendingScratchpadFocusCardId = created.id
                }
                if type == .aiTask || type == .aiChat {
                    let registry = store.aiAgentRegistry
                    let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
                    if stale && !registry.isRefreshing {
                        Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
                    }
                }
                onCreatedCard(created)
            case .failure:
                onDismiss()
            }
        }
    }

    private func moveVertical(deltaRow: Int, items: [CardPickerOption]) {
        guard !items.isEmpty, items.indices.contains(selectedIndex) else { return }
        let rows = visualRows
        guard !rows.isEmpty else { return }
        let currentOption = items[selectedIndex]
        var currentRowIdx = 0
        var currentColIdx = 0
        for (rIdx, row) in rows.enumerated() {
            if let cIdx = row.firstIndex(of: currentOption) {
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

    // MARK: - Zero-Delay Instant Option Tile

    @ViewBuilder
    private func optionTile(
        option: CardPickerOption,
        isSelected: Bool,
        isHovered: Bool,
        isRecent: Bool
    ) -> some View {
        let corner = max(10, theme.traits.cardCornerRadius - 3)
        let active = isSelected || isHovered

        Button {
            createOptionImmediately(option)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 6) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(active ? theme.accent : theme.accent.opacity(0.13))
                            .frame(width: 28, height: 28)
                        Image(systemName: option.iconName)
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

                Text(option.displayName)
                    .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .topLeading)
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
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.displayName). \(option.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Instant (0 ms) Custom UI Hover Card

    @ViewBuilder
    private func instantHoverCard(for option: CardPickerOption, tileRect: CGRect) -> some View {
        let bubbleWidth: CGFloat = min(272, max(220, modalSize.width - 24))
        let caretWidth: CGFloat = 12
        let caretHeight: CGFloat = 6
        let gap: CGFloat = 6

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
                SummonTooltipCaretShape(pointsDown: false)
                    .fill(theme.panelSurface)
                    .overlay(
                        SummonTooltipCaretShape(pointsDown: false)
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
                        Image(systemName: option.iconName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.accent)
                    }

                    Text(option.displayName)
                        .font(.system(size: 12.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(option.categoryLabel)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(theme.accent.opacity(0.12)))
                }

                Text(option.subtitle)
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
                SummonTooltipCaretShape(pointsDown: true)
                    .fill(theme.panelSurface)
                    .overlay(
                        SummonTooltipCaretShape(pointsDown: true)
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
