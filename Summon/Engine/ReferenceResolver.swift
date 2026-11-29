import Foundation

public enum ResolutionError: Equatable, Sendable, LocalizedError {
    case cardNotFound(cardId: UUID)
    case missingReferencedCard(parentTitle: String, targetCardId: UUID)
    case crossProfileReference(parentTitle: String, targetTitle: String, targetCardId: UUID)
    case circularReference(chainTitles: [String])
    case emptyResolvedOutput(cardTitle: String)
    case outputSizeLimitExceeded(maxBytes: Int)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .cardNotFound:
            return "The selected card could not be found."
        case .missingReferencedCard(let parentTitle, let targetId):
            return "Cannot copy “\(parentTitle)”: referenced card (\(targetId.uuidString.prefix(8))) is missing."
        case .crossProfileReference(let parentTitle, let targetTitle, _):
            return "Cannot copy “\(parentTitle)”: “\(targetTitle)” belongs to a different profile."
        case .circularReference(let chain):
            let formatted = chain.joined(separator: " → ")
            return "Cannot copy due to a circular reference: \(formatted)."
        case .emptyResolvedOutput(let title):
            return "“\(title)” has no text to copy."
        case .outputSizeLimitExceeded(let maxBytes):
            let mb = maxBytes / (1024 * 1024)
            return "Resolved text exceeds the \(mb) MB safety limit. Reduce nested repetitions and try again."
        case .cancelled:
            return "Copy was cancelled."
        }
    }
}

public enum ReferenceResolver {
    /// Generous 50 MB UTF-8 budget: easily supports §14.2's >= 1 MB resolved outputs
    /// while defending against exponential DAG ("billion laughs") memory exhaustion (§9.3).
    public static let defaultMaxOutputBytes = 50 * 1024 * 1024

    private struct StackFrame {
        let cardId: UUID
        let cardTitle: String
        let segments: [ContentSegment]
        var nextIndex: Int
    }

    /// Resolves a complete card from an immutable coherent snapshot (§9.2, §9.3).
    /// Returns `.failure(.emptyResolvedOutput)` when final resolved output has zero characters (§6.5).
    public static func resolveCard(
        cardId: UUID,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        maxOutputBytes: Int = defaultMaxOutputBytes,
        cancellationCheck: (@Sendable () -> Bool)? = nil
    ) -> Result<String, ResolutionError> {
        guard let root = snapshot[cardId] else {
            return .failure(.cardNotFound(cardId: cardId))
        }
        guard root.profileId == ownerProfileId else {
            return .failure(.crossProfileReference(
                parentTitle: root.title,
                targetTitle: root.title,
                targetCardId: root.id
            ))
        }

        let result = resolveSegments(
            root.segments,
            rootCardId: root.id,
            rootTitle: root.title,
            ownerProfileId: ownerProfileId,
            snapshot: snapshot,
            maxOutputBytes: maxOutputBytes,
            allowEmptyResult: false,
            cancellationCheck: cancellationCheck
        )
        return result
    }

    /// Resolves an arbitrary segment slice (used for selected-text Command–C copying in §7.3).
    public static func resolveSelection(
        segments: [ContentSegment],
        sourceCardId: UUID,
        sourceCardTitle: String,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        maxOutputBytes: Int = defaultMaxOutputBytes,
        cancellationCheck: (@Sendable () -> Bool)? = nil
    ) -> Result<String, ResolutionError> {
        resolveSegments(
            segments,
            rootCardId: sourceCardId,
            rootTitle: sourceCardTitle,
            ownerProfileId: ownerProfileId,
            snapshot: snapshot,
            maxOutputBytes: maxOutputBytes,
            allowEmptyResult: true,
            cancellationCheck: cancellationCheck
        )
    }

    /// Iterative depth-first expansion with exact order preservation, zero artificial depth cap,
    /// cycle detection, cross-profile validation, and UTF-8 memory ceiling.
    private static func resolveSegments(
        _ initialSegments: [ContentSegment],
        rootCardId: UUID,
        rootTitle: String,
        ownerProfileId: UUID,
        snapshot: [UUID: Card],
        maxOutputBytes: Int,
        allowEmptyResult: Bool,
        cancellationCheck: (@Sendable () -> Bool)?
    ) -> Result<String, ResolutionError> {
        var output = String()
        var currentUTF8Bytes = 0

        var stack: [StackFrame] = [
            StackFrame(
                cardId: rootCardId,
                cardTitle: rootTitle,
                segments: initialSegments,
                nextIndex: 0
            )
        ]
        var activePath: [UUID] = [rootCardId]
        var activePathSet: Set<UUID> = [rootCardId]
        var stepCounter = 0

        while !stack.isEmpty {
            stepCounter += 1
            if stepCounter & 0x3FF == 0 {
                if Task.isCancelled || (cancellationCheck?() == true) {
                    return .failure(.cancelled)
                }
            }

            let topIndex = stack.count - 1
            if stack[topIndex].nextIndex >= stack[topIndex].segments.count {
                let finished = stack.removeLast()
                activePath.removeLast()
                activePathSet.remove(finished.cardId)
                continue
            }

            let segment = stack[topIndex].segments[stack[topIndex].nextIndex]
            let parentTitle = stack[topIndex].cardTitle
            stack[topIndex].nextIndex += 1

            switch segment {
            case .text(let literal):
                let chunkBytes = literal.utf8.count
                if currentUTF8Bytes + chunkBytes > maxOutputBytes {
                    return .failure(.outputSizeLimitExceeded(maxBytes: maxOutputBytes))
                }
                output.append(literal)
                currentUTF8Bytes += chunkBytes

            case .reference(let ref):
                guard let child = snapshot[ref.targetCardId] else {
                    return .failure(.missingReferencedCard(
                        parentTitle: parentTitle,
                        targetCardId: ref.targetCardId
                    ))
                }

                guard child.profileId == ownerProfileId else {
                    return .failure(.crossProfileReference(
                        parentTitle: parentTitle,
                        targetTitle: child.title,
                        targetCardId: child.id
                    ))
                }

                if activePathSet.contains(child.id) {
                    var chainTitles: [String] = []
                    if let cycleStartIdx = activePath.firstIndex(of: child.id) {
                        for id in activePath[cycleStartIdx...] {
                            chainTitles.append(snapshot[id]?.title ?? id.uuidString)
                        }
                    } else {
                        chainTitles.append(parentTitle)
                    }
                    chainTitles.append(child.title)
                    return .failure(.circularReference(chainTitles: chainTitles))
                }

                // An existing empty child contributes an empty string cleanly (§6.5).
                if child.segments.isEmpty {
                    continue
                }

                activePath.append(child.id)
                activePathSet.insert(child.id)
                stack.append(StackFrame(
                    cardId: child.id,
                    cardTitle: child.title,
                    segments: child.segments,
                    nextIndex: 0
                ))
            }
        }

        if Task.isCancelled || (cancellationCheck?() == true) {
            return .failure(.cancelled)
        }

        if !allowEmptyResult && output.isEmpty {
            return .failure(.emptyResolvedOutput(cardTitle: rootTitle))
        }

        return .success(output)
    }
}
