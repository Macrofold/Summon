// Individual Card Tear-Off Pinning Window Manager (`EXP08a`) on Windows.
// Enforces `≤ 6` simultaneous pinned floating windows, opacity (`30–100%`, `≥ 85%` Reduce Transparency floor),
// `setContentProtection` screen-sharing privacy (`OQ-FLOW-02`), and Win32 `WS_EX_TRANSPARENT` + `60 ms` Alt-hover unlock
// (`OQ-FLOW-01`, avoiding Electron's UIPI `setIgnoreMouseEvents` bug over elevated Administrator apps).

import { BrowserWindow, screen } from 'electron';
import { adaptedCardFrame } from '../shared/geometryAdapter';
import { PinnedCardLocalState, StoredRect } from '../shared/types';
import { WindowsNativeBridge, readNativeWindowHandle } from './win32Native';

export const MAX_PINNED_CARDS = 6;

/**
 * Maps a canvas-relative `card.frame` into absolute screen coordinates inside `workArea`
 * for seamless in-place tear-off pinning (mirroring macOS `PinnedCardWindowController`).
 */
export function canvasFrameToScreenRect(
  cardFrame: StoredRect,
  workArea: StoredRect,
  opts?: {
    minSize?: { width: number; height: number };
    preferredSize?: { width: number; height: number };
  }
): StoredRect {
  const usableSize = {
    width: Math.max(320, Math.round(workArea.width)),
    height: Math.max(240, Math.round(workArea.height)),
  };
  const adapted = adaptedCardFrame(cardFrame, usableSize);
  const minW = Math.max(200, opts?.minSize?.width ?? 220);
  const minH = Math.max(110, opts?.minSize?.height ?? 120);
  const maxW = Math.max(minW, usableSize.width - 16);
  const maxH = Math.max(minH, usableSize.height - 16);
  const targetW = Math.min(Math.max(minW, Math.round(opts?.preferredSize?.width ?? adapted.width)), maxW);
  const targetH = Math.min(Math.max(minH, Math.round(opts?.preferredSize?.height ?? adapted.height)), maxH);

  const rawX = Math.round(workArea.x + adapted.x);
  const rawY = Math.round(workArea.y + adapted.y);
  const minX = Math.round(workArea.x + 8);
  const minY = Math.round(workArea.y + 8);
  const maxX = Math.max(minX, Math.round(workArea.x + workArea.width - targetW - 8));
  const maxY = Math.max(minY, Math.round(workArea.y + workArea.height - targetH - 8));

  return {
    x: Math.min(Math.max(rawX, minX), maxX),
    y: Math.min(Math.max(rawY, minY), maxY),
    width: targetW,
    height: targetH,
  };
}

/**
 * Maps a floating pinned window's absolute screen bounds back into canvas-relative
 * coordinates within `workArea` so unpinning drops the card where the user left it.
 */
export function screenRectToCanvasFrame(screenRect: StoredRect, workArea: StoredRect): StoredRect {
  const usableSize = {
    width: Math.max(320, Math.round(workArea.width)),
    height: Math.max(240, Math.round(workArea.height)),
  };
  const localRect: StoredRect = {
    x: Math.round(screenRect.x - workArea.x),
    y: Math.round(screenRect.y - workArea.y),
    width: Math.round(screenRect.width),
    height: Math.round(screenRect.height),
  };
  return adaptedCardFrame(localRect, usableSize);
}

export function shouldTemporarilyUnlockClickThrough(params: {
  isClickThroughEnabled: boolean;
  altDown: boolean;
  cursorX: number;
  cursorY: number;
  bounds: StoredRect;
}): boolean {
  if (!params.isClickThroughEnabled || !params.altDown) return false;
  return (
    params.cursorX >= params.bounds.x &&
    params.cursorX <= params.bounds.x + params.bounds.width &&
    params.cursorY >= params.bounds.y &&
    params.cursorY <= params.bounds.y + params.bounds.height
  );
}

export function clampEffectivePinOpacity(requested: number, reduceTransparency: boolean): number {
  const clamped = Math.max(0.3, Math.min(1.0, requested));
  return reduceTransparency ? Math.max(0.85, clamped) : clamped;
}

export interface PinnedWindowManagerOptions {
  win32: WindowsNativeBridge;
  preloadPath: string;
  rendererUrl: string | null;
  rendererHtmlPath: string;
  isReduceTransparency: () => boolean;
  onPersistState: (cardId: string, state: PinnedCardLocalState | null) => void;
  onPinnedListChanged?: () => void;
  onBeforeWindowClose?: (cardId: string, win: BrowserWindow) => void;
  onUnpinFrameSync?: (cardId: string, finalScreenRect: StoredRect) => void;
}

export class PinnedWindowManager {
  private readonly opts: PinnedWindowManagerOptions;
  private readonly windowsByCardId = new Map<string, BrowserWindow>();
  private readonly statesByCardId = new Map<string, PinnedCardLocalState>();
  private readonly persistTimersByCardId = new Map<string, ReturnType<typeof setTimeout>>();
  private readonly tempUnlockedCardIds = new Set<string>();
  private altPollTimer: ReturnType<typeof setInterval> | null = null;
  private isDisposing = false;
  private overlayModalActive = false;

  constructor(opts: PinnedWindowManagerOptions) {
    this.opts = opts;
  }

  public getPinnedCardIds(): string[] {
    return [...this.windowsByCardId.keys()];
  }

  public getWindow(cardId: string): BrowserWindow | null {
    const win = this.windowsByCardId.get(cardId);
    return win && !win.isDestroyed() ? win : null;
  }

  public getWindows(): BrowserWindow[] {
    const out: BrowserWindow[] = [];
    for (const win of this.windowsByCardId.values()) {
      if (!win.isDestroyed()) out.push(win);
    }
    return out;
  }

  public getPinnedHwnds(): bigint[] {
    const out: bigint[] = [];
    for (const win of this.windowsByCardId.values()) {
      const h = readNativeWindowHandle(win);
      if (h !== 0n) out.push(h);
    }
    return out;
  }

  public getState(cardId: string): PinnedCardLocalState | undefined {
    return this.statesByCardId.get(cardId);
  }

  public isPinned(cardId: string): boolean {
    const win = this.windowsByCardId.get(cardId);
    return Boolean(win && !win.isDestroyed());
  }

  /**
   * Coordinates pinned window Z-order with the Summon overlay:
   * - Normal state: `'screen-saver'` level 1 so pinned cards stay accessible above the overlay (level 0).
   * - While an overlay Card Editor or modal is open: steps pinned cards down to `'floating'` so they never cover the modal.
   */
  public setOverlayModalActive(active: boolean): void {
    this.overlayModalActive = active;
    for (const win of this.windowsByCardId.values()) {
      if (win.isDestroyed() || !win.isVisible()) continue;
      if (active) {
        win.setAlwaysOnTop(true, 'floating');
      } else {
        win.setAlwaysOnTop(true, 'screen-saver', 1);
        win.moveTop();
      }
    }
  }

  /** Keeps all visible pinned card windows ordered cleanly above the overlay whenever Summon opens (unless a modal is open). */
  public bringPinnedToFront(): void {
    this.setOverlayModalActive(this.overlayModalActive);
  }

  /** Brings an existing pinned card window to the top and focuses it without unpinning it. */
  public focusCard(cardId: string): boolean {
    const win = this.windowsByCardId.get(cardId);
    if (!win || win.isDestroyed()) return false;
    win.setAlwaysOnTop(true, 'screen-saver', 1);
    win.show();
    win.moveTop();
    win.focus();
    return true;
  }

  public pinCard(
    cardId: string,
    initialState?: Partial<PinnedCardLocalState>,
    opts?: { defaultSize?: { width: number; height: number }; minSize?: { width: number; height: number }; preserveClickThrough?: boolean }
  ): { ok: boolean; error?: string } {
    const existing = this.windowsByCardId.get(cardId);
    if (existing && !existing.isDestroyed()) {
      existing.showInactive();
      return { ok: true };
    }
    if (this.windowsByCardId.size >= MAX_PINNED_CARDS) {
      return {
        ok: false,
        error: `You can pin up to ${MAX_PINNED_CARDS} cards at a time. Unpin one first.`,
      };
    }

    const minW = Math.max(200, opts?.minSize?.width ?? 200);
    const minH = Math.max(110, opts?.minSize?.height ?? 110);
    const defaultW = Math.max(minW, opts?.defaultSize?.width ?? 340);
    const defaultH = Math.max(minH, opts?.defaultSize?.height ?? 240);
    const primary = screen.getPrimaryDisplay().workArea;
    const offset = this.windowsByCardId.size * 28;
    const rawFrame: StoredRect = initialState?.frame ?? {
      x: Math.max(primary.x + 24, primary.x + primary.width - (defaultW + 40) - offset),
      y: primary.y + 48 + offset,
      width: defaultW,
      height: defaultH,
    };
    // Clamp restored/new pinned bounds onto a currently connected display work area so disconnected
    // monitors never trap pinned windows off-screen.
    const targetDisplay = screen.getDisplayMatching({
      x: Math.round(rawFrame.x),
      y: Math.round(rawFrame.y),
      width: Math.max(minW, Math.round(rawFrame.width)),
      height: Math.max(minH, Math.round(rawFrame.height)),
    }) ?? screen.getPrimaryDisplay();
    const wa = targetDisplay.workArea;
    const clampedW = Math.min(Math.max(minW, Math.round(rawFrame.width)), Math.max(minW, wa.width - 16));
    const clampedH = Math.min(Math.max(minH, Math.round(rawFrame.height)), Math.max(minH, wa.height - 16));
    const frame: StoredRect = {
      x: Math.min(Math.max(wa.x + 8, Math.round(rawFrame.x)), Math.max(wa.x + 8, wa.x + wa.width - clampedW - 8)),
      y: Math.min(Math.max(wa.y + 8, Math.round(rawFrame.y)), Math.max(wa.y + 8, wa.y + wa.height - clampedH - 8)),
      width: clampedW,
      height: clampedH,
    };

    const state: PinnedCardLocalState = {
      isPinned: true,
      frame,
      opacity: clampEffectivePinOpacity(initialState?.opacity ?? 0.96, false),
      // Reset Click-Through Ghost Lock on fresh manual re-pin (matching macOS); preserve only on launch restore.
      clickThrough: opts?.preserveClickThrough ? Boolean(initialState?.clickThrough) : false,
      hideFromCapture: Boolean(initialState?.hideFromCapture),
    };
    this.statesByCardId.set(cardId, state);

    const win = new BrowserWindow({
      x: Math.round(frame.x),
      y: Math.round(frame.y),
      width: Math.round(frame.width),
      height: Math.round(frame.height),
      minWidth: minW,
      minHeight: minH,
      frame: false,
      transparent: true,
      maximizable: false,
      minimizable: false,
      fullscreenable: false,
      alwaysOnTop: true,
      skipTaskbar: true,
      show: false,
      backgroundColor: '#00000000',
      webPreferences: {
        preload: this.opts.preloadPath,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true,
      },
    });
    win.setAlwaysOnTop(true, 'screen-saver', 1);
    win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
    win.setContentProtection(state.hideFromCapture);
    win.setOpacity(clampEffectivePinOpacity(state.opacity, this.opts.isReduceTransparency()));

    const urlQuery = `?pinnedCardId=${encodeURIComponent(cardId)}`;
    if (this.opts.rendererUrl) {
      void win.loadURL(`${this.opts.rendererUrl}/overlay.html${urlQuery}`);
    } else {
      void win.loadFile(this.opts.rendererHtmlPath, { query: { pinnedCardId: cardId } });
    }

    win.once('ready-to-show', () => {
      if (win.isDestroyed()) return;
      win.showInactive();
      if (state.clickThrough) {
        this.applyClickThroughToWindow(win, true);
      }
    });

    const persistBounds = () => {
      if (win.isDestroyed()) return;
      const b = win.getBounds();
      const cur = this.statesByCardId.get(cardId);
      if (!cur) return;
      cur.frame = { x: b.x, y: b.y, width: b.width, height: b.height };
      this.scheduleDebouncedPersist(cardId);
    };
    win.on('moved', persistBounds);
    win.on('resized', persistBounds);
    win.on('close', () => {
      if (!win.isDestroyed()) {
        this.opts.onBeforeWindowClose?.(cardId, win);
      }
    });
    win.on('closed', () => {
      this.clearPersistTimer(cardId);
      const hadWindow = this.windowsByCardId.delete(cardId);
      const cur = this.statesByCardId.get(cardId);
      this.statesByCardId.delete(cardId);
      this.tempUnlockedCardIds.delete(cardId);
      // Do NOT clear `isPinned` during orderly app shutdown (`dispose()`) so `restorePinsOnLaunch` works!
      if (hadWindow && !this.isDisposing) {
        // OS-initiated close (e.g., Alt+F4 or taskbar close) rather than `unpinCard()`
        if (cur?.frame) {
          this.opts.onUnpinFrameSync?.(cardId, { ...cur.frame });
        }
        this.opts.onPersistState(cardId, cur ? { ...cur, isPinned: false, clickThrough: false } : null);
      }
      this.refreshAltHoverPoller();
      this.opts.onPinnedListChanged?.();
    });

    this.windowsByCardId.set(cardId, win);
    this.opts.onPersistState(cardId, { ...state });
    this.refreshAltHoverPoller();
    this.opts.onPinnedListChanged?.();
    return { ok: true };
  }

  public unpinCard(cardId: string): void {
    this.clearPersistTimer(cardId);
    const win = this.windowsByCardId.get(cardId);
    this.windowsByCardId.delete(cardId);
    this.tempUnlockedCardIds.delete(cardId);
    const cur = this.statesByCardId.get(cardId);
    this.statesByCardId.delete(cardId);
    let finalFrame: StoredRect | null = cur?.frame ? { ...cur.frame } : null;
    if (win && !win.isDestroyed()) {
      const b = win.getBounds();
      finalFrame = { x: b.x, y: b.y, width: b.width, height: b.height };
      this.opts.onBeforeWindowClose?.(cardId, win);
      win.close();
    }
    if (finalFrame) {
      this.opts.onUnpinFrameSync?.(cardId, finalFrame);
    }
    const nextState = cur
      ? { ...cur, frame: finalFrame ?? cur.frame, isPinned: false, clickThrough: false }
      : null;
    this.opts.onPersistState(cardId, nextState);
    this.refreshAltHoverPoller();
    this.opts.onPinnedListChanged?.();
  }

  public unpinAll(): void {
    for (const id of [...this.windowsByCardId.keys()]) {
      this.unpinCard(id);
    }
  }

  public setOpacity(cardId: string, opacity: number): void {
    const state = this.statesByCardId.get(cardId);
    const win = this.windowsByCardId.get(cardId);
    if (!state || !win || win.isDestroyed()) return;
    state.opacity = Math.max(0.3, Math.min(1.0, opacity));
    win.setOpacity(clampEffectivePinOpacity(state.opacity, this.opts.isReduceTransparency()));
    this.scheduleDebouncedPersist(cardId);
  }

  private scheduleDebouncedPersist(cardId: string): void {
    this.clearPersistTimer(cardId);
    const timer = setTimeout(() => {
      this.persistTimersByCardId.delete(cardId);
      const latest = this.statesByCardId.get(cardId);
      if (latest) {
        this.opts.onPersistState(cardId, { ...latest });
      }
    }, 200);
    timer.unref?.();
    this.persistTimersByCardId.set(cardId, timer);
  }

  private clearPersistTimer(cardId: string): void {
    const existing = this.persistTimersByCardId.get(cardId);
    if (existing) {
      clearTimeout(existing);
      this.persistTimersByCardId.delete(cardId);
    }
  }

  public setClickThrough(cardId: string, enabled: boolean): void {
    const state = this.statesByCardId.get(cardId);
    const win = this.windowsByCardId.get(cardId);
    if (!state || !win || win.isDestroyed()) return;
    state.clickThrough = enabled;
    this.tempUnlockedCardIds.delete(cardId);
    this.applyClickThroughToWindow(win, enabled);
    this.opts.onPersistState(cardId, { ...state });
    this.refreshAltHoverPoller();
    this.opts.onPinnedListChanged?.();
  }

  public setHideFromCapture(cardId: string, hidden: boolean): void {
    const state = this.statesByCardId.get(cardId);
    const win = this.windowsByCardId.get(cardId);
    if (!state || !win || win.isDestroyed()) return;
    state.hideFromCapture = hidden;
    win.setContentProtection(hidden);
    this.opts.onPersistState(cardId, { ...state });
  }

  public bringToCenter(cardId: string): void {
    const win = this.windowsByCardId.get(cardId);
    if (!win || win.isDestroyed()) return;
    const area = screen.getPrimaryDisplay().workArea;
    const b = win.getBounds();
    const nextX = Math.round(area.x + (area.width - b.width) / 2);
    const nextY = Math.round(area.y + (area.height - b.height) / 2);
    win.setPosition(nextX, nextY);
    const cur = this.statesByCardId.get(cardId);
    if (cur) {
      cur.frame = { x: nextX, y: nextY, width: b.width, height: b.height };
      this.opts.onPersistState(cardId, { ...cur });
    }
    win.showInactive();
  }

  public refreshOpacityForReduceTransparency(): void {
    const reduceTransparency = this.opts.isReduceTransparency();
    for (const [cardId, win] of this.windowsByCardId.entries()) {
      if (win.isDestroyed()) continue;
      const state = this.statesByCardId.get(cardId);
      if (!state) continue;
      win.setOpacity(clampEffectivePinOpacity(state.opacity, reduceTransparency));
    }
  }

  public dispose(): void {
    this.isDisposing = true;
    for (const [cardId, timer] of this.persistTimersByCardId.entries()) {
      clearTimeout(timer);
      const latest = this.statesByCardId.get(cardId);
      if (latest) {
        this.opts.onPersistState(cardId, { ...latest });
      }
    }
    this.persistTimersByCardId.clear();
    if (this.altPollTimer) {
      clearInterval(this.altPollTimer);
      this.altPollTimer = null;
    }
    const entries = [...this.windowsByCardId.entries()];
    this.windowsByCardId.clear();
    this.statesByCardId.clear();
    for (const [cardId, win] of entries) {
      if (!win.isDestroyed()) {
        this.opts.onBeforeWindowClose?.(cardId, win);
        win.destroy();
      }
    }
  }

  private applyClickThroughToWindow(win: BrowserWindow, enabled: boolean): void {
    const hwnd = readNativeWindowHandle(win);
    if (hwnd !== 0n && this.opts.win32.setWindowClickThrough) {
      this.opts.win32.setWindowClickThrough(hwnd, enabled);
    } else {
      win.setIgnoreMouseEvents(enabled, { forward: true });
    }
  }

  /** Polls `GetCursorPos` + `GetAsyncKeyState(VK_MENU)` every 60 ms ONLY while ≥1 pinned window has Click-Through ON. */
  private refreshAltHoverPoller(): void {
    const hasAnyClickThrough = [...this.statesByCardId.values()].some((s) => s.clickThrough);
    if (!hasAnyClickThrough) {
      if (this.altPollTimer) {
        clearInterval(this.altPollTimer);
        this.altPollTimer = null;
      }
      this.tempUnlockedCardIds.clear();
      return;
    }
    if (this.altPollTimer) return;

    this.altPollTimer = setInterval(() => {
      const altState = this.opts.win32.getCursorAndAltState?.() ?? { x: 0, y: 0, altDown: false };
      // Electron's `win.getBounds()` is in DIPs, whereas Win32 `GetCursorPos` is in physical pixels;
      // use Electron's DPI-aware `screen.getCursorScreenPoint()` so HiDPI displays hit-test accurately.
      const cursorDip = screen.getCursorScreenPoint();
      for (const [cardId, pin] of this.statesByCardId.entries()) {
        if (!pin.clickThrough) continue;
        const win = this.windowsByCardId.get(cardId);
        if (!win || win.isDestroyed()) continue;
        const bounds = win.getBounds();
        const shouldUnlock = shouldTemporarilyUnlockClickThrough({
          isClickThroughEnabled: true,
          altDown: altState.altDown,
          cursorX: cursorDip.x,
          cursorY: cursorDip.y,
          bounds,
        });
        const currentlyUnlocked = this.tempUnlockedCardIds.has(cardId);
        if (shouldUnlock && !currentlyUnlocked) {
          this.tempUnlockedCardIds.add(cardId);
          this.applyClickThroughToWindow(win, false);
        } else if (!shouldUnlock && currentlyUnlocked) {
          this.tempUnlockedCardIds.delete(cardId);
          this.applyClickThroughToWindow(win, true);
        }
      }
    }, 60);
    this.altPollTimer.unref?.();
  }
}
