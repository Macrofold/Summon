// Electron Main Process entrypoint: single-instance lock, Tray, login item, lifecycle & orderly quit.

import fs from 'node:fs';
import path from 'node:path';
import {
  Menu,
  MenuItemConstructorOptions,
  Tray,
  app,
  clipboard,
  nativeImage,
  nativeTheme,
  powerMonitor,
  safeStorage,
  shell,
  systemPreferences,
} from 'electron';
import { IPC_CHANNELS } from '../shared/ipcContract';
import { extractSummonDeepLinkFromArgv } from '../shared/planCapacityPolicy';
import { DEFAULT_WINDOWS_ACCELERATOR, cardDisplayTitle } from '../shared/types';
import { AutoPasteService } from './autoPasteService';
import { BackdropBlurService } from './backdropBlurService';
import { BrowserManager } from './browserManager';
import { ClipboardService } from './clipboardService';
import { ElevatedToastWindow } from './elevatedToastWindow';
import { HotkeyManager } from './hotkeyManager';
import { registerIpcHandlers } from './ipcHandlers';
import { OverlayWindowController, resolveRendererPaths } from './overlayWindow';
import { PinnedWindowManager, screenRectToCanvasFrame } from './pinnedWindowManager';
import { WindowsAIAgentRegistry } from './ai/aiAgentRegistry';
import { WindowsAITaskManager } from './ai/aiTaskManager';
import { WindowsGitWorktreeManager } from './ai/gitWorktreeManager';
import { ImageAssetStore } from './persistence/imageAssetStore';
import { StorePersistence } from './persistence/storePersistence';
import { MAX_IMPORT_FILE_BYTES, inspectImportBytes } from './persistence/workspaceExchange';
import { SettingsWindowController } from './settingsWindow';
import { WindowsAuthSessionManager } from './sync/authSession';
import { SummonSqliteStore } from './sync/sqliteStore';
import { WindowsSyncCoordinator } from './sync/syncCoordinator';
import { TerminalManager } from './terminalManager';
import { WindowsUpdateService } from './updateService';
import { createWin32NativeBridge } from './win32Native';
import { WorkspaceController } from './workspaceController';

// 1. Kernel-managed single-instance lock FIRST before creating windows
const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
  app.quit();
}

let tray: Tray | null = null;
let workspace: WorkspaceController | null = null;
let overlay: OverlayWindowController | null = null;
let pinnedManager: PinnedWindowManager | null = null;
let settingsWindow: SettingsWindowController | null = null;
let elevatedToast: ElevatedToastWindow | null = null;
let hotkey: HotkeyManager | null = null;
let terminalManager: TerminalManager | null = null;
let browserManager: BrowserManager | null = null;
let aiTaskManagerRef: WindowsAITaskManager | null = null;
let syncCoordinator: WindowsSyncCoordinator | null = null;
let syncHeartbeatTimer: NodeJS.Timeout | null = null;

function createTrayIcon() {
  // Crisp minimalist 16x16 monochrome Summon diamond-grid SVG data URL
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16">
    <rect x="2" y="2" width="5" height="5" rx="1.4" fill="#E5E7EB"/>
    <rect x="9" y="2" width="5" height="5" rx="1.4" fill="#20B890"/>
    <rect x="2" y="9" width="5" height="5" rx="1.4" fill="#E5E7EB" fill-opacity="0.72"/>
    <rect x="9" y="9" width="5" height="5" rx="1.4" fill="#E5E7EB"/>
  </svg>`;
  return nativeImage.createFromDataURL(
    `data:image/svg+xml;base64,${Buffer.from(svg, 'utf8').toString('base64')}`
  );
}

function querySystemAppearance() {
  const colorScheme: 'light' | 'dark' = nativeTheme.shouldUseDarkColors ? 'dark' : 'light';
  let reducedMotion = false;
  let reduceTransparency = false;
  try {
    const anim = systemPreferences.getAnimationSettings();
    reducedMotion = anim.prefersReducedMotion || !anim.shouldRenderRichAnimation;
  } catch {
    reducedMotion = false;
  }
  try {
    if (process.platform === 'win32' && typeof systemPreferences.isAeroGlassEnabled === 'function') {
      reduceTransparency = !systemPreferences.isAeroGlassEnabled();
    }
  } catch {
    reduceTransparency = false;
  }
  const highContrast = nativeTheme.shouldUseHighContrastColors;
  return { colorScheme, reducedMotion, highContrast, reduceTransparency };
}

function getOwnHwnds(): Set<bigint> {
  const set = new Set<bigint>();
  const ov = overlay?.getNativeHwnd() ?? 0n;
  const st = settingsWindow?.getNativeHwnd() ?? 0n;
  if (ov !== 0n) set.add(ov);
  if (st !== 0n) set.add(st);
  for (const h of pinnedManager?.getPinnedHwnds() ?? []) {
    set.add(h);
  }
  return set;
}

function sendToOverlayWindow(channel: string, payload: unknown): void {
  const win = overlay?.getWindow();
  if (win && !win.isDestroyed()) {
    win.webContents.send(channel, payload);
  }
}

function sendToCanvasWindows(channel: string, payload: unknown): void {
  sendToOverlayWindow(channel, payload);
  for (const pinWin of pinnedManager?.getWindows() ?? []) {
    if (!pinWin.isDestroyed()) {
      pinWin.webContents.send(channel, payload);
    }
  }
}

function broadcastToAllWindows(channel: string, payload: unknown): void {
  const targets = [
    overlay?.getWindow(),
    settingsWindow?.getWindow(),
    ...(pinnedManager?.getWindows() ?? []),
  ];
  for (const win of targets) {
    if (win && !win.isDestroyed()) {
      win.webContents.send(channel, payload);
    }
  }
}

function rebuildTrayMenu(): void {
  if (!tray || !workspace || !hotkey) return;
  const profiles = workspace.getProfiles();
  const activeProfileId = workspace.getActiveProfileId();
  const local = workspace.getLocalSettings();
  const accel = hotkey.getStatus().accelerator;

  const profileItems: MenuItemConstructorOptions[] = profiles.map((p) => ({
    label: p.name,
    type: 'radio',
    checked: p.id === activeProfileId,
    click: () => {
      workspace?.applyMutation({ type: 'switchProfile', profileId: p.id });
    },
  }));

  const pinnedIds = pinnedManager?.getPinnedCardIds() ?? [];
  const pinnedMenuSection: MenuItemConstructorOptions[] =
    pinnedIds.length > 0
      ? [
          {
            label: `Pinned Cards (${pinnedIds.length})`,
            submenu: [
              ...pinnedIds.map((cardId) => {
                const pinnedCard = workspace?.getCard(cardId);
                const cardTitle = pinnedCard ? cardDisplayTitle(pinnedCard) : 'Card';
                const isClickThrough = Boolean(pinnedManager?.getState(cardId)?.clickThrough);
                return {
                  label: cardTitle,
                  submenu: [
                    {
                      label: isClickThrough ? 'Unlock Click-Through' : 'Enable Click-Through',
                      click: () => pinnedManager?.setClickThrough(cardId, !isClickThrough),
                    },
                    {
                      label: 'Bring to Center',
                      click: () => pinnedManager?.bringToCenter(cardId),
                    },
                    {
                      label: 'Unpin',
                      click: () => pinnedManager?.unpinCard(cardId),
                    },
                  ],
                } satisfies MenuItemConstructorOptions;
              }),
              { type: 'separator' },
              {
                label: 'Unpin All',
                click: () => pinnedManager?.unpinAll(),
              },
            ],
          },
        ]
      : [];

  const menu = Menu.buildFromTemplate([
    {
      label: `Show / Hide Canvas (${accel})`,
      click: () => overlay?.toggle(getOwnHwnds()),
    },
    { type: 'separator' },
    {
      label: 'Profiles',
      submenu: profileItems,
    },
    ...pinnedMenuSection,
    {
      label: 'Settings…',
      click: () => {
        settingsWindow?.setAboveOverlay(Boolean(overlay?.isVisible()));
        settingsWindow?.open();
      },
    },
    {
      label: 'Show App in Taskbar',
      type: 'checkbox',
      checked: local.showInDockOrTaskbar,
      click: () => {
        workspace?.applyMutation({
          type: 'updateLocalSettings',
          patch: { showInDockOrTaskbar: !local.showInDockOrTaskbar },
        });
      },
    },
    { type: 'separator' },
    {
      label: 'Quit Summon',
      click: () => app.quit(),
    },
  ]);

  tray.setContextMenu(menu);
}

function handlePotentialWorkspaceFileArgs(argv: string[]): void {
  const fileArg = argv.find((a) => {
    const lower = a.toLowerCase();
    return (lower.endsWith('.summon.json') || lower.endsWith('.summon')) && fs.existsSync(a);
  });
  if (!fileArg) return;
  try {
    const stat = fs.statSync(fileArg);
    if (!stat.isFile() || stat.size > MAX_IMPORT_FILE_BYTES) return;
    const payload = inspectImportBytes(fs.readFileSync(fileArg));
    // Buffer on WorkspaceController so cold-launch renders consume it in `bootstrap()` even if
    // the IPC event fires before the React listener finishes mounting.
    workspace?.setPendingExternalImport(payload);
    overlay?.show(getOwnHwnds());
    sendToOverlayWindow(IPC_CHANNELS.EXCHANGE_EXTERNAL_IMPORT_PAYLOAD, payload);
  } catch {
    // Malformed external file is safely ignored here
  }
}

// Register `summon://` protocol handler cleanly for both packaged Windows installs and dev mode
if (process.defaultApp && process.argv.length >= 2) {
  app.setAsDefaultProtocolClient('summon', process.execPath, [path.resolve(process.argv[1])]);
} else {
  app.setAsDefaultProtocolClient('summon');
}

function handleSummonDeepLink(urlString: string): void {
  if (!syncCoordinator) return;
  void syncCoordinator.handleDeepLinkUrl(urlString, {
    openSettings: (tab) => {
      settingsWindow?.setAboveOverlay(Boolean(overlay?.isVisible()));
      settingsWindow?.open(tab);
    },
    revealApp: () => {
      const existingSettings = settingsWindow?.getWindow();
      if (existingSettings && existingSettings.isVisible()) {
        settingsWindow?.setAboveOverlay(Boolean(overlay?.isVisible()));
        settingsWindow?.open('account');
      } else {
        overlay?.show(getOwnHwnds());
      }
    },
  });
}

app.on('second-instance', (_event, argv) => {
  const deepLink = extractSummonDeepLinkFromArgv(argv);
  if (deepLink) {
    handleSummonDeepLink(deepLink);
    return;
  }
  overlay?.show(getOwnHwnds());
  handlePotentialWorkspaceFileArgs(argv);
});

app.on('open-url', (event, url) => {
  event.preventDefault();
  handleSummonDeepLink(url);
});

app.on('browser-window-focus', () => {
  if (syncCoordinator?.hasPendingCheckoutInBrowser) {
    void syncCoordinator.refreshEntitlementOnFocusIfPendingCheckout();
  }
});

app.whenReady().then(() => {
  if (!gotSingleInstanceLock) return;

  const win32 = createWin32NativeBridge();
  const appRootDir = path.resolve(__dirname, '..');
  const paths = resolveRendererPaths(appRootDir);

  let persistence!: StorePersistence;
  persistence = new StorePersistence(undefined, (msg) => {
    workspace?.reportSaveError(msg);
  });
  const imageStore = new ImageAssetStore(persistence.baseDirectory);
  const sqliteStore = new SummonSqliteStore(persistence.baseDirectory);
  const authManager = new WindowsAuthSessionManager({
    baseDirectory: persistence.baseDirectory,
    safeStorage,
    openExternal: (url) => shell.openExternal(url),
  });
  syncCoordinator = new WindowsSyncCoordinator({
    sqlite: sqliteStore,
    auth: authManager,
    imageStore,
    appVersion: app.getVersion(),
    onRemoteChangesApplied: () => {
      workspace?.reloadFromSqlite();
      rebuildTrayMenu();
    },
    onStatusChanged: (nextStatus) => {
      broadcastToAllWindows(IPC_CHANNELS.SYNC_STATUS_CHANGED, nextStatus);
    },
  });

  const enforcePlanLimits =
    app.isPackaged || process.env.SUMMON_SIMULATE_TIER?.toLowerCase() === 'free';
  workspace = new WorkspaceController(persistence, imageStore, {
    sqliteStore,
    enforcePlanLimits,
    hasLocalPro: () => syncCoordinator?.hasLocalPro() ?? false,
    hasCloudSync: () => syncCoordinator?.hasCloudSync() ?? false,
    isSyncOutboxEnabled: () => syncCoordinator?.isSignedInAndCloudSync() ?? false,
    onTerminateTerminal: (cardId) => terminalManager?.terminate(cardId),
    onCloseBrowser: (cardId) => browserManager?.close(cardId),
    onStopAITask: (cardId) => aiTaskManagerRef?.evictCardState(cardId),
    onUnpinCard: (cardId) => pinnedManager?.unpinCard(cardId),
    onTerminateAllSessions: () => {
      terminalManager?.terminateAll();
      browserManager?.closeAll();
      aiTaskManagerRef?.terminateAll();
      pinnedManager?.unpinAll();
    },
    onLocalSettingsSideEffects: (local, prev) => {
      if (local.showInDockOrTaskbar !== prev.showInDockOrTaskbar) {
        overlay?.setShowInTaskbar(local.showInDockOrTaskbar);
        rebuildTrayMenu();
      }
      if (local.customCLIAgents !== prev.customCLIAgents) {
        aiRegistry?.syncCustomCLIAgents(local.customCLIAgents ?? []);
      }
      if (local.launchAtLogin !== prev.launchAtLogin) {
        try {
          app.setLoginItemSettings({
            openAtLogin: local.launchAtLogin,
            args: ['--launched-at-login'],
          });
        } catch {
          // Ignore on dev shells without packaged executable
        }
      }
    },
  });

  workspace.updateSystemAppearance(querySystemAppearance());

  elevatedToast = new ElevatedToastWindow();
  const backdropBlur = new BackdropBlurService();
  const updateService = new WindowsUpdateService({ currentVersion: app.getVersion() });

  overlay = new OverlayWindowController({
    win32,
    preloadPath: paths.preloadPath,
    rendererUrl: paths.devServerUrl,
    rendererHtmlPath: paths.overlayHtmlPath,
    showInTaskbar: workspace.getLocalSettings().showInDockOrTaskbar,
    backdropBlur,
    getBlurConfig: () => {
      const s = workspace!.getPortableSettings();
      return {
        style: s.backdropBlurStyle,
        intensity: s.backdropBlurIntensity,
        reduceTransparency: querySystemAppearance().reduceTransparency,
      };
    },
    getOwnHwnds,
    onBeforeShowExternalApp: (exeName) =>
      workspace?.applyAutoProfileSwitchIfNeeded(exeName, overlay?.isProfileLocked() ?? false) ?? {
        autoSwitchedAppName: null,
      },
    onShown: () => {
      browserManager?.onOverlayShown();
      pinnedManager?.setOverlayModalActive(Boolean(overlay?.getHasOpenInteractiveUI()));
      settingsWindow?.setAboveOverlay(true);
      syncCoordinator?.triggerOverlayShownSync();
    },
    onHidden: () => {
      browserManager?.onOverlayHidden();
      pinnedManager?.setOverlayModalActive(false);
      settingsWindow?.setAboveOverlay(false);
    },
  });

  pinnedManager = new PinnedWindowManager({
    win32,
    preloadPath: paths.preloadPath,
    rendererUrl: paths.devServerUrl,
    rendererHtmlPath: paths.overlayHtmlPath,
    isReduceTransparency: () => Boolean(querySystemAppearance().reduceTransparency),
    onPersistState: (cardId, state) => {
      const existing = workspace?.getLocalSettings().cardLocalOverrides[cardId] ?? {};
      workspace?.applyMutation({
        type: 'setCardLocalOverride',
        cardId,
        override: { ...existing, pinnedState: state },
      });
    },
    onPinnedListChanged: () => rebuildTrayMenu(),
    onBeforeWindowClose: (cardId) => browserManager?.detachFromPinnedWindow(cardId),
    onUnpinFrameSync: (cardId, finalScreenRect) => {
      const card = workspace?.getCard(cardId);
      if (!card || !overlay) return;
      const workArea = overlay.getLastWorkArea();
      const canvasFrame = screenRectToCanvasFrame(finalScreenRect, workArea);
      if (card.cardType === 'browser') {
        // Keep compact Browser canvas tile intact; persist the expanded window dimensions instead.
        workspace?.applyMutation({
          type: 'updateCard',
          cardId,
          patch: { browserExpandedFrame: canvasFrame },
        });
      } else {
        workspace?.applyMutation({
          type: 'updateCard',
          cardId,
          patch: { frame: canvasFrame },
        });
      }
    },
  });

  settingsWindow = new SettingsWindowController({
    preloadPath: paths.preloadPath,
    rendererUrl: paths.devServerUrl,
    rendererHtmlPath: paths.settingsHtmlPath,
    onVisibilityChanged: (open) => overlay?.setAuxiliaryModalOpen(open, 'settings'),
  });

  const clipboardService = new ClipboardService(
    {
      readText: () => clipboard.readText(),
      writeText: (text) => clipboard.writeText(text),
    },
    win32
  );

  const autoPasteService = new AutoPasteService({
    clipboard: clipboardService,
    win32,
    getCardsSnapshot: () => workspace!.getCardsById(),
    isAutoPasteEnabled: () => workspace!.getLocalSettings().autoPasteEnabled,
    isReducedMotion: () => querySystemAppearance().reducedMotion,
    getPreviousHwnd: () => overlay!.getPreviousHwnd(),
    getOwnHwnds,
    getInvocationToken: () => overlay!.getInvocationToken(),
    hideOverlay: async (opts) => {
      overlay?.hide(opts);
    },
    showElevatedToast: () => elevatedToast?.show(overlay?.getLastWorkArea()),
  });

  let aiRegistry: WindowsAIAgentRegistry | undefined;
  let aiTaskManager: WindowsAITaskManager | undefined;

  terminalManager = new TerminalManager({
    win32,
    callbacks: {
      // Terminal & Browser live card events go to Overlay + any open Pinned windows (never waking Settings)
      onData: (cardId, chunk) => sendToCanvasWindows(IPC_CHANNELS.TERM_DATA, { cardId, chunk }),
      onProcessState: (state) => sendToCanvasWindows(IPC_CHANNELS.TERM_PROCESS_STATE, state),
      onExited: (cardId) => sendToCanvasWindows(IPC_CHANNELS.TERM_EXITED, { cardId }),
    },
  });

  aiRegistry = new WindowsAIAgentRegistry(persistence.baseDirectory);
  aiRegistry.syncCustomCLIAgents(workspace.getLocalSettings().customCLIAgents ?? []);
  const worktreeManager = new WindowsGitWorktreeManager();
  aiTaskManager = new WindowsAITaskManager(aiRegistry, worktreeManager, {
    onStateChanged: (state, badge) => {
      sendToCanvasWindows(IPC_CHANNELS.AI_TASK_STATE_CHANGED, { state, badge: badge.kind });
    },
    onAutoCopyOrPasteResult: (cardTitle, finalMarkdown, safeToAutoPaste) => {
      clipboardService.writePlainText(finalMarkdown);
      const label = cardTitle.trim() || 'AI Task';
      if (safeToAutoPaste && workspace?.getLocalSettings().autoPasteEnabled) {
        const hwnd = win32.getForegroundWindow();
        if (hwnd > 0n) {
          if (win32.isWindowElevated(hwnd)) {
            elevatedToast?.show(overlay?.getLastWorkArea());
          } else {
            win32.sendCtrlV();
            sendToCanvasWindows(IPC_CHANNELS.BROWSER_TOAST, {
              cardId: '',
              message: `Pasted “${label}” output`,
            });
          }
          return;
        }
      }
      sendToCanvasWindows(IPC_CHANNELS.BROWSER_TOAST, {
        cardId: '',
        message: `Copied “${label}” output to clipboard`,
      });
    },
    onNotificationOpenCard: (cardId) => {
      overlay?.show(getOwnHwnds());
      const st = aiTaskManager!.getState(cardId);
      const badge =
        st.status === 'running'
          ? 'running'
          : st.status === 'needs_input'
            ? 'needsInput'
            : st.status === 'failed'
              ? 'error'
              : st.hasUnreadResult
                ? 'done'
                : 'idle';
      sendToCanvasWindows(IPC_CHANNELS.AI_TASK_STATE_CHANGED, {
        state: st,
        badge,
        openWindow: true,
      });
    },
    getCurrentForegroundHwnd: () => Number(win32.getForegroundWindow()),
    getOwnOverlayHwnd: () => {
      const own = getOwnHwnds();
      const first = own.values().next().value;
      return first !== undefined ? Number(first) : null;
    },
    getOwnHwnds: () => new Set([...getOwnHwnds()].map((h) => Number(h))),
  });
  aiTaskManagerRef = aiTaskManager;

  browserManager = new BrowserManager({
    getOverlayWindow: () => overlay?.getWindow() ?? null,
    getPinnedWindowForCard: (cardId) => pinnedManager?.getWindow(cardId) ?? null,
    isCardInActiveProfile: (cardId) => {
      const card = workspace?.getCard(cardId);
      return Boolean(card && card.profileId === workspace?.getActiveProfileId());
    },
    setAuxiliaryModalOpen: (open) => overlay?.setAuxiliaryModalOpen(open),
    onStateChanged: (state) => sendToCanvasWindows(IPC_CHANNELS.BROWSER_STATE, state),
    onToast: (event) => sendToCanvasWindows(IPC_CHANNELS.BROWSER_TOAST, event),
    onMenuAction: (event) => sendToCanvasWindows(IPC_CHANNELS.BROWSER_MENU_ACTION, event),
  });

  hotkey = new HotkeyManager(() => {
    const local = workspace!.getLocalSettings();
    overlay?.handleHotkeyTrigger(getOwnHwnds(), {
      holdToPeekEnabled: local.holdToPeekEnabled ?? true,
      holdToPeekMs: local.holdToPeekThresholdMs ?? 550,
      accelerator: hotkey!.getStatus().accelerator,
    });
  });

  const savedAccel =
    workspace.getLocalSettings().shortcutsByOS.windows?.accelerator || DEFAULT_WINDOWS_ACCELERATOR;
  const hotkeyStatus = hotkey.register(savedAccel);
  workspace.setHotkeyStatus(hotkeyStatus);

  // Wire WorkspaceController delta + health events to all renderer windows and Tray
  workspace.subscribeDelta((delta) => {
    broadcastToAllWindows(IPC_CHANNELS.STORE_DELTA, delta);
    if (delta.kind === 'portableSettingsUpdated' || delta.kind === 'fullReset') {
      overlay?.syncBackdropBlurMaterial();
    }
    if (
      delta.kind === 'profileUpserted' ||
      delta.kind === 'profileDeleted' ||
      delta.kind === 'activeProfileChanged' ||
      delta.kind === 'fullReset'
    ) {
      rebuildTrayMenu();
    }
    if (
      delta.kind === 'activeProfileChanged' ||
      delta.kind === 'profileDeleted' ||
      delta.kind === 'fullReset'
    ) {
      browserManager?.syncActiveProfileViews();
    }
    if (
      delta.kind === 'cardUpserted' ||
      delta.kind === 'cardDeleted' ||
      delta.kind === 'zoneUpserted' ||
      delta.kind === 'zoneDragCommitted' ||
      delta.kind === 'zoneDeleted' ||
      delta.kind === 'profileUpserted' ||
      delta.kind === 'profileDeleted' ||
      delta.kind === 'portableSettingsUpdated'
    ) {
      syncCoordinator?.scheduleDebouncedSync();
    }
  });
  workspace.subscribeHealth((health) => {
    broadcastToAllWindows(IPC_CHANNELS.STORE_HEALTH_CHANGED, health);
  });

  registerIpcHandlers({
    workspace,
    overlay,
    settingsWindow,
    hotkey,
    clipboard: clipboardService,
    autoPaste: autoPasteService,
    terminal: terminalManager,
    browser: browserManager,
    pinned: pinnedManager,
    aiRegistry,
    aiTaskManager,
    sync: syncCoordinator,
    updates: updateService,
    broadcastToAllWindows,
    rebuildTrayMenu,
    openCardInOverlayEditor: (cardId: string) => {
      const card = workspace?.getCard(cardId);
      if (!card) return;
      if (workspace && card.profileId !== workspace.getActiveProfileId()) {
        workspace.applyMutation({ type: 'switchProfile', profileId: card.profileId });
      }
      overlay?.setHasOpenInteractiveUI(true);
      pinnedManager?.setOverlayModalActive(true);
      overlay?.show(getOwnHwnds(), {
        skipAutoProfileSwitch: true,
        onPresented: () => {
          sendToOverlayWindow(IPC_CHANNELS.OVERLAY_OPEN_CARD_EDITOR, cardId);
        },
      });
    },
  });

  // Listen to OS Light/Dark, High Contrast & Transparency changes
  nativeTheme.on('updated', () => {
    const appearance = querySystemAppearance();
    workspace?.updateSystemAppearance(appearance);
    overlay?.syncBackdropBlurMaterial();
    pinnedManager?.refreshOpacityForReduceTransparency();
    broadcastToAllWindows(IPC_CHANNELS.SYSTEM_APPEARANCE_CHANGED, appearance);
  });

  // System Tray
  tray = new Tray(createTrayIcon());
  tray.setToolTip('Summon — Floating Spatial Workbench');
  tray.on('click', () => overlay?.toggle(getOwnHwnds()));
  rebuildTrayMenu();

  // Background Personal Cloud Sync lifecycle: startup bootstrap, 45s heartbeat, sleep-wake & cold-start deep link
  const initialDeepLink = extractSummonDeepLinkFromArgv(process.argv);
  if (initialDeepLink) {
    handleSummonDeepLink(initialDeepLink);
  } else if (authManager.loadSession()) {
    void syncCoordinator.bootstrapAndSync();
  }
  syncHeartbeatTimer = setInterval(() => {
    if (syncCoordinator?.isSignedInAndCloudSync()) {
      void syncCoordinator.syncNow();
    }
  }, 45_000);
  syncHeartbeatTimer.unref?.();
  powerMonitor.on('resume', () => {
    // Only wake-sync accounts with active Cloud Sync (zero background network bursts for offline $29 Pro / Free users).
    if (syncCoordinator?.isSignedInAndCloudSync()) {
      void syncCoordinator.syncNow();
    }
  });

  // Restore persisted Tear-Off Pinned cards when `restorePinsOnLaunch` is enabled
  const initialLocal = workspace.getLocalSettings();
  if (initialLocal.restorePinsOnLaunch) {
    for (const [cardId, override] of Object.entries(initialLocal.cardLocalOverrides)) {
      const card = workspace.getCard(cardId);
      if (override.pinnedState?.isPinned && card) {
        const pinOpts =
          card.cardType === 'browser'
            ? {
                preserveClickThrough: true,
                defaultSize: card.browserExpandedFrame
                  ? { width: card.browserExpandedFrame.width, height: card.browserExpandedFrame.height }
                  : { width: 640, height: 460 },
                minSize: { width: 320, height: 240 },
              }
            : { preserveClickThrough: true };
        pinnedManager.pinCard(cardId, override.pinnedState, pinOpts);
      }
    }
  }

  // Pre-warm overlay window once at startup so summon latency stays < 150 ms
  const prewarmed = overlay.prewarm();
  const suppressInitialShow =
    process.argv.includes('--launched-at-login') || process.argv.includes('--no-initial-overlay');
  if (!suppressInitialShow) {
    prewarmed.once('ready-to-show', () => {
      overlay?.show(getOwnHwnds());
      handlePotentialWorkspaceFileArgs(process.argv.slice(1));
    });
  } else {
    handlePotentialWorkspaceFileArgs(process.argv.slice(1));
  }
});

// Keep background tray process alive even when Settings window closes
app.on('window-all-closed', () => {
  // Intentionally do not quit; Summon lives in the System Tray until explicit Quit.
});

// Orderly shutdown: hotkeys -> Terminal process trees -> Browser views -> synchronous disk flush
app.on('before-quit', () => {
  if (syncHeartbeatTimer) {
    clearInterval(syncHeartbeatTimer);
    syncHeartbeatTimer = null;
  }
  syncCoordinator?.dispose();
  hotkey?.unregisterAll();
  aiTaskManagerRef?.terminateAll();
  pinnedManager?.dispose();
  terminalManager?.terminateAll();
  browserManager?.closeAll();
  workspace?.flushSync();
  syncCoordinator?.sqlite.closeAndCheckpoint();
  elevatedToast?.destroy();
  overlay?.destroy();
  settingsWindow?.destroy();
  tray?.destroy();
});
