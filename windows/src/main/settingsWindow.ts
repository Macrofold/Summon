// Dedicated Settings BrowserWindow subscribing to Main WorkspaceController deltas.

import { BrowserWindow } from 'electron';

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

  constructor(opts: SettingsWindowOptions) {
    this.opts = opts;
  }

  private setReportedVisible(next: boolean): void {
    if (this.reportedVisible === next) return;
    this.reportedVisible = next;
    this.opts.onVisibilityChanged?.(next);
  }

  public open(): BrowserWindow {
    if (this.win && !this.win.isDestroyed()) {
      this.win.show();
      this.win.focus();
      return this.win;
    }

    this.win = new BrowserWindow({
      width: 820,
      height: 620,
      minWidth: 680,
      minHeight: 500,
      title: 'Summon Settings',
      autoHideMenuBar: true,
      backgroundColor: '#17181C',
      show: false,
      webPreferences: {
        preload: this.opts.preloadPath,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true,
      },
    });

    this.win.once('ready-to-show', () => {
      this.win?.show();
      this.win?.focus();
    });

    this.win.on('show', () => this.setReportedVisible(true));
    this.win.on('hide', () => this.setReportedVisible(false));
    this.win.on('closed', () => {
      this.setReportedVisible(false);
      this.win = null;
    });

    if (this.opts.rendererUrl) {
      void this.win.loadURL(`${this.opts.rendererUrl}/settings.html`);
    } else {
      void this.win.loadFile(this.opts.rendererHtmlPath);
    }

    return this.win;
  }

  public getWindow(): BrowserWindow | null {
    return this.win && !this.win.isDestroyed() ? this.win : null;
  }

  public getNativeHwnd(): bigint {
    if (!this.win || this.win.isDestroyed()) return 0n;
    try {
      const buf = this.win.getNativeWindowHandle();
      if (buf.byteLength >= 8) return buf.readBigUInt64LE(0);
      if (buf.byteLength >= 4) return BigInt(buf.readUInt32LE(0));
    } catch {
      // Ignore
    }
    return 0n;
  }

  public destroy(): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.destroy();
    }
    this.win = null;
  }
}
