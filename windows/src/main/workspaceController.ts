// Main-Process Single Semantic Mutation Owner (1:1 mirror of macOS CanvasStore.swift).
// Owns authoritative portable + local state backed by unified `summon.sqlite` WAL (`SummonSqliteStore`)
// (with legacy `StorePersistence` JSON compatibility for migration & isolated tests),
// Version History, 30-day Soft-Delete Trash, Activity Log, Sync Outbox, compact delta broadcasts,
// and atomic 3-mode `.summon.json` import commits.

import os from 'node:os';
import { ActiveCardRuntimeRegistry } from '../shared/activeCardRuntimeRegistry';
import { buildWindowsExeProfileIndex } from '../shared/crossPlatformAppCatalog';
import {
  defaultPayloadForCardType,
  getCardTypeDescriptor,
  getOutgoingReferencedCardIds,
  getReferencedAssetIds,
  remapCardReferences,
  stripReferencesToCard,
} from '../shared/cardBehaviorRegistry';
import { defaultMasterListFrame, nextNewCardFrame } from '../shared/geometryAdapter';
import {
  HotkeyRegistrationStatus,
  StoreHealthState,
  WorkspaceBootstrapState,
  WorkspaceDeltaEvent,
  WorkspaceMutation,
  WorkspaceMutationResult,
} from '../shared/ipcContract';
import { getSpatialZoneMemberCardIds } from '../shared/launcherAndMacro';
import {
  formatRejectionDetailed,
  validateOutgoingCardReferences,
  validateSegments,
} from '../shared/referenceGraph';
import {
  ALL_CARD_FIELD_GROUPS,
  CardFieldGroup,
  CardRevisionRecord,
  SyncEntityType,
  SyncMutationOperation,
  WorkspaceActivityRecord,
  WorkspaceFieldGroup,
} from '../shared/syncConflictResolver';
import { normalizeForStorage } from '../shared/terminalPathNormalizer';
import {
  ALL_CARD_TYPES,
  AppBindingRule,
  CURRENT_SCHEMA_VERSION,
  Card,
  CardDraft,
  CardType,
  CustomTheme,
  FileBoardPayload,
  ImportCommitResult,
  ImportOptions,
  LocalDeviceSettings,
  PortableSettings,
  PortableStoreSnapshot,
  Profile,
  ProfileThemeSettings,
  SpatialZone,
  ValidatedImportPayload,
  clampNumber,
  createDefaultProfileThemeSettings,
  decodeCard,
  decodeProfile,
  decodeSpatialZone,
  formatIso8601UtcSeconds,
  isCardLocalOverrideEmpty,
  isValidAssetId,
  newUpperUUID,
  normalizeSegments,
  profileThemeSettingsFromCustomTheme,
  profileThemeSettingsFromPortable,
  resolveProfileThemeSettings,
} from '../shared/types';
import { PRESET_THEME_DEFAULT, getCardColorPreset, normalizeHex } from '../shared/colorPalette';
import { DEFAULT_THEME_ID, defaultRunningGlowHexForTheme } from '../shared/themes';
import {
  evaluatePlanCapacity,
  formatPlanLimitError,
  shouldReplaceEmptySingleWorkspace,
} from '../shared/planCapacityPolicy';
import { ImageAssetStore } from './persistence/imageAssetStore';
import { StorePersistence } from './persistence/storePersistence';
import {
  WorkspaceExchangeError,
  stageEmbeddedImages,
  stageEmbeddedVaultAssets,
} from './persistence/workspaceExchange';
import { SummonSqliteStore } from './sync/sqliteStore';

const TRASH_RETENTION_MS = 30 * 86_400_000;
const ZONE_SYNC_FIELD_GROUPS = ['title', 'zoneDescription', 'tint', 'appearance', 'frame', 'minimized'] as const;

function computeChangedZoneFieldGroups(prev: SpatialZone | undefined, next: SpatialZone): string[] {
  if (!prev) return [...ZONE_SYNC_FIELD_GROUPS];
  const changed: string[] = [];
  if (prev.title !== next.title) changed.push('title');
  if ((prev.zoneDescription ?? '') !== (next.zoneDescription ?? '')) changed.push('zoneDescription');
  if (prev.tint !== next.tint) changed.push('tint');
  if (
    (prev.surfaceStyle ?? 'frosted_blur') !== (next.surfaceStyle ?? 'frosted_blur') ||
    (prev.backgroundColorHex ?? null) !== (next.backgroundColorHex ?? null) ||
    (prev.foregroundColorHex ?? null) !== (next.foregroundColorHex ?? null) ||
    (prev.darkBackgroundColorHex ?? null) !== (next.darkBackgroundColorHex ?? null) ||
    (prev.darkForegroundColorHex ?? null) !== (next.darkForegroundColorHex ?? null) ||
    (prev.colorPresetId ?? null) !== (next.colorPresetId ?? null) ||
    JSON.stringify(prev.appearance ?? null) !== JSON.stringify(next.appearance ?? null)
  ) {
    changed.push('appearance');
  }
  if (
    prev.zIndex !== next.zIndex ||
    JSON.stringify(prev.expandedFrame) !== JSON.stringify(next.expandedFrame) ||
    JSON.stringify(prev.collapsedFrame) !== JSON.stringify(next.collapsedFrame)
  ) {
    changed.push('frame');
  }
  if (
    prev.isMinimized !== next.isMinimized ||
    JSON.stringify(prev.minimizedCardIds ?? []) !== JSON.stringify(next.minimizedCardIds ?? [])
  ) {
    changed.push('minimized');
  }
  return changed.length > 0 ? changed : [...ZONE_SYNC_FIELD_GROUPS];
}

export type DeltaListener = (delta: WorkspaceDeltaEvent) => void;
export type HealthListener = (health: StoreHealthState) => void;

export interface WorkspaceControllerHooks {
  /** Unified SQLite WAL store (`summon.sqlite`). When supplied, all workspace mutations persist directly to SQLite. */
  sqliteStore?: SummonSqliteStore;
  /** Enforces Summon Free 1-workspace / 15-card creation/import/restore caps when `!hasLocalPro()` (default false for tests, true in packaged releases). */
  enforcePlanLimits?: boolean;
  hasLocalPro?: () => boolean;
  hasCloudSync?: () => boolean;
  isSyncOutboxEnabled?: () => boolean;
  onTerminateTerminal?: (cardId: string) => void;
  onCloseBrowser?: (cardId: string) => void;
  onStopAITask?: (cardId: string) => void;
  onUnpinCard?: (cardId: string) => void;
  onTerminateAllSessions?: () => void;
  onLocalSettingsSideEffects?: (local: LocalDeviceSettings, prev: LocalDeviceSettings) => void;
}

export class WorkspaceController {
  public readonly persistence: StorePersistence;
  public readonly sqlite: SummonSqliteStore | null;
  public readonly imageStore: ImageAssetStore;
  public readonly runtimeRegistry = new ActiveCardRuntimeRegistry();

  private profiles: Profile[] = [];
  private zonesById: Record<string, SpatialZone> = {};
  private cardsById: Record<string, Card> = {};
  private portableSettings!: PortableSettings;
  private localSettings!: LocalDeviceSettings;
  private activeProfileId = '';
  private health: StoreHealthState;
  private portableUnknownFields?: Record<string, unknown>;

  // O(1) derived workspace indexes kept in sync with `cardsById`
  private readonly maxZByProfile = new Map<string, number>();
  private readonly cardCountByProfile = new Map<string, number>();
  private readonly cardIdsByProfile = new Map<string, Set<string>>();
  private readonly backlinksByTarget = new Map<string, Map<string, number>>();
  private totalCardCount = 0;

  private readonly deltaListeners = new Set<DeltaListener>();
  private readonly healthListeners = new Set<HealthListener>();
  private readonly hooks: WorkspaceControllerHooks;

  private systemColorScheme: 'light' | 'dark' = 'dark';
  private reducedMotion = false;
  private highContrast = false;
  private reduceTransparency = false;
  private hotkeyStatus: HotkeyRegistrationStatus = {
    accelerator: 'Control+Space',
    registered: false,
    conflictMessage: null,
    suggestedAlternates: ['Alt+Space', 'Control+Shift+Space', 'Control+Alt+S'],
  };
  private pendingExternalImport: ValidatedImportPayload | null = null;

  constructor(
    persistence: StorePersistence,
    imageStore: ImageAssetStore,
    hooks: WorkspaceControllerHooks = {}
  ) {
    this.persistence = persistence;
    this.sqlite = hooks.sqliteStore ?? null;
    this.imageStore = imageStore;
    this.hooks = hooks;

    if (this.sqlite) {
      this.sqlite.importLegacyJsonIfEmpty();
      const loaded = this.sqlite.loadWorkspace();
      this.portableSettings = loaded.portable.settings;
      this.profiles = this.materializeMissingProfileThemes(
        loaded.portable.profiles.sort((a, b) => a.creationOrder - b.creationOrder)
      );
      this.zonesById = {};
      for (const z of loaded.portable.zones ?? []) {
        this.zonesById[z.id] = z;
      }
      this.cardsById = {};
      for (const c of loaded.portable.cards) {
        this.cardsById[c.id] = c;
      }
      this.rebuildIndexes();
      this.portableUnknownFields = loaded.portable._unknownFields;
      this.localSettings = loaded.local;

      this.activeProfileId = this.resolveInitialActiveProfileId();
      if (this.localSettings.lastSelectedProfileId !== this.activeProfileId) {
        this.localSettings = { ...this.localSettings, lastSelectedProfileId: this.activeProfileId };
        this.sqlite.saveLocalDeviceSettingsRow(this.localSettings);
      }

      this.health = {
        status: this.sqlite.recoveredFromCorruption ? 'recoveredFromBackup' : 'healthy',
        message: this.sqlite.recoveredFromCorruption
          ? 'Corrupted local database was quarantined and a clean workspace was initialized.'
          : null,
        storagePath: this.sqlite.baseDirectory,
      };
    } else {
      const loaded = persistence.loadAll();
      this.portableSettings = loaded.portable.settings;
      this.profiles = this.materializeMissingProfileThemes(
        loaded.portable.profiles.sort((a, b) => a.creationOrder - b.creationOrder)
      );
      this.zonesById = {};
      for (const z of loaded.portable.zones ?? []) {
        this.zonesById[z.id] = z;
      }
      this.cardsById = {};
      for (const c of loaded.portable.cards) {
        this.cardsById[c.id] = c;
      }
      this.rebuildIndexes();
      this.portableUnknownFields = loaded.portable._unknownFields;
      this.localSettings = loaded.local;

      this.activeProfileId = this.resolveInitialActiveProfileId();
      if (this.localSettings.lastSelectedProfileId !== this.activeProfileId) {
        this.localSettings = { ...this.localSettings, lastSelectedProfileId: this.activeProfileId };
        this.markDirty({ local: true });
      }

      this.health = {
        status:
          loaded.status === 'recoveredFromBackup' || loaded.status === 'resetDueToCorruption'
            ? 'recoveredFromBackup'
            : 'healthy',
        message: loaded.notice,
        storagePath: persistence.baseDirectory,
      };
    }
  }

  // MARK: - Subscriptions & Runtime Metadata

  public subscribeDelta(listener: DeltaListener): () => void {
    this.deltaListeners.add(listener);
    return () => this.deltaListeners.delete(listener);
  }

  public subscribeHealth(listener: HealthListener): () => void {
    this.healthListeners.add(listener);
    return () => this.healthListeners.delete(listener);
  }

  public updateSystemAppearance(opts: {
    colorScheme: 'light' | 'dark';
    reducedMotion: boolean;
    highContrast: boolean;
    reduceTransparency?: boolean;
  }): void {
    this.systemColorScheme = opts.colorScheme;
    this.reducedMotion = opts.reducedMotion;
    this.highContrast = opts.highContrast;
    if (opts.reduceTransparency !== undefined) {
      this.reduceTransparency = opts.reduceTransparency;
    }
  }

  public setHotkeyStatus(status: HotkeyRegistrationStatus): void {
    this.hotkeyStatus = status;
  }

  public setPendingExternalImport(payload: ValidatedImportPayload | null): void {
    this.pendingExternalImport = payload;
  }

  public reportSaveError(message: string): void {
    this.health = {
      status: 'saveError',
      message,
      storagePath: this.persistence.baseDirectory,
    };
    for (const listener of this.healthListeners) listener(this.health);
  }

  // MARK: - Read Accessors

  public getBootstrapState(): WorkspaceBootstrapState {
    const pendingImport = this.pendingExternalImport;
    this.pendingExternalImport = null;
    return {
      profiles: [...this.profiles],
      zones: Object.values(this.zonesById),
      cards: Object.values(this.cardsById),
      settings: this.portableSettings,
      local: this.localSettings,
      activeProfileId: this.activeProfileId,
      health: this.health,
      systemColorScheme: this.systemColorScheme,
      reducedMotion: this.reducedMotion,
      highContrast: this.highContrast,
      reduceTransparency: this.reduceTransparency,
      hotkeyStatus: this.hotkeyStatus,
      ...(pendingImport ? { pendingExternalImport: pendingImport } : {}),
    };
  }

  public getProfiles(): readonly Profile[] {
    return this.profiles;
  }

  public getZonesById(): Readonly<Record<string, SpatialZone>> {
    return this.zonesById;
  }

  public getZonesForProfile(profileId: string): SpatialZone[] {
    return Object.values(this.zonesById)
      .filter((z) => z.profileId === profileId)
      .sort((a, b) => a.zIndex - b.zIndex);
  }

  public getCardsById(): Readonly<Record<string, Card>> {
    return this.cardsById;
  }

  public getCard(cardId: string): Card | undefined {
    return this.cardsById[cardId];
  }

  public getPortableSettings(): PortableSettings {
    return this.portableSettings;
  }

  public getLocalSettings(): LocalDeviceSettings {
    return this.localSettings;
  }

  public getActiveProfileId(): string {
    return this.activeProfileId;
  }

  /** Pre-paint App-Aware Auto-Profile Switching (`EXP08a`) on Windows (`< 0.2 ms`). */
  public applyAutoProfileSwitchIfNeeded(
    exeName: string | null,
    isProfileLocked = false
  ): { switched: boolean; autoSwitchedAppName: string | null } {
    if (!this.localSettings.autoSwitchProfiles || isProfileLocked || !exeName) {
      return { switched: false, autoSwitchedAppName: null };
    }
    const index = buildWindowsExeProfileIndex(this.profiles);
    const match = index.get(exeName.trim().toLowerCase());
    if (!match) return { switched: false, autoSwitchedAppName: null };
    if (this.activeProfileId !== match.profileId) {
      this.switchProfile(match.profileId);
      return { switched: true, autoSwitchedAppName: match.displayName };
    }
    return { switched: false, autoSwitchedAppName: match.displayName };
  }

  public getPortableSnapshot(): PortableStoreSnapshot {
    return {
      schemaVersion: CURRENT_SCHEMA_VERSION,
      profiles: [...this.profiles],
      zones: Object.values(this.zonesById),
      cards: Object.values(this.cardsById),
      settings: this.portableSettings,
      ...(this.portableUnknownFields ? { _unknownFields: this.portableUnknownFields } : {}),
    };
  }

  public flushSync(): void {
    if (this.sqlite) {
      this.sqlite.checkpointWal();
      return;
    }
    this.persistence.flushPendingSync();
  }

  /** Reloads live in-memory state from `summon.sqlite` after cloud sync pulls remote changes. */
  public reloadFromSqlite(): void {
    if (!this.sqlite) return;
    const loaded = this.sqlite.loadWorkspace();
    this.portableSettings = loaded.portable.settings;
    this.profiles = this.materializeMissingProfileThemes(
      loaded.portable.profiles.sort((a, b) => a.creationOrder - b.creationOrder)
    );
    this.zonesById = {};
    for (const z of loaded.portable.zones ?? []) {
      this.zonesById[z.id] = z;
    }
    this.cardsById = {};
    for (const c of loaded.portable.cards) {
      this.cardsById[c.id] = c;
    }
    this.rebuildIndexes();
    this.localSettings = loaded.local;
    if (!this.profiles.some((p) => p.id === this.activeProfileId)) {
      this.activeProfileId = this.resolveInitialActiveProfileId();
    }
    this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });
  }

  public async waitForIdle(): Promise<void> {
    await this.persistence.waitForIdle();
  }

  // MARK: - Semantic Mutations (Single Mutation Owner)

  public applyMutation(cmd: WorkspaceMutation): WorkspaceMutationResult {
    switch (cmd.type) {
      case 'switchProfile':
        return this.switchProfile(cmd.profileId);
      case 'createProfile':
        return this.createProfile(cmd.name, cmd.usableSize);
      case 'renameProfile':
        return this.renameProfile(cmd.profileId, cmd.name);
      case 'deleteProfile':
        return this.deleteProfile(cmd.profileId);
      case 'updateProfileMasterListFrame':
        return this.updateProfileMasterListFrame(cmd.profileId, cmd.frame);
      case 'updateProfileMasterListScroll':
        return this.updateProfileMasterListScroll(cmd.profileId, cmd.scrollOffset);
      case 'updateProfileAppBindings':
        return this.updateProfileAppBindings(cmd.profileId, cmd.appBindings);
      case 'upsertZone':
        return this.upsertZone(cmd.zone);
      case 'commitZoneDrag':
        return this.commitZoneDrag(cmd.zone, cmd.cardMoves);
      case 'deleteZone':
        return this.deleteZone(cmd.zoneId, Boolean(cmd.deleteContainedCards));
      case 'createCard':
        return this.createCard(cmd.cardType, cmd.usableSize, cmd.initialTitle, cmd.initialPatch);
      case 'updateCard':
        return this.updateCard(cmd.cardId, cmd.patch);
      case 'bringCardToFront':
        return this.bringCardToFront(cmd.cardId);
      case 'toggleCardVisibility':
        return this.toggleCardVisibility(cmd.cardId, cmd.usableSize);
      case 'deleteCard':
        return this.deleteCard(cmd.cardId, Boolean(cmd.forceRemoveReferences));
      case 'updatePortableSettings':
        return this.updatePortableSettings(cmd.patch);
      case 'updateProfileTheme':
        return this.updateProfileTheme(cmd.profileId ?? this.activeProfileId, cmd.patch);
      case 'saveCustomTheme':
        return this.saveCustomTheme(cmd.theme, cmd.applyToActiveProfile ?? true);
      case 'renameCustomTheme':
        return this.renameCustomTheme(cmd.themeId, cmd.name);
      case 'duplicateCustomTheme':
        return this.duplicateCustomTheme(cmd.themeId);
      case 'deleteCustomTheme':
        return this.deleteCustomTheme(cmd.themeId);
      case 'updateLocalSettings':
        return this.updateLocalSettings(cmd.patch);
      case 'setCardLocalOverride':
        return this.setCardLocalOverride(cmd.cardId, cmd.override);
      case 'setDraft':
        return this.setDraft(cmd.draft);
      case 'clearDraft':
        return this.clearDraft(cmd.cardId);
    }
  }

  private switchProfile(profileId: string): WorkspaceMutationResult {
    if (!this.profiles.some((p) => p.id === profileId)) {
      return { ok: false, error: 'Profile not found.' };
    }
    if (this.activeProfileId === profileId) {
      return { ok: true };
    }
    this.activeProfileId = profileId;
    const prev = this.localSettings;
    this.localSettings = { ...prev, lastSelectedProfileId: profileId };
    if (this.sqlite) {
      this.sqlite.saveLocalDeviceSettingsRow(this.localSettings);
    } else {
      // Local-only dirty flag: switching profiles NEVER rewrites 3,000-card store.json!
      this.markDirty({ local: true });
    }
    this.emitDelta({ kind: 'activeProfileChanged', profileId });
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private createProfile(rawName: string, usableSize: { width: number; height: number }): WorkspaceMutationResult {
    const trimmed = rawName.trim();
    if (!trimmed) {
      return { ok: false, error: 'Profile name cannot be empty.' };
    }
    const planErr = this.checkPlanCapacity({ addWorkspaces: 1 });
    if (planErr) return { ok: false, error: planErr.message, planLimitViolation: planErr.violation };

    const maxOrder = this.profiles.reduce((max, p) => Math.max(max, p.creationOrder), -1);
    const profile: Profile = {
      id: newUpperUUID(),
      name: trimmed,
      createdAt: formatIso8601UtcSeconds(),
      creationOrder: maxOrder + 1,
      masterListFrame: defaultMasterListFrame(usableSize),
      masterListScrollOffset: 0,
      themeSettings: createDefaultProfileThemeSettings(),
    };
    this.profiles = [...this.profiles, profile];
    this.activeProfileId = profile.id;
    this.localSettings = { ...this.localSettings, lastSelectedProfileId: profile.id };
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertProfileRow(profile);
        this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
        this.enqueueSyncMutation(
          'workspace',
          profile.id,
          'upsert',
          ['name', 'creationOrder', 'masterListFrame', 'themeSettings'],
          profile,
          0
        );
      });
    } else {
      this.markDirty({ portable: true, local: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile });
    this.emitDelta({ kind: 'activeProfileChanged', profileId: profile.id });
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true, createdProfileId: profile.id };
  }

  private renameProfile(profileId: string, rawName: string): WorkspaceMutationResult {
    const trimmed = rawName.trim();
    if (!trimmed) {
      return { ok: false, error: 'Profile name cannot be empty.' };
    }
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const updated: Profile = { ...this.profiles[idx], name: trimmed };
    this.profiles = [...this.profiles.slice(0, idx), updated, ...this.profiles.slice(idx + 1)];
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertProfileRow(updated);
        this.recordActivity(updated.id, 'renamed', null, updated.name);
        this.enqueueSyncMutation(
          'workspace',
          updated.id,
          'upsert',
          ['name'],
          updated,
          this.sqlite!.getProfileServerRev(updated.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private deleteProfile(profileId: string): WorkspaceMutationResult {
    if (this.profiles.length <= 1) {
      return { ok: false, error: 'You must keep at least one profile.' };
    }
    const targetProfile = this.profiles.find((p) => p.id === profileId);
    if (!targetProfile) {
      return { ok: false, error: 'Profile not found.' };
    }

    // Terminate live Terminal/Browser sessions belonging to cards in this profile (O(k) via cardIdsByProfile)
    const deletedCards: Card[] = [];
    const profileCardIds = this.cardIdsByProfile.get(profileId);
    if (profileCardIds) {
      for (const cardId of profileCardIds) {
        const card = this.cardsById[cardId];
        if (!card) continue;
        deletedCards.push(card);
        if (card.cardType === 'terminal' || card.cardType === 'ai_chat') this.hooks.onTerminateTerminal?.(card.id);
        if (card.cardType === 'browser') this.hooks.onCloseBrowser?.(card.id);
        if (card.cardType === 'ai_task' || card.cardType === 'ai_chat') this.hooks.onStopAITask?.(card.id);
        this.hooks.onUnpinCard?.(card.id);
      }
    }

    const deletedZones: SpatialZone[] = [];
    for (const z of Object.values(this.zonesById)) {
      if (z.profileId === profileId) {
        deletedZones.push(z);
        delete this.zonesById[z.id];
      }
    }

    const baseRev = this.sqlite ? this.sqlite.getProfileServerRev(profileId) : 0;
    for (const card of deletedCards) {
      this.indexCardRemove(card);
      delete this.cardsById[card.id];
    }
    this.cardIdsByProfile.delete(profileId);
    this.maxZByProfile.delete(profileId);

    this.profiles = this.profiles.filter((p) => p.id !== profileId);
    const nextActive =
      this.activeProfileId === profileId ? this.profiles[0].id : this.activeProfileId;
    this.activeProfileId = nextActive;

    this.pruneOrphanLocalEntries();
    if (this.localSettings.lastSelectedProfileId !== nextActive) {
      this.localSettings = { ...this.localSettings, lastSelectedProfileId: nextActive };
    }

    if (this.sqlite) {
      const nowMs = Date.now();
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertTrashItem({
          id: targetProfile.id,
          itemType: 'profile',
          profileId: targetProfile.id,
          title: targetProfile.name,
          cardType: null,
          snapshotJSON: JSON.stringify({ profile: targetProfile, zones: deletedZones, cards: deletedCards }),
          deletedByDevice: os.hostname(),
          deletedAtMs: nowMs,
          expiresAtMs: nowMs + TRASH_RETENTION_MS,
          syncedToCloud: false,
        });
        this.sqlite!.deleteProfileRow(profileId);
        this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
        this.enqueueSyncMutation('workspace', profileId, 'delete', [], {}, baseRev);
      });
    } else {
      this.markDirty({ portable: true, local: true });
    }

    this.pruneUnusedImages();
    this.emitDelta({ kind: 'profileDeleted', profileId, nextActiveProfileId: nextActive });
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private updateProfileMasterListFrame(
    profileId: string,
    frame: Profile['masterListFrame']
  ): WorkspaceMutationResult {
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const updated: Profile = { ...this.profiles[idx], masterListFrame: { ...frame } };
    this.profiles = [...this.profiles.slice(0, idx), updated, ...this.profiles.slice(idx + 1)];
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertProfileRow(updated);
        this.enqueueSyncMutation(
          'workspace',
          updated.id,
          'upsert',
          ['masterListFrame'],
          updated,
          this.sqlite!.getProfileServerRev(updated.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private updateProfileMasterListScroll(profileId: string, scrollOffset: number): WorkspaceMutationResult {
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const updated: Profile = { ...this.profiles[idx], masterListScrollOffset: Math.max(0, scrollOffset) };
    this.profiles = [...this.profiles.slice(0, idx), updated, ...this.profiles.slice(idx + 1)];
    if (this.sqlite) {
      this.sqlite.upsertProfileRow(updated);
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private updateProfileAppBindings(
    profileId: string,
    appBindings: AppBindingRule[]
  ): WorkspaceMutationResult {
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const updated: Profile = { ...this.profiles[idx], appBindings: [...appBindings] };
    this.profiles = [...this.profiles.slice(0, idx), updated, ...this.profiles.slice(idx + 1)];
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertProfileRow(updated);
        this.enqueueSyncMutation(
          'workspace',
          updated.id,
          'upsert',
          ['appBindings'],
          updated,
          this.sqlite!.getProfileServerRev(updated.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private upsertZone(zone: SpatialZone): WorkspaceMutationResult {
    if (!this.profiles.some((p) => p.id === zone.profileId)) {
      return { ok: false, error: 'Profile not found for Spatial Zone.' };
    }
    const existing = this.zonesById[zone.id];
    const clean: SpatialZone = {
      ...zone,
      title: zone.title.trim() || 'Zone',
      zoneDescription: zone.zoneDescription ?? '',
      surfaceStyle: zone.surfaceStyle === 'clean_flat' ? 'clean_flat' : 'frosted_blur',
      updatedAt: formatIso8601UtcSeconds(),
    };
    const changedFields = computeChangedZoneFieldGroups(existing, clean);
    this.zonesById[clean.id] = clean;
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertZoneRow(clean);
        this.enqueueSyncMutation(
          'zone',
          clean.id,
          'upsert',
          changedFields,
          clean,
          this.sqlite!.getZoneServerRev(clean.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'zoneUpserted', zone: clean });
    return { ok: true };
  }

  /**
   * Commits a Spatial Zone drag and all moved member card frames atomically inside a single
   * SQLite transaction and emits a single `zoneDragCommitted` delta (zero N-round-trip flicker).
   */
  private commitZoneDrag(
    zone: SpatialZone,
    cardMoves: Array<{ cardId: string; frame: SpatialZone['expandedFrame'] }>
  ): WorkspaceMutationResult {
    if (!this.profiles.some((p) => p.id === zone.profileId)) {
      return { ok: false, error: 'Profile not found for Spatial Zone.' };
    }
    const now = formatIso8601UtcSeconds();
    const existingZone = this.zonesById[zone.id];
    const cleanZone: SpatialZone = {
      ...zone,
      title: zone.title.trim() || 'Zone',
      zoneDescription: zone.zoneDescription ?? '',
      surfaceStyle: zone.surfaceStyle === 'clean_flat' ? 'clean_flat' : 'frosted_blur',
      updatedAt: now,
    };
    const changedFields = computeChangedZoneFieldGroups(existingZone, cleanZone);
    this.zonesById[cleanZone.id] = cleanZone;

    const updatedCards: Card[] = [];
    for (const move of cardMoves) {
      const existing = this.cardsById[move.cardId];
      if (!existing || existing.profileId !== cleanZone.profileId) continue;
      const updatedCard: Card = {
        ...existing,
        frame: { ...move.frame },
        updatedAt: now,
      };
      this.cardsById[updatedCard.id] = updatedCard;
      updatedCards.push(updatedCard);
    }

    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertZoneRow(cleanZone);
        this.enqueueSyncMutation(
          'zone',
          cleanZone.id,
          'upsert',
          changedFields,
          cleanZone,
          this.sqlite!.getZoneServerRev(cleanZone.id)
        );
        for (const card of updatedCards) {
          this.sqlite!.upsertCardRow(card);
          this.enqueueSyncMutation(
            'card',
            card.id,
            'upsert',
            ['frame'],
            card,
            this.sqlite!.getCardServerRev(card.id)
          );
        }
      });
    } else {
      this.markDirty({ portable: true });
    }

    this.emitDelta({ kind: 'zoneDragCommitted', zone: cleanZone, cards: updatedCards });
    return { ok: true };
  }

  private deleteZone(zoneId: string, deleteContainedCards: boolean): WorkspaceMutationResult {
    const existing = this.zonesById[zoneId];
    if (!existing) return { ok: false, error: 'Zone not found.' };

    // Restore any hidden cards if keeping cards, or delete strictly-owned contained cards if requested
    const affectedCardIds = new Set<string>(existing.minimizedCardIds ?? []);
    if (deleteContainedCards) {
      const profileCards = Object.values(this.cardsById).filter((c) => c.profileId === existing.profileId);
      const ownedMemberIds = getSpatialZoneMemberCardIds(
        existing,
        Object.values(this.zonesById),
        profileCards
      );
      for (const cid of ownedMemberIds) {
        affectedCardIds.add(cid);
      }
      for (const cid of affectedCardIds) {
        this.deleteCard(cid, true);
      }
    } else if (existing.isMinimized && affectedCardIds.size > 0) {
      for (const cid of affectedCardIds) {
        const card = this.cardsById[cid];
        if (card && !card.isDedicatedVisible) {
          this.updateCard(cid, { isDedicatedVisible: true });
        }
      }
    }

    const baseRev = this.sqlite ? this.sqlite.getZoneServerRev(zoneId) : 0;
    delete this.zonesById[zoneId];
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.deleteZoneRow(zoneId);
        this.enqueueSyncMutation('zone', zoneId, 'delete', [], {}, baseRev);
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'zoneDeleted', zoneId });
    return { ok: true };
  }

  private createCard(
    cardType: CardType,
    usableSize: { width: number; height: number },
    initialTitle?: string,
    initialPatch?: Extract<WorkspaceMutation, { type: 'createCard' }>['initialPatch']
  ): WorkspaceMutationResult {
    const activeProfile = this.profiles.find((p) => p.id === this.activeProfileId);
    if (!activeProfile) return { ok: false, error: 'No active profile.' };

    const planErr = this.checkPlanCapacity({ addCards: 1 });
    if (planErr) return { ok: false, error: planErr.message, planLimitViolation: planErr.violation };

    const profileCardCount = this.cardCountByProfile.get(activeProfile.id) ?? 0;
    const maxZ = this.maxZByProfile.get(activeProfile.id) ?? 0;
    const frame = nextNewCardFrame(profileCardCount, usableSize, activeProfile.masterListFrame);

    // Newly created cards always start with `"theme_default"` (dynamic theme-following surface)
    // with `null` explicit dark hexes so changing the profile's theme updates every uncustomized card
    // in both Light and Dark mode.
    const descriptor = getCardTypeDescriptor(cardType);
    const preset = getCardColorPreset(descriptor.defaultColorPresetId) ?? PRESET_THEME_DEFAULT;
    const defaultColors = {
      backgroundColorHex: preset.backgroundHex,
      foregroundColorHex: preset.foregroundHex,
      darkBackgroundColorHex: preset.id === PRESET_THEME_DEFAULT.id ? null : (preset.darkBackgroundHex ?? null),
      darkForegroundColorHex: preset.id === PRESET_THEME_DEFAULT.id ? null : (preset.darkForegroundHex ?? null),
      colorPresetId: preset.id,
    };

    // Titles are optional across every card type so creation is never blocked on naming.
    const rawTitleCandidate = initialPatch?.title !== undefined ? initialPatch.title : initialTitle;
    const resolvedTitle = rawTitleCandidate !== undefined ? rawTitleCandidate.trim() : '';

    const cardId = newUpperUUID();
    let normalizedSegments = initialPatch?.segments ? normalizeSegments(initialPatch.segments) : [];
    if (normalizedSegments.length > 0) {
      const segRejection = validateSegments(normalizedSegments, cardId, activeProfile.id, this.cardsById);
      if (segRejection) {
        return { ok: false, error: formatRejectionDetailed(segRejection) };
      }
    }

    const patchColorPresetId = initialPatch?.colorPresetId ?? defaultColors.colorPresetId;
    const isThemeDefault = patchColorPresetId === PRESET_THEME_DEFAULT.id;
    const resolvedDarkBg = isThemeDefault
      ? null
      : initialPatch?.darkBackgroundColorHex === undefined
        ? defaultColors.darkBackgroundColorHex
        : initialPatch.darkBackgroundColorHex
          ? normalizeHex(initialPatch.darkBackgroundColorHex)
          : null;
    const resolvedDarkFg = isThemeDefault
      ? null
      : initialPatch?.darkForegroundColorHex === undefined
        ? defaultColors.darkForegroundColorHex
        : initialPatch.darkForegroundColorHex
          ? normalizeHex(initialPatch.darkForegroundColorHex)
          : null;

    const now = formatIso8601UtcSeconds();
    const card: Card = {
      id: cardId,
      profileId: activeProfile.id,
      cardType,
      title: resolvedTitle,
      cardDescription: initialPatch?.cardDescription ?? '',
      segments: normalizedSegments,
      labelMode: initialPatch?.labelMode ?? 'text',
      showTitleOnCard: initialPatch?.showTitleOnCard ?? true,
      symbolName: initialPatch?.symbolName ?? null,
      imageAssetId: initialPatch?.imageAssetId ?? null,
      terminalDirectory: initialPatch?.terminalDirectory
        ? normalizeForStorage(initialPatch.terminalDirectory, os.homedir())
        : '',
      terminalCommand: initialPatch?.terminalCommand ?? '',
      terminalShell: initialPatch?.terminalShell ?? null,
      showMiniTerminalOnCard: initialPatch?.showMiniTerminalOnCard ?? (cardType === 'terminal'),
      browserURL: initialPatch?.browserURL ?? 'https://google.com',
      browserExpandedFrame: initialPatch?.browserExpandedFrame ?? null,
      presets: initialPatch?.presets ?? [],
      typePayload: initialPatch?.typePayload ?? defaultPayloadForCardType(cardType),
      backgroundColorHex: initialPatch?.backgroundColorHex
        ? normalizeHex(initialPatch.backgroundColorHex)
        : defaultColors.backgroundColorHex,
      foregroundColorHex: initialPatch?.foregroundColorHex
        ? normalizeHex(initialPatch.foregroundColorHex)
        : defaultColors.foregroundColorHex,
      darkBackgroundColorHex: resolvedDarkBg,
      darkForegroundColorHex: resolvedDarkFg,
      colorPresetId: patchColorPresetId,
      appearance: initialPatch?.appearance ?? null,
      isDedicatedVisible: initialPatch?.isDedicatedVisible ?? true,
      hasBeenDisplayedOnCanvas: initialPatch?.hasBeenDisplayedOnCanvas ?? true,
      frame: initialPatch?.frame ?? frame,
      zIndex: initialPatch?.zIndex ?? (maxZ + 1),
      createdAt: now,
      updatedAt: now,
    };

    if (initialPatch?.typePayload !== undefined) {
      const requireProse = card.cardType === 'ai_task' || card.cardType === 'launcher';
      const outgoing = getOutgoingReferencedCardIds(card);
      const payloadRejection = validateOutgoingCardReferences(
        outgoing,
        cardId,
        activeProfile.id,
        this.cardsById,
        requireProse
      );
      if (payloadRejection) {
        return { ok: false, error: formatRejectionDetailed(payloadRejection) };
      }
    }

    this.cardsById[card.id] = card;
    this.indexCardAdd(card);

    // Move created cardType to front of recentCardTypes
    const nextRecents: CardType[] = [
      cardType,
      ...this.portableSettings.recentCardTypes.filter((t) => t !== cardType),
    ];
    for (const fallbackType of ALL_CARD_TYPES) {
      if (!nextRecents.includes(fallbackType)) nextRecents.push(fallbackType);
    }
    this.portableSettings = { ...this.portableSettings, recentCardTypes: nextRecents };

    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertCardRow(card);
        this.sqlite!.savePortableSettingsRow(this.portableSettings);
        this.recordRevisionIfApplicable(card, 'auto', null);
        this.recordActivity(card.profileId, 'card_created', card.id, card.title);
        this.enqueueSyncMutation('card', card.id, 'upsert', ALL_CARD_FIELD_GROUPS, card, 0);
        this.enqueuePreferencesSyncMutation();
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'cardUpserted', card });
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true, createdCardId: card.id };
  }

  private updateCard(
    cardId: string,
    patch: Extract<WorkspaceMutation, { type: 'updateCard' }>['patch']
  ): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };

    // Titles are optional across all card types; clearing a title is always allowed.
    let nextSegments = existing.segments;
    if (patch.segments !== undefined) {
      const normalized = normalizeSegments(patch.segments);
      const rejection = validateSegments(normalized, cardId, existing.profileId, this.cardsById);
      if (rejection) {
        return { ok: false, error: formatRejectionDetailed(rejection) };
      }
      nextSegments = normalized;
    }

    const normalizedTerminalDirectory =
      patch.terminalDirectory !== undefined
        ? normalizeForStorage(patch.terminalDirectory, os.homedir())
        : existing.terminalDirectory;

    const nextDarkBg =
      patch.darkBackgroundColorHex === undefined
        ? (existing.darkBackgroundColorHex ?? null)
        : patch.darkBackgroundColorHex
          ? normalizeHex(patch.darkBackgroundColorHex)
          : null;
    const nextDarkFg =
      patch.darkForegroundColorHex === undefined
        ? (existing.darkForegroundColorHex ?? null)
        : patch.darkForegroundColorHex
          ? normalizeHex(patch.darkForegroundColorHex)
          : null;

    const isThemeDefault = (patch.colorPresetId ?? existing.colorPresetId) === PRESET_THEME_DEFAULT.id;
    const updated: Card = {
      ...existing,
      ...patch,
      title: patch.title !== undefined ? patch.title.trim() : existing.title,
      terminalDirectory: normalizedTerminalDirectory,
      segments: nextSegments,
      backgroundColorHex: patch.backgroundColorHex
        ? normalizeHex(patch.backgroundColorHex)
        : existing.backgroundColorHex,
      foregroundColorHex: patch.foregroundColorHex
        ? normalizeHex(patch.foregroundColorHex)
        : existing.foregroundColorHex,
      darkBackgroundColorHex: isThemeDefault ? null : nextDarkBg,
      darkForegroundColorHex: isThemeDefault ? null : nextDarkFg,
      updatedAt: formatIso8601UtcSeconds(),
    };

    if (patch.typePayload !== undefined) {
      const requireProse = updated.cardType === 'ai_task' || updated.cardType === 'launcher';
      const outgoing = getOutgoingReferencedCardIds(updated);
      const payloadRejection = validateOutgoingCardReferences(
        outgoing,
        cardId,
        existing.profileId,
        this.cardsById,
        requireProse
      );
      if (payloadRejection) {
        return { ok: false, error: formatRejectionDetailed(payloadRejection) };
      }
    }

    if (patch.segments !== undefined || patch.typePayload !== undefined) {
      this.removeCardBacklinks(existing);
      this.addCardBacklinks(updated);
    }
    if (updated.zIndex > (this.maxZByProfile.get(updated.profileId) ?? 0)) {
      this.maxZByProfile.set(updated.profileId, updated.zIndex);
    }

    // Committing a valid title clears any unfinished title draft atomically in the same transaction.
    let clearedDraft = false;
    if (patch.title !== undefined && this.localSettings.drafts.some((d) => d.cardId === cardId)) {
      this.localSettings = {
        ...this.localSettings,
        drafts: this.localSettings.drafts.filter((d) => d.cardId !== cardId),
      };
      clearedDraft = true;
    }

    this.cardsById[cardId] = updated;
    if (this.sqlite) {
      const changedGroups = detectChangedCardFieldGroups(patch);
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertCardRow(updated);
        if (clearedDraft) {
          this.sqlite!.deleteCardDraftRow(cardId);
        }
        if (
          changedGroups.some(
            (g) =>
              g === 'title' ||
              g === 'cardDescription' ||
              g === 'segments' ||
              g === 'terminalConfig' ||
              g === 'browserConfig' ||
              g === 'presets' ||
              g === 'typePayload'
          )
        ) {
          this.recordRevisionIfApplicable(updated, 'auto', null);
        }
        if (changedGroups.length > 0) {
          this.enqueueSyncMutation(
            'card',
            updated.id,
            'upsert',
            changedGroups,
            updated,
            this.sqlite!.getCardServerRev(updated.id)
          );
        }
      });
    } else {
      this.markDirty({ portable: true, local: clearedDraft });
    }
    if (
      (patch.imageAssetId !== undefined && patch.imageAssetId !== existing.imageAssetId) ||
      (existing.cardType === 'file_board' && patch.typePayload !== undefined)
    ) {
      this.pruneUnusedImages();
    }
    this.emitDelta({ kind: 'cardUpserted', card: updated });
    if (clearedDraft) {
      this.emitDelta({ kind: 'draftUpdated', drafts: this.localSettings.drafts });
    }
    return { ok: true };
  }

  private bringCardToFront(cardId: string): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };
    const maxZ = this.maxZByProfile.get(existing.profileId) ?? existing.zIndex;
    if (existing.zIndex >= maxZ && maxZ > 0) {
      return { ok: true };
    }
    const nextZ = maxZ + 1;
    const updated: Card = { ...existing, zIndex: nextZ };
    this.cardsById[cardId] = updated;
    this.maxZByProfile.set(existing.profileId, nextZ);
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertCardRow(updated);
        this.enqueueSyncMutation(
          'card',
          updated.id,
          'upsert',
          ['frame'],
          updated,
          this.sqlite!.getCardServerRev(updated.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'cardUpserted', card: updated });
    return { ok: true };
  }

  private toggleCardVisibility(
    cardId: string,
    usableSize: { width: number; height: number }
  ): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };

    const nextVisible = !existing.isDedicatedVisible;
    let nextFrame = existing.frame;
    let nextZ = existing.zIndex;

    if (nextVisible) {
      nextZ = (this.maxZByProfile.get(existing.profileId) ?? 0) + 1;
      this.maxZByProfile.set(existing.profileId, nextZ);
      if (!existing.hasBeenDisplayedOnCanvas) {
        const profile = this.profiles.find((p) => p.id === existing.profileId);
        const profileCardCount = this.cardCountByProfile.get(existing.profileId) ?? 0;
        nextFrame = nextNewCardFrame(
          profileCardCount,
          usableSize,
          profile?.masterListFrame ?? defaultMasterListFrame(usableSize)
        );
      }
    }

    const updated: Card = {
      ...existing,
      isDedicatedVisible: nextVisible,
      hasBeenDisplayedOnCanvas: existing.hasBeenDisplayedOnCanvas || nextVisible,
      frame: nextFrame,
      zIndex: nextZ,
      updatedAt: formatIso8601UtcSeconds(),
    };
    this.cardsById[cardId] = updated;
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertCardRow(updated);
        this.enqueueSyncMutation(
          'card',
          updated.id,
          'upsert',
          ['frame'],
          updated,
          this.sqlite!.getCardServerRev(updated.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'cardUpserted', card: updated });
    return { ok: true };
  }

  private deleteCard(cardId: string, forceRemoveReferences: boolean): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };

    const backlinks = this.getDirectParentCards(cardId, existing.profileId);
    if (backlinks.length > 0 && !forceRemoveReferences) {
      return {
        ok: false,
        error: `“${existing.title}” is referenced by ${backlinks.length} ${backlinks.length === 1 ? 'card' : 'cards'}. Confirm deletion to remove those references.`,
      };
    }

    const updatedParents: Card[] = [];
    if (backlinks.length > 0) {
      const now = formatIso8601UtcSeconds();
      for (const parent of backlinks) {
        const cleaned = stripReferencesToCard(parent, cardId);
        const updatedParent: Card = {
          ...cleaned,
          segments: normalizeSegments(cleaned.segments),
          updatedAt: now,
        };
        this.removeCardBacklinks(parent);
        this.addCardBacklinks(updatedParent);
        this.cardsById[parent.id] = updatedParent;
        updatedParents.push(updatedParent);
      }
    }

    if (existing.cardType === 'terminal' || existing.cardType === 'ai_chat') this.hooks.onTerminateTerminal?.(cardId);
    if (existing.cardType === 'browser') this.hooks.onCloseBrowser?.(cardId);
    if (existing.cardType === 'ai_task' || existing.cardType === 'ai_chat') this.hooks.onStopAITask?.(cardId);
    this.hooks.onUnpinCard?.(cardId);

    const updatedZones: SpatialZone[] = [];
    const zoneNow = formatIso8601UtcSeconds();
    for (const zone of Object.values(this.zonesById)) {
      if (zone.profileId === existing.profileId && zone.minimizedCardIds?.includes(cardId)) {
        const cleanedZone: SpatialZone = {
          ...zone,
          minimizedCardIds: zone.minimizedCardIds.filter((id) => id !== cardId),
          updatedAt: zoneNow,
        };
        this.zonesById[zone.id] = cleanedZone;
        updatedZones.push(cleanedZone);
      }
    }

    const baseRev = this.sqlite ? this.sqlite.getCardServerRev(cardId) : 0;
    this.indexCardRemove(existing);
    delete this.cardsById[cardId];
    const localChanged = this.pruneOrphanLocalEntries();

    if (this.sqlite) {
      const nowMs = Date.now();
      this.sqlite.runInTransaction(() => {
        for (const p of updatedParents) {
          this.sqlite!.upsertCardRow(p);
          this.enqueueSyncMutation(
            'card',
            p.id,
            'upsert',
            ['segments', 'typePayload'],
            p,
            this.sqlite!.getCardServerRev(p.id)
          );
        }
        for (const z of updatedZones) {
          this.sqlite!.upsertZoneRow(z);
          this.enqueueSyncMutation(
            'zone',
            z.id,
            'upsert',
            ['minimized'],
            z,
            this.sqlite!.getZoneServerRev(z.id)
          );
        }
        this.sqlite!.upsertTrashItem({
          id: existing.id,
          itemType: 'card',
          profileId: existing.profileId,
          title: existing.title,
          cardType: existing.cardType,
          snapshotJSON: JSON.stringify(existing),
          deletedByDevice: os.hostname(),
          deletedAtMs: nowMs,
          expiresAtMs: nowMs + TRASH_RETENTION_MS,
          syncedToCloud: false,
        });
        this.recordActivity(existing.profileId, 'card_deleted', existing.id, existing.title);
        this.sqlite!.deleteCardRow(cardId);
        if (localChanged) {
          this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
        }
        this.enqueueSyncMutation('card', cardId, 'delete', [], {}, baseRev);
      });
    } else {
      this.markDirty({ portable: true, local: localChanged });
    }

    this.pruneUnusedImages();
    for (const p of updatedParents) {
      this.emitDelta({ kind: 'cardUpserted', card: p });
    }
    for (const z of updatedZones) {
      this.emitDelta({ kind: 'zoneUpserted', zone: z });
    }
    this.emitDelta({ kind: 'cardDeleted', cardId });
    if (localChanged) {
      this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    }
    return { ok: true };
  }

  private materializeMissingProfileThemes(profiles: Profile[]): Profile[] {
    const fallback = profileThemeSettingsFromPortable(this.portableSettings);
    return profiles.map((p) =>
      p.themeSettings
        ? p
        : { ...p, themeSettings: { ...fallback, themeOverrides: { ...fallback.themeOverrides } } }
    );
  }

  private updateProfileTheme(
    profileId: string,
    patch: Partial<ProfileThemeSettings>
  ): WorkspaceMutationResult {
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const existingProfile = this.profiles[idx];
    const current = resolveProfileThemeSettings(existingProfile, this.portableSettings);
    const nextTheme: ProfileThemeSettings = {
      ...current,
      ...patch,
      backdropTintLight:
        patch.backdropTintLight !== undefined
          ? clampNumber(patch.backdropTintLight, 0, 0.6)
          : current.backdropTintLight,
      backdropTintDark:
        patch.backdropTintDark !== undefined
          ? clampNumber(patch.backdropTintDark, 0, 0.6)
          : current.backdropTintDark,
      backdropBlurIntensity:
        patch.backdropBlurIntensity !== undefined
          ? clampNumber(patch.backdropBlurIntensity, 0, 1)
          : current.backdropBlurIntensity,
      runningGlowColorHex:
        patch.runningGlowColorHex !== undefined
          ? normalizeHex(patch.runningGlowColorHex)
          : current.runningGlowColorHex,
      themeOverrides: patch.themeOverrides !== undefined ? patch.themeOverrides : current.themeOverrides,
    };
    const updatedProfile: Profile = {
      ...existingProfile,
      themeSettings: nextTheme,
    };
    this.profiles = [...this.profiles.slice(0, idx), updatedProfile, ...this.profiles.slice(idx + 1)];
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertProfileRow(updatedProfile);
        this.enqueueSyncMutation(
          'workspace',
          updatedProfile.id,
          'upsert',
          ['themeSettings'],
          updatedProfile,
          this.sqlite!.getProfileServerRev(updatedProfile.id)
        );
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'profileUpserted', profile: updatedProfile });
    return { ok: true };
  }

  private updatePortableSettings(patch: Partial<PortableSettings>): WorkspaceMutationResult {
    this.portableSettings = {
      ...this.portableSettings,
      ...patch,
      backdropTintLight:
        patch.backdropTintLight !== undefined
          ? clampNumber(patch.backdropTintLight, 0, 0.6)
          : this.portableSettings.backdropTintLight,
      backdropTintDark:
        patch.backdropTintDark !== undefined
          ? clampNumber(patch.backdropTintDark, 0, 0.6)
          : this.portableSettings.backdropTintDark,
      backdropBlurIntensity:
        patch.backdropBlurIntensity !== undefined
          ? clampNumber(patch.backdropBlurIntensity, 0, 1)
          : this.portableSettings.backdropBlurIntensity,
      runningGlowColorHex:
        patch.runningGlowColorHex !== undefined
          ? normalizeHex(patch.runningGlowColorHex)
          : this.portableSettings.runningGlowColorHex,
    };
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        this.sqlite!.savePortableSettingsRow(this.portableSettings);
        this.enqueuePreferencesSyncMutation();
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true };
  }

  private saveCustomTheme(theme: CustomTheme, applyToActiveProfile = true): WorkspaceMutationResult {
    const idx = this.portableSettings.customThemes.findIndex((t) => t.id === theme.id);
    const clean: CustomTheme = {
      ...theme,
      name: theme.name.trim() || 'Custom Theme',
      runningGlowColorHex: normalizeHex(theme.runningGlowColorHex),
      backdropBlurIntensity: clampNumber(theme.backdropBlurIntensity, 0, 1),
      backdropTintLight: clampNumber(theme.backdropTintLight, 0, 0.6),
      backdropTintDark: clampNumber(theme.backdropTintDark, 0, 0.6),
      updatedAt: formatIso8601UtcSeconds(),
    };
    const nextList =
      idx >= 0
        ? [
            ...this.portableSettings.customThemes.slice(0, idx),
            clean,
            ...this.portableSettings.customThemes.slice(idx + 1),
          ]
        : [...this.portableSettings.customThemes, clean];

    this.portableSettings = {
      ...this.portableSettings,
      customThemes: nextList,
    };

    const refreshedTheme = profileThemeSettingsFromCustomTheme(clean);
    const updatedProfiles: Profile[] = [];
    this.profiles = this.profiles.map((p) => {
      const current = resolveProfileThemeSettings(p, this.portableSettings);
      if (
        (applyToActiveProfile && p.id === this.activeProfileId) ||
        (current.themeId === clean.id && !current.hasUnsavedThemeEdits)
      ) {
        const nextProfile: Profile = {
          ...p,
          themeSettings: { ...refreshedTheme, themeOverrides: { ...refreshedTheme.themeOverrides } },
        };
        updatedProfiles.push(nextProfile);
        return nextProfile;
      }
      return p;
    });

    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        const rev = this.sqlite!.getCustomThemeServerRev(clean.id);
        this.sqlite!.upsertCustomThemeRow(clean);
        this.sqlite!.savePortableSettingsRow(this.portableSettings);
        this.enqueueSyncMutation('custom_theme', clean.id, 'upsert', ['payload'], clean, rev);
        for (const p of updatedProfiles) {
          this.sqlite!.upsertProfileRow(p);
          this.enqueueSyncMutation(
            'workspace',
            p.id,
            'upsert',
            ['themeSettings'],
            p,
            this.sqlite!.getProfileServerRev(p.id)
          );
        }
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    for (const p of updatedProfiles) {
      this.emitDelta({ kind: 'profileUpserted', profile: p });
    }
    return { ok: true };
  }

  private renameCustomTheme(themeId: string, rawName: string): WorkspaceMutationResult {
    const trimmed = rawName.trim();
    if (!trimmed) return { ok: false, error: 'Theme name cannot be empty.' };
    const idx = this.portableSettings.customThemes.findIndex((t) => t.id === themeId);
    if (idx < 0) return { ok: false, error: 'Custom theme not found.' };
    const updated: CustomTheme = {
      ...this.portableSettings.customThemes[idx],
      name: trimmed,
      updatedAt: formatIso8601UtcSeconds(),
    };
    const nextList = [
      ...this.portableSettings.customThemes.slice(0, idx),
      updated,
      ...this.portableSettings.customThemes.slice(idx + 1),
    ];
    this.portableSettings = { ...this.portableSettings, customThemes: nextList };
    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        const rev = this.sqlite!.getCustomThemeServerRev(updated.id);
        this.sqlite!.upsertCustomThemeRow(updated);
        this.enqueueSyncMutation('custom_theme', updated.id, 'upsert', ['payload'], updated, rev);
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true };
  }

  private duplicateCustomTheme(themeId: string): WorkspaceMutationResult {
    const source = this.portableSettings.customThemes.find((t) => t.id === themeId);
    if (!source) return { ok: false, error: 'Custom theme not found.' };
    const now = formatIso8601UtcSeconds();
    const copy: CustomTheme = {
      ...source,
      id: `custom-${newUpperUUID()}`,
      name: `${source.name} Copy`,
      createdAt: now,
      updatedAt: now,
    };
    return this.saveCustomTheme(copy);
  }

  private deleteCustomTheme(themeId: string): WorkspaceMutationResult {
    const removed = this.portableSettings.customThemes.find((t) => t.id === themeId);
    const nextList = this.portableSettings.customThemes.filter((t) => t.id !== themeId);
    const fallbackBase = removed?.baseThemeId || DEFAULT_THEME_ID;
    const legacyThemeChanged = this.portableSettings.themeId === themeId;
    this.portableSettings = {
      ...this.portableSettings,
      customThemes: nextList,
      themeId: legacyThemeChanged ? fallbackBase : this.portableSettings.themeId,
    };

    const updatedProfiles: Profile[] = [];
    this.profiles = this.profiles.map((p) => {
      const current = resolveProfileThemeSettings(p, this.portableSettings);
      if (current.themeId === themeId) {
        const nextProfile: Profile = {
          ...p,
          themeSettings: {
            ...current,
            themeId: fallbackBase,
            surfaceEffect: 'themeDefault',
            runningGlowColorHex: defaultRunningGlowHexForTheme(fallbackBase),
            themeOverrides: {},
            hasUnsavedThemeEdits: false,
          },
        };
        updatedProfiles.push(nextProfile);
        return nextProfile;
      }
      return p;
    });

    const now = formatIso8601UtcSeconds();
    const updatedCards: Card[] = [];
    for (const card of Object.values(this.cardsById)) {
      if (card.appearance?.source === 'theme' && card.appearance.themeId === themeId) {
        const nextCard: Card = {
          ...card,
          appearance: { source: 'theme', themeId: fallbackBase },
          updatedAt: now,
        };
        this.cardsById[card.id] = nextCard;
        updatedCards.push(nextCard);
      }
    }
    const updatedZones: SpatialZone[] = [];
    for (const zone of Object.values(this.zonesById)) {
      if (zone.appearance?.source === 'theme' && zone.appearance.themeId === themeId) {
        const nextZone: SpatialZone = {
          ...zone,
          appearance: { source: 'theme', themeId: fallbackBase },
          updatedAt: now,
        };
        this.zonesById[zone.id] = nextZone;
        updatedZones.push(nextZone);
      }
    }

    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        const rev = this.sqlite!.getCustomThemeServerRev(themeId);
        this.sqlite!.deleteCustomThemeRow(themeId);
        this.sqlite!.savePortableSettingsRow(this.portableSettings);
        this.enqueueSyncMutation('custom_theme', themeId, 'delete', [], {}, rev);
        for (const p of updatedProfiles) {
          this.sqlite!.upsertProfileRow(p);
          this.enqueueSyncMutation(
            'workspace',
            p.id,
            'upsert',
            ['themeSettings'],
            p,
            this.sqlite!.getProfileServerRev(p.id)
          );
        }
        for (const c of updatedCards) {
          this.sqlite!.upsertCardRow(c);
          this.enqueueSyncMutation(
            'card',
            c.id,
            'upsert',
            ['appearance'],
            c,
            this.sqlite!.getCardServerRev(c.id)
          );
        }
        for (const z of updatedZones) {
          this.sqlite!.upsertZoneRow(z);
          this.enqueueSyncMutation(
            'zone',
            z.id,
            'upsert',
            ['appearance'],
            z,
            this.sqlite!.getZoneServerRev(z.id)
          );
        }
      });
    } else {
      this.markDirty({ portable: true });
    }
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    for (const p of updatedProfiles) {
      this.emitDelta({ kind: 'profileUpserted', profile: p });
    }
    for (const c of updatedCards) {
      this.emitDelta({ kind: 'cardUpserted', card: c });
    }
    for (const z of updatedZones) {
      this.emitDelta({ kind: 'zoneUpserted', zone: z });
    }
    return { ok: true };
  }

  private updateLocalSettings(patch: Partial<LocalDeviceSettings>): WorkspaceMutationResult {
    const prev = this.localSettings;
    this.localSettings = { ...prev, ...patch };
    if (this.sqlite) {
      if (patch.shortcutsByOS !== undefined) {
        this.sqlite.runInTransaction(() => {
          this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
          this.enqueuePreferencesSyncMutation();
        });
      } else {
        this.sqlite.saveLocalDeviceSettingsRow(this.localSettings);
      }
    } else {
      this.markDirty({ local: true });
    }
    this.hooks.onLocalSettingsSideEffects?.(this.localSettings, prev);
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private setCardLocalOverride(
    cardId: string,
    override: LocalDeviceSettings['cardLocalOverrides'][string] | null
  ): WorkspaceMutationResult {
    const nextOverrides = { ...this.localSettings.cardLocalOverrides };
    let cleanOverride: LocalDeviceSettings['cardLocalOverrides'][string] | null = null;
    if (!override || isCardLocalOverrideEmpty(override)) {
      delete nextOverrides[cardId];
    } else {
      cleanOverride = {
        terminalDirectoryOverride: override.terminalDirectoryOverride?.trim() || null,
        terminalShellOverride: override.terminalShellOverride?.trim() || null,
        bookmarksByKey: override.bookmarksByKey ?? undefined,
        lastPlaceholderValues: override.lastPlaceholderValues ?? undefined,
        recentPlaceholderValues: override.recentPlaceholderValues ?? undefined,
        pinnedState: override.pinnedState ?? null,
      };
      nextOverrides[cardId] = cleanOverride;
    }
    this.localSettings = { ...this.localSettings, cardLocalOverrides: nextOverrides };
    if (this.sqlite) {
      this.sqlite.upsertCardLocalOverrideRow(cardId, cleanOverride);
    } else {
      this.markDirty({ local: true });
    }
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private setDraft(draft: CardDraft): WorkspaceMutationResult {
    const existingIdx = this.localSettings.drafts.findIndex((d) => d.cardId === draft.cardId);
    const normalized: CardDraft = {
      ...draft,
      updatedAt: formatIso8601UtcSeconds(),
    };
    const nextDrafts =
      existingIdx >= 0
        ? [
            ...this.localSettings.drafts.slice(0, existingIdx),
            normalized,
            ...this.localSettings.drafts.slice(existingIdx + 1),
          ]
        : [...this.localSettings.drafts, normalized];

    this.localSettings = { ...this.localSettings, drafts: nextDrafts };
    if (this.sqlite) {
      this.sqlite.upsertCardDraftRow(normalized);
    } else {
      this.markDirty({ local: true });
    }
    this.emitDelta({ kind: 'draftUpdated', drafts: nextDrafts });
    return { ok: true };
  }

  private clearDraft(cardId: string): WorkspaceMutationResult {
    const nextDrafts = this.localSettings.drafts.filter((d) => d.cardId !== cardId);
    if (nextDrafts.length === this.localSettings.drafts.length) return { ok: true };
    this.localSettings = { ...this.localSettings, drafts: nextDrafts };
    if (this.sqlite) {
      this.sqlite.deleteCardDraftRow(cardId);
    } else {
      this.markDirty({ local: true });
    }
    this.emitDelta({ kind: 'draftUpdated', drafts: nextDrafts });
    return { ok: true };
  }

  // MARK: - Version History & 30-Day Trash Authoritative Operations (SYN06)

  public saveNamedRevision(cardId: string, rawLabel: string): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Version History requires SQLite storage.' };
    const card = this.cardsById[cardId];
    if (!card) return { ok: false, error: 'Card not found.' };
    const label = rawLabel.trim();
    if (!label) return { ok: false, error: 'Version label cannot be empty.' };
    this.sqlite.runInTransaction(() => {
      const saved = this.recordRevisionIfApplicable(card, 'named', label);
      this.recordActivity(card.profileId, 'version_saved', card.id, `${card.title} (${label})`);
      if (saved) {
        this.enqueueSyncMutation('revision', saved.id, 'upsert', ['snapshot', 'label', 'isPinned'], saved, 0);
      }
    });
    return { ok: true };
  }

  public setRevisionPinned(revisionId: string, isPinned: boolean, label?: string | null): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Version History requires SQLite storage.' };
    let ok = false;
    this.sqlite.runInTransaction(() => {
      ok = this.sqlite!.setRevisionPinned(revisionId, isPinned, label);
      if (ok) {
        const updated = this.sqlite!.getRevisionById(revisionId);
        this.enqueueSyncMutation(
          'revision',
          revisionId,
          'pin',
          ['isPinned', 'label'],
          updated ?? { isPinned, label: label ?? null },
          0
        );
      }
    });
    return ok ? { ok: true } : { ok: false, error: 'Version not found.' };
  }

  public restoreRevision(cardId: string, revisionId: string): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Version History requires SQLite storage.' };
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };
    const rev = this.sqlite.getRevisionById(revisionId);
    if (!rev || rev.cardId !== cardId) return { ok: false, error: 'Version not found.' };

    const normalizedSegments = normalizeSegments(rev.snapshot.segments);
    // Validate every still-existing reference target so restoring an older snapshot cannot reintroduce
    // a cycle, self-reference, or cross-profile edge even when an earlier segment points to a deleted card.
    const liveRefSegments = normalizedSegments.filter(
      (seg) => seg.type === 'reference' && Boolean(this.cardsById[seg.reference.targetCardId])
    );
    const rejection = validateSegments(liveRefSegments, cardId, existing.profileId, this.cardsById);
    if (rejection) {
      return { ok: false, error: formatRejectionDetailed(rejection) };
    }

    const restoredImageId =
      rev.snapshot.imageAssetId && this.imageStore.hasAsset(rev.snapshot.imageAssetId)
        ? rev.snapshot.imageAssetId
        : null;
    let restored: Card = {
      ...existing,
      title: rev.snapshot.title || existing.title,
      cardDescription: rev.snapshot.cardDescription,
      segments: normalizedSegments,
      labelMode: rev.snapshot.labelMode === 'image' && !restoredImageId ? 'text' : rev.snapshot.labelMode,
      showTitleOnCard: rev.snapshot.showTitleOnCard,
      symbolName: rev.snapshot.symbolName,
      imageAssetId: restoredImageId,
      terminalDirectory: rev.snapshot.terminalDirectory,
      terminalCommand: rev.snapshot.terminalCommand,
      terminalShell: rev.snapshot.terminalShell,
      showMiniTerminalOnCard: rev.snapshot.showMiniTerminalOnCard,
      browserURL: rev.snapshot.browserURL,
      presets: rev.snapshot.presets !== undefined ? rev.snapshot.presets : existing.presets,
      typePayload: rev.snapshot.typePayload !== undefined ? rev.snapshot.typePayload : existing.typePayload,
      backgroundColorHex: normalizeHex(rev.snapshot.backgroundColorHex),
      foregroundColorHex: normalizeHex(rev.snapshot.foregroundColorHex),
      darkBackgroundColorHex: rev.snapshot.darkBackgroundColorHex
        ? normalizeHex(rev.snapshot.darkBackgroundColorHex)
        : null,
      darkForegroundColorHex: rev.snapshot.darkForegroundColorHex
        ? normalizeHex(rev.snapshot.darkForegroundColorHex)
        : null,
      colorPresetId: rev.snapshot.colorPresetId,
      updatedAt: formatIso8601UtcSeconds(),
    };

    // Validate all live outgoing payload references (`ai_task`, `launcher`, `checklist`, `macro`) against cycles/cross-profile
    const livePayloadTargets = getOutgoingReferencedCardIds(restored).filter((id) => Boolean(this.cardsById[id]));
    const requireProse = restored.cardType === 'ai_task' || restored.cardType === 'launcher';
    const payloadRejection = validateOutgoingCardReferences(
      livePayloadTargets,
      cardId,
      existing.profileId,
      this.cardsById,
      requireProse
    );
    if (payloadRejection) {
      return { ok: false, error: formatRejectionDetailed(payloadRejection) };
    }
    // Strip any dangling references pointing to permanently deleted cards so restored card stays clean
    for (const refId of getOutgoingReferencedCardIds(restored)) {
      if (!this.cardsById[refId]) {
        restored = stripReferencesToCard(restored, refId);
      }
    }
    restored = { ...restored, segments: normalizeSegments(restored.segments) };

    this.removeCardBacklinks(existing);
    this.addCardBacklinks(restored);
    this.cardsById[cardId] = restored;
    this.sqlite.runInTransaction(() => {
      // Always capture a safety `pre_restore` snapshot before rolling back card content
      this.recordRevisionIfApplicable(existing, 'pre_restore', null);
      this.sqlite!.upsertCardRow(restored);
      this.recordActivity(restored.profileId, 'version_restored', restored.id, restored.title);
      this.enqueueSyncMutation(
        'card',
        restored.id,
        'upsert',
        ['title', 'cardDescription', 'segments', 'terminalConfig', 'browserConfig', 'presets', 'typePayload', 'appearance'],
        restored,
        this.sqlite!.getCardServerRev(restored.id)
      );
    });
    this.emitDelta({ kind: 'cardUpserted', card: restored });
    return { ok: true };
  }

  public restoreTrashItem(trashId: string): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Trash requires SQLite storage.' };
    const item = this.sqlite.getTrashItemById(trashId);
    if (!item) return { ok: false, error: 'Deleted item not found or expired.' };

    if (item.itemType === 'card') {
      const planErr = this.checkPlanCapacity({ addCards: 1 });
      if (planErr) return { ok: false, error: planErr.message, planLimitViolation: planErr.violation };
      let parsed: unknown;
      try {
        parsed = JSON.parse(item.snapshotJSON);
      } catch {
        return { ok: false, error: 'Deleted card snapshot is unreadable.' };
      }
      const decoded = decodeCard(parsed);
      if (!decoded) return { ok: false, error: 'Deleted card snapshot is invalid.' };

      const targetProfileId = this.profiles.some((p) => p.id === decoded.profileId)
        ? decoded.profileId
        : this.activeProfileId;
      const cardId = this.cardsById[decoded.id] ? newUpperUUID() : decoded.id;
      const nextZ = (this.maxZByProfile.get(targetProfileId) ?? 0) + 1;
      const restoredImageId =
        decoded.imageAssetId && this.imageStore.hasAsset(decoded.imageAssetId) ? decoded.imageAssetId : null;
      // Strip any cross-profile or dangling references when restoring into a different workspace
      // (or when a previously referenced card no longer exists in `targetProfileId`).
      let cleanedCard: Card = decoded;
      const targetProfileCardIds = this.cardIdsByProfile.get(targetProfileId) ?? new Set<string>();
      for (const refId of getOutgoingReferencedCardIds(decoded)) {
        if (!targetProfileCardIds.has(refId) || refId === cardId) {
          cleanedCard = stripReferencesToCard(cleanedCard, refId);
        }
      }
      const restored: Card = {
        ...cleanedCard,
        id: cardId,
        profileId: targetProfileId,
        imageAssetId: restoredImageId,
        labelMode: cleanedCard.labelMode === 'image' && !restoredImageId ? 'text' : cleanedCard.labelMode,
        segments: normalizeSegments(cleanedCard.segments),
        zIndex: nextZ,
        updatedAt: formatIso8601UtcSeconds(),
      };
      this.cardsById[restored.id] = restored;
      this.indexCardAdd(restored);
      this.sqlite.runInTransaction(() => {
        this.sqlite!.upsertCardRow(restored);
        this.sqlite!.deleteTrashItem(trashId);
        this.recordActivity(restored.profileId, 'card_restored', restored.id, restored.title);
        this.enqueueSyncMutation('card', restored.id, 'upsert', ALL_CARD_FIELD_GROUPS, restored, 0);
      });
      this.emitDelta({ kind: 'cardUpserted', card: restored });
      return { ok: true, createdCardId: restored.id };
    }

    // Restore deleted workspace + its zones & cards (remapping any colliding card/zone IDs & internal references)
    let parsed: { profile?: unknown; zones?: unknown[]; cards?: unknown[] };
    try {
      parsed = JSON.parse(item.snapshotJSON) as { profile?: unknown; zones?: unknown[]; cards?: unknown[] };
    } catch {
      return { ok: false, error: 'Deleted workspace snapshot is unreadable.' };
    }
    const decodedProfile = decodeProfile(parsed.profile);
    if (!decodedProfile) return { ok: false, error: 'Deleted workspace snapshot is invalid.' };
    const decodedZones = (Array.isArray(parsed.zones) ? parsed.zones : [])
      .map(decodeSpatialZone)
      .filter((z): z is SpatialZone => z !== null);
    const decodedCards = (Array.isArray(parsed.cards) ? parsed.cards : [])
      .map(decodeCard)
      .filter((c): c is Card => c !== null);

    const planErr = this.checkPlanCapacity({
      addWorkspaces: 1,
      addCards: decodedCards.length,
    });
    if (planErr) return { ok: false, error: planErr.message, planLimitViolation: planErr.violation };

    const newProfileId = this.profiles.some((p) => p.id === decodedProfile.id)
      ? newUpperUUID()
      : decodedProfile.id;
    const maxOrder = this.profiles.reduce((m, p) => Math.max(m, p.creationOrder), -1);
    const restoredProfile: Profile = {
      ...decodedProfile,
      id: newProfileId,
      creationOrder: maxOrder + 1,
    };

    const cardIdMap = new Map<string, string>();
    for (const c of decodedCards) {
      cardIdMap.set(c.id, this.cardsById[c.id] ? newUpperUUID() : c.id);
    }
    const profileIdMap = new Map<string, string>([[decodedProfile.id, newProfileId]]);
    const now = formatIso8601UtcSeconds();
    const restoredCards: Card[] = decodedCards.map((c) => {
      const cid = cardIdMap.get(c.id)!;
      const img = c.imageAssetId && this.imageStore.hasAsset(c.imageAssetId) ? c.imageAssetId : null;
      const remapped = remapCardReferences(c, cardIdMap, profileIdMap);
      return {
        ...remapped,
        id: cid,
        profileId: newProfileId,
        imageAssetId: img,
        labelMode: c.labelMode === 'image' && !img ? 'text' : c.labelMode,
        segments: normalizeSegments(remapped.segments),
        updatedAt: now,
      };
    });
    const restoredZones: SpatialZone[] = decodedZones.map((z) => ({
      ...z,
      id: this.zonesById[z.id] ? newUpperUUID() : z.id,
      profileId: newProfileId,
      minimizedCardIds: (z.minimizedCardIds ?? []).map((id) => cardIdMap.get(id) ?? id),
      updatedAt: now,
    }));

    this.profiles = [...this.profiles, restoredProfile];
    for (const z of restoredZones) {
      this.zonesById[z.id] = z;
    }
    for (const restoredCard of restoredCards) {
      this.cardsById[restoredCard.id] = restoredCard;
    }
    this.rebuildIndexes();
    this.activeProfileId = restoredProfile.id;
    this.localSettings = { ...this.localSettings, lastSelectedProfileId: restoredProfile.id };

    this.sqlite.runInTransaction(() => {
      this.sqlite!.upsertProfileRow(restoredProfile);
      this.enqueueSyncMutation(
        'workspace',
        restoredProfile.id,
        'upsert',
        ['name', 'creationOrder', 'masterListFrame', 'appBindings', 'themeSettings'],
        restoredProfile,
        0
      );
      for (const z of restoredZones) {
        this.sqlite!.upsertZoneRow(z);
        this.enqueueSyncMutation('zone', z.id, 'upsert', [...ZONE_SYNC_FIELD_GROUPS], z, 0);
      }
      for (const restoredCard of restoredCards) {
        this.sqlite!.upsertCardRow(restoredCard);
        this.enqueueSyncMutation('card', restoredCard.id, 'upsert', ALL_CARD_FIELD_GROUPS, restoredCard, 0);
      }
      this.sqlite!.deleteTrashItem(trashId);
      this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
      this.recordActivity(restoredProfile.id, 'workspace_restored', null, restoredProfile.name);
    });
    this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });
    return { ok: true, createdProfileId: restoredProfile.id };
  }

  public deleteTrashItemPermanently(trashId: string): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Trash requires SQLite storage.' };
    this.sqlite.runInTransaction(() => {
      const existing = this.sqlite!.getTrashItemById(trashId);
      if (existing) {
        this.enqueueSyncMutation('trash', existing.id, 'delete', ['purged'], {}, 0);
      }
      this.sqlite!.deleteTrashItem(trashId);
    });
    this.pruneUnusedImages();
    return { ok: true };
  }

  public emptyTrash(profileId?: string): WorkspaceMutationResult {
    if (!this.sqlite) return { ok: false, error: 'Trash requires SQLite storage.' };
    this.sqlite.runInTransaction(() => {
      const itemsToPurge = this.sqlite!
        .fetchTrashItems(profileId)
        .filter((item) => !profileId || item.profileId === profileId);
      for (const item of itemsToPurge) {
        this.enqueueSyncMutation('trash', item.id, 'delete', ['purged'], {}, 0);
      }
      this.sqlite!.emptyTrash(profileId);
    });
    this.pruneUnusedImages();
    return { ok: true };
  }

  // MARK: - Stage 3 `.summon.json` Atomic Import Commit (All 3 Modes)

  public commitValidatedImport(
    payload: ValidatedImportPayload,
    options: ImportOptions
  ): ImportCommitResult {
    const { envelope } = payload;

    // Validate mode eligibility & Summon Free plan limits BEFORE staging any embedded PNG files to disk
    if (options.mode === 'replaceWorkspace' && !payload.summary.canReplaceWorkspace) {
      throw new WorkspaceExchangeError(
        'invalidFormat',
        'Replace Entire Workspace is only available for full workspace exports.'
      );
    }
    const replacesEmptyDefault =
      options.mode === 'importAsNewProfiles' &&
      Boolean(this.hooks.enforcePlanLimits) &&
      !Boolean(this.hooks.hasLocalPro?.()) &&
      envelope.profiles.length === 1 &&
      shouldReplaceEmptySingleWorkspace({
        profileCount: this.profiles.length,
        activeCardCount: this.totalCardCount,
      });
    const preflightPlanErr =
      options.mode === 'replaceWorkspace' || replacesEmptyDefault
        ? this.checkPlanCapacity({
            activeWorkspaces: 0,
            activeCards: 0,
            addWorkspaces: envelope.profiles.length,
            addCards: envelope.cards.length,
          })
        : options.mode === 'addIntoActiveProfile'
          ? this.checkPlanCapacity({ addWorkspaces: 0, addCards: envelope.cards.length })
          : this.checkPlanCapacity({
              addWorkspaces: envelope.profiles.length,
              addCards: envelope.cards.length,
            });
    if (preflightPlanErr) {
      throw new WorkspaceExchangeError('invalidFormat', preflightPlanErr.message, preflightPlanErr.violation);
    }

    // Stage 3A: Sanitize & stage all embedded PNGs + File Board Managed Vault files
    const staged = stageEmbeddedImages(envelope.embeddedAssets, this.imageStore);
    const stagedVault = stageEmbeddedVaultAssets(envelope.embeddedVaultAssets, this.imageStore);

    const remapAsset = (assetId: string | null): string | null => {
      if (!assetId) return null;
      return staged.assetIdRemap[assetId] ?? (this.imageStore.hasAsset(assetId) ? assetId : null);
    };

    const remapVaultPayload = (card: Card): Card => {
      if (card.cardType !== 'file_board' || !card.typePayload) return card;
      const payload = card.typePayload as FileBoardPayload;
      return {
        ...card,
        typePayload: {
          ...payload,
          items: (payload.items ?? []).map((item) => {
            if (item.mode !== 'managed' || !item.assetSha256) return item;
            const mapped = stagedVault.assetIdRemap[item.assetSha256] ?? item.assetSha256;
            return { ...item, assetSha256: mapped };
          }),
        },
      };
    };

    const now = formatIso8601UtcSeconds();

    if (options.mode === 'replaceWorkspace') {
      // Mandatory pre-import backup (`summon.pre-import.sqlite` via VACUUM INTO or `store.pre-import.bak`) before mutating live state!
      try {
        if (this.sqlite) {
          this.sqlite.vacuumInto();
        } else {
          this.persistence.writePreImportBackupSync(this.getPortableSnapshot());
        }
      } catch (err) {
        throw new WorkspaceExchangeError(
          'preImportBackupFailed',
          `Could not save a pre-import safety backup (${err instanceof Error ? err.message : String(err)}). Import cancelled; your workspace was not changed.`
        );
      }

      this.hooks.onTerminateAllSessions?.();

      const prevProfileIds = this.profiles.map((p) => ({
        id: p.id,
        rev: this.sqlite ? this.sqlite.getProfileServerRev(p.id) : 0,
      }));
      const prevZoneIds = Object.keys(this.zonesById).map((id) => ({
        id,
        rev: this.sqlite ? this.sqlite.getZoneServerRev(id) : 0,
      }));
      const prevCardIds = Object.keys(this.cardsById).map((id) => ({
        id,
        rev: this.sqlite ? this.sqlite.getCardServerRev(id) : 0,
      }));
      const prevThemeIds = this.portableSettings.customThemes.map((t) => ({
        id: t.id,
        rev: this.sqlite ? this.sqlite.getCustomThemeServerRev(t.id) : 0,
      }));

      const nextProfiles = [...envelope.profiles].sort((a, b) => a.creationOrder - b.creationOrder);
      const nextZonesById: Record<string, SpatialZone> = {};
      for (const z of envelope.zones ?? []) {
        nextZonesById[z.id] = { ...z };
      }
      const nextCardsById: Record<string, Card> = {};
      for (const card of envelope.cards) {
        const mappedImg = remapAsset(card.imageAssetId);
        nextCardsById[card.id] = remapVaultPayload({
          ...card,
          imageAssetId: mappedImg,
          labelMode: card.labelMode === 'image' && !mappedImg ? 'text' : card.labelMode,
        });
      }

      let nextSettings = envelope.appearance
        ? { ...envelope.appearance }
        : { ...this.portableSettings };
      if (options.importCustomThemes) {
        nextSettings.customThemes = [...envelope.customThemes];
      } else {
        // Preserve existing custom themes when user leaves "Import custom themes" unchecked (macOS parity)
        nextSettings.customThemes = [...this.portableSettings.customThemes];
      }
      if (!options.applyImportedActiveTheme) {
        nextSettings.themeId = this.portableSettings.themeId;
        nextSettings.appearancePreference = this.portableSettings.appearancePreference;
        nextSettings.surfaceEffect = this.portableSettings.surfaceEffect;
        nextSettings.backdropTintLight = this.portableSettings.backdropTintLight;
        nextSettings.backdropTintDark = this.portableSettings.backdropTintDark;
        nextSettings.backdropBlurStyle = this.portableSettings.backdropBlurStyle;
        nextSettings.backdropBlurIntensity = this.portableSettings.backdropBlurIntensity;
        nextSettings.runningGlowColorHex = this.portableSettings.runningGlowColorHex;
        nextSettings.themeOverrides = this.portableSettings.themeOverrides;
        nextSettings.hasUnsavedThemeEdits = this.portableSettings.hasUnsavedThemeEdits;
      } else if (
        nextSettings.themeId.startsWith('custom-') &&
        !nextSettings.customThemes.some((t) => t.id === nextSettings.themeId)
      ) {
        nextSettings.themeId = DEFAULT_THEME_ID;
      }

      const prevActiveProfile = this.profiles.find((p) => p.id === this.activeProfileId) ?? this.profiles[0];
      const prevActiveTheme = resolveProfileThemeSettings(prevActiveProfile, this.portableSettings);
      const resolvedNextProfiles = nextProfiles.map((p) => {
        if (!options.applyImportedActiveTheme) {
          return { ...p, themeSettings: { ...prevActiveTheme, themeOverrides: { ...prevActiveTheme.themeOverrides } } };
        }
        const candidate = p.themeSettings
          ? { ...p.themeSettings }
          : envelope.appearance
            ? profileThemeSettingsFromPortable(envelope.appearance)
            : createDefaultProfileThemeSettings();
        if (
          candidate.themeId.startsWith('custom-') &&
          !nextSettings.customThemes.some((t) => t.id === candidate.themeId)
        ) {
          candidate.themeId = DEFAULT_THEME_ID;
        }
        return { ...p, themeSettings: candidate };
      });

      this.profiles = resolvedNextProfiles;
      this.zonesById = nextZonesById;
      this.cardsById = nextCardsById;
      this.rebuildIndexes();
      this.portableSettings = nextSettings;
      this.activeProfileId = resolvedNextProfiles[0].id;

      // Preserve LocalDeviceSettings untouched except pruning stale overrides/drafts & updating active profile
      this.pruneOrphanLocalEntries();
      this.localSettings = { ...this.localSettings, lastSelectedProfileId: this.activeProfileId };

      if (this.sqlite) {
        const survivingProfileIds = new Set(nextProfiles.map((p) => p.id));
        const survivingZoneIds = new Set(Object.keys(nextZonesById));
        const survivingCardIds = new Set(Object.keys(nextCardsById));
        const survivingThemeIds = new Set(nextSettings.customThemes.map((t) => t.id));
        this.sqlite.runInTransaction(() => {
          this.sqlite!.replaceWorkspaceAtomic(
            this.getPortableSnapshot(),
            this.localSettings,
            this.sqlite!.getSyncMetadata()
          );
          for (const old of prevCardIds) {
            if (!survivingCardIds.has(old.id)) {
              this.enqueueSyncMutation('card', old.id, 'delete', [], {}, old.rev);
            }
          }
          for (const old of prevZoneIds) {
            if (!survivingZoneIds.has(old.id)) {
              this.enqueueSyncMutation('zone', old.id, 'delete', [], {}, old.rev);
            }
          }
          for (const old of prevProfileIds) {
            if (!survivingProfileIds.has(old.id)) {
              this.enqueueSyncMutation('workspace', old.id, 'delete', [], {}, old.rev);
            }
          }
          for (const old of prevThemeIds) {
            if (!survivingThemeIds.has(old.id)) {
              this.enqueueSyncMutation('custom_theme', old.id, 'delete', [], {}, old.rev);
            }
          }
          for (const p of this.profiles) {
            this.enqueueSyncMutation(
              'workspace',
              p.id,
              'upsert',
              ['name', 'creationOrder', 'masterListFrame', 'appBindings', 'themeSettings'],
              p,
              this.sqlite!.getProfileServerRev(p.id)
            );
          }
          for (const z of Object.values(nextZonesById)) {
            this.enqueueSyncMutation(
              'zone',
              z.id,
              'upsert',
              [...ZONE_SYNC_FIELD_GROUPS],
              z,
              this.sqlite!.getZoneServerRev(z.id)
            );
          }
          for (const c of Object.values(nextCardsById)) {
            this.enqueueSyncMutation(
              'card',
              c.id,
              'upsert',
              ALL_CARD_FIELD_GROUPS,
              c,
              this.sqlite!.getCardServerRev(c.id)
            );
          }
          for (const ct of nextSettings.customThemes) {
            this.enqueueSyncMutation(
              'custom_theme',
              ct.id,
              'upsert',
              ['payload'],
              ct,
              this.sqlite!.getCustomThemeServerRev(ct.id)
            );
          }
          if (options.applyImportedActiveTheme) {
            this.enqueuePreferencesSyncMutation();
          }
        });
      } else {
        this.persistence.commitImmediateSync(this.getPortableSnapshot(), this.localSettings);
      }
      this.pruneUnusedImages();
      this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

      return {
        importedProfileCount: nextProfiles.length,
        importedCardCount: Object.keys(nextCardsById).length,
        importedImageCount: staged.importedCount + stagedVault.importedCount,
        skippedImageCount: staged.skippedCount + stagedVault.skippedCount,
        importedThemeCount: options.importCustomThemes ? envelope.customThemes.length : 0,
        firstImportedProfileId: nextProfiles[0]?.id ?? null,
      };
    }

    // Additive modes: allocate fresh uppercase UUIDs & remap `@` references safely
    let importedThemeCount = 0;
    const addedThemes: CustomTheme[] = [];
    const themeIdRemap = new Map<string, string>();
    let nextSettings = { ...this.portableSettings };

    if (options.importCustomThemes && envelope.customThemes.length > 0) {
      const existingNames = new Set(
        nextSettings.customThemes.map((t) => t.name.trim().toLowerCase())
      );
      const mergedThemes = [...nextSettings.customThemes];
      for (const theme of envelope.customThemes) {
        const newThemeId = `custom-${newUpperUUID()}`;
        const uniqueName = disambiguateImportedName(theme.name, existingNames);
        existingNames.add(uniqueName.toLowerCase());
        themeIdRemap.set(theme.id, newThemeId);
        const clonedTheme: CustomTheme = {
          ...theme,
          id: newThemeId,
          name: uniqueName,
          updatedAt: now,
        };
        mergedThemes.push(clonedTheme);
        addedThemes.push(clonedTheme);
        importedThemeCount += 1;
      }
      nextSettings.customThemes = mergedThemes;
    }

    const resolveImportedProfileTheme = (srcTheme?: ProfileThemeSettings | null): ProfileThemeSettings => {
      if (!options.applyImportedActiveTheme) {
        return createDefaultProfileThemeSettings();
      }
      let candidate: ProfileThemeSettings;
      if (srcTheme) {
        candidate = { ...srcTheme, themeOverrides: { ...srcTheme.themeOverrides } };
      } else if (envelope.appearance) {
        candidate = profileThemeSettingsFromPortable(envelope.appearance);
      } else if (addedThemes.length === 1) {
        return profileThemeSettingsFromCustomTheme(addedThemes[0]);
      } else {
        return createDefaultProfileThemeSettings();
      }
      const remappedId = themeIdRemap.get(candidate.themeId) ?? candidate.themeId;
      const matchedCustom = nextSettings.customThemes.find((t) => t.id === remappedId);
      if (matchedCustom) {
        if (!candidate.hasUnsavedThemeEdits) {
          return profileThemeSettingsFromCustomTheme(matchedCustom);
        }
        return { ...candidate, themeId: matchedCustom.id };
      }
      if (remappedId.startsWith('custom-')) {
        return { ...candidate, themeId: DEFAULT_THEME_ID };
      }
      return { ...candidate, themeId: remappedId };
    };

    if (options.applyImportedActiveTheme && envelope.appearance) {
      nextSettings = {
        ...nextSettings,
        appearancePreference: envelope.appearance.appearancePreference,
      };
    }

    const cardIdMap = new Map<string, string>();
    for (const card of envelope.cards) {
      cardIdMap.set(card.id, newUpperUUID());
    }

    if (options.mode === 'addIntoActiveProfile') {
      const targetProfileId = this.activeProfileId;
      let maxZ = this.maxZByProfile.get(targetProfileId) ?? 0;
      const insertedCards: Card[] = [];
      const insertedZones: SpatialZone[] = [];

      for (const z of envelope.zones ?? []) {
        const newZone: SpatialZone = {
          ...z,
          id: newUpperUUID(),
          profileId: targetProfileId,
          minimizedCardIds: (z.minimizedCardIds ?? []).map((id) => cardIdMap.get(id) ?? id),
          updatedAt: now,
        };
        this.zonesById[newZone.id] = newZone;
        insertedZones.push(newZone);
      }

      const activeProfileMap = new Map<string, string>();
      for (const srcProfile of envelope.profiles) {
        activeProfileMap.set(srcProfile.id, targetProfileId);
      }

      for (const card of envelope.cards) {
        const newId = cardIdMap.get(card.id)!;
        const mappedImg = remapAsset(card.imageAssetId);
        maxZ += 1;
        const remapped = remapVaultPayload(remapCardReferences(card, cardIdMap, activeProfileMap));
        const cloned: Card = {
          ...remapped,
          id: newId,
          profileId: targetProfileId,
          segments: normalizeSegments(remapped.segments),
          imageAssetId: mappedImg,
          labelMode: card.labelMode === 'image' && !mappedImg ? 'text' : card.labelMode,
          zIndex: maxZ,
          updatedAt: now,
        };
        this.cardsById[newId] = cloned;
        this.indexCardAdd(cloned);
        insertedCards.push(cloned);
      }

      let updatedActiveProfile: Profile | null = null;
      if (options.applyImportedActiveTheme) {
        const importedTheme = resolveImportedProfileTheme(envelope.profiles[0]?.themeSettings);
        this.profiles = this.profiles.map((p) => {
          if (p.id !== targetProfileId) return p;
          updatedActiveProfile = { ...p, themeSettings: importedTheme };
          return updatedActiveProfile;
        });
      }

      this.portableSettings = nextSettings;
      if (this.sqlite) {
        this.sqlite.runInTransaction(() => {
          if (updatedActiveProfile) {
            this.sqlite!.upsertProfileRow(updatedActiveProfile);
            this.enqueueSyncMutation(
              'workspace',
              updatedActiveProfile.id,
              'upsert',
              ['themeSettings'],
              updatedActiveProfile,
              this.sqlite!.getProfileServerRev(updatedActiveProfile.id)
            );
          }
          for (const z of insertedZones) {
            this.sqlite!.upsertZoneRow(z);
            this.enqueueSyncMutation('zone', z.id, 'upsert', [...ZONE_SYNC_FIELD_GROUPS], z, 0);
          }
          for (const card of insertedCards) {
            this.sqlite!.upsertCardRow(card);
            this.enqueueSyncMutation('card', card.id, 'upsert', ALL_CARD_FIELD_GROUPS, card, 0);
          }
          for (const ct of addedThemes) {
            this.sqlite!.upsertCustomThemeRow(ct);
            this.enqueueSyncMutation('custom_theme', ct.id, 'upsert', ['payload'], ct, 0);
          }
          if (addedThemes.length > 0 || options.applyImportedActiveTheme) {
            this.sqlite!.savePortableSettingsRow(this.portableSettings);
            if (options.applyImportedActiveTheme) {
              this.enqueuePreferencesSyncMutation();
            }
          }
        });
      } else {
        this.markDirty({ portable: true });
      }
      this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

      return {
        importedProfileCount: 0,
        importedCardCount: insertedCards.length,
        importedImageCount: staged.importedCount + stagedVault.importedCount,
        skippedImageCount: staged.skippedCount + stagedVault.skippedCount,
        importedThemeCount,
        firstImportedProfileId: targetProfileId,
      };
    }

    // Default Mode: importAsNewProfiles (replaces single empty default board cleanly in place on Summon Free)
    const replacedPlaceholderId =
      replacesEmptyDefault && this.profiles.length === 1 ? this.profiles[0].id : null;
    if (replacedPlaceholderId) {
      this.cardIdsByProfile.delete(replacedPlaceholderId);
      this.maxZByProfile.delete(replacedPlaceholderId);
    }
    const survivingProfiles = replacedPlaceholderId ? [] : this.profiles;
    const existingProfileNames = new Set(survivingProfiles.map((p) => p.name.trim().toLowerCase()));
    let nextOrder = survivingProfiles.reduce((m, p) => Math.max(m, p.creationOrder), -1) + 1;
    const profileIdMap = new Map<string, string>();
    const createdProfiles: Profile[] = [];

    for (const srcProfile of [...envelope.profiles].sort((a, b) => a.creationOrder - b.creationOrder)) {
      const newProfileId = newUpperUUID();
      const uniqueName = disambiguateImportedName(srcProfile.name, existingProfileNames);
      existingProfileNames.add(uniqueName.toLowerCase());
      profileIdMap.set(srcProfile.id, newProfileId);
      createdProfiles.push({
        ...srcProfile,
        id: newProfileId,
        name: uniqueName,
        creationOrder: nextOrder++,
        themeSettings: resolveImportedProfileTheme(srcProfile.themeSettings),
      });
    }

    const insertedZones: SpatialZone[] = [];
    for (const z of envelope.zones ?? []) {
      const newProfileId = profileIdMap.get(z.profileId);
      if (!newProfileId) continue;
      const newZone: SpatialZone = {
        ...z,
        id: newUpperUUID(),
        profileId: newProfileId,
        minimizedCardIds: (z.minimizedCardIds ?? []).map((id) => cardIdMap.get(id) ?? id),
        updatedAt: now,
      };
      this.zonesById[newZone.id] = newZone;
      insertedZones.push(newZone);
    }

    const insertedCards: Card[] = [];
    for (const card of envelope.cards) {
      const newProfileId = profileIdMap.get(card.profileId);
      if (!newProfileId) continue;
      const newId = cardIdMap.get(card.id)!;
      const mappedImg = remapAsset(card.imageAssetId);
      const remapped = remapVaultPayload(remapCardReferences(card, cardIdMap, profileIdMap));
      const cloned: Card = {
        ...remapped,
        id: newId,
        profileId: newProfileId,
        segments: normalizeSegments(remapped.segments),
        imageAssetId: mappedImg,
        labelMode: card.labelMode === 'image' && !mappedImg ? 'text' : card.labelMode,
        updatedAt: now,
      };
      this.cardsById[newId] = cloned;
      this.indexCardAdd(cloned);
      insertedCards.push(cloned);
    }

    this.profiles = [...survivingProfiles, ...createdProfiles];
    this.portableSettings = nextSettings;
    const firstImportedProfileId = createdProfiles[0]?.id ?? this.activeProfileId;
    this.activeProfileId = firstImportedProfileId;
    this.localSettings = { ...this.localSettings, lastSelectedProfileId: firstImportedProfileId };

    if (this.sqlite) {
      this.sqlite.runInTransaction(() => {
        if (replacedPlaceholderId) {
          this.sqlite!.deleteProfileRow(replacedPlaceholderId);
        }
        for (const p of createdProfiles) {
          this.sqlite!.upsertProfileRow(p);
          this.enqueueSyncMutation(
            'workspace',
            p.id,
            'upsert',
            ['name', 'creationOrder', 'masterListFrame', 'appBindings', 'themeSettings'],
            p,
            0
          );
        }
        for (const z of insertedZones) {
          this.sqlite!.upsertZoneRow(z);
          this.enqueueSyncMutation('zone', z.id, 'upsert', [...ZONE_SYNC_FIELD_GROUPS], z, 0);
        }
        for (const card of insertedCards) {
          this.sqlite!.upsertCardRow(card);
          this.enqueueSyncMutation('card', card.id, 'upsert', ALL_CARD_FIELD_GROUPS, card, 0);
        }
        for (const ct of addedThemes) {
          this.sqlite!.upsertCustomThemeRow(ct);
          this.enqueueSyncMutation('custom_theme', ct.id, 'upsert', ['payload'], ct, 0);
        }
        if (addedThemes.length > 0 || options.applyImportedActiveTheme) {
          this.sqlite!.savePortableSettingsRow(this.portableSettings);
          if (options.applyImportedActiveTheme) {
            this.enqueuePreferencesSyncMutation();
          }
        }
        this.sqlite!.saveLocalDeviceSettingsRow(this.localSettings);
      });
    } else {
      this.markDirty({ portable: true, local: true });
    }
    this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

    return {
      importedProfileCount: createdProfiles.length,
      importedCardCount: insertedCards.length,
      importedImageCount: staged.importedCount + stagedVault.importedCount,
      skippedImageCount: staged.skippedCount + stagedVault.skippedCount,
      importedThemeCount,
      firstImportedProfileId,
    };
  }

  // MARK: - O(1) Derived Indexes & Internal Helpers

  private rebuildIndexes(): void {
    this.maxZByProfile.clear();
    this.cardCountByProfile.clear();
    this.cardIdsByProfile.clear();
    this.backlinksByTarget.clear();
    this.totalCardCount = 0;
    for (const card of Object.values(this.cardsById)) {
      this.indexCardAdd(card);
    }
  }

  private indexCardAdd(card: Card): void {
    const prevMax = this.maxZByProfile.get(card.profileId) ?? 0;
    if (card.zIndex > prevMax) {
      this.maxZByProfile.set(card.profileId, card.zIndex);
    }
    this.cardCountByProfile.set(card.profileId, (this.cardCountByProfile.get(card.profileId) ?? 0) + 1);
    let ids = this.cardIdsByProfile.get(card.profileId);
    if (!ids) {
      ids = new Set<string>();
      this.cardIdsByProfile.set(card.profileId, ids);
    }
    ids.add(card.id);
    this.totalCardCount += 1;
    this.addCardBacklinks(card);
  }

  private indexCardRemove(card: Card): void {
    const prevCount = this.cardCountByProfile.get(card.profileId) ?? 0;
    if (prevCount <= 1) {
      this.cardCountByProfile.delete(card.profileId);
    } else {
      this.cardCountByProfile.set(card.profileId, prevCount - 1);
    }
    const ids = this.cardIdsByProfile.get(card.profileId);
    if (ids) {
      ids.delete(card.id);
      if (ids.size === 0) {
        this.cardIdsByProfile.delete(card.profileId);
      }
    }
    this.totalCardCount = Math.max(0, this.totalCardCount - 1);
    this.removeCardBacklinks(card);
    this.backlinksByTarget.delete(card.id);
  }

  private addCardBacklinks(card: Card): void {
    for (const targetId of getOutgoingReferencedCardIds(card)) {
      if (targetId === card.id) continue;
      let parents = this.backlinksByTarget.get(targetId);
      if (!parents) {
        parents = new Map<string, number>();
        this.backlinksByTarget.set(targetId, parents);
      }
      parents.set(card.id, (parents.get(card.id) ?? 0) + 1);
    }
  }

  private removeCardBacklinks(card: Card): void {
    for (const targetId of getOutgoingReferencedCardIds(card)) {
      const parents = this.backlinksByTarget.get(targetId);
      if (!parents) continue;
      parents.delete(card.id);
      if (parents.size === 0) {
        this.backlinksByTarget.delete(targetId);
      }
    }
  }

  private getDirectParentCards(targetCardId: string, profileId: string): Card[] {
    const parents = this.backlinksByTarget.get(targetCardId);
    if (!parents || parents.size === 0) return [];
    const out: Card[] = [];
    for (const parentId of parents.keys()) {
      const parent = this.cardsById[parentId];
      if (parent && parent.profileId === profileId && parent.id !== targetCardId) {
        out.push(parent);
      }
    }
    return out;
  }

  private resolveInitialActiveProfileId(): string {
    const saved = this.localSettings.lastSelectedProfileId;
    if (saved && this.profiles.some((p) => p.id === saved)) {
      return saved;
    }
    return this.profiles[0]?.id ?? '';
  }

  private pruneOrphanLocalEntries(): boolean {
    let changed = false;
    const nextOverrides: LocalDeviceSettings['cardLocalOverrides'] = {};
    for (const [cardId, override] of Object.entries(this.localSettings.cardLocalOverrides)) {
      if (this.cardsById[cardId] && !isCardLocalOverrideEmpty(override)) {
        nextOverrides[cardId] = override;
      } else {
        changed = true;
      }
    }
    const nextDrafts = this.localSettings.drafts.filter((d) => Boolean(this.cardsById[d.cardId]));
    if (nextDrafts.length !== this.localSettings.drafts.length) {
      changed = true;
    }
    if (changed) {
      this.localSettings = {
        ...this.localSettings,
        cardLocalOverrides: nextOverrides,
        drafts: nextDrafts,
      };
    }
    return changed;
  }

  private pruneUnusedImages(): void {
    const referenced = new Set<string>();
    for (const card of Object.values(this.cardsById)) {
      for (const assetId of getReferencedAssetIds(card)) {
        if (isValidAssetId(assetId)) {
          referenced.add(assetId);
        }
      }
    }
    // Never prune images or Managed Vault files still referenced by Version History revisions, 30-day Trash, or Sync Outbox
    if (this.sqlite) {
      for (const id of this.sqlite.allReferencedImageAssetIds()) {
        referenced.add(id);
      }
    }
    this.imageStore.pruneUnusedAssets(referenced);
  }

  private checkPlanCapacity(params: {
    activeWorkspaces?: number;
    activeCards?: number;
    addWorkspaces?: number;
    addCards?: number;
  }): { violation: 'workspaces' | 'cards'; message: string } | null {
    const violation = evaluatePlanCapacity({
      hasLocalPro: Boolean(this.hooks.hasLocalPro?.()),
      enforcePlanLimits: Boolean(this.hooks.enforcePlanLimits),
      activeWorkspaces: params.activeWorkspaces ?? this.profiles.length,
      activeCards: params.activeCards ?? this.totalCardCount,
      addWorkspaces: params.addWorkspaces ?? 0,
      addCards: params.addCards ?? 0,
    });
    return violation ? { violation, message: formatPlanLimitError(violation) } : null;
  }

  private recordRevisionIfApplicable(
    card: Card,
    kind: 'auto' | 'named' | 'pre_restore',
    label: string | null
  ): CardRevisionRecord | null {
    if (!this.sqlite) return null;
    return this.sqlite.recordCardRevision(
      card,
      kind,
      label,
      Boolean(this.hooks.hasLocalPro?.()),
      Boolean(this.hooks.hasCloudSync?.())
    );
  }

  private recordActivity(
    profileId: string,
    eventType: WorkspaceActivityRecord['eventType'],
    targetCardId: string | null,
    targetTitle: string
  ): void {
    if (!this.sqlite) return;
    this.sqlite.insertActivity({
      id: newUpperUUID(),
      profileId,
      actorDeviceName: os.hostname(),
      eventType,
      targetCardId,
      targetTitle,
      createdAtMs: Date.now(),
    });
  }

  private enqueuePreferencesSyncMutation(): void {
    if (!this.sqlite || !this.hooks.isSyncOutboxEnabled?.()) return;
    const meta = this.sqlite.getSyncMetadata();
    const ergonomics = {
      editorFrame: this.portableSettings.editorFrame,
      recentCardTypes: this.portableSettings.recentCardTypes,
    };
    const activeAppearance = meta.syncActiveAppearance
      ? { ...this.portableSettings, customThemes: [] }
      : undefined;
    const shortcutsByOS = meta.shortcutLocalOverride ? undefined : this.localSettings.shortcutsByOS;
    const changedFields: string[] = ['ergonomics'];
    if (activeAppearance !== undefined) changedFields.push('activeAppearance');
    if (shortcutsByOS !== undefined) changedFields.push('shortcutsByOS');
    const payload: Record<string, unknown> = { ergonomics };
    if (activeAppearance !== undefined) payload.activeAppearance = activeAppearance;
    if (shortcutsByOS !== undefined) payload.shortcutsByOS = shortcutsByOS;

    this.enqueueSyncMutation(
      'preferences',
      'singleton',
      'upsert',
      changedFields,
      payload,
      this.sqlite.getPortableSettingsServerRev()
    );
  }

  private enqueueSyncMutation(
    entityType: 'card',
    entityId: string,
    operation: 'upsert' | 'delete',
    changedFields: readonly CardFieldGroup[],
    payload: unknown,
    baseRev: number
  ): void;
  private enqueueSyncMutation(
    entityType: 'workspace',
    entityId: string,
    operation: 'upsert' | 'delete',
    changedFields: readonly WorkspaceFieldGroup[],
    payload: unknown,
    baseRev: number
  ): void;
  private enqueueSyncMutation(
    entityType: 'custom_theme',
    entityId: string,
    operation: 'upsert' | 'delete',
    changedFields: readonly ('payload')[],
    payload: unknown,
    baseRev: number
  ): void;
  private enqueueSyncMutation(
    entityType: 'zone',
    entityId: string,
    operation: 'upsert' | 'delete',
    changedFields: readonly string[],
    payload: unknown,
    baseRev: number
  ): void;
  private enqueueSyncMutation(
    entityType: 'preferences' | 'revision' | 'trash',
    entityId: string,
    operation: SyncMutationOperation,
    changedFields: readonly string[],
    payload: unknown,
    baseRev: number
  ): void;
  private enqueueSyncMutation(
    entityType: SyncEntityType,
    entityId: string,
    operation: SyncMutationOperation,
    changedFields: readonly string[],
    payload: unknown,
    baseRev: number
  ): void {
    if (!this.sqlite || !this.hooks.isSyncOutboxEnabled?.()) return;
    this.sqlite.enqueueOutbox({
      mutationId: newUpperUUID(),
      entityType,
      entityId,
      operation,
      changedFields: [...changedFields],
      payloadJSON: JSON.stringify(payload),
      baseRev,
      clientTimestampMs: Date.now(),
      retryCount: 0,
      nextRetryAtMs: 0,
    });
  }

  private markDirty(flags: { portable?: boolean; local?: boolean }): void {
    const portableSnapshot = flags.portable ? this.getPortableSnapshot() : undefined;
    const localSnapshot = flags.local ? { ...this.localSettings } : undefined;

    void this.persistence.enqueueSave({
      portable: portableSnapshot,
      local: localSnapshot,
    });
  }

  private emitDelta(delta: WorkspaceDeltaEvent): void {
    for (const listener of this.deltaListeners) {
      listener(delta);
    }
  }
}

function detectChangedCardFieldGroups(
  patch: Extract<WorkspaceMutation, { type: 'updateCard' }>['patch']
): CardFieldGroup[] {
  const groups = new Set<CardFieldGroup>();
  if (patch.title !== undefined) groups.add('title');
  if (patch.cardDescription !== undefined) groups.add('cardDescription');
  if (patch.segments !== undefined) groups.add('segments');
  if (
    patch.terminalDirectory !== undefined ||
    patch.terminalCommand !== undefined ||
    patch.terminalShell !== undefined ||
    patch.showMiniTerminalOnCard !== undefined
  ) {
    groups.add('terminalConfig');
  }
  if (patch.browserURL !== undefined || patch.browserExpandedFrame !== undefined) {
    groups.add('browserConfig');
  }
  if (patch.presets !== undefined) {
    groups.add('presets');
  }
  if (patch.typePayload !== undefined) {
    groups.add('typePayload');
  }
  if (
    patch.labelMode !== undefined ||
    patch.showTitleOnCard !== undefined ||
    patch.symbolName !== undefined ||
    patch.imageAssetId !== undefined ||
    patch.backgroundColorHex !== undefined ||
    patch.foregroundColorHex !== undefined ||
    patch.darkBackgroundColorHex !== undefined ||
    patch.darkForegroundColorHex !== undefined ||
    patch.colorPresetId !== undefined ||
    patch.appearance !== undefined
  ) {
    groups.add('appearance');
  }
  if (
    patch.frame !== undefined ||
    patch.zIndex !== undefined ||
    patch.isDedicatedVisible !== undefined ||
    patch.hasBeenDisplayedOnCanvas !== undefined
  ) {
    groups.add('frame');
  }
  return [...groups];
}

function disambiguateImportedName(baseName: string, existingLowercase: ReadonlySet<string>): string {
  const trimmed = baseName.trim() || 'Imported';
  if (!existingLowercase.has(trimmed.toLowerCase())) {
    return trimmed;
  }
  const firstCandidate = `${trimmed} (Imported)`;
  if (!existingLowercase.has(firstCandidate.toLowerCase())) {
    return firstCandidate;
  }
  let counter = 2;
  while (existingLowercase.has(`${trimmed} (Imported ${counter})`.toLowerCase())) {
    counter += 1;
  }
  return `${trimmed} (Imported ${counter})`;
}
