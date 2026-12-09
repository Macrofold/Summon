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

        let zoneAppearance = store.resolvedZoneAppearance(for: zone, colorScheme: theme.colorScheme)
        let cornerRadius: CGFloat = min(
            zone.isMinimized ? min(zoneAppearance.cornerRadius, 16) : zoneAppearance.cornerRadius,
            min(frame.width, frame.height) * 0.28
        )
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isFocused = isFocusedSurface
        let primaryInk = ZoneSurfaceBackground.resolvedForegroundColor(for: zoneAppearance)
        let secondaryInk = ZoneSurfaceBackground.resolvedSecondaryColor(for: zoneAppearance)

        ZStack(alignment: .topLeading) {
            // 1. Unified Spatial Zone Surface (frosted blur by default, driven by ResolvedElementAppearance)
            ZoneSurfaceBackground(
                zone: zone,
                appearance: zoneAppearance,
                cornerRadius: cornerRadius,
                isFocused: isFocused
            )
            .contentShape(shape)
            .onTapGesture {
                store.bringZoneToFront(zoneId: zone.id)
                _ = store.focusSurface(.zone(zone.id))
            }
            .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
            .contextMenu { zoneContextMenu }

            // 2. Seamless floating title / minimized content (no header bar fill!)
            if zone.isMinimized {
                minimizedContent(
                    frameWidth: frame.width,
                    memberCount: memberIds.count,
                    badge: aggregateBadge,
                    primaryInk: primaryInk,
                    secondaryInk: secondaryInk
                )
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
                expandedHeaderStrip(
                    frameWidth: frame.width,
                    memberCount: memberIds.count,
                    badge: aggregateBadge,
                    primaryInk: primaryInk,
                    secondaryInk: secondaryInk
                )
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
            HStack(spacing: 4) {
                Spacer()
                Button {
                    store.openZoneEditor(for: zone.id)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip("Edit zone", subtitle: "Edit title, description, blur style, and colors")
                .accessibilityLabel("Edit \(zone.elementDisplayTitle)")

                Button {
                    store.toggleZoneMinimized(zoneId: zone.id)
                } label: {
                    Image(systemName: zone.isMinimized ? "plus" : "minus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip(zone.isMinimized ? "Expand zone" : "Minimize zone", subtitle: zone.isMinimized ? "Restore cards inside this zone" : "Collapse zone and its cards into a compact tile")
                .accessibilityLabel(zone.isMinimized ? "Expand \(zone.elementDisplayTitle)" : "Minimize \(zone.elementDisplayTitle)")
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
        let shouldSnap = shiftHeld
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
        Button("Edit Zone…") {
            store.openZoneEditor(for: zone.id)
        }
        ElementThemeContextSubmenu(
            binding: zone.effectiveAppearanceBinding,
            activeThemeDisplayName: store.activeThemeDisplayName,
            customThemes: store.settings.customThemes,
            onSelectWorkspace: {
                store.setZoneAppearanceSource(zoneId: zone.id, source: .workspace)
            },
            onSelectThemeId: { themeId in
                store.setZoneAppearanceSource(zoneId: zone.id, source: .theme, themeId: themeId)
            }
        )
        Button("Rename Zone") {
            isEditingTitle = true
        }
        Button(zone.isMinimized ? "Expand Zone" : "Minimize Zone") {
            store.toggleZoneMinimized(zoneId: zone.id)
        }
        Divider()
        Button("Delete Zone (Keeps Cards)", role: .destructive) {
            store.deleteZone(zoneId: zone.id)
        }
    }

    @ViewBuilder
    private func expandedHeaderStrip(
        frameWidth: CGFloat,
        memberCount: Int,
        badge: CardRuntimeBadgeState,
        primaryInk: Color,
        secondaryInk: Color
    ) -> some View {
        let strip = HStack(spacing: 6) {
            if badge.isActiveOrAttention {
                Circle()
                    .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex))
                    .frame(width: 7, height: 7)
            }

            InlineEditableCardTitleView(
                title: zone.title,
                placeholder: "Zone title",
                foregroundColor: primaryInk,
                font: LumenFontRegistry.displayFont(
                    size: 11.5,
                    traits: store.resolvedZoneAppearance(for: zone, colorScheme: theme.colorScheme).typographyTraits,
                    weight: .semibold
                ),
                alignment: .leading,
                lineLimit: 1,
                maxFieldWidth: max(84, frameWidth - 116),
                isParentHeaderHovered: isHoveringHeader,
                showEmptyHintOnHover: true,
                allowEmptyCommit: false,
                opacityWhenIdle: isFocusedSurface ? 0.98 : 0.78,
                isEditing: $isEditingTitle,
                onCommit: { newTitle in
                    store.updateZoneTitle(zoneId: zone.id, rawInput: newTitle)
                }
            )

            Text("· \(memberCount)")
                .font(LumenFontRegistry.monoFont(size: 10, weight: .medium))
                .foregroundStyle(secondaryInk)

            Spacer(minLength: 52)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .frame(height: 30)

        if zone.hasElementDescription {
            strip.summonTooltip(zone.elementDisplayTitle, subtitle: zone.zoneDescription)
        } else {
            strip
        }
    }

    @ViewBuilder
    private func minimizedContent(
        frameWidth: CGFloat,
        memberCount: Int,
        badge: CardRuntimeBadgeState,
        primaryInk: Color,
        secondaryInk: Color
    ) -> some View {
        let tile = VStack(spacing: 4) {
            HStack(spacing: 4) {
                if badge.isActiveOrAttention {
                    Circle()
                        .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex))
                        .frame(width: 7, height: 7)
                }
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(zone.hasCustomSurfaceColors ? primaryInk : tintColor)
            }
            InlineEditableCardTitleView(
                title: zone.title,
                placeholder: "Zone title",
                foregroundColor: primaryInk,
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
                    store.updateZoneTitle(zoneId: zone.id, rawInput: newTitle)
                }
            )
            Text("\(memberCount) card\(memberCount == 1 ? "" : "s")")
                .font(.system(size: 10))
                .foregroundStyle(secondaryInk)
        }
        .padding(.top, 18)
        .padding([.horizontal, .bottom], 8)

        if zone.hasElementDescription {
            tile.summonTooltip(zone.elementDisplayTitle, subtitle: zone.zoneDescription)
        } else {
            tile
        }
    }

    private func zoneDragGesture(currentFrame: CGRect, memberIds: [UUID]) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    store.bringZoneToFront(zoneId: zone.id)
                    dragStartOrigin = currentFrame.origin
                    // Option-drag moves ONLY the zone frame without moving member cards!
                    let frameOnly = NSEvent.modifierFlags.contains(.option)
                    dragStartMembers = (frameOnly || zone.isMinimized) ? [] : Set(memberIds)
                    let zoneSize = currentFrame.size
                    store.activeShiftDragHandler = { shiftHeld in
                        guard isDragging, let origin = dragStartOrigin, let raw = rawDragOrigin else { return }
                        let nextSnapEnabled = shiftHeld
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
                let shouldSnap = NSEvent.modifierFlags.contains(.shift)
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
