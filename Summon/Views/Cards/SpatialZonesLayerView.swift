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
/// Rendered strictly ABOVE `ShiftGridOverlayLayer` (Layer 2) and BELOW `DedicatedCardsLayer` (Layer 3).
/// Interior fill uses `.allowsHitTesting(false)` so clicking empty interior space dismisses Summon cleanly!
struct SpatialZonesLayerView: View {
    let store: CanvasStore

    var body: some View {
        let usableSize = store.usableCanvasSize
        ForEach(store.activeZonesOrdered) { zone in
            SpatialZoneItemView(zone: zone, usableSize: usableSize, store: store)
        }
    }
}

private struct SpatialZoneItemView: View {
    let zone: SpatialZone
    let usableSize: CGSize
    let store: CanvasStore

    @State private var isEditingTitle: Bool = false
    @State private var draftTitle: String = ""
    @State private var liveResizeFrame: CGRect? = nil
    @State private var resizeStartFrame: CGRect? = nil
    @State private var isDragging: Bool = false
    @State private var dragStartMembers: Set<UUID> = []
    @FocusState private var isTitleFieldFocused: Bool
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
        switch zone.tint {
        case .neutral: return theme.textPrimary
        case .slate: return Color(red: 0.45, green: 0.52, blue: 0.62)
        case .blue: return Color(red: 0.25, green: 0.52, blue: 0.96)
        case .teal: return Color(red: 0.14, green: 0.68, blue: 0.66)
        case .green: return Color(red: 0.22, green: 0.72, blue: 0.44)
        case .amber: return Color(red: 0.92, green: 0.62, blue: 0.16)
        case .rose: return Color(red: 0.90, green: 0.34, blue: 0.48)
        case .violet: return Color(red: 0.58, green: 0.38, blue: 0.92)
        }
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

        ZStack(alignment: .topLeading) {
            // 1. Translucent Zone Fill & Hairline Border (pass-through interior when expanded per OQ-FLOW-03!)
            RoundedRectangle(cornerRadius: zone.isMinimized ? 14 : 16, style: .continuous)
                .fill(tintColor.opacity(zone.isMinimized ? (theme.isDark ? 0.22 : 0.14) : (theme.isDark ? 0.10 : 0.065)))
                .overlay(
                    RoundedRectangle(cornerRadius: zone.isMinimized ? 14 : 16, style: .continuous)
                        .strokeBorder(tintColor.opacity(zone.isMinimized ? 0.42 : 0.28), lineWidth: 1.2)
                )
                .allowsHitTesting(zone.isMinimized)
                .onTapGesture(count: 2) {
                    if zone.isMinimized { store.toggleZoneMinimized(zoneId: zone.id) }
                }

            // 2. 8-Edge Independent Resize Perimeter placed BELOW header controls so top-right corner
            // never steals clicks from minimize/expand/color buttons!
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if resizeStartFrame == nil {
                        resizeStartFrame = frame
                    }
                    guard let start = resizeStartFrame else { return }
                    let minSize = zone.isMinimized ? SpatialZone.minimumCollapsedSize : SpatialZone.minimumExpandedSize
                    var next = start
                    let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                    let dx = shiftHeld ? round(delta.width / 16) * 16 : delta.width
                    let dy = shiftHeld ? round(delta.height / 16) * 16 : delta.height

                    if edge.resizesRight { next.size.width = max(minSize.width, start.width + dx) }
                    if edge.resizesBottom { next.size.height = max(minSize.height, start.height + dy) }
                    if edge.resizesLeft {
                        let newW = max(minSize.width, start.width - dx)
                        next.origin.x = start.maxX - newW
                        next.size.width = newW
                    }
                    if edge.resizesTop {
                        let newH = max(minSize.height, start.height - dy)
                        next.origin.y = start.maxY - newH
                        next.size.height = newH
                    }
                    liveResizeFrame = next
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveResizeFrame {
                        store.commitZoneFrame(zoneId: zone.id, frame: finalFrame, isMinimized: zone.isMinimized)
                    }
                    liveResizeFrame = nil
                    resizeStartFrame = nil
                }
            )
            .frame(width: frame.width, height: frame.height)

            // 3. Interactive Header Strip (draggable for 120 Hz group move; Option-drag moves frame only!)
            if zone.isMinimized {
                minimizedContent(memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: frame.height)
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
            } else {
                expandedHeaderStrip(memberCount: memberIds.count, badge: aggregateBadge)
                    .frame(width: frame.width, height: 28, alignment: .leading)
                    .gesture(zoneDragGesture(currentFrame: frame, memberIds: memberIds))
            }
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX + activeDragDelta.width, y: frame.minY + activeDragDelta.height)
        .zIndex(Double(zone.zIndex))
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
                    .foregroundStyle(theme.textPrimary.opacity(0.86))
                    .lineLimit(1)
                    .onTapGesture(count: 2) {
                        draftTitle = zone.title
                        isEditingTitle = true
                    }
            }

            Text("· \(memberCount)")
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)

            Spacer()

            Menu {
                ForEach(SpatialZoneTint.allCases, id: \.self) { tint in
                    Button(tint.displayName) {
                        var updated = zone
                        updated.tint = tint
                        store.upsertZone(updated)
                    }
                }
                Divider()
                Button("Delete Zone (Keeps Cards)", role: .destructive) {
                    store.deleteZone(zoneId: zone.id)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.textSecondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                store.toggleZoneMinimized(zoneId: zone.id)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Minimize zone into a compact tile")
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(tintColor.opacity(theme.isDark ? 0.14 : 0.09))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 15, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 15))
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
        .padding(8)
        .overlay(alignment: .topTrailing) {
            Button {
                store.toggleZoneMinimized(zoneId: zone.id)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(theme.textSecondary)
                    .padding(6)
            }
            .buttonStyle(.plain)
            .help("Expand zone")
        }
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
                    // Option-drag moves ONLY the zone frame without moving member cards!
                    let frameOnly = NSEvent.modifierFlags.contains(.option)
                    dragStartMembers = (frameOnly || zone.isMinimized) ? [] : Set(memberIds)
                }
                let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                let rawDx = shiftHeld ? round(value.translation.width / 16) * 16 : value.translation.width
                let rawDy = shiftHeld ? round(value.translation.height / 16) * 16 : value.translation.height
                let minDx = 8.0 - currentFrame.minX
                let maxDx = max(minDx, usableSize.width - currentFrame.width - 8.0 - currentFrame.minX)
                let minDy = 8.0 - currentFrame.minY
                let maxDy = max(minDy, usableSize.height - currentFrame.height - 8.0 - currentFrame.minY)
                let dx = max(minDx, min(maxDx, rawDx))
                let dy = max(minDy, min(maxDy, rawDy))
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
                isDragging = false
                dragStartMembers = []
            }
    }
}
