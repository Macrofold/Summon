import SwiftUI
import AppKit

/// Transient GPU drag state for 120 Hz Spatial Zone group movement (`EXP08b`, `EXP-W3-ZONE-DRAG`).
/// Zero SQLite writes or array re-sorts occur during pointer move; frames commit once on `mouseUp`!
public struct ActiveZoneDragState: Equatable, Sendable {
    public let zoneId: UUID
    public let memberCardIds: Set<UUID>
    public var delta: CGSize

    public init(zoneId: UUID, memberCardIds: Set<UUID>, delta: CGSize = .zero) {
        self.zoneId = zoneId
        self.memberCardIds = memberCardIds
        self.delta = delta
    }
}

/// Pure testable spatial containment & dual-shape helper (`OQ-FLOW-04`):
/// When multiple expanded zones overlap, the zone with the highest `zIndex` owns cards whose centers fall inside it.
public enum SpatialZoneContainment {
    public static func memberCardIds(
        for zone: SpatialZone,
        allZones: [SpatialZone],
        cards: [Card]
    ) -> [UUID] {
        guard !zone.isMinimized else { return zone.minimizedCardIds }
        let expandedZonesDesc = allZones
            .filter { !$0.isMinimized && $0.profileId == zone.profileId }
            .sorted { a, b in
                if a.zIndex != b.zIndex { return a.zIndex > b.zIndex }
                return a.id.uuidString > b.id.uuidString
            }

        var owned: [UUID] = []
        for card in cards where card.profileId == zone.profileId && card.isDedicatedVisible {
            let center = CGPoint(x: card.frame.x + card.frame.width / 2, y: card.frame.y + card.frame.height / 2)
            if let winner = expandedZonesDesc.first(where: { $0.expandedFrame.cgRect.contains(center) }),
               winner.id == zone.id {
                owned.append(card.id)
            }
        }
        return owned
    }
}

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
    @State private var draftTitle: String = ""
    @State private var liveResizeFrame: CGRect? = nil
    @State private var resizeStartFrame: CGRect? = nil
    @State private var isDragging: Bool = false
    @State private var dragStartOrigin: CGPoint? = nil
    @State private var dragStartMembers: Set<UUID> = []
    @FocusState private var isTitleFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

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

        let cornerRadius: CGFloat = zone.isMinimized ? 14 : 16
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isFocused = isFocusedSurface

        ZStack(alignment: .topLeading) {
            // 1. Uniform translucent frosted blurred Zone Surface (NO separate header bar — one cohesive surface
            //    with genuine behind-window frosted blur + lower fill opacity so it feels airy and translucent
            //    while blurring desktop text underneath, and a crisp dotted focus border when focused).
            ZStack {
                if !reduceTransparency {
                    VisualEffectView(
                        material: theme.isDark ? .hudWindow : .popover,
                        blendingMode: .behindWindow,
                        state: .active,
                        maskAlpha: 1.0
                    )
                }
                theme.panelSurface.opacity(reduceTransparency ? 0.94 : (theme.isDark ? 0.36 : 0.42))
                tintColor.opacity(zone.isMinimized ? (theme.isDark ? 0.16 : 0.12) : (theme.isDark ? 0.11 : 0.08))
            }
            .clipShape(shape)
            .overlay {
                if isFocused {
                    shape
                        .stroke(
                            theme.accent.opacity(0.90),
                            style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [3, 5])
                        )
                        .padding(0.9)
                        .allowsHitTesting(false)
                } else {
                    shape
                        .strokeBorder(
                            tintColor.opacity(zone.isMinimized ? 0.44 : 0.32),
                            lineWidth: 1.2
                        )
                        .allowsHitTesting(false)
                }
            }
            .shadow(
                color: Color.black.opacity(isFocused ? (theme.isDark ? 0.34 : 0.15) : (theme.isDark ? 0.16 : 0.05)),
                radius: isFocused ? 18 : 7,
                y: isFocused ? 7 : 3
            )
            .contentShape(shape)
            .onTapGesture {
                _ = store.focusSurface(.zone(zone.id))
            }
            .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
            .contextMenu { zoneContextMenu }

            // 2. Seamless floating title / minimized content (no header bar fill!)
            if zone.isMinimized {
                minimizedContent(memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: frame.height)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        store.toggleZoneMinimized(zoneId: zone.id)
                    }
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
                    .contextMenu { zoneContextMenu }
            } else {
                expandedHeaderStrip(memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: 32, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
                    .contextMenu { zoneContextMenu }
            }

            // 3. 8-Edge Independent Resize Perimeter clamped inside usableSize
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if resizeStartFrame == nil {
                        resizeStartFrame = frame
                    }
                    guard let start = resizeStartFrame else { return }
                    let minSize = zone.isMinimized ? SpatialZone.minimumCollapsedSize : SpatialZone.minimumExpandedSize
                    let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                    if store.isShiftSnappingActive != shiftHeld {
                        store.isShiftSnappingActive = shiftHeld
                    }
                    let clamped = GeometryAdapter.resizedRect(
                        from: start,
                        edge: edge,
                        delta: delta,
                        minSize: minSize,
                        usableSize: usableSize,
                        margin: 8,
                        snapToGrid: shiftHeld
                    )
                    liveResizeFrame = clamped
                    store.activeSnapPoint = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: clamped, edge: edge) : nil
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveResizeFrame {
                        store.commitZoneFrame(zoneId: zone.id, frame: finalFrame, isMinimized: zone.isMinimized)
                    }
                    liveResizeFrame = nil
                    resizeStartFrame = nil
                    store.activeSnapPoint = nil
                    store.isShiftSnappingActive = false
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
    }

    @ViewBuilder
    private var zoneContextMenu: some View {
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
    private func expandedHeaderStrip(memberCount: Int, badge: CardRuntimeBadgeState) -> some View {
        HStack(spacing: 6) {
            if badge.isActiveOrAttention {
                Circle()
                    .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.settings.runningGlowColorHex))
                    .frame(width: 7, height: 7)
            }
            if isEditingTitle {
                TextField("Zone title", text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(maxWidth: 180)
                    .focused($isTitleFieldFocused)
                    .onSubmit { commitZoneTitle() }
                    .onChange(of: isTitleFieldFocused) { _, focused in
                        if !focused && isEditingTitle { commitZoneTitle() }
                    }
                    .onExitCommand {
                        isEditingTitle = false
                    }
                    .onAppear { isTitleFieldFocused = true }
            } else {
                Text(zone.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary.opacity(isFocusedSurface ? 0.98 : 0.62))
                    .lineLimit(1)
                    .onTapGesture(count: 2) {
                        draftTitle = zone.title
                        isEditingTitle = true
                    }
            }

            Text("· \(memberCount)")
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)

            Spacer(minLength: 48)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .frame(height: 30)
    }

    @ViewBuilder
    private func minimizedContent(memberCount: Int, badge: CardRuntimeBadgeState) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if badge.isActiveOrAttention {
                    Circle()
                        .fill(badge == .needsInput ? Color.orange : ColorPalette.color(fromHex: store.settings.runningGlowColorHex))
                        .frame(width: 7, height: 7)
                }
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tintColor)
            }
            Text(zone.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text("\(memberCount) card\(memberCount == 1 ? "" : "s")")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
        }
        .padding(.top, 18)
        .padding([.horizontal, .bottom], 8)
    }

    private func commitZoneTitle() {
        var updated = zone
        updated.title = draftTitle
        store.upsertZone(updated, changedFields: ["title"])
        isEditingTitle = false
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
                }
                let origin = dragStartOrigin ?? currentFrame.origin
                let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                if store.isShiftSnappingActive != shiftHeld {
                    store.isShiftSnappingActive = shiftHeld
                }
                let rawOrigin = CGPoint(
                    x: origin.x + value.translation.width,
                    y: origin.y + value.translation.height
                )
                let positioned = GeometryAdapter.clampedSnappedOrigin(
                    rawOrigin,
                    size: currentFrame.size,
                    usableSize: usableSize,
                    snapToGrid: shiftHeld,
                    margin: 8
                )
                let dx = positioned.x - origin.x
                let dy = positioned.y - origin.y
                store.activeSnapPoint = shiftHeld ? positioned : nil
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
                store.activeSnapPoint = nil
                store.isShiftSnappingActive = false
                isDragging = false
                dragStartOrigin = nil
                dragStartMembers = []
            }
    }
}
