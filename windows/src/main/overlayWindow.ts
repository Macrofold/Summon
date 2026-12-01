// Pre-warmed transparent frameless topmost Overlay BrowserWindow with multi-DPI display tracking,
// previous-HWND capture, 300 ms blur grace period & deliberate app-switch dismissal.

import path from 'node:path';
import { BrowserWindow, screen } from 'electron';
import { IPC_CHANNELS } from '../shared/ipcContract';
import { BackdropBlurStyle, StoredRect } from '../shared/types';
import { BackdropBlurService } from './backdropBlurService';
import { WindowsNativeBridge } from './win32Native';

const BLUR_GRACE_MS = 300;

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
  onShown?: () => void;
  onHidden?: () => void;
}

export class OverlayWindowController {
  private readonly opts: OverlayWindowOptions;
  private win: BrowserWindow | null = null;
  private visible = false;
  private previousHwnd = 0n;
  private invocationToken = 0;
  private lastShownAt = 0;
  private lastScaleFactor = 1;
  private lastWorkArea: StoredRect = { x: 0, y: 0, width: 1280, height: 800 };
  private auxiliaryModalCount = 0;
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
      if (!this.visible) return;
      if (this.auxiliaryModalCount > 0) return;
      if (performance.now() - this.lastShownAt < BLUR_GRACE_MS) return;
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
    if (!this.win || this.win.isDestroyed()) return 0n;
    try {
      const buf = this.win.getNativeWindowHandle();
      if (buf.byteLength >= 8) return buf.readBigUInt64LE(0);
      if (buf.byteLength >= 4) return BigInt(buf.readUInt32LE(0));
    } catch {
      // Ignore on unsupported platforms
    }
    return 0n;
  }

  public setShowInTaskbar(show: boolean): void {
    const win = this.getWindow();
    if (!win) return;
    win.setSkipTaskbar(!show);
  }

  public setAuxiliaryModalOpen(open: boolean): void {
    this.auxiliaryModalCount = Math.max(0, this.auxiliaryModalCount + (open ? 1 : -1));
  }

  public toggle(ownHwnds: ReadonlySet<bigint>): void {
    if (this.isVisible()) {
      this.hide({ restoreFocus: true, fastFade: false });
    } else {
      this.show(ownHwnds);
    }
  }

  public show(ownHwnds: ReadonlySet<bigint>): void {
    const win = this.prewarm();

    // Step 1: Capture previous foreground HWND BEFORE showing overlay
    const fg = this.opts.win32.getForegroundWindow();
    if (fg !== 0n && !ownHwnds.has(fg)) {
      this.previousHwnd = fg;
    }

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
      });

      // Step 5: Present topmost without stealing virtual desktops
      win.setAlwaysOnTop(true, 'screen-saver');
      win.show();
      win.focus();
      this.opts.onShown?.();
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
    const win = this.getWindow();
    if (!win || !this.visible) return;
    this.visible = false;
    this.opts.onHidden?.();
    win.webContents.send(IPC_CHANNELS.OVERLAY_HIDDEN);
    win.hide();

    if (opts.restoreFocus && this.previousHwnd !== 0n) {
      const own = this.opts.getOwnHwnds ? this.opts.getOwnHwnds() : new Set<bigint>([this.getNativeHwnd()]);
      this.opts.win32.restoreForegroundWindow(this.previousHwnd, own);
    }
  }

  public destroy(): void {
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
