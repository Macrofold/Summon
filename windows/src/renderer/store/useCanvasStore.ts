// Thin Zustand renderer mirror subscribing to Main WorkspaceController delta events + local ephemeral UI state.
// Owns per-profile cached search index (for < 5 ms 3,000-card @ search) and 11-tier innermost-first Escape stack.

import { create } from 'zustand';
import {
  adaptedBrowserExpandedFrame,
  adaptedCardFrame,
  adaptedEditorFrame,
  contextualEditorFrame,
} from '../../shared/geometryAdapter';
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
import { BacklinkEntry, canReach } from '../../shared/referenceGraph';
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
  StoredRect,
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
  cardDisplayTitle,
  compareCardsByTitleAndId,
  createDefaultLocalDeviceSettings,
  createDefaultPortableSettings,
  newUpperUUID,
} from '../../shared/types';
import type { ActivePlaceholderFillerSession } from '../overlay/InlineMergeTagFillerModal';

export type OverlayFocusedSurface =
  | { kind: 'none' }
  | { kind: 'masterList' }
  | { kind: 'card'; cardId: string }
  | { kind: 'zone'; zoneId: string }
  | { kind: 'expandedBrowser'; cardId: string }
  | { kind: 'expandedTerminal'; cardId: string }
  | { kind: 'cardEditor'; cardId: string }
  | { kind: 'aiTaskWindow'; cardId: string }
  | { kind: 'modal' };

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
  cardCount: number;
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
  zoneMemberCardIdsByZoneId: Record<string, string[]>;
  backlinksByTarget: Record<string, Record<string, number>>;
  topZByProfile: Record<string, { maxZ: number; soleTopCardId: string | null }>;

  // Live Terminal, Browser & AI runtime statuses from Main
  terminalStatesByCardId: Record<string, TerminalProcessStateEvent>;
  browserStatesByCardId: Record<string, BrowserStateEvent>;
  aiTaskStatesByCardId: Record<string, AITaskRunStatePayload>;
  aiBadgeByCardId: Record<string, string>;
  openAITaskCardId: string | null;
  expandedTerminalCardIds: string[];
  browserSnapshotsByCardId: Record<string, string | null>;
  browserFindOpenByCardId: Record<string, boolean>;
  browserHistoryOpenByCardId: Record<string, boolean>;
  browserClearConfirmCardId: string | null;
  activeExpandedBrowserCardId: string | null;
  focusedSurface: OverlayFocusedSurface;
  browserZOrder: string[];

  // Overlay & Transient UI state (local to Overlay renderer)
  isOverlayVisible: boolean;
  invocationToken: number;
  backdropSnapshotDataUrl: string | null;
  usableSize: Size;
  shiftHeld: boolean;
  activeSnapGuide: SnapGuidePoint | null;
  activeZoneDrag: {
    zoneId: string;
    memberCardIds: string[];
    memberCardIdSet: ReadonlySet<string>;
    delta: { x: number; y: number };
  } | null;
  pendingLauncherConfirmCardId: string | null;
  pendingScratchpadFocusCardId: string | null;
  pendingInlineRenameZoneId: string | null;
  hoveredCardId: string | null;
  highlightedCardId: string | null;

  // Modals & Editor navigation
  editingCardId: string | null;
  activeEditorAnchorFrame: StoredRect | null;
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
  filePreviewModalOpen: boolean;
  activePlanLimitPrompt: 'workspaces' | 'cards' | null;
  bannerToast: BannerToast | null;

  // Actions
  bootstrap: () => Promise<void>;
  applyDelta: (delta: WorkspaceDeltaEvent) => void;
  mutate: (cmd: WorkspaceMutation) => Promise<WorkspaceMutationResult>;
  showToast: (message: string, tone?: 'info' | 'error') => void;
  clearToast: () => void;

  setShiftHeld: (held: boolean) => void;
  setActiveSnapGuide: (pt: SnapGuidePoint | null) => void;
  setActiveZoneDrag: (
    drag: {
      zoneId: string;
      memberCardIds: string[];
      memberCardIdSet: ReadonlySet<string>;
      delta: { x: number; y: number };
    } | null
  ) => void;
  setPendingLauncherConfirmCardId: (cardId: string | null) => void;
  clearPendingScratchpadFocus: (cardId: string) => void;
  clearPendingInlineRenameZone: (zoneId: string) => void;
  clearActiveEditorAnchorFrame: () => void;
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
  clearEditorRestoreCaretPos: () => void;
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
  setFilePreviewModalOpen: (open: boolean) => void;
  setActivePlanLimitPrompt: (violation: 'workspaces' | 'cards' | null) => void;
  refreshSyncStatus: () => Promise<void>;

  setBrowserFindOpen: (cardId: string, open: boolean) => void;
  setBrowserHistoryOpen: (cardId: string, open: boolean) => void;
  setBrowserClearConfirmCardId: (cardId: string | null) => void;
  setActiveExpandedBrowserCardId: (cardId: string | null) => void;
  focusSurface: (surface: OverlayFocusedSurface) => void;
  closeFocusedWindow: () => boolean;
  syncBrowserOcclusion: () => Promise<void>;

  setOpenAITaskCardId: (cardId: string | null) => void;
  openExpandedTerminal: (cardId: string) => void;
  closeExpandedTerminal: (cardId: string, terminateProcess?: boolean) => void;
  createCardAndEdit: (cardType: CardType) => Promise<void>;
  activateCard: (cardId: string, opts?: { skipAutoPaste?: boolean; forceNewAITaskRun?: boolean }) => Promise<boolean>;
  expandBrowserCard: (cardId: string, urlOverride?: string) => Promise<void>;
  handleEscapeKey: () => boolean;
}

let toastSeq = 0;
let toastTimer: ReturnType<typeof setTimeout> | null = null;
let subscriptionsWired = false;
let lastOccludedState = false;
let occlusionSeq = 0;
const activeMacroControllers = new Map<string, { cancelled: boolean; waitingAITaskIds?: Set<string> }>();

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

function sameStringArray(a: readonly string[] | undefined, b: readonly string[]): boolean {
  if (!a || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i += 1) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

/**
 * Precomputes Spatial Zone member card IDs once per structural/frame/zone change (mirroring macOS
 * `activeZoneMemberCardIdsByZoneId`) and preserves per-zone array identity when unchanged so
 * typing, checkbox toggles, or dragging a card in Zone A never re-renders sibling zones.
 */
export function buildZoneMemberCardIdsMap(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  zonesById: Readonly<Record<string, SpatialZone>>,
  previous?: Readonly<Record<string, string[]>>
): Record<string, string[]> {
  const profileZones: SpatialZone[] = [];
  for (const z of Object.values(zonesById)) {
    if (z.profileId === profileId) profileZones.push(z);
  }
  if (profileZones.length === 0) return {};

  const profileCards: Card[] = [];
  for (const c of Object.values(cardsById)) {
    if (c.profileId === profileId) profileCards.push(c);
  }

  const out: Record<string, string[]> = {};
  for (const zone of profileZones) {
    const computed = getSpatialZoneMemberCardIds(zone, profileZones, profileCards);
    const prev = previous?.[zone.id];
    out[zone.id] = prev && sameStringArray(prev, computed) ? prev : computed;
  }
  return out;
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

function isMainOverlayWindow(): boolean {
  if (typeof window === 'undefined') return false;
  const search = window.location?.search ?? '';
  const pathname = window.location?.pathname ?? '';
  if (search.includes('pinnedCardId=')) return false;
  if (pathname.endsWith('settings.html')) return false;
  return true;
}

function buildTopZByProfile(
  cardsById: Readonly<Record<string, Card>>
): Record<string, { maxZ: number; soleTopCardId: string | null }> {
  const out: Record<string, { maxZ: number; soleTopCardId: string | null }> = {};
  for (const card of Object.values(cardsById)) {
    const cur = out[card.profileId];
    if (!cur || card.zIndex > cur.maxZ) {
      out[card.profileId] = { maxZ: card.zIndex, soleTopCardId: card.id };
    } else if (card.zIndex === cur.maxZ) {
      cur.soleTopCardId = null;
    }
  }
  return out;
}

function computeContextualAnchorFrame(
  targetCard: Card | undefined,
  settings: PortableSettings,
  usableSize: Size
): StoredRect | null {
  if (!targetCard || !targetCard.isDedicatedVisible) return null;
  const baseEditor = adaptedEditorFrame(settings.editorFrame, usableSize);
  return contextualEditorFrame(
    adaptedCardFrame(targetCard.frame, usableSize),
    { width: baseEditor.width, height: baseEditor.height },
    usableSize
  );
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
    cardCount: data.cards.length,
    settings: data.settings,
    local: data.local,
    activeProfileId: data.activeProfileId,
    health: data.health,
    systemColorScheme: data.systemColorScheme,
    reducedMotion: data.reducedMotion,
    highContrast: data.highContrast,
    reduceTransparency: Boolean(data.reduceTransparency),
    hotkeyStatus: data.hotkeyStatus,
    onboardingDismissed: Boolean(data.local.hasCompletedOnboarding),
    searchIndexProfileId: data.activeProfileId,
    searchIndex: indexFromCards(data.activeProfileId, cardsById),
    visibleCardIds: buildVisibleCardIds(data.activeProfileId, cardsById, zonesById),
    zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(data.activeProfileId, cardsById, zonesById),
    backlinksByTarget: buildBacklinksForProfile(data.activeProfileId, cardsById),
    topZByProfile: buildTopZByProfile(cardsById),
  };
}

export const useCanvasStore = create<CanvasMirrorState>((set, get) => ({
  initialized: false,
  profiles: [],
  zonesById: {},
  cardsById: {},
  cardCount: 0,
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
  zoneMemberCardIdsByZoneId: {},
  backlinksByTarget: {},
  topZByProfile: {},

  terminalStatesByCardId: {},
  browserStatesByCardId: {},
  aiTaskStatesByCardId: {},
  aiBadgeByCardId: {},
  openAITaskCardId: null,
  expandedTerminalCardIds: [],
  browserSnapshotsByCardId: {},
  browserFindOpenByCardId: {},
  browserHistoryOpenByCardId: {},
  browserClearConfirmCardId: null,
  activeExpandedBrowserCardId: null,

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
  pendingScratchpadFocusCardId: null,
  pendingInlineRenameZoneId: null,
  hoveredCardId: null,
  highlightedCardId: null,
  focusedSurface: { kind: 'none' },
  browserZOrder: [],

  editingCardId: null,
  activeEditorAnchorFrame: null,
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
  filePreviewModalOpen: false,
  activePlanLimitPrompt: null,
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
      api.onSyncStatusChanged((st) => {
        const prev = get().syncStatus;
        set({ syncStatus: st });
        if (!st) return;
        if (st.hasLocalPro && get().activePlanLimitPrompt) {
          get().setActivePlanLimitPrompt(null);
        }
        if (prev && !prev.hasCloudSync && st.hasCloudSync) {
          get().showToast('Summon Cloud Sync active', 'info');
        } else if (prev && !prev.hasLocalPro && st.proUnlockedPermanently) {
          get().showToast('Summon Pro unlocked permanently', 'info');
        }
      });
      api.onOverlayShown((payload) => {
        if ((payload as { workAreaUpdateOnly?: boolean }).workAreaUpdateOnly) {
          set({
            usableSize: { width: payload.workArea.width, height: payload.workArea.height },
          });
          return;
        }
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
      if (isMainOverlayWindow()) {
        api.onOverlayOpenCardEditor?.((cardId) => {
          get().openCardEditor(cardId);
        });
      }
      api.onAITaskStateChanged?.((payload) => {
        set((s) => ({
          aiTaskStatesByCardId: { ...s.aiTaskStatesByCardId, [payload.state.cardId]: payload.state },
          aiBadgeByCardId: { ...s.aiBadgeByCardId, [payload.state.cardId]: payload.badge },
        }));
        if (payload.openWindow) {
          get().setOpenAITaskCardId(payload.state.cardId);
        }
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
          activePlanLimitPrompt: null,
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

    const [snap, browserStates, syncSt, aiTaskStates] = await Promise.all([
      api.getSnapshot(),
      api.browserGetAllStates().catch(() => [] as BrowserStateEvent[]),
      api.syncGetStatus().catch(() => null),
      api.aiTaskGetAllStates?.().catch(() => ({} as Record<string, AITaskRunStatePayload>)) ??
        Promise.resolve({} as Record<string, AITaskRunStatePayload>),
    ]);
    const browserMap: Record<string, BrowserStateEvent> = {};
    for (const b of browserStates) {
      if (b.isAlive) browserMap[b.cardId] = b;
    }
    const aiBadgeMap: Record<string, string> = {};
    for (const [cid, st] of Object.entries(aiTaskStates ?? {})) {
      aiBadgeMap[cid] =
        st.status === 'needs_input'
          ? 'needsInput'
          : st.status === 'running'
            ? 'running'
            : st.status === 'failed'
              ? 'failed'
              : 'idle';
    }
    set({
      ...hydrateBootstrap(snap),
      browserStatesByCardId: browserMap,
      aiTaskStatesByCardId: aiTaskStates ?? {},
      aiBadgeByCardId: aiBadgeMap,
      syncStatus: syncSt,
      ...(snap.pendingExternalImport ? { importModalPayload: snap.pendingExternalImport } : {}),
    });
    void get().syncBrowserOcclusion();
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

          const hiddenByZone = Object.values(s.zonesById).some(
            (z) => z.profileId === s.activeProfileId && z.isMinimized && z.minimizedCardIds.includes(delta.card.id)
          );
          const wasVisible = s.visibleCardIds.includes(delta.card.id);
          const isVisible =
            delta.card.profileId === s.activeProfileId && delta.card.isDedicatedVisible && !hiddenByZone;
          let visibleCardIds = s.visibleCardIds;
          if (!wasVisible && isVisible) {
            visibleCardIds = [...s.visibleCardIds, delta.card.id];
          } else if (wasVisible && !isVisible) {
            visibleCardIds = s.visibleCardIds.filter((id) => id !== delta.card.id);
          }

          const geometryOrVisibilityChanged =
            delta.card.profileId === s.activeProfileId &&
            (!prevCard ||
              prevCard.profileId !== delta.card.profileId ||
              prevCard.isDedicatedVisible !== delta.card.isDedicatedVisible ||
              prevCard.frame.x !== delta.card.frame.x ||
              prevCard.frame.y !== delta.card.frame.y ||
              prevCard.frame.width !== delta.card.frame.width ||
              prevCard.frame.height !== delta.card.frame.height);
          const zoneMemberCardIdsByZoneId = geometryOrVisibilityChanged
            ? buildZoneMemberCardIdsMap(s.activeProfileId, cardsById, s.zonesById, s.zoneMemberCardIdsByZoneId)
            : s.zoneMemberCardIdsByZoneId;

          let topZByProfile = s.topZByProfile;
          const prevProfileId = prevCard?.profileId;
          const nextProfileId = delta.card.profileId;
          if (!prevCard || prevProfileId !== nextProfileId || prevCard.zIndex !== delta.card.zIndex) {
            const curTop = s.topZByProfile[nextProfileId];
            if ((!prevCard || prevProfileId === nextProfileId) && (!curTop || delta.card.zIndex > curTop.maxZ)) {
              topZByProfile = {
                ...s.topZByProfile,
                [nextProfileId]: { maxZ: delta.card.zIndex, soleTopCardId: delta.card.id },
              };
            } else {
              topZByProfile = buildTopZByProfile(cardsById);
            }
          }

          return {
            cardsById,
            cardCount: prevCard ? s.cardCount : s.cardCount + 1,
            visibleCardIds,
            zoneMemberCardIdsByZoneId,
            topZByProfile,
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
          const zoneMemberCardIdsByZoneId =
            prevCard?.profileId === s.activeProfileId
              ? buildZoneMemberCardIdsMap(s.activeProfileId, cardsById, s.zonesById, s.zoneMemberCardIdsByZoneId)
              : s.zoneMemberCardIdsByZoneId;
          const topZByProfile =
            prevCard && s.topZByProfile[prevCard.profileId]?.maxZ === prevCard.zIndex
              ? buildTopZByProfile(cardsById)
              : s.topZByProfile;
          const termStates = { ...s.terminalStatesByCardId };
          delete termStates[delta.cardId];
          const browserStates = { ...s.browserStatesByCardId };
          delete browserStates[delta.cardId];
          const aiBadges = { ...s.aiBadgeByCardId };
          delete aiBadges[delta.cardId];
          const clearFocused =
            (s.focusedSurface.kind === 'card' ||
              s.focusedSurface.kind === 'expandedBrowser' ||
              s.focusedSurface.kind === 'cardEditor' ||
              s.focusedSurface.kind === 'aiTaskWindow') &&
            s.focusedSurface.cardId === delta.cardId;
          return {
            cardsById,
            cardCount: prevCard ? Math.max(0, s.cardCount - 1) : s.cardCount,
            visibleCardIds,
            zoneMemberCardIdsByZoneId,
            topZByProfile,
            editingCardId,
            hoveredCardId: s.hoveredCardId === delta.cardId ? null : s.hoveredCardId,
            highlightedCardId: s.highlightedCardId === delta.cardId ? null : s.highlightedCardId,
            deleteConfirmCardId: s.deleteConfirmCardId === delta.cardId ? null : s.deleteConfirmCardId,
            pendingLauncherConfirmCardId:
              s.pendingLauncherConfirmCardId === delta.cardId ? null : s.pendingLauncherConfirmCardId,
            pendingScratchpadFocusCardId:
              s.pendingScratchpadFocusCardId === delta.cardId ? null : s.pendingScratchpadFocusCardId,
            browserClearConfirmCardId:
              s.browserClearConfirmCardId === delta.cardId ? null : s.browserClearConfirmCardId,
            openAITaskCardId: s.openAITaskCardId === delta.cardId ? null : s.openAITaskCardId,
            expandedTerminalCardIds: s.expandedTerminalCardIds.filter((id) => id !== delta.cardId),
            activeExpandedBrowserCardId:
              s.activeExpandedBrowserCardId === delta.cardId ? null : s.activeExpandedBrowserCardId,
            activeFillerSession: s.activeFillerSession?.cardId === delta.cardId ? null : s.activeFillerSession,
            browserZOrder: s.browserZOrder.filter((id) => id !== delta.cardId),
            focusedSurface: clearFocused ? { kind: 'none' } : s.focusedSurface,
            terminalStatesByCardId: termStates,
            browserStatesByCardId: browserStates,
            aiBadgeByCardId: aiBadges,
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
            zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(
              s.activeProfileId,
              s.cardsById,
              zonesById,
              s.zoneMemberCardIdsByZoneId
            ),
          };
        }

        case 'zoneDragCommitted': {
          const zonesById = { ...s.zonesById, [delta.zone.id]: delta.zone };
          const cardsById = { ...s.cardsById };
          for (const card of delta.cards) {
            cardsById[card.id] = card;
          }
          return {
            zonesById,
            cardsById,
            zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(
              s.activeProfileId,
              cardsById,
              zonesById,
              s.zoneMemberCardIdsByZoneId
            ),
            activeZoneDrag:
              s.activeZoneDrag?.zoneId === delta.zone.id ? null : s.activeZoneDrag,
          };
        }

        case 'zoneDeleted': {
          const zonesById = { ...s.zonesById };
          delete zonesById[delta.zoneId];
          return {
            zonesById,
            activeZoneDrag: s.activeZoneDrag?.zoneId === delta.zoneId ? null : s.activeZoneDrag,
            focusedSurface:
              s.focusedSurface.kind === 'zone' && s.focusedSurface.zoneId === delta.zoneId
                ? { kind: 'none' }
                : s.focusedSurface,
            visibleCardIds: buildVisibleCardIds(s.activeProfileId, s.cardsById, zonesById),
            zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(
              s.activeProfileId,
              s.cardsById,
              zonesById,
              s.zoneMemberCardIdsByZoneId
            ),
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
          const zonesById: Record<string, SpatialZone> = {};
          for (const zone of Object.values(s.zonesById)) {
            if (zone.profileId !== delta.profileId) zonesById[zone.id] = zone;
          }
          const activeProfileId = delta.nextActiveProfileId;
          return {
            profiles,
            zonesById,
            cardsById,
            cardCount: Object.keys(cardsById).length,
            activeProfileId,
            editingCardId: null,
            editorBackStack: [],
            searchIndexProfileId: activeProfileId,
            searchIndex: indexFromCards(activeProfileId, cardsById),
            visibleCardIds: buildVisibleCardIds(activeProfileId, cardsById, zonesById),
            zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(activeProfileId, cardsById, zonesById),
            backlinksByTarget: buildBacklinksForProfile(activeProfileId, cardsById),
            topZByProfile: buildTopZByProfile(cardsById),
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
            visibleCardIds: buildVisibleCardIds(delta.profileId, s.cardsById, s.zonesById),
            zoneMemberCardIdsByZoneId: buildZoneMemberCardIdsMap(delta.profileId, s.cardsById, s.zonesById),
            backlinksByTarget: buildBacklinksForProfile(delta.profileId, s.cardsById),
          };
        }

        case 'portableSettingsUpdated':
          return { settings: delta.settings };

        case 'localSettingsUpdated':
          return {
            local: delta.local,
            onboardingDismissed: Boolean(delta.local.hasCompletedOnboarding) || s.onboardingDismissed,
          };

        case 'draftUpdated':
          return { local: { ...s.local, drafts: delta.drafts as CardDraft[] } };
      }
    });
    void get().syncBrowserOcclusion();
  },

  mutate: async (cmd) => {
    const res = await window.summon.mutate(cmd);
    if (!res.ok) {
      if (res.planLimitViolation) {
        get().setActivePlanLimitPrompt(res.planLimitViolation);
      } else if (res.error) {
        get().showToast(res.error, 'error');
      }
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

  setShiftHeld: (held) => {
    if (get().shiftHeld !== held) set({ shiftHeld: held });
  },
  setActiveSnapGuide: (pt) => {
    const prev = get().activeSnapGuide;
    if (prev === pt || (prev && pt && prev.x === pt.x && prev.y === pt.y)) return;
    set({ activeSnapGuide: pt });
  },
  setActiveZoneDrag: (drag) => set({ activeZoneDrag: drag }),
  setPendingLauncherConfirmCardId: (cardId) => {
    set({ pendingLauncherConfirmCardId: cardId });
    void get().syncBrowserOcclusion();
  },
  clearPendingScratchpadFocus: (cardId) =>
    set((s) => (s.pendingScratchpadFocusCardId === cardId ? { pendingScratchpadFocusCardId: null } : s)),
  clearPendingInlineRenameZone: (zoneId) =>
    set((s) => (s.pendingInlineRenameZoneId === zoneId ? { pendingInlineRenameZoneId: null } : s)),
  clearActiveEditorAnchorFrame: () => set({ activeEditorAnchorFrame: null }),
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
    const res = await s.mutate({ type: 'upsertZone', zone });
    if (res.ok) {
      set({ pendingInlineRenameZoneId: zone.id });
    }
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
      // Keep user's custom collapsedFrame while clamping cleanly inside current usableSize
      const cw = Math.max(150, Math.min(zone.collapsedFrame.width, Math.max(150, s.usableSize.width - 16)));
      const ch = Math.max(44, Math.min(zone.collapsedFrame.height, Math.max(44, s.usableSize.height - 16)));
      const clampedCollapsed = {
        x: Math.min(Math.max(8, zone.collapsedFrame.x), Math.max(8, s.usableSize.width - cw - 8)),
        y: Math.min(Math.max(8, zone.collapsedFrame.y), Math.max(8, s.usableSize.height - ch - 8)),
        width: cw,
        height: ch,
      };
      await s.mutate({
        type: 'upsertZone',
        zone: {
          ...zone,
          collapsedFrame: clampedCollapsed,
          isMinimized: true,
          minimizedCardIds: members,
          updatedAt: new Date().toISOString(),
        },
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
    if (!zone) {
      set({ activeZoneDrag: null });
      return;
    }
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
    const cardMoves = cardsToMove
      .map((cid) => {
        const c = s.cardsById[cid];
        if (!c) return null;
        return {
          cardId: cid,
          frame: { ...c.frame, x: c.frame.x + delta.x, y: c.frame.y + delta.y },
        };
      })
      .filter((m): m is { cardId: string; frame: Card['frame'] } => m !== null);
    const res = await s.mutate({ type: 'commitZoneDrag', zone: nextZone, cardMoves });
    if (!res.ok) {
      set({ activeZoneDrag: null });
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
        s.showToast(`Launched “${cardDisplayTitle(card)}”`, 'info');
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
    const existingController = activeMacroControllers.get(cardId);
    if (existingController) {
      existingController.cancelled = true;
      for (const waitId of existingController.waitingAITaskIds ?? []) {
        void window.summon.aiTaskStop(waitId);
      }
      activeMacroControllers.delete(cardId);
      set((st) => ({ aiBadgeByCardId: { ...st.aiBadgeByCardId, [cardId]: 'idle' } }));
      get().showToast('Macro cancelled.', 'info');
      return;
    }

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

    const waitForAITaskCompletion = (
      targetCardId: string,
      controller: { cancelled: boolean; waitingAITaskIds?: Set<string> }
    ): Promise<'completed' | 'failed' | 'cancelled'> =>
      new Promise((resolve) => {
        let settled = false;
        let surfacedApproval = false;
        controller.waitingAITaskIds?.add(targetCardId);
        const finish = (outcome: 'completed' | 'failed' | 'cancelled') => {
          if (settled) return;
          settled = true;
          controller.waitingAITaskIds?.delete(targetCardId);
          clearInterval(cancelCheck);
          unsub();
          resolve(outcome);
        };
        const checkState = (st: AITaskRunStatePayload | undefined) => {
          if (controller.cancelled) return finish('cancelled');
          if (!st) return;
          if (st.status === 'needs_input' && !surfacedApproval) {
            surfacedApproval = true;
            get().setOpenAITaskCardId(targetCardId);
          }
          if (st.status === 'completed') finish('completed');
          else if (st.status === 'failed' || st.status === 'idle') finish('failed');
        };
        const unsub = useCanvasStore.subscribe((state) => {
          checkState(state.aiTaskStatesByCardId[targetCardId]);
        });
        const cancelCheck = setInterval(() => {
          if (controller.cancelled) finish('cancelled');
        }, 120);
        checkState(get().aiTaskStatesByCardId[targetCardId]);
      });

    const runSteps = async (values: Record<string, string>) => {
      const controller: { cancelled: boolean; waitingAITaskIds: Set<string> } = {
        cancelled: false,
        waitingAITaskIds: new Set<string>(),
      };
      activeMacroControllers.set(cardId, controller);
      set((st) => ({ aiBadgeByCardId: { ...st.aiBadgeByCardId, [cardId]: 'running' } }));

      let didAutoPasteDismiss = false;
      const renderStr = (
        tpl: string,
        disabled = false,
        shellDialect: PlaceholderShellDialect = 'posix'
      ) =>
        renderPlaceholders(parsePlaceholders(tpl, disabled), values, {
          ...ctx,
          shellDialect,
        });
      const isCardPlaceholdersDisabled = (c: Card): boolean =>
        Boolean((c.typePayload as BaseCardOptionsPayload | null | undefined)?.disablePlaceholders);
      const handleStepFailure = (msg: string): boolean => {
        if (mp.errorPolicy === 'stop_on_error') {
          get().showToast(`Macro stopped: ${msg}`, 'error');
          return true;
        }
        return false;
      };

      try {
        for (let idx = 0; idx < flat.steps.length; idx++) {
          if (controller.cancelled) return;
          const step = flat.steps[idx];
          const isFinalStep = idx === flat.steps.length - 1;

          if (step.kind === 'delay') {
            const ms = Math.max(500, Math.min(30000, step.delaySeconds * 1000));
            const start = Date.now();
            while (Date.now() - start < ms) {
              if (controller.cancelled) return;
              await new Promise((r) => setTimeout(r, Math.min(100, ms - (Date.now() - start))));
            }
          } else if (step.kind === 'switch_profile' && step.targetProfileId) {
            const r = await get().mutate({ type: 'switchProfile', profileId: step.targetProfileId });
            if (!r.ok && handleStepFailure(r.error ?? 'Failed to switch profile.')) return;
          } else if (step.kind === 'pin_toggle' && step.targetCardId) {
            const action = step.pinAction;
            const currentlyPinned = Boolean(
              get().local.cardLocalOverrides[step.targetCardId]?.pinnedState?.isPinned
            );
            if ((action === 'pin' && !currentlyPinned) || (action === 'unpin' && currentlyPinned)) {
              const r = await window.summon.pinToggle(step.targetCardId);
              if (!r.ok && handleStepFailure(r.error ?? 'Failed to toggle pin.')) return;
            }
          } else if (step.kind === 'card' && step.targetCardId) {
            const target = get().cardsById[step.targetCardId];
            if (!target) {
              if (handleStepFailure('Referenced card is missing.')) return;
              continue;
            }
            if (target.cardType === 'snippet') {
              const rt = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
              const targetDisabled = isCardPlaceholdersDisabled(target);
              const res = resolveCard(target.id, target.profileId, get().cardsById, {
                runtimeOutputs: rt,
                escapeUntrustedPlaceholders: !targetDisabled,
              });
              if (!res.ok) {
                if (handleStepFailure(res.message)) return;
                continue;
              }
              const renderedText = renderStr(res.text, targetDisabled, 'posix');
              if (isFinalStep && mp.dismissOverlayOnComplete && get().local.autoPasteEnabled) {
                const copyRes = await window.summon.copySnippetAndDismiss({
                  cardId: target.id,
                  profileId: target.profileId,
                  skipAutoPaste: false,
                  overridePlainText: renderedText,
                });
                didAutoPasteDismiss = true;
                if (!copyRes.ok && handleStepFailure(copyRes.errorMessage ?? 'Copy failed.')) return;
              } else {
                await window.summon.writePlainClipboard(renderedText);
              }
            } else if (target.cardType === 'terminal') {
              const cfg = await window.summon.termResolveConfig(target.id);
              const shellLower = (cfg.effectiveShell ?? '').toLowerCase();
              const dialect: PlaceholderShellDialect = shellLower.includes('cmd')
                ? 'cmd'
                : shellLower.includes('bash') ||
                    shellLower.includes('zsh') ||
                    shellLower.includes('wsl') ||
                    shellLower.endsWith('/sh')
                  ? 'posix'
                  : 'powershell';
              const r = await window.summon.termRunIfIdle({
                cardId: target.id,
                effectiveDirectory: cfg.effectiveDirectory,
                effectiveShell: cfg.effectiveShell,
                command: renderStr(target.terminalCommand, isCardPlaceholdersDisabled(target), dialect),
              });
              if (!r.ok && handleStepFailure(r.error ?? 'Terminal command failed.')) return;
            } else if (target.cardType === 'browser') {
              if (step.browserAction === 'close') await window.summon.browserClose(target.id);
              else if (step.browserAction === 'minimize') await window.summon.browserMinimize(target.id);
              else await get().expandBrowserCard(target.id, renderStr(target.browserURL, isCardPlaceholdersDisabled(target), 'posix'));
            } else if (target.cardType === 'checklist') {
              const cp = target.typePayload as ChecklistPayload | null;
              if (cp?.items) {
                const now = Date.now();
                const r = await get().mutate({
                  type: 'updateCard',
                  cardId: target.id,
                  patch: {
                    typePayload: {
                      ...cp,
                      items: cp.items.map((i) => ({ ...i, isChecked: Boolean(i.defaultChecked), updatedAtMs: now })),
                    },
                  },
                });
                if (!r.ok && handleStepFailure(r.error ?? 'Failed to reset checklist.')) return;
              }
            } else if (target.cardType === 'launcher') {
              const lp = target.typePayload as LauncherPayload | null;
              const lpDisabled = isCardPlaceholdersDisabled(target);
              if (lp?.kind === 'system_preset') {
                const renderedTarget = renderStr(lp.target, lpDisabled, 'posix');
                if (renderedTarget.startsWith('switch_profile:')) {
                  await get().mutate({
                    type: 'switchProfile',
                    profileId: renderedTarget.slice('switch_profile:'.length),
                  });
                } else if (renderedTarget === 'unpin_all') {
                  await window.summon.pinUnpinAll();
                } else if (renderedTarget === 'clear_clipboard') {
                  await window.summon.writePlainClipboard('');
                } else if (renderedTarget === 'copy_datetime') {
                  await window.summon.writePlainClipboard(new Date().toISOString());
                }
              } else if (lp && (lp.kind === 'url' || lp.kind === 'open_target')) {
                const r = await window.summon.launcherExecute({
                  kind: lp.kind,
                  target: renderStr(lp.target, lpDisabled, 'posix'),
                });
                if (!r.ok && handleStepFailure(r.error ?? 'Launcher failed.')) return;
              }
            } else if (target.cardType === 'ai_task') {
              const rt = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
              const targetDisabled = isCardPlaceholdersDisabled(target);
              const res = resolveCard(target.id, target.profileId, get().cardsById, {
                runtimeOutputs: rt,
                escapeUntrustedPlaceholders: !targetDisabled,
              });
              if (!res.ok) {
                if (handleStepFailure(res.message)) return;
                continue;
              }
              const started = await window.summon.aiTaskStart(
                target.id,
                renderStr(res.text, targetDisabled, 'posix')
              );
              if (!started) {
                if (handleStepFailure(`Failed to start AI Task “${cardDisplayTitle(target)}”.`)) return;
                continue;
              }
              set((st) => ({
                aiTaskStatesByCardId: { ...st.aiTaskStatesByCardId, [target.id]: started },
              }));
              const targetPayload = target.typePayload as { deliveryMode?: string } | null;
              if (!targetPayload || targetPayload.deliveryMode === 'open_window_live') {
                get().setOpenAITaskCardId(target.id);
              }
              const laterStepDependsOnAI = flat.steps
                .slice(idx + 1)
                .some(
                  (later) =>
                    later.kind === 'card' &&
                    later.targetCardId &&
                    canReach(later.targetCardId, target.id, target.profileId, get().cardsById)
                );
              if (step.aiRunMode === 'wait' || laterStepDependsOnAI) {
                // Only wait if `started` is still running/needs_input (prevents race with an immediate completion/failure).
                if (started.status === 'failed' || started.status === 'idle') {
                  if (handleStepFailure(`AI Task “${cardDisplayTitle(target)}” did not complete.`)) return;
                } else if (started.status !== 'completed') {
                  const outcome = await waitForAITaskCompletion(target.id, controller);
                  if (outcome === 'cancelled') return;
                  if (outcome === 'failed' && handleStepFailure(`AI Task “${cardDisplayTitle(target)}” did not complete.`)) return;
                }
              }
            } else if (target.cardType === 'ai_chat') {
              get().setOpenAITaskCardId(target.id);
            }
          }
        }
        get().showToast(`Macro “${cardDisplayTitle(card)}” completed (${flat.steps.length} steps)`, 'info');
        if (mp.dismissOverlayOnComplete && !didAutoPasteDismiss) {
          void window.summon.hideOverlay({ restoreFocus: false, fastFade: true });
        }
      } finally {
        if (activeMacroControllers.get(cardId) === controller) {
          activeMacroControllers.delete(cardId);
        }
        set((st) => ({ aiBadgeByCardId: { ...st.aiBadgeByCardId, [cardId]: 'idle' } }));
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
      const targetCard = s.cardsById[cardId];
      const contextualAnchor = computeContextualAnchorFrame(targetCard, s.settings, s.usableSize);
      return {
        editingCardId: cardId,
        activeEditorAnchorFrame: contextualAnchor,
        editorBackStack: nextStack,
        editorRestoreCaretPos: null,
        hoveredCardId: null,
        focusedSurface: { kind: 'cardEditor', cardId },
      };
    });
    void get().syncBrowserOcclusion();
  },

  navigateEditorBack: () => {
    set((s) => {
      if (s.editorBackStack.length === 0) {
        return {
          editingCardId: null,
          activeEditorAnchorFrame: null,
          editorRestoreCaretPos: null,
          focusedSurface: s.focusedSurface.kind === 'cardEditor' ? { kind: 'none' } : s.focusedSurface,
        };
      }
      const prev = s.editorBackStack[s.editorBackStack.length - 1];
      const prevCard = s.cardsById[prev.cardId];
      return {
        editingCardId: prev.cardId,
        activeEditorAnchorFrame: computeContextualAnchorFrame(prevCard, s.settings, s.usableSize),
        editorBackStack: s.editorBackStack.slice(0, -1),
        editorRestoreCaretPos: prev.caretPos,
        focusedSurface: { kind: 'cardEditor', cardId: prev.cardId },
      };
    });
  },

  closeCardEditor: () => {
    set((s) => ({
      editingCardId: null,
      activeEditorAnchorFrame: null,
      editorBackStack: [],
      editorRestoreCaretPos: null,
      highlightedCardId: null,
      focusedSurface: s.focusedSurface.kind === 'cardEditor' ? { kind: 'none' } : s.focusedSurface,
    }));
    void get().syncBrowserOcclusion();
  },

  clearEditorRestoreCaretPos: () => set({ editorRestoreCaretPos: null }),

  setActiveFillerSession: (session) => {
    set({ activeFillerSession: session });
    void get().syncBrowserOcclusion();
  },

  setQuickJumpOpen: (open) => {
    set({ quickJumpOpen: open });
    void get().syncBrowserOcclusion();
  },

  setIsPeekingOverlay: (peeking) => set({ isPeekingOverlay: peeking }),
  setProfileLocked: (locked) => {
    set({ isProfileLocked: locked });
    void window.summon.setProfileLocked?.(locked);
  },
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
    set({ onboardingDismissed: true, starterBoardsModalOpen: false });
    void get().mutate({ type: 'updateLocalSettings', patch: { hasCompletedOnboarding: true } });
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

  setFilePreviewModalOpen: (open) => {
    if (get().filePreviewModalOpen === open) return;
    set({ filePreviewModalOpen: open });
    void get().syncBrowserOcclusion();
  },

  setActivePlanLimitPrompt: (violation) => {
    set({ activePlanLimitPrompt: violation });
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

  setActiveExpandedBrowserCardId: (cardId) =>
    set((s) => {
      if (!cardId) return { activeExpandedBrowserCardId: null };
      return {
        activeExpandedBrowserCardId: cardId,
        focusedSurface: { kind: 'expandedBrowser', cardId },
        browserZOrder: [...s.browserZOrder.filter((id) => id !== cardId), cardId],
      };
    }),

  focusSurface: (surface) =>
    set((s) => {
      if (surface.kind === 'expandedBrowser') {
        return {
          focusedSurface: surface,
          activeExpandedBrowserCardId: surface.cardId,
          browserZOrder: [...s.browserZOrder.filter((id) => id !== surface.cardId), surface.cardId],
        };
      }
      return { focusedSurface: surface };
    }),

  closeFocusedWindow: () => {
    const s = get();
    // Active blocking modals close first on Ctrl+W
    if (s.activeFillerSession) { s.setActiveFillerSession(null); return true; }
    if (s.quickJumpOpen) { s.setQuickJumpOpen(false); return true; }
    if (s.pendingLauncherConfirmCardId) { s.setPendingLauncherConfirmCardId(null); return true; }
    if (s.deleteConfirmCardId) { s.setDeleteConfirmCardId(null); return true; }
    if (s.browserClearConfirmCardId) { s.setBrowserClearConfirmCardId(null); return true; }
    if (s.importModalPayload) { s.setImportModalPayload(null); return true; }
    if (s.exportModalScope) { s.setExportModalScope(null); return true; }
    if (s.starterBoardsModalOpen) { s.setStarterBoardsModalOpen(false); return true; }
    if (s.trashModalOpen) { s.setTrashModalOpen(false); return true; }
    if (s.themePopoverOpen) { s.setThemePopoverOpen(false); return true; }
    if (s.profileModalOpen) { s.setProfileModalOpen(false); return true; }
    if (s.cardTypePickerOpen) { s.setCardTypePickerOpen(false); return true; }

    switch (s.focusedSurface.kind) {
      case 'expandedBrowser': {
        const cid = s.focusedSurface.cardId;
        if (!s.browserStatesByCardId[cid]?.isExpanded) {
          set({ focusedSurface: { kind: 'none' } });
          return false;
        }
        set((cur) => ({
          focusedSurface: { kind: 'none' },
          activeExpandedBrowserCardId:
            cur.activeExpandedBrowserCardId === cid ? null : cur.activeExpandedBrowserCardId,
          browserZOrder: cur.browserZOrder.filter((id) => id !== cid),
        }));
        void window.summon?.browserClose?.(cid);
        return true;
      }
      case 'cardEditor': {
        if (s.editingCardId !== s.focusedSurface.cardId) {
          set({ focusedSurface: { kind: 'none' } });
          return false;
        }
        s.closeCardEditor();
        return true;
      }
      case 'aiTaskWindow': {
        if (s.openAITaskCardId !== s.focusedSurface.cardId) {
          set({ focusedSurface: { kind: 'none' } });
          return false;
        }
        s.setOpenAITaskCardId(null);
        return true;
      }
      case 'expandedTerminal': {
        const cid = s.focusedSurface.cardId;
        if (!s.expandedTerminalCardIds.includes(cid)) {
          set({ focusedSurface: { kind: 'none' } });
          return false;
        }
        s.closeExpandedTerminal(cid, false);
        return true;
      }
      default:
        return false;
    }
  },

  setOpenAITaskCardId: (cardId) => {
    set((s) => ({
      openAITaskCardId: cardId,
      focusedSurface: cardId
        ? { kind: 'aiTaskWindow', cardId }
        : s.focusedSurface.kind === 'aiTaskWindow'
          ? { kind: 'none' }
          : s.focusedSurface,
    }));
    void window.summon.aiTaskSetOpenWindow?.(cardId);
    void get().syncBrowserOcclusion();
  },

  openExpandedTerminal: (cardId) => {
    set((s) => ({
      expandedTerminalCardIds: [...s.expandedTerminalCardIds.filter((id) => id !== cardId), cardId],
      focusedSurface: { kind: 'expandedTerminal', cardId },
    }));
    void get().syncBrowserOcclusion();
  },

  closeExpandedTerminal: (cardId) => {
    set((s) => {
      const nextIds = s.expandedTerminalCardIds.filter((id) => id !== cardId);
      const nextFocus =
        s.focusedSurface.kind === 'expandedTerminal' && s.focusedSurface.cardId === cardId
          ? nextIds.length > 0
            ? { kind: 'expandedTerminal' as const, cardId: nextIds[nextIds.length - 1] }
            : { kind: 'none' as const }
          : s.focusedSurface;
      return {
        expandedTerminalCardIds: nextIds,
        focusedSurface: nextFocus,
      };
    });
    void get().syncBrowserOcclusion();
  },

  syncBrowserOcclusion: async () => {
    // Only the main Overlay window hosts Chromium WebContentsViews; Pinned & Settings windows MUST NOT toggle main occlusion!
    if (!isMainOverlayWindow()) return;
    const s = get();
    const showFirstRunOnboarding =
      s.initialized && !s.onboardingDismissed && s.cardCount === 0;
    const shouldOcclude = Boolean(
      s.editingCardId ||
        s.activeFillerSession ||
        s.quickJumpOpen ||
        s.openAITaskCardId ||
        s.expandedTerminalCardIds.length > 0 ||
        s.cardTypePickerOpen ||
        s.profileModalOpen ||
        s.starterBoardsModalOpen ||
        showFirstRunOnboarding ||
        s.themePopoverOpen ||
        s.trashModalOpen ||
        s.exportModalScope ||
        s.importModalPayload ||
        s.deleteConfirmCardId ||
        s.filePreviewModalOpen ||
        s.pendingLauncherConfirmCardId ||
        s.activePlanLimitPrompt ||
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
    const { usableSize, mutate, setCardTypePickerOpen, openCardEditor, focusSurface } = get();
    setCardTypePickerOpen(false);
    const instantZeroConfig =
      cardType === 'scratchpad' || cardType === 'checklist' || cardType === 'file_board';
    const res = await mutate({
      type: 'createCard',
      cardType,
      usableSize,
      initialTitle: '',
    });
    if (res.ok && res.createdCardId) {
      if (instantZeroConfig) {
        if (cardType === 'scratchpad') {
          set({ pendingScratchpadFocusCardId: res.createdCardId });
        }
        focusSurface({ kind: 'card', cardId: res.createdCardId });
      } else {
        openCardEditor(res.createdCardId);
      }
    }
  },

  expandBrowserCard: async (cardId, urlOverride?: string) => {
    const { cardsById, usableSize } = get();
    const card = cardsById[cardId];
    if (!card || card.cardType !== 'browser') return;
    get().focusSurface({ kind: 'expandedBrowser', cardId });
    const exp = adaptedBrowserExpandedFrame(card.browserExpandedFrame, usableSize);
    await window.summon.browserExpand(card.id, urlOverride ?? card.browserURL, {
      x: Math.round(exp.x + 8),
      y: Math.round(exp.y + 44),
      width: Math.round(Math.max(100, exp.width - 16)),
      height: Math.round(Math.max(120, exp.height - 52)),
    });
  },

  activateCard: async (cardId, opts): Promise<boolean> => {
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
    if (!card) return false;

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
      onResolved: (rendered: string, skipAutoPaste: boolean) => Promise<boolean>
    ): Promise<boolean> => {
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
        return await onResolved(rendered, Boolean(opts?.skipAutoPaste));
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
      return false;
    };

    if (card.cardType === 'snippet') {
      const runtimeOutputs = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
      const resolved = resolveCard(card.id, card.profileId, cardsById, {
        runtimeOutputs,
        escapeUntrustedPlaceholders: !placeholdersDisabled,
      });
      if (!resolved.ok) {
        showToast(resolved.message, 'error');
        return false;
      }
      const primaryLabel = local.autoPasteEnabled && !opts?.skipAutoPaste ? 'Paste ↵' : 'Copy ↵';
      return await runWithPlaceholders(resolved.text, primaryLabel, 'posix', async (rendered, skip) => {
        const res = await window.summon.copySnippetAndDismiss({
          cardId: card.id,
          profileId: card.profileId,
          skipAutoPaste: skip,
          overridePlainText: rendered,
        });
        if (!res.ok) {
          if (res.errorMessage) showToast(res.errorMessage, 'error');
          return false;
        }
        return true;
      });
    }

    if (card.cardType === 'terminal') {
      const cfg = await window.summon.termResolveConfig(card.id);
      const shellLower = (cfg.effectiveShell ?? '').toLowerCase();
      const dialect: PlaceholderShellDialect = shellLower.includes('cmd')
        ? 'cmd'
        : shellLower.includes('bash') ||
            shellLower.includes('zsh') ||
            shellLower.includes('wsl') ||
            shellLower.endsWith('/sh')
          ? 'posix'
          : 'powershell';
      return await runWithPlaceholders(card.terminalCommand, 'Run Command ↵', dialect, async (renderedCmd) => {
        if (!card.showMiniTerminalOnCard && !get().local.cardLocalOverrides[card.id]?.pinnedState?.isPinned) {
          get().openExpandedTerminal(card.id);
        }
        const res = await window.summon.termRunIfIdle({
          cardId: card.id,
          effectiveDirectory: cfg.effectiveDirectory,
          effectiveShell: cfg.effectiveShell,
          command: renderedCmd,
        });
        if (!res.ok) {
          if (res.error) showToast(res.error, 'error');
          return false;
        }
        if (res.busy) {
          const procName = terminalStatesByCardId[card.id]?.processName;
          const label = cardDisplayTitle(card);
          showToast(
            procName ? `“${label}” is already running (${procName}).` : `“${label}” is already running.`,
            'info'
          );
          return false;
        }
        return true;
      });
    }

    if (card.cardType === 'browser') {
      if (browserStatesByCardId[card.id]?.isExpanded) {
        await window.summon.browserMinimize(card.id);
        return true;
      }
      return await runWithPlaceholders(card.browserURL, 'Open ↵', 'posix', async (renderedUrl) => {
        await expandBrowserCard(card.id, renderedUrl);
        return true;
      });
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
        return true;
      }
      const runtimeOutputs = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
      const resolved = resolveCard(card.id, card.profileId, cardsById, {
        runtimeOutputs,
        escapeUntrustedPlaceholders: !placeholdersDisabled,
      });
      if (!resolved.ok) {
        if (resolved.error.kind === 'emptyResolvedOutput') {
          get().setOpenAITaskCardId(card.id);
          return true;
        }
        showToast(resolved.message, 'error');
        return false;
      }
      return await runWithPlaceholders(resolved.text, 'Run Task ↵', 'posix', async (renderedPrompt) => {
        const nextState = await window.summon.aiTaskStart(card.id, renderedPrompt);
        if (nextState) {
          set((s) => ({
            aiTaskStatesByCardId: { ...s.aiTaskStatesByCardId, [card.id]: nextState },
          }));
          const payload = card.typePayload as { deliveryMode?: string } | null;
          if (!payload || payload.deliveryMode === 'open_window_live') {
            get().setOpenAITaskCardId(card.id);
          } else if (payload.deliveryMode === 'auto_copy_paste') {
            void window.summon.hideOverlay({ restoreFocus: true, fastFade: true });
          }
          return true;
        }
        return false;
      });
    }

    if (card.cardType === 'ai_chat') {
      const chatPayload = card.typePayload as { initialPrompt?: string } | null;
      const existing = get().aiTaskStatesByCardId[card.id];
      const kickoff = chatPayload?.initialPrompt?.trim() ?? '';
      if (kickoff && (!existing || (existing.status === 'idle' && existing.messages.length === 0))) {
        return await runWithPlaceholders(kickoff, 'Start Chat ↵', 'posix', async (renderedKickoff) => {
          get().setOpenAITaskCardId(card.id);
          const nextState = await window.summon.aiTaskFollowUp(card.id, renderedKickoff, {
            expandedPrompt: renderedKickoff,
          });
          if (nextState) {
            set((s) => ({
              aiTaskStatesByCardId: { ...s.aiTaskStatesByCardId, [card.id]: nextState },
            }));
          }
          return true;
        });
      }
      get().setOpenAITaskCardId(card.id);
      return true;
    }

    if (card.cardType === 'launcher') {
      const lp = card.typePayload as LauncherPayload | null;
      if (lp?.confirmBeforeLaunch) {
        get().setPendingLauncherConfirmCardId(card.id);
        return false;
      }
      await get().executeLauncherCard(card.id);
      return true;
    }

    if (card.cardType === 'macro') {
      await get().executeMacroCard(card.id);
      return true;
    }

    openCardEditor(card.id);
    return true;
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
    // 1. Destructive confirmations & plan limit modal (launcher confirm / Summon Free cap / delete card / clear browser data)
    if (s.pendingLauncherConfirmCardId) {
      s.setPendingLauncherConfirmCardId(null);
      return true;
    }
    if (s.activePlanLimitPrompt) {
      s.setActivePlanLimitPrompt(null);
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
    // 3. Profile management, Starter Boards / Onboarding, Theme Studio popover & Workspace Trash modal
    if (s.starterBoardsModalOpen) {
      s.setStarterBoardsModalOpen(false);
      return true;
    }
    if (s.initialized && !s.onboardingDismissed && s.cardCount === 0) {
      s.dismissOnboarding();
      return true;
    }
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
    const activeExpandedTerms = s.expandedTerminalCardIds.filter(
      (id) => s.cardsById[id]?.profileId === s.activeProfileId
    );
    if (activeExpandedTerms.length > 0) {
      s.closeExpandedTerminal(activeExpandedTerms[activeExpandedTerms.length - 1], false);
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
