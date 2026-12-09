import SwiftUI

/// Floating scrollable `@` typeahead picker ranked by Title → Description → Own Literal Content (§8.1, §8.2, §8.3).
struct AtMentionPickerView: View {
    let session: AtMentionSession
    let store: CanvasStore
    let onSelectCard: (Card) -> Void
    let onDismiss: () -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let scale = store.settings.readingTextScale

        VStack(alignment: .leading, spacing: 0) {
            // Compact header showing query and count
            HStack(spacing: 6) {
                Image(systemName: "at")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.iconAccent)
                Text(session.query.isEmpty ? "INSERT CARD REFERENCE" : "MATCHING “\(session.query)”")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .tracking(0.5)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(session.results.count)")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(theme.panelHeader)

            Divider().overlay(theme.border)

            if session.results.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                    Text("No matching cards")
                        .font(AppTypography.body(scale))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(session.results.enumerated()), id: \.element.id) { index, result in
                                AtMentionResultRow(
                                    result: result,
                                    isSelected: index == session.selectedIndex,
                                    store: store
                                )
                                .id(result.id)
                                .contentShape(Rectangle())
                                .onHover { hovering in
                                    if hovering {
                                        session.selectedIndex = index
                                    }
                                }
                                .onTapGesture {
                                    if result.isSelectable {
                                        onSelectCard(result.card)
                                    }
                                }
                            }
                        }
                        .padding(4)
                    }
                    .frame(maxHeight: 240)
                    .onChange(of: session.selectedIndex) { _, newIdx in
                        if session.results.indices.contains(newIdx) {
                            proxy.scrollTo(session.results[newIdx].id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(width: 340)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card reference picker")
    }
}

private struct AtMentionResultRow: View {
    let result: CardSearchResult
    let isSelected: Bool
    let store: CanvasStore
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let scale = store.settings.readingTextScale
        let card = result.card

        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 6) {
                // Small visual label icon/image alongside title for recognition (§6.2)
                CardVisualBadgeView(card: card, store: store, style: .searchResult)

                // Title (highlighted if Tier 1 Title match)
                highlightedText(
                    card.displayTitle,
                    range: result.titleHighlightRange,
                    baseFont: .system(size: 12.5 * scale.multiplier, weight: .semibold),
                    baseColor: result.isSelectable ? .primary : .secondary
                )
                .lineLimit(1)

                Spacer(minLength: 4)

                if let disabled = result.disabledReason {
                    Text(disabled.errorDescription ?? "Unavailable")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(Color.orange.opacity(0.14))
                        )
                } else if let tier = result.tier, tier != .title {
                    Text(tier.fieldLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(Color.primary.opacity(0.07))
                        )
                }
            }

            // Show matching excerpt (for Description or Content matches) or helpful description preview
            if let excerpt = result.matchedExcerpt {
                highlightedText(
                    excerpt.text,
                    range: excerpt.highlightRange,
                    baseFont: .system(size: 11.5 * scale.multiplier, weight: .regular),
                    baseColor: .secondary
                )
                .lineLimit(2)
            } else if card.hasDescription {
                Text(card.cardDescription)
                    .font(AppTypography.secondary(scale))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? theme.accent.opacity(result.isSelectable ? 0.16 : 0.08) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isSelected && result.isSelectable ? theme.accent.opacity(0.45) : Color.clear,
                    lineWidth: 1
                )
        )
        .opacity(result.isSelectable ? 1.0 : 0.62)
    }

    private func highlightedText(
        _ string: String,
        range nsRange: NSRange?,
        baseFont: Font,
        baseColor: Color
    ) -> Text {
        guard let nsRange,
              nsRange.location != NSNotFound,
              nsRange.length > 0,
              let swiftRange = Range(nsRange, in: string) else {
            return Text(string).font(baseFont).foregroundColor(baseColor)
        }

        var attributed = AttributedString(string)
        attributed.font = baseFont
        attributed.foregroundColor = baseColor

        if let lower = AttributedString.Index(swiftRange.lowerBound, within: attributed),
           let upper = AttributedString.Index(swiftRange.upperBound, within: attributed) {
            attributed[lower..<upper].backgroundColor = theme.accent.opacity(0.28)
            attributed[lower..<upper].foregroundColor = .primary
            attributed[lower..<upper].underlineStyle = .single
        }
        return Text(attributed)
    }
}
