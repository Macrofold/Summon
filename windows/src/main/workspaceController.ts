// Main-Process Single Semantic Mutation Owner (1:1 mirror of macOS CanvasStore.swift).
// Owns authoritative portable + local state, independent dirty flags for store.json vs local.json,
// compact delta event broadcasts to all renderer windows + Tray, and atomic 3-mode `.summon.json` import commits.

import { defaultMasterListFrame, nextNewCardFrame } from '../shared/geometryAdapter';
import {
  HotkeyRegistrationStatus,
  StoreHealthState,
  WorkspaceBootstrapState,
  WorkspaceDeltaEvent,
  WorkspaceMutation,
  WorkspaceMutationResult,
} from '../shared/ipcContract';
import { directParentsOf } from '../shared/referenceGraph';
import {
  ALL_CARD_TYPES,
  CURRENT_SCHEMA_VERSION,
  Card,
  CardDraft,
  CardType,
  CustomTheme,
  ImportCommitResult,
  ImportOptions,
  LocalDeviceSettings,
  PortableSettings,
  PortableStoreSnapshot,
  Profile,
  ValidatedImportPayload,
  CARD_TYPE_META,
  clampNumber,
  formatIso8601UtcSeconds,
  isCardLocalOverrideEmpty,
  isValidAssetId,
  newUpperUUID,
  normalizeSegments,
} from '../shared/types';
import { CARD_COLOR_PRESETS, PRESET_PORCELAIN, normalizeHex } from '../shared/colorPalette';
import { ImageAssetStore } from './persistence/imageAssetStore';
import { StorePersistence } from './persistence/storePersistence';
import { WorkspaceExchangeError, stageEmbeddedImages } from './persistence/workspaceExchange';

export type DeltaListener = (delta: WorkspaceDeltaEvent) => void;
export type HealthListener = (health: StoreHealthState) => void;

export interface WorkspaceControllerHooks {
  onTerminateTerminal?: (cardId: string) => void;
  onCloseBrowser?: (cardId: string) => void;
  onTerminateAllSessions?: () => void;
  onLocalSettingsSideEffects?: (local: LocalDeviceSettings, prev: LocalDeviceSettings) => void;
}

export class WorkspaceController {
  public readonly persistence: StorePersistence;
  public readonly imageStore: ImageAssetStore;

  private profiles: Profile[] = [];
  private cardsById: Record<string, Card> = {};
  private portableSettings!: PortableSettings;
  private localSettings!: LocalDeviceSettings;
  private activeProfileId = '';
  private health: StoreHealthState;
  private portableUnknownFields?: Record<string, unknown>;

  private storeDirty = false;
  private localDirty = false;

  private readonly deltaListeners = new Set<DeltaListener>();
  private readonly healthListeners = new Set<HealthListener>();
  private readonly hooks: WorkspaceControllerHooks;

  private systemColorScheme: 'light' | 'dark' = 'dark';
  private reducedMotion = false;
  private highContrast = false;
  private hotkeyStatus: HotkeyRegistrationStatus = {
    accelerator: 'Control+Space',
    registered: false,
    conflictMessage: null,
    suggestedAlternates: ['Alt+Space', 'Control+Shift+Space', 'Control+Alt+S'],
  };

  constructor(
    persistence: StorePersistence,
    imageStore: ImageAssetStore,
    hooks: WorkspaceControllerHooks = {}
  ) {
    this.persistence = persistence;
    this.imageStore = imageStore;
    this.hooks = hooks;

    const loaded = persistence.loadAll();
    this.profiles = loaded.portable.profiles.sort((a, b) => a.creationOrder - b.creationOrder);
    this.cardsById = {};
    for (const c of loaded.portable.cards) {
      this.cardsById[c.id] = c;
    }
    this.portableSettings = loaded.portable.settings;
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
  }): void {
    this.systemColorScheme = opts.colorScheme;
    this.reducedMotion = opts.reducedMotion;
    this.highContrast = opts.highContrast;
  }

  public setHotkeyStatus(status: HotkeyRegistrationStatus): void {
    this.hotkeyStatus = status;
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
    return {
      profiles: [...this.profiles],
      cards: Object.values(this.cardsById),
      settings: this.portableSettings,
      local: this.localSettings,
      activeProfileId: this.activeProfileId,
      health: this.health,
      systemColorScheme: this.systemColorScheme,
      reducedMotion: this.reducedMotion,
      highContrast: this.highContrast,
      hotkeyStatus: this.hotkeyStatus,
    };
  }

  public getProfiles(): readonly Profile[] {
    return this.profiles;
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

  public getPortableSnapshot(): PortableStoreSnapshot {
    return {
      schemaVersion: CURRENT_SCHEMA_VERSION,
      profiles: [...this.profiles],
      cards: Object.values(this.cardsById),
      settings: this.portableSettings,
      ...(this.portableUnknownFields ? { _unknownFields: this.portableUnknownFields } : {}),
    };
  }

  public flushSync(): void {
    this.persistence.flushPendingSync(
      this.storeDirty ? this.getPortableSnapshot() : undefined,
      this.localDirty ? this.localSettings : undefined
    );
    this.storeDirty = false;
    this.localDirty = false;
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
      case 'createCard':
        return this.createCard(cmd.cardType, cmd.usableSize, cmd.initialTitle);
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
      case 'saveCustomTheme':
        return this.saveCustomTheme(cmd.theme);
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
    // Local-only dirty flag: switching profiles NEVER rewrites 3,000-card store.json!
    this.markDirty({ local: true });
    this.emitDelta({ kind: 'activeProfileChanged', profileId });
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private createProfile(rawName: string, usableSize: { width: number; height: number }): WorkspaceMutationResult {
    const trimmed = rawName.trim();
    if (!trimmed) {
      return { ok: false, error: 'Profile name cannot be empty.' };
    }
    const maxOrder = this.profiles.reduce((max, p) => Math.max(max, p.creationOrder), -1);
    const profile: Profile = {
      id: newUpperUUID(),
      name: trimmed,
      createdAt: formatIso8601UtcSeconds(),
      creationOrder: maxOrder + 1,
      masterListFrame: defaultMasterListFrame(usableSize),
      masterListScrollOffset: 0,
    };
    this.profiles = [...this.profiles, profile];
    this.activeProfileId = profile.id;
    this.localSettings = { ...this.localSettings, lastSelectedProfileId: profile.id };
    this.markDirty({ portable: true, local: true });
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
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private deleteProfile(profileId: string): WorkspaceMutationResult {
    if (this.profiles.length <= 1) {
      return { ok: false, error: 'You must keep at least one profile.' };
    }
    if (!this.profiles.some((p) => p.id === profileId)) {
      return { ok: false, error: 'Profile not found.' };
    }

    // Terminate live Terminal/Browser sessions belonging to cards in this profile
    const deletedCardIds: string[] = [];
    for (const card of Object.values(this.cardsById)) {
      if (card.profileId === profileId) {
        deletedCardIds.push(card.id);
        if (card.cardType === 'terminal') this.hooks.onTerminateTerminal?.(card.id);
        if (card.cardType === 'browser') this.hooks.onCloseBrowser?.(card.id);
      }
    }
    for (const id of deletedCardIds) {
      delete this.cardsById[id];
    }

    this.profiles = this.profiles.filter((p) => p.id !== profileId);
    const nextActive =
      this.activeProfileId === profileId ? this.profiles[0].id : this.activeProfileId;
    this.activeProfileId = nextActive;

    this.pruneOrphanLocalEntries();
    if (this.localSettings.lastSelectedProfileId !== nextActive) {
      this.localSettings = { ...this.localSettings, lastSelectedProfileId: nextActive };
    }

    this.pruneUnusedImages();
    this.markDirty({ portable: true, local: true });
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
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private updateProfileMasterListScroll(profileId: string, scrollOffset: number): WorkspaceMutationResult {
    const idx = this.profiles.findIndex((p) => p.id === profileId);
    if (idx < 0) return { ok: false, error: 'Profile not found.' };
    const updated: Profile = { ...this.profiles[idx], masterListScrollOffset: Math.max(0, scrollOffset) };
    this.profiles = [...this.profiles.slice(0, idx), updated, ...this.profiles.slice(idx + 1)];
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'profileUpserted', profile: updated });
    return { ok: true };
  }

  private createCard(
    cardType: CardType,
    usableSize: { width: number; height: number },
    initialTitle?: string
  ): WorkspaceMutationResult {
    const activeProfile = this.profiles.find((p) => p.id === this.activeProfileId);
    if (!activeProfile) return { ok: false, error: 'No active profile.' };

    const profileCards = Object.values(this.cardsById).filter((c) => c.profileId === activeProfile.id);
    const maxZ = profileCards.reduce((m, c) => Math.max(m, c.zIndex), 0);
    const frame = nextNewCardFrame(profileCards.length, usableSize, activeProfile.masterListFrame);

    // Choose crisp visual defaults matching macOS card type conventions
    const preset =
      cardType === 'terminal'
        ? CARD_COLOR_PRESETS.find((p) => p.id === 'midnight') ?? PRESET_PORCELAIN
        : cardType === 'browser'
          ? CARD_COLOR_PRESETS.find((p) => p.id === 'slate') ?? PRESET_PORCELAIN
          : PRESET_PORCELAIN;

    const now = formatIso8601UtcSeconds();
    const card: Card = {
      id: newUpperUUID(),
      profileId: activeProfile.id,
      cardType,
      title: initialTitle?.trim() || CARD_TYPE_META[cardType].defaultTitle,
      cardDescription: '',
      segments: [],
      labelMode: 'text',
      showTitleOnCard: true,
      symbolName: null,
      imageAssetId: null,
      terminalDirectory: '',
      terminalCommand: '',
      terminalShell: null,
      showMiniTerminalOnCard: cardType === 'terminal',
      browserURL: 'https://google.com',
      browserExpandedFrame: null,
      backgroundColorHex: preset.backgroundHex,
      foregroundColorHex: preset.foregroundHex,
      colorPresetId: preset.id,
      isDedicatedVisible: true,
      hasBeenDisplayedOnCanvas: true,
      frame,
      zIndex: maxZ + 1,
      createdAt: now,
      updatedAt: now,
    };

    this.cardsById[card.id] = card;

    // Move created cardType to front of recentCardTypes
    const nextRecents: CardType[] = [
      cardType,
      ...this.portableSettings.recentCardTypes.filter((t) => t !== cardType),
    ];
    for (const fallbackType of ALL_CARD_TYPES) {
      if (!nextRecents.includes(fallbackType)) nextRecents.push(fallbackType);
    }
    this.portableSettings = { ...this.portableSettings, recentCardTypes: nextRecents };

    this.markDirty({ portable: true });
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

    if (patch.title !== undefined && patch.title.trim().length === 0) {
      return { ok: false, error: 'Card title cannot be empty.' };
    }

    const updated: Card = {
      ...existing,
      ...patch,
      segments: patch.segments ? normalizeSegments(patch.segments) : existing.segments,
      backgroundColorHex: patch.backgroundColorHex
        ? normalizeHex(patch.backgroundColorHex)
        : existing.backgroundColorHex,
      foregroundColorHex: patch.foregroundColorHex
        ? normalizeHex(patch.foregroundColorHex)
        : existing.foregroundColorHex,
      updatedAt: formatIso8601UtcSeconds(),
    };

    this.cardsById[cardId] = updated;
    if (patch.imageAssetId !== undefined && patch.imageAssetId !== existing.imageAssetId) {
      this.pruneUnusedImages();
    }
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'cardUpserted', card: updated });
    return { ok: true };
  }

  private bringCardToFront(cardId: string): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };
    let maxZ = existing.zIndex;
    for (const card of Object.values(this.cardsById)) {
      if (card.profileId === existing.profileId && card.zIndex > maxZ) {
        maxZ = card.zIndex;
      }
    }
    if (existing.zIndex >= maxZ && maxZ > 0) {
      return { ok: true };
    }
    const updated: Card = { ...existing, zIndex: maxZ + 1 };
    this.cardsById[cardId] = updated;
    this.markDirty({ portable: true });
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
    let maxZ = existing.zIndex;

    if (nextVisible) {
      const profileCards = Object.values(this.cardsById).filter((c) => c.profileId === existing.profileId);
      maxZ = profileCards.reduce((m, c) => Math.max(m, c.zIndex), 0) + 1;
      if (!existing.hasBeenDisplayedOnCanvas) {
        const profile = this.profiles.find((p) => p.id === existing.profileId);
        nextFrame = nextNewCardFrame(
          profileCards.length,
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
      zIndex: maxZ,
      updatedAt: formatIso8601UtcSeconds(),
    };
    this.cardsById[cardId] = updated;
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'cardUpserted', card: updated });
    return { ok: true };
  }

  private deleteCard(cardId: string, forceRemoveReferences: boolean): WorkspaceMutationResult {
    const existing = this.cardsById[cardId];
    if (!existing) return { ok: false, error: 'Card not found.' };

    const backlinks = directParentsOf(cardId, existing.profileId, Object.values(this.cardsById));
    if (backlinks.length > 0 && !forceRemoveReferences) {
      return {
        ok: false,
        error: `“${existing.title}” is referenced by ${backlinks.length} ${backlinks.length === 1 ? 'card' : 'cards'}. Confirm deletion to remove those references.`,
      };
    }

    const updatedParents: Card[] = [];
    if (backlinks.length > 0) {
      const now = formatIso8601UtcSeconds();
      for (const entry of backlinks) {
        const parent = this.cardsById[entry.parentCard.id];
        if (!parent) continue;
        const stripped = normalizeSegments(
          parent.segments.filter(
            (seg) => !(seg.type === 'reference' && seg.reference.targetCardId === cardId)
          )
        );
        const updatedParent: Card = { ...parent, segments: stripped, updatedAt: now };
        this.cardsById[parent.id] = updatedParent;
        updatedParents.push(updatedParent);
      }
    }

    if (existing.cardType === 'terminal') this.hooks.onTerminateTerminal?.(cardId);
    if (existing.cardType === 'browser') this.hooks.onCloseBrowser?.(cardId);

    delete this.cardsById[cardId];
    const localChanged = this.pruneOrphanLocalEntries();
    this.pruneUnusedImages();

    this.markDirty({ portable: true, local: localChanged });
    for (const p of updatedParents) {
      this.emitDelta({ kind: 'cardUpserted', card: p });
    }
    this.emitDelta({ kind: 'cardDeleted', cardId });
    if (localChanged) {
      this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    }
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
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true };
  }

  private saveCustomTheme(theme: CustomTheme): WorkspaceMutationResult {
    const idx = this.portableSettings.customThemes.findIndex((t) => t.id === theme.id);
    const clean: CustomTheme = {
      ...theme,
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
      themeId: clean.id,
      hasUnsavedThemeEdits: false,
    };
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true };
  }

  private deleteCustomTheme(themeId: string): WorkspaceMutationResult {
    const nextList = this.portableSettings.customThemes.filter((t) => t.id !== themeId);
    const nextThemeId =
      this.portableSettings.themeId === themeId ? 'studio' : this.portableSettings.themeId;
    this.portableSettings = {
      ...this.portableSettings,
      customThemes: nextList,
      themeId: nextThemeId,
    };
    this.markDirty({ portable: true });
    this.emitDelta({ kind: 'portableSettingsUpdated', settings: this.portableSettings });
    return { ok: true };
  }

  private updateLocalSettings(patch: Partial<LocalDeviceSettings>): WorkspaceMutationResult {
    const prev = this.localSettings;
    this.localSettings = { ...prev, ...patch };
    this.markDirty({ local: true });
    this.hooks.onLocalSettingsSideEffects?.(this.localSettings, prev);
    this.emitDelta({ kind: 'localSettingsUpdated', local: this.localSettings });
    return { ok: true };
  }

  private setCardLocalOverride(
    cardId: string,
    override: LocalDeviceSettings['cardLocalOverrides'][string] | null
  ): WorkspaceMutationResult {
    const nextOverrides = { ...this.localSettings.cardLocalOverrides };
    if (!override || isCardLocalOverrideEmpty(override)) {
      delete nextOverrides[cardId];
    } else {
      nextOverrides[cardId] = {
        terminalDirectoryOverride: override.terminalDirectoryOverride?.trim() || null,
        terminalShellOverride: override.terminalShellOverride?.trim() || null,
      };
    }
    this.localSettings = { ...this.localSettings, cardLocalOverrides: nextOverrides };
    this.markDirty({ local: true });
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
    this.markDirty({ local: true });
    this.emitDelta({ kind: 'draftUpdated', drafts: nextDrafts });
    return { ok: true };
  }

  private clearDraft(cardId: string): WorkspaceMutationResult {
    const nextDrafts = this.localSettings.drafts.filter((d) => d.cardId !== cardId);
    if (nextDrafts.length === this.localSettings.drafts.length) return { ok: true };
    this.localSettings = { ...this.localSettings, drafts: nextDrafts };
    this.markDirty({ local: true });
    this.emitDelta({ kind: 'draftUpdated', drafts: nextDrafts });
    return { ok: true };
  }

  // MARK: - Stage 3 `.summon.json` Atomic Import Commit (All 3 Modes)

  public commitValidatedImport(
    payload: ValidatedImportPayload,
    options: ImportOptions
  ): ImportCommitResult {
    const { envelope } = payload;

    // Stage 3A: Sanitize & stage all embedded PNGs through pixel-bomb + EXIF-stripping pipeline
    const staged = stageEmbeddedImages(envelope.embeddedAssets, this.imageStore);

    const remapAsset = (assetId: string | null): string | null => {
      if (!assetId) return null;
      return staged.assetIdRemap[assetId] ?? (this.imageStore.assetPath(assetId) ? assetId : null);
    };

    const now = formatIso8601UtcSeconds();

    if (options.mode === 'replaceWorkspace') {
      if (!payload.summary.canReplaceWorkspace) {
        throw new WorkspaceExchangeError(
          'invalidFormat',
          'Replace Entire Workspace is only available for full workspace exports.'
        );
      }

      // Mandatory pre-import backup (`store.pre-import.bak`) before mutating live state!
      try {
        this.persistence.writePreImportBackupSync(this.getPortableSnapshot());
      } catch (err) {
        throw new WorkspaceExchangeError(
          'preImportBackupFailed',
          `Could not save a pre-import safety backup (${err instanceof Error ? err.message : String(err)}). Import cancelled; your workspace was not changed.`
        );
      }

      this.hooks.onTerminateAllSessions?.();

      const nextProfiles = [...envelope.profiles].sort((a, b) => a.creationOrder - b.creationOrder);
      const nextCardsById: Record<string, Card> = {};
      for (const card of envelope.cards) {
        nextCardsById[card.id] = {
          ...card,
          imageAssetId: remapAsset(card.imageAssetId),
        };
      }

      let nextSettings = envelope.appearance
        ? { ...envelope.appearance }
        : { ...this.portableSettings };
      if (options.importCustomThemes) {
        nextSettings.customThemes = [...envelope.customThemes];
      } else {
        nextSettings.customThemes = [];
        if (nextSettings.themeId.startsWith('custom-')) {
          nextSettings.themeId = 'studio';
        }
      }
      if (!options.applyImportedActiveTheme) {
        nextSettings.themeId = this.portableSettings.themeId;
        nextSettings.appearancePreference = this.portableSettings.appearancePreference;
        nextSettings.surfaceEffect = this.portableSettings.surfaceEffect;
        nextSettings.themeOverrides = this.portableSettings.themeOverrides;
      }

      this.profiles = nextProfiles;
      this.cardsById = nextCardsById;
      this.portableSettings = nextSettings;
      this.activeProfileId = nextProfiles[0].id;

      // Preserve LocalDeviceSettings untouched except pruning stale overrides/drafts & updating active profile
      this.pruneOrphanLocalEntries();
      this.localSettings = { ...this.localSettings, lastSelectedProfileId: this.activeProfileId };
      this.pruneUnusedImages();

      this.persistence.savePortableSync(this.getPortableSnapshot());
      this.persistence.saveLocalSync(this.localSettings);
      this.storeDirty = false;
      this.localDirty = false;
      this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

      return {
        importedProfileCount: nextProfiles.length,
        importedCardCount: Object.keys(nextCardsById).length,
        importedImageCount: staged.importedCount,
        skippedImageCount: staged.skippedCount,
        importedThemeCount: options.importCustomThemes ? envelope.customThemes.length : 0,
        firstImportedProfileId: nextProfiles[0]?.id ?? null,
      };
    }

    // Additive modes: allocate fresh uppercase UUIDs & remap `@` references safely
    let importedThemeCount = 0;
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
        mergedThemes.push({
          ...theme,
          id: newThemeId,
          name: uniqueName,
          updatedAt: now,
        });
        importedThemeCount += 1;
      }
      nextSettings.customThemes = mergedThemes;
    }

    if (options.applyImportedActiveTheme && envelope.appearance) {
      const targetThemeId =
        themeIdRemap.get(envelope.appearance.themeId) ?? envelope.appearance.themeId;
      nextSettings = {
        ...nextSettings,
        appearancePreference: envelope.appearance.appearancePreference,
        themeId: targetThemeId,
        surfaceEffect: envelope.appearance.surfaceEffect,
        backdropTintLight: envelope.appearance.backdropTintLight,
        backdropTintDark: envelope.appearance.backdropTintDark,
        backdropBlurStyle: envelope.appearance.backdropBlurStyle,
        backdropBlurIntensity: envelope.appearance.backdropBlurIntensity,
        runningGlowColorHex: envelope.appearance.runningGlowColorHex,
        themeOverrides: envelope.appearance.themeOverrides,
      };
    }

    const cardIdMap = new Map<string, string>();
    for (const card of envelope.cards) {
      cardIdMap.set(card.id, newUpperUUID());
    }

    const remapCardSegments = (card: Card) =>
      normalizeSegments(
        card.segments.map((seg) =>
          seg.type === 'reference'
            ? {
                type: 'reference',
                reference: {
                  occurrenceId: newUpperUUID(),
                  targetCardId: cardIdMap.get(seg.reference.targetCardId) ?? seg.reference.targetCardId,
                },
              }
            : seg
        )
      );

    if (options.mode === 'addIntoActiveProfile') {
      const targetProfileId = this.activeProfileId;
      let maxZ = Object.values(this.cardsById)
        .filter((c) => c.profileId === targetProfileId)
        .reduce((m, c) => Math.max(m, c.zIndex), 0);

      for (const card of envelope.cards) {
        const newId = cardIdMap.get(card.id)!;
        maxZ += 1;
        this.cardsById[newId] = {
          ...card,
          id: newId,
          profileId: targetProfileId,
          segments: remapCardSegments(card),
          imageAssetId: remapAsset(card.imageAssetId),
          zIndex: maxZ,
          updatedAt: now,
        };
      }

      this.portableSettings = nextSettings;
      this.markDirty({ portable: true });
      this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

      return {
        importedProfileCount: 0,
        importedCardCount: envelope.cards.length,
        importedImageCount: staged.importedCount,
        skippedImageCount: staged.skippedCount,
        importedThemeCount,
        firstImportedProfileId: targetProfileId,
      };
    }

    // Default Mode: importAsNewProfiles
    const existingProfileNames = new Set(this.profiles.map((p) => p.name.trim().toLowerCase()));
    let nextOrder = this.profiles.reduce((m, p) => Math.max(m, p.creationOrder), -1) + 1;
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
      });
    }

    for (const card of envelope.cards) {
      const newProfileId = profileIdMap.get(card.profileId);
      if (!newProfileId) continue;
      const newId = cardIdMap.get(card.id)!;
      this.cardsById[newId] = {
        ...card,
        id: newId,
        profileId: newProfileId,
        segments: remapCardSegments(card),
        imageAssetId: remapAsset(card.imageAssetId),
        updatedAt: now,
      };
    }

    this.profiles = [...this.profiles, ...createdProfiles];
    this.portableSettings = nextSettings;
    const firstImportedProfileId = createdProfiles[0]?.id ?? this.activeProfileId;
    this.activeProfileId = firstImportedProfileId;
    this.localSettings = { ...this.localSettings, lastSelectedProfileId: firstImportedProfileId };

    this.markDirty({ portable: true, local: true });
    this.emitDelta({ kind: 'fullReset', state: this.getBootstrapState() });

    return {
      importedProfileCount: createdProfiles.length,
      importedCardCount: envelope.cards.length,
      importedImageCount: staged.importedCount,
      skippedImageCount: staged.skippedCount,
      importedThemeCount,
      firstImportedProfileId,
    };
  }

  // MARK: - Internal Helpers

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
      if (card.imageAssetId && isValidAssetId(card.imageAssetId)) {
        referenced.add(card.imageAssetId);
      }
    }
    this.imageStore.pruneUnusedAssets(referenced);
  }

  private markDirty(flags: { portable?: boolean; local?: boolean }): void {
    if (flags.portable) this.storeDirty = true;
    if (flags.local) this.localDirty = true;

    const portableSnapshot = flags.portable ? this.getPortableSnapshot() : undefined;
    const localSnapshot = flags.local ? { ...this.localSettings } : undefined;
    if (flags.portable) this.storeDirty = false;
    if (flags.local) this.localDirty = false;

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
