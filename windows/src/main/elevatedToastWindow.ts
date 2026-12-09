// Non-activating click-through UIPI Administrator fallback toast window (2,500 ms bottom-center pill).

import { BrowserWindow, screen } from 'electron';
import { StoredRect } from '../shared/types';

export class ElevatedToastWindow {
  private win: BrowserWindow | null = null;
  private hideTimer: ReturnType<typeof setTimeout> | null = null;

  public show(workArea?: StoredRect): void {
    const area = workArea ?? screen.getDisplayNearestPoint(screen.getCursorScreenPoint()).workArea;
    const width = 340;
    const height = 64;
    const x = Math.round(area.x + (area.width - width) / 2);
    const y = Math.round(area.y + area.height - height - 48);

    if (!this.win || this.win.isDestroyed()) {
      this.win = new BrowserWindow({
        width,
        height,
        x,
        y,
        frame: false,
        transparent: true,
        resizable: false,
        movable: false,
        minimizable: false,
        maximizable: false,
        fullscreenable: false,
        focusable: false,
        skipTaskbar: true,
        alwaysOnTop: true,
        hasShadow: false,
        show: false,
        backgroundColor: '#00000000',
        webPreferences: {
          contextIsolation: true,
          nodeIntegration: false,
          sandbox: true,
        },
      });
      this.win.setAlwaysOnTop(true, 'screen-saver');
      this.win.setIgnoreMouseEvents(true);

      const html = `<!doctype html>
<html>
<head><meta charset="utf-8"><style>
  html, body { margin: 0; padding: 0; background: transparent; overflow: hidden; font-family: 'Segoe UI Variable', 'Segoe UI', system-ui, sans-serif; }
  .pill {
    display: flex; flex-direction: column; justify-content: center; align-items: center;
    height: 54px; margin: 4px 8px; padding: 0 18px; border-radius: 14px;
    background: rgba(24, 26, 33, 0.92); color: #F4F5F8;
    border: 1px solid rgba(255,255,255,0.14);
    box-shadow: 0 8px 24px rgba(0,0,0,0.38);
  }
  .title { font-size: 13px; font-weight: 600; line-height: 1.25; }
  .sub { font-size: 11px; color: rgba(215, 220, 232, 0.82); margin-top: 2px; }
</style></head>
<body>
  <div class="pill">
    <div class="title">Copied — press Ctrl+V to paste</div>
    <div class="sub">Target window is running as Administrator</div>
  </div>
</body>
</html>`;
      this.win.once('ready-to-show', () => {
        if (this.win && !this.win.isDestroyed()) {
          this.win.showInactive();
        }
      });
      void this.win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(html)}`);
    } else {
      this.win.setBounds({ x, y, width, height }, false);
      this.win.showInactive();
    }

    if (this.hideTimer) {
      clearTimeout(this.hideTimer);
    }
    this.hideTimer = setTimeout(() => {
      if (this.win && !this.win.isDestroyed()) {
        this.win.hide();
      }
      this.hideTimer = null;
    }, 2500);
  }

  public destroy(): void {
    if (this.hideTimer) {
      clearTimeout(this.hideTimer);
      this.hideTimer = null;
    }
    if (this.win && !this.win.isDestroyed()) {
      this.win.destroy();
    }
    this.win = null;
  }
}
