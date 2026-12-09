// Minimal sandboxed preload bridge exposing strictly typed IPC calls on window.summon.

import { contextBridge, ipcRenderer, IpcRendererEvent, webUtils } from 'electron';
import {
  BrowserMenuActionEvent,
  BrowserStateEvent,
  BrowserToastEvent,
  IPC_CHANNELS,
  OverlayShownPayload,
  StoreHealthState,
  SummonPreloadAPI,
  SystemAppearancePayload,
  TerminalDataEvent,
  TerminalProcessStateEvent,
  WindowsSyncStatusSnapshot,
  WorkspaceDeltaEvent,
} from '../shared/ipcContract';

function subscribe<T>(channel: string, listener: (payload: T) => void): () => void {
  const handler = (_event: IpcRendererEvent, payload: T) => listener(payload);
  ipcRenderer.on(channel, handler);
  return () => {
    ipcRenderer.removeListener(channel, handler);
  };
}

const api: SummonPreloadAPI = {
  // Workspace
  getSnapshot: () => ipcRenderer.invoke(IPC_CHANNELS.STORE_GET_SNAPSHOT),
  mutate: (cmd) => ipcRenderer.invoke(IPC_CHANNELS.STORE_MUTATE, cmd),
  revealStorageFolder: () => ipcRenderer.invoke(IPC_CHANNELS.STORE_REVEAL_FOLDER),
  onStoreDelta: (listener) => subscribe<WorkspaceDeltaEvent>(IPC_CHANNELS.STORE_DELTA, listener),
  onHealthChanged: (listener) => subscribe<StoreHealthState>(IPC_CHANNELS.STORE_HEALTH_CHANGED, listener),

  // Overlay & Hotkey
  hideOverlay: (opts) => ipcRenderer.invoke(IPC_CHANNELS.OVERLAY_HIDE, opts ?? {}),
  openSettings: (initialTab) => ipcRenderer.invoke(IPC_CHANNELS.OVERLAY_OPEN_SETTINGS, initialTab),
  onSettingsSelectTab: (listener) => subscribe<string>(IPC_CHANNELS.SETTINGS_SELECT_TAB, listener),
  setAuxiliaryModal: (open) => ipcRenderer.invoke(IPC_CHANNELS.OVERLAY_SET_AUXILIARY_MODAL, open),
  setProfileLocked: (locked) => ipcRenderer.invoke(IPC_CHANNELS.OVERLAY_SET_PROFILE_LOCKED, locked),
  promotePeek: () => ipcRenderer.invoke(IPC_CHANNELS.OVERLAY_PROMOTE_PEEK),
  registerHotkey: (accelerator) => ipcRenderer.invoke(IPC_CHANNELS.HOTKEY_REGISTER, accelerator),
  onOverlayShown: (listener) => subscribe<OverlayShownPayload>(IPC_CHANNELS.OVERLAY_SHOWN, listener),
  onOverlayHidden: (listener) => {
    const handler = () => listener();
    ipcRenderer.on(IPC_CHANNELS.OVERLAY_HIDDEN, handler);
    return () => ipcRenderer.removeListener(IPC_CHANNELS.OVERLAY_HIDDEN, handler);
  },
  onOverlayPeekStateChanged: (listener) =>
    subscribe<{ peeking: boolean }>(IPC_CHANNELS.OVERLAY_PEEK_STATE_CHANGED, listener),
  onOverlayOpenCardEditor: (listener) => subscribe<string>(IPC_CHANNELS.OVERLAY_OPEN_CARD_EDITOR, listener),
  pinToggle: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.PIN_TOGGLE, cardId),
  pinFocus: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.PIN_FOCUS, cardId),
  pinSetOpacity: (cardId, opacity) => ipcRenderer.invoke(IPC_CHANNELS.PIN_SET_OPACITY, cardId, opacity),
  pinSetClickThrough: (cardId, enabled) => ipcRenderer.invoke(IPC_CHANNELS.PIN_SET_CLICK_THROUGH, cardId, enabled),
  pinSetHideCapture: (cardId, hidden) => ipcRenderer.invoke(IPC_CHANNELS.PIN_SET_HIDE_CAPTURE, cardId, hidden),
  pinOpenInEditor: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.PIN_OPEN_IN_EDITOR, cardId),
  onSystemAppearanceChanged: (listener) =>
    subscribe<SystemAppearancePayload>(IPC_CHANNELS.SYSTEM_APPEARANCE_CHANGED, listener),

  // Clipboard & Auto-Paste
  copySnippetAndDismiss: (req) => ipcRenderer.invoke(IPC_CHANNELS.CLIPBOARD_COPY_SNIPPET_AND_DISMISS, req),
  writeEditorSelection: (req) => ipcRenderer.invoke(IPC_CHANNELS.CLIPBOARD_WRITE_EDITOR_SELECTION, req),
  readPastePayload: (targetProfileId, sourceCardId) =>
    ipcRenderer.invoke(IPC_CHANNELS.CLIPBOARD_READ_PASTE_PAYLOAD, targetProfileId, sourceCardId),
  writePlainClipboard: (text) => ipcRenderer.invoke(IPC_CHANNELS.CLIPBOARD_WRITE_PLAIN, text),
  readPlainClipboard: () => ipcRenderer.invoke(IPC_CHANNELS.CLIPBOARD_READ_PLAIN),

  // Terminal PTY
  termEnsureStarted: (cfg) => ipcRenderer.invoke(IPC_CHANNELS.TERM_ENSURE_STARTED, cfg),
  termGetState: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.TERM_GET_STATE, cardId),
  termRunIfIdle: (req) => ipcRenderer.invoke(IPC_CHANNELS.TERM_RUN_IF_IDLE, req),
  termWrite: (cardId, data) => ipcRenderer.invoke(IPC_CHANNELS.TERM_WRITE, cardId, data),
  termResize: (cardId, cols, rows) => ipcRenderer.invoke(IPC_CHANNELS.TERM_RESIZE, cardId, cols, rows),
  termInterrupt: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.TERM_INTERRUPT, cardId),
  termClear: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.TERM_CLEAR, cardId),
  termRestart: (cfg) => ipcRenderer.invoke(IPC_CHANNELS.TERM_RESTART, cfg),
  termTerminate: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.TERM_TERMINATE, cardId),
  termListShells: () => ipcRenderer.invoke(IPC_CHANNELS.TERM_LIST_SHELLS),
  termResolveConfig: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.TERM_RESOLVE_CONFIG, cardId),
  onTermData: (listener) => subscribe<TerminalDataEvent>(IPC_CHANNELS.TERM_DATA, listener),
  onTermProcessState: (listener) =>
    subscribe<TerminalProcessStateEvent>(IPC_CHANNELS.TERM_PROCESS_STATE, listener),
  onTermExited: (listener) => subscribe<{ cardId: string }>(IPC_CHANNELS.TERM_EXITED, listener),

  // Browser Cards
  browserExpand: (cardId, url, viewportRect) =>
    ipcRenderer.invoke(IPC_CHANNELS.BROWSER_EXPAND, cardId, url, viewportRect),
  browserBringToFront: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_BRING_TO_FRONT, cardId),
  browserUpdateBounds: (cardId, viewportRect) =>
    ipcRenderer.invoke(IPC_CHANNELS.BROWSER_UPDATE_BOUNDS, cardId, viewportRect),
  browserMinimize: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_MINIMIZE, cardId),
  browserClose: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_CLOSE, cardId),
  browserNavigate: (cardId, input) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_NAVIGATE, cardId, input),
  browserNavAction: (cardId, action) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_NAV_ACTION, cardId, action),
  browserFind: (cardId, query, opts) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_FIND, cardId, query, opts ?? {}),
  browserStopFind: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_STOP_FIND, cardId),
  browserSetZoom: (cardId, zoomFactor) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_SET_ZOOM, cardId, zoomFactor),
  browserSetMobile: (cardId, mobile) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_SET_MOBILE, cardId, mobile),
  browserPrint: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_PRINT, cardId),
  browserScreenshot: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_SCREENSHOT, cardId),
  browserClearData: () => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_CLEAR_DATA),
  browserOpenExternal: (url) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_OPEN_EXTERNAL, url),
  browserSetOccluded: (occluded) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_SET_OCCLUDED, occluded),
  browserPopupMenu: (cardId, anchor) => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_POPUP_MENU, cardId, anchor),
  browserGetAllStates: () => ipcRenderer.invoke(IPC_CHANNELS.BROWSER_GET_ALL_STATES),
  onBrowserState: (listener) => subscribe<BrowserStateEvent>(IPC_CHANNELS.BROWSER_STATE, listener),
  onBrowserToast: (listener) => subscribe<BrowserToastEvent>(IPC_CHANNELS.BROWSER_TOAST, listener),
  onBrowserMenuAction: (listener) => subscribe<BrowserMenuActionEvent>(IPC_CHANNELS.BROWSER_MENU_ACTION, listener),

  // Images, Exchange & Native Dialogs
  pickAndImportImage: () => ipcRenderer.invoke(IPC_CHANNELS.IMAGES_PICK_AND_IMPORT),
  getImageDataUrl: (assetId) => ipcRenderer.invoke(IPC_CHANNELS.IMAGES_GET_DATA_URL, assetId),
  exportWorkspace: (scope, options) => ipcRenderer.invoke(IPC_CHANNELS.EXCHANGE_EXPORT, scope, options),
  pickAndInspectImport: () => ipcRenderer.invoke(IPC_CHANNELS.EXCHANGE_PICK_AND_INSPECT),
  commitImport: (payload, options) => ipcRenderer.invoke(IPC_CHANNELS.EXCHANGE_COMMIT_IMPORT, payload, options),
  pickDirectory: (defaultPath) => ipcRenderer.invoke(IPC_CHANNELS.DIALOG_PICK_DIRECTORY, defaultPath),

  // Personal Cloud Sync & Version History (SYN06)
  syncGetStatus: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_GET_STATUS),
  syncSignIn: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_SIGN_IN),
  syncCancelSignIn: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_CANCEL_SIGN_IN),
  syncSignOut: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_SIGN_OUT),
  syncNow: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_NOW),
  syncResendVerification: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_RESEND_VERIFICATION),
  syncDeleteAccount: () => ipcRenderer.invoke(IPC_CHANNELS.SYNC_DELETE_ACCOUNT),
  syncSetActiveAppearance: (enabled) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_SET_ACTIVE_APPEARANCE, enabled),
  syncListRevisions: (cardId, pinnedOnly) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_LIST_REVISIONS, cardId, pinnedOnly ?? false),
  syncSaveNamedRevision: (cardId, label) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_SAVE_NAMED_REVISION, cardId, label),
  syncPinRevision: (revisionId, isPinned, label) =>
    ipcRenderer.invoke(IPC_CHANNELS.SYNC_PIN_REVISION, revisionId, isPinned, label),
  syncRestoreRevision: (cardId, revisionId) =>
    ipcRenderer.invoke(IPC_CHANNELS.SYNC_RESTORE_REVISION, cardId, revisionId),
  syncListTrash: (profileId) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_LIST_TRASH, profileId),
  syncRestoreTrash: (trashId) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_RESTORE_TRASH, trashId),
  syncDeleteTrash: (trashId) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_DELETE_TRASH, trashId),
  syncEmptyTrash: (profileId) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_EMPTY_TRASH, profileId),
  syncListActivity: (profileId) => ipcRenderer.invoke(IPC_CHANNELS.SYNC_LIST_ACTIVITY, profileId),
  onSyncStatusChanged: (listener) =>
    subscribe<WindowsSyncStatusSnapshot | null>(IPC_CHANNELS.SYNC_STATUS_CHANGED, listener),

  // Deferred Auto-Update (WIN03)
  updateGetStatus: () => ipcRenderer.invoke(IPC_CHANNELS.UPDATE_GET_STATUS),
  updateCheck: () => ipcRenderer.invoke(IPC_CHANNELS.UPDATE_CHECK),

  // Wave 2 Unified AI Suite (`EXP07`, `EXP09`)
  aiGetRegistry: () => ipcRenderer.invoke(IPC_CHANNELS.AI_GET_REGISTRY),
  aiRefreshRegistry: () => ipcRenderer.invoke(IPC_CHANNELS.AI_REFRESH_REGISTRY),
  aiSaveApiKey: (providerId, apiKey) => ipcRenderer.invoke(IPC_CHANNELS.AI_SAVE_API_KEY, providerId, apiKey),
  aiTestByokConnection: (providerId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TEST_BYOK_CONNECTION, providerId),
  aiSetEndpoints: (opts) => ipcRenderer.invoke(IPC_CHANNELS.AI_SET_ENDPOINTS, opts),
  aiListWorktrees: () => ipcRenderer.invoke(IPC_CHANNELS.AI_LIST_WORKTREES),
  aiRemoveWorktree: (worktreePath) => ipcRenderer.invoke(IPC_CHANNELS.AI_REMOVE_WORKTREE, worktreePath),
  aiTaskGetAllStates: () => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_GET_ALL_STATES),
  aiTaskStart: (cardId, resolvedPrompt) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_START, cardId, resolvedPrompt),
  aiTaskFollowUp: (cardId, text, opts) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_FOLLOW_UP, cardId, text, opts),
  aiTaskRetryLastTurn: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_RETRY_LAST_TURN, cardId),
  aiTaskClearConversation: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_CLEAR_CONVERSATION, cardId),
  aiTaskRespondApproval: (cardId, requestId, allow) =>
    ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_RESPOND_APPROVAL, cardId, requestId, allow),
  aiTaskRespondAllApprovals: (cardId, allow) =>
    ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_RESPOND_ALL_APPROVALS, cardId, allow),
  aiTaskStop: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_STOP, cardId),
  aiTaskInspectWorktree: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_INSPECT_WORKTREE, cardId),
  aiTaskCleanUp: (cardId, opts) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_CLEAN_UP, cardId, opts),
  aiTaskSetOpenWindow: (cardId) => ipcRenderer.invoke(IPC_CHANNELS.AI_TASK_SET_OPEN_WINDOW, cardId),
  onAITaskStateChanged: (listener) => subscribe(IPC_CHANNELS.AI_TASK_STATE_CHANGED, listener),
  aiGetRuntimeOutputs: () => ipcRenderer.invoke(IPC_CHANNELS.AI_GET_RUNTIME_OUTPUTS),
  aiGitInspectDiff: (directory) => ipcRenderer.invoke(IPC_CHANNELS.AI_GIT_INSPECT_DIFF, directory),
  aiGitDiscardFile: (directory, relativePath, isUntracked) =>
    ipcRenderer.invoke(IPC_CHANNELS.AI_GIT_DISCARD_FILE, directory, relativePath, isUntracked),
  aiDiscoverWorkspace: (workingDirectory, sessionCommands) =>
    ipcRenderer.invoke(IPC_CHANNELS.AI_DISCOVER_WORKSPACE, workingDirectory, sessionCommands),
  aiAttachClipboard: () => ipcRenderer.invoke(IPC_CHANNELS.AI_ATTACH_CLIPBOARD),
  aiRevealPath: (dirPath) => ipcRenderer.invoke(IPC_CHANNELS.AI_REVEAL_PATH, dirPath),

  // Wave 3 Workbench Cards (`EXP04`, `EXP06`)
  getPathForFile: (file) => {
    try {
      return webUtils.getPathForFile(file);
    } catch {
      return (file as File & { path?: string }).path ?? '';
    }
  },
  fileBoardPickFiles: () => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_PICK_FILES),
  fileBoardStageFile: (req) => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_STAGE_FILE, req),
  fileBoardPasteClipboard: (req) => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_PASTE_CLIPBOARD, req),
  fileBoardStartOutwardDrag: (items) => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_START_OUTWARD_DRAG, items),
  fileBoardOpenItem: (item) => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_OPEN_ITEM, item),
  fileBoardPreviewItem: (item) => ipcRenderer.invoke(IPC_CHANNELS.FILE_BOARD_PREVIEW_ITEM, item),
  launcherExecute: (req) => ipcRenderer.invoke(IPC_CHANNELS.LAUNCHER_EXECUTE, req),
  pinUnpinAll: () => ipcRenderer.invoke(IPC_CHANNELS.PIN_UNPIN_ALL),

  // Wave 3 Starter Boards & `.summon.json` double-click (`EXP10`)
  starterInstallBoard: (filename) => ipcRenderer.invoke(IPC_CHANNELS.STARTER_INSTALL_BOARD, filename),
  onExternalImportPayload: (listener) => subscribe(IPC_CHANNELS.EXCHANGE_EXTERNAL_IMPORT_PAYLOAD, listener),
};

contextBridge.exposeInMainWorld('summon', api);
