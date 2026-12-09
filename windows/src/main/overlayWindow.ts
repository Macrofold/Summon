// Pre-warmed transparent frameless topmost Overlay BrowserWindow with multi-DPI display tracking,
// previous-HWND capture, 300 ms blur grace period & deliberate app-switch dismissal.

import path from 'node:path';
import { BrowserWindow, screen } from 'electron';
import { IPC_CHANNELS } from '../shared/ipcContract';
import { parseAcceleratorToWin32Vks } from '../shared/crossPlatformAppCatalog';
import { BackdropBlurStyle, StoredRect } from '../shared/types';
import { BackdropBlurService } from './backdropBlurService';
import { WindowsNativeBridge, readNativeWindowHandle } from './win32Native';

const BLUR_GRACE_MS = 300;
const PEEK_POLL_INTERVAL_MS = 16;
const PEEK_MAX_HOLD_MS = 30_000;

export type OverlayInteractionState = 'hidden' | 'pendingTapOrPeek' | 'peeking' | 'interactive';

export interface OverlayWindowOptions {
  win32: WindowsNativeBridge;
  preloadPath: string;
  rendererUrl: string | null; // Dev server URL if running under Vite dev, else null
  rendererHtmlPath: string;
  showInTaskbar: boolean;
  backdropBlur?: BackdropBlurService;
  getBlurConfig?: () => {
    style: BackdropBlurStyle;
    intensity: number;
    reduceTransparency: boolean;
  };
  getOwnHwnds?: () => ReadonlySet<bigint>;
  onBeforeShowExternalApp?: (exeName: string | null) => { autoSwitchedAppName: string | null };
  onShown?: () => void;
  onHidden?: () => void;
}

export class OverlayWindowController {
  private readonly opts: OverlayWindowOptions;
  private win: BrowserWindow | null = null;
  private visible = false;
  private interactionState: OverlayInteractionState = 'hidden';
  private isMainHotkeyHeld = false;
  private peekPollTimer: ReturnType<typeof setInterval> | null = null;
  private previousHwnd = 0n;
  private invocationToken = 0;
  private lastShownAt = 0;
  private lastScaleFactor = 1;
  private lastWorkArea: StoredRect = { x: 0, y: 0, width: 1280, height: 800 };
  private auxiliaryModalCount = 0;
  private readonly auxiliaryModalKeys = new Set<string>();
  private displayChangeHandler: (() => void) | null = null;

  constructor(opts: OverlayWindowOptions) {
    this.opts = opts;
  }

  private bindDisplayHotplugListeners(): void {
    if (this.displayChangeHandler) return;
    const handleDisplayChange = () => {
      if (!this.visible || !this.win || this.win.isDestroyed()) return;
      const cursor = screen.getCursorScreenPoint();
      const display = screen.getDisplayNearestPoint(cursor);
      const workArea: StoredRect = {
        x: display.workArea.x,
        y: display.workArea.y,
        width: display.workArea.width,
        height: display.workArea.height,
      };
      this.win.setBounds(workArea, false);
      if (display.scaleFactor !== this.lastScaleFactor) {
        this.win.setBounds(workArea, false);
      }
      this.lastScaleFactor = display.scaleFactor;
      this.lastWorkArea = workArea;
      this.win.webContents.send(IPC_CHANNELS.OVERLAY_SHOWN, {
        workArea,
        invocationToken: this.invocationToken,
        scaleFactor: display.scaleFactor,
        workAreaUpdateOnly: true,
      });
    };
    this.displayChangeHandler = handleDisplayChange;
    screen.on('display-metrics-changed', handleDisplayChange);
    screen.on('display-removed', handleDisplayChange);
    screen.on('display-added', handleDisplayChange);
  }

  public syncBackdropBlurMaterial(): void {
    if (!this.opts.backdropBlur || !this.opts.getBlurConfig) return;
    const cfg = this.opts.getBlurConfig();
    this.opts.backdropBlur.applyNativeMaterial(
      this.getWindow(),
      cfg.style,
      cfg.intensity,
      cfg.reduceTransparency
    );
  }

  public prewarm(): BrowserWindow {
    if (this.win && !this.win.isDestroyed()) return this.win;

    const primary = screen.getPrimaryDisplay();
    this.lastScaleFactor = primary.scaleFactor;
    this.lastWorkArea = { ...primary.workArea };

    this.win = new BrowserWindow({
      x: primary.workArea.x,
      y: primary.workArea.y,
      width: primary.workArea.width,
      height: primary.workArea.height,
      show: false,
      frame: false,
      transparent: true,
      hasShadow: false,
      resizable: false,
      movable: false,
      minimizable: false,
      maximizable: false,
      fullscreenable: false,
      skipTaskbar: !this.opts.showInTaskbar,
      alwaysOnTop: true,
      backgroundColor: '#00000000',
      webPreferences: {
        preload: this.opts.preloadPath,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true,
      },
    });

    this.win.setAlwaysOnTop(true, 'screen-saver');
    this.win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
    this.bindDisplayHotplugListeners();
    this.syncBackdropBlurMaterial();

    this.win.on('blur', () => {
      if (!this.visible || this.interactionState !== 'interactive') return;
      if (this.auxiliaryModalCount > 0 || this.auxiliaryModalKeys.size > 0) return;
      if (performance.now() - this.lastShownAt < BLUR_GRACE_MS) return;
      const fg = this.opts.win32.getForegroundWindow();
      if (fg !== 0n && this.opts.getOwnHwnds?.().has(fg)) return;
      // Deliberate app-switch dismissal: do NOT steal focus back!
      this.hide({ restoreFocus: false, fastFade: false });
    });

    this.win.on('closed', () => {
      this.win = null;
      this.visible = false;
    });

    if (this.opts.rendererUrl) {
      void this.win.loadURL(`${this.opts.rendererUrl}/overlay.html`);
    } else {
      void this.win.loadFile(this.opts.rendererHtmlPath);
    }

    return this.win;
  }

  public getWindow(): BrowserWindow | null {
    return this.win && !this.win.isDestroyed() ? this.win : null;
  }

  public isVisible(): boolean {
    return this.visible && Boolean(this.win && !this.win.isDestroyed() && this.win.isVisible());
  }

  public getPreviousHwnd(): bigint {
    return this.previousHwnd;
  }

  public getInvocationToken(): number {
    return this.invocationToken;
  }

  public getLastWorkArea(): StoredRect {
    return { ...this.lastWorkArea };
  }

  public getNativeHwnd(): bigint {
    return readNativeWindowHandle(this.win);
  }

  public setShowInTaskbar(show: boolean): void {
    const win = this.getWindow();
    if (!win) return;
    win.setSkipTaskbar(!show);
  }

  public setAuxiliaryModalOpen(open: boolean, sourceKey?: string): void {
    if (sourceKey) {
      if (open) {
        this.auxiliaryModalKeys.add(sourceKey);
      } else {
        this.auxiliaryModalKeys.delete(sourceKey);
      }
      return;
    }
    this.auxiliaryModalCount = Math.max(0, this.auxiliaryModalCount + (open ? 1 : -1));
  }

  private profileLocked = false;
  private hasOpenInteractiveUI = false;

  public setProfileLocked(locked: boolean): void {
    this.profileLocked = locked;
  }

  public isProfileLocked(): boolean {
    return this.profileLocked;
  }

  public setHasOpenInteractiveUI(open: boolean): void {
    this.hasOpenInteractiveUI = open;
  }

  public getHasOpenInteractiveUI(): boolean {
    return this.hasOpenInteractiveUI;
  }

  public getInteractionState(): OverlayInteractionState {
    return this.interactionState;
  }

  public toggle(ownHwnds: ReadonlySet<bigint>): void {
    if (this.isVisible()) {
      this.hide({ restoreFocus: this.interactionState === 'interactive', fastFade: false });
    } else {
      this.show(ownHwnds);
    }
  }

  /**
   * Handles global shortcut key-down with `550 ms` Hold-to-Peek without focus theft (`EXP08a`, `EXP-W1-PEEK-FOCUS`).
   * Suppresses Win32 OS key-repeat while held and polls `GetAsyncKeyState` every 16 ms until key-up.
   */
  public handleHotkeyTrigger(
    ownHwnds: ReadonlySet<bigint>,
    opts: { holdToPeekEnabled: boolean; holdToPeekMs: number; accelerator: string }
  ): void {
    // Suppress OS key-repeat while shortcut is physically held
    if (this.isMainHotkeyHeld) return;

    if (this.isVisible()) {
      this.hide({ restoreFocus: this.interactionState === 'interactive', fastFade: false });
      return;
    }

    if (!opts.holdToPeekEnabled || !this.opts.win32.isNativeWindows) {
      this.show(ownHwnds);
      return;
    }

    this.isMainHotkeyHeld = true;
    this.interactionState = 'pendingTapOrPeek';
    this.showInternal(ownHwnds);

    const { vkModifiers, vkKey } = parseAcceleratorToWin32Vks(opts.accelerator);
    const thresholdMs = Math.max(350, Math.min(1000, opts.holdToPeekMs || 550));
    const pressedAt = performance.now();

    this.stopPeekPoller();
    this.peekPollTimer = setInterval(() => {
      const elapsed = performance.now() - pressedAt;
      const stillDown =
        elapsed < PEEK_MAX_HOLD_MS &&
        Boolean(this.opts.win32.isAcceleratorPhysicallyDown?.(vkModifiers, vkKey));

      if (stillDown) {
        if (this.interactionState === 'pendingTapOrPeek' && elapsed >= thresholdMs) {
          this.interactionState = 'peeking';
          this.getWindow()?.webContents.send(IPC_CHANNELS.OVERLAY_PEEK_STATE_CHANGED, { peeking: true });
        }
        return;
      }

      // Key released!
      this.stopPeekPoller();
      this.isMainHotkeyHeld = false;
      if (this.interactionState === 'pendingTapOrPeek') {
        this.interactionState = 'interactive';
        const w = this.getWindow();
        if (w) {
          this.lastShownAt = performance.now();
          w.show();
          w.focus();
        }
      } else if (this.interactionState === 'peeking') {
        this.hide({ restoreFocus: false, fastFade: true });
      }
    }, PEEK_POLL_INTERVAL_MS);
    this.peekPollTimer.unref?.();
  }

  public promotePeekToInteractive(): void {
    if (this.interactionState !== 'peeking' && this.interactionState !== 'pendingTapOrPeek') return;
    this.stopPeekPoller();
    this.isMainHotkeyHeld = false;
    this.interactionState = 'interactive';
    const w = this.getWindow();
    if (w) {
      w.webContents.send(IPC_CHANNELS.OVERLAY_PEEK_STATE_CHANGED, { peeking: false });
      this.lastShownAt = performance.now();
      w.focus();
    }
  }

  private stopPeekPoller(): void {
    if (this.peekPollTimer) {
      clearInterval(this.peekPollTimer);
      this.peekPollTimer = null;
    }
  }

  public show(
    ownHwnds: ReadonlySet<bigint>,
    opts?: { skipAutoProfileSwitch?: boolean; onPresented?: () => void }
  ): void {
    this.interactionState = 'interactive';
    this.showInternal(ownHwnds, opts);
  }

  private showInternal(
    ownHwnds: ReadonlySet<bigint>,
    opts?: { skipAutoProfileSwitch?: boolean; onPresented?: () => void }
  ): void {
    const win = this.prewarm();

    // Step 1: Capture previous foreground HWND & process exe name BEFORE showing overlay
    const fg = this.opts.win32.getForegroundWindow();
    let externalExe: string | null = null;
    if (fg !== 0n && !ownHwnds.has(fg)) {
      this.previousHwnd = fg;
      externalExe = this.opts.win32.getForegroundProcessExeName?.(fg) ?? null;
    }

    // Step 1.5: Pre-paint App-Aware Auto-Profile Switching synchronously before OVERLAY_SHOWN.
    // Never auto-switch profiles while a Card Editor or modal is open so reopening Summon preserves in-progress UI.
    const shouldSkipAutoSwitch = Boolean(opts?.skipAutoProfileSwitch || this.hasOpenInteractiveUI);
    const autoSwitchRes = shouldSkipAutoSwitch
      ? { autoSwitchedAppName: null }
      : (this.opts.onBeforeShowExternalApp?.(externalExe) ?? { autoSwitchedAppName: null });

    // Step 2: Lock to monitor containing pointer (DPI-independent DIP workArea excluding Taskbar)
    const cursor = screen.getCursorScreenPoint();
    const display = screen.getDisplayNearestPoint(cursor);
    const workArea: StoredRect = {
      x: display.workArea.x,
      y: display.workArea.y,
      width: display.workArea.width,
      height: display.workArea.height,
    };

    // Step 3: Double setBounds when crossing differently scaled monitors (Electron multi-DPI Windows fix)
    win.setBounds(workArea, false);
    if (display.scaleFactor !== this.lastScaleFactor) {
      win.setBounds(workArea, false);
    }
    this.lastScaleFactor = display.scaleFactor;
    this.lastWorkArea = workArea;

    // Step 4: Increment token, sync behind-overlay blur (`EXP-W2-BLUR`) & notify renderer before present
    const expectedToken = ++this.invocationToken;
    this.lastShownAt = performance.now();
    this.visible = true;
    this.syncBackdropBlurMaterial();

    const presentOverlay = (backdropSnapshotDataUrl: string | null) => {
      if (!this.visible || this.invocationToken !== expectedToken || !this.win || this.win.isDestroyed()) return;
      win.webContents.send(IPC_CHANNELS.OVERLAY_SHOWN, {
        workArea,
        invocationToken: expectedToken,
        scaleFactor: display.scaleFactor,
        backdropSnapshotDataUrl,
        peeking: this.interactionState === 'peeking',
        externalAppName: externalExe ? externalExe.replace(/\.exe$/i, '') : null,
        autoSwitchedAppName: autoSwitchRes.autoSwitchedAppName,
      });

      // Step 5: Present non-key (`showInactive`) for Hold-to-Peek or interactive (`show` + `focus`).
      // Check live `this.interactionState` (not stale captured `opts.nonKeyInactive`) in case a quick tap
      // already released and promoted to `interactive` while an async backdrop snapshot was capturing.
      this.lastShownAt = performance.now();
      win.setAlwaysOnTop(true, 'screen-saver');
      if (this.interactionState !== 'interactive') {
        win.showInactive();
      } else {
        win.show();
        win.focus();
      }
      this.opts.onShown?.();
      opts?.onPresented?.();
    };

    if (this.opts.backdropBlur?.strategy === 'snapshot-filter' && this.opts.getBlurConfig) {
      const cfg = this.opts.getBlurConfig();
      void this.opts.backdropBlur
        .captureSummonSnapshotIfEnabled(display.id, workArea, cfg.style, cfg.intensity, cfg.reduceTransparency)
        .catch(() => null)
        .then(presentOverlay);
    } else {
      presentOverlay(null);
    }
  }

  public hide(opts: { restoreFocus?: boolean; fastFade?: boolean } = {}): void {
    this.stopPeekPoller();
    this.isMainHotkeyHeld = false;
    const wasInteractive = this.interactionState === 'interactive';
    this.interactionState = 'hidden';
    const win = this.getWindow();
    if (!win || !this.visible) return;
    this.visible = false;
    this.opts.onHidden?.();
    win.webContents.send(IPC_CHANNELS.OVERLAY_HIDDEN);
    win.hide();

    if (opts.restoreFocus && wasInteractive && this.previousHwnd !== 0n) {
      const own = this.opts.getOwnHwnds ? this.opts.getOwnHwnds() : new Set<bigint>([this.getNativeHwnd()]);
      this.opts.win32.restoreForegroundWindow(this.previousHwnd, own);
    }
  }

  public destroy(): void {
    this.stopPeekPoller();
    this.isMainHotkeyHeld = false;
    this.interactionState = 'hidden';
    if (this.displayChangeHandler) {
      screen.removeListener('display-metrics-changed', this.displayChangeHandler);
      screen.removeListener('display-removed', this.displayChangeHandler);
      screen.removeListener('display-added', this.displayChangeHandler);
      this.displayChangeHandler = null;
    }
    if (this.win && !this.win.isDestroyed()) {
      this.win.destroy();
    }
    this.win = null;
    this.visible = false;
  }
}

export function resolveRendererPaths(appRootDir: string): {
  preloadPath: string;
  overlayHtmlPath: string;
  settingsHtmlPath: string;
  devServerUrl: string | null;
} {
  const devServerUrl = process.env.VITE_DEV_SERVER_URL?.replace(/\/$/, '') || null;
  return {
    preloadPath: path.join(appRootDir, 'dist-electron', 'preload.cjs'),
    overlayHtmlPath: path.join(appRootDir, 'dist', 'overlay.html'),
    settingsHtmlPath: path.join(appRootDir, 'dist', 'settings.html'),
    devServerUrl,
  };
}
