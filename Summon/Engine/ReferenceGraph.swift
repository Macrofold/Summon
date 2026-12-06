import Foundation

public struct BacklinkEntry: Identifiable, Equatable, Hashable, Sendable {
    public let parentCard: Card
    public let occurrenceCount: Int

    public var id: UUID { parentCard.id }

    public init(parentCard: Card, occurrenceCount: Int) {
        self.parentCard = parentCard
        self.occurrenceCount = occurrenceCount
    }
}

public enum ReferenceRejectionReason: Equatable, Hashable, Sendable, LocalizedError {
    case selfReference
    case circularReference(targetTitle: String)
    case missingTarget(targetId: UUID)
    case crossProfile(targetTitle: String?)
    case sourceCardMissing
    case unsupportedTargetType(targetTitle: String, cardType: CardType)

    public var errorDescription: String? {
        switch self {
        case .selfReference:
            return "Cannot reference itself"
        case .circularReference:
            return "Would create a circular reference"
        case .missingTarget:
            return "Referenced card no longer exists"
        case .crossProfile(let title):
            if let title {
                return "“\(title)” belongs to another profile and cannot be referenced here"
            }
            return "Cannot reference a card from another profile"
        case .sourceCardMissing:
            return "Current card is unavailable"
        case .unsupportedTargetType(_, let cardType):
            return "\(cardType.displayName) cards cannot be embedded as @ text references"
        }
    }

    public var detailedMessage: String {
        switch self {
        case .selfReference:
            return "A card cannot reference itself."
        case .circularReference(let targetTitle):
            return "Adding “\(targetTitle)” would create a circular reference."
        case .missingTarget(let targetId):
            return "Referenced card (\(targetId.uuidString.prefix(8))) no longer exists."
        case .crossProfile(let title):
            if let title {
                return "“\(title)” belongs to a different profile. Cross-profile live references are not allowed."
            }
            return "Cross-profile live references are not allowed."
        case .sourceCardMissing:
            return "The target card cannot be modified because it no longer exists."
        case .unsupportedTargetType(let targetTitle, let cardType):
            return "“\(targetTitle)” is a \(cardType.displayName) card and does not produce embeddable @ text output."
        }
    }
}

public enum ReferenceGraph {
    /// Derives all distinct direct parent cards in the same profile referencing `targetCardId`,
    /// along with exact occurrence counts, sorted by case-insensitive title then stable ID (§10, §13.1).
    public static func directParents(
        of targetCardId: UUID,
        in profileId: UUID,
        cards: [Card]
    ) -> [BacklinkEntry] {
        var entries: [BacklinkEntry] = []
        for card in cards where card.profileId == profileId {
            var count = 0
            for outgoingId in card.allOutgoingReferencedCardIds where outgoingId == targetCardId {
                count += 1
            }
            if count > 0 {
                entries.append(BacklinkEntry(parentCard: card, occurrenceCount: count))
            }
        }
        return entries.sorted { Card.compareByTitleAndID($0.parentCard, $1.parentCard) }
    }

    /// Validates whether `sourceCardId` (owned by `profileId`) may add/restore a reference to `targetCardId` (§8.3).
    /// Applies identity, existence, same-profile ownership, self-reference, optional prose-target check, and transitive cycle checks.
    public static func validateReference(
        from sourceCardId: UUID,
        to targetCardId: UUID,
        in profileId: UUID,
        cardsById: [UUID: Card],
        requireProseReferenceTarget: Bool = false
    ) -> ReferenceRejectionReason? {
        guard let source = cardsById[sourceCardId], source.profileId == profileId else {
            return .sourceCardMissing
        }
        guard let target = cardsById[targetCardId] else {
            return .missingTarget(targetId: targetCardId)
        }
        guard target.profileId == profileId else {
            return .crossProfile(targetTitle: target.title)
        }
        if sourceCardId == targetCardId {
            return .selfReference
        }
        if requireProseReferenceTarget && !CardBehaviorRegistry.descriptor(for: target.cardType).isProseReferenceTarget {
            return .unsupportedTargetType(targetTitle: target.title, cardType: target.cardType)
        }

        // Check if targetCardId can already reach sourceCardId via outgoing references (BFS).
        if canReach(from: targetCardId, destination: sourceCardId, in: profileId, cardsById: cardsById) {
            return .circularReference(targetTitle: target.title)
        }
        return nil
    }

    /// Validates all references within a prose segment array (`Snippet`, `AI Task`, `Launcher` Shortcut input).
    public static func validateSegments(
        _ segments: [ContentSegment],
        for sourceCardId: UUID,
        in profileId: UUID,
        cardsById: [UUID: Card],
        requireProseReferenceTarget: Bool = true
    ) -> ReferenceRejectionReason? {
        var checkedTargets = Set<UUID>()
        for segment in segments {
            guard case .reference(let ref) = segment else { continue }
            if checkedTargets.contains(ref.targetCardId) { continue }
            checkedTargets.insert(ref.targetCardId)
            if let rejection = validateReference(
                from: sourceCardId,
                to: ref.targetCardId,
                in: profileId,
                cardsById: cardsById,
                requireProseReferenceTarget: requireProseReferenceTarget
            ) {
                return rejection
            }
        }
        return nil
    }

    /// Validates all outgoing card links across `Checklist`, `Macro`, `AI Task`, `Launcher`, or `Snippet` payloads.
    public static func validateOutgoingReferences(
        _ targetCardIds: [UUID],
        for sourceCardId: UUID,
        in profileId: UUID,
        cardsById: [UUID: Card],
        requireProseReferenceTarget: Bool = false
    ) -> ReferenceRejectionReason? {
        var checkedTargets = Set<UUID>()
        for targetId in targetCardIds {
            if checkedTargets.contains(targetId) { continue }
            checkedTargets.insert(targetId)
            if let rejection = validateReference(
                from: sourceCardId,
                to: targetId,
                in: profileId,
                cardsById: cardsById,
                requireProseReferenceTarget: requireProseReferenceTarget
            ) {
                return rejection
            }
        }
        return nil
    }

    /// Iterative BFS checking reachability from `startCardId` to `destination` within `profileId`.
    public static func canReach(
        from startCardId: UUID,
        destination: UUID,
        in profileId: UUID,
        cardsById: [UUID: Card]
    ) -> Bool {
        var visited = Set<UUID>()
        var queue: [UUID] = [startCardId]
        var head = 0

        while head < queue.count {
            let current = queue[head]
            head += 1
            if !visited.insert(current).inserted { continue }
            guard let card = cardsById[current], card.profileId == profileId else { continue }
            for targetId in card.allOutgoingReferencedCardIds {
                if targetId == destination {
                    return true
                }
                if !visited.contains(targetId) {
                    queue.append(targetId)
                }
            }
        }
        return false
    }
}
