import SwiftUI
import AppKit

// MARK: - Focus Surface Registration & Instant (`0 ms`) Styled UI Tooltip System

extension View {
    /// Passively registers this view's screen bounds with `OverlayPanel` so clicking anywhere inside it
    /// (including buttons, scroll views, text fields, `WKWebView`, or `SwiftTerm`) reliably updates
    /// `store.focusedSurface` without ever intercepting or blocking mouse events.
    func trackOverlayFocusSurface(
        _ surface: OverlayFocusedSurface,
        layerPriority: Int,
        subOrder: Int = 0
    ) -> some View {
        background(
            OverlayFocusRegionBridge(
                surface: surface,
                layerPriority: layerPriority,
                subOrder: subOrder
            )
            .allowsHitTesting(false)
        )
    }

    /// Universal instant (`0 ms`) theme-styled UI hover callout replacing slow native macOS `.help(...)` tooltips.
    /// Computes anchor coordinates lazily only on hover-enter with zero per-frame layout or drag overhead.
    func summonTooltip(_ title: String, subtitle: String? = nil, tags: [String] = []) -> some View {
        modifier(SummonInstantTooltipModifier(title: title, subtitle: subtitle, tags: tags))
    }
}

public struct SummonTooltipPayload: Equatable {
    public let id: UUID
    public let title: String
    public let subtitle: String?
    public let tags: [String]
    public let anchorRect: CGRect
}

@MainActor
@Observable
public final class SummonTooltipManager {
    public var activeTooltip: SummonTooltipPayload?

    public init() {}

    public func show(id: UUID, title: String, subtitle: String? = nil, tags: [String] = [], anchorRect: CGRect) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, anchorRect.width > 0, anchorRect.height > 0 else { return }
        let cleanedTags = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        activeTooltip = SummonTooltipPayload(
            id: id,
            title: trimmed,
            subtitle: subtitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? subtitle : nil,
            tags: cleanedTags,
            anchorRect: anchorRect
        )
    }

    public func hide(id: UUID) {
        if activeTooltip?.id == id {
            activeTooltip = nil
        }
    }

    public func hideAll() {
        activeTooltip = nil
    }
}

private struct SummonTooltipManagerKey: EnvironmentKey {
    static let defaultValue: SummonTooltipManager? = nil
}

extension EnvironmentValues {
    var summonTooltipManager: SummonTooltipManager? {
        get { self[SummonTooltipManagerKey.self] }
        set { self[SummonTooltipManagerKey.self] = newValue }
    }
}

@MainActor
private final class TooltipAnchorViewBox {
    weak var view: NSView?

    func windowTopLeftRect() -> CGRect {
        guard let view, let window = view.window, let contentView = window.contentView else {
            return .zero
        }
        // When the hovered control lives inside an NSPopover attached to the overlay/settings window,
        // convert through screen coordinates into the parent window's top-left coordinate space so the
        // tooltip aligns precisely over the popover button instead of clamping to (0, 0).
        if let parentWindow = window.parent, let parentContent = parentWindow.contentView {
            let rectInWindow = view.convert(view.bounds, to: nil)
            let rectOnScreen = window.convertToScreen(rectInWindow)
            let rectInParent = parentWindow.convertFromScreen(rectOnScreen)
            let rectInParentContent = parentContent.convert(rectInParent, from: nil)
            let topY = parentContent.isFlipped
                ? rectInParentContent.minY
                : (parentContent.bounds.height - rectInParentContent.maxY)
            return CGRect(x: rectInParentContent.minX, y: topY, width: rectInParentContent.width, height: rectInParentContent.height)
        }
        let rectInContent = view.convert(view.bounds, to: contentView)
        let topY = contentView.isFlipped
            ? rectInContent.minY
            : (contentView.bounds.height - rectInContent.maxY)
        return CGRect(x: rectInContent.minX, y: topY, width: rectInContent.width, height: rectInContent.height)
    }
}

private struct TooltipAnchorBridge: NSViewRepresentable {
    let box: TooltipAnchorViewBox

    func makeNSView(context: Context) -> PassiveAnchorNSView {
        let view = PassiveAnchorNSView()
        box.view = view
        return view
    }

    func updateNSView(_ nsView: PassiveAnchorNSView, context: Context) {
        box.view = nsView
    }

    final class PassiveAnchorNSView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private struct SummonInstantTooltipModifier: ViewModifier {
    let title: String
    let subtitle: String?
    let tags: [String]

    @Environment(\.summonTooltipManager) private var manager
    @State private var token = UUID()
    @State private var anchorBox = TooltipAnchorViewBox()

    func body(content: Content) -> some View {
        content
            .background(TooltipAnchorBridge(box: anchorBox).allowsHitTesting(false))
            .onHover { hovering in
                guard let manager else { return }
                if hovering {
                    let rect = anchorBox.windowTopLeftRect()
                    manager.show(id: token, title: title, subtitle: subtitle, tags: tags, anchorRect: rect)
                } else {
                    manager.hide(id: token)
                }
            }
            .onDisappear {
                manager?.hide(id: token)
            }
    }
}

struct SummonTooltipCaretShape: Shape {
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

/// Strokes only the two angled sides of the tooltip caret so no seam line cuts across its base.
private struct SummonTooltipCaretEdgesShape: Shape {
    let pointsDown: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        return path
    }
}

/// Sizes a child to its natural width up to `maxWidth` while computing its true wrapped height.
/// Unlike `.frame(maxWidth:)` + `.fixedSize(horizontal: true, vertical: true)`, this never measures
/// single-line unwrapped height and guarantees multiline tooltip text stays strictly inside its background.
struct MaxWidthWrappingLayout: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let cap = max(40, min(maxWidth, proposal.width ?? maxWidth))
        let fitting = subview.sizeThatFits(ProposedViewSize(width: cap, height: nil))
        return CGSize(width: min(cap, ceil(fitting.width)), height: ceil(fitting.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

/// Caps a child's proposed height at `maxHeight` while sizing strictly to the child's actual fitted height
/// (preventing `.frame(maxHeight:)` from stretching popovers into empty top/bottom whitespace).
struct MaxHeightFittingLayout: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let cappedHeight = max(80, min(maxHeight, proposal.height ?? maxHeight))
        let fitting = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: cappedHeight))
        return CGSize(width: ceil(fitting.width), height: min(cappedHeight, ceil(fitting.height)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

/// Compact wrapping flow layout for subtle tag chips inside tooltips so tags never clip horizontally.
private struct TooltipWrappingTagsLayout: Layout {
    let spacing: CGFloat
    let rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxW {
                currentX = 0
                currentY += rowHeight + rowSpacing
                rowHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: ceil(maxUsedWidth), height: ceil(currentY + rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX, currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + rowSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), anchor: .topLeading, proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Shared styled tooltip bubble card reused by both `SummonTooltipOverlayHost` and desktop pinned-card tooltips.
/// Follows Lumen's crisp dark hover tip (`tip-bg` `#0E0F12`, `tip-ink` `#FFFFFF`, `8 px` radius).
struct SummonTooltipBubbleContent: View {
    let title: String
    let subtitle: String?
    var tags: [String] = []
    let maxWidth: CGFloat
    var includeShadow: Bool = true
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
        let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.14)

        MaxWidthWrappingLayout(maxWidth: maxWidth) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(LumenTokens.tipInkLight)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(LumenFontRegistry.uiFont(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.80))
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                }

                if !tags.isEmpty {
                    TooltipWrappingTagsLayout(spacing: 4, rowSpacing: 4) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.86))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.white.opacity(0.11))
                                )
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tipBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(tipBorder, lineWidth: 1)
        )
        .shadow(
            color: includeShadow ? Color.black.opacity(theme.isDark ? 0.52 : 0.28) : .clear,
            radius: includeShadow ? 14 : 0,
            y: includeShadow ? 6 : 0
        )
    }
}

private struct SummonTooltipMeasurement: Equatable {
    let tipId: UUID?
    let size: CGSize
}

private struct SummonTooltipMeasuredSizeKey: PreferenceKey {
    static var defaultValue: SummonTooltipMeasurement {
        SummonTooltipMeasurement(tipId: nil, size: CGSize(width: 180, height: 36))
    }
    static func reduce(value: inout SummonTooltipMeasurement, nextValue: () -> SummonTooltipMeasurement) {
        value = nextValue()
    }
}

/// Topmost non-hit-testing overlay rendering instant (`0 ms`) theme-styled tooltips cleanly above every
/// window, modal, and scroll view without ever clipping or overflowing.
struct SummonTooltipOverlayHost: View {
    let manager: SummonTooltipManager
    let containerSize: CGSize

    @State private var bubbleSize: CGSize = CGSize(width: 180, height: 36)
    @State private var measuredTipId: UUID? = nil
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        if let tip = manager.activeTooltip, containerSize.width > 0, containerSize.height > 0 {
            let gap: CGFloat = 7
            let caretW: CGFloat = 10
            let caretH: CGFloat = 5
            let maxW = min(304, max(180, containerSize.width - 24))
            let isMeasured = (measuredTipId == tip.id)
            let measuredW = isMeasured ? min(maxW, max(64, bubbleSize.width)) : min(maxW, 220)
            let measuredH = isMeasured ? max(28, bubbleSize.height) : 48

            // Prefer showing above the control; flip cleanly below if near the top edge.
            let fitsAbove = (tip.anchorRect.minY - measuredH - gap) >= 10
            let fitsBelow = (tip.anchorRect.maxY + gap + measuredH) <= (containerSize.height - 10)
            let placeBelow = !fitsAbove && fitsBelow
            let rawX = tip.anchorRect.midX - measuredW / 2
            let clampedX = max(10, min(containerSize.width - measuredW - 10, rawX))
            let caretX = max(14, min(measuredW - 14, tip.anchorRect.midX - clampedX))
            let yPos = placeBelow
                ? min(containerSize.height - measuredH - 10, tip.anchorRect.maxY + gap)
                : max(10, min(containerSize.height - measuredH - 10, tip.anchorRect.minY - measuredH - gap))

            let tipBg = theme.isDark ? ColorPalette.color(fromHex: "#1C1F26") : LumenTokens.tipBgLight
            let tipBorder = theme.isDark ? ColorPalette.color(fromHex: "#343946") : Color.white.opacity(0.14)

            VStack(alignment: .leading, spacing: 0) {
                if placeBelow {
                    SummonTooltipCaretShape(pointsDown: false)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretEdgesShape(pointsDown: false).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: 1)
                        .zIndex(1)
                }

                SummonTooltipBubbleContent(
                    title: tip.title,
                    subtitle: tip.subtitle,
                    tags: tip.tags,
                    maxWidth: maxW,
                    includeShadow: true
                )

                if !placeBelow {
                    SummonTooltipCaretShape(pointsDown: true)
                        .fill(tipBg)
                        .overlay(SummonTooltipCaretEdgesShape(pointsDown: true).stroke(tipBorder, lineWidth: 1))
                        .frame(width: caretW, height: caretH)
                        .offset(x: caretX - caretW / 2, y: -1)
                        .zIndex(1)
                }
            }
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: SummonTooltipMeasuredSizeKey.self,
                        value: SummonTooltipMeasurement(tipId: tip.id, size: geo.size)
                    )
                }
            )
            .onPreferenceChange(SummonTooltipMeasuredSizeKey.self) { measurement in
                guard measurement.tipId == tip.id else { return }
                if measuredTipId != tip.id || bubbleSize != measurement.size {
                    measuredTipId = tip.id
                    bubbleSize = measurement.size
                }
            }
            .opacity(isMeasured ? 1 : 0)
            .offset(x: clampedX, y: yPos)
            .id(tip.id)
            .allowsHitTesting(false)
            .zIndex(999)
        }
    }
}

/// Passive zero-hit-test AppKit marker registering a SwiftUI surface's frame with `OverlayPanel`.
/// Because `hitTest(_:)` returns `nil`, it never steals clicks, drags, scroll events, or cursor rects.
private struct OverlayFocusRegionBridge: NSViewRepresentable {
    let surface: OverlayFocusedSurface
    let layerPriority: Int
    let subOrder: Int

    func makeNSView(context: Context) -> FocusRegionMarkerNSView {
        let view = FocusRegionMarkerNSView()
        view.updateRegistration(surface: surface, layerPriority: layerPriority, subOrder: subOrder)
        return view
    }

    func updateNSView(_ nsView: FocusRegionMarkerNSView, context: Context) {
        nsView.updateRegistration(surface: surface, layerPriority: layerPriority, subOrder: subOrder)
    }

    final class FocusRegionMarkerNSView: NSView {
        private let regionId = UUID()
        private weak var registeredPanel: OverlayPanel?
        private var currentSurface: OverlayFocusedSurface = .none
        private var currentLayerPriority: Int = 0
        private var currentSubOrder: Int = 0

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        func updateRegistration(surface: OverlayFocusedSurface, layerPriority: Int, subOrder: Int) {
            let panel = window as? OverlayPanel
            if currentSurface == surface,
               currentLayerPriority == layerPriority,
               currentSubOrder == subOrder,
               registeredPanel === panel {
                return
            }
            currentSurface = surface
            currentLayerPriority = layerPriority
            currentSubOrder = subOrder
            syncWithPanel()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil {
                registeredPanel?.unregisterFocusRegion(id: regionId)
                registeredPanel = nil
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncWithPanel()
        }

        private func syncWithPanel() {
            if let panel = window as? OverlayPanel {
                if let prev = registeredPanel, prev !== panel {
                    prev.unregisterFocusRegion(id: regionId)
                }
                registeredPanel = panel
                panel.registerFocusRegion(
                    id: regionId,
                    view: self,
                    surface: currentSurface,
                    layerPriority: currentLayerPriority,
                    subOrder: currentSubOrder
                )
            } else if let prev = registeredPanel {
                prev.unregisterFocusRegion(id: regionId)
                registeredPanel = nil
            }
        }
    }
}
