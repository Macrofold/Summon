// Dedicated Settings BrowserWindow subscribing to Main WorkspaceController deltas.

import { BrowserWindow, nativeTheme } from 'electron';
import { IPC_CHANNELS } from '../shared/ipcContract';
import { readNativeWindowHandle } from './win32Native';

export interface SettingsWindowOptions {
  preloadPath: string;
  rendererUrl: string | null;
  rendererHtmlPath: string;
  onVisibilityChanged?: (open: boolean) => void;
}

export class SettingsWindowController {
  private readonly opts: SettingsWindowOptions;
  private win: BrowserWindow | null = null;
  private reportedVisible = false;
  private aboveOverlay = false;
  private pendingInitialTab: string | null = null;

  constructor(opts: SettingsWindowOptions) {
    this.opts = opts;
  }

  private setReportedVisible(next: boolean): void {
    if (this.reportedVisible === next) return;
    this.reportedVisible = next;
    this.opts.onVisibilityChanged?.(next);
  }

  /**
   * Keeps Settings floating above both the `'screen-saver'` Overlay (0) and Pinned Cards (1)
   * whenever the overlay is open, then returns to a normal non-topmost desktop window once Summon hides.
   */
  public setAboveOverlay(above: boolean): void {
    this.aboveOverlay = above;
    if (!this.win || this.win.isDestroyed()) return;
    if (above) {
      this.win.setAlwaysOnTop(true, 'screen-saver', 2);
      if (this.win.isVisible()) {
        this.win.moveTop();
      }
    } else {
      this.win.setAlwaysOnTop(false);
    }
  }

  public open(initialTab?: string): BrowserWindow {
    if (initialTab) {
      this.pendingInitialTab = initialTab;
    }
    if (this.win && !this.win.isDestroyed()) {
      // Arm auxiliary modal guard BEFORE showing so Windows WM_KILLFOCUS on Overlay never dismisses the overlay
      this.setReportedVisible(true);
      if (this.aboveOverlay) {
        this.win.setAlwaysOnTop(true, 'screen-saver', 2);
      } else {
        this.win.setAlwaysOnTop(false);
      }
      this.win.show();
      this.win.focus();
      if (initialTab) {
        this.win.webContents.send(IPC_CHANNELS.SETTINGS_SELECT_TAB, initialTab);
      }
      return this.win;
    }

    this.win = new BrowserWindow({
      width: 860,
      height: 720,
      minWidth: 720,
      minHeight: 580,
      title: 'Summon Settings',
      autoHideMenuBar: true,
      backgroundColor: nativeTheme.shouldUseDarkColors ? '#17181C' : '#F4F3EF',
      show: false,
      webPreferences: {
        preload: this.opts.preloadPath,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true,
      },
    });
    if (this.aboveOverlay) {
      this.win.setAlwaysOnTop(true, 'screen-saver', 2);
    }

    this.win.once('ready-to-show', () => {
      this.setReportedVisible(true);
      if (this.win && !this.win.isDestroyed() && this.aboveOverlay) {
        this.win.setAlwaysOnTop(true, 'screen-saver', 2);
      }
      this.win?.show();
      this.win?.focus();
      const targetTab = this.pendingInitialTab;
      this.pendingInitialTab = null;
      if (targetTab && this.win && !this.win.isDestroyed()) {
        this.win.webContents.send(IPC_CHANNELS.SETTINGS_SELECT_TAB, targetTab);
      }
    });

    this.win.on('show', () => this.setReportedVisible(true));
    this.win.on('hide', () => this.setReportedVisible(false));
    this.win.on('closed', () => {
      this.setReportedVisible(false);
      this.win = null;
    });

    const querySuffix = initialTab ? `?tab=${encodeURIComponent(initialTab)}` : '';
    if (this.opts.rendererUrl) {
      void this.win.loadURL(`${this.opts.rendererUrl}/settings.html${querySuffix}`);
    } else if (initialTab) {
      void this.win.loadFile(this.opts.rendererHtmlPath, { query: { tab: initialTab } });
    } else {
      void this.win.loadFile(this.opts.rendererHtmlPath);
    }

    return this.win;
  }

  public getWindow(): BrowserWindow | null {
    return this.win && !this.win.isDestroyed() ? this.win : null;
  }

  public getNativeHwnd(): bigint {
    return readNativeWindowHandle(this.win);
  }

  public destroy(): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.destroy();
    }
    this.win = null;
  }
}
