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
    let imageStore: ImageAssetStore
    let style: Style

    var body: some View {
        let bg = ColorPalette.color(fromHex: card.backgroundColorHex)
        let fg = ColorPalette.color(fromHex: card.foregroundColorHex)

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
                fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.backgroundColorHex))
            }

        case .image:
            if let assetId = card.imageAssetId,
               let img = imageStore.thumbnail(for: assetId, maxPixelSize: 64) {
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
                fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.backgroundColorHex))
            }

        case .text:
            fallbackView(textFallback, bg: ColorPalette.color(fromHex: card.backgroundColorHex))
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

/// Native macOS-style invisible 8-edge & corner window resize perimeter overlay.
/// Hovering any edge or corner shows the standard macOS resize cursor and dragging resizes cleanly
/// from that edge/corner—no visible resize arrow glyph needed.
struct EdgeResizeOverlay: View {
    let onResizeChanged: (ResizeEdge, CGSize) -> Void
    let onResizeEnded: (ResizeEdge) -> Void

    private let edgeThickness: CGFloat = 7
    private let cornerSize: CGFloat = 13

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let hSpan = max(4, w - cornerSize * 2)
            let vSpan = max(4, h - cornerSize * 2)

            ZStack(alignment: .topLeading) {
                // Top & Bottom edges
                resizeZone(.top)
                    .frame(width: hSpan, height: edgeThickness)
                    .offset(x: cornerSize, y: 0)

                resizeZone(.bottom)
                    .frame(width: hSpan, height: edgeThickness)
                    .offset(x: cornerSize, y: max(0, h - edgeThickness))

                // Left & Right edges
                resizeZone(.left)
                    .frame(width: edgeThickness, height: vSpan)
                    .offset(x: 0, y: cornerSize)

                resizeZone(.right)
                    .frame(width: edgeThickness, height: vSpan)
                    .offset(x: max(0, w - edgeThickness), y: cornerSize)

                // Four corners (layered above edges so corners win at intersections)
                resizeZone(.topLeft)
                    .frame(width: cornerSize, height: cornerSize)
                    .offset(x: 0, y: 0)

                resizeZone(.topRight)
                    .frame(width: cornerSize, height: cornerSize)
                    .offset(x: max(0, w - cornerSize), y: 0)

                resizeZone(.bottomLeft)
                    .frame(width: cornerSize, height: cornerSize)
                    .offset(x: 0, y: max(0, h - cornerSize))

                resizeZone(.bottomRight)
                    .frame(width: cornerSize, height: cornerSize)
                    .offset(x: max(0, w - cornerSize), y: max(0, h - cornerSize))
            }
        }
    }

    @ViewBuilder
    private func resizeZone(_ edge: ResizeEdge) -> some View {
        ResizeHandleStrip(
            edge: edge,
            onChanged: { delta in onResizeChanged(edge, delta) },
            onEnded: { onResizeEnded(edge) }
        )
    }
}

private struct ResizeHandleStrip: View {
    let edge: ResizeEdge
    let onChanged: (CGSize) -> Void
    let onEnded: () -> Void

    var body: some View {
        ResizeCursorRectView(cursor: Self.cursor(for: edge))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("canvasSpace"))
                    .onChanged { value in
                        onChanged(value.translation)
                    }
                    .onEnded { _ in
                        onEnded()
                    }
            )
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

/// Native AppKit cursor-rect tracking view so macOS WindowServer holds the exact resize cursor
/// solidly while hovering any edge or corner—zero flicker or fighting with SwiftUI hover states.
private struct ResizeCursorRectView: NSViewRepresentable {
    let cursor: NSCursor

    func makeNSView(context: Context) -> CursorRectNSView {
        let view = CursorRectNSView()
        view.trackingCursor = cursor
        return view
    }

    func updateNSView(_ nsView: CursorRectNSView, context: Context) {
        if nsView.trackingCursor !== cursor {
            nsView.trackingCursor = cursor
            nsView.window?.invalidateCursorRects(for: nsView)
        }
    }

    final class CursorRectNSView: NSView {
        var trackingCursor: NSCursor = .arrow

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: trackingCursor)
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            window?.invalidateCursorRects(for: self)
        }
    }
}

/// Top-left card type corner badge (Copy/Paste, Terminal, Browser) with an optional soft, pulsating glow
/// when a Terminal process or minimized/open Browser session is actively running.
struct CardTypeCornerBadgeView: View {
    let cardType: CardType
    let foregroundColor: Color
    let isRunning: Bool
    let runningGlowHex: String
    var compact: Bool = false

    @State private var pulsePhase: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let glowColor = ColorPalette.color(fromHex: runningGlowHex)
        let iconSize: CGFloat = compact ? 10 : 11.5
        let boxSize: CGFloat = compact ? 20 : 24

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
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isRunning ? glowColor : foregroundColor.opacity(0.62))
                .frame(width: boxSize, height: boxSize)
                .background(
                    Circle()
                        .fill(isRunning ? glowColor.opacity(0.16) : foregroundColor.opacity(0.08))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isRunning ? glowColor.opacity(pulsePhase ? 0.78 : 0.42) : foregroundColor.opacity(0.12),
                            lineWidth: isRunning ? 1.2 : 0.75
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
            .help("Custom \(label.lowercased()) color")
            .accessibilityLabel("Custom \(label.lowercased()) color")
        }
    }
}
