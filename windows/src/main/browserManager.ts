// Embedded Browser Card manager powered by Electron `WebContentsView` (`persist:summon-browser`).
// Supports 3-state lifecycle (Closed/Expanded/Minimized), OAuth linked popups vs target=_blank,
// 50 ms-bounded capturePage occlusion swap, native Menu.popup() `•••` controls, Find, Zoom,
// Mobile 390 px mode, Screenshot, Print, History, Clear Browsing Data, and Open in System Browser.

import {
  BrowserWindow,
  Menu,
  MenuItemConstructorOptions,
  WebContentsView,
  clipboard,
  session,
  shell,
} from 'electron';
import {
  BrowserHistoryEntry,
  BrowserMenuActionEvent,
  BrowserStateEvent,
  BrowserToastEvent,
} from '../shared/ipcContract';
import { StoredRect, clampNumber } from '../shared/types';

export const BROWSER_PARTITION = 'persist:summon-browser';
const MOBILE_USER_AGENT =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1';
const OCCLUSION_CAPTURE_TIMEOUT_MS = 50;

const OAUTH_HOST_PATTERNS = [
  'accounts.google.com',
  'appleid.apple.com',
  'github.com/login/oauth',
  'login.microsoftonline.com',
  'login.live.com',
  'auth0.com',
  'okta.com',
];

const OAUTH_PATH_PATTERNS = ['/oauth', '/authorize', '/signin', '/sso'];

/**
 * Pure URL/search smart resolver matching macOS `BrowserSessionManager`:
 * - explicit `http://` / `https://` -> unchanged
 * - `localhost` / `127.0.0.1` / `[::1]` / `*.local` -> `http://...`
 * - bare domain with dot (`github.com/foo`) -> `https://...`
 * - plain search text -> Google search query
 */
export function resolveBrowserNavigationInput(rawInput: string): string {
  const trimmed = rawInput.trim();
  if (!trimmed) return 'https://google.com';

  if (/^https?:\/\//i.test(trimmed)) {
    return trimmed;
  }

  // Reject dangerous non-http schemes (`javascript:`, `file:`, `vbscript:`)
  if (/^[a-z][a-z0-9+.-]*:/i.test(trimmed) && !/^localhost:\d+/i.test(trimmed) && !/^\d+\.\d+\.\d+\.\d+:\d+/.test(trimmed)) {
    return `https://www.google.com/search?q=${encodeURIComponent(trimmed)}`;
  }

  const hasWhitespace = /\s/.test(trimmed);
  if (!hasWhitespace) {
    if (
      /^localhost(:\d+)?(\/|$)/i.test(trimmed) ||
      /^127\.0\.0\.1(:\d+)?(\/|$)/.test(trimmed) ||
      /^\[::1\](:\d+)?(\/|$)/.test(trimmed) ||
      /^[a-z0-9-]+\.local(:\d+)?(\/|$)/i.test(trimmed) ||
      /^\d{1,3}(\.\d{1,3}){3}(:\d+)?(\/|$)/.test(trimmed)
    ) {
      return `http://${trimmed}`;
    }
    if (/^[a-z0-9-]+(\.[a-z0-9-]+)+(:\d+)?(\/|$)/i.test(trimmed)) {
      return `https://${trimmed}`;
    }
  }

  return `https://www.google.com/search?q=${encodeURIComponent(trimmed)}`;
}

export function isOAuthOrPopupRequest(details: {
  url: string;
  disposition?: string;
  features?: string;
}): boolean {
  const trimmed = details.url.trim();
  const lowerUrl = trimmed.toLowerCase();
  // Strictly allow only HTTP(S) or about:blank popups — never file:// or javascript:.
  if (!/^https?:\/\//i.test(trimmed) && lowerUrl !== 'about:blank') {
    return false;
  }
  if (OAUTH_HOST_PATTERNS.some((p) => lowerUrl.includes(p))) {
    return true;
  }
  if (OAUTH_PATH_PATTERNS.some((p) => lowerUrl.includes(p))) {
    return true;
  }
  if (details.disposition === 'new-window' && Boolean(details.features && details.features.trim().length > 0)) {
    return true;
  }
  return false;
}

export interface BrowserManagerCallbacks {
  getOverlayWindow: () => BrowserWindow | null;
  getPinnedWindowForCard?: (cardId: string) => BrowserWindow | null;
  isCardInActiveProfile?: (cardId: string) => boolean;
  setAuxiliaryModalOpen: (open: boolean) => void;
  onStateChanged: (state: BrowserStateEvent) => void;
  onToast: (event: BrowserToastEvent) => void;
  onMenuAction: (event: BrowserMenuActionEvent) => void;
}

interface ManagedBrowserSession {
  cardId: string;
  view: WebContentsView;
  hostMode: 'overlay' | 'pinned';
  attachedWindow: BrowserWindow | null;
  isExpanded: boolean;
  isAttached: boolean;
  viewportRect: StoredRect;
  lastRequestedInitialUrl: string;
  url: string;
  title: string;
  isLoading: boolean;
  progress: number;
  zoomFactor: number;
  isMobileMode: boolean;
  defaultUserAgent: string;
  findMatchCount: number;
  findActiveOrdinal: number;
  activePopups: Set<BrowserWindow>;
}

export class BrowserManager {
  private readonly callbacks: BrowserManagerCallbacks;
  private readonly sessions = new Map<string, ManagedBrowserSession>();
  private occluded = false;
  private occlusionSeq = 0;

  constructor(callbacks: BrowserManagerCallbacks) {
    this.callbacks = callbacks;
  }

  public getAllStates(): BrowserStateEvent[] {
    return [...this.sessions.values()].map((s) => this.buildState(s));
  }

  private getOrCreateSession(cardId: string, resolvedUrl: string, viewportRect: StoredRect, hostMode: 'overlay' | 'pinned'): ManagedBrowserSession {
    let managed = this.sessions.get(cardId);
    if (!managed) {
      const view = new WebContentsView({
        webPreferences: {
          partition: BROWSER_PARTITION,
          contextIsolation: true,
          nodeIntegration: false,
          sandbox: true,
        },
      });
      const defaultUA = view.webContents.getUserAgent();

      managed = {
        cardId,
        view,
        hostMode,
        attachedWindow: null,
        isExpanded: hostMode === 'overlay',
        isAttached: false,
        viewportRect: { ...viewportRect },
        lastRequestedInitialUrl: resolvedUrl,
        url: resolvedUrl,
        title: resolvedUrl,
        isLoading: true,
        progress: 0.15,
        zoomFactor: 1.0,
        isMobileMode: false,
        defaultUserAgent: defaultUA,
        findMatchCount: 0,
        findActiveOrdinal: 0,
        activePopups: new Set(),
      };
      this.wireWebContentsEvents(managed);
      this.sessions.set(cardId, managed);
      void view.webContents.loadURL(resolvedUrl).catch(() => {
        // Navigation errors surface cleanly via did-fail-load
      });
      return managed;
    }

    managed.viewportRect = { ...viewportRect };
    if (resolvedUrl && resolvedUrl !== managed.lastRequestedInitialUrl) {
      managed.lastRequestedInitialUrl = resolvedUrl;
      managed.url = resolvedUrl;
      managed.isLoading = true;
      managed.progress = 0.2;
      if (!managed.view.webContents.isDestroyed()) {
        void managed.view.webContents.loadURL(resolvedUrl).catch(() => {
          // Handled via did-fail-load
        });
      }
    }
    return managed;
  }

  public expand(cardId: string, initialUrl: string, viewportRect: StoredRect): BrowserStateEvent {
    const resolvedUrl = resolveBrowserNavigationInput(initialUrl);
    const managed = this.getOrCreateSession(cardId, resolvedUrl, viewportRect, 'overlay');
    managed.isExpanded = true;

    // If the browser card is currently hosted in a tear-off Pinned window, keep it attached there!
    if (managed.hostMode === 'overlay' && !this.occluded) {
      this.attachViewToWindow(managed, this.callbacks.getOverlayWindow());
    }

    const state = this.buildState(managed);
    this.callbacks.onStateChanged(state);
    return state;
  }

  /** Promotes an expanded overlay Browser's native `WebContentsView` to the front when clicked among 2+ browsers. */
  public bringToFront(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.hostMode !== 'overlay' || !managed.isExpanded || this.occluded) return;
    this.attachViewToWindow(managed, this.callbacks.getOverlayWindow());
  }

  /** Attaches (or hands off seamlessly without reload!) a Browser card's `WebContentsView` to its tear-off Pinned window. */
  public attachToPinnedWindow(
    cardId: string,
    pinnedWin: BrowserWindow,
    initialUrl: string,
    viewportRect: StoredRect
  ): BrowserStateEvent {
    const resolvedUrl = resolveBrowserNavigationInput(initialUrl);
    const managed = this.getOrCreateSession(cardId, resolvedUrl, viewportRect, 'pinned');
    managed.hostMode = 'pinned';
    this.attachViewToWindow(managed, pinnedWin);
    const state = this.buildState(managed);
    this.callbacks.onStateChanged(state);
    return state;
  }

  /** Detaches a Browser card's `WebContentsView` from its Pinned window before close, preserving warm session in RAM. */
  public detachFromPinnedWindow(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.hostMode !== 'pinned') return;
    this.detachView(managed);
    managed.hostMode = 'overlay';
    if (managed.isExpanded && !this.occluded && this.isCardVisibleInActiveProfile(managed.cardId)) {
      this.attachViewToWindow(managed, this.callbacks.getOverlayWindow());
    }
    this.callbacks.onStateChanged(this.buildState(managed));
  }

  public updateBounds(cardId: string, viewportRect: StoredRect, hostMode: 'overlay' | 'pinned' = 'overlay'): void {
    const managed = this.sessions.get(cardId);
    if (!managed) return;
    if (managed.hostMode !== hostMode) return;
    managed.viewportRect = { ...viewportRect };
    if (managed.hostMode === 'pinned') {
      if (managed.isAttached) {
        this.applyBounds(managed);
      }
      return;
    }
    if (managed.isExpanded && managed.isAttached && !this.occluded) {
      this.applyBounds(managed);
    }
  }

  public minimize(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed) return;
    managed.isExpanded = false;
    if (managed.hostMode === 'overlay') {
      this.detachView(managed);
    }
    this.callbacks.onStateChanged(this.buildState(managed));
  }

  public close(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed) return;
    managed.isExpanded = false;
    this.detachView(managed);
    this.sessions.delete(cardId);

    const popups = [...managed.activePopups];
    managed.activePopups.clear();
    for (const popup of popups) {
      this.callbacks.setAuxiliaryModalOpen(false);
      if (!popup.isDestroyed()) {
        try {
          popup.destroy();
        } catch {
          // Ignore already destroyed popup
        }
      }
    }
    try {
      const wc = managed.view.webContents;
      if (!wc.isDestroyed()) {
        wc.removeAllListeners();
        // Bypass page `beforeunload` prompts so closed cards never leak zombie Chromium renderers.
        wc.on('will-prevent-unload', (e) => e.preventDefault());
        wc.close({ waitForBeforeUnload: false });
      }
    } catch {
      // Ignore already destroyed webContents
    }
    this.callbacks.onStateChanged({
      cardId,
      isAlive: false,
      isExpanded: false,
      url: managed.url,
      title: '',
      isLoading: false,
      progress: 0,
      canGoBack: false,
      canGoForward: false,
      zoomFactor: 1,
      isMobileMode: false,
      history: [],
      findMatchCount: 0,
      findActiveOrdinal: 0,
    });
  }

  public closeAll(): void {
    for (const cardId of [...this.sessions.keys()]) {
      this.close(cardId);
    }
  }

  /** Detaches overlay-hosted views temporarily while the overlay is hidden (keeps pinned & warm pages live). */
  public onOverlayHidden(): void {
    for (const managed of this.sessions.values()) {
      if (managed.hostMode === 'overlay' && managed.isAttached) {
        this.detachView(managed);
      }
    }
  }

  /** Re-attaches any overlay-hosted expanded Browser card views belonging to the active profile when the overlay re-opens. */
  public onOverlayShown(): void {
    this.syncActiveProfileViews();
  }

  /**
   * Keeps native `WebContentsView` attachment synchronized with the active profile:
   * detaches overlay-hosted browsers from inactive profiles (leaving pages warm in RAM) and re-attaches
   * overlay-hosted browsers belonging to the newly active profile (never touching pinned Browser windows!).
   */
  public syncActiveProfileViews(): void {
    const overlay = this.callbacks.getOverlayWindow();
    const overlayShowing = Boolean(overlay && !overlay.isDestroyed() && overlay.isVisible());
    for (const managed of this.sessions.values()) {
      if (managed.hostMode === 'pinned') continue;
      const inActive = this.isCardVisibleInActiveProfile(managed.cardId);
      if (!inActive) {
        if (managed.isAttached) {
          this.detachView(managed);
        }
      } else if (managed.isExpanded && !managed.isAttached && !this.occluded && overlayShowing) {
        this.attachViewToWindow(managed, overlay);
      }
    }
  }

  private isCardVisibleInActiveProfile(cardId: string): boolean {
    return this.callbacks.isCardInActiveProfile ? this.callbacks.isCardInActiveProfile(cardId) : true;
  }

  /**
   * Native z-order protection: when any overlay modal opens above overlay-hosted expanded Browser cards,
   * captures `50 ms`-bounded snapshots in parallel and detaches overlay-hosted child views (never touching pinned browsers!).
   */
  public async setOccluded(occluded: boolean): Promise<Record<string, string | null>> {
    const seq = ++this.occlusionSeq;
    this.occluded = occluded;
    const snapshots: Record<string, string | null> = {};

    if (occluded) {
      const expanded = [...this.sessions.values()].filter(
        (s) => s.hostMode === 'overlay' && s.isExpanded && s.isAttached
      );
      const captured = await Promise.all(
        expanded.map(async (managed) => ({
          managed,
          dataUrl: await this.captureSnapshotBounded(managed, OCCLUSION_CAPTURE_TIMEOUT_MS),
        }))
      );
      if (this.occlusionSeq !== seq || !this.occluded) {
        return {};
      }
      for (const { managed, dataUrl } of captured) {
        snapshots[managed.cardId] = dataUrl;
        if (managed.hostMode === 'overlay' && managed.isExpanded) {
          this.detachView(managed);
        }
      }
      return snapshots;
    }

    const overlay = this.callbacks.getOverlayWindow();
    for (const managed of this.sessions.values()) {
      if (
        managed.hostMode === 'overlay' &&
        managed.isExpanded &&
        !managed.isAttached &&
        this.isCardVisibleInActiveProfile(managed.cardId)
      ) {
        this.attachViewToWindow(managed, overlay);
      }
    }
    return snapshots;
  }

  public navigate(cardId: string, rawInput: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    const url = resolveBrowserNavigationInput(rawInput);
    managed.url = url;
    managed.isLoading = true;
    managed.progress = 0.2;
    this.callbacks.onStateChanged(this.buildState(managed));
    void managed.view.webContents.loadURL(url).catch(() => {
      // Handled via did-fail-load
    });
  }

  public navAction(cardId: string, action: 'back' | 'forward' | 'reload' | 'stop'): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    const wc = managed.view.webContents;
    if (action === 'back' && wc.navigationHistory.canGoBack()) {
      wc.navigationHistory.goBack();
    } else if (action === 'forward' && wc.navigationHistory.canGoForward()) {
      wc.navigationHistory.goForward();
    } else if (action === 'reload') {
      wc.reload();
    } else if (action === 'stop') {
      wc.stop();
    }
  }

  public find(cardId: string, query: string, opts?: { forward?: boolean; findNext?: boolean }): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    const trimmed = query.trim();
    if (!trimmed) {
      this.stopFind(cardId);
      return;
    }
    managed.view.webContents.findInPage(trimmed, {
      forward: opts?.forward ?? true,
      findNext: opts?.findNext ?? false,
    });
  }

  public stopFind(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    managed.view.webContents.stopFindInPage('clearSelection');
    managed.findMatchCount = 0;
    managed.findActiveOrdinal = 0;
    this.callbacks.onStateChanged(this.buildState(managed));
  }

  public setZoom(cardId: string, zoomFactor: number): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    const clamped = Math.round(clampNumber(zoomFactor, 0.5, 2.5) * 100) / 100;
    managed.zoomFactor = clamped;
    managed.view.webContents.setZoomFactor(clamped);
    this.callbacks.onStateChanged(this.buildState(managed));
  }

  public setMobileMode(cardId: string, mobile: boolean): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    if (managed.isMobileMode === mobile) return;
    managed.isMobileMode = mobile;
    managed.view.webContents.setUserAgent(mobile ? MOBILE_USER_AGENT : managed.defaultUserAgent);
    if (managed.isExpanded && managed.isAttached && !this.occluded) {
      this.applyBounds(managed);
    }
    managed.view.webContents.reload();
    this.callbacks.onStateChanged(this.buildState(managed));
  }

  public printPage(cardId: string): void {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return;
    const wc = managed.view.webContents;
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      this.callbacks.setAuxiliaryModalOpen(false);
    };
    this.callbacks.setAuxiliaryModalOpen(true);
    wc.once('destroyed', finish);
    try {
      wc.print({ silent: false, printBackground: true }, () => {
        wc.removeListener('destroyed', finish);
        finish();
      });
    } catch {
      wc.removeListener('destroyed', finish);
      finish();
    }
  }

  public async copyScreenshot(cardId: string): Promise<{ ok: boolean }> {
    const managed = this.sessions.get(cardId);
    if (!managed || managed.view.webContents.isDestroyed()) return { ok: false };
    try {
      const img = await managed.view.webContents.capturePage();
      if (img.isEmpty()) return { ok: false };
      clipboard.writeImage(img);
      this.callbacks.onToast({ cardId, message: 'Page screenshot copied to clipboard' });
      return { ok: true };
    } catch {
      return { ok: false };
    }
  }

  public async clearBrowsingData(): Promise<void> {
    const ses = session.fromPartition(BROWSER_PARTITION);
    await ses.clearStorageData();
    await ses.clearCache();
    const first = this.sessions.values().next().value as ManagedBrowserSession | undefined;
    if (first) {
      this.callbacks.onToast({ cardId: first.cardId, message: 'Browsing data cleared' });
    }
  }

  public async openExternal(rawUrl: string): Promise<void> {
    const url = resolveBrowserNavigationInput(rawUrl);
    if (!/^https?:\/\//i.test(url)) return;
    await shell.openExternal(url);
  }

  /**
   * Native `Menu.popup()` for the Browser card `•••` button so it renders cleanly ABOVE `WebContentsView`.
   */
  public popupSettingsMenu(cardId: string, anchor: { x: number; y: number }): void {
    const managed = this.sessions.get(cardId);
    const hostWin =
      (managed?.attachedWindow && !managed.attachedWindow.isDestroyed() ? managed.attachedWindow : null) ??
      this.callbacks.getOverlayWindow();
    if (!managed || !hostWin || hostWin.isDestroyed()) return;

    const zoomPercent = Math.round(managed.zoomFactor * 100);
    const template: MenuItemConstructorOptions[] = [
      {
        label: `Zoom: ${zoomPercent}%`,
        submenu: [
          { label: 'Zoom Out (−10%)', click: () => this.setZoom(cardId, managed.zoomFactor - 0.1) },
          { label: 'Reset to 100%', click: () => this.setZoom(cardId, 1.0) },
          { label: 'Zoom In (+10%)', click: () => this.setZoom(cardId, managed.zoomFactor + 0.1) },
        ],
      },
      {
        label: 'Mobile Mode (390 px)',
        type: 'checkbox',
        checked: managed.isMobileMode,
        click: () => this.setMobileMode(cardId, !managed.isMobileMode),
      },
      { type: 'separator' },
      {
        label: 'Find in Page…',
        click: () => this.callbacks.onMenuAction({ cardId, action: 'toggleFind' }),
      },
      {
        label: 'Copy Page Screenshot',
        click: () => {
          void this.copyScreenshot(cardId);
        },
      },
      {
        label: 'Print Page…',
        click: () => this.printPage(cardId),
      },
      {
        label: 'Navigation History…',
        click: () => this.callbacks.onMenuAction({ cardId, action: 'toggleHistory' }),
      },
      {
        label: 'Open in Default Browser',
        click: () => {
          void this.openExternal(managed.url);
        },
      },
      { type: 'separator' },
      {
        label: 'Clear Browsing Data…',
        click: () => this.callbacks.onMenuAction({ cardId, action: 'requestClearData' }),
      },
    ];

    const menu = Menu.buildFromTemplate(template);
    this.callbacks.setAuxiliaryModalOpen(true);
    menu.popup({
      window: hostWin,
      x: Math.round(anchor.x),
      y: Math.round(anchor.y),
      callback: () => {
        this.callbacks.setAuxiliaryModalOpen(false);
      },
    });
  }

  private wireWebContentsEvents(managed: ManagedBrowserSession): void {
    const wc = managed.view.webContents;
    const isCurrentSession = () => this.sessions.get(managed.cardId) === managed;

    // OAuth / SSO popups spawn a linked 520x680 parented BrowserWindow; standard target="_blank" stays inside the card
    wc.setWindowOpenHandler((details) => {
      if (!isCurrentSession()) return { action: 'deny' };
      if (isOAuthOrPopupRequest(details)) {
        const hostWin =
          (managed.attachedWindow && !managed.attachedWindow.isDestroyed() ? managed.attachedWindow : null) ??
          this.callbacks.getOverlayWindow();
        return {
          action: 'allow',
          overrideBrowserWindowOptions: {
            width: 520,
            height: 680,
            parent: hostWin ?? undefined,
            alwaysOnTop: true,
            autoHideMenuBar: true,
            title: 'Sign In — Summon',
            webPreferences: {
              partition: BROWSER_PARTITION,
              contextIsolation: true,
              nodeIntegration: false,
              sandbox: true,
            },
          },
        };
      }
      if (/^https?:\/\//i.test(details.url)) {
        void wc.loadURL(details.url).catch(() => {
          // Ignore navigation abort
        });
      }
      return { action: 'deny' };
    });

    wc.on('did-create-window', (childWindow) => {
      if (!isCurrentSession()) {
        if (!childWindow.isDestroyed()) childWindow.destroy();
        return;
      }
      managed.activePopups.add(childWindow);
      this.callbacks.setAuxiliaryModalOpen(true);
      childWindow.once('closed', () => {
        if (managed.activePopups.delete(childWindow)) {
          this.callbacks.setAuxiliaryModalOpen(false);
        }
      });
    });

    wc.on('did-start-loading', () => {
      if (!isCurrentSession()) return;
      managed.isLoading = true;
      managed.progress = 0.25;
      this.callbacks.onStateChanged(this.buildState(managed));
    });

    wc.on('did-stop-loading', () => {
      if (!isCurrentSession()) return;
      managed.isLoading = false;
      managed.progress = 1;
      managed.url = wc.getURL() || managed.url;
      managed.title = wc.getTitle() || managed.url;
      this.callbacks.onStateChanged(this.buildState(managed));
    });

    wc.on('did-fail-load', (_e, errorCode, errorDescription, validatedURL, isMainFrame) => {
      if (!isCurrentSession()) return;
      // Ignore ERR_ABORTED (-3) triggered by normal redirects or Stop button
      if (!isMainFrame || errorCode === -3) return;
      managed.isLoading = false;
      managed.progress = 0;
      if (validatedURL) managed.url = validatedURL;
      const reason = errorDescription || `Error ${errorCode}`;
      managed.title = `Could not load page (${reason})`;
      this.callbacks.onStateChanged(this.buildState(managed));
      this.callbacks.onToast({ cardId: managed.cardId, message: `Page failed to load: ${reason}` });
    });

    wc.on('did-navigate', (_e, url) => {
      if (!isCurrentSession()) return;
      managed.url = url;
      this.callbacks.onStateChanged(this.buildState(managed));
    });

    wc.on('did-navigate-in-page', (_e, url) => {
      if (!isCurrentSession()) return;
      managed.url = url;
      this.callbacks.onStateChanged(this.buildState(managed));
    });

    wc.on('page-title-updated', (_e, title) => {
      if (!isCurrentSession()) return;
      managed.title = title;
      this.callbacks.onStateChanged(this.buildState(managed));
    });

    wc.on('found-in-page', (_e, result) => {
      if (!isCurrentSession()) return;
      managed.findMatchCount = result.matches;
      managed.findActiveOrdinal = result.activeMatchOrdinal;
      this.callbacks.onStateChanged(this.buildState(managed));
    });
  }

  private attachViewToWindow(managed: ManagedBrowserSession, targetWin: BrowserWindow | null): void {
    if (!targetWin || targetWin.isDestroyed()) return;
    if (managed.hostMode === 'overlay') {
      if (!targetWin.isVisible()) return;
      if (!this.isCardVisibleInActiveProfile(managed.cardId)) return;
    }
    // Enforce Electron's single-parent rule: detach from any previous host window before reparenting.
    if (managed.attachedWindow && managed.attachedWindow !== targetWin) {
      this.detachView(managed);
    }
    // Re-adding an already attached WebContentsView promotes it to the top of Electron's native child-view z-order.
    targetWin.contentView.addChildView(managed.view);
    managed.attachedWindow = targetWin;
    managed.isAttached = true;
    this.applyBounds(managed);
  }

  private detachView(managed: ManagedBrowserSession): void {
    const hostWin = managed.attachedWindow;
    if (managed.isAttached && hostWin && !hostWin.isDestroyed()) {
      try {
        hostWin.contentView.removeChildView(managed.view);
      } catch {
        // Ignore if already removed
      }
    }
    managed.attachedWindow = null;
    managed.isAttached = false;
  }

  private applyBounds(managed: ManagedBrowserSession): void {
    const r = managed.viewportRect;
    if (managed.isMobileMode && r.width > 390) {
      const x = Math.round(r.x + (r.width - 390) / 2);
      managed.view.setBounds({
        x,
        y: Math.round(r.y),
        width: 390,
        height: Math.max(100, Math.round(r.height)),
      });
      return;
    }
    managed.view.setBounds({
      x: Math.round(r.x),
      y: Math.round(r.y),
      width: Math.max(100, Math.round(r.width)),
      height: Math.max(100, Math.round(r.height)),
    });
  }

  private async captureSnapshotBounded(
    managed: ManagedBrowserSession,
    timeoutMs: number
  ): Promise<string | null> {
    if (managed.view.webContents.isDestroyed()) return null;
    let timer: ReturnType<typeof setTimeout> | null = null;
    try {
      const capturePromise = managed.view.webContents.capturePage().catch(() => null);
      const timeoutPromise = new Promise<null>((resolve) => {
        timer = setTimeout(() => resolve(null), timeoutMs);
        timer.unref?.();
      });
      const img = await Promise.race([capturePromise, timeoutPromise]);
      if (!img || img.isEmpty()) return null;
      return `data:image/jpeg;base64,${img.toJPEG(75).toString('base64')}`;
    } catch {
      return null;
    } finally {
      if (timer) clearTimeout(timer);
    }
  }

  private buildState(managed: ManagedBrowserSession): BrowserStateEvent {
    const wc = managed.view.webContents;
    const alive = !wc.isDestroyed();
    let history: BrowserHistoryEntry[] = [];
    let canGoBack = false;
    let canGoForward = false;

    if (alive) {
      canGoBack = wc.navigationHistory.canGoBack();
      canGoForward = wc.navigationHistory.canGoForward();
      try {
        history = wc.navigationHistory.getAllEntries().map((e) => ({
          url: e.url,
          title: e.title || e.url,
        }));
      } catch {
        history = [];
      }
    }

    return {
      cardId: managed.cardId,
      isAlive: alive,
      isExpanded: managed.isExpanded,
      url: managed.url,
      title: managed.title,
      isLoading: managed.isLoading,
      progress: managed.progress,
      canGoBack,
      canGoForward,
      zoomFactor: managed.zoomFactor,
      isMobileMode: managed.isMobileMode,
      history,
      findMatchCount: managed.findMatchCount,
      findActiveOrdinal: managed.findActiveOrdinal,
    };
  }
}
