import Foundation

public enum RevisionRestoreOutcome: Equatable, Sendable {
    case restored(preRestoreRevisionId: UUID, trashedReferencedCards: [TrashItemRecord])
    case blockedByCycle(reason: String)
    case cardNotFound
}

/// Modular `@MainActor` extension on `CanvasStore` owning Personal Cloud Sync state transitions,
/// granular SQLite batch construction, Version History recording & safe restore, 30-day Trash,
/// Option-B Sync-OFF flows, and First Sign-In Scenarios A–D.
extension CanvasStore {

    // MARK: - Sync Eligibility, Cached Host Identity & Shared Formatters

    /// Cached once per process so `Host.current().localizedName` (synchronous SCDynamicStore IPC)
    /// NEVER blocks `@MainActor` during editing, card creation, or SwiftUI view redraws.
    public nonisolated static let cachedHostDeviceName: String = {
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }()

    private static let mediumDateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private static let compactEncoder: JSONEncoder = SummonJSONCoding.makeEncoder(prettyPrinted: false)
    private static let compactDecoder: JSONDecoder = SummonJSONCoding.makeDecoder()

    public var currentDeviceName: String {
        Self.cachedHostDeviceName
    }

    public var canRunCloudSync: Bool {
        guard let user = signedInUser, user.emailVerified else { return false }
        guard accountUIState == .activeCloudSync else { return false }
        guard syncMetadata.entitlement.hasCloudSync else { return false }
        guard pendingFirstSignIn == nil else { return false }
        return syncMetadata.ownerUserId == user.id
    }

    public var needsFirstSignInSetupResolution: Bool {
        guard let user = signedInUser, user.emailVerified else { return false }
        guard accountUIState == .activeCloudSync, syncMetadata.entitlement.hasCloudSync else { return false }
        return syncMetadata.ownerUserId != user.id
    }

    public func cancelPendingFirstSignIn() {
        pendingFirstSignIn = nil
        if needsFirstSignInSetupResolution {
            syncStatus = .attention("Finish sync setup in Account Settings")
        }
    }

    public var isUntouchedDefaultWorkspace: Bool {
        profiles.count == 1
            && profiles[0].name == "Personal"
            && cardsById.isEmpty
            && zonesById.isEmpty
            && settings.customThemes.isEmpty
    }

    public var hasSyncAttentionIndicator: Bool {
        if !unreviewedConflictCardIds.isEmpty { return true }
        if accountUIState == .sessionExpired || accountUIState == .verificationPending { return true }
        return syncStatus.needsAttention
    }

    public func isProfileSyncEnabled(_ profileId: UUID) -> Bool {
        profileSyncMeta[profileId]?.syncEnabled ?? true
    }

    public func isCardSyncEnabled(_ cardId: UUID) -> Bool {
        cardSyncMeta[cardId]?.syncEnabled ?? true
    }

    public func isCardEffectivelySynced(_ card: Card) -> Bool {
        isProfileSyncEnabled(card.profileId) && isCardSyncEnabled(card.id)
    }

    public func setSyncActiveAppearance(_ enabled: Bool) {
        guard syncMetadata.syncActiveAppearance != enabled else { return }
        syncMetadata.syncActiveAppearance = enabled
        dirtyPortableSettingsFlag = true
        dirtySyncMetaOnlyFlag = true
        if enabled && canRunCloudSync {
            enqueuePreferencesUpsertIfSynced()
        }
        markDirtyAndCommitAsync(portable: true, local: true)
    }

    // MARK: - Granular SQLite Batch Builder (O(changed rows)!)

    internal func drainGranularSQLiteWriteBatch(needPortable: Bool, needLocal: Bool) -> SQLiteWriteBatch {
        var batch = SQLiteWriteBatch()

        if needsFullPortableReplace {
            batch.fullReplacePortable = makeCurrentPortableSnapshot()
            batch.fullReplaceProfileSyncMeta = profileSyncMeta
            batch.fullReplaceZoneSyncMeta = zoneSyncMeta
            batch.fullReplaceCardSyncMeta = cardSyncMeta
            batch.fullReplaceCustomThemeSyncMeta = customThemeSyncMeta
            batch.fullReplacePortableSettingsSyncMeta = portableSettingsSyncMeta
            needsFullPortableReplace = false
            dirtyProfileIds.removeAll()
            deletedProfileIds.removeAll()
            dirtyZoneIds.removeAll()
            deletedZoneIds.removeAll()
            dirtyCardIds.removeAll()
            deletedCardIds.removeAll()
            dirtyCustomThemeIds.removeAll()
            deletedCustomThemeIds.removeAll()
            dirtyPortableSettingsFlag = false
        } else if needPortable {
            let hadGranularPortable = !dirtyProfileIds.isEmpty || !deletedProfileIds.isEmpty
                || !dirtyZoneIds.isEmpty || !deletedZoneIds.isEmpty
                || !dirtyCardIds.isEmpty || !deletedCardIds.isEmpty
                || !dirtyCustomThemeIds.isEmpty || !deletedCustomThemeIds.isEmpty
                || dirtyPortableSettingsFlag

            if hadGranularPortable {
                for pid in dirtyProfileIds {
                    if let profile = profiles.first(where: { $0.id == pid }) {
                        batch.upsertProfiles.append((profile, profileSyncMeta[pid] ?? SyncEntityMeta()))
                    }
                }
                batch.deleteProfileIds = Array(deletedProfileIds)

                for zid in dirtyZoneIds {
                    if let zone = zonesById[zid] {
                        batch.upsertZones.append((zone, zoneSyncMeta[zid] ?? SyncEntityMeta()))
                    }
                }
                batch.deleteZoneIds = Array(deletedZoneIds)

                for cid in dirtyCardIds {
                    if let card = cardsById[cid] {
                        batch.upsertCards.append((card, cardSyncMeta[cid] ?? SyncEntityMeta()))
                    }
                }
                batch.deleteCardIds = Array(deletedCardIds)

                for tid in dirtyCustomThemeIds {
                    if let theme = settings.customThemes.first(where: { $0.id == tid }) {
                        batch.upsertCustomThemes.append((theme, customThemeSyncMeta[tid] ?? SyncEntityMeta()))
                    }
                }
                batch.deleteCustomThemeIds = Array(deletedCustomThemeIds)

                if dirtyPortableSettingsFlag {
                    batch.portableSettings = (
                        PortableSettings(from: settings),
                        syncMetadata.syncActiveAppearance,
                        portableSettingsSyncMeta
                    )
                }
            } else {
                // Settings-only portable update (e.g., updateTheme/updateReadingTextScale)
                batch.portableSettings = (
                    PortableSettings(from: settings),
                    syncMetadata.syncActiveAppearance,
                    portableSettingsSyncMeta
                )
            }
            dirtyProfileIds.removeAll()
            deletedProfileIds.removeAll()
            dirtyZoneIds.removeAll()
            deletedZoneIds.removeAll()
            dirtyCardIds.removeAll()
            deletedCardIds.removeAll()
            dirtyCustomThemeIds.removeAll()
            deletedCustomThemeIds.removeAll()
            dirtyPortableSettingsFlag = false
        }

        if needsFullLocalReplace {
            batch.fullReplaceLocal = makeCurrentLocalSettings()
            batch.syncMetadata = syncMetadata
            needsFullLocalReplace = false
            dirtyLocalDeviceStateFlag = false
            dirtySyncMetaOnlyFlag = false
            dirtyOverrideCardIds.removeAll()
            deletedOverrideCardIds.removeAll()
            dirtyDraftCardIds.removeAll()
            deletedDraftCardIds.removeAll()
        } else if needLocal || dirtyLocalDeviceStateFlag || dirtySyncMetaOnlyFlag
            || !dirtyOverrideCardIds.isEmpty || !deletedOverrideCardIds.isEmpty
            || !dirtyDraftCardIds.isEmpty || !deletedDraftCardIds.isEmpty {
            if needLocal || dirtyLocalDeviceStateFlag {
                batch.localSettings = makeCurrentLocalSettings()
                batch.syncMetadata = syncMetadata
            } else if dirtySyncMetaOnlyFlag {
                batch.syncMetadata = syncMetadata
            }
            for cid in dirtyOverrideCardIds {
                if let ov = localCardOverrides[cid] {
                    batch.upsertOverrides[cid] = ov
                }
            }
            batch.deleteOverrideCardIds = Array(deletedOverrideCardIds)
            for cid in dirtyDraftCardIds {
                if let draft = draftsByCardId[cid] {
                    batch.upsertDrafts.append(draft)
                }
            }
            batch.deleteDraftCardIds = Array(deletedDraftCardIds)
            dirtyLocalDeviceStateFlag = false
            dirtySyncMetaOnlyFlag = false
            dirtyOverrideCardIds.removeAll()
            deletedOverrideCardIds.removeAll()
            dirtyDraftCardIds.removeAll()
            deletedDraftCardIds.removeAll()
        }

        if !pendingDeletedOutboxEntities.isEmpty {
            batch.deleteOutboxEntities = pendingDeletedOutboxEntities
            pendingDeletedOutboxEntities.removeAll()
        }
        if !pendingOutboxRecords.isEmpty {
            batch.enqueueOutbox = pendingOutboxRecords
            pendingOutboxRecords.removeAll()
        }
        if !pendingRevisions.isEmpty {
            batch.upsertRevisions = pendingRevisions
            pendingRevisions.removeAll()
        }
        if !pendingRevisionPruneCardIds.isEmpty {
            let hasLocalPro = syncMetadata.entitlement.hasLocalPro
            let hasCloudSync = syncMetadata.entitlement.hasCloudSync
            let keepCount = hasLocalPro ? 500 : VersionHistoryRecorder.basicLocalRetentionCount
            let maxAgeMs: Int64? = hasCloudSync ? (90 * 86_400 * 1000) : nil
            batch.pruneUnpinnedRevisionsForCardIds = pendingRevisionPruneCardIds.map { ($0, keepCount, maxAgeMs) }
            pendingRevisionPruneCardIds.removeAll()
        }
        if !pendingTrashItems.isEmpty {
            batch.upsertTrashItems = pendingTrashItems
            pendingTrashItems.removeAll()
        }
        if !pendingDeletedTrashIds.isEmpty {
            batch.deleteTrashItemIds = pendingDeletedTrashIds
            pendingDeletedTrashIds.removeAll()
        }
        if !pendingActivities.isEmpty {
            batch.insertActivities = pendingActivities
            pendingActivities.removeAll()
        }

        return batch
    }

    /// Re-prepends cold/outbox queues from a failed SQLite write batch so retries never lose history, trash, or sync items.
    internal func requeueFailedBatchQueues(_ batch: SQLiteWriteBatch) {
        if !batch.deleteOutboxEntities.isEmpty {
            pendingDeletedOutboxEntities.insert(contentsOf: batch.deleteOutboxEntities, at: 0)
        }
        if !batch.enqueueOutbox.isEmpty {
            pendingOutboxRecords.insert(contentsOf: batch.enqueueOutbox, at: 0)
        }
        if !batch.upsertRevisions.isEmpty {
            pendingRevisions.insert(contentsOf: batch.upsertRevisions, at: 0)
        }
        if !batch.upsertTrashItems.isEmpty {
            pendingTrashItems.insert(contentsOf: batch.upsertTrashItems, at: 0)
        }
        if !batch.deleteTrashItemIds.isEmpty {
            pendingDeletedTrashIds.insert(contentsOf: batch.deleteTrashItemIds, at: 0)
        }
        if !batch.insertActivities.isEmpty {
            pendingActivities.insert(contentsOf: batch.insertActivities, at: 0)
        }
    }

    // MARK: - Card Field-Group Diffing, Outbox & Coalesced Version History

    internal func detectChangedCardFieldGroups(from prev: Card, to next: Card) -> [CardFieldGroup] {
        var changed: [CardFieldGroup] = []
        if prev.title != next.title { changed.append(.title) }
        if prev.cardDescription != next.cardDescription { changed.append(.cardDescription) }
        if prev.segments != next.segments { changed.append(.segments) }
        if prev.labelMode != next.labelMode
            || prev.showTitleOnCard != next.showTitleOnCard
            || prev.symbolName != next.symbolName
            || prev.imageAssetId != next.imageAssetId
            || prev.backgroundColorHex != next.backgroundColorHex
            || prev.foregroundColorHex != next.foregroundColorHex
            || prev.darkBackgroundColorHex != next.darkBackgroundColorHex
            || prev.darkForegroundColorHex != next.darkForegroundColorHex
            || prev.colorPresetId != next.colorPresetId
            || prev.appearance != next.appearance {
            changed.append(.appearance)
        }
        if prev.frame != next.frame
            || prev.zIndex != next.zIndex
            || prev.isDedicatedVisible != next.isDedicatedVisible
            || prev.hasBeenDisplayedOnCanvas != next.hasBeenDisplayedOnCanvas {
            changed.append(.frame)
        }
        if prev.terminalDirectory != next.terminalDirectory
            || prev.terminalCommand != next.terminalCommand
            || prev.terminalShell != next.terminalShell
            || prev.showMiniTerminalOnCard != next.showMiniTerminalOnCard {
            changed.append(.terminalConfig)
        }
        if prev.browserURL != next.browserURL
            || prev.browserExpandedFrame != next.browserExpandedFrame {
            changed.append(.browserConfig)
        }
        if prev.presets != next.presets {
            changed.append(.presets)
        }
        if prev.typePayload != next.typePayload {
            changed.append(.typePayload)
        }
        return changed
    }

    internal func recordCardFieldTimestampsAndSync(_ card: Card, changedFields: [CardFieldGroup]) {
        let nowMs = SummonSQLiteStore.nowMs()
        var meta = cardSyncMeta[card.id] ?? SyncEntityMeta(syncEnabled: isProfileSyncEnabled(card.profileId), serverRev: 0)
        for field in changedFields {
            meta.fieldTimestampsMs[field.rawValue] = nowMs
        }
        cardSyncMeta[card.id] = meta

        enqueueCardUpsertIfSynced(card, changedFields: changedFields)

        // Spatial-only changes (`frame`) NEVER trigger Version History!
        let hasTrackedHistoryChange = changedFields.contains { $0 != .frame }
        if hasTrackedHistoryChange {
            editingCardDirtyFields[card.id, default: []].formUnion(changedFields)
            let firstDirty = editingCardDirtySinceMs[card.id] ?? nowMs
            editingCardDirtySinceMs[card.id] = firstDirty
            if nowMs - firstDirty >= VersionHistoryRecorder.continuousChunkMs {
                sealCardRevision(for: card, kind: .auto)
                editingCardDirtySinceMs[card.id] = nowMs
            } else {
                scheduleIdleRevisionTimer(for: card.id)
            }
        }
    }

    internal func warmLatestRevisionCacheAsync(for cardId: UUID) {
        guard latestRevisionCacheByCardId[cardId] == nil else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let latest = await self.persistence.fetchLatestRevisionAsync(for: cardId),
               self.latestRevisionCacheByCardId[cardId] == nil {
                self.latestRevisionCacheByCardId[cardId] = latest
            }
        }
    }

    private func scheduleIdleRevisionTimer(for cardId: UUID) {
        editingRevisionIdleTasks[cardId]?.cancel()
        editingRevisionIdleTasks[cardId] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(VersionHistoryRecorder.idleThresholdMs) * 1_000_000)
            guard let self, !Task.isCancelled else { return }
            self.editingRevisionIdleTasks.removeValue(forKey: cardId)
            if let card = self.cardsById[cardId], self.editingCardDirtySinceMs[cardId] != nil {
                self.sealCardRevision(for: card, kind: .auto)
                self.editingCardDirtySinceMs.removeValue(forKey: cardId)
                self.editingCardDirtyFields.removeValue(forKey: cardId)
                self.markDirtyAndCommitAsync(portable: true, local: false)
            }
        }
    }

    internal func sealActiveEditingRevisionIfNeeded(for specificCardId: UUID? = nil) {
        if let targetId = specificCardId {
            editingRevisionIdleTasks.removeValue(forKey: targetId)?.cancel()
            guard editingCardDirtySinceMs.removeValue(forKey: targetId) != nil else { return }
            editingCardDirtyFields.removeValue(forKey: targetId)
            if let card = cardsById[targetId] {
                sealCardRevision(for: card, kind: .auto)
            }
            return
        }

        for task in editingRevisionIdleTasks.values {
            task.cancel()
        }
        editingRevisionIdleTasks.removeAll()
        let dirtyIds = Array(editingCardDirtySinceMs.keys)
        editingCardDirtySinceMs.removeAll()
        editingCardDirtyFields.removeAll()
        for cardId in dirtyIds {
            if let card = cardsById[cardId] {
                sealCardRevision(for: card, kind: .auto)
            }
        }
    }

    internal func recordInitialRevisionAndActivity(for card: Card) {
        sealCardRevision(for: card, kind: .auto, knownNoPriorRevision: true)
        recordActivity(profileId: card.profileId, eventType: .cardCreated, targetCardId: card.id, targetTitle: card.title)
    }

    @discardableResult
    public func sealCardRevision(
        for card: Card,
        kind: RevisionKind = .auto,
        label: String? = nil,
        nowMs: Int64 = SummonSQLiteStore.nowMs(),
        knownNoPriorRevision: Bool = false
    ) -> CardRevisionRecord? {
        let latest: CardRevisionRecord?
        if knownNoPriorRevision {
            latest = nil
        } else if let pending = pendingRevisions.last(where: { $0.cardId == card.id }) {
            latest = pending
        } else if let cached = latestRevisionCacheByCardId[card.id] {
            latest = cached
        } else {
            latest = persistence.fetchLatestRevision(for: card.id)
        }
        guard let record = VersionHistoryRecorder.buildRevision(
            for: card,
            latest: latest,
            deviceId: syncMetadata.deviceId,
            deviceName: currentDeviceName,
            kind: kind,
            label: label,
            nowMs: nowMs
        ) else {
            return nil
        }

        latestRevisionCacheByCardId[card.id] = record
        if let pendingIdx = pendingRevisions.lastIndex(where: { $0.id == record.id }) {
            pendingRevisions[pendingIdx] = record
        } else {
            pendingRevisions.append(record)
        }
        pendingRevisionPruneCardIds.insert(card.id)

        if canRunCloudSync && isCardEffectivelySynced(card) {
            // Always push newly created/updated revisions via `.upsert` (even when `isPinned == true`);
            // `.pin` is reserved for toggling pin/label on an already-synced revision.
            if let payload = encodeJSONString(record) {
                pendingOutboxRecords.append(SyncOutboxRecord(
                    entityType: .revision,
                    entityId: record.id.uuidString,
                    operation: .upsert,
                    changedFields: ["snapshot", "label", "isPinned"],
                    payloadJSON: payload,
                    baseRev: 0,
                    clientTimestampMs: nowMs
                ))
            }
        }
        return record
    }

    /// Saves a user-named pinned revision (exempt from 90-day / 30-rev rolling pruning).
    @discardableResult
    public func saveNamedVersion(for cardId: UUID, label: String) -> CardRevisionRecord? {
        guard let card = cardsById[cardId] else { return nil }
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let rev = sealCardRevision(for: card, kind: .named, label: trimmed)
        markDirtyAndCommitAsync(portable: true, local: false)
        return rev
    }

    /// Pins/unpins or renames an existing revision and syncs the metadata update when signed in.
    public func setRevisionPinned(_ revision: CardRevisionRecord, isPinned: Bool, label: String?) {
        let finalLabel = isPinned
            ? ((label?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? label?.trimmingCharacters(in: .whitespacesAndNewlines) : "Named Version")
            : nil
        persistence.updateRevisionPin(revisionId: revision.id, isPinned: isPinned, label: finalLabel)
        if let pendingIdx = pendingRevisions.lastIndex(where: { $0.id == revision.id }) {
            pendingRevisions[pendingIdx].isPinned = isPinned
            pendingRevisions[pendingIdx].label = finalLabel
        }
        if var cached = latestRevisionCacheByCardId[revision.cardId], cached.id == revision.id {
            cached.isPinned = isPinned
            cached.label = finalLabel
            latestRevisionCacheByCardId[revision.cardId] = cached
        }
        if canRunCloudSync, let card = cardsById[revision.cardId], isCardEffectivelySynced(card) {
            var copy = revision
            copy.isPinned = isPinned
            copy.label = finalLabel
            if let payload = encodeJSONString(copy) {
                pendingOutboxRecords.append(SyncOutboxRecord(
                    entityType: .revision,
                    entityId: revision.id.uuidString,
                    operation: .pin,
                    changedFields: ["isPinned", "label"],
                    payloadJSON: payload
                ))
                markDirtyAndCommitAsync(portable: true, local: false)
            }
        }
    }

    public func togglePinRevision(_ revision: CardRevisionRecord, label: String?) {
        setRevisionPinned(revision, isPinned: !revision.isPinned, label: label)
    }

    public func dismissConflictBanner(for cardId: UUID) {
        unreviewedConflictCardIds.remove(cardId)
        conflictDeviceNameByCardId.removeValue(forKey: cardId)
        persistence.dismissConflicts(for: cardId)
    }

    // MARK: - Safe Revision Restore (Cycle Guard + Pre-Restore Snapshot + Smart Trash Healing + Undo Toast)

    @discardableResult
    public func restoreRevision(
        _ revision: CardRevisionRecord,
        stripCyclicReferences: Bool = false
    ) -> RevisionRestoreOutcome {
        guard let currentCard = cardsById[revision.cardId] else {
            return .cardNotFound
        }

        var candidateSnapshot = revision.snapshot
        let outgoingIds = CardBehaviorRegistry.outgoingReferencedCardIds(in: candidateSnapshot)
        if !outgoingIds.isEmpty {
            let requireProse = (currentCard.cardType == .snippet || currentCard.cardType == .aiTask || currentCard.cardType == .launcher)
            var firstCycleRejection: ReferenceRejectionReason?
            var cyclicTargets = Set<UUID>()
            for targetId in outgoingIds {
                if let rejection = ReferenceGraph.validateReference(
                    from: currentCard.id,
                    to: targetId,
                    in: currentCard.profileId,
                    cardsById: cardsById,
                    requireProseReferenceTarget: requireProse
                ) {
                    switch rejection {
                    case .selfReference, .circularReference:
                        cyclicTargets.insert(targetId)
                        if firstCycleRejection == nil { firstCycleRejection = rejection }
                    case .missingTarget, .crossProfile, .sourceCardMissing, .unsupportedTargetType:
                        break
                    }
                }
            }
            if let cycleRejection = firstCycleRejection {
                if stripCyclicReferences {
                    candidateSnapshot.segments.removeAll { seg in
                        if case .reference(let ref) = seg {
                            return cyclicTargets.contains(ref.targetCardId)
                        }
                        return false
                    }
                    switch candidateSnapshot.typePayload {
                    case .aiTask(var payload):
                        payload.promptSegments.removeAll { seg in
                            if case .reference(let ref) = seg { return cyclicTargets.contains(ref.targetCardId) }
                            return false
                        }
                        candidateSnapshot.typePayload = .aiTask(payload)
                    case .launcher(var payload):
                        payload.shortcutInputSegments.removeAll { seg in
                            if case .reference(let ref) = seg { return cyclicTargets.contains(ref.targetCardId) }
                            return false
                        }
                        candidateSnapshot.typePayload = .launcher(payload)
                    case .checklist(var payload):
                        for idx in payload.items.indices {
                            if let linked = payload.items[idx].linkedCardId, cyclicTargets.contains(linked) {
                                payload.items[idx].linkedCardId = nil
                            }
                        }
                        candidateSnapshot.typePayload = .checklist(payload)
                    case .macro(var payload):
                        payload.steps.removeAll { step in
                            step.targetCardId.map { cyclicTargets.contains($0) } ?? false
                        }
                        candidateSnapshot.typePayload = .macro(payload)
                    case .none, .baseOptions, .scratchpad, .fileBoard, .aiChat:
                        break
                    }
                } else {
                    return .blockedByCycle(reason: cycleRejection.detailedMessage)
                }
            }
        }

        // Invariant S5: Always capture `pre_restore` snapshot BEFORE applying historical state!
        let preRestore = sealCardRevision(for: currentCard, kind: .preRestore)
        let preRestoreId = preRestore?.id ?? UUID()

        // Apply tracked fields while strictly preserving card.id, card.frame, card.zIndex, and card_local_overrides!
        let restoredCard = candidateSnapshot.applying(to: currentCard)
        mutateCard(currentCard.id) { card in
            card = restoredCard
        }
        // Restoring should not queue a redundant delayed auto-revision 2 minutes later.
        editingRevisionIdleTasks.removeValue(forKey: currentCard.id)?.cancel()
        editingCardDirtySinceMs.removeValue(forKey: currentCard.id)
        editingCardDirtyFields.removeValue(forKey: currentCard.id)
        dismissConflictBanner(for: currentCard.id)
        markDirtyAndCommitAsync(portable: true, local: false)
        editorReloadVersion += 1

        // Smart Trash Healing: only hit SQLite when there are actually missing referenced cards!
        var missingRefIds: [UUID] = []
        var seenRefIds = Set<UUID>()
        for targetId in restoredCard.allOutgoingReferencedCardIds where cardsById[targetId] == nil && seenRefIds.insert(targetId).inserted {
            missingRefIds.append(targetId)
        }
        let trashedRefs = missingRefIds.isEmpty
            ? []
            : persistence.fetchTrashItems(ids: missingRefIds).filter { $0.itemType == .card }

        // Flash 4-second Undo toast
        undoRestoreToastTask?.cancel()
        undoRestoreToast = (
            cardId: currentCard.id,
            message: "Restored version from \(Self.mediumDateTimeFormatter.string(from: revision.createdAt))",
            preRestoreRevisionId: preRestoreId
        )
        undoRestoreToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.undoRestoreToast = nil
        }

        return .restored(preRestoreRevisionId: preRestoreId, trashedReferencedCards: trashedRefs)
    }

    public func undoLastRevisionRestore() {
        guard let toast = undoRestoreToast else { return }
        undoRestoreToast = nil
        undoRestoreToastTask?.cancel()
        if let pending = pendingRevisions.last(where: { $0.id == toast.preRestoreRevisionId }) {
            _ = restoreRevision(pending)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let revisions = await self.persistence.fetchRevisionsAsync(for: toast.cardId, limit: 20)
            if let preRestore = revisions.first(where: { $0.id == toast.preRestoreRevisionId }) {
                _ = self.restoreRevision(preRestore)
            }
        }
    }

    @discardableResult
    public func duplicateRevisionAsNewCard(_ revision: CardRevisionRecord) -> Result<Card, PlanLimitReachedError> {
        switch tryCreateCard(ofType: revision.snapshot.cardType, openInEditor: false) {
        case .failure(let err):
            return .failure(err)
        case .success(let created):
            var copy = revision.snapshot.applying(to: created)
            let snapTitle = revision.snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.title = "\(snapTitle.isEmpty ? revision.snapshot.cardType.displayName : snapTitle) (Restored Copy)"
            mutateCard(created.id) { card in
                card = copy
            }
            openEditor(for: created.id, pushCurrentToBackStack: false)
            return .success(copy)
        }
    }

    // MARK: - 30-Day Trash & Workspace Activity

    internal func stageCardTrashAndPreDeleteRevision(for card: Card) {
        _ = sealCardRevision(for: card, kind: .preDelete)
        if let json = encodeJSONString(card) {
            pendingTrashItems.append(TrashItemRecord(
                id: card.id,
                itemType: .card,
                profileId: card.profileId,
                title: card.displayTitle,
                cardType: card.cardType,
                snapshotJSON: json,
                deletedByDevice: currentDeviceName
            ))
        }
        recordActivity(profileId: card.profileId, eventType: .cardDeleted, targetCardId: card.id, targetTitle: card.displayTitle)
    }

    internal func stageProfileTrashSnapshot(profile: Profile, zones: [SpatialZone] = [], cards: [Card]) {
        let bundle = TrashProfileBundle(profile: profile, zones: zones, cards: cards)
        if let json = encodeJSONString(bundle) {
            pendingTrashItems.append(TrashItemRecord(
                id: profile.id,
                itemType: .profile,
                profileId: profile.id,
                title: profile.name,
                cardType: nil,
                snapshotJSON: json,
                deletedByDevice: currentDeviceName
            ))
        }
    }

    internal func recordActivity(
        profileId: UUID,
        eventType: WorkspaceActivityEventType,
        targetCardId: UUID?,
        targetTitle: String
    ) {
        pendingActivities.append(WorkspaceActivityRecord(
            profileId: profileId,
            actorDeviceName: currentDeviceName,
            eventType: eventType,
            targetCardId: targetCardId,
            targetTitle: targetTitle
        ))
    }

    /// Restores a deleted card or workspace from 30-day Trash with its original UUID intact (1-click `@` reference healing!).
    @discardableResult
    public func restoreTrashItem(_ item: TrashItemRecord) -> Bool {
        let decoder = Self.compactDecoder
        switch item.itemType {
        case .card:
            if let violation = PlanCapacityPolicy.evaluate(
                hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                enforcePlanLimits: enforcePlanLimits,
                activeWorkspaces: profiles.count,
                activeCards: totalCardCount,
                addCards: 1
            ) {
                activePlanLimitPrompt = violation
                return false
            }
            guard let restored = try? decoder.decode(Card.self, from: Data(item.snapshotJSON.utf8)) else {
                return false
            }
            let targetProfileId = profiles.contains(where: { $0.id == restored.profileId }) ? restored.profileId : activeProfileId
            var finalCard = restored
            finalCard.profileId = targetProfileId
            finalCard.updatedAt = Date()

            cardsById[finalCard.id] = finalCard
            cardIdsByProfile[targetProfileId, default: []].insert(finalCard.id)
            cardSyncMeta[finalCard.id] = SyncEntityMeta(syncEnabled: isProfileSyncEnabled(targetProfileId), serverRev: 0)
            dirtyCardIds.insert(finalCard.id)
            deletedCardIds.remove(finalCard.id)
            pendingDeletedTrashIds.append(item.id)
            addBacklinks(from: finalCard)
            backlinkVersion += 1
            searchIndexByProfile.removeValue(forKey: targetProfileId)
            if targetProfileId == activeProfileId {
                rebuildActiveProfileCaches()
            }
            recordActivity(profileId: targetProfileId, eventType: .cardRestored, targetCardId: finalCard.id, targetTitle: finalCard.title)
            enqueueCardUpsertIfSynced(finalCard, changedFields: CardFieldGroup.allCases)
            markDirtyAndCommitAsync(portable: true, local: false)
            return true

        case .profile:
            guard let bundle = try? decoder.decode(TrashProfileBundle.self, from: Data(item.snapshotJSON.utf8)) else {
                return false
            }
            if let violation = PlanCapacityPolicy.evaluate(
                hasLocalPro: syncMetadata.entitlement.hasLocalPro,
                enforcePlanLimits: enforcePlanLimits,
                activeWorkspaces: profiles.count,
                activeCards: totalCardCount,
                addWorkspaces: 1,
                addCards: bundle.cards.count
            ) {
                activePlanLimitPrompt = violation
                return false
            }
            guard !profiles.contains(where: { $0.id == bundle.profile.id }) else { return false }
            var restoredProfile = bundle.profile
            let existingNames = Set(profiles.map { $0.name.lowercased() })
            if existingNames.contains(restoredProfile.name.lowercased()) {
                var candidate = "\(restoredProfile.name) (Restored)"
                var suffix = 2
                while existingNames.contains(candidate.lowercased()) {
                    candidate = "\(restoredProfile.name) (Restored \(suffix))"
                    suffix += 1
                }
                restoredProfile.name = candidate
            }
            restoredProfile.creationOrder = (profiles.map(\.creationOrder).max() ?? -1) + 1
            profiles.append(restoredProfile)
            invalidateProfileBindingCache()
            cardIdsByProfile[restoredProfile.id] = []
            zoneIdsByProfile[restoredProfile.id] = []
            profileSyncMeta[restoredProfile.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
            dirtyProfileIds.insert(restoredProfile.id)
            deletedProfileIds.remove(restoredProfile.id)
            enqueueWorkspaceUpsertIfSynced(restoredProfile, changedFields: ["name", "creationOrder", "masterListFrame", "appBindings", "themeSettings"])

            for zone in bundle.zones {
                zonesById[zone.id] = zone
                zoneIdsByProfile[restoredProfile.id, default: []].insert(zone.id)
                zoneSyncMeta[zone.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
                dirtyZoneIds.insert(zone.id)
                deletedZoneIds.remove(zone.id)
                enqueueZoneUpsertIfSynced(zone)
            }

            for card in bundle.cards {
                cardsById[card.id] = card
                cardIdsByProfile[restoredProfile.id, default: []].insert(card.id)
                cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
                dirtyCardIds.insert(card.id)
                deletedCardIds.remove(card.id)
                addBacklinks(from: card)
                enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
            }
            backlinkVersion += 1
            pendingDeletedTrashIds.append(item.id)
            markDirtyAndCommitAsync(portable: true, local: false)
            return true
        }
    }

    public func deleteTrashItemPermanently(_ item: TrashItemRecord) {
        pendingDeletedTrashIds.append(item.id)
        if canRunCloudSync {
            pendingOutboxRecords.append(SyncOutboxRecord(
                entityType: .trash,
                entityId: item.id.uuidString,
                operation: .delete,
                changedFields: ["deleted"],
                payloadJSON: "{}"
            ))
        }
        markDirtyAndCommitAsync(portable: true, local: false)
        if item.snapshotJSON.contains("imageAssetId") || item.snapshotJSON.contains("assetSha256") {
            pruneUnreferencedImageAssets()
        }
    }

    /// Permanently removes the displayed Trash items locally, enqueues cloud Trash purges when signed in,
    /// and prunes any newly orphaned label-image PNGs and Managed Vault assets off `@MainActor`.
    public func emptyWorkspaceTrash(items: [TrashItemRecord]) {
        guard !items.isEmpty else { return }
        var hadImageRef = false
        for item in items {
            pendingDeletedTrashIds.append(item.id)
            if item.snapshotJSON.contains("imageAssetId") || item.snapshotJSON.contains("assetSha256") {
                hadImageRef = true
            }
            if canRunCloudSync {
                pendingOutboxRecords.append(SyncOutboxRecord(
                    entityType: .trash,
                    entityId: item.id.uuidString,
                    operation: .delete,
                    changedFields: ["deleted"],
                    payloadJSON: "{}"
                ))
            }
        }
        markDirtyAndCommitAsync(portable: true, local: false)
        if hadImageRef {
            pruneUnreferencedImageAssets()
        }
    }

    // MARK: - Granular Sync ON/OFF & Option-B Dialog

    public func requestToggleCardSync(cardId: UUID, enabled: Bool) {
        guard let card = cardsById[cardId] else { return }
        if enabled {
            var meta = cardSyncMeta[cardId] ?? SyncEntityMeta()
            meta.syncEnabled = true
            cardSyncMeta[cardId] = meta
            dirtyCardIds.insert(cardId)
            enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
            markDirtyAndCommitAsync(portable: true, local: false)
            return
        }

        // Turning Sync OFF on a card that already synced to cloud -> present Option B dialog!
        let existingRev = cardSyncMeta[cardId]?.serverRev ?? 0
        if canRunCloudSync && existingRev > 0 {
            let parentTitles = directParents(of: cardId).map(\.parentCard.title)
            pendingSyncOffTarget = .card(cardId: cardId, title: card.title, referencingParentTitles: parentTitles)
        } else {
            var meta = cardSyncMeta[cardId] ?? SyncEntityMeta()
            meta.syncEnabled = false
            cardSyncMeta[cardId] = meta
            dirtyCardIds.insert(cardId)
            // Cancel any unpushed offline upsert so this Local-Only card never uploads on reconnect.
            pendingOutboxRecords.removeAll { $0.entityType == .card && $0.entityId == cardId.uuidString }
            pendingDeletedOutboxEntities.append((.card, cardId.uuidString))
            markDirtyAndCommitAsync(portable: true, local: false)
        }
    }

    public func requestToggleProfileSync(profileId: UUID, enabled: Bool) {
        guard let profile = profiles.first(where: { $0.id == profileId }) else { return }
        if enabled {
            var meta = profileSyncMeta[profileId] ?? SyncEntityMeta()
            meta.syncEnabled = true
            profileSyncMeta[profileId] = meta
            dirtyProfileIds.insert(profileId)
            enqueueWorkspaceUpsertIfSynced(profile, changedFields: ["name", "creationOrder", "masterListFrame", "appBindings", "themeSettings"])
            for zid in zoneIdsByProfile[profileId] ?? [] {
                if let zone = zonesById[zid] {
                    var zMeta = zoneSyncMeta[zid] ?? SyncEntityMeta()
                    zMeta.syncEnabled = true
                    zoneSyncMeta[zid] = zMeta
                    dirtyZoneIds.insert(zid)
                    enqueueZoneUpsertIfSynced(zone)
                }
            }
            for cid in cardIdsByProfile[profileId] ?? [] {
                if let card = cardsById[cid], isCardSyncEnabled(cid) {
                    enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
                }
            }
            markDirtyAndCommitAsync(portable: true, local: false)
            return
        }

        let existingRev = profileSyncMeta[profileId]?.serverRev ?? 0
        if canRunCloudSync && existingRev > 0 {
            pendingSyncOffTarget = .profile(profileId: profileId, name: profile.name, referencingParentTitles: [])
        } else {
            var meta = profileSyncMeta[profileId] ?? SyncEntityMeta()
            meta.syncEnabled = false
            profileSyncMeta[profileId] = meta
            dirtyProfileIds.insert(profileId)
            pendingOutboxRecords.removeAll { $0.entityType == .workspace && $0.entityId == profileId.uuidString }
            pendingDeletedOutboxEntities.append((.workspace, profileId.uuidString))
            for zid in zoneIdsByProfile[profileId] ?? [] {
                var zMeta = zoneSyncMeta[zid] ?? SyncEntityMeta()
                zMeta.syncEnabled = false
                zoneSyncMeta[zid] = zMeta
                dirtyZoneIds.insert(zid)
                pendingOutboxRecords.removeAll { $0.entityType == .zone && $0.entityId == zid.uuidString }
                pendingDeletedOutboxEntities.append((.zone, zid.uuidString))
            }
            for cid in cardIdsByProfile[profileId] ?? [] {
                pendingOutboxRecords.removeAll { $0.entityType == .card && $0.entityId == cid.uuidString }
                pendingDeletedOutboxEntities.append((.card, cid.uuidString))
            }
            markDirtyAndCommitAsync(portable: true, local: false)
        }
    }

    public func confirmSyncOffChoice(_ choice: SyncOffChoice) {
        guard let target = pendingSyncOffTarget else { return }
        pendingSyncOffTarget = nil

        switch target {
        case .card(let cardId, _, _):
            guard let card = cardsById[cardId] else { return }
            switch choice {
            case .keepCloudAndDuplicateLocal:
                let existingTitles = Set(cardsById.values.filter { $0.profileId == card.profileId }.map { $0.title.lowercased() })
                let localCopy = SyncConflictResolver.duplicateCardAsLocalOnly(card, existingTitlesLower: existingTitles)
                cardsById[localCopy.id] = localCopy
                cardIdsByProfile[localCopy.profileId, default: []].insert(localCopy.id)
                cardSyncMeta[localCopy.id] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyCardIds.insert(localCopy.id)
                addBacklinks(from: localCopy)
                backlinkVersion += 1
                searchIndexByProfile.removeValue(forKey: localCopy.profileId)
                if localCopy.profileId == activeProfileId { rebuildActiveProfileCaches() }
                markDirtyAndCommitAsync(portable: true, local: false)

            case .moveToLocalAndRemoveFromCloud:
                enqueueCardDeleteIfSynced(card: card)
                cardSyncMeta[cardId] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyCardIds.insert(cardId)
                markDirtyAndCommitAsync(portable: true, local: false)
            }

        case .profile(let profileId, _, _):
            guard let profile = profiles.first(where: { $0.id == profileId }) else { return }
            switch choice {
            case .keepCloudAndDuplicateLocal:
                let existingNames = Set(profiles.map { $0.name.lowercased() })
                let ownedZones = (zoneIdsByProfile[profileId] ?? []).compactMap { zonesById[$0] }
                let ownedCards = (cardIdsByProfile[profileId] ?? []).compactMap { cardsById[$0] }
                let nextOrder = (profiles.map(\.creationOrder).max() ?? -1) + 1
                let dup = SyncConflictResolver.duplicateProfileAsLocalOnly(
                    profile: profile,
                    zones: ownedZones,
                    cards: ownedCards,
                    nextCreationOrder: nextOrder,
                    existingProfileNamesLower: existingNames
                )
                profiles.append(dup.duplicatedProfile)
                cardIdsByProfile[dup.duplicatedProfile.id] = []
                zoneIdsByProfile[dup.duplicatedProfile.id] = []
                profileSyncMeta[dup.duplicatedProfile.id] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyProfileIds.insert(dup.duplicatedProfile.id)
                for zone in dup.duplicatedZones {
                    zonesById[zone.id] = zone
                    zoneIdsByProfile[dup.duplicatedProfile.id, default: []].insert(zone.id)
                    zoneSyncMeta[zone.id] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                    dirtyZoneIds.insert(zone.id)
                }
                for card in dup.duplicatedCards {
                    cardsById[card.id] = card
                    cardIdsByProfile[dup.duplicatedProfile.id, default: []].insert(card.id)
                    cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                    dirtyCardIds.insert(card.id)
                    addBacklinks(from: card)
                }
                backlinkVersion += 1
                switchProfile(to: dup.duplicatedProfile.id)
                markDirtyAndCommitAsync(portable: true, local: true)

            case .moveToLocalAndRemoveFromCloud:
                enqueueWorkspaceDeleteIfSynced(profileId: profileId)
                profileSyncMeta[profileId] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyProfileIds.insert(profileId)
                for zid in zoneIdsByProfile[profileId] ?? [] {
                    zoneSyncMeta[zid] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                    dirtyZoneIds.insert(zid)
                }
                for cid in cardIdsByProfile[profileId] ?? [] {
                    cardSyncMeta[cid] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                    dirtyCardIds.insert(cid)
                }
                markDirtyAndCommitAsync(portable: true, local: false)
            }
        }
    }

    // MARK: - Outbox Enqueue Helpers

    internal func enqueueWorkspaceUpsertIfSynced(_ profile: Profile, changedFields: [String]) {
        guard canRunCloudSync && isProfileSyncEnabled(profile.id) else { return }
        guard let payload = encodeJSONString(profile) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .workspace,
            entityId: profile.id.uuidString,
            operation: .upsert,
            changedFields: changedFields,
            payloadJSON: payload,
            baseRev: profileSyncMeta[profile.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueWorkspaceDeleteIfSynced(profileId: UUID) {
        guard canRunCloudSync && isProfileSyncEnabled(profileId) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .workspace,
            entityId: profileId.uuidString,
            operation: .delete,
            changedFields: ["deleted"],
            payloadJSON: "{}",
            baseRev: profileSyncMeta[profileId]?.serverRev ?? 0
        ))
    }

    internal func enqueueZoneUpsertIfSynced(_ zone: SpatialZone, changedFields: [String] = ["title", "zoneDescription", "tint", "appearance", "frame", "minimized"]) {
        guard canRunCloudSync && isProfileSyncEnabled(zone.profileId) else { return }
        guard let payload = encodeJSONString(zone) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .zone,
            entityId: zone.id.uuidString,
            operation: .upsert,
            changedFields: changedFields,
            payloadJSON: payload,
            baseRev: zoneSyncMeta[zone.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueZoneDeleteIfSynced(zone: SpatialZone) {
        guard canRunCloudSync && isProfileSyncEnabled(zone.profileId) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .zone,
            entityId: zone.id.uuidString,
            operation: .delete,
            changedFields: ["deleted"],
            payloadJSON: "{}",
            baseRev: zoneSyncMeta[zone.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueCardUpsertIfSynced(_ card: Card, changedFields: [CardFieldGroup]) {
        guard canRunCloudSync && isCardEffectivelySynced(card) else { return }
        // Emit canonical flat card wire payload (matching `backend/src/sync/pushHandler.ts`),
        // attaching optional `referenceHints` at top level when referencing a Local-Only card.
        let hints = SyncConflictResolver.crossBoundaryReferenceHints(
            for: card,
            cardsById: cardsById,
            cardSyncMeta: cardSyncMeta,
            originDeviceName: currentDeviceName
        )
        let payload: String?
        if hints.isEmpty {
            payload = encodeJSONString(card)
        } else {
            struct FlatCardWithHints: Encodable {
                let card: Card
                let referenceHints: [CrossBoundaryReferenceHint]
                private enum HintKey: String, CodingKey { case referenceHints }
                func encode(to encoder: Encoder) throws {
                    try card.encode(to: encoder)
                    var c = encoder.container(keyedBy: HintKey.self)
                    try c.encode(referenceHints, forKey: .referenceHints)
                }
            }
            payload = encodeJSONString(FlatCardWithHints(card: card, referenceHints: hints))
        }
        guard let payload else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .card,
            entityId: card.id.uuidString,
            operation: .upsert,
            changedFields: changedFields.map(\.rawValue),
            payloadJSON: payload,
            baseRev: cardSyncMeta[card.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueCardDeleteIfSynced(card: Card) {
        guard canRunCloudSync && isCardEffectivelySynced(card) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .card,
            entityId: card.id.uuidString,
            operation: .delete,
            changedFields: ["deleted"],
            payloadJSON: "{}",
            baseRev: cardSyncMeta[card.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueCustomThemeUpsertIfSignedIn(_ theme: CustomTheme) {
        guard canRunCloudSync else { return }
        guard let payload = encodeJSONString(theme) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .customTheme,
            entityId: theme.id,
            operation: .upsert,
            changedFields: ["payload"],
            payloadJSON: payload,
            baseRev: customThemeSyncMeta[theme.id]?.serverRev ?? 0
        ))
    }

    internal func enqueueCustomThemeDeleteIfSignedIn(themeId: String) {
        guard canRunCloudSync else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .customTheme,
            entityId: themeId,
            operation: .delete,
            changedFields: ["deleted"],
            payloadJSON: "{}",
            baseRev: customThemeSyncMeta[themeId]?.serverRev ?? 0
        ))
    }

    internal func enqueuePreferencesUpsertIfSynced() {
        guard canRunCloudSync else { return }
        let ergonomics = SyncedErgonomics(
            editorFrame: settings.editorFrame,
            recentCardTypes: settings.recentCardTypes
        )
        let activeAppearance = syncMetadata.syncActiveAppearance ? PortableSettings(from: settings) : nil
        let shortcutsByOS = syncMetadata.shortcutLocalOverride
            ? nil
            : ShortcutsByOS(macos: settings.shortcut, windows: preservedWindowsShortcut)
        var changedFields = ["ergonomics"]
        if activeAppearance != nil { changedFields.append("activeAppearance") }
        if shortcutsByOS != nil { changedFields.append("shortcutsByOS") }

        let payloadObj = PulledPreferencesDelta(
            ergonomics: ergonomics,
            activeAppearance: activeAppearance,
            shortcutsByOS: shortcutsByOS,
            serverRev: portableSettingsSyncMeta.serverRev
        )
        guard let payload = encodeJSONString(payloadObj) else { return }
        pendingOutboxRecords.append(SyncOutboxRecord(
            entityType: .preferences,
            entityId: "singleton",
            operation: .upsert,
            changedFields: changedFields,
            payloadJSON: payload,
            baseRev: portableSettingsSyncMeta.serverRev
        ))
    }

    // MARK: - SyncCoordinator State Transitions, Hydration & Remote Delta Application

    private func resolvedAccountUIState(user: AccountUserProfile, entitlement: EntitlementState) -> AccountUIState {
        if !user.emailVerified {
            return .verificationPending
        }
        if entitlement.hasCloudSync {
            return .activeCloudSync
        }
        if entitlement.hasLocalPro {
            return .localProOnly
        }
        return .freeOrLapsed
    }

    public func applyBootstrapResponse(_ me: AccountBootstrapResponse) {
        signedInUser = me.user
        linkedIdentities = me.identities
        syncQuota = me.quota
        syncMetadata.entitlement = me.entitlement
        dirtySyncMetaOnlyFlag = true
        if me.entitlement.hasLocalPro {
            activePlanLimitPrompt = nil
        }
        accountUIState = resolvedAccountUIState(user: me.user, entitlement: me.entitlement)
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func applyUpdatedEntitlement(_ entitlement: EntitlementState) {
        syncMetadata.entitlement = entitlement
        dirtySyncMetaOnlyFlag = true
        if entitlement.hasLocalPro {
            activePlanLimitPrompt = nil
        }
        if let user = signedInUser {
            accountUIState = resolvedAccountUIState(user: user, entitlement: entitlement)
        }
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func showBillingToast(_ message: String) {
        billingToastTask?.cancel()
        billingToastMessage = message
        billingToastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.billingToastMessage = nil
        }
    }

    public func bindOwnerUserId(_ userId: String) {
        guard syncMetadata.ownerUserId != userId else { return }
        syncMetadata.ownerUserId = userId
        dirtySyncMetaOnlyFlag = true
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    /// Generates a fresh stable device UUID (used on Account Switch or `DEVICE_ID_CONFLICT` so
    /// switching accounts on the same Mac never collides with the previous account's device row).
    public func rotateDeviceId() {
        syncMetadata.deviceId = UUID().uuidString
        dirtySyncMetaOnlyFlag = true
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    /// Clears both unflushed in-memory outbox queues and persisted SQLite `sync_outbox` atomically.
    private func clearAllPendingOutboxAndLocalCache() {
        pendingOutboxRecords.removeAll()
        pendingDeletedOutboxEntities.removeAll()
        persistence.clearAllOutbox()
    }

    /// Resets stale cloud `serverRev` and field timestamps across kept local entities so they can
    /// cleanly upload as fresh rows if linked to a new account later.
    private func resetAllEntitySyncRevisionsToZero() {
        for pid in profileSyncMeta.keys {
            profileSyncMeta[pid] = SyncEntityMeta(syncEnabled: profileSyncMeta[pid]?.syncEnabled ?? true, serverRev: 0)
        }
        for zid in zoneSyncMeta.keys {
            zoneSyncMeta[zid] = SyncEntityMeta(syncEnabled: zoneSyncMeta[zid]?.syncEnabled ?? true, serverRev: 0)
        }
        for cid in cardSyncMeta.keys {
            cardSyncMeta[cid] = SyncEntityMeta(syncEnabled: cardSyncMeta[cid]?.syncEnabled ?? true, serverRev: 0)
        }
        for tid in customThemeSyncMeta.keys {
            customThemeSyncMeta[tid] = SyncEntityMeta(syncEnabled: true, serverRev: 0)
        }
        portableSettingsSyncMeta = SyncEntityMeta(syncEnabled: true, serverRev: 0)
        needsFullPortableReplace = true
    }

    public func markSessionExpired(reason: String) {
        accountUIState = .sessionExpired
        accountErrorMessage = reason
        syncStatus = .attention("Sign in again to sync")
    }

    public func markEmailVerificationPending() {
        accountUIState = .verificationPending
        syncStatus = .attention("Verify your email to activate Cloud Sync")
    }

    public func markSyncPausedFreeOrLapsed() {
        let proPermanent = syncMetadata.entitlement.proUnlockedPermanently
        syncMetadata.entitlement = EntitlementState(
            tier: proPermanent ? .pro : .free,
            hasLocalPro: proPermanent,
            hasCloudSync: false,
            proUnlockedPermanently: proPermanent,
            source: syncMetadata.entitlement.source,
            status: .lapsed,
            billingInterval: syncMetadata.entitlement.billingInterval,
            cancelAtPeriodEnd: false,
            currentPeriodEnd: syncMetadata.entitlement.currentPeriodEnd,
            cloudArchiveUntil: syncMetadata.entitlement.cloudArchiveUntil
        )
        accountUIState = proPermanent ? .localProOnly : .freeOrLapsed
        dirtySyncMetaOnlyFlag = true
        syncStatus = .idle
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    public func clearSignedInSessionUIState(keepLocalData: Bool) {
        signedInUser = nil
        linkedIdentities = []
        signedInDevices = []
        accountUIState = .signedOut
        accountErrorMessage = nil
        syncStatus = .idle
        pendingFirstSignIn = nil
        hasPendingCheckoutInBrowser = false
        // Signing out clears cached Pro entitlement on this device while preserving all local workspaces and cards intact.
        syncMetadata.entitlement = EntitlementState()
        dirtySyncMetaOnlyFlag = true
        if !keepLocalData {
            resetWorkspaceToFreshLocal()
        }
        markDirtyAndCommitAsync(portable: !keepLocalData, local: true)
    }

    public func handleCompletedAccountDeletion(wipeLocalData: Bool) {
        clearAllPendingOutboxAndLocalCache()
        syncMetadata.deviceId = UUID().uuidString
        syncMetadata.ownerUserId = nil
        syncMetadata.syncCursor = 0
        syncMetadata.lastSyncedAtMs = nil
        syncMetadata.entitlement = EntitlementState()
        dirtySyncMetaOnlyFlag = true
        clearSignedInSessionUIState(keepLocalData: !wipeLocalData)
        if !wipeLocalData {
            resetAllEntitySyncRevisionsToZero()
        }
        markDirtyAndCommitAsync(portable: true, local: true)
    }

    @discardableResult
    public func resetLocalSyncCacheAndResync() async -> Bool {
        syncCoordinator.clearKnownAssetUploadCache()
        clearAllPendingOutboxAndLocalCache()
        resetCursorForFullPull(preserveLocalOnlyProfiles: true)
        await syncCoordinator.syncNow()
        switch syncStatus {
        case .synced, .idle:
            return true
        case .syncing, .offline, .attention:
            return false
        }
    }

    public func resetCursorForFullPull(preserveLocalOnlyProfiles: Bool) {
        syncMetadata.syncCursor = 0
        dirtySyncMetaOnlyFlag = true
        if !preserveLocalOnlyProfiles {
            resetWorkspaceToFreshLocal()
        }
        markDirtyAndCommitAsync(portable: !preserveLocalOnlyProfiles, local: true)
    }

    private func resetWorkspaceToFreshLocal() {
        cancelPendingCopy()
        terminalManager.terminateAllSessions()
        browserManager.closeAllSessions()
        aiTaskManager.terminateAll()
        aiQuickChatManager.terminateAll()
        macroEngine.stopAll()
        runtimeRegistry.clearAll()
        onUnpinAllCards?()
        for task in editingRevisionIdleTasks.values {
            task.cancel()
        }
        editingRevisionIdleTasks.removeAll()
        editingCardDirtySinceMs.removeAll()
        editingCardDirtyFields.removeAll()
        deferredRemoteCardUpdates.removeAll()
        latestRevisionCacheByCardId.removeAll()
        unreviewedConflictCardIds.removeAll()
        conflictDeviceNameByCardId.removeAll()
        crossBoundaryHintsByCardId.removeAll()
        searchIndexByProfile.removeAll(keepingCapacity: true)
        creationCounterByProfile.removeAll(keepingCapacity: true)
        clearTransientStateForOverview()

        let fresh = Profile(name: "Personal", creationOrder: 0, themeSettings: .defaultSettings())
        profiles = [fresh]
        zonesById = [:]
        cardsById = [:]
        draftsByCardId = [:]
        localCardOverrides = [:]
        settings.customThemes = []
        if !ThemeCatalog.allThemes.contains(where: { $0.id == settings.themeId }) {
            settings.themeId = ThemeCatalog.defaultThemeId
        }
        profileSyncMeta = [fresh.id: SyncEntityMeta(syncEnabled: true, serverRev: 0)]
        zoneSyncMeta = [:]
        cardSyncMeta = [:]
        customThemeSyncMeta = [:]
        portableSettingsSyncMeta = SyncEntityMeta(syncEnabled: true, serverRev: 0)
        activeProfileId = fresh.id
        settings.lastSelectedProfileId = fresh.id
        needsFullPortableReplace = true
        needsFullLocalReplace = true
        rebuildAllDerivedIndexes()
        rebuildActiveProfileCaches()
    }

    public func enqueueFullLocalWorkspaceForInitialUpload() {
        for profile in profiles where isProfileSyncEnabled(profile.id) {
            enqueueWorkspaceUpsertIfSynced(profile, changedFields: ["name", "creationOrder", "masterListFrame", "appBindings", "themeSettings"])
        }
        for zone in zonesById.values where isProfileSyncEnabled(zone.profileId) {
            enqueueZoneUpsertIfSynced(zone)
        }
        for card in cardsById.values where isCardEffectivelySynced(card) {
            enqueueCardUpsertIfSynced(card, changedFields: CardFieldGroup.allCases)
        }
        for theme in settings.customThemes {
            enqueueCustomThemeUpsertIfSignedIn(theme)
        }
        enqueuePreferencesUpsertIfSynced()
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    /// Resolves Scenario C (First Sign-In Merge modal) and starts syncing immediately.
    public func applyFirstSignInMergeChoice(_ choice: FirstSignInMergeChoice) async {
        guard let user = signedInUser else { return }
        accountErrorMessage = nil

        switch choice {
        case .mergeBoth:
            pendingFirstSignIn = nil
            bindOwnerUserId(user.id)
            // Disambiguate local profile & custom theme names to prevent collisions, then pull + push.
            for idx in profiles.indices {
                dirtyProfileIds.insert(profiles[idx].id)
            }
            syncMetadata.syncCursor = 0
            dirtySyncMetaOnlyFlag = true
            enqueueFullLocalWorkspaceForInitialUpload()
            markDirtyAndCommitAsync(portable: true, local: true)

        case .keepLocalAsLocalOnlyAndDownloadCloud:
            pendingFirstSignIn = nil
            bindOwnerUserId(user.id)
            for profile in profiles {
                profileSyncMeta[profile.id] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyProfileIds.insert(profile.id)
            }
            for zoneId in zonesById.keys {
                zoneSyncMeta[zoneId] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyZoneIds.insert(zoneId)
            }
            for cardId in cardsById.keys {
                cardSyncMeta[cardId] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                dirtyCardIds.insert(cardId)
            }
            syncMetadata.syncCursor = 0
            dirtySyncMetaOnlyFlag = true
            markDirtyAndCommitAsync(portable: true, local: true)

        case .replaceLocalWithCloud:
            let backupURL = persistence.baseDirectory.appendingPathComponent("summon.pre-sync.sqlite", isDirectory: false)
            let backupSucceeded = await persistence.writePreImportBackupAsync(to: backupURL)
            guard backupSucceeded else {
                accountErrorMessage = "Could not create safety backup at \(backupURL.lastPathComponent). Your local workspaces were left untouched."
                return
            }
            pendingFirstSignIn = nil
            bindOwnerUserId(user.id)
            clearAllPendingOutboxAndLocalCache()
            resetWorkspaceToFreshLocal()
            syncMetadata.syncCursor = 0
            markDirtyAndCommitAsync(portable: true, local: true)
        }

        await syncCoordinator.syncNow()
    }

    /// Resolves Scenario D (Account Switch modal — defaults to Start Clean with automatic safety backup).
    public func applyAccountSwitchChoice(_ choice: AccountSwitchChoice) async {
        guard let user = signedInUser else { return }
        accountErrorMessage = nil

        let backupURL = persistence.baseDirectory.appendingPathComponent("summon.prev-account.sqlite", isDirectory: false)
        let backupSucceeded = await persistence.writePreImportBackupAsync(to: backupURL)
        guard backupSucceeded else {
            accountErrorMessage = "Could not create safety backup at \(backupURL.lastPathComponent). Your previous account's local workspaces were left untouched."
            return
        }
        pendingFirstSignIn = nil
        clearAllPendingOutboxAndLocalCache()
        bindOwnerUserId(user.id)

        switch choice {
        case .startCleanForNewAccount:
            resetWorkspaceToFreshLocal()
            syncMetadata.syncCursor = 0
            markDirtyAndCommitAsync(portable: true, local: true)
        case .importAndMergeLocalWorkspaces:
            resetAllEntitySyncRevisionsToZero()
            syncMetadata.syncCursor = 0
            dirtySyncMetaOnlyFlag = true
            enqueueFullLocalWorkspaceForInitialUpload()
            markDirtyAndCommitAsync(portable: true, local: true)
        }

        await syncCoordinator.syncNow()
    }

    public func applyPushAcknowledgments(batch: [SyncOutboxRecord], results: [SyncPushResultItem]) {
        let byMutationId = Dictionary(uniqueKeysWithValues: batch.map { ($0.mutationId, $0) })
        var didMutate = false
        for item in results {
            guard let orig = byMutationId[item.mutationId] else { continue }
            switch orig.entityType {
            case .workspace:
                if let uuid = UUID(uuidString: orig.entityId) {
                    var meta = profileSyncMeta[uuid] ?? SyncEntityMeta()
                    meta.serverRev = item.serverRev
                    profileSyncMeta[uuid] = meta
                    dirtyProfileIds.insert(uuid)
                    didMutate = true
                }
            case .zone:
                if let uuid = UUID(uuidString: orig.entityId) {
                    var meta = zoneSyncMeta[uuid] ?? SyncEntityMeta()
                    meta.serverRev = item.serverRev
                    zoneSyncMeta[uuid] = meta
                    dirtyZoneIds.insert(uuid)
                    didMutate = true
                }
            case .card:
                if let uuid = UUID(uuidString: orig.entityId) {
                    var meta = cardSyncMeta[uuid] ?? SyncEntityMeta()
                    meta.serverRev = item.serverRev
                    cardSyncMeta[uuid] = meta
                    dirtyCardIds.insert(uuid)
                    didMutate = true
                    if item.status == .conflictBackupSaved {
                        unreviewedConflictCardIds.insert(uuid)
                    }
                }
            case .customTheme:
                var meta = customThemeSyncMeta[orig.entityId] ?? SyncEntityMeta()
                meta.serverRev = item.serverRev
                customThemeSyncMeta[orig.entityId] = meta
                dirtyCustomThemeIds.insert(orig.entityId)
                didMutate = true
            case .preferences:
                portableSettingsSyncMeta.serverRev = item.serverRev
                dirtyPortableSettingsFlag = true
                didMutate = true
            case .revision, .trash:
                break
            }
        }
        if didMutate {
            markDirtyAndCommitAsync(portable: true, local: false)
        }
    }

    /// Applies an incremental pull page from `GET /v1/sync/pull` cleanly on `@MainActor`, protecting
    /// open dirty card editors and preserving `local_only` cards if a synced workspace is deleted remotely.
    /// Returns SHA-256 asset IDs referenced by incoming cards that need lazy S3 download.
    @discardableResult
    public func applyRemotePullChanges(_ changes: SyncPullChanges, nextCursor: Int64) -> Set<String> {
        var missingAssetIds = Set<String>()
        var didMutatePortable = false

        // If this machine only holds the untouched default "Personal" placeholder (e.g. fresh install or
        // after "Replace with Cloud" / "Start Clean") and live cloud workspaces arrive, drop the placeholder
        // first so the user's real cloud workspaces keep their exact original names and active selection.
        let hasLiveIncomingWorkspaces = changes.workspaces.contains { $0.deletedAtMs == nil }
        var droppedPlaceholderActiveProfile = false
        if hasLiveIncomingWorkspaces && isUntouchedDefaultWorkspace {
            let placeholderId = profiles[0].id
            let incomingIds = Set(changes.workspaces.filter { $0.deletedAtMs == nil }.map(\.profile.id))
            if !incomingIds.contains(placeholderId) {
                profiles.removeAll()
                cardIdsByProfile.removeValue(forKey: placeholderId)
                profileSyncMeta.removeValue(forKey: placeholderId)
                deletedProfileIds.insert(placeholderId)
                droppedPlaceholderActiveProfile = true
                didMutatePortable = true
            }
        }

        // 1. Workspaces: apply live upserts BEFORE deletes so replacing the only workspace in one pull page
        //    never skips the delete due to `profiles.count > 1`.
        let orderedWorkspaces = changes.workspaces.filter { $0.deletedAtMs == nil }
            + changes.workspaces.filter { $0.deletedAtMs != nil }
        for wsDelta in orderedWorkspaces {
            let pid = wsDelta.profile.id
            if wsDelta.deletedAtMs != nil {
                let localOnlyCards = (cardIdsByProfile[pid] ?? []).filter { !isCardSyncEnabled($0) }
                if !localOnlyCards.isEmpty {
                    // Preserve local-only cards by converting workspace to Local Only and trashing only synced cards!
                    profileSyncMeta[pid] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                    dirtyProfileIds.insert(pid)
                    for zid in zoneIdsByProfile[pid] ?? [] {
                        zoneSyncMeta[zid] = SyncEntityMeta(syncEnabled: false, serverRev: 0)
                        dirtyZoneIds.insert(zid)
                    }
                    var removedSyncedIds = Set<UUID>()
                    for cid in (cardIdsByProfile[pid] ?? []) where isCardSyncEnabled(cid) {
                        if let syncedCard = cardsById.removeValue(forKey: cid) {
                            stageCardTrashAndPreDeleteRevision(for: syncedCard)
                            cardIdsByProfile[pid]?.remove(cid)
                            removeBacklinks(from: syncedCard)
                            backlinksByTarget.removeValue(forKey: cid)
                            if editingCardId == cid { editingCardId = nil }
                            removedSyncedIds.insert(cid)
                            deletedCardIds.insert(cid)
                        }
                    }
                    cleanupRemovedCards(removedSyncedIds)
                    searchIndexByProfile.removeValue(forKey: pid)
                    errorBanner = "Workspace “\(wsDelta.profile.name)” was deleted on another computer. Kept it local because it contains Local Only cards."
                    didMutatePortable = true
                } else if profiles.count > 1, let idx = profiles.firstIndex(where: { $0.id == pid }) {
                    let removedProfile = profiles.remove(at: idx)
                    let removedZones = (zoneIdsByProfile.removeValue(forKey: pid) ?? []).compactMap { zid -> SpatialZone? in
                        zoneSyncMeta.removeValue(forKey: zid)
                        dirtyZoneIds.remove(zid)
                        deletedZoneIds.insert(zid)
                        if editingZoneId == zid { editingZoneId = nil }
                        return zonesById.removeValue(forKey: zid)
                    }
                    let removedCards = (cardIdsByProfile.removeValue(forKey: pid) ?? []).compactMap { cardsById.removeValue(forKey: $0) }
                    for removedCard in removedCards {
                        removeBacklinks(from: removedCard)
                        backlinksByTarget.removeValue(forKey: removedCard.id)
                        if editingCardId == removedCard.id { editingCardId = nil }
                    }
                    cleanupRemovedCards(Set(removedCards.map(\.id)))
                    searchIndexByProfile.removeValue(forKey: pid)
                    stageProfileTrashSnapshot(profile: removedProfile, zones: removedZones, cards: removedCards)
                    deletedProfileIds.insert(pid)
                    invalidateProfileBindingCache()
                    if activeProfileId == pid, let oldest = profiles.sorted(by: { $0.creationOrder < $1.creationOrder }).first {
                        activeProfileId = oldest.id
                        settings.lastSelectedProfileId = oldest.id
                    }
                    didMutatePortable = true
                }
            } else {
                var incomingProfile = wsDelta.profile
                if let idx = profiles.firstIndex(where: { $0.id == pid }) {
                    if incomingProfile.themeSettings == nil {
                        incomingProfile.themeSettings = profiles[idx].themeSettings ?? ProfileThemeSettings(from: settings)
                    }
                    profiles[idx] = incomingProfile
                } else {
                    if incomingProfile.themeSettings == nil {
                        incomingProfile.themeSettings = .defaultSettings()
                    }
                    // Disambiguate colliding workspace names cleanly during Scenario C merge.
                    let existingNamesLower = Set(profiles.map { $0.name.lowercased() })
                    if existingNamesLower.contains(incomingProfile.name.lowercased()) {
                        var candidate = "\(incomingProfile.name) (Cloud)"
                        var suffix = 2
                        while existingNamesLower.contains(candidate.lowercased()) {
                            candidate = "\(incomingProfile.name) (Cloud \(suffix))"
                            suffix += 1
                        }
                        incomingProfile.name = candidate
                    }
                    profiles.append(incomingProfile)
                    cardIdsByProfile[pid] = []
                }
                profileSyncMeta[pid] = SyncEntityMeta(syncEnabled: true, serverRev: wsDelta.serverRev, fieldTimestampsMs: wsDelta.fieldTimestamps)
                dirtyProfileIds.insert(pid)
                invalidateProfileBindingCache()
                didMutatePortable = true
            }
        }

        if droppedPlaceholderActiveProfile, let firstLive = profiles.sorted(by: { $0.creationOrder < $1.creationOrder }).first {
            activeProfileId = firstLive.id
            settings.lastSelectedProfileId = firstLive.id
            dirtyLocalDeviceStateFlag = true
        }

        // 1B. Spatial Zones
        for zoneDelta in changes.zones {
            let zone = zoneDelta.zone
            if zoneDelta.deletedAtMs != nil {
                if let existing = zonesById.removeValue(forKey: zone.id) {
                    zoneIdsByProfile[existing.profileId]?.remove(zone.id)
                    zoneSyncMeta.removeValue(forKey: zone.id)
                    dirtyZoneIds.remove(zone.id)
                    deletedZoneIds.insert(zone.id)
                    if editingZoneId == zone.id { editingZoneId = nil }
                    didMutatePortable = true
                }
                continue
            }
            guard cardIdsByProfile[zone.profileId] != nil else { continue }
            if let prev = zonesById[zone.id], prev.profileId != zone.profileId {
                zoneIdsByProfile[prev.profileId]?.remove(zone.id)
            }
            zonesById[zone.id] = zone
            zoneIdsByProfile[zone.profileId, default: []].insert(zone.id)
            zoneSyncMeta[zone.id] = SyncEntityMeta(syncEnabled: true, serverRev: zoneDelta.serverRev, fieldTimestampsMs: zoneDelta.fieldTimestamps)
            dirtyZoneIds.insert(zone.id)
            deletedZoneIds.remove(zone.id)
            didMutatePortable = true
        }

        // 2. Cards (with open-editor live cursor protection!)
        for cardDelta in changes.cards {
            let card = cardDelta.card
            missingAssetIds.formUnion(CardBehaviorRegistry.referencedAssetIds(in: card))

            if cardDelta.deletedAtMs != nil {
                crossBoundaryHintsByCardId.removeValue(forKey: card.id)
                if let existing = cardsById.removeValue(forKey: card.id) {
                    cardIdsByProfile[existing.profileId]?.remove(card.id)
                    removeBacklinks(from: existing)
                    backlinksByTarget.removeValue(forKey: card.id)
                    cleanupRemovedCards([card.id])
                    if draftsByCardId.removeValue(forKey: card.id) != nil { deletedDraftCardIds.insert(card.id) }
                    if localCardOverrides.removeValue(forKey: card.id) != nil { deletedOverrideCardIds.insert(card.id) }
                    if editingCardId == card.id {
                        editingCardId = nil
                        editingCardDirtySinceMs.removeValue(forKey: card.id)
                        editingCardDirtyFields.removeValue(forKey: card.id)
                    }
                    searchIndexByProfile.removeValue(forKey: existing.profileId)
                    deletedCardIds.insert(card.id)
                    didMutatePortable = true
                }
                continue
            }

            // Guard against FK constraint failures if a card references a workspace not present locally.
            guard cardIdsByProfile[card.profileId] != nil else { continue }

            if let hints = cardDelta.referenceHints, !hints.isEmpty {
                crossBoundaryHintsByCardId[card.id] = hints
            } else {
                crossBoundaryHintsByCardId.removeValue(forKey: card.id)
            }

            // Open-Editor Live Protection: never yank the cursor out from under unsaved edits!
            if editingCardId == card.id && editingCardDirtySinceMs[card.id] != nil {
                deferredRemoteCardUpdates[card.id] = cardDelta
                continue
            }

            if let prev = cardsById[card.id] {
                removeBacklinks(from: prev)
                if prev.profileId != card.profileId {
                    cardIdsByProfile[prev.profileId]?.remove(card.id)
                    searchIndexByProfile.removeValue(forKey: prev.profileId)
                }
            }
            cardsById[card.id] = card
            cardIdsByProfile[card.profileId, default: []].insert(card.id)
            cardSyncMeta[card.id] = SyncEntityMeta(syncEnabled: true, serverRev: cardDelta.serverRev, fieldTimestampsMs: cardDelta.fieldTimestamps)
            addBacklinks(from: card)
            dirtyCardIds.insert(card.id)
            deletedCardIds.remove(card.id)
            searchIndexByProfile.removeValue(forKey: card.profileId)
            if editingCardId == card.id {
                editorReloadVersion += 1
            }
            didMutatePortable = true
        }

        // 3. Custom Themes ("My Themes" — always synced)
        for themeDelta in changes.customThemes {
            if themeDelta.deletedAtMs != nil {
                let removed = settings.customThemes.first(where: { $0.id == themeDelta.theme.id })
                settings.customThemes.removeAll { $0.id == themeDelta.theme.id }
                deletedCustomThemeIds.insert(themeDelta.theme.id)
                let fallbackBaseId = ThemeCatalog.theme(id: removed?.baseThemeId).id
                for idx in profiles.indices {
                    let current = profiles[idx].themeSettings ?? ProfileThemeSettings(from: settings)
                    if current.themeId == themeDelta.theme.id {
                        profiles[idx].themeSettings = ProfileThemeSettings.forBuiltInTheme(
                            id: fallbackBaseId,
                            backdropBlurStyle: current.backdropBlurStyle,
                            backdropBlurIntensity: current.backdropBlurIntensity,
                            backdropTintLight: current.backdropTintLight,
                            backdropTintDark: current.backdropTintDark
                        )
                        dirtyProfileIds.insert(profiles[idx].id)
                    }
                }
                if settings.themeId == themeDelta.theme.id {
                    settings.themeId = fallbackBaseId
                    dirtyPortableSettingsFlag = true
                }
                for cid in Array(cardsById.keys) {
                    if var card = cardsById[cid],
                       card.appearance?.source == .theme,
                       card.appearance?.themeId == themeDelta.theme.id {
                        card.appearance = .theme(fallbackBaseId)
                        card.updatedAt = Date()
                        cardsById[cid] = card
                        dirtyCardIds.insert(cid)
                    }
                }
                for zid in Array(zonesById.keys) {
                    if var zone = zonesById[zid],
                       zone.appearance?.source == .theme,
                       zone.appearance?.themeId == themeDelta.theme.id {
                        zone.appearance = .theme(fallbackBaseId)
                        zone.updatedAt = Date()
                        zonesById[zid] = zone
                        dirtyZoneIds.insert(zid)
                    }
                }
                didMutatePortable = true
            } else {
                if let idx = settings.customThemes.firstIndex(where: { $0.id == themeDelta.theme.id }) {
                    settings.customThemes[idx] = themeDelta.theme
                } else {
                    settings.customThemes.append(themeDelta.theme)
                }
                let refreshed = ProfileThemeSettings(from: themeDelta.theme)
                for idx in profiles.indices {
                    let current = profiles[idx].themeSettings ?? ProfileThemeSettings(from: settings)
                    if current.themeId == themeDelta.theme.id && !current.hasUnsavedThemeEdits {
                        profiles[idx].themeSettings = refreshed
                        dirtyProfileIds.insert(profiles[idx].id)
                    }
                }
                customThemeSyncMeta[themeDelta.theme.id] = SyncEntityMeta(syncEnabled: true, serverRev: themeDelta.serverRev)
                dirtyCustomThemeIds.insert(themeDelta.theme.id)
                didMutatePortable = true
            }
        }

        // 4. Preferences (always-synced ergonomics + opt-in active appearance + per-OS shortcuts)
        if let pref = changes.preferences {
            if let erg = pref.ergonomics {
                if let editorFrame = erg.editorFrame {
                    settings.editorFrame = editorFrame
                }
                if let recents = erg.recentCardTypes, !recents.isEmpty {
                    settings.recentCardTypes = recents
                }
            }
            if syncMetadata.syncActiveAppearance, let remoteSettings = pref.activeAppearance {
                settings.appearancePreference = remoteSettings.appearancePreference
                settings.readingTextScale = remoteSettings.readingTextScale
                onAppearanceChanged?(settings.appearancePreference)
            }
            if !syncMetadata.shortcutLocalOverride, let remoteMacShortcut = pref.shortcutsByOS?.macos {
                if settings.shortcut != remoteMacShortcut {
                    settings.shortcut = remoteMacShortcut
                    onShortcutChanged?(remoteMacShortcut)
                }
            }
            if let remoteWinShortcut = pref.shortcutsByOS?.windows {
                preservedWindowsShortcut = remoteWinShortcut
            }
            portableSettingsSyncMeta.serverRev = pref.serverRev
            dirtyPortableSettingsFlag = true
            didMutatePortable = true
        }

        // 5. Conflict backups & pinned Named Versions streamed in pull
        for revision in changes.revisions {
            pendingRevisions.append(revision)
            latestRevisionCacheByCardId.removeValue(forKey: revision.cardId)
            if revision.revisionKind == .conflictBackup && !revision.conflictDismissed {
                unreviewedConflictCardIds.insert(revision.cardId)
                conflictDeviceNameByCardId[revision.cardId] = revision.actorDeviceName
            }
            didMutatePortable = true
        }

        // 6. Trash items & purged Trash tombstones (permanent delete or remote restore)
        for trash in changes.trash {
            pendingTrashItems.append(trash)
            didMutatePortable = true
        }
        for purgedId in changes.purgedTrashIds {
            pendingDeletedTrashIds.append(purgedId)
            didMutatePortable = true
        }

        syncMetadata.syncCursor = max(syncMetadata.syncCursor, nextCursor)
        dirtySyncMetaOnlyFlag = true

        if didMutatePortable {
            backlinkVersion += 1
            rebuildActiveProfileCaches()
        }
        markDirtyAndCommitAsync(portable: didMutatePortable, local: true)
        return missingAssetIds
    }

    internal func applyDeferredRemoteUpdateIfAny(for cardId: UUID) {
        let localEditedFields = Array(editingCardDirtyFields.removeValue(forKey: cardId) ?? [])
        guard let deferred = deferredRemoteCardUpdates.removeValue(forKey: cardId),
              let localCard = cardsById[cardId] else {
            return
        }
        let prevMeta = cardSyncMeta[cardId] ?? SyncEntityMeta()
        let changedFields = localEditedFields.isEmpty ? CardFieldGroup.allCases : localEditedFields
        let outcome = SyncConflictResolver.mergeCard(
            server: CardMergeInput(
                card: deferred.card,
                serverRev: deferred.serverRev,
                fieldTimestampsMs: deferred.fieldTimestamps
            ),
            incoming: IncomingCardMutation(
                baseRev: prevMeta.serverRev,
                clientTimestampMs: SummonSQLiteStore.nowMs(),
                actorDeviceId: syncMetadata.deviceId,
                actorDeviceName: currentDeviceName,
                changedFields: changedFields,
                incomingCard: localCard
            )
        )
        removeBacklinks(from: localCard)
        cardsById[cardId] = outcome.winningCard
        addBacklinks(from: outcome.winningCard)
        backlinkVersion += 1
        searchIndexByProfile.removeValue(forKey: outcome.winningCard.profileId)
        cardSyncMeta[cardId] = SyncEntityMeta(
            syncEnabled: prevMeta.syncEnabled,
            serverRev: deferred.serverRev,
            fieldTimestampsMs: outcome.updatedFieldTimestampsMs
        )
        if let backup = outcome.conflictBackup {
            pendingRevisions.append(backup)
            unreviewedConflictCardIds.insert(cardId)
            conflictDeviceNameByCardId[cardId] = backup.actorDeviceName
        }
        dirtyCardIds.insert(cardId)
        enqueueCardUpsertIfSynced(outcome.winningCard, changedFields: changedFields)
        rebuildActiveProfileCaches()
        markDirtyAndCommitAsync(portable: true, local: false)
    }

    public func recordSuccessfulSyncTimestamp(_ date: Date) {
        syncMetadata.lastSyncedAtMs = SummonSQLiteStore.ms(from: date)
        dirtySyncMetaOnlyFlag = true
        markDirtyAndCommitAsync(portable: false, local: true)
    }

    private func encodeJSONString<T: Encodable>(_ value: T) -> String? {
        guard let data = try? Self.compactEncoder.encode(value) else {
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }
}
