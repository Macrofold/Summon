import SwiftUI

/// Searchable, categorized, keyboard-navigable SF Symbols picker (§6.3, A38).
struct IconPickerPopoverView: View {
    let selectedSymbolName: String?
    let foregroundHex: String
    let backgroundHex: String
    let onSelect: (String) -> Void
    let onCancel: () -> Void

    @State private var searchQuery: String = ""
    @State private var selectedCategory: SymbolCategory = .all
    @State private var focusedIndex: Int = 0
    @State private var hoveredSymbol: SymbolItem?
    @FocusState private var isSearchFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    private var filteredSymbols: [SymbolItem] {
        SymbolCatalog.symbols(in: selectedCategory, matching: searchQuery)
    }

    var body: some View {
        let fgColor = ColorPalette.color(fromHex: foregroundHex)
        let bgColor = ColorPalette.color(fromHex: backgroundHex)
        let items = filteredSymbols

        VStack(alignment: .leading, spacing: 10) {
            // Search field focused immediately on open (§6.3)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                TextField("Search icons (e.g. code, review, note)…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(LumenFontRegistry.uiFont(size: 13))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isSearchFocused)
                    .onSubmit {
                        if items.indices.contains(focusedIndex) {
                            onSelect(items[focusedIndex].name)
                        }
                    }
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear icon search")
                }
            }
            .summonInputWell(isFocused: isSearchFocused)

            // Curated categories (§6.3)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(SymbolCategory.allCases) { category in
                        let isActive = (selectedCategory == category)
                        Button {
                            selectedCategory = category
                            focusedIndex = 0
                        } label: {
                            Text(category.rawValue)
                                .font(LumenFontRegistry.uiFont(size: 11, weight: isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? theme.accentText : theme.textPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                        .fill(isActive ? theme.accent : theme.subtleFill)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                        .strokeBorder(isActive ? Color.clear : theme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Scrollable icon grid
            if items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    Text("No matching icons")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 170)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let isCurrent = (item.name == selectedSymbolName)
                                let isFocused = (index == focusedIndex)
                                Button {
                                    onSelect(item.name)
                                } label: {
                                    Image(systemName: item.name)
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(fgColor)
                                        .frame(width: 38, height: 38)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(bgColor)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(
                                                    isCurrent
                                                        ? theme.accent
                                                        : (isFocused ? theme.accent.opacity(0.65) : Color.primary.opacity(0.12)),
                                                    lineWidth: isCurrent ? 2.2 : (isFocused ? 1.5 : 0.75)
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .id(item.id)
                                .summonTooltip(item.label)
                                .accessibilityLabel(item.label)
                                .onHover { hovering in
                                    hoveredSymbol = hovering ? item : (hoveredSymbol == item ? nil : hoveredSymbol)
                                    if hovering {
                                        focusedIndex = index
                                    }
                                }
                            }
                        }
                        .padding(2)
                    }
                    .frame(height: 210)
                    .onChange(of: focusedIndex) { _, newIdx in
                        if items.indices.contains(newIdx) {
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            // Footer: readable label preview & Cancel
            HStack {
                let previewItem = hoveredSymbol
                    ?? (items.indices.contains(focusedIndex) ? items[focusedIndex] : nil)
                    ?? SymbolCatalog.item(for: selectedSymbolName)

                if let previewItem {
                    HStack(spacing: 6) {
                        Image(systemName: previewItem.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(fgColor)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(bgColor)
                            )
                        Text(previewItem.label)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                } else {
                    Text("Choose an icon")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Cancel", action: onCancel)
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(12)
        .frame(width: 344)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 16)
        .onAppear {
            if let current = selectedSymbolName,
               let idx = items.firstIndex(where: { $0.name == current }) {
                focusedIndex = idx
            }
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: searchQuery) { _, _ in
            focusedIndex = 0
        }
        .onKeyPress(.leftArrow) {
            guard !items.isEmpty else { return .ignored }
            focusedIndex = max(0, focusedIndex - 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard !items.isEmpty else { return .ignored }
            focusedIndex = min(items.count - 1, focusedIndex + 1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !items.isEmpty else { return .ignored }
            focusedIndex = min(items.count - 1, focusedIndex + 7)
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !items.isEmpty else { return .ignored }
            focusedIndex = max(0, focusedIndex - 7)
            return .handled
        }
        .onKeyPress(.return) {
            if items.indices.contains(focusedIndex) {
                onSelect(items[focusedIndex].name)
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
    }
}
