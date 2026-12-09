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
        let resolved = card.resolvedColors(for: theme)
        let bg = ColorPalette.color(fromHex: resolved.backgroundHex)
        let fg = ColorPalette.color(fromHex: resolved.foregroundHex)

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

/// Native macOS-style invisible 8-edge & corner window resize perimeter overlay backed by ONE lightweight
/// AppKit `NSView` (8× fewer views & zero per-edge SwiftUI gestures compared to 8 separate strip overlays).
/// Interior hits return `nil` from `hitTest` so card clicks, drag headers, buttons, and terminals stay untouched.
struct EdgeResizeOverlay: NSViewRepresentable {
    let onResizeChanged: (ResizeEdge, CGSize) -> Void
    let onResizeEnded: (ResizeEdge) -> Void
    /// Slim top rim (`4 pt` by default) keeps window top drag bars immediately grabbable right up near the top border.
    var topEdgeThickness: CGFloat = 4
    var edgeThickness: CGFloat = 6
    var cornerSize: CGFloat = 10

    func makeNSView(context: Context) -> UnifiedEdgeResizeNSView {
        let view = UnifiedEdgeResizeNSView()
        configure(view)
        return view
    }

    func updateNSView(_ nsView: UnifiedEdgeResizeNSView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: UnifiedEdgeResizeNSView) {
        view.onResizeChanged = onResizeChanged
        view.onResizeEnded = onResizeEnded
        let dimsChanged = view.topEdgeThickness != topEdgeThickness
            || view.edgeThickness != edgeThickness
            || view.cornerSize != cornerSize
        if dimsChanged {
            view.topEdgeThickness = topEdgeThickness
            view.edgeThickness = edgeThickness
            view.cornerSize = cornerSize
            view.window?.invalidateCursorRects(for: view)
        }
    }

    final class UnifiedEdgeResizeNSView: NSView {
        var onResizeChanged: ((ResizeEdge, CGSize) -> Void)?
        var onResizeEnded: ((ResizeEdge) -> Void)?
        var topEdgeThickness: CGFloat = 4
        var edgeThickness: CGFloat = 6
        var cornerSize: CGFloat = 10

        private var activeEdge: ResizeEdge?
        private var dragStartScreen: NSPoint = .zero

        override var isFlipped: Bool { true }

        private func edgeAt(_ pt: NSPoint) -> ResizeEdge? {
            let w = bounds.width
            let h = bounds.height
            guard w > 12, h > 12, bounds.contains(pt) else { return nil }
            let c = min(cornerSize, min(w, h) * 0.35)
            // Corners win at intersections
            if pt.x <= c && pt.y <= c { return .topLeft }
            if pt.x >= w - c && pt.y <= c { return .topRight }
            if pt.x <= c && pt.y >= h - c { return .bottomLeft }
            if pt.x >= w - c && pt.y >= h - c { return .bottomRight }
            // Edges
            if pt.y <= topEdgeThickness { return .top }
            if pt.y >= h - edgeThickness { return .bottom }
            if pt.x <= edgeThickness { return .left }
            if pt.x >= w - edgeThickness { return .right }
            return nil
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = convert(point, from: superview)
            return edgeAt(local) != nil ? self : nil
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            let w = bounds.width
            let h = bounds.height
            guard w > 12, h > 12 else { return }
            let c = min(cornerSize, min(w, h) * 0.35)
            let hSpan = max(0, w - c * 2)
            let vSpan = max(0, h - c * 2)

            if hSpan > 0 {
                addCursorRect(NSRect(x: c, y: 0, width: hSpan, height: topEdgeThickness), cursor: Self.cursor(for: .top))
                addCursorRect(NSRect(x: c, y: max(0, h - edgeThickness), width: hSpan, height: edgeThickness), cursor: Self.cursor(for: .bottom))
            }
            if vSpan > 0 {
                addCursorRect(NSRect(x: 0, y: c, width: edgeThickness, height: vSpan), cursor: Self.cursor(for: .left))
                addCursorRect(NSRect(x: max(0, w - edgeThickness), y: c, width: edgeThickness, height: vSpan), cursor: Self.cursor(for: .right))
            }
            addCursorRect(NSRect(x: 0, y: 0, width: c, height: c), cursor: Self.cursor(for: .topLeft))
            addCursorRect(NSRect(x: max(0, w - c), y: 0, width: c, height: c), cursor: Self.cursor(for: .topRight))
            addCursorRect(NSRect(x: 0, y: max(0, h - c), width: c, height: c), cursor: Self.cursor(for: .bottomLeft))
            addCursorRect(NSRect(x: max(0, w - c), y: max(0, h - c), width: c, height: c), cursor: Self.cursor(for: .bottomRight))
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            window?.invalidateCursorRects(for: self)
        }

        override func mouseDown(with event: NSEvent) {
            let local = convert(event.locationInWindow, from: nil)
            guard let edge = edgeAt(local) else {
                super.mouseDown(with: event)
                return
            }
            activeEdge = edge
            dragStartScreen = NSEvent.mouseLocation
        }

        override func mouseDragged(with event: NSEvent) {
            guard let edge = activeEdge else { return }
            let cur = NSEvent.mouseLocation
            // AppKit screen Y grows upward; SwiftUI canvas Y grows downward.
            let delta = CGSize(width: cur.x - dragStartScreen.x, height: dragStartScreen.y - cur.y)
            onResizeChanged?(edge, delta)
        }

        override func mouseUp(with event: NSEvent) {
            guard let edge = activeEdge else { return }
            activeEdge = nil
            onResizeEnded?(edge)
        }

        private static func cursor(for edge: ResizeEdge) -> NSCursor {
            if #available(macOS 15.0, *) {
                switch edge {
                case .left:        return .frameResize(position: .left, directions: .all)
                case .right:       return .frameResize(position: .right, directions: .all)
                case .top:         return .frameResize(position: .top, directions: .all)
                case .bottom:      return .frameResize(position: .bottom, directions: .all)
                case .topLeft:     return .frameResize(position: .topLeft, directions: .all)
                case .topRight:    return .frameResize(position: .topRight, directions: .all)
                case .bottomLeft:  return .frameResize(position: .bottomLeft, directions: .all)
                case .bottomRight: return .frameResize(position: .bottomRight, directions: .all)
                }
            } else {
                switch edge {
                case .left, .right:
                    return .resizeLeftRight
                case .top, .bottom:
                    return .resizeUpDown
                case .topLeft, .bottomRight, .topRight, .bottomLeft:
                    return .crosshair
                }
            }
        }
    }
}

/// Hardware-120 Hz native AppKit drag-and-click surface for canvas cards.
/// Tracks `NSEvent.mouseLocation` directly in screen space without SwiftUI `DragGesture` latency,
/// cleanly distinguishes clicks (`< dragThreshold`) from drags, and leaves right-click context menus untouched.
struct NativeCardDragHitView: NSViewRepresentable {
    let activateOnClick: Bool
    var hoverEdgeInset: CGFloat = 0
    var onHoverInteriorChanged: ((Bool) -> Void)? = nil
    let onDragStarted: () -> Void
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: (Bool) -> Void
    let onClick: () -> Void

    func makeNSView(context: Context) -> CardDragHitNSView {
        let view = CardDragHitNSView()
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: CardDragHitNSView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: CardDragHitNSView) {
        view.activateOnClick = activateOnClick
        view.hoverEdgeInset = hoverEdgeInset
        view.onHoverInteriorChanged = onHoverInteriorChanged
        view.onDragStarted = onDragStarted
        view.onDragChanged = onDragChanged
        view.onDragEnded = onDragEnded
        view.onClick = onClick
    }

    final class CardDragHitNSView: NSView {
        var activateOnClick: Bool = true
        var hoverEdgeInset: CGFloat = 0
        var onHoverInteriorChanged: ((Bool) -> Void)?
        var onDragStarted: (() -> Void)?
        var onDragChanged: ((CGSize) -> Void)?
        var onDragEnded: ((Bool) -> Void)?
        var onClick: (() -> Void)?

        private var dragStartScreen: NSPoint = .zero
        private var didDrag = false
        private var isTracking = false
        private var isHoveringInterior = false
        private var trackingArea: NSTrackingArea?

        override var isFlipped: Bool { true }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil, let existing = trackingArea {
                removeTrackingArea(existing)
                trackingArea = nil
                isHoveringInterior = false
            }
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        private func isPointInInterior(_ pt: NSPoint) -> Bool {
            guard bounds.contains(pt) else { return false }
            guard hoverEdgeInset > 0 else { return true }
            return pt.x >= hoverEdgeInset
                && pt.x <= bounds.width - hoverEdgeInset
                && pt.y >= 1
                && pt.y <= bounds.height - hoverEdgeInset
        }

        private func updateInteriorHover(with event: NSEvent) {
            guard onHoverInteriorChanged != nil else { return }
            guard (window?.alphaValue ?? 0) > 0.01 else {
                if isHoveringInterior {
                    isHoveringInterior = false
                    onHoverInteriorChanged?(false)
                }
                return
            }
            let local = convert(event.locationInWindow, from: nil)
            let inside = isPointInInterior(local)
            if inside != isHoveringInterior {
                isHoveringInterior = inside
                onHoverInteriorChanged?(inside)
            }
        }

        override func mouseEntered(with event: NSEvent) {
            updateInteriorHover(with: event)
        }

        override func mouseMoved(with event: NSEvent) {
            updateInteriorHover(with: event)
        }

        override func mouseExited(with event: NSEvent) {
            if isHoveringInterior {
                isHoveringInterior = false
                onHoverInteriorChanged?(false)
            }
        }

        override func mouseDown(with event: NSEvent) {
            dragStartScreen = NSEvent.mouseLocation
            didDrag = false
            isTracking = true
        }

        override func mouseDragged(with event: NSEvent) {
            guard isTracking else { return }
            let cur = NSEvent.mouseLocation
            // AppKit screen Y grows upward; SwiftUI canvas Y grows downward.
            let delta = CGSize(width: cur.x - dragStartScreen.x, height: dragStartScreen.y - cur.y)
            if !didDrag {
                if hypot(delta.width, delta.height) < GeometryAdapter.dragThreshold {
                    return
                }
                didDrag = true
                if isHoveringInterior {
                    isHoveringInterior = false
                    onHoverInteriorChanged?(false)
                }
                onDragStarted?()
            }
            onDragChanged?(delta)
        }

        override func mouseUp(with event: NSEvent) {
            guard isTracking else { return }
            isTracking = false
            if didDrag {
                didDrag = false
                onDragEnded?(true)
            } else {
                onClick?()
            }
        }
    }
}

/// Native AppKit drag handle for the floating top Control Bar:
/// - WindowServer-managed `.pointingHand` cursor rect (never flickers back to arrow inside NSPanel)
/// - Pixel-1 zero-dead-zone screen-space tracking (no competing SwiftUI double-tap gesture delay)
/// - Clean double-click callback to reset the Control Bar back to top center
struct ControlBarDragHandleView: NSViewRepresentable {
    let onDragStarted: () -> Void
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: (Bool) -> Void
    let onDoubleClick: () -> Void

    func makeNSView(context: Context) -> DragHandleNSView {
        let view = DragHandleNSView()
        update(view)
        return view
    }

    func updateNSView(_ nsView: DragHandleNSView, context: Context) {
        update(nsView)
    }

    private func update(_ view: DragHandleNSView) {
        view.onDragStarted = onDragStarted
        view.onDragChanged = onDragChanged
        view.onDragEnded = onDragEnded
        view.onDoubleClick = onDoubleClick
    }

    final class DragHandleNSView: NSView {
        var onDragStarted: (() -> Void)?
        var onDragChanged: ((CGSize) -> Void)?
        var onDragEnded: ((Bool) -> Void)?
        var onDoubleClick: (() -> Void)?

        private var dragStartScreen: NSPoint = .zero
        private var didDrag = false
        private var isTracking = false

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .pointingHand)
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            window?.invalidateCursorRects(for: self)
        }

        override func mouseDown(with event: NSEvent) {
            dragStartScreen = NSEvent.mouseLocation
            didDrag = false
            isTracking = true
            onDragStarted?()
        }

        override func mouseDragged(with event: NSEvent) {
            guard isTracking else { return }
            let cur = NSEvent.mouseLocation
            let dx = cur.x - dragStartScreen.x
            let dy = dragStartScreen.y - cur.y
            if !didDrag && (abs(dx) >= 1 || abs(dy) >= 1) {
                didDrag = true
            }
            onDragChanged?(CGSize(width: dx, height: dy))
        }

        override func mouseUp(with event: NSEvent) {
            guard isTracking else { return }
            let moved = didDrag
            isTracking = false
            didDrag = false
            onDragEnded?(moved)
            if !moved && event.clickCount == 2 {
                onDoubleClick?()
            }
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
                .frame(width: 72, alignment: .leading)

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

/// Isolated GPU-only drag coordinate box shared by Canvas Cards, Floating Windows, Spatial Zones,
/// and the Top Control Bar so 120 Hz pointer movement ONLY updates the outer `.offset(x:y:)`
/// without re-evaluating inner SwiftUI bodies or calling `updateNSView` on child AppKit views.
@MainActor
@Observable
final class LivePositionDragState {
    var liveOrigin: CGPoint? = nil
    var isDragging: Bool = false
}

struct PositionOffsetShell<Content: View>: View {
    let baseOrigin: CGPoint
    var extraOffset: CGSize = .zero
    let dragState: LivePositionDragState
    var liveResizeOrigin: CGPoint? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        let base = liveResizeOrigin ?? dragState.liveOrigin ?? baseOrigin
        content()
            .offset(x: base.x + extraOffset.width, y: base.y + extraOffset.height)
    }
}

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

                if showPen {
                    Button {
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
                }
            }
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
                if !collapsed.isEmpty && charBudget < 260 {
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
                    if charBudget < 260 {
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

    private var resolvedCardColors: (backgroundHex: String, foregroundHex: String) {
        card.resolvedColors(for: theme)
    }

    private var iconAccentSpec: CardIconAccentSpec {
        cardEffectiveIconAccentSpec(for: card, theme: theme, resolvedForegroundHex: resolvedCardColors.foregroundHex)
    }

    private var iconAccent: Color {
        iconAccentSpec.color
    }

    /// Gently honors the user's Reading Text Size setting inside card preview wells without overflowing compact cards.
    private var previewTextScale: CGFloat {
        min(1.18, max(0.92, CGFloat(store.settings.readingTextScale.multiplier)))
    }

    private var wellFill: Color {
        card.usesThemeDefaultSurface ? theme.subtleFill : fgColor.opacity(theme.isDark ? 0.08 : 0.05)
    }

    private var wellBorder: Color {
        card.usesThemeDefaultSurface ? theme.border : fgColor.opacity(0.18)
    }

    private var bgColor: Color {
        ColorPalette.color(fromHex: resolvedCardColors.backgroundHex)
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
        let topClearance: CGFloat = 30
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
                            font: LumenFontRegistry.displayFont(size: titleSize, traits: theme.traits),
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
                            .font(LumenFontRegistry.displayFont(size: titleSize, traits: theme.traits))
                            .tracking(theme.traits.titleTracking * titleSize)
                            .foregroundStyle(fgColor)
                            .lineLimit(size.height < 118 ? 1 : 2)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            // Type-specific Lumen Preview Well (interactive click target for the card's primary action)
            typeSpecificPreviewWell()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, topClearance)
        .padding(.horizontal, hPad)
        .padding(.bottom, hPad)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// Wraps a card's interactive well (e.g., Snippet text box, Terminal box, Browser URL well) so ONLY clicking
    /// inside the well fires the card's primary action (while dragging >= 4 pt still drags the card smoothly, and
    /// clicking card edges/header never triggers an accidental copy/run). Hovering reveals a centered action badge.
    @ViewBuilder
    private func interactiveActionWell<Content: View>(
        symbol: String,
        label: String,
        cornerRadius: CGFloat = LumenTokens.radiusWell,
        actionOverride: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let effectiveAction = actionOverride ?? onPrimaryAction
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let showHoverCenterBadge = isHoveringActionWell && effectiveAction != nil && !(isEditingTitle?.wrappedValue ?? false) && !isJustCopied

        ZStack {
            content()
                .opacity(showHoverCenterBadge ? 0.55 : 1.0)

            if showHoverCenterBadge {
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
                .allowsHitTesting(false)
            }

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
        .clipShape(shape)
        .overlay(
            shape
                .strokeBorder(
                    showHoverCenterBadge ? iconAccent.opacity(0.55) : Color.clear,
                    lineWidth: 1.2
                )
                .allowsHitTesting(false)
        )
        .onHover { hovering in
            if effectiveAction != nil {
                isHoveringActionWell = hovering
            }
        }
    }

    @ViewBuilder
    private func typeSpecificPreviewWell() -> some View {
        switch card.cardType {
        case .snippet:
            snippetPreviewWell()
        case .terminal:
            interactiveActionWell(
                symbol: isRunning ? "terminal.fill" : "play.fill",
                label: isRunning ? "Open" : "Run"
            ) {
                terminalPreviewWell()
            }
        case .browser:
            interactiveActionWell(symbol: "safari.fill", label: "Open") {
                browserPreviewWell()
            }
        case .aiTask:
            interactiveActionWell(
                symbol: isRunning ? "sparkles" : "play.fill",
                label: isRunning ? "Open" : "Run"
            ) {
                aiTaskPreviewWell()
            }
        case .aiChat:
            interactiveActionWell(symbol: "bubble.left.and.text.bubble.right.fill", label: "Chat") {
                aiChatPreviewWell()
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
                macroPreviewWell()
            }
        case .checklist, .scratchpad, .fileBoard:
            interactiveActionWell(
                symbol: "arrow.up.left.and.arrow.down.right",
                label: "Open",
                actionOverride: onOpenEditor ?? onPrimaryAction
            ) {
                genericDescriptionWell()
            }
        }
    }

    @ViewBuilder
    private func snippetPreviewWell() -> some View {
        let preview = SnippetPreviewCache.summary(for: card, store: store)
        VStack(alignment: .leading, spacing: 6) {
            interactiveActionWell(
                symbol: preview.excerpt.isEmpty ? "pencil" : "doc.on.doc",
                label: preview.excerpt.isEmpty ? "Add Text" : "Copy",
                actionOverride: preview.excerpt.isEmpty ? (onOpenEditor ?? onPrimaryAction) : onPrimaryAction
            ) {
                VStack(alignment: .leading, spacing: 5) {
                    if !preview.excerpt.isEmpty {
                        Text(preview.excerpt)
                            .font(LumenFontRegistry.bodyFont(size: 11.5 * previewTextScale, traits: theme.traits))
                            .foregroundStyle(fgColor.opacity(0.84))
                            .lineLimit(size.height >= 165 ? 3 : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("Click to add snippet text…")
                            .font(LumenFontRegistry.bodyFont(size: 11.5 * previewTextScale, traits: theme.traits))
                            .foregroundStyle(fgColor.opacity(0.48))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !preview.tokens.isEmpty && size.height >= 122 {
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
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
            }

            if !card.presets.isEmpty && size.height >= 156 {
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
    }

    @ViewBuilder
    private func terminalPreviewWell() -> some View {
        let cmd = card.terminalCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        let dir = card.terminalDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text("$")
                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(LumenTokens.termRun)
                Text(cmd.isEmpty ? "Open interactive shell" : cmd)
                    .font(LumenFontRegistry.monoFont(size: 11.5, weight: .medium))
                    .foregroundStyle(LumenTokens.termCmd)
                    .lineLimit(size.height >= 132 ? 2 : 1)
                    .truncationMode(.tail)
            }
            if !dir.isEmpty && size.height >= 118 {
                Text(dir)
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .regular))
                    .foregroundStyle(LumenTokens.termText.opacity(0.75))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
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
    private func browserPreviewWell() -> some View {
        let cleanURL = simplifiedURLDisplay(card.browserURL)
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
                            .lineLimit(2)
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
    }

    private func resolvedAIModelChipLabel(modelId: String, providerId: String) -> String {
        let trimmed = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare("default") == .orderedSame {
            return friendlyProviderLabel(providerId)
        }
        return trimmed
    }

    @ViewBuilder
    private func aiTaskPreviewWell() -> some View {
        let payload = card.typePayload.aiTaskPayload ?? AITaskPayload()
        let modelLabel = resolvedAIModelChipLabel(modelId: payload.modelId, providerId: payload.providerId)
        let promptPreview = previewText(from: payload.promptSegments)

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
                .font(LumenFontRegistry.bodyFont(size: 11.5, traits: theme.traits))
                .foregroundStyle(fgColor.opacity(promptPreview.isEmpty ? 0.50 : 0.82))
                .lineLimit(size.height >= 150 ? 2 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .fill(wellFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                        .strokeBorder(wellBorder, lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private func aiChatPreviewWell() -> some View {
        let payload = card.typePayload.aiChatPayload ?? AIChatPayload()
        let runState = store.aiTaskManager.state(for: card.id)
        let modelLabel = resolvedAIModelChipLabel(modelId: payload.modelId, providerId: payload.providerId)
        let latestUser = runState.messages.last(where: { $0.role == "user" && !$0.markdown.isEmpty })?.markdown
            ?? payload.initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let latestAI = runState.messages.last(where: { $0.role == "assistant" && !$0.markdown.isEmpty })?.markdown
            ?? runState.lastCompletedMarkdown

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
                        .lineLimit(size.height >= 155 ? 2 : 1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
        }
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
    private func macroPreviewWell() -> some View {
        let steps = card.typePayload.macroPayload?.steps ?? []
        let maxVisible = size.height >= 165 ? 3 : 2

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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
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
    private func genericDescriptionWell() -> some View {
        Text(card.hasDescription ? card.cardDescription : "Open \(card.cardType.displayName.lowercased())…")
            .font(LumenFontRegistry.bodyFont(size: 11.5, traits: theme.traits))
            .foregroundStyle(fgColor.opacity(card.hasDescription ? 0.72 : 0.48))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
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
        for seg in segments where budget < 220 {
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

// MARK: - Unified Floating Overlay Window Container (Consistent 120 Hz GPU Drag, 8-Edge Resize, Focus & Shift-Snap)

/// Single reusable window management wrapper shared by Card Editor, Expanded Browser,
/// Expanded Terminal, and AI Task/Chat Result windows so EVERY floating window in Summon
/// shares identical 120 Hz GPU-isolated dragging, 8-edge universal 16-pt grid snapping, click-to-focus, and surface styling.
struct FloatingOverlayWindow<Header: View, BodyContent: View>: View {
    let store: CanvasStore
    let surface: OverlayFocusedSurface
    let layerPriority: Int
    var subOrder: Int = 0
    let baseFrame: CGRect
    let minSize: CGSize
    var cornerRadius: CGFloat? = nil
    var elevation: CGFloat = 24
    var margin: CGFloat = GeometryAdapter.screenMargin
    let onCommitFrame: (CGRect) -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> BodyContent

    @State private var dragState = LivePositionDragState()
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?

    @Environment(\.resolvedTheme) private var theme

    private var activeSize: CGSize {
        liveFrame?.size ?? baseFrame.size
    }

    var body: some View {
        let size = activeSize
        let isFocused = (store.focusedSurface == surface)
        let usesFrosted = theme.effectiveMaterialStyle.usesFrostedBackdrop
        let headerFillOpacity: Double = isFocused
            ? (usesFrosted ? 0.70 : 1.0)
            : (usesFrosted ? 0.28 : 0.84)
        let currentBaseFrame = CGRect(origin: liveFrame?.origin ?? baseFrame.origin, size: size)

        PositionOffsetShell(
            baseOrigin: baseFrame.origin,
            dragState: dragState,
            liveResizeOrigin: liveFrame?.origin
        ) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    // Full top-bar draggable header styled with native macOS active vs. inactive titlebar depth:
                    // focused windows render bright, vivid controls; unfocused windows gently dim & desaturate the top bar.
                    header()
                        .opacity(isFocused ? 1.0 : 0.58)
                        .saturation(isFocused ? 1.0 : 0.35)
                        .frame(maxWidth: .infinity)
                        .background(theme.panelHeader.opacity(headerFillOpacity))
                        .contentShape(Rectangle())
                        .gesture(windowDragGesture(startFrame: currentBaseFrame))

                    content()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: size.width, height: size.height)
                .contentPanelSurface(
                    cornerRadius: cornerRadius ?? max(8, theme.traits.panelCornerRadius),
                    elevation: elevation,
                    isFocused: isFocused
                )

                // Consistent 8-edge resize perimeter with slim 4 pt top rim so top bar dragging always feels natural
                EdgeResizeOverlay(
                    onResizeChanged: { edge, delta in
                        if !isResizing {
                            isResizing = true
                            resizeStartFrame = currentBaseFrame
                            activeResizeEdge = edge
                            store.activeShiftDragHandler = { shiftHeld in
                                if isResizing, let activeEdge = activeResizeEdge {
                                    applyResize(edge: activeEdge, delta: lastResizeDelta, shiftHeld: shiftHeld)
                                }
                            }
                        }
                        lastResizeDelta = delta
                        applyResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                    },
                    onResizeEnded: { _ in
                        if let finalFrame = liveFrame {
                            onCommitFrame(finalFrame)
                        }
                        isResizing = false
                        resizeStartFrame = nil
                        activeResizeEdge = nil
                        liveFrame = nil
                        store.activeShiftDragHandler = nil
                        store.activeSnapPoint = nil
                        if store.isShiftSnappingActive {
                            store.isShiftSnappingActive = false
                        }
                    }
                )
            }
            .frame(width: size.width, height: size.height)
            .trackOverlayFocusSurface(surface, layerPriority: layerPriority, subOrder: subOrder)
            .onChange(of: store.isOverlayVisible) { _, visible in
                if !visible && (dragState.isDragging || isResizing) {
                    dragState.isDragging = false
                    dragState.liveOrigin = nil
                    dragStartOrigin = nil
                    rawDragOrigin = nil
                    isResizing = false
                    resizeStartFrame = nil
                    activeResizeEdge = nil
                    liveFrame = nil
                    store.activeShiftDragHandler = nil
                    store.activeSnapPoint = nil
                    if store.isShiftSnappingActive {
                        store.isShiftSnappingActive = false
                    }
                }
            }
        }
    }

    private func applyResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        let shouldSnap = !shiftHeld
        if store.isShiftSnappingActive != shouldSnap {
            store.isShiftSnappingActive = shouldSnap
        }
        let clampedMin = CGSize(
            width: min(minSize.width, max(200, store.usableCanvasSize.width - margin * 2)),
            height: min(minSize.height, max(160, store.usableCanvasSize.height - margin * 2))
        )
        let resized = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: clampedMin,
            usableSize: store.usableCanvasSize,
            margin: margin,
            snapToGrid: shouldSnap
        )
        liveFrame = resized
        store.activeSnapPoint = shouldSnap ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
    }

    private func windowDragGesture(startFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !dragState.isDragging {
                    dragState.isDragging = true
                    dragStartOrigin = startFrame.origin
                    let winSize = startFrame.size
                    store.activeShiftDragHandler = { shiftHeld in
                        guard dragState.isDragging, let raw = rawDragOrigin else { return }
                        let nextSnapEnabled = !shiftHeld
                        if store.isShiftSnappingActive != nextSnapEnabled {
                            store.isShiftSnappingActive = nextSnapEnabled
                        }
                        let snapped = GeometryAdapter.clampedSnappedOrigin(
                            raw,
                            size: winSize,
                            usableSize: store.usableCanvasSize,
                            snapToGrid: nextSnapEnabled,
                            margin: margin
                        )
                        dragState.liveOrigin = snapped
                        let nextSnap: CGPoint? = nextSnapEnabled ? snapped : nil
                        if store.activeSnapPoint != nextSnap {
                            store.activeSnapPoint = nextSnap
                        }
                    }
                }
                if let start = dragStartOrigin {
                    let raw = CGPoint(
                        x: start.x + value.translation.width,
                        y: start.y + value.translation.height
                    )
                    rawDragOrigin = raw
                    let shouldSnap = !NSEvent.modifierFlags.contains(.shift)
                    if store.isShiftSnappingActive != shouldSnap {
                        store.isShiftSnappingActive = shouldSnap
                    }
                    let positioned = GeometryAdapter.clampedSnappedOrigin(
                        raw,
                        size: startFrame.size,
                        usableSize: store.usableCanvasSize,
                        snapToGrid: shouldSnap,
                        margin: margin
                    )
                    dragState.liveOrigin = positioned
                    let nextSnap: CGPoint? = shouldSnap ? positioned : nil
                    if store.activeSnapPoint != nextSnap {
                        store.activeSnapPoint = nextSnap
                    }
                }
            }
            .onEnded { _ in
                if let finalOrigin = dragState.liveOrigin {
                    onCommitFrame(CGRect(origin: finalOrigin, size: startFrame.size))
                }
                dragState.isDragging = false
                dragState.liveOrigin = nil
                dragStartOrigin = nil
                rawDragOrigin = nil
                store.activeShiftDragHandler = nil
                store.activeSnapPoint = nil
                if store.isShiftSnappingActive {
                    store.isShiftSnappingActive = false
                }
            }
    }
}
