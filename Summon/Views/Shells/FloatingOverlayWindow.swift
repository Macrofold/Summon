import SwiftUI
import AppKit

// MARK: - 120 Hz GPU Drag, Resize & Unified Floating Overlay Window Shell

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

/// Single reusable window management wrapper shared by Canvas Element Inspectors (Card / Zone),
/// Expanded Browser, Expanded Terminal, and AI Task/Chat Result windows so EVERY floating window in Summon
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
        let shouldSnap = shiftHeld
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
                        let nextSnapEnabled = shiftHeld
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
                    let shouldSnap = NSEvent.modifierFlags.contains(.shift)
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
