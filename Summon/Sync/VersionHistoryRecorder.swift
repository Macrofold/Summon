import Foundation
import CryptoKit

public enum CoalescingAction: String, Equatable, Sendable {
    case skipNoop = "skip_noop"
    case updateInPlace = "update_in_place"
    case insertNew = "insert_new"
}

/// Pure, zero-I/O state machine governing Version History coalescing, SHA-256 content-hash no-op suppression,
/// and human-readable change summaries. Spatial layout fields (`frame`, `zIndex`, `browserExpandedFrame`,
/// `isDedicatedVisible`) are excluded so dragging/resizing never pollutes card history.
public enum VersionHistoryRecorder {
    public static let idleThresholdMs: Int64 = 120_000        // 2 minutes inactivity
    public static let continuousChunkMs: Int64 = 600_000      // 10 minutes continuous editing
    public static let coalesceWindowMs: Int64 = 60_000        // 60 seconds same-device auto coalesce
    public static let basicLocalRetentionCount: Int = 30

    /// Computes canonical SHA-256 hex digest over tracked card content/configuration fields only.
    public static func contentHash(for snapshot: CardRevisionSnapshot) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = (try? encoder.encode(snapshot)) ?? Data()
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Evaluates whether a new candidate snapshot should be skipped (no-op), coalesced into the latest
    /// revision row (`< 60 s` same-device `auto`), or inserted as a fresh revision row.
    /// Matches `shared/sync-contract/conflict-test-vectors.json` `coalescingVectors` verbatim.
    public static func decideAction(
        lastRevision: (kind: RevisionKind, deviceId: String, createdAtMs: Int64, contentHash: String)?,
        newDeviceId: String,
        newTimestampMs: Int64,
        newContentHash: String,
        requestedKind: RevisionKind
    ) -> CoalescingAction {
        guard let last = lastRevision else {
            return .insertNew
        }
        if requestedKind == .auto && last.contentHash == newContentHash {
            return .skipNoop
        }
        if requestedKind == .auto &&
            last.kind == .auto &&
            last.deviceId == newDeviceId &&
            (newTimestampMs - last.createdAtMs) >= 0 &&
            (newTimestampMs - last.createdAtMs) < coalesceWindowMs {
            return .updateInPlace
        }
        return .insertNew
    }

    /// Builds a concise, human-readable timeline summary comparing `previous` to `current`.
    public static func summarizeChange(
        from previous: CardRevisionSnapshot?,
        to current: CardRevisionSnapshot,
        kind: RevisionKind
    ) -> String {
        switch kind {
        case .preRestore:
            return "Saved automatically before restore"
        case .conflictBackup:
            return "Offline conflict backup"
        case .preDelete:
            return "Saved automatically before delete"
        case .named:
            break
        case .auto:
            break
        }

        guard let prev = previous else {
            return "Initial \(current.cardType.displayName.lowercased()) version"
        }

        var parts: [String] = []
        if prev.title != current.title {
            parts.append("Renamed title")
        }
        if prev.cardDescription != current.cardDescription {
            parts.append("Edited description")
        }

        switch current.cardType {
        case .snippet:
            if prev.segments != current.segments {
                let deltaWords = wordCount(in: current.segments) - wordCount(in: prev.segments)
                let deltaRefs = referenceCount(in: current.segments) - referenceCount(in: prev.segments)
                var bodyDetails: [String] = []
                if deltaWords > 0 { bodyDetails.append("+\(deltaWords) \(deltaWords == 1 ? "word" : "words")") }
                else if deltaWords < 0 { bodyDetails.append("\(deltaWords) \(deltaWords == -1 ? "word" : "words")") }
                if deltaRefs > 0 { bodyDetails.append("+\(deltaRefs) @ref") }
                else if deltaRefs < 0 { bodyDetails.append("\(deltaRefs) @ref") }
                if bodyDetails.isEmpty {
                    parts.append("Edited body")
                } else {
                    parts.append("Edited body (\(bodyDetails.joined(separator: ", ")))")
                }
            }
        case .terminal:
            if prev.terminalCommand != current.terminalCommand {
                parts.append("Edited command")
            }
            if prev.terminalDirectory != current.terminalDirectory {
                parts.append("Changed working folder")
            }
            if prev.terminalShell != current.terminalShell {
                parts.append("Changed shell")
            }
        case .browser:
            if prev.browserURL != current.browserURL {
                parts.append("Changed home URL")
            }
        case .checklist:
            if prev.typePayload != current.typePayload {
                parts.append("Updated checklist items")
            }
        case .scratchpad:
            if prev.typePayload != current.typePayload {
                parts.append("Edited scratchpad notes")
            }
        case .fileBoard:
            if prev.typePayload != current.typePayload {
                parts.append("Updated staged files")
            }
        case .launcher:
            if prev.typePayload != current.typePayload {
                parts.append("Updated launcher target")
            }
        case .macro:
            if prev.typePayload != current.typePayload {
                parts.append("Updated macro steps")
            }
        case .aiTask:
            if prev.typePayload != current.typePayload || prev.segments != current.segments {
                parts.append("Updated AI task prompt")
            }
        case .aiChat:
            if prev.typePayload != current.typePayload {
                parts.append("Updated AI chat config")
            }
        }

        if prev.presets != current.presets {
            parts.append("Updated saved presets")
        }

        let appearanceChanged = prev.labelMode != current.labelMode
            || prev.symbolName != current.symbolName
            || prev.imageAssetId != current.imageAssetId
            || prev.backgroundColorHex != current.backgroundColorHex
            || prev.foregroundColorHex != current.foregroundColorHex
            || prev.darkBackgroundColorHex != current.darkBackgroundColorHex
            || prev.darkForegroundColorHex != current.darkForegroundColorHex
            || prev.colorPresetId != current.colorPresetId
            || prev.showTitleOnCard != current.showTitleOnCard
        if appearanceChanged && parts.isEmpty {
            parts.append("Updated appearance")
        }

        return parts.isEmpty ? "Edited card" : parts.joined(separator: " · ")
    }

    /// Builds a `CardRevisionRecord` (either reusing `latest.id` when coalescing or creating a fresh UUID),
    /// or returns `nil` when `decideAction` returns `.skipNoop`.
    public static func buildRevision(
        for card: Card,
        latest: CardRevisionRecord?,
        deviceId: String,
        deviceName: String,
        kind: RevisionKind = .auto,
        label: String? = nil,
        nowMs: Int64 = SummonSQLiteStore.nowMs()
    ) -> CardRevisionRecord? {
        let snapshot = CardRevisionSnapshot(card: card)
        let hash = contentHash(for: snapshot)

        let lastTuple = latest.map { ($0.revisionKind, $0.actorDeviceId, $0.createdAtMs, $0.contentHash) }
        let action = decideAction(
            lastRevision: lastTuple,
            newDeviceId: deviceId,
            newTimestampMs: nowMs,
            newContentHash: hash,
            requestedKind: kind
        )

        switch action {
        case .skipNoop:
            return nil
        case .updateInPlace:
            guard let existing = latest else { return nil }
            let summary = summarizeChange(from: existing.snapshot, to: snapshot, kind: kind)
            return CardRevisionRecord(
                id: existing.id,
                cardId: card.id,
                profileId: card.profileId,
                actorDeviceId: deviceId,
                actorDeviceName: deviceName,
                revisionKind: kind,
                label: label ?? existing.label,
                isPinned: existing.isPinned || kind == .named,
                summary: summary,
                contentHash: hash,
                snapshot: snapshot,
                conflictDismissed: existing.conflictDismissed,
                syncedToCloud: false,
                createdAtMs: nowMs
            )
        case .insertNew:
            let summary = summarizeChange(from: latest?.snapshot, to: snapshot, kind: kind)
            return CardRevisionRecord(
                id: UUID(),
                cardId: card.id,
                profileId: card.profileId,
                actorDeviceId: deviceId,
                actorDeviceName: deviceName,
                revisionKind: kind,
                label: label,
                isPinned: kind == .named,
                summary: summary,
                contentHash: hash,
                snapshot: snapshot,
                conflictDismissed: false,
                syncedToCloud: false,
                createdAtMs: nowMs
            )
        }
    }

    private static func wordCount(in segments: [ContentSegment]) -> Int {
        var total = 0
        for segment in segments {
            if case .text(let s) = segment {
                total += s.split(whereSeparator: \.isWhitespace).count
            }
        }
        return total
    }

    private static func referenceCount(in segments: [ContentSegment]) -> Int {
        segments.reduce(into: 0) { count, seg in
            if case .reference = seg { count += 1 }
        }
    }
}
