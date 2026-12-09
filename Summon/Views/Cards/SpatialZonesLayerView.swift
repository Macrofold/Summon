import SwiftUI
import AppKit

/// Layer 2.5 Dual-Shape Minimizable Spatial Zones Layer (`EXP08b`, `OQ-FLOW-03`, `OQ-FLOW-04`).
/// Isolated inside its own `ZStack` strictly ABOVE `ShiftGridOverlayLayer` (Layer 2) and BELOW `DedicatedCardsLayer` (Layer 3),
/// so per-zone `.zIndex` ordering NEVER escapes above cards, Master List, Card Editor, or Modals.
struct SpatialZonesLayerView: View {
    let store: CanvasStore

    var body: some View {
        let usableSize = store.usableCanvasSize
        let focusedZoneId: UUID? = {
            if case .zone(let id) = store.focusedSurface { return id }
            return nil
        }()
        ZStack(alignment: .topLeading) {
            ForEach(store.activeZonesOrdered) { zone in
                SpatialZoneItemView(
                    zone: zone,
                    usableSize: usableSize,
                    isFocusedSurface: focusedZoneId == zone.id,
                    store: store
                )
            }
        }
        .frame(width: usableSize.width, height: usableSize.height, alignment: .topLeading)
    }
}

private struct SpatialZoneItemView: View {
    let zone: SpatialZone
    let usableSize: CGSize
    let isFocusedSurface: Bool
    let store: CanvasStore

    @State private var isEditingTitle: Bool = false
    @State private var isHoveringHeader: Bool = false
    @State private var liveResizeFrame: CGRect? = nil
    @State private var resizeStartFrame: CGRect? = nil
    @State private var activeResizeEdge: ResizeEdge? = nil
    @State private var lastResizeDelta: CGSize = .zero
    @State private var isDragging: Bool = false
    @State private var dragStartOrigin: CGPoint? = nil
    @State private var rawDragOrigin: CGPoint? = nil
    @State private var dragStartMembers: Set<UUID> = []
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.hasActiveWindowBackdropBlur) private var hasActiveWindowBackdropBlur

    private var activeDragDelta: CGSize {
        if let drag = store.activeZoneDrag, drag.zoneId == zone.id {
            return drag.delta
        }
        return .zero
    }

    private var baseFrame: CGRect {
        let stored = zone.isMinimized ? zone.collapsedFrame.cgRect : zone.expandedFrame.cgRect
        let minSize = zone.isMinimized ? SpatialZone.minimumCollapsedSize : SpatialZone.minimumExpandedSize
        let w = min(max(minSize.width, stored.width), max(minSize.width, usableSize.width - 16))
        let h = min(max(minSize.height, stored.height), max(minSize.height, usableSize.height - 16))
        let x = min(max(8, stored.origin.x), max(8, usableSize.width - w - 8))
        let y = min(max(8, stored.origin.y), max(8, usableSize.height - h - 8))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private var tintColor: Color {
        if zone.tint == .neutral { return theme.textPrimary }
        return ColorPalette.color(fromHex: zone.tint.accentHex)
    }

    var body: some View {
        let frame = liveResizeFrame ?? baseFrame
        let memberIds = zone.isMinimized
            ? zone.minimizedCardIds
            : (store.activeZoneMemberCardIdsByZoneId[zone.id] ?? [])
        let aggregateBadge = store.runtimeRegistry.aggregateBadgeState(
            for: memberIds,
            cardsById: store.cardsById,
            terminalManager: store.terminalManager,
            browserManager: store.browserManager
        )

        let cornerRadius: CGFloat = zone.isMinimized
            ? max(6, theme.traits.cardCornerRadius)
            : max(8, theme.traits.panelCornerRadius)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isFocused = isFocusedSurface
        let isCleanFlat = theme.effectiveMaterialStyle == .cleanFlat

        ZStack(alignment: .topLeading) {
            // 1. Clean Lumen flat hairline frame OR translucent frosted blurred Zone Surface (for glass themes).
            // Skip redundant per-zone CABackdropLayer/NSVisualEffectView when the full overlay already blurs the desktop,
            // preventing overlapping backdrop-layer flicker and extra GPU compositing passes on profile open.
            ZStack {
                if !isCleanFlat && !reduceTransparency && !hasActiveWindowBackdropBlur {
                    #if DIRECT_DISTRIBUTION
                    OpticalBackdropBlurRepresentable(
                        style: .clearFrost,
                        intensity: 0.45,
                        isDark: theme.isDark,
                        cornerRadius: cornerRadius
                    )
                    #else
                    VisualEffectView(
                        material: .fullScreenUI,
                        blendingMode: .behindWindow,
                        state: .active,
                        maskAlpha: 0.45
                    )
                    #endif
                }
                theme.panelSurface.opacity(
                    isCleanFlat
                        ? (zone.isMinimized ? 0.96 : (theme.isDark ? 0.48 : 0.62))
                        : (reduceTransparency ? 0.94 : (theme.isDark ? 0.14 : 0.18))
                )
                tintColor.opacity(
                    zone.isMinimized
                        ? (theme.isDark ? 0.14 : 0.08)
                        : (theme.isDark ? 0.08 : 0.05)
                )
                if !isCleanFlat {
                    // Delicate top specular frosted-glass catchlight
                    LinearGradient(
                        colors: [
                            Color.white.opacity(theme.isDark ? 0.09 : 0.28),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .overlay {
                if isFocused {
                    shape
                        .stroke(
                            theme.iconAccent.opacity(0.90),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4])
                        )
                        .padding(0.75)
                        .allowsHitTesting(false)
                } else {
                    shape
                        .strokeBorder(
                            isCleanFlat
                                ? (zone.tint == .neutral ? theme.border : tintColor.opacity(0.38))
                                : tintColor.opacity(zone.isMinimized ? 0.44 : 0.30),
                            lineWidth: 1.0
                        )
                        .allowsHitTesting(false)
                }
            }
            .shadow(
                color: Color.black.opacity(isFocused ? (theme.isDark ? 0.46 : 0.22) : (theme.isDark ? 0.14 : 0.05)),
                radius: isFocused ? 24 : 6,
                y: isFocused ? 10 : 2.5
            )
            .contentShape(shape)
            .onTapGesture {
                _ = store.focusSurface(.zone(zone.id))
            }
            .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
            .contextMenu { zoneContextMenu }

            // 2. Seamless floating title / minimized content (no header bar fill!)
            if zone.isMinimized {
                minimizedContent(frameWidth: frame.width, memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: frame.height)
                    .contentShape(Rectangle())
                    .onHover { isHoveringHeader = $0 }
                    .onTapGesture(count: 2) {
                        if !isEditingTitle {
                            store.toggleZoneMinimized(zoneId: zone.id)
                        }
                    }
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
                    .contextMenu { zoneContextMenu }
            } else {
                expandedHeaderStrip(frameWidth: frame.width, memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: 32, alignment: .leading)
                    .contentShape(Rectangle())
                    .onHover { isHoveringHeader = $0 }
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
                    .contextMenu { zoneContextMenu }
            }

            // 3. 8-Edge Independent Resize Perimeter clamped inside usableSize
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if resizeStartFrame == nil {
                        resizeStartFrame = frame
                        store.activeShiftDragHandler = { shiftHeld in
                            if let activeEdge = activeResizeEdge, resizeStartFrame != nil {
                                applyZoneResize(edge: activeEdge, delta: lastResizeDelta, shiftHeld: shiftHeld)
                            }
                        }
                    }
                    activeResizeEdge = edge
                    lastResizeDelta = delta
                    applyZoneResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveResizeFrame {
                        store.commitZoneFrame(zoneId: zone.id, frame: finalFrame, isMinimized: zone.isMinimized)
                    }
                    liveResizeFrame = nil
                    resizeStartFrame = nil
                    activeResizeEdge = nil
                    store.activeShiftDragHandler = nil
                    store.activeSnapPoint = nil
                    if store.isShiftSnappingActive {
                        store.isShiftSnappingActive = false
                    }
                }
            )
            .frame(width: frame.width, height: frame.height)

            // 4. Top-right Zone controls rendered above the resize overlay, inset away from outer 4-6 pt resize handles
            HStack(spacing: 6) {
                Spacer()
                Menu {
                    zoneContextMenu
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .summonTooltip("Zone options", subtitle: "Change tint, minimize, or delete zone")

                Button {
                    store.toggleZoneMinimized(zoneId: zone.id)
                } label: {
                    Image(systemName: zone.isMinimized ? "plus" : "minus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip(zone.isMinimized ? "Expand zone" : "Minimize zone", subtitle: zone.isMinimized ? "Restore cards inside this zone" : "Collapse zone and its cards into a compact tile")
            }
            .padding(.top, 5)
            .padding(.trailing, 8)
            .frame(width: frame.width, alignment: .topTrailing)
        }
        .frame(width: frame.width, height: frame.height)
        .trackOverlayFocusSurface(.zone(zone.id), layerPriority: 5, subOrder: zone.zIndex)
        .offset(x: frame.minX + activeDragDelta.width, y: frame.minY + activeDragDelta.height)
        .zIndex(Double(zone.zIndex))
        .onAppear {
            if store.pendingInlineRenameZoneId == zone.id {
                store.pendingInlineRenameZoneId = nil
                isEditingTitle = true
            }
        }
        .onChange(of: store.pendingInlineRenameZoneId) { _, pendingId in
            if pendingId == zone.id {
                store.pendingInlineRenameZoneId = nil
                isEditingTitle = true
            }
        }
        .onChange(of: store.isOverlayVisible) { _, visible in
            if !visible && (isDragging || resizeStartFrame != nil) {
                isDragging = false
                dragStartOrigin = nil
                rawDragOrigin = nil
                dragStartMembers = []
                liveResizeFrame = nil
                resizeStartFrame = nil
                activeResizeEdge = nil
                if store.activeZoneDrag?.zoneId == zone.id {
                    store.activeZoneDrag = nil
                }
                store.activeShiftDragHandler = nil
                store.activeSnapPoint = nil
                if store.isShiftSnappingActive {
                    store.isShiftSnappingActive = false
                }
            }
        }
    }

    private func applyZoneResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        let minSize = zone.isMinimized ? SpatialZone.minimumCollapsedSize : SpatialZone.minimumExpandedSize
        let shouldSnap = !shiftHeld
        if store.isShiftSnappingActive != shouldSnap {
            store.isShiftSnappingActive = shouldSnap
        }
        let clamped = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: minSize,
            usableSize: usableSize,
            margin: 8,
            snapToGrid: shouldSnap
        )
        liveResizeFrame = clamped
        store.activeSnapPoint = shouldSnap ? GeometryAdapter.activeSnapGuidePoint(for: clamped, edge: edge) : nil
    }

    @ViewBuilder
    private var zoneContextMenu: some View {
        Button("Rename Zone") {
            isEditingTitle = true
        }
        Button(zone.isMinimized ? "Expand Zone" : "Minimize Zone") {
            store.toggleZoneMinimized(zoneId: zone.id)
        }
        Divider()
        ForEach(SpatialZoneTint.allCases, id: \.self) { tint in
            Button(tint.displayName) {
                var updated = zone
                updated.tint = tint
                store.upsertZone(updated, changedFields: ["tint"])
            }
        }
        Divider()
        Button("Delete Zone (Keeps Cards)", role: .destructive) {
            store.deleteZone(zoneId: zone.id)
        }
    }

    @ViewBuilder
    private func expandedHeaderStrip(frameWidth: CGFloat, memberCount: Int, badge: CardRuntimeBadgeState) -> some View {
        HStack(spacing: 6) {
            if badge.isActiveOrAttention {
                Circle()
                    .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex))
                    .frame(width: 7, height: 7)
            }

            InlineEditableCardTitleView(
                title: zone.title,
                placeholder: "Zone title",
                foregroundColor: theme.textPrimary,
                font: LumenFontRegistry.monoFont(size: 10.5, weight: .semibold),
                alignment: .leading,
                lineLimit: 1,
                maxFieldWidth: max(84, frameWidth - 116),
                isParentHeaderHovered: isHoveringHeader,
                showEmptyHintOnHover: true,
                allowEmptyCommit: false,
                opacityWhenIdle: isFocusedSurface ? 0.98 : 0.72,
                isEditing: $isEditingTitle,
                onCommit: { newTitle in
                    var updated = zone
                    updated.title = newTitle
                    store.upsertZone(updated, changedFields: ["title"])
                }
            )

            Text("· \(memberCount)")
                .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                .foregroundStyle(theme.textSecondary)

            Spacer(minLength: 48)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .frame(height: 30)
    }

    @ViewBuilder
    private func minimizedContent(frameWidth: CGFloat, memberCount: Int, badge: CardRuntimeBadgeState) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if badge.isActiveOrAttention {
                    Circle()
                        .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex))
                        .frame(width: 7, height: 7)
                }
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tintColor)
            }
            InlineEditableCardTitleView(
                title: zone.title,
                placeholder: "Zone title",
                foregroundColor: theme.textPrimary,
                font: .system(size: 11.5, weight: .semibold),
                alignment: .center,
                lineLimit: 2,
                maxFieldWidth: max(76, frameWidth - 20),
                isParentHeaderHovered: isHoveringHeader,
                showEmptyHintOnHover: true,
                allowEmptyCommit: false,
                opacityWhenIdle: 1.0,
                isEditing: $isEditingTitle,
                onCommit: { newTitle in
                    var updated = zone
                    updated.title = newTitle
                    store.upsertZone(updated, changedFields: ["title"])
                }
            )
            Text("\(memberCount) card\(memberCount == 1 ? "" : "s")")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.top, 18)
        .padding([.horizontal, .bottom], 8)
    }

    private func zoneDragGesture(currentFrame: CGRect, memberIds: [UUID]) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartOrigin = currentFrame.origin
                    // Option-drag moves ONLY the zone frame without moving member cards!
                    let frameOnly = NSEvent.modifierFlags.contains(.option)
                    dragStartMembers = (frameOnly || zone.isMinimized) ? [] : Set(memberIds)
                    let zoneSize = currentFrame.size
                    store.activeShiftDragHandler = { shiftHeld in
                        guard isDragging, let origin = dragStartOrigin, let raw = rawDragOrigin else { return }
                        let nextSnapEnabled = !shiftHeld
                        if store.isShiftSnappingActive != nextSnapEnabled {
                            store.isShiftSnappingActive = nextSnapEnabled
                        }
                        let positioned = GeometryAdapter.clampedSnappedOrigin(
                            raw,
                            size: zoneSize,
                            usableSize: usableSize,
                            snapToGrid: nextSnapEnabled,
                            margin: 8
                        )
                        store.activeSnapPoint = nextSnapEnabled ? positioned : nil
                        store.activeZoneDrag = ActiveZoneDragState(
                            zoneId: zone.id,
                            memberCardIds: dragStartMembers,
                            delta: CGSize(width: positioned.x - origin.x, height: positioned.y - origin.y)
                        )
                    }
                }
                let origin = dragStartOrigin ?? currentFrame.origin
                let shouldSnap = !NSEvent.modifierFlags.contains(.shift)
                if store.isShiftSnappingActive != shouldSnap {
                    store.isShiftSnappingActive = shouldSnap
                }
                let rawOrigin = CGPoint(
                    x: origin.x + value.translation.width,
                    y: origin.y + value.translation.height
                )
                rawDragOrigin = rawOrigin
                let positioned = GeometryAdapter.clampedSnappedOrigin(
                    rawOrigin,
                    size: currentFrame.size,
                    usableSize: usableSize,
                    snapToGrid: shouldSnap,
                    margin: 8
                )
                let dx = positioned.x - origin.x
                let dy = positioned.y - origin.y
                store.activeSnapPoint = shouldSnap ? positioned : nil
                store.activeZoneDrag = ActiveZoneDragState(
                    zoneId: zone.id,
                    memberCardIds: dragStartMembers,
                    delta: CGSize(width: dx, height: dy)
                )
            }
            .onEnded { _ in
                if let drag = store.activeZoneDrag, drag.zoneId == zone.id {
                    store.commitZoneDrag(
                        zoneId: zone.id,
                        delta: drag.delta,
                        memberCardIds: Array(drag.memberCardIds)
                    )
                }
                store.activeZoneDrag = nil
                store.activeShiftDragHandler = nil
                store.activeSnapPoint = nil
                if store.isShiftSnappingActive {
                    store.isShiftSnappingActive = false
                }
                isDragging = false
                dragStartOrigin = nil
                rawDragOrigin = nil
                dragStartMembers = []
            }
    }
}
