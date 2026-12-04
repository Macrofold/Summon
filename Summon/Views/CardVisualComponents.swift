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

/// Top-left card type corner badge (Copy/Paste, Terminal, Browser, etc.) with crisp brightness when focused,
/// subtly dimmed appearance when unfocused, and an optional soft pulsating glow when actively running.
struct CardTypeCornerBadgeView: View {
    let cardType: CardType
    let foregroundColor: Color
    let isRunning: Bool
    let runningGlowHex: String
    var isFocused: Bool = false
    var compact: Bool = false

    @State private var pulsePhase: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let glowColor = ColorPalette.color(fromHex: runningGlowHex)
        let iconSize: CGFloat = compact ? 10 : 11.5
        let boxSize: CGFloat = compact ? 20 : 24
        let iconOpacity: Double = isFocused ? 0.98 : 0.40
        let fillOpacity: Double = isFocused ? 0.16 : 0.05
        let borderOpacity: Double = isFocused ? 0.32 : 0.08

        ZStack {
            if isRunning {
                // Soft, pulsating outer halo glow (steady when Reduce Motion is enabled)
                Circle()
                    .fill(glowColor.opacity(pulsePhase ? 0.55 : 0.22))
                    .frame(width: boxSize + 6, height: boxSize + 6)
                    .blur(radius: pulsePhase ? 7 : 4)
                    .scaleEffect(pulsePhase ? 1.18 : 0.94)
            }

            Image(systemName: cardType.badgeIconName)
                .font(.system(size: iconSize, weight: isFocused ? .bold : .medium))
                .foregroundStyle(isRunning ? glowColor : foregroundColor.opacity(iconOpacity))
                .frame(width: boxSize, height: boxSize)
                .background(
                    Circle()
                        .fill(isRunning ? glowColor.opacity(0.16) : foregroundColor.opacity(fillOpacity))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isRunning ? glowColor.opacity(pulsePhase ? 0.78 : 0.42) : foregroundColor.opacity(borderOpacity),
                            lineWidth: isRunning ? 1.2 : (isFocused ? 1.0 : 0.7)
                        )
                )
        }
        .frame(width: boxSize, height: boxSize)
        .onAppear {
            startPulseIfNeeded()
        }
        .onChange(of: isRunning) { _, running in
            if running {
                startPulseIfNeeded()
            } else {
                pulsePhase = false
            }
        }
        .allowsHitTesting(false)
        .accessibilityLabel(isRunning ? "\(cardType.displayName), running" : cardType.displayName)
    }

    private func startPulseIfNeeded() {
        guard isRunning else {
            pulsePhase = false
            return
        }
        if reduceMotion {
            pulsePhase = true
        } else {
            pulsePhase = false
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

/// Provider pill showing the brand name immediately followed by its rounded-square platform logo
/// (e.g., `Claude Code [Claude Logo]`) consistently across AI Quick Chat, AI Task, and Editor views.
struct ProviderBrandLabelView: View {
    let providerId: String
    let displayName: String
    var logoSize: CGFloat = 16
    var fontSize: CGFloat = 11.5
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        HStack(spacing: 5) {
            Text(displayName)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            PlatformBrandLogoView(providerId: providerId, size: logoSize)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(theme.subtleFill.opacity(0.95)))
        .overlay(Capsule().strokeBorder(theme.border.opacity(0.65), lineWidth: 0.7))
    }
}

// MARK: - Unified Floating Overlay Window Container (Consistent Drag, 8-Edge Resize, Focus & Shift-Snap)

/// Single reusable window management wrapper shared by Master List, Card Editor, Expanded Browser,
/// Expanded Terminal, AI Quick Chat, and AI Task Result windows so EVERY floating window in Summon
/// shares identical full-bar top dragging, 8-edge universal 16-pt grid snapping, click-to-focus, and surface styling.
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

    @State private var isDragging = false
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?
    @State private var liveOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?

    @Environment(\.resolvedTheme) private var theme

    private var currentFrame: CGRect {
        if let liveFrame { return liveFrame }
        return CGRect(origin: liveOrigin ?? baseFrame.origin, size: baseFrame.size)
    }

    var body: some View {
        let frame = currentFrame
        let isFocused = (store.focusedSurface == surface)
        let usesFrosted = theme.effectiveMaterialStyle.usesFrostedBackdrop
        let headerFillOpacity: Double = isFocused
            ? (usesFrosted ? 0.70 : 1.0)
            : (usesFrosted ? 0.28 : 0.84)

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
                    .gesture(windowDragGesture(baseFrame: frame))

                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: frame.width, height: frame.height)
            .contentPanelSurface(
                cornerRadius: cornerRadius ?? max(14, theme.traits.panelCornerRadius),
                elevation: elevation,
                isFocused: isFocused
            )

            // Consistent 8-edge resize perimeter with slim 4 pt top rim so top bar dragging always feels natural
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if !isResizing {
                        isResizing = true
                        resizeStartFrame = frame
                        activeResizeEdge = edge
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
                    store.activeSnapPoint = nil
                    store.isShiftSnappingActive = false
                }
            )
        }
        .frame(width: frame.width, height: frame.height)
        .trackOverlayFocusSurface(surface, layerPriority: layerPriority, subOrder: subOrder)
        .onChange(of: store.isShiftSnappingActive) { _, shiftHeld in
            if isDragging, let raw = rawDragOrigin {
                let snapped = GeometryAdapter.clampedSnappedOrigin(
                    raw,
                    size: currentFrame.size,
                    usableSize: store.usableCanvasSize,
                    snapToGrid: shiftHeld,
                    margin: margin
                )
                liveOrigin = snapped
                store.activeSnapPoint = shiftHeld ? snapped : nil
            } else if isResizing, let edge = activeResizeEdge {
                applyResize(edge: edge, delta: lastResizeDelta, shiftHeld: shiftHeld)
            }
        }
        .offset(x: frame.minX, y: frame.minY)
    }

    private func applyResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        if store.isShiftSnappingActive != shiftHeld {
            store.isShiftSnappingActive = shiftHeld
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
            snapToGrid: shiftHeld
        )
        liveFrame = resized
        store.activeSnapPoint = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
    }

    private func windowDragGesture(baseFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartOrigin = baseFrame.origin
                }
                if let start = dragStartOrigin {
                    let raw = CGPoint(
                        x: start.x + value.translation.width,
                        y: start.y + value.translation.height
                    )
                    rawDragOrigin = raw
                    let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                    if store.isShiftSnappingActive != shiftHeld {
                        store.isShiftSnappingActive = shiftHeld
                    }
                    let positioned = GeometryAdapter.clampedSnappedOrigin(
                        raw,
                        size: baseFrame.size,
                        usableSize: store.usableCanvasSize,
                        snapToGrid: shiftHeld,
                        margin: margin
                    )
                    liveOrigin = positioned
                    let nextSnap: CGPoint? = shiftHeld ? positioned : nil
                    if store.activeSnapPoint != nextSnap {
                        store.activeSnapPoint = nextSnap
                    }
                }
            }
            .onEnded { _ in
                if let finalOrigin = liveOrigin {
                    onCommitFrame(CGRect(origin: finalOrigin, size: baseFrame.size))
                }
                isDragging = false
                dragStartOrigin = nil
                rawDragOrigin = nil
                liveOrigin = nil
                store.activeSnapPoint = nil
                store.isShiftSnappingActive = false
            }
    }
}
