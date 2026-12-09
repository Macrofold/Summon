import SwiftUI

/// Shared visual identity badge for cards in lists, search results, and embedded references.
/// Keeps icon, image thumbnail, and color-swatch rendering consistent and DRY across all surfaces.
struct CardVisualBadgeView: View {
    enum Style {
        case listRow
        case searchResult
        case embeddedReference(foregroundColor: Color)
    }

    let card: Card
    let store: CanvasStore
    let style: Style
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let appearance = store.resolvedCardAppearance(for: card, colorScheme: theme.colorScheme)
        let bg = appearance.backgroundColor
        let fg = appearance.foregroundColor

        switch style {
        case .listRow:
            badgeBody(size: 22, iconFontSize: 11.5, bg: bg, fg: fg, textFallback: .swatch(size: 14, hPad: 4, vPad: 2))

        case .searchResult:
            badgeBody(size: 18, iconFontSize: 12, bg: bg, fg: fg, textFallback: .swatch(size: 12, hPad: 0, vPad: 0))

        case .embeddedReference(let refFg):
            badgeBody(size: 20, iconFontSize: 13, bg: nil, fg: refFg, textFallback: .linkSymbol(color: refFg))
        }
    }

    private enum FallbackStyle {
        case swatch(size: CGFloat, hPad: CGFloat, vPad: CGFloat)
        case linkSymbol(color: Color)
    }

    @ViewBuilder
    private func badgeBody(
        size: CGFloat,
        iconFontSize: CGFloat,
        bg: Color?,
        fg: Color,
        textFallback: FallbackStyle
    ) -> some View {
        switch card.labelMode {
        case .icon:
            if let sym = card.symbolName, SymbolCatalog.isSymbolAvailable(sym) {
                Image(systemName: sym)
                    .font(.system(size: iconFontSize, weight: .medium))
                    .foregroundStyle(fg)
                    .frame(width: size, height: size)
                    .background {
                        if let bg {
                            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(bg)
                        }
                    }
                    .overlay {
                        if bg != nil {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                        }
                    }
            } else {
                fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.resolvedColors(for: theme).backgroundHex))
            }

        case .image:
            if let assetId = card.imageAssetId,
               let img = store.cachedThumbnailOrLoadAsync(for: assetId, maxPixelSize: 64) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    .overlay {
                        if bg != nil {
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                        }
                    }
            } else {
                fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.resolvedColors(for: theme).backgroundHex))
            }

        case .text:
            fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.resolvedColors(for: theme).backgroundHex))
        }
    }

    @ViewBuilder
    private func fallbackView(_ fallback: FallbackStyle, bg: Color) -> some View {
        switch fallback {
        case .swatch(let swatchSize, let hPad, let vPad):
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(bg)
                .frame(width: swatchSize, height: swatchSize)
                .overlay(
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                )
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)

        case .linkSymbol(let color):
            Image(systemName: "link")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(color.opacity(0.75))
                .frame(width: 16, height: 16)
        }
    }
}

/// Resolved icon/badge accent and its WCAG-optimal contrasting ink (`#0E0F12` or `#FFFFFF`)
/// so filled pills, Macro step badges, and checked Checklist boxes stay legible on every theme
/// AND every custom card color preset.
struct CardIconAccentSpec {
    let color: Color
    let hex: String
    let contrastingInk: Color
}

/// Resolves the icon/chrome accent color for a card: uses the theme's signature `--icon` accent on
/// default-surface cards (guaranteed WCAG AA >= 4.5:1) and falls back to the card's own high-contrast
/// foreground color when the user chose a custom colored card preset.
func cardEffectiveIconAccent(for card: Card, theme: ResolvedTheme, foregroundColor: Color) -> Color {
    card.usesThemeDefaultSurface ? theme.iconAccent : foregroundColor
}

func cardEffectiveIconAccentSpec(
    for card: Card,
    theme: ResolvedTheme,
    resolvedForegroundHex: String
) -> CardIconAccentSpec {
    let hex = card.usesThemeDefaultSurface ? theme.palette.iconAccentHex : resolvedForegroundHex
    return CardIconAccentSpec(
        color: ColorPalette.color(fromHex: hex),
        hex: hex,
        contrastingInk: ColorPalette.contrastingInkColor(forBackgroundHex: hex)
    )
}

/// Top-left Lumen card-type header (`[Icon] UPPERCASE TYPE`) on normal cards, or compact rounded icon badge
/// on small tiles, with a zero-filter GPU radial halo glow when actively running that pauses automatically
/// when `isAnimationActive` is false (e.g., while the overlay is hidden) so idle background CPU stays at 0%.
struct CardTypeCornerBadgeView: View {
    let cardType: CardType
    let foregroundColor: Color
    let isRunning: Bool
    let runningGlowHex: String
    var isFocused: Bool = false
    var compact: Bool = false
    var showTypeLabel: Bool = false
    var iconAccentColor: Color? = nil
    var isAnimationActive: Bool = true

    @State private var pulsePhase: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let glowColor = ColorPalette.color(fromHex: runningGlowHex)
        let resolvedIconColor = iconAccentColor ?? theme.iconAccent
        let shouldPulse = isRunning && isAnimationActive

        Group {
            if showTypeLabel && !compact {
                HStack(spacing: 5) {
                    ZStack {
                        if isRunning {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            glowColor.opacity(0.64),
                                            glowColor.opacity(0.24),
                                            Color.clear
                                        ],
                                        center: .center,
                                        startRadius: 1,
                                        endRadius: 11
                                    )
                                )
                                .frame(width: 22, height: 22)
                                .opacity(pulsePhase ? 1.0 : 0.48)
                                .scaleEffect(pulsePhase ? 1.12 : 0.92)
                        }
                        LumenCardTypeIcon(
                            cardType: cardType,
                            size: 13,
                            color: isRunning ? glowColor : resolvedIconColor.opacity(isFocused ? 1.0 : 0.88)
                        )
                    }
                    .frame(width: 15, height: 15)

                    Text(cardType.displayName.uppercased())
                        .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                        .tracking(0.7)
                        .foregroundStyle(isRunning ? glowColor : foregroundColor.opacity(isFocused ? 0.78 : 0.58))
                        .lineLimit(1)
                }
            } else {
                let iconSize: CGFloat = compact ? 10.5 : 12
                let boxSize: CGFloat = compact ? 20 : 22
                let corner: CGFloat = compact ? 5 : 6

                ZStack {
                    if isRunning {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        glowColor.opacity(0.64),
                                        glowColor.opacity(0.24),
                                        Color.clear
                                    ],
                                    center: .center,
                                    startRadius: 1,
                                    endRadius: (boxSize + 8) * 0.5
                                )
                            )
                            .frame(width: boxSize + 8, height: boxSize + 8)
                            .opacity(pulsePhase ? 1.0 : 0.48)
                            .scaleEffect(pulsePhase ? 1.12 : 0.92)
                    }

                    LumenCardTypeIcon(
                        cardType: cardType,
                        size: iconSize,
                        color: isRunning ? glowColor : resolvedIconColor.opacity(isFocused ? 1.0 : 0.76)
                    )
                    .frame(width: boxSize, height: boxSize)
                    .background(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(isRunning ? glowColor.opacity(0.14) : foregroundColor.opacity(isFocused ? 0.08 : 0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(
                                isRunning ? glowColor.opacity(pulsePhase ? 0.75 : 0.40) : foregroundColor.opacity(isFocused ? 0.22 : 0.10),
                                lineWidth: isRunning ? 1.15 : 0.85
                            )
                    )
                }
                .frame(width: boxSize, height: boxSize)
            }
        }
        .onAppear {
            updatePulseAnimation(shouldAnimate: shouldPulse)
        }
        .onChange(of: shouldPulse) { _, active in
            updatePulseAnimation(shouldAnimate: active)
        }
        .onChange(of: reduceMotion) { _, _ in
            updatePulseAnimation(shouldAnimate: shouldPulse)
        }
        .allowsHitTesting(false)
        .accessibilityLabel(isRunning ? "\(cardType.displayName), running" : cardType.displayName)
    }

    private func updatePulseAnimation(shouldAnimate: Bool) {
        guard shouldAnimate else {
            // Immediately cancel any repeating SwiftUI animation transaction when hidden or stopped
            withTransaction(Transaction(animation: nil)) {
                pulsePhase = false
            }
            return
        }
        if reduceMotion {
            withTransaction(Transaction(animation: nil)) {
                pulsePhase = true
            }
        } else {
            withTransaction(Transaction(animation: nil)) {
                pulsePhase = false
            }
            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: true)) {
                pulsePhase = true
            }
        }
    }
}

/// Shared independent color swatch strip + native macOS ColorPicker row (§6.4).
struct ColorSwatchRowView: View {
    let label: String
    let swatches: [String]
    let selectedHex: String
    let onSelectHex: (String) -> Void
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let normalizedSelected = ColorPalette.normalizeHex(selectedHex)

        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 90, alignment: .leading)

            HStack(spacing: 4) {
                ForEach(swatches, id: \.self) { hex in
                    let active = normalizedSelected == hex
                    Button {
                        onSelectHex(hex)
                    } label: {
                        Circle()
                            .fill(ColorPalette.color(fromHex: hex))
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle().strokeBorder(
                                    active ? theme.accent : Color.primary.opacity(0.22),
                                    lineWidth: active ? 2 : 0.75
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label) color \(hex)")
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }

            Spacer(minLength: 4)

            ColorPicker(
                "",
                selection: Binding(
                    get: { ColorPalette.color(fromHex: selectedHex) },
                    set: { onSelectHex(ColorPalette.hexString(from: $0)) }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
            .summonTooltip("Custom \(label.lowercased()) color")
            .accessibilityLabel("Custom \(label.lowercased()) color")
        }
    }
}

// MARK: - Platform & App Brand Logo Badges (AI Providers & Installed macOS Apps)

/// Rounded-square brand mark rendered next to every AI platform / model provider name across Summon
/// (Claude Code / Anthropic, OpenAI / Codex, Google Gemini, Ollama, Apple Intelligence, Custom CLI).
struct PlatformBrandLogoView: View {
    let providerId: String
    var size: CGFloat = 16

    private enum BrandKind {
        case claude
        case openai
        case gemini
        case grok
        case ollama
        case apple
        case openrouter
        case custom
    }

    private var kind: BrandKind {
        let low = providerId.lowercased()
        if low.contains("claude") || low.contains("anthropic") { return .claude }
        if low.contains("codex") || low.contains("openai") || low.contains("gpt") { return .openai }
        if low.contains("gemini") || low.contains("google") { return .gemini }
        if low.contains("grok") || low.contains("xai") { return .grok }
        if low.contains("ollama") { return .ollama }
        if low.contains("apple") { return .apple }
        if low.contains("openrouter") { return .openrouter }
        return .custom
    }

    var body: some View {
        let corner = max(3.5, size * 0.24)
        ZStack {
            switch kind {
            case .claude:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.85, green: 0.47, blue: 0.34))
                ClaudeStarburstMark()
                    .fill(Color.white)
                    .padding(size * 0.19)

            case .openai:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.62, blue: 0.49))
                Image(systemName: "hexagon.fill")
                    .font(.system(size: size * 0.56, weight: .bold))
                    .foregroundStyle(.white)
                Image(systemName: "sparkle")
                    .font(.system(size: size * 0.32, weight: .bold))
                    .foregroundStyle(Color(red: 0.08, green: 0.62, blue: 0.49))

            case .gemini:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.28, green: 0.53, blue: 0.98), Color(red: 0.56, green: 0.36, blue: 0.96)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                GeminiFourPointStarMark()
                    .fill(Color.white)
                    .padding(size * 0.18)

            case .grok:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
                Image(systemName: "line.diagonal")
                    .font(.system(size: size * 0.58, weight: .black))
                    .foregroundStyle(.white)
                Circle()
                    .strokeBorder(.white.opacity(0.82), lineWidth: max(1.1, size * 0.10))
                    .padding(size * 0.20)

            case .ollama:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                Image(systemName: "hare.fill")
                    .font(.system(size: size * 0.54, weight: .semibold))
                    .foregroundStyle(.white)

            case .apple:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.95, green: 0.40, blue: 0.68), Color(red: 0.46, green: 0.42, blue: 0.98), Color(red: 0.20, green: 0.72, blue: 0.98)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.54, weight: .bold))
                    .foregroundStyle(.white)

            case .openrouter:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.36, green: 0.34, blue: 0.88))
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: size * 0.52, weight: .bold))
                    .foregroundStyle(.white)

            case .custom:
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.24, green: 0.28, blue: 0.36))
                Image(systemName: "terminal.fill")
                    .font(.system(size: size * 0.50, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
        )
    }
}

private struct ClaudeStarburstMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        let outerR = min(rect.width, rect.height) * 0.50
        let innerR = outerR * 0.26
        let rays = 8
        for i in 0..<(rays * 2) {
            let angle = (Double(i) * .pi / Double(rays)) - (.pi / 2)
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: cx + CGFloat(cos(angle)) * r, y: cy + CGFloat(sin(angle)) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

private struct GeminiFourPointStarMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.5
        path.move(to: CGPoint(x: cx, y: cy - r))
        path.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx, y: cy))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx, y: cy))
        path.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx, y: cy))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx, y: cy))
        path.closeSubpath()
        return path
    }
}

/// Cached macOS installed-application icon loader for Auto-Profile app rules, HUD pills, and Launcher cards.
@MainActor
private enum InstalledAppIconCache {
    private static var cache: [String: NSImage] = [:]
    private static var misses: Set<String> = []

    static func icon(forBundleId bundleId: String?) -> NSImage? {
        guard let bundleId, !bundleId.isEmpty else { return nil }
        if let hit = cache[bundleId] { return hit }
        if misses.contains(bundleId) { return nil }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            let img = NSWorkspace.shared.icon(forFile: url.path)
            img.size = NSSize(width: 32, height: 32)
            cache[bundleId] = img
            return img
        }
        misses.insert(bundleId)
        return nil
    }
}

struct InstalledAppIconView: View {
    let bundleId: String?
    var fallbackSymbol: String = "app.fill"
    var size: CGFloat = 15

    var body: some View {
        if let img = InstalledAppIconCache.icon(forBundleId: bundleId) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: max(3, size * 0.22), style: .continuous))
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: size * 0.78, weight: .semibold))
                .frame(width: size, height: size)
        }
    }
}

/// Provider pill showing the brand logo + name in clean Lumen hairline style
/// consistently across AI Quick Chat, AI Task, and Editor views.
struct ProviderBrandLabelView: View {
    let providerId: String
    let displayName: String
    var logoSize: CGFloat = 15
    var fontSize: CGFloat = 11
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 5) {
            PlatformBrandLogoView(providerId: providerId, size: logoSize)
            Text(displayName)
                .font(LumenFontRegistry.monoFont(size: fontSize, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                .strokeBorder(theme.border, lineWidth: 1)
        )
    }
}

// MARK: - Universal 120 Hz GPU Drag Offset Shell & Shared Card Chrome

/// Shared instant hover action pill (`Copy`, `Open`, `Run`, `Chat`, `Launch`) for compact/hero canvas & pinned cards.
/// Anchors cleanly at bottom-center on full cards so the Lumen card preview stays sharp and legible,
/// or centers compactly on small tiles.
struct CardHoverActionVeil: View {
    let symbol: String
    let label: String
    let foregroundColor: Color
    let backgroundColor: Color
    let cornerRadius: CGFloat
    let isCompact: Bool
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        ZStack(alignment: isCompact ? .center : .bottom) {
            if isCompact {
                backgroundColor.opacity(0.55)
            } else {
                LinearGradient(
                    colors: [
                        Color.clear,
                        backgroundColor.opacity(0.72),
                        backgroundColor.opacity(0.94)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 52)
            }

            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: isCompact ? 11.5 : 11, weight: .semibold))
                if !isCompact {
                    Text(label)
                        .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(theme.accentText)
            .padding(.horizontal, isCompact ? 8 : 11)
            .padding(.vertical, isCompact ? 5 : 5.5)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                    .fill(theme.accent)
                    .shadow(color: Color.black.opacity(theme.isDark ? 0.34 : 0.16), radius: 8, y: 2)
            )
            .padding(.bottom, isCompact ? 0 : 9)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isCompact ? .center : .bottom)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
    }
}

/// Universal inline hover-pen title editor used on Canvas Cards, Pinned Cards, and Spatial Zones.
/// Hovering the title area (or the top header bar on an untitled card) reveals a compact pen button;
/// clicking edits inline (`Return` / focus loss commits; `Esc` cancels cleanly without dismissing Summon).
struct InlineEditableCardTitleView: View {
    let title: String
    var placeholder: String = "Add title…"
    let foregroundColor: Color
    let font: Font
    var alignment: TextAlignment = .center
    var lineLimit: Int = 1
    var minimumScaleFactor: CGFloat = 1.0
    var maxFieldWidth: CGFloat = 200
    var isParentHeaderHovered: Bool = false
    var showEmptyHintOnHover: Bool = false
    var allowEmptyCommit: Bool = true
    var opacityWhenIdle: Double = 1.0
    @Binding var isEditing: Bool
    let onCommit: (String) -> Void

    @State private var draftText: String = ""
    @State private var isHoveringTitle: Bool = false
    @FocusState private var isFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        if isEditing {
            TextField(placeholder, text: $draftText)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(foregroundColor)
                .multilineTextAlignment(alignment)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .frame(minWidth: 68, maxWidth: maxFieldWidth)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(foregroundColor.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(theme.iconAccent.opacity(0.82), lineWidth: 1.2)
                )
                .focused($isFieldFocused)
                .onSubmit {
                    commitAndExit()
                }
                .onChange(of: isFieldFocused) { _, focused in
                    if !focused && isEditing {
                        commitAndExit()
                    }
                }
                .onExitCommand {
                    isEditing = false
                }
                .onAppear {
                    draftText = title
                    DispatchQueue.main.async {
                        isFieldFocused = true
                    }
                }
        } else {
            let showPen = isHoveringTitle || (trimmedTitle.isEmpty && isParentHeaderHovered)
            let pencilButton = Button {
                beginEditing()
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(foregroundColor.opacity(0.84))
                    .frame(width: 18, height: 18)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .fill(foregroundColor.opacity(0.09))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .strokeBorder(foregroundColor.opacity(0.14), lineWidth: 0.75)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .highPriorityGesture(TapGesture().onEnded { beginEditing() })
            .summonTooltip(trimmedTitle.isEmpty ? "Add title" : "Rename title")

            HStack(spacing: 4) {
                if !trimmedTitle.isEmpty {
                    Text(trimmedTitle)
                        .font(font)
                        .foregroundStyle(foregroundColor.opacity(opacityWhenIdle))
                        .multilineTextAlignment(alignment)
                        .lineLimit(lineLimit)
                        .truncationMode(.tail)
                        .minimumScaleFactor(minimumScaleFactor)
                } else if showEmptyHintOnHover && isParentHeaderHovered {
                    Text(placeholder)
                        .font(font)
                        .foregroundStyle(foregroundColor.opacity(0.45))
                        .lineLimit(1)
                }

                // Keep a constant trailing slot for non-centered titles so hovering never shifts
                // sibling badges (e.g., Spatial Zone `· N`) or re-wraps near-full 1-line titles.
                if !trimmedTitle.isEmpty && alignment != .center {
                    pencilButton
                        .opacity(showPen ? 1 : 0)
                        .allowsHitTesting(showPen)
                } else if trimmedTitle.isEmpty && showPen {
                    pencilButton
                }
            }
            .overlay(alignment: .trailing) {
                if !trimmedTitle.isEmpty && alignment == .center {
                    pencilButton
                        .offset(x: 22)
                        .opacity(showPen ? 1 : 0)
                        .allowsHitTesting(showPen)
                }
            }
            .frame(minHeight: 19)
            .padding(.horizontal, 2)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHoveringTitle = hovering
            }
            .onTapGesture(count: 2) {
                beginEditing()
            }
        }
    }

    private func beginEditing() {
        draftText = title
        isEditing = true
    }

    private func commitAndExit() {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        if allowEmptyCommit || !trimmed.isEmpty {
            onCommit(trimmed)
        }
        isEditing = false
    }
}

/// Bounded `@MainActor` memoization cache for Snippet card preview excerpts & placeholder tokens.
/// Avoids running `PlaceholderEngine.parse(...)` on every SwiftUI hover/focus/re-render while
/// keeping `@Card` labels fresh via `store.cardTitleRevision` without observing `store.cardsById`.
@MainActor
private enum SnippetPreviewCache {
    struct Key: Hashable {
        let cardId: UUID
        let updatedAt: Date
        let titleRevision: Int
    }

    struct Summary {
        let excerpt: String
        let tokens: [String]
    }

    private static var entries: [Key: Summary] = [:]
    private static let maxEntries = 512

    static func summary(for card: Card, store: CanvasStore) -> Summary {
        let hasReferences = card.segments.contains {
            if case .reference = $0 { return true }
            return false
        }
        let titleRev = hasReferences ? store.cardTitleRevision : 0
        let key = Key(cardId: card.id, updatedAt: card.updatedAt, titleRevision: titleRev)
        if let hit = entries[key] {
            return hit
        }

        var textParts: [String] = []
        var tokens: [String] = []
        var seenTokens: Set<String> = []
        var charBudget = 0

        for seg in card.segments {
            switch seg {
            case .text(let s):
                let collapsed = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                if !collapsed.isEmpty && charBudget < 1200 {
                    textParts.append(collapsed)
                    charBudget += collapsed.count
                }
                if !card.typePayload.disablePlaceholders && tokens.count < 6 {
                    let slice = s.count > 400 ? String(s.prefix(400)) : s
                    let parsed = PlaceholderEngine.parse(slice, disabled: false)
                    for field in parsed.fields {
                        let tag = "{\(field.displayLabel)}"
                        if seenTokens.insert(tag).inserted {
                            tokens.append(tag)
                        }
                    }
                }
            case .reference(let ref):
                if let shortTitle = store.cachedCardShortTitle(for: ref.targetCardId) {
                    let refLabel = "@\(shortTitle)"
                    if seenTokens.insert(refLabel).inserted {
                        tokens.insert(refLabel, at: 0)
                    }
                    if charBudget < 1200 {
                        textParts.append(refLabel)
                        charBudget += refLabel.count
                    }
                }
            }
        }

        let computed = Summary(excerpt: textParts.joined(separator: " "), tokens: tokens)
        if entries.count >= maxEntries {
            entries.removeAll(keepingCapacity: true)
        }
        entries[key] = computed
        return computed
    }
}

/// Shared Header-Only card face layout reused identically by both `DedicatedCardView` and `PinnedCardContentView`.
/// Renders authentic Lumen Design System card faces (display title + crisp type-specific preview wells)
/// on standard cards while preserving compact tiles and Hero Icon / Hero Image modes.
struct CardHeaderOnlyContentView: View {
    let card: Card
    let size: CGSize
    let fgColor: Color
    let isCompact: Bool
    let store: CanvasStore
    var isParentCardHovered: Bool = false
    var isRunning: Bool = false
    var isJustCopied: Bool = false
    var useNativeWindowDrag: Bool = false
    var isEditingTitle: Binding<Bool>? = nil
    var onCommitTitle: ((String) -> Void)? = nil
    var onPrimaryAction: (() -> Void)? = nil
    var onOpenEditor: (() -> Void)? = nil
    var onDragStarted: (() -> Void)? = nil
    var onDragChanged: ((CGSize) -> Void)? = nil
    var onDragEnded: ((Bool) -> Void)? = nil

    @State private var isHoveringActionWell: Bool = false
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cardAppearance: ResolvedElementAppearance {
        store.resolvedCardAppearance(for: card, colorScheme: theme.colorScheme)
    }

    private var iconAccentSpec: CardIconAccentSpec {
        let hex = cardAppearance.accentColorHex
        return CardIconAccentSpec(
            color: cardAppearance.accentColor,
            hex: hex,
            contrastingInk: ColorPalette.contrastingInkColor(forBackgroundHex: hex)
        )
    }

    private var iconAccent: Color {
        iconAccentSpec.color
    }

    /// Gently honors the user's Reading Text Size setting inside card preview wells without overflowing compact cards.
    private var previewTextScale: CGFloat {
        min(1.18, max(0.92, CGFloat(store.settings.readingTextScale.multiplier)))
    }

    private var wellFill: Color {
        cardAppearance.source == .workspace ? theme.subtleFill : fgColor.opacity(cardAppearance.isBackgroundDark ? 0.09 : 0.05)
    }

    private var wellBorder: Color {
        cardAppearance.source == .workspace ? theme.border : cardAppearance.borderColor.opacity(0.65)
    }

    private var bgColor: Color {
        cardAppearance.backgroundColor
    }

    @MainActor
    static func usesStructuredFace(for card: Card, size: CGSize, isCompact: Bool, store: CanvasStore) -> Bool {
        let hasValidSymbol = card.labelMode == .icon && card.symbolName.map(SymbolCatalog.isSymbolAvailable) == true
        let hasResolvedImage = card.labelMode == .image
            && card.imageAssetId.flatMap { store.cachedThumbnailOrLoadAsync(for: $0, maxPixelSize: 512) } != nil
        let showTitle = card.showTitleOnCard || (!hasValidSymbol && !hasResolvedImage)
        return showTitle && !isCompact && size.width >= 158 && size.height >= 92
    }

    var body: some View {
        let hasValidSymbol = card.labelMode == .icon && card.symbolName.map(SymbolCatalog.isSymbolAvailable) == true
        let resolvedImage: NSImage? = {
            guard card.labelMode == .image else { return nil }
            return card.imageAssetId.flatMap { store.cachedThumbnailOrLoadAsync(for: $0, maxPixelSize: 512) }
        }()
        let showTitle = card.showTitleOnCard || (!hasValidSymbol && resolvedImage == nil)
        let useLumenStructuredFace = showTitle && !isCompact && size.width >= 158 && size.height >= 92

        if useLumenStructuredFace {
            lumenCardFace(hasValidSymbol: hasValidSymbol, resolvedImage: resolvedImage)
        } else {
            compactOrHeroFace(
                hasValidSymbol: hasValidSymbol,
                resolvedImage: resolvedImage,
                showTitle: showTitle
            )
        }
    }

    // MARK: - Lumen Structured Card Face

    @ViewBuilder
    private func lumenCardFace(hasValidSymbol: Bool, resolvedImage: NSImage?) -> some View {
        let hPad = LumenTokens.spaceCard
        let topClearance: CGFloat = 34
        let titleSize: CGFloat = size.width >= 240 ? 15.5 : 14
        let hasTitle = !card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let editingNow = isEditingTitle?.wrappedValue ?? false
        // Only render the title row when there is title/icon/image content or active editing — never shift
        // the preview well vertically on hover when a card is intentionally untitled ("Add title" lives in the top bar).
        let showTitleRow = hasTitle || editingNow || hasValidSymbol || resolvedImage != nil

        VStack(alignment: .leading, spacing: LumenTokens.spaceStack) {
            // Card Display Title with inline hover-pen rename right beside the actual title text
            if showTitleRow {
                HStack(spacing: 7) {
                    if hasValidSymbol, let sym = card.symbolName {
                        Image(systemName: sym)
                            .font(.system(size: 13, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(iconAccent)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                    .fill(wellFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                                    .strokeBorder(wellBorder, lineWidth: 1)
                            )
                    } else if let nsImg = resolvedImage {
                        Image(nsImage: nsImg)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous))
                    }

                    if let editingBinding = isEditingTitle, let commitTitle = onCommitTitle {
                        InlineEditableCardTitleView(
                            title: card.title,
                            placeholder: "Add title…",
                            foregroundColor: fgColor,
                            font: LumenFontRegistry.displayFont(size: titleSize, traits: cardAppearance.typographyTraits),
                            alignment: .leading,
                            lineLimit: size.height < 118 ? 1 : 2,
                            maxFieldWidth: max(84, size.width - hPad * 2 - (hasValidSymbol || resolvedImage != nil ? 30 : 0)),
                            isParentHeaderHovered: isParentCardHovered,
                            showEmptyHintOnHover: false,
                            allowEmptyCommit: true,
                            isEditing: editingBinding,
                            onCommit: commitTitle
                        )
                    } else if hasTitle {
                        Text(card.displayShortTitle)
                            .font(LumenFontRegistry.displayFont(size: titleSize, traits: cardAppearance.typographyTraits))
                            .tracking(cardAppearance.typographyTraits.titleTracking * titleSize)
                            .foregroundStyle(fgColor)
                            .lineLimit(size.height < 118 ? 1 : 2)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            // Type-specific Lumen Preview Well (interactive click target for the card's primary action)
            typeSpecificPreviewWell(hasTitleRow: showTitleRow)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, topClearance)
        .padding(.horizontal, hPad)
        .padding(.bottom, hPad)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// Computes how many text lines fit cleanly inside a card's preview well without clipping a line in half.
    private func dynamicWellLineLimit(
        hasTitleRow: Bool,
        extraOverhead: CGFloat,
        fontSize: CGFloat,
        minimum: Int = 1
    ) -> Int {
        let baseOverhead: CGFloat = 34 + LumenTokens.spaceCard + (hasTitleRow ? 29 : 0) + extraOverhead
        let lineHeight = ceil(fontSize * 1.32)
        let available = max(lineHeight * CGFloat(minimum), size.height - baseOverhead)
        return max(minimum, Int(floor(available / lineHeight)))
    }

    /// Wraps a card's interactive well (e.g., Snippet text box, Terminal box, Browser URL well) so ONLY clicking
    /// inside the well fires the card's primary action (while dragging >= 4 pt still drags the card smoothly, and
    /// clicking card edges/header never triggers an accidental copy/run). Hovering reveals a centered action badge.
    @ViewBuilder
    private func interactiveActionWell<Content: View>(
        symbol: String,
        label: String,
        iconOnly: Bool = false,
        cornerRadius: CGFloat = LumenTokens.radiusWell,
        actionOverride: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let effectiveAction = actionOverride ?? onPrimaryAction
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let showHoverCenterBadge = isHoveringActionWell && effectiveAction != nil && !(isEditingTitle?.wrappedValue ?? false) && !isJustCopied
        let hoverFade: Animation? = reduceMotion ? nil : .easeOut(duration: 0.14)

        ZStack {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .opacity(showHoverCenterBadge ? 0.50 : 1.0)
                .animation(hoverFade, value: showHoverCenterBadge)

            Group {
                if iconOnly {
                    Image(systemName: symbol)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(theme.accentText)
                        .frame(width: 36, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: LumenTokens.radiusControl + 2, style: .continuous)
                                .fill(theme.accent)
                                .shadow(color: Color.black.opacity(theme.isDark ? 0.36 : 0.16), radius: 8, y: 2)
                        )
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: symbol)
                            .font(.system(size: 11, weight: .semibold))
                        Text(label)
                            .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(theme.accentText)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous)
                            .fill(theme.accent)
                            .shadow(color: Color.black.opacity(theme.isDark ? 0.36 : 0.16), radius: 8, y: 2)
                    )
                }
            }
            .opacity(showHoverCenterBadge ? 1 : 0)
            .scaleEffect(showHoverCenterBadge ? 1.0 : 0.94)
            .animation(hoverFade, value: showHoverCenterBadge)
            .allowsHitTesting(false)

            if let effectiveAction {
                if let onDragStarted, let onDragChanged, let onDragEnded {
                    NativeCardDragHitView(
                        activateOnClick: true,
                        onDragStarted: {
                            isHoveringActionWell = false
                            onDragStarted()
                        },
                        onDragChanged: onDragChanged,
                        onDragEnded: onDragEnded,
                        onClick: effectiveAction
                    )
                } else if useNativeWindowDrag {
                    PinnedWindowDragHeaderView(onClick: effectiveAction)
                } else {
                    Button(action: effectiveAction) {
                        Color.clear.contentShape(shape)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .overlay(
            shape
                .strokeBorder(
                    showHoverCenterBadge ? iconAccent.opacity(0.55) : Color.clear,
                    lineWidth: 1.2
                )
                .animation(hoverFade, value: showHoverCenterBadge)
                .allowsHitTesting(false)
        )
        .onHover { hovering in
            if effectiveAction != nil {
                isHoveringActionWell = hovering
            }
        }
    }

    @ViewBuilder
    private func typeSpecificPreviewWell(hasTitleRow: Bool) -> some View {
        switch card.cardType {
        case .snippet:
            snippetPreviewWell(hasTitleRow: hasTitleRow)
        case .terminal:
            interactiveActionWell(
                symbol: isRunning ? "terminal.fill" : "play.fill",
                label: isRunning ? "Open" : "Run"
            ) {
                terminalPreviewWell(hasTitleRow: hasTitleRow)
            }
        case .browser:
            interactiveActionWell(symbol: "safari.fill", label: "Open") {
                browserPreviewWell(hasTitleRow: hasTitleRow)
            }
        case .aiTask:
            interactiveActionWell(
                symbol: isRunning ? "sparkles" : "play.fill",
                label: isRunning ? "Open" : "Run"
            ) {
                aiTaskPreviewWell(hasTitleRow: hasTitleRow)
            }
        case .aiChat:
            interactiveActionWell(symbol: "bubble.left.and.text.bubble.right.fill", label: "Chat") {
                aiChatPreviewWell(hasTitleRow: hasTitleRow)
            }
        case .launcher:
            let targetEmpty = (card.typePayload.launcherPayload?.target.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
            interactiveActionWell(
                symbol: targetEmpty ? "slider.horizontal.3" : "play.fill",
                label: targetEmpty ? "Configure" : "Launch",
                actionOverride: targetEmpty ? (onOpenEditor ?? onPrimaryAction) : onPrimaryAction
            ) {
                launcherPreviewWell()
            }
        case .macro:
            let hasSteps = !(card.typePayload.macroPayload?.steps.isEmpty ?? true)
            interactiveActionWell(
                symbol: hasSteps ? "play.fill" : "slider.horizontal.3",
                label: hasSteps ? "Run" : "Add Steps",
                actionOverride: hasSteps ? onPrimaryAction : (onOpenEditor ?? onPrimaryAction)
            ) {
                macroPreviewWell(hasTitleRow: hasTitleRow)
            }
        case .checklist, .scratchpad, .fileBoard:
            interactiveActionWell(
                symbol: "arrow.up.left.and.arrow.down.right",
                label: "Open",
                actionOverride: onOpenEditor ?? onPrimaryAction
            ) {
                genericDescriptionWell(hasTitleRow: hasTitleRow)
            }
        }
    }

    @ViewBuilder
    private func snippetPreviewWell(hasTitleRow: Bool) -> some View {
        let preview = SnippetPreviewCache.summary(for: card, store: store)
        let showTokens = !preview.tokens.isEmpty && size.height >= 122
        let showPresets = !card.presets.isEmpty && size.height >= 156
        let textLines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: 18 + (showTokens ? 24 : 0) + (showPresets ? 26 : 0),
            fontSize: 11.5 * previewTextScale,
            minimum: 2
        )

        VStack(alignment: .leading, spacing: 6) {
            interactiveActionWell(
                symbol: preview.excerpt.isEmpty ? "pencil" : "doc.on.doc",
                label: preview.excerpt.isEmpty ? "Add Text" : "Copy",
                iconOnly: !preview.excerpt.isEmpty,
                actionOverride: preview.excerpt.isEmpty ? (onOpenEditor ?? onPrimaryAction) : onPrimaryAction
            ) {
                VStack(alignment: .leading, spacing: 5) {
                    if !preview.excerpt.isEmpty {
                        Text(preview.excerpt)
                            .font(LumenFontRegistry.bodyFont(size: 11.5 * previewTextScale, traits: cardAppearance.typographyTraits))
                            .foregroundStyle(fgColor.opacity(0.84))
                            .lineLimit(textLines)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    } else {
                        Text("Click to add snippet text…")
                            .font(LumenFontRegistry.bodyFont(size: 11.5 * previewTextScale, traits: cardAppearance.typographyTraits))
                            .foregroundStyle(fgColor.opacity(0.48))
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }

                    if showTokens {
                        Spacer(minLength: 2)
                        HStack(spacing: 4) {
                            ForEach(Array(preview.tokens.prefix(3).enumerated()), id: \.offset) { _, token in
                                SummonDashedTokenPill(text: token, tint: iconAccent)
                            }
                            if preview.tokens.count > 3 {
                                Text("+\(preview.tokens.count - 3)")
                                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                                    .foregroundStyle(fgColor.opacity(0.55))
                            }
                        }
                        .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showPresets {
                HStack(spacing: 4) {
                    ForEach(card.presets.prefix(3)) { preset in
                        Text(preset.name)
                            .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                            .foregroundStyle(preset.isDefaultPreset ? iconAccent : fgColor.opacity(0.65))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(preset.isDefaultPreset ? iconAccent.opacity(0.11) : wellFill)
                            )
                            .overlay(
                                Capsule().strokeBorder(preset.isDefaultPreset ? iconAccent.opacity(0.35) : wellBorder, lineWidth: 0.9)
                            )
                    }
                }
                .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func terminalPreviewWell(hasTitleRow: Bool) -> some View {
        let cmd = card.terminalCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        let dir = card.terminalDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        let showDir = !dir.isEmpty && size.height >= 118
        let cmdLines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: 18 + (showDir ? 18 : 0),
            fontSize: 11.5,
            minimum: 1
        )
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 5) {
                Text("$")
                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(LumenTokens.termRun)
                Text(cmd.isEmpty ? "Open interactive shell" : cmd)
                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .medium))
                    .foregroundStyle(LumenTokens.termCmd)
                    .lineLimit(cmdLines)
                    .truncationMode(.tail)
            }
            if showDir {
                Spacer(minLength: 2)
                Text(dir)
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .regular))
                    .foregroundStyle(LumenTokens.termText.opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .fill(LumenTokens.termBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func browserPreviewWell(hasTitleRow: Bool) -> some View {
        let cleanURL = simplifiedURLDisplay(card.browserURL)
        let descLines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: 50,
            fontSize: 11,
            minimum: 2
        )
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(iconAccent)
                Text(cleanURL)
                    .font(LumenFontRegistry.monoFont(size: 10.5, weight: .medium))
                    .foregroundStyle(fgColor.opacity(0.76))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(wellFill))
            .overlay(Capsule().strokeBorder(wellBorder, lineWidth: 1))

            if size.height >= 134 {
                VStack(alignment: .leading, spacing: 4) {
                    if card.hasDescription {
                        Text(card.cardDescription)
                            .font(LumenFontRegistry.bodyFont(size: 11, traits: theme.traits))
                            .foregroundStyle(fgColor.opacity(0.68))
                            .lineLimit(descLines)
                            .truncationMode(.tail)
                    } else {
                        RoundedRectangle(cornerRadius: 2.5).fill(fgColor.opacity(0.10)).frame(width: 96, height: 6)
                        RoundedRectangle(cornerRadius: 2.5).fill(fgColor.opacity(0.06)).frame(maxWidth: .infinity, maxHeight: 6)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func resolvedAIModelChipLabel(modelId: String, providerId: String) -> String {
        let trimmed = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare("default") == .orderedSame {
            return friendlyProviderLabel(providerId)
        }
        return trimmed
    }

    @ViewBuilder
    private func aiTaskPreviewWell(hasTitleRow: Bool) -> some View {
        let payload = card.typePayload.aiTaskPayload ?? AITaskPayload()
        let modelLabel = resolvedAIModelChipLabel(modelId: payload.modelId, providerId: payload.providerId)
        let promptPreview = previewText(from: payload.promptSegments)
        let promptLines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: 44,
            fontSize: 11.5 * previewTextScale,
            minimum: 1
        )

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text(modelLabel)
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                    .foregroundStyle(fgColor.opacity(0.75))
                    .lineLimit(1)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(wellFill))
                    .overlay(Capsule().strokeBorder(wellBorder, lineWidth: 0.9))

                if payload.worktreeMode == .isolatedWorktree {
                    Text("Worktree")
                        .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                        .foregroundStyle(iconAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(iconAccent.opacity(0.10)))
                        .overlay(Capsule().strokeBorder(iconAccent.opacity(0.30), lineWidth: 0.9))
                }
                Spacer(minLength: 0)
            }

            Text(promptPreview.isEmpty ? "Run AI task…" : promptPreview)
                .font(LumenFontRegistry.bodyFont(size: 11.5 * previewTextScale, traits: theme.traits))
                .foregroundStyle(fgColor.opacity(promptPreview.isEmpty ? 0.50 : 0.82))
                .lineLimit(promptLines)
                .truncationMode(.tail)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func aiChatPreviewWell(hasTitleRow: Bool) -> some View {
        let payload = card.typePayload.aiChatPayload ?? AIChatPayload()
        let runState = store.aiTaskManager.state(for: card.id)
        let modelLabel = resolvedAIModelChipLabel(modelId: payload.modelId, providerId: payload.providerId)
        let latestUser = runState.messages.last(where: { $0.role == "user" && !$0.markdown.isEmpty })?.markdown
            ?? payload.initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let latestAI = runState.messages.last(where: { $0.role == "assistant" && !$0.markdown.isEmpty })?.markdown
            ?? runState.lastCompletedMarkdown
        let replyLines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: latestUser.isEmpty ? 40 : 68,
            fontSize: 11,
            minimum: 1
        )

        VStack(alignment: .leading, spacing: 5) {
            Text(modelLabel)
                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                .foregroundStyle(fgColor.opacity(0.75))
                .lineLimit(1)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(wellFill))
                .overlay(Capsule().strokeBorder(wellBorder, lineWidth: 0.9))

            // Clean Lumen chat bubbles (NEVER styled like a terminal)
            VStack(alignment: .leading, spacing: 4) {
                if !latestUser.isEmpty {
                    HStack {
                        Spacer(minLength: 18)
                        Text(latestUser)
                            .font(LumenFontRegistry.bodyFont(size: 11, traits: theme.traits))
                            .foregroundStyle(theme.accentText)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(theme.accent)
                            )
                    }
                }
                if size.height >= 132 || latestUser.isEmpty {
                    Text(latestAI.isEmpty ? "Ask a question…" : latestAI)
                        .font(LumenFontRegistry.bodyFont(size: 11, traits: theme.traits))
                        .foregroundStyle(fgColor.opacity(latestAI.isEmpty ? 0.55 : 0.84))
                        .lineLimit(replyLines)
                        .truncationMode(.tail)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(wellFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(wellBorder, lineWidth: 1)
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func launcherPreviewWell() -> some View {
        let payload = card.typePayload.launcherPayload ?? LauncherPayload()
        let targetText = payload.target.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTarget = targetText.isEmpty ? "Configure target" : targetText

        HStack(spacing: 7) {
            if payload.kind == .openTarget && targetText.contains(".") && !targetText.contains("/") {
                InstalledAppIconView(bundleId: targetText, fallbackSymbol: "app.badge.fill", size: 15)
                    .foregroundStyle(iconAccent)
            } else {
                Image(systemName: launcherIcon(for: payload.kind))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(iconAccent)
            }

            Text(displayTarget)
                .font(LumenFontRegistry.bodyFont(size: 11.5, traits: theme.traits, weight: .medium))
                .foregroundStyle(fgColor.opacity(0.86))
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 4)

            Text(payload.kind.displayName.uppercased())
                .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                .foregroundStyle(fgColor.opacity(0.55))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .fill(wellFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .strokeBorder(wellBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func macroPreviewWell(hasTitleRow: Bool) -> some View {
        let steps = card.typePayload.macroPayload?.steps ?? []
        let overhead: CGFloat = 34 + LumenTokens.spaceCard + (hasTitleRow ? 34 : 0) + 20
        let maxVisible = max(2, Int(floor(max(42, size.height - overhead) / 21)))

        VStack(alignment: .leading, spacing: 5) {
            if steps.isEmpty {
                Text("Click to add automation steps…")
                    .font(LumenFontRegistry.bodyFont(size: 11, traits: theme.traits))
                    .foregroundStyle(fgColor.opacity(0.52))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(steps.prefix(maxVisible).enumerated()), id: \.element.id) { idx, step in
                        HStack(spacing: 6) {
                            Text("\(idx + 1)")
                                .font(LumenFontRegistry.monoFont(size: 9.5, weight: .semibold))
                                .foregroundStyle(iconAccentSpec.contrastingInk)
                                .frame(width: 16, height: 16)
                                .background(Circle().fill(iconAccent))
                            Text(macroStepSummary(step))
                                .font(LumenFontRegistry.bodyFont(size: 11 * previewTextScale, traits: theme.traits))
                                .foregroundStyle(fgColor.opacity(0.84))
                                .lineLimit(1)
                        }
                    }
                    if steps.count > maxVisible {
                        Text("+\(steps.count - maxVisible) more \(steps.count - maxVisible == 1 ? "step" : "steps")")
                            .font(LumenFontRegistry.monoFont(size: 9.5, weight: .medium))
                            .foregroundStyle(fgColor.opacity(0.55))
                            .padding(.leading, 22)
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .fill(wellFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .strokeBorder(wellBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func genericDescriptionWell(hasTitleRow: Bool) -> some View {
        let lines = dynamicWellLineLimit(
            hasTitleRow: hasTitleRow,
            extraOverhead: 18,
            fontSize: 11.5,
            minimum: 2
        )
        Text(card.hasDescription ? card.cardDescription : "Open \(card.cardType.displayName.lowercased())…")
            .font(LumenFontRegistry.bodyFont(size: 11.5, traits: theme.traits))
            .foregroundStyle(fgColor.opacity(card.hasDescription ? 0.72 : 0.48))
            .lineLimit(lines)
            .truncationMode(.tail)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .fill(wellFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                    .strokeBorder(wellBorder, lineWidth: 1)
            )
    }

    // MARK: - Preview Helpers

    private func previewText(from segments: [ContentSegment]) -> String {
        var out: [String] = []
        var budget = 0
        for seg in segments where budget < 1000 {
            switch seg {
            case .text(let s):
                let clean = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    out.append(clean)
                    budget += clean.count
                }
            case .reference(let ref):
                if let shortTitle = store.cachedCardShortTitle(for: ref.targetCardId) {
                    out.append("@\(shortTitle)")
                    budget += shortTitle.count + 1
                }
            }
        }
        return out.joined(separator: " ")
    }

    private func simplifiedURLDisplay(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "https://" }
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            let path = url.path == "/" ? "" : url.path
            return host + path
        }
        return trimmed
    }

    private func friendlyProviderLabel(_ providerId: String) -> String {
        formatAIProviderDisplayName(providerId: providerId, modelId: "default", registry: store.aiAgentRegistry)
    }

    private func launcherIcon(for kind: LauncherKind) -> String {
        switch kind {
        case .url: return "safari"
        case .appleShortcut: return "bolt.fill"
        case .openTarget: return "folder.fill"
        case .systemPreset: return "sparkles.rectangle.stack"
        }
    }

    private func macroStepSummary(_ step: MacroStep) -> String {
        if let targetId = step.targetCardId, let shortTitle = store.cachedCardShortTitle(for: targetId) {
            return shortTitle
        }
        switch step.kind {
        case .delay: return "Wait \(String(format: "%.1fs", step.delaySeconds))"
        case .switchProfile:
            if let pid = step.targetProfileId, let profName = store.cachedProfileName(for: pid) {
                return "Switch to \(profName)"
            }
            return "Switch profile"
        default:
            return step.kind.rawValue.capitalized
        }
    }

    // MARK: - Compact & Hero Icon/Image Modes

    @ViewBuilder
    private func compactOrHeroFace(hasValidSymbol: Bool, resolvedImage: NSImage?, showTitle: Bool) -> some View {
        let padding: CGFloat = isCompact ? 10 : 16
        let innerW = max(24, size.width - padding * 2)
        let innerH = max(24, size.height - padding * 2)
        let isWideStrip = size.width > size.height * 1.65 || size.height < 86

        Group {
            if hasValidSymbol, let sym = card.symbolName {
                if showTitle {
                    if isWideStrip {
                        HStack(spacing: isCompact ? 7 : 10) {
                            iconGlyph(sym, size: min(24, max(15, innerH * 0.45)), withBadge: !isCompact)
                            titleText(innerW: innerW - 36, innerH: innerH, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        let iconSize = min(34, max(18, innerH * 0.30))
                        VStack(spacing: isCompact ? 5 : 8) {
                            iconGlyph(sym, size: iconSize, withBadge: innerH >= 96)
                            titleText(innerW: innerW, innerH: innerH * 0.45, alignment: .center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                } else {
                    let heroSize = min(78, max(26, min(innerW, innerH) * 0.56))
                    Image(systemName: sym)
                        .font(.system(size: heroSize, weight: .regular))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(iconAccent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else if let nsImg = resolvedImage {
                if showTitle {
                    if isWideStrip {
                        let thumbSide = min(46, max(22, innerH * 0.76))
                        HStack(spacing: 10) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: thumbSide, height: thumbSide)
                                .clipShape(RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous))
                            titleText(innerW: innerW - thumbSide - 10, innerH: innerH, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        let maxImgH = max(28, innerH * 0.56)
                        VStack(spacing: isCompact ? 5 : 8) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: innerW * 0.85, maxHeight: maxImgH)
                                .clipShape(RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous))
                            titleText(innerW: innerW, innerH: innerH * 0.36, alignment: .center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                } else {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: innerW * 0.90, maxHeight: innerH * 0.88)
                        .clipShape(RoundedRectangle(cornerRadius: LumenTokens.radiusControl, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else {
                titleText(innerW: innerW, innerH: innerH, alignment: .center, emphasized: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(padding)
    }

    @ViewBuilder
    private func iconGlyph(_ symbolName: String, size: CGFloat, withBadge: Bool) -> some View {
        if withBadge {
            let boxSize = size + 14
            Image(systemName: symbolName)
                .font(.system(size: size, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(iconAccent)
                .frame(width: boxSize, height: boxSize)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
        } else {
            Image(systemName: symbolName)
                .font(.system(size: size, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(iconAccent)
        }
    }

    @ViewBuilder
    private func titleText(
        innerW: CGFloat,
        innerH: CGFloat,
        alignment: TextAlignment,
        emphasized: Bool = false
    ) -> some View {
        let baseSize: CGFloat = {
            if isCompact { return 12.5 }
            if emphasized { return min(17, max(14, innerW * 0.070)) }
            return min(15, max(13, innerW * 0.062))
        }()

        Text(card.displayShortTitle)
            .font(LumenFontRegistry.displayFont(size: baseSize, traits: theme.traits))
            .tracking(theme.traits.titleTracking * baseSize)
            .foregroundStyle(fgColor)
            .multilineTextAlignment(alignment)
            .lineLimit(innerH < 44 ? 1 : (emphasized ? 3 : 2))
            .truncationMode(.tail)
            .minimumScaleFactor(0.85)
    }
}
