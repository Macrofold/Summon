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
        store.cardsById[card.id]?.typePayload.checklistPayload ?? card.typePayload.checklistPayload ?? ChecklistPayload()
    }

    var body: some View {
        let items = payload.items
        let checkedCount = items.filter(\.isChecked).count
        let allComplete = !items.isEmpty && checkedCount == items.count
        let showBlankAddRow = items.count < ChecklistPayload.maxItems
            && (items.isEmpty || isHoveringAddZone || isEditingNewRow || isQuickAddFocused || !quickAddText.isEmpty)

        VStack(spacing: 0) {
            // Compact Progress & Reset Bar
            HStack(spacing: 6) {
                Text("\(checkedCount)/\(items.count)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(allComplete ? Color.white : foregroundColor.opacity(0.8))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(allComplete ? theme.accent : foregroundColor.opacity(0.10)))

                Spacer()

                if !items.isEmpty {
                    Button {
                        resetToDefaultsWithUndo()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(foregroundColor.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Reset checklist to defaults")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)

            if undoResetSnapshot != nil {
                HStack(spacing: 6) {
                    Text("Checklist reset")
                        .font(.system(size: 10.5, weight: .medium))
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
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(theme.accent.opacity(0.14))
            }

            // Virtualized Checklist Rows (`LazyVStack` handles up to 200 items effortlessly)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { item in
                        let linkedCard = item.linkedCardId.flatMap { store.cardsById[$0] }
                        let displayText = item.text.isEmpty ? (linkedCard?.title ?? "Untitled item") : item.text
                        let isRowHovered = hoveredItemId == item.id

                        HStack(alignment: .top, spacing: 6) {
                            Button {
                                toggleItem(item.id)
                            } label: {
                                Image(systemName: item.isChecked ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(item.isChecked ? theme.accent : foregroundColor.opacity(0.7))
                            }
                            .buttonStyle(.plain)

                            Text(displayText)
                                .font(.system(size: 12))
                                .foregroundStyle(item.isChecked ? foregroundColor.opacity(0.55) : foregroundColor)
                                .strikethrough(item.isChecked)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onTapGesture {
                                    toggleItem(item.id)
                                }

                            if let linkedCard {
                                Button {
                                    if NSEvent.modifierFlags.contains(.option) {
                                        store.openEditor(for: linkedCard.id, pushCurrentToBackStack: false)
                                    } else {
                                        store.activateCard(cardId: linkedCard.id, allowInactiveProfile: true)
                                    }
                                } label: {
                                    Text("@")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(theme.accent)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(theme.accent.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Run @\(linkedCard.title)", subtitle: "⌥+Click to edit")
                                .onHover { hovering in
                                    if hovering {
                                        store.highlightedCardId = linkedCard.id
                                    } else if store.highlightedCardId == linkedCard.id {
                                        store.highlightedCardId = nil
                                    }
                                }
                            }

                            if isRowHovered {
                                Button {
                                    deleteItem(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(foregroundColor.opacity(0.58))
                                        .frame(width: 16, height: 16)
                                        .background(
                                            Circle().fill(foregroundColor.opacity(0.10))
                                        )
                                }
                                .buttonStyle(.plain)
                                .summonTooltip("Delete item")
                                .accessibilityLabel("Delete \(displayText)")
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isRowHovered ? foregroundColor.opacity(0.05) : Color.clear)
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
                                HStack(alignment: .center, spacing: 6) {
                                    Image(systemName: "square")
                                        .font(.system(size: 13))
                                        .foregroundStyle(foregroundColor.opacity(0.42))

                                    TextField("New item…", text: $quickAddText)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12))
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
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(foregroundColor.opacity(isQuickAddFocused ? 0.06 : 0.035))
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
