// Electron Main Process entrypoint: single-instance lock, Tray, login item, lifecycle & orderly quit.

import path from 'node:path';
import {
  Menu,
  MenuItemConstructorOptions,
  Tray,
  app,
  clipboard,
  nativeImage,
  nativeTheme,
  systemPreferences,
} from 'electron';
import { IPC_CHANNELS } from '../shared/ipcContract';
import { DEFAULT_WINDOWS_ACCELERATOR } from '../shared/types';
import { AutoPasteService } from './autoPasteService';
import { BrowserManager } from './browserManager';
import { ClipboardService } from './clipboardService';
import { ElevatedToastWindow } from './elevatedToastWindow';
import { HotkeyManager } from './hotkeyManager';
import { registerIpcHandlers } from './ipcHandlers';
import { OverlayWindowController, resolveRendererPaths } from './overlayWindow';
import { ImageAssetStore } from './persistence/imageAssetStore';
import { StorePersistence } from './persistence/storePersistence';
import { SettingsWindowController } from './settingsWindow';
import { TerminalManager } from './terminalManager';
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
let settingsWindow: SettingsWindowController | null = null;
let elevatedToast: ElevatedToastWindow | null = null;
let hotkey: HotkeyManager | null = null;
let terminalManager: TerminalManager | null = null;
let browserManager: BrowserManager | null = null;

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
  try {
    const anim = systemPreferences.getAnimationSettings();
    reducedMotion = anim.prefersReducedMotion || !anim.shouldRenderRichAnimation;
  } catch {
    reducedMotion = false;
  }
  const highContrast = nativeTheme.shouldUseHighContrastColors;
  return { colorScheme, reducedMotion, highContrast };
}

function getOwnHwnds(): Set<bigint> {
  const set = new Set<bigint>();
  const ov = overlay?.getNativeHwnd() ?? 0n;
  const st = settingsWindow?.getNativeHwnd() ?? 0n;
  if (ov !== 0n) set.add(ov);
  if (st !== 0n) set.add(st);
  return set;
}

function broadcastToAllWindows(channel: string, payload: unknown): void {
  const targets = [overlay?.getWindow(), settingsWindow?.getWindow()];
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
    {
      label: 'Settings…',
      click: () => settingsWindow?.open(),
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

app.on('second-instance', () => {
  overlay?.show(getOwnHwnds());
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

  workspace = new WorkspaceController(persistence, imageStore, {
    onTerminateTerminal: (cardId) => terminalManager?.terminate(cardId),
    onCloseBrowser: (cardId) => browserManager?.close(cardId),
    onTerminateAllSessions: () => {
      terminalManager?.terminateAll();
      browserManager?.closeAll();
    },
    onLocalSettingsSideEffects: (local, prev) => {
      if (local.showInDockOrTaskbar !== prev.showInDockOrTaskbar) {
        overlay?.setShowInTaskbar(local.showInDockOrTaskbar);
        rebuildTrayMenu();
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

  overlay = new OverlayWindowController({
    win32,
    preloadPath: paths.preloadPath,
    rendererUrl: paths.devServerUrl,
    rendererHtmlPath: paths.overlayHtmlPath,
    showInTaskbar: workspace.getLocalSettings().showInDockOrTaskbar,
    onShown: () => browserManager?.onOverlayShown(),
    onHidden: () => browserManager?.onOverlayHidden(),
  });

  settingsWindow = new SettingsWindowController({
    preloadPath: paths.preloadPath,
    rendererUrl: paths.devServerUrl,
    rendererHtmlPath: paths.settingsHtmlPath,
    onVisibilityChanged: (open) => overlay?.setAuxiliaryModalOpen(open),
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

  terminalManager = new TerminalManager({
    win32,
    callbacks: {
      onData: (cardId, chunk) => broadcastToAllWindows(IPC_CHANNELS.TERM_DATA, { cardId, chunk }),
      onProcessState: (state) => broadcastToAllWindows(IPC_CHANNELS.TERM_PROCESS_STATE, state),
      onExited: (cardId) => broadcastToAllWindows(IPC_CHANNELS.TERM_EXITED, { cardId }),
    },
  });

  browserManager = new BrowserManager({
    getOverlayWindow: () => overlay?.getWindow() ?? null,
    setAuxiliaryModalOpen: (open) => overlay?.setAuxiliaryModalOpen(open),
    onStateChanged: (state) => broadcastToAllWindows(IPC_CHANNELS.BROWSER_STATE, state),
    onToast: (event) => broadcastToAllWindows(IPC_CHANNELS.BROWSER_TOAST, event),
    onMenuAction: (event) => broadcastToAllWindows(IPC_CHANNELS.BROWSER_MENU_ACTION, event),
  });

  hotkey = new HotkeyManager(() => {
    overlay?.toggle(getOwnHwnds());
  });

  const savedAccel =
    workspace.getLocalSettings().shortcutsByOS.windows?.accelerator || DEFAULT_WINDOWS_ACCELERATOR;
  const hotkeyStatus = hotkey.register(savedAccel);
  workspace.setHotkeyStatus(hotkeyStatus);

  // Wire WorkspaceController delta + health events to all renderer windows and Tray
  workspace.subscribeDelta((delta) => {
    broadcastToAllWindows(IPC_CHANNELS.STORE_DELTA, delta);
    if (
      delta.kind === 'profileUpserted' ||
      delta.kind === 'profileDeleted' ||
      delta.kind === 'activeProfileChanged' ||
      delta.kind === 'fullReset'
    ) {
      rebuildTrayMenu();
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
    broadcastToAllWindows,
    rebuildTrayMenu,
  });

  // Listen to OS Light/Dark & High Contrast changes
  nativeTheme.on('updated', () => {
    const appearance = querySystemAppearance();
    workspace?.updateSystemAppearance(appearance);
    broadcastToAllWindows(IPC_CHANNELS.SYSTEM_APPEARANCE_CHANGED, appearance);
  });

  // System Tray
  tray = new Tray(createTrayIcon());
  tray.setToolTip('Summon — Floating Spatial Workbench');
  tray.on('click', () => overlay?.toggle(getOwnHwnds()));
  rebuildTrayMenu();

  // Pre-warm overlay window once at startup so summon latency stays < 150 ms
  const prewarmed = overlay.prewarm();
  const suppressInitialShow =
    process.argv.includes('--launched-at-login') || process.argv.includes('--no-initial-overlay');
  if (!suppressInitialShow) {
    prewarmed.once('ready-to-show', () => {
      overlay?.show(getOwnHwnds());
    });
  }
});

// Keep background tray process alive even when Settings window closes
app.on('window-all-closed', () => {
  // Intentionally do not quit; Summon lives in the System Tray until explicit Quit.
});

// Orderly shutdown: hotkeys -> Terminal process trees -> Browser views -> synchronous disk flush
app.on('before-quit', () => {
  hotkey?.unregisterAll();
  terminalManager?.terminateAll();
  browserManager?.closeAll();
  workspace?.flushSync();
  elevatedToast?.destroy();
  overlay?.destroy();
  settingsWindow?.destroy();
  tray?.destroy();
});
