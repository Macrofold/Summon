// Thin Zustand renderer mirror subscribing to Main WorkspaceController delta events + local ephemeral UI state.
// Owns per-profile cached search index (for < 5 ms 3,000-card @ search) and 11-tier innermost-first Escape stack.

import { create } from 'zustand';
import { adaptedBrowserExpandedFrame } from '../../shared/geometryAdapter';
import {
  AITaskRunStatePayload,
  BrowserStateEvent,
  HotkeyRegistrationStatus,
  StoreHealthState,
  TerminalProcessStateEvent,
  WindowsSyncStatusSnapshot,
  WorkspaceBootstrapState,
  WorkspaceDeltaEvent,
  WorkspaceMutation,
  WorkspaceMutationResult,
} from '../../shared/ipcContract';
import { BacklinkEntry } from '../../shared/referenceGraph';
import {
  IndexedCardSearchEntry,
  buildSearchIndex,
  buildSearchIndexEntry,
} from '../../shared/searchEngine';
import { getOutgoingReferencedCardIds } from '../../shared/cardBehaviorRegistry';
import {
  PlaceholderShellDialect,
  parsePlaceholders,
  renderPlaceholders,
} from '../../shared/placeholderEngine';
import { resolveCard } from '../../shared/referenceResolver';
import {
  combinedMacroPlaceholderTemplate,
  flattenMacroSteps,
  getSpatialZoneMemberCardIds,
} from '../../shared/launcherAndMacro';
import {
  BaseCardOptionsPayload,
  Card,
  CardDraft,
  CardType,
  ChecklistPayload,
  ExportScope,
  LauncherPayload,
  LocalDeviceSettings,
  MacroPayload,
  PortableSettings,
  Profile,
  Size,
  SpatialZone,
  ValidatedImportPayload,
  compareCardsByTitleAndId,
  createDefaultLocalDeviceSettings,
  createDefaultPortableSettings,
  newUpperUUID,
} from '../../shared/types';
import type { ActivePlaceholderFillerSession } from '../overlay/InlineMergeTagFillerModal';

export interface EditorBackStackEntry {
  cardId: string;
  profileId: string;
  caretPos: number;
}

export interface SnapGuidePoint {
  x: number;
  y: number;
}

export interface BannerToast {
  id: number;
  message: string;
  tone: 'info' | 'error';
}

export interface CanvasMirrorState {
  initialized: boolean;
  profiles: Profile[];
  zonesById: Record<string, SpatialZone>;
  cardsById: Record<string, Card>;
  settings: PortableSettings;
  local: LocalDeviceSettings;
  activeProfileId: string;
  health: StoreHealthState;
  systemColorScheme: 'light' | 'dark';
  reducedMotion: boolean;
  highContrast: boolean;
  reduceTransparency: boolean;
  hotkeyStatus: HotkeyRegistrationStatus;
  syncStatus: WindowsSyncStatusSnapshot | null;

  // Cached per-profile derived indexes for sub-5 ms 3,000-card @ search, O(1) backlinks & zero-scan canvas
  searchIndexProfileId: string;
  searchIndex: IndexedCardSearchEntry[];
  visibleCardIds: string[];
  backlinksByTarget: Record<string, Record<string, number>>;

  // Live Terminal, Browser & AI runtime statuses from Main
  terminalStatesByCardId: Record<string, TerminalProcessStateEvent>;
  browserStatesByCardId: Record<string, BrowserStateEvent>;
  aiTaskStatesByCardId: Record<string, AITaskRunStatePayload>;
  aiBadgeByCardId: Record<string, string>;
  openAITaskCardId: string | null;
  openAIChatCardId: string | null;
  browserSnapshotsByCardId: Record<string, string | null>;
  browserFindOpenByCardId: Record<string, boolean>;
  browserHistoryOpenByCardId: Record<string, boolean>;
  browserClearConfirmCardId: string | null;

  // Overlay & Transient UI state (local to Overlay renderer)
  isOverlayVisible: boolean;
  invocationToken: number;
  backdropSnapshotDataUrl: string | null;
  usableSize: Size;
  shiftHeld: boolean;
  activeSnapGuide: SnapGuidePoint | null;
  activeZoneDrag: { zoneId: string; memberCardIds: string[]; delta: { x: number; y: number } } | null;
  pendingLauncherConfirmCardId: string | null;
  hoveredCardId: string | null;
  highlightedCardId: string | null;

  // Modals & Editor navigation
  editingCardId: string | null;
  editorBackStack: EditorBackStackEntry[];
  editorRestoreCaretPos: number | null;
  activeFillerSession: ActivePlaceholderFillerSession | null;
  quickJumpOpen: boolean;
  isPeekingOverlay: boolean;
  isProfileLocked: boolean;
  autoSwitchedAppName: string | null;
  lastExternalAppName: string;
  recentActivatedCardIds: string[];
  cardTypePickerOpen: boolean;
  profileModalOpen: boolean;
  starterBoardsModalOpen: boolean;
  onboardingDismissed: boolean;
  themePopoverOpen: boolean;
  trashModalOpen: boolean;
  exportModalScope: ExportScope | null;
  importModalPayload: ValidatedImportPayload | null;
  deleteConfirmCardId: string | null;
  bannerToast: BannerToast | null;

  // Actions
  bootstrap: () => Promise<void>;
  applyDelta: (delta: WorkspaceDeltaEvent) => void;
  mutate: (cmd: WorkspaceMutation) => Promise<WorkspaceMutationResult>;
  showToast: (message: string, tone?: 'info' | 'error') => void;
  clearToast: () => void;

  setShiftHeld: (held: boolean) => void;
  setActiveSnapGuide: (pt: SnapGuidePoint | null) => void;
  setActiveZoneDrag: (drag: { zoneId: string; memberCardIds: string[]; delta: { x: number; y: number } } | null) => void;
  setPendingLauncherConfirmCardId: (cardId: string | null) => void;
  createZone: (title?: string) => Promise<void>;
  toggleZoneMinimized: (zoneId: string) => Promise<void>;
  commitZoneDrag: (zoneId: string, delta: { x: number; y: number }, memberCardIds: string[]) => Promise<void>;
  executeLauncherCard: (cardId: string) => Promise<void>;
  executeMacroCard: (cardId: string) => Promise<void>;
  setHoveredCardId: (cardId: string | null) => void;
  setHighlightedCardId: (cardId: string | null) => void;

  openCardEditor: (cardId: string, pushCurrent?: { caretPos: number }) => void;
  navigateEditorBack: () => void;
  closeCardEditor: () => void;
  setActiveFillerSession: (session: ActivePlaceholderFillerSession | null) => void;
  setQuickJumpOpen: (open: boolean) => void;
  setIsPeekingOverlay: (peeking: boolean) => void;
  setProfileLocked: (locked: boolean) => void;
  setAutoSwitchedAppName: (name: string | null) => void;
  setCardTypePickerOpen: (open: boolean) => void;
  setProfileModalOpen: (open: boolean) => void;
  setStarterBoardsModalOpen: (open: boolean) => void;
  dismissOnboarding: () => void;
  setThemePopoverOpen: (open: boolean) => void;
  setTrashModalOpen: (open: boolean) => void;
  setExportModalScope: (scope: ExportScope | null) => void;
  setImportModalPayload: (payload: ValidatedImportPayload | null) => void;
  setDeleteConfirmCardId: (cardId: string | null) => void;
  refreshSyncStatus: () => Promise<void>;

  setBrowserFindOpen: (cardId: string, open: boolean) => void;
  setBrowserHistoryOpen: (cardId: string, open: boolean) => void;
  setBrowserClearConfirmCardId: (cardId: string | null) => void;
  syncBrowserOcclusion: () => Promise<void>;

  setOpenAITaskCardId: (cardId: string | null) => void;
  setOpenAIChatCardId: (cardId: string | null) => void;
  createCardAndEdit: (cardType: CardType) => Promise<void>;
  activateCard: (cardId: string, opts?: { skipAutoPaste?: boolean; forceNewAITaskRun?: boolean }) => Promise<void>;
  expandBrowserCard: (cardId: string, urlOverride?: string) => Promise<void>;
  handleEscapeKey: () => boolean;
}

let toastSeq = 0;
let toastTimer: ReturnType<typeof setTimeout> | null = null;
let subscriptionsWired = false;
let lastOccludedState = false;
let occlusionSeq = 0;

function indexFromCards(profileId: string, cardsById: Record<string, Card>): IndexedCardSearchEntry[] {
  return buildSearchIndex(profileId, Object.values(cardsById));
}

function buildVisibleCardIds(
  profileId: string,
  cardsById: Record<string, Card>,
  zonesById: Record<string, SpatialZone> = {}
): string[] {
  const hiddenByMinimizedZones = new Set<string>();
  for (const z of Object.values(zonesById)) {
    if (z.profileId === profileId && z.isMinimized) {
      for (const cid of z.minimizedCardIds) hiddenByMinimizedZones.add(cid);
    }
  }
  const ids: string[] = [];
  for (const card of Object.values(cardsById)) {
    if (card.profileId === profileId && card.isDedicatedVisible && !hiddenByMinimizedZones.has(card.id)) {
      ids.push(card.id);
    }
  }
  return ids;
}

function extractRefCounts(card: Card | undefined, activeProfileId: string): Map<string, number> {
  const counts = new Map<string, number>();
  if (!card || card.profileId !== activeProfileId) return counts;
  for (const targetId of getOutgoingReferencedCardIds(card)) {
    if (targetId !== card.id) {
      counts.set(targetId, (counts.get(targetId) ?? 0) + 1);
    }
  }
  return counts;
}

function mapsEqual(a: Map<string, number>, b: Map<string, number>): boolean {
  if (a.size !== b.size) return false;
  for (const [k, v] of a) {
    if (b.get(k) !== v) return false;
  }
  return true;
}

export function buildBacklinksForProfile(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>
): Record<string, Record<string, number>> {
  const map: Record<string, Record<string, number>> = {};
  for (const card of Object.values(cardsById)) {
    if (card.profileId !== profileId) continue;
    for (const targetId of getOutgoingReferencedCardIds(card)) {
      if (targetId === card.id) continue;
      let parents = map[targetId];
      if (!parents) {
        parents = {};
        map[targetId] = parents;
      }
      parents[card.id] = (parents[card.id] ?? 0) + 1;
    }
  }
  return map;
}

export function updateBacklinksOnCardChange(
  prevMap: Record<string, Record<string, number>>,
  prevCard: Card | undefined,
  nextCard: Card | undefined,
  activeProfileId: string
): Record<string, Record<string, number>> {
  const oldRefs = extractRefCounts(prevCard, activeProfileId);
  const newRefs = extractRefCounts(nextCard, activeProfileId);
  const deletedId = !nextCard && prevCard ? prevCard.id : null;
  const hasDeletedTarget = Boolean(deletedId && prevMap[deletedId]);

  if (mapsEqual(oldRefs, newRefs) && !hasDeletedTarget) {
    return prevMap;
  }

  const nextMap: Record<string, Record<string, number>> = { ...prevMap };
  const ownerId = nextCard?.id ?? prevCard?.id ?? '';

  for (const targetId of oldRefs.keys()) {
    if (newRefs.has(targetId)) continue;
    const existing = nextMap[targetId];
    if (!existing) continue;
    const cloned = { ...existing };
    delete cloned[ownerId];
    if (Object.keys(cloned).length === 0) {
      delete nextMap[targetId];
    } else {
      nextMap[targetId] = cloned;
    }
  }

  for (const [targetId, count] of newRefs.entries()) {
    const existing = nextMap[targetId];
    nextMap[targetId] = existing ? { ...existing, [ownerId]: count } : { [ownerId]: count };
  }

  if (deletedId) {
    delete nextMap[deletedId];
  }
  return nextMap;
}

export function getSortedBacklinksForCard(
  targetCardId: string,
  backlinksByTarget: Readonly<Record<string, Readonly<Record<string, number>>>>,
  cardsById: Readonly<Record<string, Card>>
): BacklinkEntry[] {
  const parents = backlinksByTarget[targetCardId];
  if (!parents) return [];
  const entries: BacklinkEntry[] = [];
  for (const [parentId, occurrenceCount] of Object.entries(parents)) {
    const parentCard = cardsById[parentId];
    if (parentCard) {
      entries.push({ parentCard, occurrenceCount });
    }
  }
  entries.sort((a, b) => compareCardsByTitleAndId(a.parentCard, b.parentCard));
  return entries;
}

function didSearchOrMasterListFieldsChange(prev: Card, next: Card): boolean {
  return (
    prev.title !== next.title ||
    prev.cardDescription !== next.cardDescription ||
    prev.segments !== next.segments ||
    prev.cardType !== next.cardType ||
    prev.terminalDirectory !== next.terminalDirectory ||
    prev.terminalCommand !== next.terminalCommand ||
    prev.browserURL !== next.browserURL ||
    prev.typePayload !== next.typePayload ||
    prev.presets !== next.presets ||
    prev.isDedicatedVisible !== next.isDedicatedVisible ||
    prev.backgroundColorHex !== next.backgroundColorHex ||
    prev.foregroundColorHex !== next.foregroundColorHex ||
    prev.labelMode !== next.labelMode ||
    prev.symbolName !== next.symbolName
  );
}

/**
 * Incrementally maintains the `(title, id)`-sorted search index without O(N log N) re-sorts:
 * - Geometry/zIndex/editor-flag updates return the exact same array reference (zero Master List re-render).
 * - In-place updates (same title) replace 1 element with zero sorting.
 * - Inserts/renames use O(log N) binary search placement.
 */
export function upsertInSearchIndex(
  index: IndexedCardSearchEntry[],
  prevCard: Card | undefined,
  card: Card,
  activeProfileId: string
): IndexedCardSearchEntry[] {
  if (card.profileId !== activeProfileId) {
    if (!prevCard || prevCard.profileId !== activeProfileId) {
      return index;
    }
    return index.filter((e) => e.card.id !== card.id);
  }

  if (prevCard && prevCard.profileId === activeProfileId) {
    if (!didSearchOrMasterListFieldsChange(prevCard, card)) {
      return index;
    }
    if (prevCard.title === card.title) {
      const existingIdx = index.findIndex((e) => e.card.id === card.id);
      if (existingIdx >= 0) {
        const next = index.slice();
        next[existingIdx] = buildSearchIndexEntry(card);
        return next;
      }
    }
  }

  const entry = buildSearchIndexEntry(card);
  const withoutOld =
    prevCard && prevCard.profileId === activeProfileId
      ? index.filter((e) => e.card.id !== card.id)
      : index.slice();

  let lo = 0;
  let hi = withoutOld.length;
  while (lo < hi) {
    const mid = (lo + hi) >>> 1;
    if (compareCardsByTitleAndId(withoutOld[mid].card, card) < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  withoutOld.splice(lo, 0, entry);
  return withoutOld;
}

function hydrateBootstrap(data: WorkspaceBootstrapState): Partial<CanvasMirrorState> {
  const cardsById: Record<string, Card> = {};
  for (const c of data.cards) cardsById[c.id] = c;
  const zonesById: Record<string, SpatialZone> = {};
  for (const z of data.zones ?? []) zonesById[z.id] = z;
  return {
    initialized: true,
    profiles: data.profiles,
    zonesById,
    cardsById,
    settings: data.settings,
    local: data.local,
    activeProfileId: data.activeProfileId,
    health: data.health,
    systemColorScheme: data.systemColorScheme,
    reducedMotion: data.reducedMotion,
    highContrast: data.highContrast,
    reduceTransparency: Boolean(data.reduceTransparency),
    hotkeyStatus: data.hotkeyStatus,
    searchIndexProfileId: data.activeProfileId,
    searchIndex: indexFromCards(data.activeProfileId, cardsById),
    visibleCardIds: buildVisibleCardIds(data.activeProfileId, cardsById, zonesById),
    backlinksByTarget: buildBacklinksForProfile(data.activeProfileId, cardsById),
  };
}

export const useCanvasStore = create<CanvasMirrorState>((set, get) => ({
  initialized: false,
  profiles: [],
  zonesById: {},
  cardsById: {},
  settings: createDefaultPortableSettings(),
  local: createDefaultLocalDeviceSettings(),
  activeProfileId: '',
  health: { status: 'healthy', message: null, storagePath: '' },
  systemColorScheme: 'dark',
  reducedMotion: false,
  highContrast: false,
  reduceTransparency: false,
  hotkeyStatus: {
    accelerator: 'Control+Space',
    registered: false,
    conflictMessage: null,
    suggestedAlternates: [],
  },
  syncStatus: null,

  searchIndexProfileId: '',
  searchIndex: [],
  visibleCardIds: [],
  backlinksByTarget: {},

  terminalStatesByCardId: {},
  browserStatesByCardId: {},
  aiTaskStatesByCardId: {},
  aiBadgeByCardId: {},
  openAITaskCardId: null,
  openAIChatCardId: null,
  browserSnapshotsByCardId: {},
  browserFindOpenByCardId: {},
  browserHistoryOpenByCardId: {},
  browserClearConfirmCardId: null,

  isOverlayVisible: true,
  invocationToken: 0,
  backdropSnapshotDataUrl: null,
  usableSize: {
    width: typeof window !== 'undefined' ? window.innerWidth : 1280,
    height: typeof window !== 'undefined' ? window.innerHeight : 800,
  },
  shiftHeld: false,
  activeSnapGuide: null,
  activeZoneDrag: null,
  pendingLauncherConfirmCardId: null,
  hoveredCardId: null,
  highlightedCardId: null,

  editingCardId: null,
  editorBackStack: [],
  editorRestoreCaretPos: null,
  activeFillerSession: null,
  quickJumpOpen: false,
  isPeekingOverlay: false,
  isProfileLocked: false,
  autoSwitchedAppName: null,
  lastExternalAppName: '',
  recentActivatedCardIds: [],
  cardTypePickerOpen: false,
  profileModalOpen: false,
  starterBoardsModalOpen: false,
  onboardingDismissed:
    typeof window !== 'undefined' && window.localStorage?.getItem('summon.onboardingDismissed') === '1',
  themePopoverOpen: false,
  trashModalOpen: false,
  exportModalScope: null,
  importModalPayload: null,
  deleteConfirmCardId: null,
  bannerToast: null,

  bootstrap: async () => {
    const api = window.summon;
    if (!api) return;

    if (!subscriptionsWired) {
      subscriptionsWired = true;

      api.onStoreDelta((delta) => get().applyDelta(delta));
      api.onHealthChanged((health) => set({ health }));
      api.onSystemAppearanceChanged((ap) =>
        set({
          systemColorScheme: ap.colorScheme,
          reducedMotion: ap.reducedMotion,
          highContrast: ap.highContrast,
          reduceTransparency: Boolean(ap.reduceTransparency),
        })
      );
      api.onSyncStatusChanged((st) => set({ syncStatus: st }));
      api.onOverlayShown((payload) => {
        if (document.activeElement instanceof HTMLElement) {
          document.activeElement.blur();
        }
        set({
          isOverlayVisible: true,
          invocationToken: payload.invocationToken,
          backdropSnapshotDataUrl: payload.backdropSnapshotDataUrl ?? null,
          isPeekingOverlay: Boolean(payload.peeking),
          lastExternalAppName: payload.externalAppName ?? '',
          autoSwitchedAppName: payload.autoSwitchedAppName ?? null,
          usableSize: { width: payload.workArea.width, height: payload.workArea.height },
          shiftHeld: false,
          activeSnapGuide: null,
        });
      });
      api.onOverlayPeekStateChanged?.((payload) => {
        set({ isPeekingOverlay: Boolean(payload.peeking) });
      });
      api.onAITaskStateChanged?.((payload) => {
        set((s) => ({
          aiTaskStatesByCardId: { ...s.aiTaskStatesByCardId, [payload.state.cardId]: payload.state },
          aiBadgeByCardId: { ...s.aiBadgeByCardId, [payload.state.cardId]: payload.badge },
        }));
      });
      api.onExternalImportPayload?.((payload) => {
        get().setImportModalPayload(payload);
      });
      api.onOverlayHidden(() => {
        set({
          isOverlayVisible: false,
          backdropSnapshotDataUrl: null,
          activeFillerSession: null,
          quickJumpOpen: false,
          isPeekingOverlay: false,
          themePopoverOpen: false,
          trashModalOpen: false,
          shiftHeld: false,
          activeSnapGuide: null,
          hoveredCardId: null,
        });
        // Keep Main BrowserManager.occluded strictly synchronized with any still-open modal (e.g., Card Editor)
        void get().syncBrowserOcclusion();
      });
      api.onTermProcessState((ev) => {
        set((s) => ({
          terminalStatesByCardId: {
            ...s.terminalStatesByCardId,
            [ev.cardId]: ev,
          },
        }));
      });
      api.onBrowserState((ev) => {
        set((s) => {
          const next = { ...s.browserStatesByCardId };
          if (!ev.isAlive) {
            delete next[ev.cardId];
          } else {
            next[ev.cardId] = ev;
          }
          return { browserStatesByCardId: next };
        });
      });
      api.onBrowserToast((ev) => {
        get().showToast(ev.message, 'info');
      });
      api.onBrowserMenuAction((ev) => {
        const st = get();
        if (ev.action === 'toggleFind') {
          st.setBrowserFindOpen(ev.cardId, !st.browserFindOpenByCardId[ev.cardId]);
        } else if (ev.action === 'toggleHistory') {
          st.setBrowserHistoryOpen(ev.cardId, !st.browserHistoryOpenByCardId[ev.cardId]);
        } else if (ev.action === 'requestClearData') {
          st.setBrowserClearConfirmCardId(ev.cardId);
        }
      });
    }

    const [snap, browserStates, syncSt] = await Promise.all([
      api.getSnapshot(),
      api.browserGetAllStates().catch(() => [] as BrowserStateEvent[]),
      api.syncGetStatus().catch(() => null),
    ]);
    const browserMap: Record<string, BrowserStateEvent> = {};
    for (const b of browserStates) {
      if (b.isAlive) browserMap[b.cardId] = b;
    }
    set({
      ...hydrateBootstrap(snap),
      browserStatesByCardId: browserMap,
      syncStatus: syncSt,
    });
  },

  applyDelta: (delta) => {
    set((s) => {
      switch (delta.kind) {
        case 'fullReset': {
          const hydrated = hydrateBootstrap(delta.state);
          const nextCards = hydrated.cardsById ?? {};
          const nextEditingId = s.editingCardId && nextCards[s.editingCardId] ? s.editingCardId : null;
          return {
            ...hydrated,
            editingCardId: nextEditingId,
            editorBackStack: nextEditingId
              ? s.editorBackStack.filter((e) => Boolean(nextCards[e.cardId]))
              : [],
            deleteConfirmCardId:
              s.deleteConfirmCardId && nextCards[s.deleteConfirmCardId] ? s.deleteConfirmCardId : null,
          };
        }

        case 'cardUpserted': {
          const prevCard = s.cardsById[delta.card.id];
          const cardsById = { ...s.cardsById, [delta.card.id]: delta.card };

          const wasVisible = Boolean(
            prevCard && prevCard.profileId === s.activeProfileId && prevCard.isDedicatedVisible
          );
          const isVisible = delta.card.profileId === s.activeProfileId && delta.card.isDedicatedVisible;
          let visibleCardIds = s.visibleCardIds;
          if (!wasVisible && isVisible) {
            visibleCardIds = [...s.visibleCardIds, delta.card.id];
          } else if (wasVisible && !isVisible) {
            visibleCardIds = s.visibleCardIds.filter((id) => id !== delta.card.id);
          }

          return {
            cardsById,
            visibleCardIds,
            searchIndex: upsertInSearchIndex(s.searchIndex, prevCard, delta.card, s.activeProfileId),
            backlinksByTarget: updateBacklinksOnCardChange(
              s.backlinksByTarget,
              prevCard,
              delta.card,
              s.activeProfileId
            ),
          };
        }

        case 'cardDeleted': {
          const prevCard = s.cardsById[delta.cardId];
          const cardsById = { ...s.cardsById };
          delete cardsById[delta.cardId];
          const editingCardId = s.editingCardId === delta.cardId ? null : s.editingCardId;
          const visibleCardIds = s.visibleCardIds.includes(delta.cardId)
            ? s.visibleCardIds.filter((id) => id !== delta.cardId)
            : s.visibleCardIds;
          return {
            cardsById,
            visibleCardIds,
            editingCardId,
            editorBackStack: s.editorBackStack.filter((e) => e.cardId !== delta.cardId),
            searchIndex:
              prevCard?.profileId === s.activeProfileId
                ? s.searchIndex.filter((e) => e.card.id !== delta.cardId)
                : s.searchIndex,
            backlinksByTarget: updateBacklinksOnCardChange(
              s.backlinksByTarget,
              prevCard,
              undefined,
              s.activeProfileId
            ),
          };
        }

        case 'zoneUpserted': {
          const zonesById = { ...s.zonesById, [delta.zone.id]: delta.zone };
          return {
            zonesById,
            visibleCardIds: buildVisibleCardIds(s.activeProfileId, s.cardsById, zonesById),
          };
        }

        case 'zoneDeleted': {
          const zonesById = { ...s.zonesById };
          delete zonesById[delta.zoneId];
          return {
            zonesById,
            visibleCardIds: buildVisibleCardIds(s.activeProfileId, s.cardsById, zonesById),
          };
        }

        case 'profileUpserted': {
          const exists = s.profiles.some((p) => p.id === delta.profile.id);
          const profiles = exists
            ? s.profiles.map((p) => (p.id === delta.profile.id ? delta.profile : p))
            : [...s.profiles, delta.profile];
          profiles.sort((a, b) => a.creationOrder - b.creationOrder);
          return { profiles };
        }

        case 'profileDeleted': {
          const profiles = s.profiles.filter((p) => p.id !== delta.profileId);
          const cardsById: Record<string, Card> = {};
          for (const card of Object.values(s.cardsById)) {
            if (card.profileId !== delta.profileId) cardsById[card.id] = card;
          }
          const activeProfileId = delta.nextActiveProfileId;
          return {
            profiles,
            cardsById,
            activeProfileId,
            editingCardId: null,
            editorBackStack: [],
            searchIndexProfileId: activeProfileId,
            searchIndex: indexFromCards(activeProfileId, cardsById),
            visibleCardIds: buildVisibleCardIds(activeProfileId, cardsById),
            backlinksByTarget: buildBacklinksForProfile(activeProfileId, cardsById),
          };
        }

        case 'activeProfileChanged': {
          return {
            activeProfileId: delta.profileId,
            editingCardId: null,
            editorBackStack: [],
            hoveredCardId: null,
            highlightedCardId: null,
            searchIndexProfileId: delta.profileId,
            searchIndex: indexFromCards(delta.profileId, s.cardsById),
            visibleCardIds: buildVisibleCardIds(delta.profileId, s.cardsById),
            backlinksByTarget: buildBacklinksForProfile(delta.profileId, s.cardsById),
          };
        }

        case 'portableSettingsUpdated':
          return { settings: delta.settings };

        case 'localSettingsUpdated':
          return { local: delta.local };

        case 'draftUpdated':
          return { local: { ...s.local, drafts: delta.drafts as CardDraft[] } };
      }
    });
    void get().syncBrowserOcclusion();
  },

  mutate: async (cmd) => {
    const res = await window.summon.mutate(cmd);
    if (!res.ok && res.error) {
      get().showToast(res.error, 'error');
    }
    return res;
  },

  showToast: (message, tone = 'info') => {
    toastSeq += 1;
    const id = toastSeq;
    set({ bannerToast: { id, message, tone } });
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      if (get().bannerToast?.id === id) {
        set({ bannerToast: null });
      }
    }, 3200);
  },

  clearToast: () => set({ bannerToast: null }),

  setShiftHeld: (held) => set({ shiftHeld: held }),
  setActiveSnapGuide: (pt) => set({ activeSnapGuide: pt }),
  setActiveZoneDrag: (drag) => set({ activeZoneDrag: drag }),
  setPendingLauncherConfirmCardId: (cardId) => {
    set({ pendingLauncherConfirmCardId: cardId });
    void get().syncBrowserOcclusion();
  },
  createZone: async (title) => {
    const s = get();
    const profileZones = Object.values(s.zonesById).filter((z) => z.profileId === s.activeProfileId);
    const maxZ = profileZones.reduce((m, z) => Math.max(m, z.zIndex), 0);
    const offset = (profileZones.length % 6) * 28;
    const now = new Date().toISOString();
    const zone: SpatialZone = {
      id: newUpperUUID(),
      profileId: s.activeProfileId,
      title: title || `Zone ${profileZones.length + 1}`,
      tint: 'blue',
      expandedFrame: { x: 100 + offset, y: 80 + offset, width: 420, height: 280 },
      collapsedFrame: { x: 100 + offset, y: 80 + offset, width: 210, height: 52 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: maxZ + 1,
      createdAt: now,
      updatedAt: now,
    };
    await s.mutate({ type: 'upsertZone', zone });
  },
  toggleZoneMinimized: async (zoneId) => {
    const s = get();
    const zone = s.zonesById[zoneId];
    if (!zone) return;
    if (!zone.isMinimized) {
      const members = getSpatialZoneMemberCardIds(
        zone,
        Object.values(s.zonesById),
        Object.values(s.cardsById)
      );
      await s.mutate({
        type: 'upsertZone',
        zone: { ...zone, isMinimized: true, minimizedCardIds: members, updatedAt: new Date().toISOString() },
      });
    } else {
      await s.mutate({
        type: 'upsertZone',
        zone: { ...zone, isMinimized: false, minimizedCardIds: [], updatedAt: new Date().toISOString() },
      });
    }
  },
  commitZoneDrag: async (zoneId, delta, memberCardIds) => {
    const s = get();
    const zone = s.zonesById[zoneId];
    set({ activeZoneDrag: null });
    if (!zone) return;
    const cardsToMove = zone.isMinimized ? zone.minimizedCardIds : memberCardIds;
    const nextZone: SpatialZone = zone.isMinimized
      ? {
          ...zone,
          collapsedFrame: {
            ...zone.collapsedFrame,
            x: zone.collapsedFrame.x + delta.x,
            y: zone.collapsedFrame.y + delta.y,
          },
          expandedFrame: {
            ...zone.expandedFrame,
            x: zone.expandedFrame.x + delta.x,
            y: zone.expandedFrame.y + delta.y,
          },
          updatedAt: new Date().toISOString(),
        }
      : {
          ...zone,
          expandedFrame: {
            ...zone.expandedFrame,
            x: zone.expandedFrame.x + delta.x,
            y: zone.expandedFrame.y + delta.y,
          },
          updatedAt: new Date().toISOString(),
        };
    await s.mutate({ type: 'upsertZone', zone: nextZone });
    for (const cid of cardsToMove) {
      const c = s.cardsById[cid];
      if (!c) continue;
      await s.mutate({
        type: 'updateCard',
        cardId: cid,
        patch: { frame: { ...c.frame, x: c.frame.x + delta.x, y: c.frame.y + delta.y } },
      });
    }
  },
  executeLauncherCard: async (cardId) => {
    const s = get();
    const card = s.cardsById[cardId];
    if (!card || card.cardType !== 'launcher') return;
    const lp: LauncherPayload =
      card.typePayload && 'kind' in card.typePayload && 'target' in card.typePayload
        ? (card.typePayload as LauncherPayload)
        : { kind: 'url', target: '', shortcutInputSegments: [], confirmBeforeLaunch: false, dismissOverlayOnLaunch: true };

    const placeholdersDisabled = Boolean(
      (card.typePayload as BaseCardOptionsPayload | null | undefined)?.disablePlaceholders
    );
    const doc = parsePlaceholders(lp.target, placeholdersDisabled);
    const clip = await window.summon.readPlainClipboard().catch(() => '');
    const ctx = {
      now: new Date(),
      clipboardText: clip,
      activeAppName: s.lastExternalAppName,
      shellDialect: 'posix' as PlaceholderShellDialect,
    };

    const run = async (renderedTarget: string) => {
      if (lp.kind === 'system_preset') {
        if (renderedTarget.startsWith('switch_profile:')) {
          const pid = renderedTarget.slice('switch_profile:'.length);
          await s.mutate({ type: 'switchProfile', profileId: pid });
          s.showToast('Switched profile', 'info');
        } else if (renderedTarget === 'unpin_all') {
          await window.summon.pinUnpinAll();
          s.showToast('Unpinned all floating cards', 'info');
        } else if (renderedTarget === 'clear_clipboard') {
          await window.summon.writePlainClipboard('');
          s.showToast('Clipboard cleared', 'info');
        } else if (renderedTarget === 'copy_datetime') {
          const iso = new Date().toISOString();
          await window.summon.writePlainClipboard(iso);
          s.showToast(`Copied ${iso}`, 'info');
        }
        if (lp.dismissOverlayOnLaunch) {
          void window.summon.hideOverlay({ restoreFocus: false, fastFade: true });
        }
        return;
      }
      if (lp.kind === 'apple_shortcut') {
        s.showToast('Apple Shortcuts launchers are macOS-only.', 'error');
        return;
      }
      const res = await window.summon.launcherExecute({ kind: lp.kind, target: renderedTarget });
      if (!res.ok) {
        s.showToast(res.error ?? 'Launch failed.', 'error');
      } else {
        s.showToast(`Launched “${card.title}”`, 'info');
        if (lp.dismissOverlayOnLaunch) {
          void window.summon.hideOverlay({ restoreFocus: false, fastFade: true });
        }
      }
    };

    if (!doc.hasInteractiveFields) {
      await run(renderPlaceholders(doc, {}, ctx));
      return;
    }
    s.setActiveFillerSession({
      cardId: card.id,
      document: doc,
      context: ctx,
      primaryActionLabel: 'Launch ↵',
      skipAutoPasteDefault: true,
      onSubmit: async (rendered) => {
        await run(rendered);
      },
    });
  },
  executeMacroCard: async (cardId) => {
    const s = get();
    const card = s.cardsById[cardId];
    if (!card || card.cardType !== 'macro') return;
    const flat = flattenMacroSteps(cardId, s.cardsById);
    if (!flat.ok) {
      s.showToast(flat.error, 'error');
      return;
    }
    const mp: MacroPayload =
      card.typePayload && 'steps' in card.typePayload
        ? (card.typePayload as MacroPayload)
        : { steps: [], errorPolicy: 'stop_on_error', dismissOverlayOnComplete: true };

    const runtimeOutputs = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
    const combined = combinedMacroPlaceholderTemplate(flat.steps, s.cardsById, card.profileId, runtimeOutputs);
    const doc = parsePlaceholders(combined, false);
    const clip = await window.summon.readPlainClipboard().catch(() => '');
    const ctx = {
      now: new Date(),
      clipboardText: clip,
      activeAppName: s.lastExternalAppName,
      shellDialect: 'posix' as PlaceholderShellDialect,
    };

    const runSteps = async (values: Record<string, string>) => {
      const renderStr = (tpl: string) => renderPlaceholders(parsePlaceholders(tpl, false), values, ctx);
      for (const step of flat.steps) {
        if (step.kind === 'delay') {
          const ms = Math.max(500, Math.min(30000, step.delaySeconds * 1000));
          await new Promise((r) => setTimeout(r, ms));
        } else if (step.kind === 'switch_profile' && step.targetProfileId) {
          await get().mutate({ type: 'switchProfile', profileId: step.targetProfileId });
        } else if (step.kind === 'pin_toggle' && step.targetCardId) {
          await window.summon.pinToggle(step.targetCardId);
        } else if (step.kind === 'card' && step.targetCardId) {
          const target = get().cardsById[step.targetCardId];
          if (!target) {
            if (mp.errorPolicy === 'stop_on_error') {
              get().showToast('Macro stopped: referenced card missing.', 'error');
              return;
            }
            continue;
          }
          if (target.cardType === 'snippet') {
            const res = resolveCard(target.id, target.profileId, get().cardsById);
            if (res.ok) await window.summon.writePlainClipboard(renderStr(res.text));
          } else if (target.cardType === 'terminal') {
            const cfg = await window.summon.termResolveConfig(target.id);
            await window.summon.termRunIfIdle({
              cardId: target.id,
              effectiveDirectory: cfg.effectiveDirectory,
              effectiveShell: cfg.effectiveShell,
              command: renderStr(target.terminalCommand),
            });
          } else if (target.cardType === 'browser') {
            if (step.browserAction === 'close') await window.summon.browserClose(target.id);
            else if (step.browserAction === 'minimize') await window.summon.browserMinimize(target.id);
            else await get().expandBrowserCard(target.id, renderStr(target.browserURL));
          } else if (target.cardType === 'checklist') {
            const cp = target.typePayload as ChecklistPayload | null;
            if (cp?.items) {
              const now = Date.now();
              await get().mutate({
                type: 'updateCard',
                cardId: target.id,
                patch: {
                  typePayload: {
                    ...cp,
                    items: cp.items.map((i) => ({ ...i, isChecked: Boolean(i.defaultChecked), updatedAtMs: now })),
                  },
                },
              });
            }
          } else if (target.cardType === 'launcher') {
            const lp = target.typePayload as LauncherPayload | null;
            if (lp && (lp.kind === 'url' || lp.kind === 'open_target')) {
              await window.summon.launcherExecute({ kind: lp.kind, target: renderStr(lp.target) });
            }
          } else if (target.cardType === 'ai_task') {
            const rt = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
            const res = resolveCard(target.id, target.profileId, get().cardsById, { runtimeOutputs: rt });
            if (res.ok) {
              await window.summon.aiTaskStart(target.id, renderStr(res.text));
            }
          }
        }
      }
      get().showToast(`Macro “${card.title}” completed (${flat.steps.length} steps)`, 'info');
      if (mp.dismissOverlayOnComplete) {
        void window.summon.hideOverlay({ restoreFocus: false, fastFade: true });
      }
    };

    if (!doc.hasInteractiveFields) {
      await runSteps({});
      return;
    }
    s.setActiveFillerSession({
      cardId: card.id,
      document: doc,
      context: ctx,
      primaryActionLabel: 'Run Macro ↵',
      skipAutoPasteDefault: true,
      onSubmit: async (_rendered, values) => {
        await runSteps(values);
      },
    });
  },
  setHoveredCardId: (cardId) => set({ hoveredCardId: cardId }),
  setHighlightedCardId: (cardId) => set({ highlightedCardId: cardId }),

  openCardEditor: (cardId, pushCurrent) => {
    set((s) => {
      const nextStack =
        pushCurrent && s.editingCardId && s.editingCardId !== cardId
          ? [
              ...s.editorBackStack,
              {
                cardId: s.editingCardId,
                profileId: s.activeProfileId,
                caretPos: pushCurrent.caretPos,
              },
            ]
          : s.editorBackStack;
      return {
        editingCardId: cardId,
        editorBackStack: nextStack,
        editorRestoreCaretPos: null,
        hoveredCardId: null,
      };
    });
    void get().syncBrowserOcclusion();
  },

  navigateEditorBack: () => {
    set((s) => {
      if (s.editorBackStack.length === 0) {
        return { editingCardId: null, editorRestoreCaretPos: null };
      }
      const prev = s.editorBackStack[s.editorBackStack.length - 1];
      return {
        editingCardId: prev.cardId,
        editorBackStack: s.editorBackStack.slice(0, -1),
        editorRestoreCaretPos: prev.caretPos,
      };
    });
  },

  closeCardEditor: () => {
    set({
      editingCardId: null,
      editorBackStack: [],
      editorRestoreCaretPos: null,
      highlightedCardId: null,
    });
    void get().syncBrowserOcclusion();
  },

  setActiveFillerSession: (session) => {
    set({ activeFillerSession: session });
    void get().syncBrowserOcclusion();
  },

  setQuickJumpOpen: (open) => {
    set({ quickJumpOpen: open });
    void get().syncBrowserOcclusion();
  },

  setIsPeekingOverlay: (peeking) => set({ isPeekingOverlay: peeking }),
  setProfileLocked: (locked) => set({ isProfileLocked: locked }),
  setAutoSwitchedAppName: (name) => set({ autoSwitchedAppName: name }),

  setCardTypePickerOpen: (open) => {
    set({ cardTypePickerOpen: open });
    void get().syncBrowserOcclusion();
  },

  setProfileModalOpen: (open) => {
    set({ profileModalOpen: open });
    void get().syncBrowserOcclusion();
  },

  setStarterBoardsModalOpen: (open) => {
    set({ starterBoardsModalOpen: open });
    void get().syncBrowserOcclusion();
  },

  dismissOnboarding: () => {
    try {
      window.localStorage?.setItem('summon.onboardingDismissed', '1');
    } catch {
      // ignore
    }
    set({ onboardingDismissed: true, starterBoardsModalOpen: false });
    void get().syncBrowserOcclusion();
  },

  setThemePopoverOpen: (open) => {
    set({ themePopoverOpen: open });
    void get().syncBrowserOcclusion();
  },

  setTrashModalOpen: (open) => {
    set({ trashModalOpen: open });
    void get().syncBrowserOcclusion();
  },

  refreshSyncStatus: async () => {
    const st = await window.summon.syncGetStatus().catch(() => null);
    set({ syncStatus: st });
  },

  setExportModalScope: (scope) => {
    set({ exportModalScope: scope });
    void get().syncBrowserOcclusion();
  },

  setImportModalPayload: (payload) => {
    set({ importModalPayload: payload });
    void get().syncBrowserOcclusion();
  },

  setDeleteConfirmCardId: (cardId) => {
    set({ deleteConfirmCardId: cardId });
    void get().syncBrowserOcclusion();
  },

  setBrowserFindOpen: (cardId, open) => {
    set((s) => ({
      browserFindOpenByCardId: { ...s.browserFindOpenByCardId, [cardId]: open },
    }));
    if (!open) {
      void window.summon.browserStopFind(cardId);
    }
  },

  setBrowserHistoryOpen: (cardId, open) => {
    set((s) => ({
      browserHistoryOpenByCardId: { ...s.browserHistoryOpenByCardId, [cardId]: open },
    }));
  },

  setBrowserClearConfirmCardId: (cardId) => {
    set({ browserClearConfirmCardId: cardId });
    void get().syncBrowserOcclusion();
  },

  setOpenAITaskCardId: (cardId) => {
    set({ openAITaskCardId: cardId });
    void window.summon.aiTaskSetOpenWindow?.(cardId);
    void get().syncBrowserOcclusion();
  },

  setOpenAIChatCardId: (cardId) => {
    set({ openAIChatCardId: cardId });
    void get().syncBrowserOcclusion();
  },

  syncBrowserOcclusion: async () => {
    const s = get();
    const shouldOcclude = Boolean(
      s.editingCardId ||
        s.activeFillerSession ||
        s.quickJumpOpen ||
        s.openAITaskCardId ||
        s.openAIChatCardId ||
        s.cardTypePickerOpen ||
        s.profileModalOpen ||
        s.starterBoardsModalOpen ||
        s.themePopoverOpen ||
        s.trashModalOpen ||
        s.exportModalScope ||
        s.importModalPayload ||
        s.deleteConfirmCardId ||
        s.pendingLauncherConfirmCardId ||
        s.browserClearConfirmCardId
    );
    if (shouldOcclude === lastOccludedState) return;
    const seq = ++occlusionSeq;
    lastOccludedState = shouldOcclude;
    const snapshots = await window.summon.browserSetOccluded(shouldOcclude);
    if (occlusionSeq !== seq) return;
    if (shouldOcclude) {
      set({ browserSnapshotsByCardId: snapshots });
    } else {
      set({ browserSnapshotsByCardId: {} });
    }
  },

  createCardAndEdit: async (cardType) => {
    const { usableSize, mutate, setCardTypePickerOpen, openCardEditor } = get();
    setCardTypePickerOpen(false);
    const res = await mutate({ type: 'createCard', cardType, usableSize });
    if (res.ok && res.createdCardId) {
      openCardEditor(res.createdCardId);
    }
  },

  expandBrowserCard: async (cardId, urlOverride?: string) => {
    const { cardsById, usableSize } = get();
    const card = cardsById[cardId];
    if (!card || card.cardType !== 'browser') return;
    const exp = adaptedBrowserExpandedFrame(card.browserExpandedFrame, usableSize);
    await window.summon.browserExpand(card.id, urlOverride ?? card.browserURL, {
      x: Math.round(exp.x),
      y: Math.round(exp.y + 44),
      width: Math.round(exp.width),
      height: Math.round(Math.max(120, exp.height - 44)),
    });
  },

  activateCard: async (cardId, opts) => {
    const {
      cardsById,
      local,
      lastExternalAppName,
      terminalStatesByCardId,
      browserStatesByCardId,
      showToast,
      setActiveFillerSession,
      expandBrowserCard,
      openCardEditor,
    } = get();
    const card = cardsById[cardId];
    if (!card) return;

    // Record recency for Quick-Jump
    set((s) => ({
      recentActivatedCardIds: [cardId, ...s.recentActivatedCardIds.filter((id) => id !== cardId)].slice(0, 12),
    }));

    const placeholdersDisabled = Boolean(
      (card.typePayload as BaseCardOptionsPayload | null | undefined)?.disablePlaceholders
    );

    const runWithPlaceholders = async (
      template: string,
      primaryActionLabel: string,
      shellDialect: PlaceholderShellDialect,
      onResolved: (rendered: string, skipAutoPaste: boolean) => Promise<void>
    ) => {
      const doc = parsePlaceholders(template, placeholdersDisabled);
      const clip = await window.summon.readPlainClipboard().catch(() => '');
      const ctx = {
        now: new Date(),
        clipboardText: clip,
        activeAppName: lastExternalAppName,
        shellDialect,
      };
      if (!doc.hasInteractiveFields) {
        const rendered = renderPlaceholders(doc, {}, ctx);
        await onResolved(rendered, Boolean(opts?.skipAutoPaste));
        return;
      }
      setActiveFillerSession({
        cardId: card.id,
        document: doc,
        context: ctx,
        primaryActionLabel,
        skipAutoPasteDefault: Boolean(opts?.skipAutoPaste),
        onSubmit: async (rendered, _vals, skip) => {
          await onResolved(rendered, skip);
        },
      });
    };

    if (card.cardType === 'snippet') {
      const resolved = resolveCard(card.id, card.profileId, cardsById);
      if (!resolved.ok) {
        showToast(resolved.message, 'error');
        return;
      }
      const primaryLabel = local.autoPasteEnabled && !opts?.skipAutoPaste ? 'Paste ↵' : 'Copy ↵';
      await runWithPlaceholders(resolved.text, primaryLabel, 'posix', async (rendered, skip) => {
        const res = await window.summon.copySnippetAndDismiss({
          cardId: card.id,
          profileId: card.profileId,
          skipAutoPaste: skip,
          overridePlainText: rendered,
        });
        if (!res.ok && res.errorMessage) {
          showToast(res.errorMessage, 'error');
        }
      });
      return;
    }

    if (card.cardType === 'terminal') {
      const cfg = await window.summon.termResolveConfig(card.id);
      const shellLower = (cfg.effectiveShell ?? '').toLowerCase();
      const dialect: PlaceholderShellDialect = shellLower.includes('cmd')
        ? 'cmd'
        : shellLower.includes('pwsh') || shellLower.includes('powershell')
          ? 'powershell'
          : 'posix';
      await runWithPlaceholders(card.terminalCommand, 'Run Command ↵', dialect, async (renderedCmd) => {
        const res = await window.summon.termRunIfIdle({
          cardId: card.id,
          effectiveDirectory: cfg.effectiveDirectory,
          effectiveShell: cfg.effectiveShell,
          command: renderedCmd,
        });
        if (!res.ok && res.error) {
          showToast(res.error, 'error');
        } else if (res.busy) {
          const procName = terminalStatesByCardId[card.id]?.processName;
          showToast(
            procName ? `“${card.title}” is already running (${procName}).` : `“${card.title}” is already running.`,
            'info'
          );
        }
      });
      return;
    }

    if (card.cardType === 'browser') {
      if (browserStatesByCardId[card.id]?.isExpanded) {
        await window.summon.browserMinimize(card.id);
      } else {
        await runWithPlaceholders(card.browserURL, 'Open ↵', 'posix', async (renderedUrl) => {
          await expandBrowserCard(card.id, renderedUrl);
        });
      }
      return;
    }

    if (card.cardType === 'ai_task') {
      const existing = get().aiTaskStatesByCardId[card.id];
      if (
        !opts?.forceNewAITaskRun &&
        existing &&
        (existing.status === 'running' ||
          existing.status === 'needs_input' ||
          existing.status === 'completed' ||
          existing.status === 'failed')
      ) {
        get().setOpenAITaskCardId(card.id);
        return;
      }
      const runtimeOutputs = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
      const resolved = resolveCard(card.id, card.profileId, cardsById, { runtimeOutputs });
      if (!resolved.ok) {
        showToast(resolved.message, 'error');
        return;
      }
      await runWithPlaceholders(resolved.text, 'Run Task ↵', 'posix', async (renderedPrompt) => {
        const nextState = await window.summon.aiTaskStart(card.id, renderedPrompt);
        if (nextState) {
          set((s) => ({
            aiTaskStatesByCardId: { ...s.aiTaskStatesByCardId, [card.id]: nextState },
          }));
          const payload = card.typePayload as { deliveryMode?: string } | null;
          if (!payload || payload.deliveryMode === 'open_window_live') {
            get().setOpenAITaskCardId(card.id);
          }
        }
      });
      return;
    }

    if (card.cardType === 'ai_chat') {
      get().setOpenAIChatCardId(card.id);
      return;
    }

    if (card.cardType === 'launcher') {
      const lp = card.typePayload as LauncherPayload | null;
      if (lp?.confirmBeforeLaunch) {
        get().setPendingLauncherConfirmCardId(card.id);
      } else {
        await get().executeLauncherCard(card.id);
      }
      return;
    }

    if (card.cardType === 'macro') {
      await get().executeMacroCard(card.id);
      return;
    }

    openCardEditor(card.id);
  },

  /**
   * 11-tier innermost-first Escape dismissal mirroring macOS CanvasStore.handleEscapeKey() 1:1.
   * Critical guard: yields immediately when focus is inside `.xterm` so Vim/Claude/shells receive Escape.
   */
  handleEscapeKey: () => {
    if (document.activeElement instanceof HTMLElement && document.activeElement.closest('.xterm')) {
      return false;
    }

    const s = get();
    // 0. Inline Merge-Tag Filler & Quick-Jump Palette
    if (s.activeFillerSession) {
      s.setActiveFillerSession(null);
      return true;
    }
    if (s.quickJumpOpen) {
      s.setQuickJumpOpen(false);
      return true;
    }
    // 1. Destructive confirmations (delete card / clear browser data / launcher confirm)
    if (s.pendingLauncherConfirmCardId) {
      s.setPendingLauncherConfirmCardId(null);
      return true;
    }
    if (s.deleteConfirmCardId) {
      s.setDeleteConfirmCardId(null);
      return true;
    }
    if (s.browserClearConfirmCardId) {
      s.setBrowserClearConfirmCardId(null);
      return true;
    }
    // 2. Import / Export modals
    if (s.importModalPayload) {
      s.setImportModalPayload(null);
      return true;
    }
    if (s.exportModalScope) {
      s.setExportModalScope(null);
      return true;
    }
    // 3. Profile management, Theme Studio popover & Workspace Trash modal
    if (s.trashModalOpen) {
      s.setTrashModalOpen(false);
      return true;
    }
    if (s.themePopoverOpen) {
      s.setThemePopoverOpen(false);
      return true;
    }
    if (s.profileModalOpen) {
      s.setProfileModalOpen(false);
      return true;
    }
    // 4. Card Type Picker
    if (s.cardTypePickerOpen) {
      s.setCardTypePickerOpen(false);
      return true;
    }
    // 5. Card Editor & AI Windows (pop Back stack first, then close editor)
    if (s.openAITaskCardId) {
      s.setOpenAITaskCardId(null);
      return true;
    }
    if (s.openAIChatCardId) {
      s.setOpenAIChatCardId(null);
      return true;
    }
    if (s.editingCardId) {
      if (s.editorBackStack.length > 0) {
        s.navigateEditorBack();
      } else {
        s.closeCardEditor();
      }
      return true;
    }
    // 6. Browser History popover (active profile only)
    const openHistoryCard = Object.entries(s.browserHistoryOpenByCardId).find(
      ([cardId, open]) => open && s.cardsById[cardId]?.profileId === s.activeProfileId
    )?.[0];
    if (openHistoryCard) {
      s.setBrowserHistoryOpen(openHistoryCard, false);
      return true;
    }
    // 7. Browser Find bar (active profile only)
    const openFindCard = Object.entries(s.browserFindOpenByCardId).find(
      ([cardId, open]) => open && s.cardsById[cardId]?.profileId === s.activeProfileId
    )?.[0];
    if (openFindCard) {
      s.setBrowserFindOpen(openFindCard, false);
      return true;
    }
    // 8. Expanded Browser cards in the active profile -> minimize back to canvas card
    const expandedBrowser = Object.values(s.browserStatesByCardId).find(
      (b) => b.isExpanded && s.cardsById[b.cardId]?.profileId === s.activeProfileId
    );
    if (expandedBrowser) {
      void window.summon.browserMinimize(expandedBrowser.cardId);
      return true;
    }
    // 9. Dismiss floating overlay & restore previous app focus
    void window.summon.hideOverlay({ restoreFocus: true, fastFade: false });
    return true;
  },
}));
