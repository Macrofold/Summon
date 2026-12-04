import SwiftUI
import AppKit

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

/// Pure deterministic card-type ordering helper for the Create New Card modal.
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
}

/// Unified, fixed-centered 2-step "Create New Card" modal:
/// - Step 1: Pick card type from a strictly static 3-column grid (in-place `"Recent"` badges, 0 ms instant hover)
/// - Step 2: Configure title, description, type-specific fields, and color (defaulting to the last created color)
///           inside the SAME centered modal and click "Create Card" directly onto the canvas.
struct CardTypePickerModalView: View {
    let store: CanvasStore
    let onCreatedCard: (Card) -> Void
    let onDismiss: () -> Void

    // Step 1 state
    @State private var selectedStepType: CardType? = nil
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredType: CardType?
    @State private var tileFrames: [CardType: CGRect] = [:]
    @State private var modalSize: CGSize = CGSize(width: 536, height: 420)
    @State private var hoverBubbleSize: CGSize = CGSize(width: 268, height: 84)
    @FocusState private var isSearchFocused: Bool
    @FocusState private var isTitleFocused: Bool

    // Step 2 configuration state
    @State private var draftTitle: String = ""
    @State private var draftDescription: String = ""
    @State private var draftBackgroundHex: String = ColorPalette.themeDefault.backgroundHex
    @State private var draftForegroundHex: String = ColorPalette.themeDefault.foregroundHex
    @State private var draftDarkBackgroundHex: String? = nil
    @State private var draftDarkForegroundHex: String? = nil
    @State private var draftColorPresetId: String? = ColorPalette.themeDefault.id
    @State private var draftEditingColorMode: ColorScheme? = nil

    // Type-specific draft fields
    @State private var snippetBody: String = ""
    @State private var terminalDirectory: String = "~"
    @State private var terminalCommand: String = ""
    @State private var terminalShowMini: Bool = false
    @State private var browserURL: String = "https://google.com"

    @State private var aiProviderId: String = "agent:claude-code"
    @State private var aiModelId: String = "default"
    @State private var aiTaskPrompt: String = ""
    @State private var aiTaskSystemInstructions: String = ""
    @State private var aiTaskDeliveryMode: AITaskDeliveryMode = .openWindowLive
    @State private var aiTaskNotifyMode: AITaskNotifyMode = .finishedOrInput
    @State private var aiWorkingDirectory: String = "~"
    @State private var aiWorktreeMode: AITaskWorktreeMode = .direct
    @State private var aiChatWorktreeMode: AIChatWorktreeMode = .off
    @State private var aiChatInitialPrompt: String = ""

    @State private var fileBoardStorageMode: FileBoardStorageMode = .managed
    @State private var fileBoardViewMode: FileBoardViewMode = .grid

    @State private var scratchpadMarkdown: String = ""
    @State private var scratchpadLocked: Bool = false

    @State private var checklistSeparator: ChecklistOutputSeparator = .markdownBullets
    @State private var checklistInitialItemsText: String = ""

    @State private var launcherKind: LauncherKind = .url
    @State private var launcherTarget: String = ""
    @State private var launcherConfirm: Bool = false
    @State private var launcherDismiss: Bool = true

    @State private var macroDismissOnComplete: Bool = false
    @State private var macroErrorPolicy: MacroErrorPolicy = .stopOnError

    @Environment(\.resolvedTheme) private var theme

    private let columnsPerRow: Int = 3
    private let gridColumns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let pickerCoordinateSpace = "cardTypePickerModalSpace"

    private var visualSections: [(id: String, title: String?, types: [CardType])] {
        CardTypePickerCatalog.sections(matching: query)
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
        let modalWidth = min(548, max(400, store.usableCanvasSize.width - 48))
        let maxScrollHeight = min(460, max(240, store.usableCanvasSize.height - 210))

        Group {
            if let activeType = selectedStepType {
                step2ConfigureView(for: activeType, modalWidth: modalWidth, maxScrollHeight: maxScrollHeight)
            } else {
                step1PickTypeView(modalWidth: modalWidth, maxScrollHeight: maxScrollHeight)
            }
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
    }

    // MARK: - Step 1: Fixed-Order Card Type Selector (Zero Hover Delay)

    @ViewBuilder
    private func step1PickTypeView(modalWidth: CGFloat, maxScrollHeight: CGFloat) -> some View {
        let items = filteredTypes
        let sections = visualSections
        let recentBadges = store.recentCardTypeBadgeSet(withinDays: 7, maxCount: 3)

        VStack(alignment: .leading, spacing: 12) {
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
                                advanceToConfigureStep(for: items[selectedIndex])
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
                                            isRecent: recentBadges.contains(type)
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
                    Text("Next")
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
        .contentPanelSurface(cornerRadius: max(16, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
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
                advanceToConfigureStep(for: items[selectedIndex])
                return .handled
            }
            return .ignored
        }
    }

    // MARK: - Step 2: Same-Modal Card Configuration & Creation

    @ViewBuilder
    private func step2ConfigureView(for type: CardType, modalWidth: CGFloat, maxScrollHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: Back to Type Grid + Selected Type + Close
            HStack(spacing: 10) {
                Button {
                    selectedStepType = nil
                    hoveredType = nil
                    DispatchQueue.main.async { isSearchFocused = true }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Back")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.subtleFill))
                }
                .buttonStyle(.plain)
                .summonTooltip("Choose a different card type")

                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.accent.opacity(0.16))
                        .frame(width: 26, height: 26)
                    Image(systemName: type.badgeIconName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("New \(type.displayName)")
                        .font(.system(size: 14.5, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                    Text(type.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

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

            Divider().opacity(0.45)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    // Title
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Title")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        TextField(type.defaultTitle, text: $draftTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                            .focused($isTitleFocused)
                    }

                    // Description
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Description (optional)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        TextField("Shown when hovering over the card…", text: $draftDescription)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                    }

                    // Type-specific settings
                    typeSpecificCreationFields(for: type)

                    // Compact Color Picker (automatically pre-filled with the last color used to create a card!)
                    compactColorSection()
                }
                .padding(.vertical, 2)
                .padding(.trailing, 4)
            }
            .frame(maxHeight: maxScrollHeight)

            Divider().opacity(0.45)

            // Footer: Cancel + Create Card
            HStack(spacing: 10) {
                Button("Cancel", action: onDismiss)
                    .controlSize(.regular)

                Spacer()

                HStack(spacing: 4) {
                    keycap("⌘↵")
                    Text("Create")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                }

                Button {
                    submitCreateCard(ofType: type)
                } label: {
                    Label("Create \(type.displayName)", systemImage: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accent)
                .controlSize(.regular)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(18)
        .frame(width: modalWidth)
        .fixedSize(horizontal: false, vertical: true)
        .contentPanelSurface(cornerRadius: max(16, theme.traits.panelCornerRadius), elevation: 26, isFocused: true)
    }

    @ViewBuilder
    private func typeSpecificCreationFields(for type: CardType) -> some View {
        switch type {
        case .snippet:
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Content")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text("Supports {{placeholders}} — edit card anytime to embed @ references")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                }
                TextEditor(text: $snippetBody)
                    .font(.system(size: 12.5))
                    .frame(minHeight: 88, maxHeight: 140)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
            }

        case .terminal:
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Working Directory")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    HStack(spacing: 6) {
                        TextField("~/Projects/my-app", text: $terminalDirectory)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                        Button("Choose…") {
                            pickDirectory { path in terminalDirectory = TerminalPathNormalizer.normalizeForStorage(path) }
                        }
                        .controlSize(.small)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Command on Card Click (optional)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    TextField("e.g. npm run dev, python3 -m http.server", text: $terminalCommand)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                }
                HStack {
                    Text("Default View")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Picker("", selection: $terminalShowMini) {
                        Text("Pop-Out Window").tag(false)
                        Text("Mini on Card").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .browser:
            VStack(alignment: .leading, spacing: 4) {
                Text("Home URL")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                TextField("https://google.com", text: $browserURL)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
            }

        case .aiTask:
            let groups = store.aiAgentRegistry.groupedOptions(for: .aiTask)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Agent / Model")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 96, alignment: .leading)
                    PlatformBrandLogoView(providerId: aiProviderId, size: 17)
                    Picker("", selection: Binding(
                        get: { "\(aiProviderId)|\(aiModelId)" },
                        set: { combined in
                            let parts = combined.split(separator: "|", maxSplits: 1).map(String.init)
                            if parts.count == 2 {
                                aiProviderId = parts[0]
                                aiModelId = parts[1]
                            }
                        }
                    )) {
                        let currentKey = "\(aiProviderId)|\(aiModelId)"
                        let allKeys = Set(groups.flatMap(\.options).map(\.id))
                        if !allKeys.contains(currentKey) {
                            Text("\(aiProviderId) · \(aiModelId)").tag(currentKey)
                        }
                        ForEach(groups, id: \.category) { group in
                            Section(group.category.displayTitle) {
                                ForEach(group.options) { opt in
                                    Text(opt.isReady ? opt.displayName : "\(opt.displayName) (Setup needed)")
                                        .tag(opt.id)
                                }
                            }
                        }
                    }
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Task Prompt")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    TextEditor(text: $aiTaskPrompt)
                        .font(.system(size: 12.5))
                        .frame(minHeight: 72, maxHeight: 116)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                }

                if aiProviderId.hasPrefix("agent:") {
                    HStack(spacing: 6) {
                        TextField("Working directory (~)", text: $aiWorkingDirectory)
                            .textFieldStyle(.roundedBorder)
                        Button("Choose…") {
                            pickDirectory { path in aiWorkingDirectory = TerminalPathNormalizer.normalizeForStorage(path) }
                        }
                        .controlSize(.small)
                    }
                    Picker("Isolation", selection: $aiWorktreeMode) {
                        ForEach(AITaskWorktreeMode.allCases, id: \.self) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Picker("Delivery", selection: $aiTaskDeliveryMode) {
                        ForEach(AITaskDeliveryMode.allCases, id: \.self) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                    Picker("Notify", selection: $aiTaskNotifyMode) {
                        ForEach(AITaskNotifyMode.allCases, id: \.self) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .aiChat:
            let groups = store.aiAgentRegistry.groupedOptions(for: .aiChat)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("CLI Agent")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 82, alignment: .leading)
                    PlatformBrandLogoView(providerId: aiProviderId, size: 17)
                    Picker("", selection: Binding(
                        get: { "\(aiProviderId)|\(aiModelId)" },
                        set: { combined in
                            let parts = combined.split(separator: "|", maxSplits: 1).map(String.init)
                            if parts.count == 2 {
                                aiProviderId = parts[0]
                                aiModelId = parts[1]
                            }
                        }
                    )) {
                        let currentKey = "\(aiProviderId)|\(aiModelId)"
                        let allKeys = Set(groups.flatMap(\.options).map(\.id))
                        if !allKeys.contains(currentKey) {
                            Text("\(aiProviderId) · \(aiModelId)").tag(currentKey)
                        }
                        ForEach(groups, id: \.category) { group in
                            ForEach(group.options) { opt in
                                Text(opt.isReady ? opt.displayName : "\(opt.displayName) (Setup needed)")
                                    .tag(opt.id)
                            }
                        }
                    }
                    .labelsHidden()
                }
                HStack(spacing: 6) {
                    TextField("Working directory (~)", text: $aiWorkingDirectory)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose…") {
                        pickDirectory { path in aiWorkingDirectory = TerminalPathNormalizer.normalizeForStorage(path) }
                    }
                    .controlSize(.small)
                }
                Toggle("Start each session in an isolated Git worktree", isOn: Binding(
                    get: { aiChatWorktreeMode == .isolatedWorktree },
                    set: { aiChatWorktreeMode = $0 ? .isolatedWorktree : .off }
                ))
                .toggleStyle(.switch)
                TextField("Optional kickoff prompt or /command", text: $aiChatInitialPrompt)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .fileBoard:
            VStack(alignment: .leading, spacing: 10) {
                Picker("Default Storage", selection: $fileBoardStorageMode) {
                    Text("Managed Vault Copy (≤ 25 MB)").tag(FileBoardStorageMode.managed)
                    Text("Live Local Shortcut").tag(FileBoardStorageMode.shortcut)
                }
                HStack {
                    Text("Layout")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Picker("", selection: $fileBoardViewMode) {
                        Text("Grid").tag(FileBoardViewMode.grid)
                        Text("List").tag(FileBoardViewMode.list)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 140)
                }
                Text("Drop files directly onto the File Board card on the canvas after creating it.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .scratchpad:
            VStack(alignment: .leading, spacing: 8) {
                Text("Initial Note (optional)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                TextEditor(text: $scratchpadMarkdown)
                    .font(.system(size: 12.5))
                    .frame(minHeight: 72, maxHeight: 110)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
                Toggle("Read-Only Lock", isOn: $scratchpadLocked)
                    .toggleStyle(.switch)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .checklist:
            VStack(alignment: .leading, spacing: 8) {
                Picker("Output Separator", selection: $checklistSeparator) {
                    ForEach(ChecklistOutputSeparator.allCases, id: \.self) { sep in
                        Text(sep.displayName).tag(sep)
                    }
                }
                Text("Initial Checklist Items (optional, one per line)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                TextEditor(text: $checklistInitialItemsText)
                    .font(.system(size: 12.5))
                    .frame(minHeight: 68, maxHeight: 110)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.inputBackground))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.border, lineWidth: 0.9))
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .launcher:
            VStack(alignment: .leading, spacing: 8) {
                Picker("Kind", selection: $launcherKind) {
                    ForEach(LauncherKind.allCases, id: \.self) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                if launcherKind == .systemPreset {
                    Picker("Workspace Action", selection: Binding(
                        get: { launcherTarget.isEmpty ? "unpin_all" : launcherTarget },
                        set: { launcherTarget = $0 }
                    )) {
                        Text("Unpin All Floating Cards").tag("unpin_all")
                        Text("Clear Clipboard").tag("clear_clipboard")
                        Text("Copy ISO Date/Time").tag("copy_datetime")
                        ForEach(store.profiles) { p in
                            Text("Switch Profile → \(p.name)").tag("switch_profile:\(p.id.uuidString)")
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        TextField(launcherKind == .url ? "https://..." : (launcherKind == .appleShortcut ? "Exact Shortcut name" : "~/Projects or /Applications/App.app"), text: $launcherTarget)
                            .textFieldStyle(.roundedBorder)
                        if launcherKind == .openTarget {
                            Button("Choose…") {
                                let panel = NSOpenPanel()
                                panel.canChooseFiles = true
                                panel.canChooseDirectories = true
                                panel.level = .floating
                                if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
                                    launcherTarget = TerminalPathNormalizer.normalizeForStorage(url.path)
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
                Toggle("Confirm before launching", isOn: $launcherConfirm).toggleStyle(.switch)
                Toggle("Dismiss Summon overlay after launching", isOn: $launcherDismiss).toggleStyle(.switch)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))

        case .macro:
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Dismiss Summon overlay when Macro completes", isOn: $macroDismissOnComplete)
                    .toggleStyle(.switch)
                Picker("On Step Error", selection: $macroErrorPolicy) {
                    Text("Stop on first error").tag(MacroErrorPolicy.stopOnError)
                    Text("Continue remaining steps").tag(MacroErrorPolicy.continue)
                }
                Text("Click Edit on the Macro card after creating it to add card steps, delays, or profile switches.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        }
    }

    @ViewBuilder
    private func compactColorSection() -> some View {
        let isEditingDark = (draftEditingColorMode ?? (theme.isDark ? .dark : .light)) == .dark
        let effectiveDarkBg = draftDarkBackgroundHex
            ?? (draftColorPresetId == ColorPalette.themeDefault.id
                ? theme.defaultDarkCardBackgroundHex
                : (ColorPalette.preset(id: draftColorPresetId)?.darkBackgroundHex
                    ?? ColorPalette.derivedDarkBackground(fromLightHex: draftBackgroundHex)))
        let effectiveDarkFg = draftDarkForegroundHex
            ?? (draftColorPresetId == ColorPalette.themeDefault.id
                ? theme.defaultDarkCardForegroundHex
                : (ColorPalette.preset(id: draftColorPresetId)?.darkForegroundHex ?? "#ECEEF4"))
        let effectiveLightBg = draftColorPresetId == ColorPalette.themeDefault.id
            ? theme.defaultLightCardBackgroundHex
            : draftBackgroundHex
        let effectiveLightFg = draftColorPresetId == ColorPalette.themeDefault.id
            ? theme.defaultLightCardForegroundHex
            : draftForegroundHex

        let activeBgHex = isEditingDark ? effectiveDarkBg : effectiveLightBg
        let activeFgHex = isEditingDark ? effectiveDarkFg : effectiveLightFg

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Card Color")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)

                Picker("Color Mode", selection: Binding(
                    get: { draftEditingColorMode ?? (theme.isDark ? .dark : .light) },
                    set: { draftEditingColorMode = $0 }
                )) {
                    Label("Light", systemImage: "sun.max").tag(ColorScheme.light)
                    Label("Dark", systemImage: "moon").tag(ColorScheme.dark)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 132)

                Spacer()
                // Live tiny swatch preview
                HStack(spacing: 5) {
                    Circle()
                        .fill(ColorPalette.color(fromHex: activeFgHex))
                        .frame(width: 8, height: 8)
                    Text(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? (selectedStepType?.defaultTitle ?? "Preview")
                         : draftTitle)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(ColorPalette.color(fromHex: activeFgHex))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ColorPalette.color(fromHex: activeBgHex)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75))
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                ForEach(ColorPalette.allPresetsWithDefault) { preset in
                    let isSelected = (draftColorPresetId == preset.id)
                        || (preset.id != ColorPalette.themeDefault.id
                            && ColorPalette.normalizeHex(draftBackgroundHex) == ColorPalette.normalizeHex(preset.backgroundHex)
                            && ColorPalette.normalizeHex(draftForegroundHex) == ColorPalette.normalizeHex(preset.foregroundHex))
                    let chipBgHex: String = {
                        if preset.id == ColorPalette.themeDefault.id {
                            return isEditingDark ? theme.defaultDarkCardBackgroundHex : theme.defaultLightCardBackgroundHex
                        }
                        return preset.backgroundHex(isDark: isEditingDark)
                    }()
                    let chipFgHex: String = {
                        if preset.id == ColorPalette.themeDefault.id {
                            return isEditingDark ? theme.defaultDarkCardForegroundHex : theme.defaultLightCardForegroundHex
                        }
                        return preset.foregroundHex(isDark: isEditingDark)
                    }()
                    Button {
                        draftBackgroundHex = preset.backgroundHex
                        draftForegroundHex = preset.foregroundHex
                        if preset.id == ColorPalette.themeDefault.id {
                            draftDarkBackgroundHex = nil
                            draftDarkForegroundHex = nil
                        } else {
                            draftDarkBackgroundHex = preset.darkBackgroundHex
                            draftDarkForegroundHex = preset.darkForegroundHex
                        }
                        draftColorPresetId = preset.id
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(ColorPalette.color(fromHex: chipFgHex))
                                .frame(width: 8, height: 8)
                            Text(preset.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(ColorPalette.color(fromHex: chipFgHex))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(ColorPalette.color(fromHex: chipBgHex)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .strokeBorder(isSelected ? theme.accent : Color.primary.opacity(0.14), lineWidth: isSelected ? 2 : 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            ColorSwatchRowView(
                label: isEditingDark ? "Dark Background" : "Light Background",
                swatches: isEditingDark ? ColorPalette.darkBackgroundSwatches : ColorPalette.backgroundSwatches,
                selectedHex: activeBgHex,
                onSelectHex: { hex in
                    if isEditingDark {
                        draftDarkBackgroundHex = hex
                        if draftDarkForegroundHex == nil {
                            draftDarkForegroundHex = ColorPalette.isDarkColor(hex) ? "#ECEEF4" : "#1D1D1F"
                        }
                    } else {
                        draftBackgroundHex = hex
                    }
                    draftColorPresetId = nil
                }
            )

            ColorSwatchRowView(
                label: isEditingDark ? "Dark Text" : "Light Text",
                swatches: ColorPalette.foregroundSwatches,
                selectedHex: activeFgHex,
                onSelectHex: { hex in
                    if isEditingDark {
                        draftDarkForegroundHex = hex
                        if draftDarkBackgroundHex == nil {
                            draftDarkBackgroundHex = effectiveDarkBg
                        }
                    } else {
                        draftForegroundHex = hex
                    }
                    draftColorPresetId = nil
                }
            )
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
    }

    // MARK: - Step Transitions & Card Creation

    private func advanceToConfigureStep(for type: CardType) {
        let preferredColor = store.preferredNewCardColor(for: type)
        draftTitle = ""
        draftDescription = ""
        draftBackgroundHex = preferredColor.backgroundHex
        draftForegroundHex = preferredColor.foregroundHex
        draftDarkBackgroundHex = preferredColor.darkBackgroundHex
        draftDarkForegroundHex = preferredColor.darkForegroundHex
        draftColorPresetId = preferredColor.colorPresetId
        draftEditingColorMode = nil

        // Scratchpad creates immediately in 1 click directly onto the canvas (no title or Step 2 needed!)
        if type == .scratchpad {
            let draft = CanvasStore.NewCardCreationDraft(
                cardType: .scratchpad,
                title: "",
                cardDescription: "",
                backgroundColorHex: preferredColor.backgroundHex,
                foregroundColorHex: preferredColor.foregroundHex,
                darkBackgroundColorHex: preferredColor.darkBackgroundHex,
                darkForegroundColorHex: preferredColor.darkForegroundHex,
                colorPresetId: preferredColor.colorPresetId,
                segments: [],
                terminalDirectory: "",
                terminalCommand: "",
                showMiniTerminalOnCard: false,
                browserURL: "https://google.com",
                typePayload: .scratchpad(ScratchpadPayload())
            )
            hoveredType = nil
            switch store.tryCreateConfiguredCard(draft: draft) {
            case .success(let created):
                store.pendingScratchpadFocusCardId = created.id
                onCreatedCard(created)
            case .failure:
                onDismiss()
            }
            return
        }

        snippetBody = ""
        terminalDirectory = "~"
        terminalCommand = ""
        terminalShowMini = false
        browserURL = "https://google.com"
        aiProviderId = "agent:claude-code"
        aiModelId = "default"
        aiTaskPrompt = ""
        aiTaskSystemInstructions = ""
        aiTaskDeliveryMode = .openWindowLive
        aiTaskNotifyMode = .finishedOrInput
        aiWorkingDirectory = "~"
        aiWorktreeMode = .direct
        aiChatWorktreeMode = .off
        aiChatInitialPrompt = ""
        fileBoardStorageMode = .managed
        fileBoardViewMode = .grid
        scratchpadMarkdown = ""
        scratchpadLocked = false
        checklistSeparator = .markdownBullets
        checklistInitialItemsText = ""
        launcherKind = .url
        launcherTarget = ""
        launcherConfirm = false
        launcherDismiss = true
        macroDismissOnComplete = false
        macroErrorPolicy = .stopOnError

        hoveredType = nil
        selectedStepType = type

        if type == .aiTask || type == .aiChat {
            let registry = store.aiAgentRegistry
            let stale = registry.lastRefreshedAt.map { Date().timeIntervalSince($0) > 60 } ?? true
            if stale && !registry.isRefreshing {
                Task { await registry.refreshAll(customProfiles: store.customCLIAgents) }
            }
        }

        DispatchQueue.main.async {
            isTitleFocused = true
        }
    }

    private func submitCreateCard(ofType type: CardType) {
        let payload: CardPayload
        switch type {
        case .snippet, .terminal, .browser:
            payload = CardPayload.defaultPayload(for: type)
        case .aiTask:
            var p = AITaskPayload()
            p.providerId = aiProviderId
            p.modelId = aiModelId
            if !aiTaskPrompt.isEmpty {
                p.promptSegments = [.text(aiTaskPrompt)]
            }
            p.systemInstructions = aiTaskSystemInstructions
            p.deliveryMode = aiTaskDeliveryMode
            p.notifyMode = aiTaskNotifyMode
            p.workingDirectory = TerminalPathNormalizer.normalizeForStorage(aiWorkingDirectory)
            p.worktreeMode = aiWorktreeMode
            payload = .aiTask(p)
        case .aiChat:
            var p = AIChatPayload()
            p.providerId = aiProviderId
            p.modelId = aiModelId
            p.workingDirectory = TerminalPathNormalizer.normalizeForStorage(aiWorkingDirectory)
            p.worktreeMode = aiChatWorktreeMode
            p.initialPrompt = aiChatInitialPrompt
            payload = .aiChat(p)
        case .fileBoard:
            var p = FileBoardPayload()
            p.defaultStorageMode = fileBoardStorageMode
            p.viewMode = fileBoardViewMode
            payload = .fileBoard(p)
        case .scratchpad:
            var p = ScratchpadPayload()
            p.markdown = scratchpadMarkdown
            p.isLocked = scratchpadLocked
            payload = .scratchpad(p)
        case .checklist:
            var p = ChecklistPayload()
            p.outputSeparator = checklistSeparator
            let initialLines = checklistInitialItemsText
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(ChecklistPayload.maxItems)
            p.items = initialLines.map { ChecklistItem(text: $0) }
            payload = .checklist(p)
        case .launcher:
            var p = LauncherPayload()
            p.kind = launcherKind
            p.target = launcherKind == .systemPreset && launcherTarget.isEmpty ? "unpin_all" : launcherTarget
            p.confirmBeforeLaunch = launcherConfirm
            p.dismissOverlayOnLaunch = launcherDismiss
            payload = .launcher(p)
        case .macro:
            var p = MacroPayload()
            p.dismissOverlayOnComplete = macroDismissOnComplete
            p.errorPolicy = macroErrorPolicy
            payload = .macro(p)
        }

        let segments: [ContentSegment] = (type == .snippet && !snippetBody.isEmpty) ? [.text(snippetBody)] : []
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: type,
            title: draftTitle,
            cardDescription: draftDescription,
            backgroundColorHex: draftBackgroundHex,
            foregroundColorHex: draftForegroundHex,
            darkBackgroundColorHex: draftDarkBackgroundHex,
            darkForegroundColorHex: draftDarkForegroundHex,
            colorPresetId: draftColorPresetId,
            segments: segments,
            terminalDirectory: terminalDirectory,
            terminalCommand: terminalCommand,
            showMiniTerminalOnCard: terminalShowMini,
            browserURL: browserURL,
            typePayload: payload
        )

        switch store.tryCreateConfiguredCard(draft: draft) {
        case .success(let created):
            onCreatedCard(created)
        case .failure:
            onDismiss()
        }
    }

    private func pickDirectory(completion: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.level = .floating
        if NativePanelPresenter.runModal(panel, store: store) == .OK, let url = panel.url {
            completion(url.path)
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

    // MARK: - Zero-Delay Instant Card Type Option Tile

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
            advanceToConfigureStep(for: type)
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
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(type.displayName). \(type.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Instant (0 ms) Custom UI Hover Card

    @ViewBuilder
    private func instantHoverCard(for type: CardType, tileRect: CGRect) -> some View {
        let bubbleWidth: CGFloat = min(272, max(220, modalSize.width - 24))
        let caretWidth: CGFloat = 12
        let caretHeight: CGFloat = 6
        let gap: CGFloat = 6
        let categoryLabel = CardBehaviorRegistry.descriptor(for: type).pickerCategory.displayName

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
