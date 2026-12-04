import Foundation
import Observation

/// Unified reactive runtime status aggregator (`EXP00`) queried by Canvas cards, Master List rows,
/// Tear-Off Pinned panels, and Minimized `SpatialZone` tiles.
///
/// Aggregates `TerminalSessionManager`, `BrowserSessionManager`, and registered Wave 2/3 runtime
/// providers (`AITaskSessionManager`, `AIQuickChatManager`, `MacroExecutionEngine`) into one
/// `CardRuntimeBadgeState` so every UI surface shares identical Running / Needs Input / Unread semantics.
@MainActor
@Observable
public final class ActiveCardRuntimeRegistry {
    /// Per-card runtime badge overrides pushed by AI Task, AI Quick Chat, and Macro engines.
    public private(set) var dynamicStatesByCardId: [UUID: CardRuntimeBadgeState] = [:]

    public init() {}

    public func setState(_ state: CardRuntimeBadgeState, for cardId: UUID) {
        if state == .idle {
            guard dynamicStatesByCardId[cardId] != nil else { return }
            dynamicStatesByCardId.removeValue(forKey: cardId)
        } else {
            guard dynamicStatesByCardId[cardId] != state else { return }
            dynamicStatesByCardId[cardId] = state
        }
    }

    public func clearState(for cardId: UUID) {
        guard dynamicStatesByCardId[cardId] != nil else { return }
        dynamicStatesByCardId.removeValue(forKey: cardId)
    }

    public func clearAll() {
        guard !dynamicStatesByCardId.isEmpty else { return }
        dynamicStatesByCardId.removeAll()
    }

    public func badgeState(
        for card: Card,
        terminalManager: TerminalSessionManager,
        browserManager: BrowserSessionManager
    ) -> CardRuntimeBadgeState {
        switch card.cardType {
        case .terminal:
            return terminalManager.isProcessRunning(for: card.id) ? .running : .idle
        case .browser:
            return browserManager.isSessionRunning(for: card.id) ? .running : .idle
        case .aiTask, .aiChat, .macro:
            return dynamicStatesByCardId[card.id] ?? .idle
        case .snippet, .checklist, .scratchpad, .fileBoard, .launcher:
            return .idle
        }
    }

    /// Bubbles the highest-priority state (`needsInput > running > finishedUnread > idle`)
    /// across all member cards of a Minimized `SpatialZone`.
    public func aggregateBadgeState(
        for cardIds: [UUID],
        cardsById: [UUID: Card],
        terminalManager: TerminalSessionManager,
        browserManager: BrowserSessionManager
    ) -> CardRuntimeBadgeState {
        var best: CardRuntimeBadgeState = .idle
        for id in cardIds {
            guard let card = cardsById[id] else { continue }
            let state = badgeState(for: card, terminalManager: terminalManager, browserManager: browserManager)
            if state > best {
                best = state
                if best == .needsInput { break }
            }
        }
        return best
    }
}
