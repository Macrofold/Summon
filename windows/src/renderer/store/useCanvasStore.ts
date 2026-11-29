// Thin Zustand renderer mirror subscribing to Main WorkspaceController delta events + local ephemeral UI state.
// Owns per-profile cached search index (for < 5 ms 3,000-card @ search) and 11-tier innermost-first Escape stack.

import { create } from 'zustand';
import {
  BrowserStateEvent,
  HotkeyRegistrationStatus,
  StoreHealthState,
  TerminalProcessStateEvent,
  WorkspaceBootstrapState,
  WorkspaceDeltaEvent,
  WorkspaceMutation,
  WorkspaceMutationResult,
} from '../../shared/ipcContract';
import {
  IndexedCardSearchEntry,
  buildSearchIndex,
  buildSearchIndexEntry,
} from '../../shared/searchEngine';
import {
  Card,
  CardDraft,
  CardType,
  ExportScope,
  LocalDeviceSettings,
  PortableSettings,
  Profile,
  Size,
  ValidatedImportPayload,
  compareCardsByTitleAndId,
  createDefaultLocalDeviceSettings,
  createDefaultPortableSettings,
} from '../../shared/types';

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
  cardsById: Record<string, Card>;
  settings: PortableSettings;
  local: LocalDeviceSettings;
  activeProfileId: string;
  health: StoreHealthState;
  systemColorScheme: 'light' | 'dark';
  reducedMotion: boolean;
  highContrast: boolean;
  hotkeyStatus: HotkeyRegistrationStatus;

  // Cached per-profile search index for sub-5 ms 3,000-card @ search
  searchIndexProfileId: string;
  searchIndex: IndexedCardSearchEntry[];

  // Live Terminal & Browser runtime statuses from Main
  terminalStatesByCardId: Record<string, TerminalProcessStateEvent>;
  browserStatesByCardId: Record<string, BrowserStateEvent>;
  browserSnapshotsByCardId: Record<string, string | null>;
  browserFindOpenByCardId: Record<string, boolean>;
  browserHistoryOpenByCardId: Record<string, boolean>;
  browserClearConfirmCardId: string | null;

  // Overlay & Transient UI state (local to Overlay renderer)
  isOverlayVisible: boolean;
  invocationToken: number;
  usableSize: Size;
  shiftHeld: boolean;
  activeSnapGuide: SnapGuidePoint | null;
  hoveredCardId: string | null;
  highlightedCardId: string | null;

  // Modals & Editor navigation
  editingCardId: string | null;
  editorBackStack: EditorBackStackEntry[];
  editorRestoreCaretPos: number | null;
  cardTypePickerOpen: boolean;
  profileModalOpen: boolean;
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
  setHoveredCardId: (cardId: string | null) => void;
  setHighlightedCardId: (cardId: string | null) => void;

  openCardEditor: (cardId: string, pushCurrent?: { caretPos: number }) => void;
  navigateEditorBack: () => void;
  closeCardEditor: () => void;
  setCardTypePickerOpen: (open: boolean) => void;
  setProfileModalOpen: (open: boolean) => void;
  setExportModalScope: (scope: ExportScope | null) => void;
  setImportModalPayload: (payload: ValidatedImportPayload | null) => void;
  setDeleteConfirmCardId: (cardId: string | null) => void;

  setBrowserFindOpen: (cardId: string, open: boolean) => void;
  setBrowserHistoryOpen: (cardId: string, open: boolean) => void;
  setBrowserClearConfirmCardId: (cardId: string | null) => void;
  syncBrowserOcclusion: () => Promise<void>;

  createCardAndEdit: (cardType: CardType) => Promise<void>;
  handleEscapeKey: () => boolean;
}

let toastSeq = 0;
let toastTimer: ReturnType<typeof setTimeout> | null = null;
let subscriptionsWired = false;
let lastOccludedState = false;

function indexFromCards(profileId: string, cardsById: Record<string, Card>): IndexedCardSearchEntry[] {
  return buildSearchIndex(profileId, Object.values(cardsById));
}

function upsertInSearchIndex(
  index: IndexedCardSearchEntry[],
  card: Card,
  activeProfileId: string
): IndexedCardSearchEntry[] {
  if (card.profileId !== activeProfileId) {
    return index.filter((e) => e.card.id !== card.id);
  }
  const entry = buildSearchIndexEntry(card);
  const filtered = index.filter((e) => e.card.id !== card.id);
  filtered.push(entry);
  filtered.sort((a, b) => compareCardsByTitleAndId(a.card, b.card));
  return filtered;
}

function hydrateBootstrap(data: WorkspaceBootstrapState): Partial<CanvasMirrorState> {
  const cardsById: Record<string, Card> = {};
  for (const c of data.cards) cardsById[c.id] = c;
  return {
    initialized: true,
    profiles: data.profiles,
    cardsById,
    settings: data.settings,
    local: data.local,
    activeProfileId: data.activeProfileId,
    health: data.health,
    systemColorScheme: data.systemColorScheme,
    reducedMotion: data.reducedMotion,
    highContrast: data.highContrast,
    hotkeyStatus: data.hotkeyStatus,
    searchIndexProfileId: data.activeProfileId,
    searchIndex: indexFromCards(data.activeProfileId, cardsById),
  };
}

export const useCanvasStore = create<CanvasMirrorState>((set, get) => ({
  initialized: false,
  profiles: [],
  cardsById: {},
  settings: createDefaultPortableSettings(),
  local: createDefaultLocalDeviceSettings(),
  activeProfileId: '',
  health: { status: 'healthy', message: null, storagePath: '' },
  systemColorScheme: 'dark',
  reducedMotion: false,
  highContrast: false,
  hotkeyStatus: {
    accelerator: 'Control+Space',
    registered: false,
    conflictMessage: null,
    suggestedAlternates: [],
  },

  searchIndexProfileId: '',
  searchIndex: [],

  terminalStatesByCardId: {},
  browserStatesByCardId: {},
  browserSnapshotsByCardId: {},
  browserFindOpenByCardId: {},
  browserHistoryOpenByCardId: {},
  browserClearConfirmCardId: null,

  isOverlayVisible: true,
  invocationToken: 0,
  usableSize: {
    width: typeof window !== 'undefined' ? window.innerWidth : 1280,
    height: typeof window !== 'undefined' ? window.innerHeight : 800,
  },
  shiftHeld: false,
  activeSnapGuide: null,
  hoveredCardId: null,
  highlightedCardId: null,

  editingCardId: null,
  editorBackStack: [],
  editorRestoreCaretPos: null,
  cardTypePickerOpen: false,
  profileModalOpen: false,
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
        })
      );
      api.onOverlayShown((payload) => {
        if (document.activeElement instanceof HTMLElement) {
          document.activeElement.blur();
        }
        set({
          isOverlayVisible: true,
          invocationToken: payload.invocationToken,
          usableSize: { width: payload.workArea.width, height: payload.workArea.height },
          shiftHeld: false,
          activeSnapGuide: null,
        });
      });
      api.onOverlayHidden(() => {
        set({
          isOverlayVisible: false,
          shiftHeld: false,
          activeSnapGuide: null,
          hoveredCardId: null,
        });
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

    const [snap, browserStates] = await Promise.all([
      api.getSnapshot(),
      api.browserGetAllStates().catch(() => [] as BrowserStateEvent[]),
    ]);
    const browserMap: Record<string, BrowserStateEvent> = {};
    for (const b of browserStates) {
      if (b.isAlive) browserMap[b.cardId] = b;
    }
    set({
      ...hydrateBootstrap(snap),
      browserStatesByCardId: browserMap,
    });
  },

  applyDelta: (delta) => {
    set((s) => {
      switch (delta.kind) {
        case 'fullReset':
          return hydrateBootstrap(delta.state);

        case 'cardUpserted': {
          const cardsById = { ...s.cardsById, [delta.card.id]: delta.card };
          return {
            cardsById,
            searchIndex: upsertInSearchIndex(s.searchIndex, delta.card, s.activeProfileId),
          };
        }

        case 'cardDeleted': {
          const cardsById = { ...s.cardsById };
          delete cardsById[delta.cardId];
          const editingCardId = s.editingCardId === delta.cardId ? null : s.editingCardId;
          return {
            cardsById,
            editingCardId,
            editorBackStack: s.editorBackStack.filter((e) => e.cardId !== delta.cardId),
            searchIndex: s.searchIndex.filter((e) => e.card.id !== delta.cardId),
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

  setCardTypePickerOpen: (open) => {
    set({ cardTypePickerOpen: open });
    void get().syncBrowserOcclusion();
  },

  setProfileModalOpen: (open) => {
    set({ profileModalOpen: open });
    void get().syncBrowserOcclusion();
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
    void get().syncBrowserOcclusion();
  },

  setBrowserClearConfirmCardId: (cardId) => {
    set({ browserClearConfirmCardId: cardId });
    void get().syncBrowserOcclusion();
  },

  syncBrowserOcclusion: async () => {
    const s = get();
    const anyHistoryOpen = Object.values(s.browserHistoryOpenByCardId).some(Boolean);
    const shouldOcclude = Boolean(
      s.editingCardId ||
        s.cardTypePickerOpen ||
        s.profileModalOpen ||
        s.exportModalScope ||
        s.importModalPayload ||
        s.deleteConfirmCardId ||
        s.browserClearConfirmCardId ||
        anyHistoryOpen
    );
    if (shouldOcclude === lastOccludedState) return;
    lastOccludedState = shouldOcclude;
    const snapshots = await window.summon.browserSetOccluded(shouldOcclude);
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

  /**
   * 11-tier innermost-first Escape dismissal mirroring macOS CanvasStore.handleEscapeKey() 1:1.
   * Critical guard: yields immediately when focus is inside `.xterm` so Vim/Claude/shells receive Escape.
   */
  handleEscapeKey: () => {
    if (document.activeElement instanceof HTMLElement && document.activeElement.closest('.xterm')) {
      return false;
    }

    const s = get();
    // 1. Destructive confirmations (delete card / clear browser data)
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
    // 3. Profile management modal
    if (s.profileModalOpen) {
      s.setProfileModalOpen(false);
      return true;
    }
    // 4. Card Type Picker
    if (s.cardTypePickerOpen) {
      s.setCardTypePickerOpen(false);
      return true;
    }
    // 5. Card Editor (pop Back stack first, then close editor)
    if (s.editingCardId) {
      if (s.editorBackStack.length > 0) {
        s.navigateEditorBack();
      } else {
        s.closeCardEditor();
      }
      return true;
    }
    // 6. Browser History popover
    const openHistoryCard = Object.entries(s.browserHistoryOpenByCardId).find(([, open]) => open)?.[0];
    if (openHistoryCard) {
      s.setBrowserHistoryOpen(openHistoryCard, false);
      return true;
    }
    // 7. Browser Find bar
    const openFindCard = Object.entries(s.browserFindOpenByCardId).find(([, open]) => open)?.[0];
    if (openFindCard) {
      s.setBrowserFindOpen(openFindCard, false);
      return true;
    }
    // 8. Expanded Browser cards -> minimize back to canvas card
    const expandedBrowser = Object.values(s.browserStatesByCardId).find((b) => b.isExpanded);
    if (expandedBrowser) {
      void window.summon.browserMinimize(expandedBrowser.cardId);
      return true;
    }
    // 9. Dismiss floating overlay & restore previous app focus
    void window.summon.hideOverlay({ restoreFocus: true, fastFade: false });
    return true;
  },
}));
