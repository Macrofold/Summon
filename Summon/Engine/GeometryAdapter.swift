import Foundation
import CoreGraphics

public enum ResizeEdge: CaseIterable, Sendable {
    case top
    case bottom
    case left
    case right
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    public var resizesLeft: Bool { self == .left || self == .topLeft || self == .bottomLeft }
    public var resizesRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    public var resizesTop: Bool { self == .top || self == .topLeft || self == .topRight }
    public var resizesBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }
}

public enum GeometryAdapter {
    public static let gridSpacing: CGFloat = 16
    public static let dragThreshold: CGFloat = 4
    public static let screenMargin: CGFloat = 8

    /// Snaps a top-left origin to the nearest 16-point grid intersection relative to the canvas's usable top-left origin (§5.2).
    public static func snapToGrid(_ origin: CGPoint, spacing: CGFloat = gridSpacing) -> CGPoint {
        guard spacing > 0 else { return origin }
        return CGPoint(
            x: (origin.x / spacing).rounded() * spacing,
            y: (origin.y / spacing).rounded() * spacing
        )
    }

    /// Non-destructively adapts a card's displayed frame to the current usable display bounds (§5.3, §5.4).
    /// Ensures minimum size (64×48), temporarily reduces oversized cards to fit usable bounds,
    /// and ensures the move/edit affordance remains reachable without mutating stored geometry.
    public static func adaptedCardFrame(
        stored: CGRect,
        usableSize: CGSize
    ) -> CGRect {
        guard usableSize.width > 0, usableSize.height > 0 else { return stored }

        let maxW = max(Card.minimumSize.width, usableSize.width - screenMargin * 2)
        let maxH = max(Card.minimumSize.height, usableSize.height - screenMargin * 2)

        let width = min(max(stored.width, Card.minimumSize.width), maxW)
        let height = min(max(stored.height, Card.minimumSize.height), maxH)

        // Keep the full card comfortably inside usable area if it would otherwise strand move/edit affordances.
        // In particular, the top-right edit button and drag area must always remain reachable.
        let minVisibleEdge: CGFloat = min(56, width)
        let maxX = max(screenMargin, usableSize.width - width - screenMargin)
        let maxY = max(screenMargin, usableSize.height - height - screenMargin)

        let clampedX: CGFloat
        if stored.origin.x < screenMargin {
            clampedX = screenMargin
        } else if stored.origin.x > usableSize.width - minVisibleEdge {
            clampedX = maxX
        } else if stored.origin.x + width > usableSize.width - screenMargin {
            clampedX = maxX
        } else {
            clampedX = stored.origin.x
        }

        let clampedY: CGFloat
        if stored.origin.y < screenMargin {
            clampedY = screenMargin
        } else if stored.origin.y > maxY {
            clampedY = maxY
        } else {
            clampedY = stored.origin.y
        }

        return CGRect(x: clampedX, y: clampedY, width: width, height: height)
    }

    /// Constrains an intentional card drag origin inside the usable canvas so a card cannot be stranded off-screen (§5.3).
    public static func clampedDragOrigin(
        _ proposedOrigin: CGPoint,
        size: CGSize,
        usableSize: CGSize
    ) -> CGPoint {
        guard usableSize.width > 0, usableSize.height > 0 else { return proposedOrigin }
        let maxX = max(screenMargin, usableSize.width - size.width - screenMargin)
        let maxY = max(screenMargin, usableSize.height - size.height - screenMargin)
        return CGPoint(
            x: min(max(proposedOrigin.x, screenMargin), maxX),
            y: min(max(proposedOrigin.y, screenMargin), maxY)
        )
    }

    /// Universal drag positioning helper ensuring EVERY card, zone, floating window, and HUD bar
    /// snaps to the EXACT same global 16-point canvas coordinate grid (`16, 32, 48, ...`) even near screen edges.
    public static func clampedSnappedOrigin(
        _ rawOrigin: CGPoint,
        size: CGSize,
        usableSize: CGSize,
        snapToGrid shouldSnap: Bool,
        margin: CGFloat = screenMargin
    ) -> CGPoint {
        guard usableSize.width > 0, usableSize.height > 0 else {
            return shouldSnap ? snapToGrid(rawOrigin) : rawOrigin
        }
        if !shouldSnap {
            let maxX = max(margin, usableSize.width - size.width - margin)
            let maxY = max(margin, usableSize.height - size.height - margin)
            return CGPoint(
                x: min(max(rawOrigin.x, margin), maxX),
                y: min(max(rawOrigin.y, margin), maxY)
            )
        }
        let snapped = snapToGrid(rawOrigin)
        let minGridX = ceil(margin / gridSpacing) * gridSpacing
        let minGridY = ceil(margin / gridSpacing) * gridSpacing
        let rawMaxX = usableSize.width - size.width - margin
        let rawMaxY = usableSize.height - size.height - margin
        let maxGridX = max(minGridX, floor(rawMaxX / gridSpacing) * gridSpacing)
        let maxGridY = max(minGridY, floor(rawMaxY / gridSpacing) * gridSpacing)
        return CGPoint(
            x: min(max(snapped.x, minGridX), maxGridX),
            y: min(max(snapped.y, minGridY), maxGridY)
        )
    }

    /// Constrains a resized card frame to minimum size and usable display bounds.
    public static func clampedResizedCardFrame(
        _ proposed: CGRect,
        usableSize: CGSize
    ) -> CGRect {
        let maxW = max(Card.minimumSize.width, usableSize.width - proposed.origin.x - screenMargin)
        let maxH = max(Card.minimumSize.height, usableSize.height - proposed.origin.y - screenMargin)
        let w = min(max(proposed.width, Card.minimumSize.width), maxW)
        let h = min(max(proposed.height, Card.minimumSize.height), maxH)
        return CGRect(x: proposed.origin.x, y: proposed.origin.y, width: w, height: h)
    }

    /// Computes a clamped window-style 8-edge/corner resize from `startFrame` while anchoring opposite edges.
    /// When `snapToGrid` is true (Shift held), moving edges snap cleanly to 16-point grid lines.
    public static func resizedRect(
        from start: CGRect,
        edge: ResizeEdge,
        delta: CGSize,
        minSize: CGSize,
        usableSize: CGSize,
        margin: CGFloat = screenMargin,
        snapToGrid: Bool = false
    ) -> CGRect {
        var minX = start.minX
        var maxX = start.maxX
        var minY = start.minY
        var maxY = start.maxY

        let minEdgeBound = snapToGrid ? ceil(margin / gridSpacing) * gridSpacing : margin
        let boundMaxX = snapToGrid
            ? max(minEdgeBound + minSize.width, floor((usableSize.width - margin) / gridSpacing) * gridSpacing)
            : max(margin + minSize.width, usableSize.width - margin)
        let boundMaxY = snapToGrid
            ? max(minEdgeBound + minSize.height, floor((usableSize.height - margin) / gridSpacing) * gridSpacing)
            : max(margin + minSize.height, usableSize.height - margin)

        func snap(_ value: CGFloat) -> CGFloat {
            snapToGrid ? (value / gridSpacing).rounded() * gridSpacing : value
        }

        if edge.resizesLeft {
            let proposed = snap(start.minX + delta.width)
            minX = min(max(proposed, minEdgeBound), maxX - minSize.width)
        }
        if edge.resizesRight {
            let proposed = snap(start.maxX + delta.width)
            maxX = max(min(proposed, boundMaxX), minX + minSize.width)
        }
        if edge.resizesTop {
            let proposed = snap(start.minY + delta.height)
            minY = min(max(proposed, minEdgeBound), maxY - minSize.height)
        }
        if edge.resizesBottom {
            let proposed = snap(start.maxY + delta.height)
            maxY = max(min(proposed, boundMaxY), minY + minSize.height)
        }

        return CGRect(x: minX, y: minY, width: max(minSize.width, maxX - minX), height: max(minSize.height, maxY - minY))
    }

    /// Returns the moving point on `rect` corresponding to `edge` for drawing live Shift-snap grid crosshairs.
    public static func activeSnapGuidePoint(for rect: CGRect, edge: ResizeEdge) -> CGPoint {
        let x: CGFloat = edge.resizesLeft ? rect.minX : (edge.resizesRight ? rect.maxX : rect.minX)
        let y: CGFloat = edge.resizesTop ? rect.minY : (edge.resizesBottom ? rect.maxY : rect.minY)
        return CGPoint(x: x, y: y)
    }

    /// Adapts an expanded Browser card window to the usable canvas bounds, defaulting near the card's center.
    public static func adaptedBrowserExpandedFrame(
        stored: CGRect?,
        usableSize: CGSize
    ) -> CGRect {
        let defaultSize = Card.defaultBrowserExpandedSize
        let minW = min(Card.minimumBrowserExpandedSize.width, max(320, usableSize.width - 24))
        let minH = min(Card.minimumBrowserExpandedSize.height, max(260, usableSize.height - 24))
        let maxW = max(minW, usableSize.width - 24)
        let maxH = max(minH, usableSize.height - 24)

        let base = stored ?? CGRect(
            x: (usableSize.width - min(defaultSize.width, maxW)) / 2,
            y: max(48, (usableSize.height - min(defaultSize.height, maxH)) / 2),
            width: min(defaultSize.width, maxW),
            height: min(defaultSize.height, maxH)
        )

        let width = min(max(base.width, minW), maxW)
        let height = min(max(base.height, minH), maxH)
        let maxX = max(12, usableSize.width - width - 12)
        let maxY = max(12, usableSize.height - height - 12)
        return CGRect(
            x: min(max(base.origin.x, 12), maxX),
            y: min(max(base.origin.y, 12), maxY),
            width: width,
            height: height
        )
    }

    /// Non-destructively adapts the master-list floating panel to the usable display bounds (§5.4, §11).
    public static func adaptedMasterListFrame(
        stored: CGRect,
        usableSize: CGSize
    ) -> CGRect {
        guard usableSize.width > 0, usableSize.height > 0 else { return stored }
        let minW = min(Profile.minimumMasterListSize.width, max(180, usableSize.width - 16))
        let minH = min(Profile.minimumMasterListSize.height, max(160, usableSize.height - 16))
        let maxW = max(minW, usableSize.width - screenMargin * 2)
        let maxH = max(minH, usableSize.height - screenMargin * 2)

        let width = min(max(stored.width, minW), maxW)
        let height = min(max(stored.height, minH), maxH)

        let maxX = max(screenMargin, usableSize.width - width - screenMargin)
        let maxY = max(screenMargin, usableSize.height - height - screenMargin)
        let x = min(max(stored.origin.x, screenMargin), maxX)
        let y = min(max(stored.origin.y, screenMargin), maxY)

        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Non-destructively adapts the shared floating editor panel to usable display bounds (§7.1).
    public static func adaptedEditorFrame(
        stored: CGRect?,
        usableSize: CGSize
    ) -> CGRect {
        let defaultSize = CGSize(width: 520, height: 610)
        let minW: CGFloat = min(420, max(320, usableSize.width - 24))
        let minH: CGFloat = min(440, max(320, usableSize.height - 24))
        let maxW = max(minW, usableSize.width - 24)
        let maxH = max(minH, usableSize.height - 24)

        let base = stored ?? CGRect(
            x: (usableSize.width - defaultSize.width) / 2,
            y: (usableSize.height - defaultSize.height) / 2,
            width: defaultSize.width,
            height: defaultSize.height
        )

        let width = min(max(base.width, minW), maxW)
        let height = min(max(base.height, minH), maxH)
        let maxX = max(12, usableSize.width - width - 12)
        let maxY = max(12, usableSize.height - height - 12)
        let x = min(max(base.origin.x, 12), maxX)
        let y = min(max(base.origin.y, 12), maxY)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Places the Card Editor immediately next to its target card (preferring right → left → below → above)
    /// with a clean `gap`, choosing whichever side fits without overlapping the card (or the side with the
    /// greatest clearance on compact screens) while clamping cleanly inside `usableSize`.
    public static func contextualEditorFrame(
        near cardFrame: CGRect,
        preferredSize: CGSize = CGSize(width: 500, height: 580),
        usableSize: CGSize,
        gap: CGFloat = 14,
        margin: CGFloat = 12
    ) -> CGRect {
        let minW: CGFloat = min(420, max(320, usableSize.width - margin * 2))
        let minH: CGFloat = min(440, max(320, usableSize.height - margin * 2))
        let maxW = max(minW, usableSize.width - margin * 2)
        let maxH = max(minH, usableSize.height - margin * 2)

        let width = min(max(preferredSize.width, minW), maxW)
        let height = min(max(preferredSize.height, minH), maxH)
        let maxX = max(margin, usableSize.width - width - margin)
        let maxY = max(margin, usableSize.height - height - margin)

        let alignedSideY = min(max(cardFrame.minY, margin), maxY)
        let alignedCenterX = min(max(cardFrame.midX - width / 2, margin), maxX)

        // Check non-overlapping candidates in natural reading order: Right → Left → Below → Above
        let rightX = cardFrame.maxX + gap
        if rightX + width <= usableSize.width - margin {
            return CGRect(x: rightX, y: alignedSideY, width: width, height: height)
        }

        let leftX = cardFrame.minX - gap - width
        if leftX >= margin {
            return CGRect(x: leftX, y: alignedSideY, width: width, height: height)
        }

        let belowY = cardFrame.maxY + gap
        if belowY + height <= usableSize.height - margin {
            return CGRect(x: alignedCenterX, y: belowY, width: width, height: height)
        }

        let aboveY = cardFrame.minY - gap - height
        if aboveY >= margin {
            return CGRect(x: alignedCenterX, y: aboveY, width: width, height: height)
        }

        // Fallback on tight screens: pick whichever of the 4 clamped sides minimizes overlap with the card
        let candidates: [CGRect] = [
            CGRect(x: min(max(rightX, margin), maxX), y: alignedSideY, width: width, height: height),
            CGRect(x: min(max(leftX, margin), maxX), y: alignedSideY, width: width, height: height),
            CGRect(x: alignedCenterX, y: min(max(belowY, margin), maxY), width: width, height: height),
            CGRect(x: alignedCenterX, y: min(max(aboveY, margin), maxY), width: width, height: height)
        ]

        func overlapArea(_ a: CGRect, _ b: CGRect) -> CGFloat {
            let inter = a.intersection(b)
            return inter.isNull ? 0 : (inter.width * inter.height)
        }

        return candidates.min(by: { overlapArea($0, cardFrame) < overlapArea($1, cardFrame) })
            ?? CGRect(x: alignedCenterX, y: alignedSideY, width: width, height: height)
    }

    /// Default initial master list placement for a new profile (top-right with comfortable margin).
    public static func defaultMasterListFrame(usableSize: CGSize) -> CGRect {
        let size = Profile.defaultMasterListSize
        let width = min(size.width, max(Profile.minimumMasterListSize.width, usableSize.width - 32))
        let height = min(size.height, max(Profile.minimumMasterListSize.height, usableSize.height - 96))
        let x = max(24, usableSize.width - width - 32)
        let y: CGFloat = 48
        return adaptedMasterListFrame(
            stored: CGRect(x: x, y: y, width: width, height: height),
            usableSize: usableSize
        )
    }

    /// Computes a reachable starting position for a newly created dedicated card with small cascade offsets,
    /// without moving existing cards (§5.4).
    public static func nextNewCardFrame(
        creationIndex: Int,
        usableSize: CGSize,
        masterListFrame: CGRect
    ) -> CGRect {
        let cardSize = Card.defaultSize
        let step: CGFloat = 32
        let slot = creationIndex % 10
        let columnOffset = CGFloat((creationIndex / 10) % 3) * 64

        // Place cleanly on the global 16-point canvas grid away from the default right-hand master list when possible
        let baseX: CGFloat = (masterListFrame.minX > cardSize.width + 80) ? 48 : 32
        let baseY: CGFloat = 64

        let proposed = CGRect(
            x: baseX + CGFloat(slot) * step + columnOffset,
            y: baseY + CGFloat(slot) * step,
            width: cardSize.width,
            height: cardSize.height
        )
        return adaptedCardFrame(stored: proposed, usableSize: usableSize)
    }

    /// Positions a hover description popover immediately below its card, flipping above if near the bottom edge
    /// and shifting horizontally to remain within usable bounds (§6.2, A08).
    public static func floatingDescriptionFrame(
        cardFrame: CGRect,
        preferredSize: CGSize,
        usableSize: CGSize,
        gap: CGFloat = 6
    ) -> CGRect {
        let width = min(preferredSize.width, max(160, usableSize.width - 16))
        let height = min(preferredSize.height, max(60, usableSize.height - 16))

        let belowY = cardFrame.maxY + gap
        let aboveY = cardFrame.minY - gap - height

        let y: CGFloat
        if belowY + height <= usableSize.height - screenMargin {
            y = belowY
        } else if aboveY >= screenMargin {
            y = aboveY
        } else {
            // Constrain to whichever side has more room
            let roomBelow = usableSize.height - cardFrame.maxY
            let roomAbove = cardFrame.minY
            if roomBelow >= roomAbove {
                y = max(screenMargin, usableSize.height - height - screenMargin)
            } else {
                y = screenMargin
            }
        }

        // Align left edge with card, shifting horizontally to stay within usable bounds
        let maxX = max(screenMargin, usableSize.width - width - screenMargin)
        let x = min(max(cardFrame.minX, screenMargin), maxX)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Transient GPU drag state for 120 Hz Spatial Zone group movement (`EXP08b`, `EXP-W3-ZONE-DRAG`).
/// Zero SQLite writes or array re-sorts occur during pointer move; frames commit once on `mouseUp`.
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
    /// Computes exact member card lists for all zones in `zones` in O(Z log Z + C·Z) time (single sort, single pass over cards).
    public static func membershipMap(
        zones: [SpatialZone],
        cards: [Card]
    ) -> [UUID: [UUID]] {
        var result: [UUID: [UUID]] = [:]
        result.reserveCapacity(zones.count)

        var expandedByProfile: [UUID: [SpatialZone]] = [:]
        for zone in zones {
            if zone.isMinimized {
                result[zone.id] = zone.minimizedCardIds
            } else {
                result[zone.id] = []
                expandedByProfile[zone.profileId, default: []].append(zone)
            }
        }

        for profileId in expandedByProfile.keys {
            expandedByProfile[profileId]?.sort { a, b in
                if a.zIndex != b.zIndex { return a.zIndex > b.zIndex }
                return a.id.uuidString > b.id.uuidString
            }
        }

        for card in cards where card.isDedicatedVisible {
            guard let candidates = expandedByProfile[card.profileId], !candidates.isEmpty else { continue }
            let center = CGPoint(x: card.frame.x + card.frame.width / 2, y: card.frame.y + card.frame.height / 2)
            if let winner = candidates.first(where: { $0.expandedFrame.cgRect.contains(center) }) {
                result[winner.id, default: []].append(card.id)
            }
        }

        return result
    }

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
