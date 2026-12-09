import SwiftUI
import AppKit

/// Interactive on-canvas Checklist Card body (`EXP02`, `OQ-CARD-01`, `OQ-CARD-02`):
/// Supports instant `< 16 ms` checkbox toggles, `LazyVStack` virtualization up to 200 items,
/// hover-revealed blank checkbox row below the last item to add items cleanly, hover `×` delete
/// per row, linked `@Card` indicators with ambient hover highlight, and 4-second undoable Reset (`↺`).
struct ChecklistCardBodyView: View {
    let card: Card
    let store: CanvasStore
    var foregroundColor: Color = .primary

    @State private var quickAddText: String = ""
    @State private var hoveredItemId: UUID? = nil
    @State private var isHoveringAddZone: Bool = false
    @State private var isEditingNewRow: Bool = false
    @FocusState private var isQuickAddFocused: Bool
    @State private var undoResetSnapshot: [ChecklistItem]? = nil
    @State private var undoResetTask: Task<Void, Never>? = nil
    @Environment(\.resolvedTheme) private var theme

    private var payload: ChecklistPayload {
        card.typePayload.checklistPayload ?? ChecklistPayload()
    }

    var body: some View {
        let items = payload.items
        let checkedCount = items.filter(\.isChecked).count
        let allComplete = !items.isEmpty && checkedCount == items.count
        let resolvedColors = card.resolvedColors(for: theme)
        let checkSpec = cardEffectiveIconAccentSpec(for: card, theme: theme, resolvedForegroundHex: resolvedColors.foregroundHex)
        let checkAccent = checkSpec.color
        let showBlankAddRow = items.count < ChecklistPayload.maxItems
            && (items.isEmpty || isHoveringAddZone || isEditingNewRow || isQuickAddFocused || !quickAddText.isEmpty)

        VStack(spacing: 0) {
            // Compact Lumen Progress & Reset Bar
            HStack(spacing: 6) {
                Text("\(checkedCount)/\(items.count)")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .foregroundStyle(allComplete ? theme.accentText : foregroundColor.opacity(0.76))
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(allComplete ? theme.accent : foregroundColor.opacity(0.07))
                    )
                    .overlay(
                        Capsule().strokeBorder(allComplete ? Color.clear : foregroundColor.opacity(0.14), lineWidth: 0.9)
                    )

                Spacer()

                if !items.isEmpty {
                    Button {
                        resetToDefaultsWithUndo()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(foregroundColor.opacity(0.68))
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Reset checklist to defaults")
                }
            }
            .padding(.horizontal, LumenTokens.spaceCard)
            .padding(.vertical, 4)

            if undoResetSnapshot != nil {
                HStack(spacing: 6) {
                    Text("Checklist reset")
                        .font(LumenFontRegistry.uiFont(size: 11, weight: .medium))
                    Spacer()
                    Button("Undo") {
                        if let prev = undoResetSnapshot {
                            undoResetTask?.cancel()
                            undoResetSnapshot = nil
                            var next = payload
                            next.items = prev
                            store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                }
                .padding(.horizontal, LumenTokens.spaceCard)
                .padding(.vertical, 4)
                .background(theme.subtleFill)
            }

            // Virtualized Checklist Rows (`LazyVStack` handles up to 200 items effortlessly)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: LumenTokens.spaceList) {
                    ForEach(items) { item in
                        let linkedTitle = item.linkedCardId.flatMap { store.cachedCardShortTitle(for: $0) }
                        let displayText = item.text.isEmpty ? (linkedTitle ?? "Untitled item") : item.text
                        let isRowHovered = hoveredItemId == item.id

                        HStack(alignment: .top, spacing: 7) {
                            Button {
                                toggleItem(item.id)
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(item.isChecked ? checkAccent : Color.clear)
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(
                                            item.isChecked ? checkAccent : foregroundColor.opacity(0.32),
                                            lineWidth: 1.25
                                        )
                                    if item.isChecked {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(checkSpec.contrastingInk)
                                    }
                                }
                                .frame(width: 13.5, height: 13.5)
                                .padding(.top, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Text(displayText)
                                .font(LumenFontRegistry.bodyFont(size: 12.5, traits: theme.traits))
                                .foregroundStyle(item.isChecked ? foregroundColor.opacity(0.50) : foregroundColor)
                                .strikethrough(item.isChecked)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    toggleItem(item.id)
                                }

                            if let linkedCardId = item.linkedCardId, let linkedTitle {
                                Button {
                                    if NSEvent.modifierFlags.contains(.option) {
                                        store.openEditor(for: linkedCardId, pushCurrentToBackStack: false)
                                    } else {
                                        store.activateCard(cardId: linkedCardId, allowInactiveProfile: true)
                                    }
                                } label: {
                                    Text("@")
                                        .font(LumenFontRegistry.monoFont(size: 10, weight: .semibold))
                                        .foregroundStyle(checkAccent)
                                        .padding(.horizontal, 4.5)
                                        .padding(.vertical, 1)
                                        .background(
                                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                                .fill(checkAccent.opacity(0.11))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                                .stroke(checkAccent.opacity(0.45), style: StrokeStyle(lineWidth: 0.9, dash: [2.5, 2]))
                                        )
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Run @\(linkedTitle)", subtitle: "⌥+Click to edit")
                                .onHover { hovering in
                                    if hovering {
                                        store.highlightedCardId = linkedCardId
                                    } else if store.highlightedCardId == linkedCardId {
                                        store.highlightedCardId = nil
                                    }
                                }
                            }

                            Button {
                                deleteItem(item.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(foregroundColor.opacity(0.58))
                                    .frame(width: 16, height: 16)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(foregroundColor.opacity(0.08))
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .opacity(isRowHovered ? 1 : 0)
                            .allowsHitTesting(isRowHovered)
                            .summonTooltip("Delete item")
                            .accessibilityLabel("Delete \(displayText)")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                .fill(isRowHovered ? foregroundColor.opacity(0.045) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                hoveredItemId = item.id
                            } else if hoveredItemId == item.id {
                                hoveredItemId = nil
                            }
                        }
                    }

                    // Hover-revealed inline blank checkbox row below the last item (no permanent "+ Add item…" bar)
                    if items.count < ChecklistPayload.maxItems {
                        ZStack(alignment: .topLeading) {
                            if showBlankAddRow {
                                HStack(alignment: .center, spacing: 7) {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(foregroundColor.opacity(0.28), lineWidth: 1.2)
                                        .frame(width: 13.5, height: 13.5)

                                    TextField("New item…", text: $quickAddText)
                                        .textFieldStyle(.plain)
                                        .font(LumenFontRegistry.bodyFont(size: 12.5, traits: theme.traits))
                                        .foregroundStyle(foregroundColor)
                                        .focused($isQuickAddFocused)
                                        .onSubmit {
                                            appendQuickAddItem(keepFocus: true)
                                        }
                                        .onExitCommand {
                                            quickAddText = ""
                                            isQuickAddFocused = false
                                            isEditingNewRow = false
                                        }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                        .fill(foregroundColor.opacity(isQuickAddFocused ? 0.06 : 0.03))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                                        .strokeBorder(isQuickAddFocused ? checkAccent.opacity(0.55) : foregroundColor.opacity(0.10), lineWidth: 1)
                                )
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity, minHeight: 34)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            isEditingNewRow = true
                            DispatchQueue.main.async {
                                isQuickAddFocused = true
                            }
                        }
                        .onHover { hovering in
                            isHoveringAddZone = hovering
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
            .onChange(of: isQuickAddFocused) { _, focused in
                if !focused {
                    if !quickAddText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        appendQuickAddItem(keepFocus: false)
                    }
                    isEditingNewRow = false
                }
            }
        }
        .onDisappear {
            undoResetTask?.cancel()
            undoResetTask = nil
        }
    }

    private func toggleItem(_ itemId: UUID) {
        var next = payload
        guard let idx = next.items.firstIndex(where: { $0.id == itemId }) else { return }
        next.items[idx].isChecked.toggle()
        next.items[idx].updatedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
        store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
    }

    private func deleteItem(_ itemId: UUID) {
        var next = payload
        next.items.removeAll { $0.id == itemId }
        if hoveredItemId == itemId {
            hoveredItemId = nil
        }
        store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
    }

    private func appendQuickAddItem(keepFocus: Bool) {
        let trimmed = quickAddText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, payload.items.count < ChecklistPayload.maxItems else { return }
        var next = payload
        next.items.append(ChecklistItem(text: trimmed, isChecked: false, defaultChecked: false))
        quickAddText = ""
        store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
        if keepFocus {
            DispatchQueue.main.async {
                isQuickAddFocused = true
            }
        }
    }

    private func resetToDefaultsWithUndo() {
        undoResetSnapshot = payload.items
        var next = payload
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        for i in next.items.indices {
            next.items[i].isChecked = next.items[i].defaultChecked
            next.items[i].updatedAtMs = nowMs
        }
        store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(next))
        undoResetTask?.cancel()
        undoResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            undoResetSnapshot = nil
        }
    }
}
