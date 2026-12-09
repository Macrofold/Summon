// Typed Electron IPC channel contract shared by Main, Preload, and both Renderers (Overlay + Settings).

import {
  CardRevisionRecord,
  TrashItemRecord,
  WorkspaceActivityRecord,
} from './syncConflictResolver';
import { AvailableShellInfo } from './terminalPathNormalizer';
import {
  AppBindingRule,
  Card,
  CardDraft,
  CardLocalOverride,
  CardType,
  ContentSegment,
  CustomTheme,
  ExportOptions,
  ExportScope,
  ImportCommitResult,
  ImportOptions,
  LocalDeviceSettings,
  PortableSettings,
  Profile,
  ProfileThemeSettings,
  SpatialZone,
  StoredRect,
  ValidatedImportPayload,
} from './types';

// MARK: - Workspace State & Semantic Mutations (Main Process = Single Mutation Owner)

export interface StoreHealthState {
  status: 'healthy' | 'recoveredFromBackup' | 'saveError';
  message: string | null;
  storagePath: string;
}

export interface WorkspaceBootstrapState {
  profiles: Profile[];
  zones: SpatialZone[];
  cards: Card[];
  settings: PortableSettings;
  local: LocalDeviceSettings;
  activeProfileId: string;
  health: StoreHealthState;
  systemColorScheme: 'light' | 'dark';
  reducedMotion: boolean;
  highContrast: boolean;
  reduceTransparency?: boolean;
  hotkeyStatus: HotkeyRegistrationStatus;
  pendingExternalImport?: ValidatedImportPayload | null;
}

export type WorkspaceMutation =
  | { type: 'switchProfile'; profileId: string }
  | { type: 'createProfile'; name: string; usableSize: { width: number; height: number } }
  | { type: 'renameProfile'; profileId: string; name: string }
  | { type: 'deleteProfile'; profileId: string }
  | { type: 'updateProfileMasterListFrame'; profileId: string; frame: StoredRect }
  | { type: 'updateProfileMasterListScroll'; profileId: string; scrollOffset: number }
  | { type: 'updateProfileAppBindings'; profileId: string; appBindings: AppBindingRule[] }
  | { type: 'upsertZone'; zone: SpatialZone }
  | { type: 'commitZoneDrag'; zone: SpatialZone; cardMoves: Array<{ cardId: string; frame: StoredRect }> }
  | { type: 'deleteZone'; zoneId: string; deleteContainedCards?: boolean }
  | {
      type: 'createCard';
      cardType: CardType;
      usableSize: { width: number; height: number };
      initialTitle?: string;
      initialPatch?: Partial<
        Pick<
          Card,
          | 'title'
          | 'cardDescription'
          | 'segments'
          | 'labelMode'
          | 'showTitleOnCard'
          | 'symbolName'
          | 'imageAssetId'
          | 'terminalDirectory'
          | 'terminalCommand'
          | 'terminalShell'
          | 'showMiniTerminalOnCard'
          | 'browserURL'
          | 'browserExpandedFrame'
          | 'presets'
          | 'typePayload'
          | 'backgroundColorHex'
          | 'foregroundColorHex'
          | 'darkBackgroundColorHex'
          | 'darkForegroundColorHex'
          | 'colorPresetId'
          | 'appearance'
          | 'isDedicatedVisible'
          | 'hasBeenDisplayedOnCanvas'
          | 'frame'
          | 'zIndex'
        >
      >;
    }
  | {
      type: 'updateCard';
      cardId: string;
      patch: Partial<
        Pick<
          Card,
          | 'title'
          | 'cardDescription'
          | 'segments'
          | 'labelMode'
          | 'showTitleOnCard'
          | 'symbolName'
          | 'imageAssetId'
          | 'terminalDirectory'
          | 'terminalCommand'
          | 'terminalShell'
          | 'showMiniTerminalOnCard'
          | 'browserURL'
          | 'browserExpandedFrame'
          | 'presets'
          | 'typePayload'
          | 'backgroundColorHex'
          | 'foregroundColorHex'
          | 'darkBackgroundColorHex'
          | 'darkForegroundColorHex'
          | 'colorPresetId'
          | 'appearance'
          | 'isDedicatedVisible'
          | 'hasBeenDisplayedOnCanvas'
          | 'frame'
          | 'zIndex'
        >
      >;
    }
  | { type: 'bringCardToFront'; cardId: string }
  | { type: 'toggleCardVisibility'; cardId: string; usableSize: { width: number; height: number } }
  | { type: 'deleteCard'; cardId: string; forceRemoveReferences?: boolean }
  | { type: 'updatePortableSettings'; patch: Partial<PortableSettings> }
  | { type: 'updateProfileTheme'; profileId?: string; patch: Partial<ProfileThemeSettings> }
  | { type: 'saveCustomTheme'; theme: CustomTheme; applyToActiveProfile?: boolean }
  | { type: 'renameCustomTheme'; themeId: string; name: string }
  | { type: 'duplicateCustomTheme'; themeId: string }
  | { type: 'deleteCustomTheme'; themeId: string }
  | { type: 'updateLocalSettings'; patch: Partial<LocalDeviceSettings> }
  | { type: 'setCardLocalOverride'; cardId: string; override: CardLocalOverride | null }
  | { type: 'setDraft'; draft: CardDraft }
  | { type: 'clearDraft'; cardId: string };

export interface WorkspaceMutationResult {
  ok: boolean;
  error?: string;
  planLimitViolation?: 'workspaces' | 'cards';
  createdCardId?: string;
  createdProfileId?: string;
}

export type WorkspaceDeltaEvent =
  | { kind: 'fullReset'; state: WorkspaceBootstrapState }
  | { kind: 'cardUpserted'; card: Card }
  | { kind: 'cardDeleted'; cardId: string }
  | { kind: 'zoneUpserted'; zone: SpatialZone }
  | { kind: 'zoneDragCommitted'; zone: SpatialZone; cards: Card[] }
  | { kind: 'zoneDeleted'; zoneId: string }
  | { kind: 'profileUpserted'; profile: Profile }
  | { kind: 'profileDeleted'; profileId: string; nextActiveProfileId: string }
  | { kind: 'activeProfileChanged'; profileId: string }
  | { kind: 'portableSettingsUpdated'; settings: PortableSettings }
  | { kind: 'localSettingsUpdated'; local: LocalDeviceSettings }
  | { kind: 'draftUpdated'; drafts: CardDraft[] };

// MARK: - Overlay, Hotkey & Appearance

export interface OverlayShownPayload {
  workArea: StoredRect;
  invocationToken: number;
  scaleFactor: number;
  backdropSnapshotDataUrl?: string | null;
  peeking?: boolean;
  externalAppName?: string | null;
  autoSwitchedAppName?: string | null;
  workAreaUpdateOnly?: boolean;
}

export interface SystemAppearancePayload {
  colorScheme: 'light' | 'dark';
  reducedMotion: boolean;
  highContrast: boolean;
  reduceTransparency?: boolean;
}

export interface HotkeyRegistrationStatus {
  accelerator: string;
  registered: boolean;
  conflictMessage: string | null;
  suggestedAlternates: string[];
}

// MARK: - Clipboard & Auto-Paste

export interface CopySnippetAndDismissRequest {
  cardId: string;
  profileId: string;
  skipAutoPaste: boolean; // true when Alt+Click is held
  overridePlainText?: string; // supplied when EXP01 placeholders were resolved in renderer
}

export interface CopySnippetAndDismissResponse {
  ok: boolean;
  errorMessage?: string;
  didAutoPaste: boolean;
  elevatedTargetFallback: boolean;
}

export interface WriteEditorSelectionRequest {
  plainText: string;
  profileId: string;
  segments: ContentSegment[];
}

export interface ReadPastePayloadResponse {
  mode: 'segments' | 'plainText' | 'empty';
  segments?: ContentSegment[];
  plainText?: string;
  rejectedReason?: string;
}

// MARK: - Terminal PTY

export interface TerminalStartConfig {
  cardId: string;
  effectiveDirectory: string;
  effectiveShell: string | null;
  cols: number;
  rows: number;
}

export interface TerminalRunRequest {
  cardId: string;
  effectiveDirectory: string;
  effectiveShell: string | null;
  command: string;
  cols?: number;
  rows?: number;
}

export interface TerminalProcessStateEvent {
  cardId: string;
  started: boolean;
  running: boolean;
  processName: string | null;
  shellLabel: string | null;
  available: boolean;
  errorMessage?: string;
}

export interface TerminalStartResponse {
  ok: boolean;
  replayBuffer: string;
  state: TerminalProcessStateEvent;
}

export interface TerminalDataEvent {
  cardId: string;
  chunk: string;
}

// MARK: - Browser Cards (WebContentsView)

export interface BrowserHistoryEntry {
  url: string;
  title: string;
}

export interface BrowserStateEvent {
  cardId: string;
  isAlive: boolean;
  isExpanded: boolean;
  url: string;
  title: string;
  isLoading: boolean;
  progress: number;
  canGoBack: boolean;
  canGoForward: boolean;
  zoomFactor: number;
  isMobileMode: boolean;
  history: BrowserHistoryEntry[];
  findMatchCount: number;
  findActiveOrdinal: number;
}

export interface BrowserToastEvent {
  cardId: string;
  message: string;
}

export interface BrowserMenuActionEvent {
  cardId: string;
  action: 'toggleFind' | 'toggleHistory' | 'requestClearData' | 'toggleMobile' | 'openExternal';
}

// MARK: - Exchange & Images

export interface ImageImportResponse {
  ok: boolean;
  cancelled?: boolean;
  assetId?: string;
  error?: string;
}

export interface ExportResponse {
  ok: boolean;
  cancelled?: boolean;
  filePath?: string;
  error?: string;
}

export interface InspectImportResponse {
  ok: boolean;
  cancelled?: boolean;
  filePath?: string;
  payload?: ValidatedImportPayload;
  error?: string;
}

export interface CommitImportResponse {
  ok: boolean;
  result?: ImportCommitResult;
  planLimitViolation?: 'workspaces' | 'cards';
  error?: string;
}

// MARK: - Channel Names

export const IPC_CHANNELS = {
  // Workspace
  STORE_GET_SNAPSHOT: 'store:getSnapshot',
  STORE_MUTATE: 'store:mutate',
  STORE_REVEAL_FOLDER: 'store:revealFolder',
  STORE_DELTA: 'store:delta',
  STORE_HEALTH_CHANGED: 'store:healthChanged',

  // Overlay & Hotkey
  OVERLAY_HIDE: 'overlay:hide',
  OVERLAY_OPEN_SETTINGS: 'overlay:openSettings',
  OVERLAY_SET_AUXILIARY_MODAL: 'overlay:setAuxiliaryModal',
  OVERLAY_SET_PROFILE_LOCKED: 'overlay:setProfileLocked',
  OVERLAY_PROMOTE_PEEK: 'overlay:promotePeek',
  HOTKEY_REGISTER: 'hotkey:register',
  OVERLAY_SHOWN: 'overlay:shown',
  OVERLAY_HIDDEN: 'overlay:hidden',
  OVERLAY_PEEK_STATE_CHANGED: 'overlay:peekStateChanged',
  OVERLAY_OPEN_CARD_EDITOR: 'overlay:openCardEditor',
  PIN_TOGGLE: 'pin:toggle',
  PIN_FOCUS: 'pin:focus',
  PIN_SET_OPACITY: 'pin:setOpacity',
  PIN_SET_CLICK_THROUGH: 'pin:setClickThrough',
  PIN_SET_HIDE_CAPTURE: 'pin:setHideCapture',
  PIN_OPEN_IN_EDITOR: 'pin:openInEditor',
  SYSTEM_APPEARANCE_CHANGED: 'system:appearanceChanged',

  // Clipboard & Auto-Paste
  CLIPBOARD_COPY_SNIPPET_AND_DISMISS: 'clipboard:copySnippetAndDismiss',
  CLIPBOARD_WRITE_EDITOR_SELECTION: 'clipboard:writeEditorSelection',
  CLIPBOARD_READ_PASTE_PAYLOAD: 'clipboard:readPastePayload',
  CLIPBOARD_WRITE_PLAIN: 'clipboard:writePlain',
  CLIPBOARD_READ_PLAIN: 'clipboard:readPlain',

  // Terminal PTY
  TERM_ENSURE_STARTED: 'term:ensureStarted',
  TERM_GET_STATE: 'term:getState',
  TERM_RUN_IF_IDLE: 'term:runIfIdle',
  TERM_WRITE: 'term:write',
  TERM_RESIZE: 'term:resize',
  TERM_INTERRUPT: 'term:interrupt',
  TERM_CLEAR: 'term:clear',
  TERM_RESTART: 'term:restart',
  TERM_TERMINATE: 'term:terminate',
  TERM_LIST_SHELLS: 'term:listAvailableShells',
  TERM_RESOLVE_CONFIG: 'term:resolveConfig',
  TERM_DATA: 'term:data',
  TERM_PROCESS_STATE: 'term:processState',
  TERM_EXITED: 'term:exited',

  // Browser Cards
  BROWSER_EXPAND: 'browser:expand',
  BROWSER_BRING_TO_FRONT: 'browser:bringToFront',
  BROWSER_UPDATE_BOUNDS: 'browser:updateBounds',
  BROWSER_MINIMIZE: 'browser:minimize',
  BROWSER_CLOSE: 'browser:close',
  BROWSER_NAVIGATE: 'browser:navigate',
  BROWSER_NAV_ACTION: 'browser:navAction',
  BROWSER_FIND: 'browser:find',
  BROWSER_STOP_FIND: 'browser:stopFind',
  BROWSER_SET_ZOOM: 'browser:setZoom',
  BROWSER_SET_MOBILE: 'browser:setMobile',
  BROWSER_PRINT: 'browser:print',
  BROWSER_SCREENSHOT: 'browser:screenshot',
  BROWSER_CLEAR_DATA: 'browser:clearData',
  BROWSER_OPEN_EXTERNAL: 'browser:openExternal',
  BROWSER_SET_OCCLUDED: 'browser:setOccluded',
  BROWSER_POPUP_MENU: 'browser:popupMenu',
  BROWSER_GET_ALL_STATES: 'browser:getAllStates',
  BROWSER_STATE: 'browser:state',
  BROWSER_TOAST: 'browser:toast',
  BROWSER_MENU_ACTION: 'browser:menuAction',

  // Images, Exchange & Native Dialogs
  IMAGES_PICK_AND_IMPORT: 'images:pickAndImport',
  IMAGES_GET_DATA_URL: 'images:getDataUrl',
  EXCHANGE_EXPORT: 'exchange:export',
  EXCHANGE_PICK_AND_INSPECT: 'exchange:pickAndInspectImport',
  EXCHANGE_COMMIT_IMPORT: 'exchange:commitImport',
  DIALOG_PICK_DIRECTORY: 'dialog:pickDirectory',

  // Personal Cloud Sync & Version History (SYN06)
  SYNC_GET_STATUS: 'sync:getStatus',
  SYNC_SIGN_IN: 'sync:signIn',
  SYNC_CANCEL_SIGN_IN: 'sync:cancelSignIn',
  SYNC_SIGN_OUT: 'sync:signOut',
  SYNC_NOW: 'sync:syncNow',
  SYNC_RESEND_VERIFICATION: 'sync:resendVerification',
  SYNC_DELETE_ACCOUNT: 'sync:deleteAccount',
  SYNC_SET_ACTIVE_APPEARANCE: 'sync:setActiveAppearance',
  SYNC_LIST_REVISIONS: 'sync:listRevisions',
  SYNC_SAVE_NAMED_REVISION: 'sync:saveNamedRevision',
  SYNC_PIN_REVISION: 'sync:pinRevision',
  SYNC_RESTORE_REVISION: 'sync:restoreRevision',
  SYNC_LIST_TRASH: 'sync:listTrash',
  SYNC_RESTORE_TRASH: 'sync:restoreTrash',
  SYNC_DELETE_TRASH: 'sync:deleteTrash',
  SYNC_EMPTY_TRASH: 'sync:emptyTrash',
  SYNC_LIST_ACTIVITY: 'sync:listActivity',
  SYNC_STATUS_CHANGED: 'sync:statusChanged',

  // Deferred Auto-Update (WIN03)
  UPDATE_GET_STATUS: 'update:getStatus',
  UPDATE_CHECK: 'update:check',

  // Wave 2 Unified AI Suite (`EXP07`, `EXP09`)
  AI_GET_REGISTRY: 'ai:getRegistry',
  AI_REFRESH_REGISTRY: 'ai:refreshRegistry',
  AI_SAVE_API_KEY: 'ai:saveApiKey',
  AI_TEST_BYOK_CONNECTION: 'ai:testByokConnection',
  AI_SET_ENDPOINTS: 'ai:setEndpoints',
  AI_LIST_WORKTREES: 'ai:listWorktrees',
  AI_REMOVE_WORKTREE: 'ai:removeWorktree',
  AI_TASK_GET_ALL_STATES: 'ai:taskGetAllStates',
  AI_TASK_START: 'ai:taskStart',
  AI_TASK_FOLLOW_UP: 'ai:taskFollowUp',
  AI_TASK_RETRY_LAST_TURN: 'ai:taskRetryLastTurn',
  AI_TASK_CLEAR_CONVERSATION: 'ai:taskClearConversation',
  AI_TASK_RESPOND_APPROVAL: 'ai:taskRespondApproval',
  AI_TASK_RESPOND_ALL_APPROVALS: 'ai:taskRespondAllApprovals',
  AI_TASK_STOP: 'ai:taskStop',
  AI_TASK_INSPECT_WORKTREE: 'ai:taskInspectWorktree',
  AI_TASK_CLEAN_UP: 'ai:taskCleanUp',
  AI_TASK_SET_OPEN_WINDOW: 'ai:taskSetOpenWindow',
  AI_TASK_STATE_CHANGED: 'ai:taskStateChanged',
  AI_GET_RUNTIME_OUTPUTS: 'ai:getRuntimeOutputs',
  AI_GIT_INSPECT_DIFF: 'ai:gitInspectDiff',
  AI_GIT_DISCARD_FILE: 'ai:gitDiscardFile',
  AI_DISCOVER_WORKSPACE: 'ai:discoverWorkspace',
  AI_ATTACH_CLIPBOARD: 'ai:attachClipboard',
  AI_REVEAL_PATH: 'ai:revealPath',

  // Wave 3 Workbench Cards (File Board & Launcher) (`EXP04`, `EXP06`)
  FILE_BOARD_PICK_FILES: 'fileBoard:pickFiles',
  FILE_BOARD_STAGE_FILE: 'fileBoard:stageFile',
  FILE_BOARD_PASTE_CLIPBOARD: 'fileBoard:pasteClipboard',
  FILE_BOARD_START_OUTWARD_DRAG: 'fileBoard:startOutwardDrag',
  FILE_BOARD_OPEN_ITEM: 'fileBoard:openItem',
  FILE_BOARD_PREVIEW_ITEM: 'fileBoard:previewItem',
  LAUNCHER_EXECUTE: 'launcher:execute',
  PIN_UNPIN_ALL: 'pin:unpinAll',

  // Wave 3 Starter Boards & External `.summon.json` Open (`EXP10`, `OQ-FLOW-06`)
  STARTER_INSTALL_BOARD: 'starter:installBoard',
  EXCHANGE_EXTERNAL_IMPORT_PAYLOAD: 'exchange:externalImportPayload',
  SETTINGS_SELECT_TAB: 'settings:selectTab',
} as const;

// MARK: - Preload API Exposed on window.summon

export interface WindowsSyncDeviceInfo {
  id: string;
  deviceName: string;
  platform: string;
  edition: string;
  osVersion: string;
  appVersion: string;
  lastSyncedAt: string;
}

export interface WindowsSyncStatusSnapshot {
  accountState:
    | 'signedOut'
    | 'verificationPending'
    | 'activeCloudSync'
    | 'localProOnly'
    | 'freeOrLapsed'
    | 'sessionExpired';
  email: string | null;
  displayName: string | null;
  tier: 'free' | 'pro' | 'cloud_sync';
  hasLocalPro: boolean;
  hasCloudSync: boolean;
  proUnlockedPermanently: boolean;
  entitlementSource: 'none' | 'apple_iap' | 'stripe';
  entitlementStatus: 'active' | 'grace_period' | 'lapsed' | 'inactive';
  billingInterval: 'monthly' | 'annual' | null;
  cancelAtPeriodEnd: boolean;
  currentPeriodEnd: string | null;
  cloudArchiveUntil: string | null;
  syncLine: string;
  syncActiveAppearance: boolean;
  storageBytesUsed: number;
  storageBytesLimit: number;
  devices: WindowsSyncDeviceInfo[];
  errorMessage: string | null;
}

export interface AIProviderOptionPayload {
  id: string;
  providerId: string;
  modelId: string;
  displayName: string;
  category: 'cli_agent' | 'local' | 'byok';
  supportsTerminalChat: boolean;
  isReady: boolean;
  unavailableReason: string | null;
}

export interface AIAgentRegistrySnapshotPayload {
  detectedCLIAgents: Array<{
    id: string;
    name: string;
    executableName: string;
    resolvedExecutablePath: string | null;
    wslDistro: string | null;
    availability: 'ready' | 'sign_in_needed' | 'not_installed';
    statusDetail: string;
    installCommand: string;
    loginCommand: string;
    modelAliases: string[];
    isCustom: boolean;
  }>;
  ollamaModels: string[];
  ollamaProbeStatus?: 'not_checked' | 'connected' | 'connected_no_models' | 'unreachable';
  ollamaStatusMessage?: string | null;
  ollamaBaseURL: string;
  customOpenAIBaseURL: string;
  configuredBYOKProviders: string[];
  groupedOptionsForTask: Array<{
    category: 'cli_agent' | 'local' | 'byok';
    title: string;
    options: AIProviderOptionPayload[];
  }>;
  groupedOptionsForChat: Array<{
    category: 'cli_agent' | 'local' | 'byok';
    title: string;
    options: AIProviderOptionPayload[];
  }>;
}

export interface AITaskRunStatePayload {
  cardId: string;
  status: 'idle' | 'running' | 'needs_input' | 'completed' | 'failed';
  sessionId: string | null;
  messages: Array<{
    id: string;
    role: 'user' | 'assistant';
    markdown: string;
    thinkingText: string;
    toolCalls: Array<{
      id: string;
      name: string;
      summary: string;
      outputPreview: string;
      isFinished: boolean;
      isError: boolean;
    }>;
    timestampMs: number;
  }>;
  pendingApproval: { id: string; toolName: string; details: string } | null;
  pendingApprovals?: Array<{ id: string; toolName: string; details: string }>;
  rawLines: string[];
  worktree: {
    repoRoot: string;
    worktreePath: string;
    branchName: string;
    baseBranch: string;
    copiedEnvFiles: string[];
    createdAtMs: number;
  } | null;
  errorMessage: string | null;
  hasUnreadResult: boolean;
  statusSubtitle: string;
  lastCompletedMarkdown: string;
}

export interface AIGitChangedFile {
  path: string;
  statusCode: string;
  additions: number;
  deletions: number;
  isUntracked: boolean;
}

export interface AIGitDiffSnapshot {
  directory: string;
  branchName: string | null;
  files: AIGitChangedFile[];
  diffByPath: Record<string, string>;
  rawDiff: string;
  isTruncated: boolean;
}

export interface AIWorkspaceSlashCommand {
  name: string;
  description: string;
  source: 'built_in' | 'project' | 'global' | 'session';
  promptBody?: string | null;
}

export interface AIWorkspaceDiscoveryResult {
  isGitRepo: boolean;
  branchName: string | null;
  commands: AIWorkspaceSlashCommand[];
  files: string[];
}

export type AIClipboardAttachmentResult =
  | { kind: 'image'; filePath: string }
  | { kind: 'text'; text: string }
  | { kind: 'empty' };

export interface ResolvedTerminalConfigResponse {
  effectiveDirectory: string;
  configuredPath: string;
  isFallbackToHome: boolean;
  missingConfiguredPath: string | null;
  hasLocalDirectoryOverride: boolean;
  effectiveShell: string | null;
  isUnsupportedOnCurrentOS: boolean;
  shellFallbackNotice: string | null;
  homeDirectory: string;
}

export interface SummonPreloadAPI {
  // Workspace
  getSnapshot(): Promise<WorkspaceBootstrapState>;
  mutate(cmd: WorkspaceMutation): Promise<WorkspaceMutationResult>;
  revealStorageFolder(): Promise<void>;
  onStoreDelta(listener: (delta: WorkspaceDeltaEvent) => void): () => void;
  onHealthChanged(listener: (health: StoreHealthState) => void): () => void;

  // Overlay & Hotkey
  hideOverlay(opts?: { restoreFocus?: boolean; fastFade?: boolean }): Promise<void>;
  openSettings(initialTab?: string): Promise<void>;
  onSettingsSelectTab(listener: (tab: string) => void): () => void;
  setAuxiliaryModal(open: boolean): Promise<void>;
  setProfileLocked(locked: boolean): Promise<void>;
  promotePeek(): Promise<void>;
  registerHotkey(accelerator: string): Promise<HotkeyRegistrationStatus>;
  onOverlayShown(listener: (payload: OverlayShownPayload) => void): () => void;
  onOverlayHidden(listener: () => void): () => void;
  onOverlayPeekStateChanged(listener: (payload: { peeking: boolean }) => void): () => void;
  onOverlayOpenCardEditor(listener: (cardId: string) => void): () => void;
  pinToggle(cardId: string): Promise<{ ok: boolean; pinned?: boolean; error?: string }>;
  pinFocus(cardId: string): Promise<boolean>;
  pinSetOpacity(cardId: string, opacity: number): Promise<void>;
  pinSetClickThrough(cardId: string, enabled: boolean): Promise<void>;
  pinSetHideCapture(cardId: string, hidden: boolean): Promise<void>;
  pinOpenInEditor(cardId: string): Promise<void>;
  onSystemAppearanceChanged(listener: (payload: SystemAppearancePayload) => void): () => void;

  // Clipboard & Auto-Paste
  copySnippetAndDismiss(req: CopySnippetAndDismissRequest): Promise<CopySnippetAndDismissResponse>;
  writeEditorSelection(req: WriteEditorSelectionRequest): Promise<void>;
  readPastePayload(targetProfileId: string, sourceCardId: string): Promise<ReadPastePayloadResponse>;
  writePlainClipboard(text: string): Promise<void>;
  readPlainClipboard(): Promise<string>;

  // Terminal PTY
  termEnsureStarted(cfg: TerminalStartConfig): Promise<TerminalStartResponse>;
  termGetState(cardId: string): Promise<{ started: boolean; replayBuffer: string; state: TerminalProcessStateEvent | null }>;
  termRunIfIdle(req: TerminalRunRequest): Promise<{ ok: boolean; busy?: boolean; error?: string }>;
  termWrite(cardId: string, data: string): Promise<void>;
  termResize(cardId: string, cols: number, rows: number): Promise<void>;
  termInterrupt(cardId: string): Promise<void>;
  termClear(cardId: string): Promise<void>;
  termRestart(cfg: TerminalStartConfig): Promise<TerminalStartResponse>;
  termTerminate(cardId: string): Promise<void>;
  termListShells(): Promise<AvailableShellInfo[]>;
  termResolveConfig(cardId: string): Promise<ResolvedTerminalConfigResponse>;
  onTermData(listener: (event: TerminalDataEvent) => void): () => void;
  onTermProcessState(listener: (event: TerminalProcessStateEvent) => void): () => void;
  onTermExited(listener: (event: { cardId: string }) => void): () => void;

  // Browser Cards
  browserExpand(cardId: string, url: string, viewportRect: StoredRect): Promise<BrowserStateEvent>;
  browserBringToFront(cardId: string): Promise<void>;
  browserUpdateBounds(cardId: string, viewportRect: StoredRect): Promise<void>;
  browserMinimize(cardId: string): Promise<void>;
  browserClose(cardId: string): Promise<void>;
  browserNavigate(cardId: string, input: string): Promise<void>;
  browserNavAction(cardId: string, action: 'back' | 'forward' | 'reload' | 'stop'): Promise<void>;
  browserFind(cardId: string, query: string, opts?: { forward?: boolean; findNext?: boolean }): Promise<void>;
  browserStopFind(cardId: string): Promise<void>;
  browserSetZoom(cardId: string, zoomFactor: number): Promise<void>;
  browserSetMobile(cardId: string, mobile: boolean): Promise<void>;
  browserPrint(cardId: string): Promise<void>;
  browserScreenshot(cardId: string): Promise<{ ok: boolean }>;
  browserClearData(): Promise<void>;
  browserOpenExternal(url: string): Promise<void>;
  browserSetOccluded(occluded: boolean): Promise<Record<string, string | null>>;
  browserPopupMenu(cardId: string, anchor: { x: number; y: number }): Promise<void>;
  browserGetAllStates(): Promise<BrowserStateEvent[]>;
  onBrowserState(listener: (event: BrowserStateEvent) => void): () => void;
  onBrowserToast(listener: (event: BrowserToastEvent) => void): () => void;
  onBrowserMenuAction(listener: (event: BrowserMenuActionEvent) => void): () => void;

  // Images, Exchange & Native Dialogs
  pickAndImportImage(): Promise<ImageImportResponse>;
  getImageDataUrl(assetId: string): Promise<string | null>;
  exportWorkspace(scope: ExportScope, options: ExportOptions): Promise<ExportResponse>;
  pickAndInspectImport(): Promise<InspectImportResponse>;
  commitImport(payload: ValidatedImportPayload, options: ImportOptions): Promise<CommitImportResponse>;
  pickDirectory(defaultPath?: string): Promise<string | null>;

  // Personal Cloud Sync & Version History (SYN06)
  syncGetStatus(): Promise<WindowsSyncStatusSnapshot | null>;
  syncSignIn(): Promise<WindowsSyncStatusSnapshot | null>;
  syncCancelSignIn(): Promise<void>;
  syncSignOut(): Promise<WindowsSyncStatusSnapshot | null>;
  syncNow(): Promise<WindowsSyncStatusSnapshot | null>;
  syncResendVerification(): Promise<{ ok: boolean; error?: string }>;
  syncDeleteAccount(): Promise<{ ok: boolean; status?: WindowsSyncStatusSnapshot; error?: string }>;
  syncSetActiveAppearance(enabled: boolean): Promise<WindowsSyncStatusSnapshot | null>;
  syncListRevisions(cardId: string, pinnedOnly?: boolean): Promise<CardRevisionRecord[]>;
  syncSaveNamedRevision(cardId: string, label: string): Promise<WorkspaceMutationResult>;
  syncPinRevision(revisionId: string, isPinned: boolean, label?: string | null): Promise<WorkspaceMutationResult>;
  syncRestoreRevision(cardId: string, revisionId: string): Promise<WorkspaceMutationResult>;
  syncListTrash(profileId?: string): Promise<TrashItemRecord[]>;
  syncRestoreTrash(trashId: string): Promise<WorkspaceMutationResult>;
  syncDeleteTrash(trashId: string): Promise<WorkspaceMutationResult>;
  syncEmptyTrash(profileId?: string): Promise<WorkspaceMutationResult>;
  syncListActivity(profileId: string): Promise<WorkspaceActivityRecord[]>;
  onSyncStatusChanged(listener: (status: WindowsSyncStatusSnapshot | null) => void): () => void;

  // Update Check (WIN03)
  updateGetStatus(): Promise<{
    enabled: boolean;
    state: string;
    availableVersion: string | null;
    releaseUrl: string | null;
    message: string | null;
  }>;
  updateCheck(): Promise<{
    enabled: boolean;
    state: string;
    availableVersion: string | null;
    releaseUrl: string | null;
    message: string | null;
  }>;

  // Wave 2 Unified AI Suite (`EXP07`, `EXP09`)
  aiGetRegistry(): Promise<AIAgentRegistrySnapshotPayload>;
  aiRefreshRegistry(): Promise<AIAgentRegistrySnapshotPayload>;
  aiSaveApiKey(providerId: string, apiKey: string): Promise<boolean>;
  aiTestByokConnection(providerId: string): Promise<{ ok: boolean; message: string }>;
  aiSetEndpoints(opts: { ollamaBaseURL?: string; customOpenAIBaseURL?: string }): Promise<{ ok: boolean; error?: string }>;
  aiListWorktrees(): Promise<string[]>;
  aiRemoveWorktree(worktreePath: string): Promise<{ ok: boolean; error?: string }>;
  aiTaskGetAllStates(): Promise<Record<string, AITaskRunStatePayload>>;
  aiTaskStart(cardId: string, resolvedPrompt: string): Promise<AITaskRunStatePayload | null>;
  aiTaskFollowUp(
    cardId: string,
    text: string,
    opts?: { expandedPrompt?: string; attachedFilePaths?: string[] }
  ): Promise<AITaskRunStatePayload | null>;
  aiTaskRetryLastTurn(cardId: string): Promise<AITaskRunStatePayload | null>;
  aiTaskClearConversation(cardId: string): Promise<AITaskRunStatePayload | null>;
  aiTaskRespondApproval(cardId: string, requestId: string, allow: boolean): Promise<void>;
  aiTaskRespondAllApprovals(cardId: string, allow: boolean): Promise<void>;
  aiTaskStop(cardId: string): Promise<void>;
  aiTaskInspectWorktree(cardId: string): Promise<{
    info: { branchName: string; worktreePath: string };
    status: { dirtyFiles: string[]; unmergedCommits: string[]; isClean: boolean };
  } | null>;
  aiTaskCleanUp(cardId: string, opts?: { force?: boolean; keepBranch?: boolean }): Promise<void>;
  aiTaskSetOpenWindow(cardId: string | null): Promise<void>;
  onAITaskStateChanged(
    listener: (payload: { state: AITaskRunStatePayload; badge: string; openWindow?: boolean }) => void
  ): () => void;
  aiGetRuntimeOutputs(): Promise<{
    terminalLinesByCardId: Record<string, string[]>;
    aiTaskOutputByCardId: Record<string, string>;
  }>;
  aiGitInspectDiff(directory: string): Promise<AIGitDiffSnapshot | null>;
  aiGitDiscardFile(
    directory: string,
    relativePath: string,
    isUntracked: boolean
  ): Promise<{ ok: boolean; error?: string }>;
  aiDiscoverWorkspace(workingDirectory: string, sessionCommands?: string[]): Promise<AIWorkspaceDiscoveryResult>;
  aiAttachClipboard(): Promise<AIClipboardAttachmentResult>;
  aiRevealPath(dirPath: string): Promise<void>;

  // Wave 3 Workbench Cards (`EXP04`, `EXP06`)
  getPathForFile(file: File): string;
  fileBoardPickFiles(): Promise<string[]>;
  fileBoardStageFile(req: {
    filePath: string;
    mode: 'managed' | 'shortcut';
    remainingBoardVaultBytes: number;
  }): Promise<{ ok: boolean; item?: import('./types').FileBoardItem; oversized?: boolean; error?: string }>;
  fileBoardPasteClipboard(req: {
    mode: 'managed' | 'shortcut';
    remainingBoardVaultBytes: number;
  }): Promise<{ ok: boolean; items?: import('./types').FileBoardItem[]; oversizedPath?: string; error?: string }>;
  fileBoardStartOutwardDrag(
    items: Array<{
      mode: 'managed' | 'shortcut';
      assetSha256: string | null;
      fileExt: string;
      shortcutPath: string | null;
      name: string;
    }>
  ): Promise<void>;
  fileBoardOpenItem(req: { cardId: string; itemId: string }): Promise<{ ok: boolean; error?: string }>;
  fileBoardPreviewItem(req: { cardId: string; itemId: string }): Promise<{
    ok: boolean;
    kind?: 'image' | 'text' | 'pdf' | 'unsupported';
    dataUrl?: string;
    pdfBase64?: string;
    text?: string;
    truncated?: boolean;
    byteSize?: number;
    error?: string;
  }>;
  launcherExecute(req: {
    kind: 'url' | 'open_target';
    target: string;
  }): Promise<{ ok: boolean; error?: string }>;
  pinUnpinAll(): Promise<void>;

  // Wave 3 Starter Boards & `.summon.json` double-click (`EXP10`)
  starterInstallBoard(filename: string): Promise<CommitImportResponse>;
  onExternalImportPayload(listener: (payload: ValidatedImportPayload) => void): () => void;
}

declare global {
  interface Window {
    summon: SummonPreloadAPI;
  }
}
