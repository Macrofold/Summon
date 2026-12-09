// Centralized typed ipcMain.handle registration and multi-window event broadcast wiring.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { BrowserWindow, app, clipboard, dialog, ipcMain, nativeImage, shell } from 'electron';
import {
  MANAGED_VAULT_MAX_BOARD_BYTES,
  MANAGED_VAULT_MAX_FILE_BYTES,
  validateLauncherUrlTarget,
} from '../shared/launcherAndMacro';
import {
  FileBoardItem,
  newUpperUUID,
} from '../shared/types';
import {
  CopySnippetAndDismissRequest,
  IPC_CHANNELS,
  ResolvedTerminalConfigResponse,
  TerminalRunRequest,
  TerminalStartConfig,
  WorkspaceMutation,
  WriteEditorSelectionRequest,
} from '../shared/ipcContract';
import { resolveEffectiveTerminalConfig } from '../shared/terminalPathNormalizer';
import {
  ExportOptions,
  ExportScope,
  ImportOptions,
  StoredRect,
  ValidatedImportPayload,
} from '../shared/types';
import { AutoPasteService } from './autoPasteService';
import { BrowserManager } from './browserManager';
import { ClipboardService } from './clipboardService';
import { HotkeyManager } from './hotkeyManager';
import { OverlayWindowController } from './overlayWindow';
import { writeAtomicTextAsync } from './persistence/storePersistence';
import {
  MAX_IMPORT_FILE_BYTES,
  WorkspaceExchangeError,
  buildExportJson,
  inspectImportBytes,
  suggestedExportFilename,
} from './persistence/workspaceExchange';
import { SettingsWindowController } from './settingsWindow';
import { PinnedWindowManager, canvasFrameToScreenRect } from './pinnedWindowManager';
import { WindowsAIAgentRegistry } from './ai/aiAgentRegistry';
import { WindowsAITaskManager } from './ai/aiTaskManager';
import {
  discardGitFileChanges,
  discoverWorkspaceContext,
  inspectGitDiff,
} from './ai/gitDiffService';
import { WindowsSyncCoordinator } from './sync/syncCoordinator';
import { TerminalManager } from './terminalManager';
import { WindowsUpdateService } from './updateService';
import { WorkspaceController } from './workspaceController';

export interface IpcWiringContext {
  workspace: WorkspaceController;
  overlay: OverlayWindowController;
  settingsWindow: SettingsWindowController;
  hotkey: HotkeyManager;
  clipboard: ClipboardService;
  autoPaste: AutoPasteService;
  terminal: TerminalManager;
  browser: BrowserManager;
  pinned?: PinnedWindowManager;
  aiRegistry?: WindowsAIAgentRegistry;
  aiTaskManager?: WindowsAITaskManager;
  sync?: WindowsSyncCoordinator;
  updates?: WindowsUpdateService;
  broadcastToAllWindows: (channel: string, payload: unknown) => void;
  rebuildTrayMenu: () => void;
  openCardInOverlayEditor?: (cardId: string) => void;
}

export function registerIpcHandlers(ctx: IpcWiringContext): void {
  const getParentForDialog = (): BrowserWindow | undefined => {
    const focused = BrowserWindow.getFocusedWindow();
    if (focused && !focused.isDestroyed()) return focused;
    return ctx.overlay.getWindow() ?? ctx.settingsWindow.getWindow() ?? undefined;
  };

  const showOpenDialogWithParent = (opts: Electron.OpenDialogOptions) => {
    const parent = getParentForDialog();
    return parent ? dialog.showOpenDialog(parent, opts) : dialog.showOpenDialog(opts);
  };

  const showSaveDialogWithParent = (opts: Electron.SaveDialogOptions) => {
    const parent = getParentForDialog();
    return parent ? dialog.showSaveDialog(parent, opts) : dialog.showSaveDialog(opts);
  };

  let auxDialogSeq = 0;
  const withAuxiliaryModal = async <T>(fn: () => Promise<T>): Promise<T> => {
    const key = `dialog:${++auxDialogSeq}`;
    ctx.overlay.setAuxiliaryModalOpen(true, key);
    try {
      return await fn();
    } finally {
      ctx.overlay.setAuxiliaryModalOpen(false, key);
    }
  };

  // MARK: - Workspace & Persistence

  ipcMain.handle(IPC_CHANNELS.STORE_GET_SNAPSHOT, () => ctx.workspace.getBootstrapState());

  ipcMain.handle(IPC_CHANNELS.STORE_MUTATE, (_e, cmd: WorkspaceMutation) =>
    ctx.workspace.applyMutation(cmd)
  );

  ipcMain.handle(IPC_CHANNELS.STORE_REVEAL_FOLDER, async () => {
    await shell.openPath(ctx.workspace.persistence.baseDirectory);
  });

  // MARK: - Overlay & Hotkey

  ipcMain.handle(
    IPC_CHANNELS.OVERLAY_HIDE,
    (_e, opts?: { restoreFocus?: boolean; fastFade?: boolean }) => {
      ctx.overlay.hide(opts);
    }
  );

  ipcMain.handle(IPC_CHANNELS.OVERLAY_OPEN_SETTINGS, (_e, initialTab?: string) => {
    ctx.settingsWindow.open(typeof initialTab === 'string' && initialTab.trim() ? initialTab.trim() : undefined);
  });

  ipcMain.handle(IPC_CHANNELS.OVERLAY_SET_AUXILIARY_MODAL, (_e, open: boolean) => {
    ctx.overlay.setAuxiliaryModalOpen(Boolean(open), 'renderer');
  });

  ipcMain.handle(IPC_CHANNELS.OVERLAY_SET_PROFILE_LOCKED, (_e, locked: boolean) => {
    ctx.overlay.setProfileLocked(Boolean(locked));
  });

  ipcMain.handle(IPC_CHANNELS.OVERLAY_PROMOTE_PEEK, () => {
    ctx.overlay.promotePeekToInteractive();
  });

  ipcMain.handle(IPC_CHANNELS.HOTKEY_REGISTER, (_e, accelerator: string) => {
    const status = ctx.hotkey.register(accelerator);
    ctx.workspace.setHotkeyStatus(status);
    if (status.registered) {
      const currentLocal = ctx.workspace.getLocalSettings();
      ctx.workspace.applyMutation({
        type: 'updateLocalSettings',
        patch: {
          shortcutsByOS: {
            ...currentLocal.shortcutsByOS,
            windows: { accelerator: status.accelerator },
          },
        },
      });
      ctx.rebuildTrayMenu();
    }
    return status;
  });

  // MARK: - Clipboard & Auto-Paste

  ipcMain.handle(
    IPC_CHANNELS.CLIPBOARD_COPY_SNIPPET_AND_DISMISS,
    (_e, req: CopySnippetAndDismissRequest) => ctx.autoPaste.copySnippetAndDismiss(req)
  );

  ipcMain.handle(
    IPC_CHANNELS.CLIPBOARD_WRITE_EDITOR_SELECTION,
    (_e, req: WriteEditorSelectionRequest) => {
      ctx.clipboard.writeEditorSelection(req);
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.CLIPBOARD_READ_PASTE_PAYLOAD,
    (_e, targetProfileId: string, sourceCardId: string) =>
      ctx.clipboard.readPastePayload(targetProfileId, sourceCardId, ctx.workspace.getCardsById())
  );

  ipcMain.handle(IPC_CHANNELS.CLIPBOARD_WRITE_PLAIN, (_e, text: string) => {
    ctx.clipboard.writePlainText(text);
  });

  ipcMain.handle(IPC_CHANNELS.CLIPBOARD_READ_PLAIN, () => ctx.clipboard.readPlainText());

  // MARK: - Tear-Off Pinning (`EXP08a`)

  ipcMain.handle(IPC_CHANNELS.PIN_TOGGLE, (_e, cardId: string) => {
    if (!ctx.pinned) return { ok: false, error: 'Pinning unavailable.' };
    if (ctx.pinned.isPinned(cardId)) {
      ctx.pinned.unpinCard(cardId);
      return { ok: true, pinned: false };
    }
    const card = ctx.workspace.getCard(cardId);
    const saved = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.pinnedState ?? undefined;
    const workArea = ctx.overlay.getLastWorkArea();
    const isBrowser = card?.cardType === 'browser';
    const minSize = isBrowser ? { width: 320, height: 240 } : { width: 220, height: 120 };
    const preferredSize = isBrowser
      ? card.browserExpandedFrame
        ? { width: card.browserExpandedFrame.width, height: card.browserExpandedFrame.height }
        : { width: 640, height: 460 }
      : undefined;
    // Seed manual tear-off pins in-place at the card's current canvas frame (preserving opacity & screen-share hide).
    const inPlaceFrame = card
      ? canvasFrameToScreenRect(card.frame, workArea, { minSize, preferredSize })
      : saved?.frame;
    const initialState = inPlaceFrame
      ? { ...saved, frame: inPlaceFrame }
      : saved;
    const pinOpts = isBrowser
      ? { defaultSize: preferredSize, minSize }
      : { minSize };
    const res = ctx.pinned.pinCard(cardId, initialState, pinOpts);
    return { ...res, pinned: res.ok };
  });

  ipcMain.handle(IPC_CHANNELS.PIN_SET_OPACITY, (_e, cardId: string, opacity: number) => {
    ctx.pinned?.setOpacity(cardId, opacity);
  });

  ipcMain.handle(IPC_CHANNELS.PIN_SET_CLICK_THROUGH, (_e, cardId: string, enabled: boolean) => {
    ctx.pinned?.setClickThrough(cardId, enabled);
  });

  ipcMain.handle(IPC_CHANNELS.PIN_SET_HIDE_CAPTURE, (_e, cardId: string, hidden: boolean) => {
    ctx.pinned?.setHideFromCapture(cardId, hidden);
  });

  ipcMain.handle(IPC_CHANNELS.PIN_OPEN_IN_EDITOR, (_e, cardId: string) => {
    ctx.openCardInOverlayEditor?.(cardId);
  });

  // MARK: - Terminal PTY

  ipcMain.handle(IPC_CHANNELS.TERM_ENSURE_STARTED, async (_e, cfg: TerminalStartConfig) => {
    await ctx.terminal.listAvailableShellsAsync(false);
    return ctx.terminal.ensureStarted(cfg);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_GET_STATE, (_e, cardId: string) => ctx.terminal.getSessionState(cardId));

  ipcMain.handle(IPC_CHANNELS.TERM_RUN_IF_IDLE, async (_e, req: TerminalRunRequest) => {
    await ctx.terminal.listAvailableShellsAsync(false);
    return ctx.terminal.runIfIdle(req);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_WRITE, (_e, cardId: string, data: string) => {
    ctx.terminal.write(cardId, data);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_RESIZE, (_e, cardId: string, cols: number, rows: number) => {
    ctx.terminal.resize(cardId, cols, rows);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_INTERRUPT, (_e, cardId: string) => {
    ctx.terminal.interrupt(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_CLEAR, (_e, cardId: string) => {
    ctx.terminal.clear(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_RESTART, async (_e, cfg: TerminalStartConfig) => {
    await ctx.terminal.listAvailableShellsAsync(false);
    return ctx.terminal.restart(cfg);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_TERMINATE, (_e, cardId: string) => {
    ctx.terminal.terminate(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_LIST_SHELLS, () => ctx.terminal.listAvailableShellsAsync(false));

  ipcMain.handle(
    IPC_CHANNELS.TERM_RESOLVE_CONFIG,
    async (_e, cardId: string): Promise<ResolvedTerminalConfigResponse> => {
      const homeDirectory = os.homedir();
      const card = ctx.workspace.getCard(cardId);
      const local = ctx.workspace.getLocalSettings();
      const override = local.cardLocalOverrides[cardId];
      const availableShellIds = await ctx.terminal.getAvailableShellIdSetAsync();
      const resolved = resolveEffectiveTerminalConfig(
        card ?? { terminalDirectory: '', terminalShell: null },
        override,
        {
          homeDirectory,
          defaultTerminalShell: local.defaultTerminalShell,
          directoryExists: (p) => ctx.terminal.directoryExistsCached(p),
          availableShellIds,
          targetPlatform: process.platform === 'win32' ? 'win32' : 'posix',
        }
      );
      return { ...resolved, homeDirectory };
    }
  );

  // MARK: - Browser Cards

  ipcMain.handle(
    IPC_CHANNELS.BROWSER_EXPAND,
    (event, cardId: string, url: string, viewportRect: StoredRect) => {
      const pinnedWin = ctx.pinned?.getWindow(cardId) ?? null;
      if (pinnedWin && !pinnedWin.isDestroyed() && pinnedWin.webContents.id === event.sender.id) {
        return ctx.browser.attachToPinnedWindow(cardId, pinnedWin, url, viewportRect);
      }
      return ctx.browser.expand(cardId, url, viewportRect);
    }
  );

  ipcMain.handle(IPC_CHANNELS.BROWSER_BRING_TO_FRONT, (_e, cardId: string) => {
    ctx.browser.bringToFront(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_UPDATE_BOUNDS, (event, cardId: string, viewportRect: StoredRect) => {
    const pinnedWin = ctx.pinned?.getWindow(cardId) ?? null;
    const mode =
      pinnedWin && !pinnedWin.isDestroyed() && pinnedWin.webContents.id === event.sender.id
        ? 'pinned'
        : 'overlay';
    ctx.browser.updateBounds(cardId, viewportRect, mode);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_MINIMIZE, (_e, cardId: string) => {
    ctx.browser.minimize(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_CLOSE, (_e, cardId: string) => {
    ctx.browser.close(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_NAVIGATE, (_e, cardId: string, input: string) => {
    ctx.browser.navigate(cardId, input);
  });

  ipcMain.handle(
    IPC_CHANNELS.BROWSER_NAV_ACTION,
    (_e, cardId: string, action: 'back' | 'forward' | 'reload' | 'stop') => {
      ctx.browser.navAction(cardId, action);
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.BROWSER_FIND,
    (_e, cardId: string, query: string, opts?: { forward?: boolean; findNext?: boolean }) => {
      ctx.browser.find(cardId, query, opts);
    }
  );

  ipcMain.handle(IPC_CHANNELS.BROWSER_STOP_FIND, (_e, cardId: string) => {
    ctx.browser.stopFind(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_SET_ZOOM, (_e, cardId: string, zoomFactor: number) => {
    ctx.browser.setZoom(cardId, zoomFactor);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_SET_MOBILE, (_e, cardId: string, mobile: boolean) => {
    ctx.browser.setMobileMode(cardId, mobile);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_PRINT, (_e, cardId: string) => {
    ctx.browser.printPage(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_SCREENSHOT, (_e, cardId: string) =>
    ctx.browser.copyScreenshot(cardId)
  );

  ipcMain.handle(IPC_CHANNELS.BROWSER_CLEAR_DATA, () => ctx.browser.clearBrowsingData());

  ipcMain.handle(IPC_CHANNELS.BROWSER_OPEN_EXTERNAL, (_e, url: string) => {
    if (typeof url === 'string' && url.startsWith('https://account.getsummon.app')) {
      ctx.sync?.markPendingCheckoutInBrowser();
    }
    return ctx.browser.openExternal(url);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_SET_OCCLUDED, (_e, occluded: boolean) =>
    ctx.browser.setOccluded(Boolean(occluded))
  );

  ipcMain.handle(IPC_CHANNELS.BROWSER_POPUP_MENU, (_e, cardId: string, anchor: { x: number; y: number }) => {
    ctx.browser.popupSettingsMenu(cardId, anchor);
  });

  ipcMain.handle(IPC_CHANNELS.BROWSER_GET_ALL_STATES, () => ctx.browser.getAllStates());

  // MARK: - Images, `.summon.json` Exchange & Native Directory Picker

  ipcMain.handle(IPC_CHANNELS.IMAGES_PICK_AND_IMPORT, async () => {
    return withAuxiliaryModal(async () => {
      const res = await showOpenDialogWithParent({
        title: 'Choose Card Label Image',
        properties: ['openFile'],
        filters: [
          { name: 'Images', extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'] },
        ],
      });
      if (res.canceled || res.filePaths.length === 0) {
        return { ok: false, cancelled: true };
      }
      try {
        const assetId = ctx.workspace.imageStore.importImageFile(res.filePaths[0]);
        return { ok: true, assetId };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : String(err) };
      }
    });
  });

  ipcMain.handle(IPC_CHANNELS.IMAGES_GET_DATA_URL, (_e, assetId: string) =>
    ctx.workspace.imageStore.getDataUrl(assetId)
  );

  ipcMain.handle(
    IPC_CHANNELS.EXCHANGE_EXPORT,
    async (_e, scope: ExportScope, options: ExportOptions) => {
      return withAuxiliaryModal(async () => {
        try {
          const profileName =
            scope.kind === 'profile'
              ? ctx.workspace.getProfiles().find((p) => p.id === scope.profileId)?.name
              : undefined;
          if (scope.kind === 'profile' && !profileName) {
            return { ok: false, error: 'The selected profile could not be found.' };
          }
          const defaultFile = suggestedExportFilename(scope, profileName);
          const saveRes = await showSaveDialogWithParent({
            title: scope.kind === 'workspace' ? 'Export Summon Workspace' : `Export Profile “${profileName ?? ''}”`,
            defaultPath: defaultFile,
            filters: [{ name: 'Summon Export (.summon.json)', extensions: ['json'] }],
          });
          if (saveRes.canceled || !saveRes.filePath) {
            return { ok: false, cancelled: true };
          }
          const jsonText = buildExportJson({
            scope,
            profiles: ctx.workspace.getProfiles(),
            zones: Object.values(ctx.workspace.getZonesById()),
            cards: Object.values(ctx.workspace.getCardsById()),
            portableSettings: ctx.workspace.getPortableSettings(),
            imageStore: ctx.workspace.imageStore,
            options,
          });
          await writeAtomicTextAsync(saveRes.filePath, jsonText, { keepBackup: false });
          return { ok: true, filePath: saveRes.filePath };
        } catch (err) {
          return { ok: false, error: err instanceof Error ? err.message : String(err) };
        }
      });
    }
  );

  ipcMain.handle(IPC_CHANNELS.EXCHANGE_PICK_AND_INSPECT, async () => {
    return withAuxiliaryModal(async () => {
      const openRes = await showOpenDialogWithParent({
        title: 'Import Summon Export (.summon.json)',
        properties: ['openFile'],
        filters: [{ name: 'Summon Export / JSON', extensions: ['json'] }],
      });
      if (openRes.canceled || openRes.filePaths.length === 0) {
        return { ok: false, cancelled: true };
      }
      try {
        const filePath = openRes.filePaths[0];
        const stat = await fs.promises.stat(filePath);
        if (!stat.isFile()) {
          throw new WorkspaceExchangeError('unreadableFile', 'Selected item is not a regular file.');
        }
        if (stat.size > MAX_IMPORT_FILE_BYTES) {
          throw new WorkspaceExchangeError(
            'fileTooLarge',
            `Import file exceeds the ${MAX_IMPORT_FILE_BYTES / (1024 * 1024)} MB safety limit.`
          );
        }
        const [rawBytes, availableShellIds] = await Promise.all([
          fs.promises.readFile(filePath),
          ctx.terminal.getAvailableShellIdSetAsync(),
        ]);
        const payload = inspectImportBytes(rawBytes, {
          availableShellIds,
          directoryExists: (p) => ctx.terminal.directoryExistsCached(p),
        });
        return { ok: true, filePath, payload };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : String(err) };
      }
    });
  });

  ipcMain.handle(
    IPC_CHANNELS.EXCHANGE_COMMIT_IMPORT,
    (_e, payload: ValidatedImportPayload, options: ImportOptions) => {
      try {
        const result = ctx.workspace.commitValidatedImport(payload, options);
        ctx.rebuildTrayMenu();
        ctx.sync?.scheduleDebouncedSync();
        return { ok: true, result };
      } catch (err) {
        return {
          ok: false,
          error: err instanceof Error ? err.message : String(err),
          ...(err instanceof WorkspaceExchangeError && err.planLimitViolation
            ? { planLimitViolation: err.planLimitViolation }
            : {}),
        };
      }
    }
  );

  ipcMain.handle(IPC_CHANNELS.DIALOG_PICK_DIRECTORY, async (_e, defaultPath?: string) => {
    return withAuxiliaryModal(async () => {
      const res = await showOpenDialogWithParent({
        title: 'Choose Working Directory',
        defaultPath: defaultPath && ctx.terminal.directoryExistsCached(defaultPath) ? defaultPath : os.homedir(),
        properties: ['openDirectory'],
      });
      if (res.canceled || res.filePaths.length === 0) return null;
      return res.filePaths[0];
    });
  });

  // MARK: - Personal Cloud Sync & Version History (SYN06)
  // `WindowsSyncCoordinator.emitStatus()` is the single broadcast owner for `SYNC_STATUS_CHANGED`.

  ipcMain.handle(IPC_CHANNELS.SYNC_GET_STATUS, () => ctx.sync?.getStatus() ?? null);
  ipcMain.handle(IPC_CHANNELS.SYNC_SIGN_IN, async () => (await ctx.sync?.signIn()) ?? null);
  ipcMain.handle(IPC_CHANNELS.SYNC_CANCEL_SIGN_IN, () => {
    ctx.sync?.cancelSignIn();
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_SIGN_OUT, () => ctx.sync?.signOut() ?? null);
  ipcMain.handle(IPC_CHANNELS.SYNC_NOW, async () => (await ctx.sync?.syncNow()) ?? null);
  ipcMain.handle(IPC_CHANNELS.SYNC_RESEND_VERIFICATION, async () =>
    (await ctx.sync?.resendVerificationEmail()) ?? { ok: false, error: 'Sync unavailable.' }
  );
  ipcMain.handle(IPC_CHANNELS.SYNC_DELETE_ACCOUNT, async () => {
    if (!ctx.sync) return { ok: false, error: 'Sync unavailable.' };
    return ctx.sync.deleteAccount();
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_SET_ACTIVE_APPEARANCE, (_e, enabled: boolean) =>
    ctx.sync?.setSyncActiveAppearance(Boolean(enabled)) ?? null
  );
  ipcMain.handle(IPC_CHANNELS.SYNC_LIST_REVISIONS, (_e, cardId: string, pinnedOnly = false) =>
    ctx.sync?.listRevisions(cardId, pinnedOnly) ?? []
  );
  ipcMain.handle(IPC_CHANNELS.SYNC_SAVE_NAMED_REVISION, (_e, cardId: string, label: string) => {
    const res = ctx.workspace.saveNamedRevision(cardId, label);
    if (res.ok) ctx.sync?.scheduleDebouncedSync();
    return res;
  });
  ipcMain.handle(
    IPC_CHANNELS.SYNC_PIN_REVISION,
    (_e, revisionId: string, isPinned: boolean, label?: string | null) => {
      const res = ctx.workspace.setRevisionPinned(revisionId, Boolean(isPinned), label);
      if (res.ok) ctx.sync?.scheduleDebouncedSync();
      return res;
    }
  );
  ipcMain.handle(IPC_CHANNELS.SYNC_RESTORE_REVISION, (_e, cardId: string, revisionId: string) => {
    const res = ctx.workspace.restoreRevision(cardId, revisionId);
    if (res.ok) ctx.sync?.scheduleDebouncedSync();
    return res;
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_LIST_TRASH, (_e, profileId?: string) =>
    ctx.sync?.listTrash(profileId) ?? []
  );
  ipcMain.handle(IPC_CHANNELS.SYNC_RESTORE_TRASH, (_e, trashId: string) => {
    const res = ctx.workspace.restoreTrashItem(trashId);
    if (res.ok) {
      ctx.rebuildTrayMenu();
      ctx.sync?.scheduleDebouncedSync();
    }
    return res;
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_DELETE_TRASH, (_e, trashId: string) => {
    const res = ctx.workspace.deleteTrashItemPermanently(trashId);
    if (res.ok) ctx.sync?.scheduleDebouncedSync();
    return res;
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_EMPTY_TRASH, (_e, profileId?: string) => {
    const res = ctx.workspace.emptyTrash(profileId);
    if (res.ok) ctx.sync?.scheduleDebouncedSync();
    return res;
  });
  ipcMain.handle(IPC_CHANNELS.SYNC_LIST_ACTIVITY, (_e, profileId: string) =>
    ctx.sync?.listActivity(profileId) ?? []
  );

  // MARK: - Deferred Auto-Update (WIN03)

  ipcMain.handle(IPC_CHANNELS.UPDATE_GET_STATUS, () =>
    ctx.updates?.getStatus() ?? {
      enabled: false,
      state: 'disabled',
      availableVersion: null,
      releaseUrl: null,
      message: null,
    }
  );
  ipcMain.handle(IPC_CHANNELS.UPDATE_CHECK, async () =>
    (await ctx.updates?.checkForUpdates()) ?? {
      enabled: false,
      state: 'disabled',
      availableVersion: null,
      releaseUrl: null,
      message: null,
    }
  );

  // MARK: - Wave 2 Unified AI Suite (`EXP07`, `EXP09`)

  ipcMain.handle(IPC_CHANNELS.AI_GET_REGISTRY, async () => {
    if (!ctx.aiRegistry) return null;
    if (!ctx.aiRegistry.hasRefreshedOnce()) {
      return await ctx.aiRegistry.refreshAll(ctx.workspace.getLocalSettings().customCLIAgents);
    }
    return ctx.aiRegistry.getSnapshot();
  });
  ipcMain.handle(IPC_CHANNELS.AI_REFRESH_REGISTRY, async () =>
    ctx.aiRegistry?.refreshAll(ctx.workspace.getLocalSettings().customCLIAgents) ?? null
  );
  ipcMain.handle(IPC_CHANNELS.AI_SAVE_API_KEY, (_e, providerId: string, apiKey: string) =>
    ctx.aiRegistry?.saveApiKey(providerId, apiKey) ?? false
  );
  ipcMain.handle(IPC_CHANNELS.AI_TEST_BYOK_CONNECTION, async (_e, providerId: string) =>
    (await ctx.aiRegistry?.testBYOKConnection(providerId)) ?? {
      ok: false,
      message: 'AI registry is unavailable.',
    }
  );
  ipcMain.handle(
    IPC_CHANNELS.AI_SET_ENDPOINTS,
    (_e, opts: { ollamaBaseURL?: string; customOpenAIBaseURL?: string }) => {
      if (!ctx.aiRegistry) return { ok: false, error: 'AI registry is unavailable.' };
      if (opts?.ollamaBaseURL !== undefined) {
        const res = ctx.aiRegistry.setOllamaBaseURL(opts.ollamaBaseURL);
        if (!res.ok) return res;
      }
      if (opts?.customOpenAIBaseURL !== undefined) {
        const res = ctx.aiRegistry.setCustomOpenAIBaseURL(opts.customOpenAIBaseURL);
        if (!res.ok) return res;
      }
      return { ok: true };
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_LIST_WORKTREES, () =>
    ctx.aiTaskManager?.worktreeManager.listManagedWorktreeDirs() ?? []
  );
  ipcMain.handle(IPC_CHANNELS.AI_REMOVE_WORKTREE, async (_e, worktreePath: string) =>
    (await ctx.aiTaskManager?.worktreeManager.removeManagedWorktreeDirectory(worktreePath)) ?? {
      ok: false,
      error: 'AI worktree manager is unavailable.',
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_TASK_GET_ALL_STATES, () => ctx.aiTaskManager?.getAllStates() ?? {});
  ipcMain.handle(IPC_CHANNELS.AI_TASK_START, async (_e, cardId: string, resolvedPrompt: string) => {
    const card = ctx.workspace.getCard(cardId);
    if (!card || !ctx.aiTaskManager) return null;
    const override = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.terminalDirectoryOverride ?? null;
    const originatingHwnd = Number(ctx.overlay.getPreviousHwnd()) || null;
    return ctx.aiTaskManager.startRun(card, resolvedPrompt, override, originatingHwnd);
  });
  ipcMain.handle(
    IPC_CHANNELS.AI_TASK_FOLLOW_UP,
    async (
      _e,
      cardId: string,
      text: string,
      opts?: { expandedPrompt?: string; attachedFilePaths?: string[] }
    ) => {
      const card = ctx.workspace.getCard(cardId);
      if (!card || !ctx.aiTaskManager) return null;
      const override = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.terminalDirectoryOverride ?? null;
      return ctx.aiTaskManager.sendFollowUp(card, text, override, opts);
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_TASK_RETRY_LAST_TURN, async (_e, cardId: string) => {
    const card = ctx.workspace.getCard(cardId);
    if (!card || !ctx.aiTaskManager) return null;
    const override = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.terminalDirectoryOverride ?? null;
    return ctx.aiTaskManager.retryLastTurn(card, override);
  });
  ipcMain.handle(IPC_CHANNELS.AI_TASK_CLEAR_CONVERSATION, (_e, cardId: string) =>
    ctx.aiTaskManager?.clearConversation(cardId) ?? null
  );
  ipcMain.handle(
    IPC_CHANNELS.AI_TASK_RESPOND_APPROVAL,
    (_e, cardId: string, requestId: string, allow: boolean) => {
      ctx.aiTaskManager?.respondToApproval(cardId, requestId, allow);
    }
  );
  ipcMain.handle(
    IPC_CHANNELS.AI_TASK_RESPOND_ALL_APPROVALS,
    (_e, cardId: string, allow: boolean) => {
      ctx.aiTaskManager?.respondToAllApprovals(cardId, allow);
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_TASK_STOP, (_e, cardId: string) => {
    ctx.aiTaskManager?.stopRun(cardId);
  });
  ipcMain.handle(IPC_CHANNELS.AI_TASK_INSPECT_WORKTREE, async (_e, cardId: string) =>
    (await ctx.aiTaskManager?.inspectWorktree(cardId)) ?? null
  );
  ipcMain.handle(
    IPC_CHANNELS.AI_TASK_CLEAN_UP,
    async (_e, cardId: string, opts?: { force?: boolean; keepBranch?: boolean }) => {
      await ctx.aiTaskManager?.cleanUp(cardId, opts);
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_TASK_SET_OPEN_WINDOW, (_e, cardId: string | null) => {
    ctx.aiTaskManager?.markResultWindowOpen(cardId);
  });
  ipcMain.handle(IPC_CHANNELS.AI_GET_RUNTIME_OUTPUTS, () => ({
    terminalLinesByCardId: ctx.terminal.snapshotTerminalLines(),
    aiTaskOutputByCardId: ctx.aiTaskManager?.snapshotCompletedOutputs() ?? {},
  }));

  ipcMain.handle(IPC_CHANNELS.AI_GIT_INSPECT_DIFF, async (_e, directory: string) =>
    inspectGitDiff(directory)
  );

  ipcMain.handle(
    IPC_CHANNELS.AI_GIT_DISCARD_FILE,
    async (_e, directory: string, relativePath: string, isUntracked: boolean) =>
      discardGitFileChanges(directory, relativePath, Boolean(isUntracked))
  );

  ipcMain.handle(
    IPC_CHANNELS.AI_DISCOVER_WORKSPACE,
    async (_e, workingDirectory: string, sessionCommands?: string[]) =>
      discoverWorkspaceContext(workingDirectory, sessionCommands ?? [])
  );

  ipcMain.handle(IPC_CHANNELS.AI_ATTACH_CLIPBOARD, async () => {
    try {
      const img = clipboard.readImage();
      if (!img.isEmpty()) {
        const png = img.toPNG();
        if (png.byteLength > 0 && png.byteLength <= 15 * 1024 * 1024) {
          const outPath = path.join(os.tmpdir(), `summon-clip-${newUpperUUID()}.png`);
          await fs.promises.writeFile(outPath, png);
          return { kind: 'image' as const, filePath: outPath };
        }
      }
      const text = clipboard.readText().trim();
      if (text) {
        return { kind: 'text' as const, text: text.slice(0, 40_000) };
      }
      return { kind: 'empty' as const };
    } catch {
      return { kind: 'empty' as const };
    }
  });

  ipcMain.handle(IPC_CHANNELS.AI_REVEAL_PATH, async (_e, dirPath: string) => {
    const trimmed = (dirPath ?? '').trim();
    if (!trimmed) return;
    const expanded = trimmed.replace(/^~(?=$|[\\/])/, os.homedir());
    if (!fs.existsSync(expanded)) return;
    try {
      const stat = await fs.promises.stat(expanded);
      if (stat.isDirectory()) {
        await shell.openPath(expanded);
      } else {
        shell.showItemInFolder(expanded);
      }
    } catch {
      // Ignore shell errors
    }
  });

  // MARK: - Wave 3 Workbench Cards (File Board & Launcher) (`EXP04`, `EXP06`)

  ipcMain.handle(IPC_CHANNELS.FILE_BOARD_PICK_FILES, async () =>
    withAuxiliaryModal(async () => {
      const res = await showOpenDialogWithParent({
        properties: ['openFile', 'multiSelections'],
      });
      return res.canceled ? [] : res.filePaths;
    })
  );

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_STAGE_FILE,
    async (
      _e,
      req: { filePath: string; mode: 'managed' | 'shortcut'; remainingBoardVaultBytes: number }
    ): Promise<{ ok: boolean; item?: FileBoardItem; oversized?: boolean; error?: string }> => {
      try {
        const stat = await fs.promises.stat(req.filePath);
        if (!stat.isFile()) {
          return { ok: false, error: 'Only regular files can be staged onto a File Board.' };
        }
        const name = path.basename(req.filePath);
        const ext = path.extname(name).replace(/^\./, '').toLowerCase() || 'bin';
        if (req.mode === 'shortcut') {
          return {
            ok: true,
            item: {
              id: newUpperUUID(),
              name,
              mode: 'shortcut',
              fileExt: ext,
              mimeType: 'application/octet-stream',
              byteSize: stat.size,
              shortcutPath: req.filePath,
              addedAtMs: Date.now(),
            },
          };
        }
        const safeRemaining = Math.max(
          0,
          Math.min(
            MANAGED_VAULT_MAX_BOARD_BYTES,
            typeof req.remainingBoardVaultBytes === 'number' && Number.isFinite(req.remainingBoardVaultBytes)
              ? req.remainingBoardVaultBytes
              : 0
          )
        );
        if (stat.size > MANAGED_VAULT_MAX_FILE_BYTES) {
          return {
            ok: false,
            oversized: true,
            error: `“${name}” exceeds the 25 MB Managed Vault limit.`,
          };
        }
        if (stat.size > safeRemaining) {
          return {
            ok: false,
            oversized: true,
            error: `“${name}” would exceed the 100 MB Managed Vault budget for this File Board.`,
          };
        }
        const bytes = await fs.promises.readFile(req.filePath);
        if (bytes.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || bytes.byteLength > safeRemaining) {
          return {
            ok: false,
            oversized: true,
            error: `“${name}” exceeds the Managed Vault size limit.`,
          };
        }
        const sha = ctx.workspace.imageStore.importVaultBuffer(bytes, ext);
        return {
          ok: true,
          item: {
            id: newUpperUUID(),
            name,
            mode: 'managed',
            assetSha256: sha,
            fileExt: ext,
            mimeType: 'application/octet-stream',
            byteSize: bytes.byteLength,
            addedAtMs: Date.now(),
          },
        };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : 'Failed to stage file.' };
      }
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_PASTE_CLIPBOARD,
    async (
      _e,
      req: { mode: 'managed' | 'shortcut'; remainingBoardVaultBytes: number }
    ): Promise<{ ok: boolean; items?: FileBoardItem[]; oversizedPath?: string; error?: string }> => {
      try {
        const safeRemainingBoardBytes = Math.max(
          0,
          Math.min(
            MANAGED_VAULT_MAX_BOARD_BYTES,
            typeof req.remainingBoardVaultBytes === 'number' && Number.isFinite(req.remainingBoardVaultBytes)
              ? req.remainingBoardVaultBytes
              : 0
          )
        );
        // 1. Check clipboard bitmap image first (e.g. Snipping Tool screenshot)
        const img = clipboard.readImage();
        if (!img.isEmpty()) {
          const png = img.toPNG();
          if (png.byteLength > 0 && png.byteLength <= MANAGED_VAULT_MAX_FILE_BYTES && png.byteLength <= safeRemainingBoardBytes) {
            const sha = ctx.workspace.imageStore.importVaultBuffer(png, 'png');
            const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
            return {
              ok: true,
              items: [
                {
                  id: newUpperUUID(),
                  name: `Clipboard-${stamp}.png`,
                  mode: 'managed',
                  assetSha256: sha,
                  fileExt: 'png',
                  mimeType: 'image/png',
                  byteSize: png.byteLength,
                  addedAtMs: Date.now(),
                },
              ],
            };
          }
          if (png.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || png.byteLength > safeRemainingBoardBytes) {
            return { ok: false, error: 'Clipboard image exceeds this File Board vault limit.' };
          }
        }

        // 1.5. Check Windows Explorer / OS copied files (`CF_HDROP`, `FileNameW`, or `text/uri-list`)
        const copiedPaths = readClipboardFilePaths();
        if (copiedPaths.length > 0) {
          const stagedItems: FileBoardItem[] = [];
          let remaining = safeRemainingBoardBytes;
          for (const candidatePath of copiedPaths) {
            if (!fs.existsSync(candidatePath)) continue;
            const stat = await fs.promises.stat(candidatePath);
            if (!stat.isFile()) continue;
            const name = path.basename(candidatePath);
            const ext = path.extname(name).replace(/^\./, '').toLowerCase() || 'bin';
            if (req.mode === 'shortcut') {
              stagedItems.push({
                id: newUpperUUID(),
                name,
                mode: 'shortcut',
                fileExt: ext,
                mimeType: 'application/octet-stream',
                byteSize: stat.size,
                shortcutPath: candidatePath,
                addedAtMs: Date.now(),
              });
              continue;
            }
            if (stat.size > MANAGED_VAULT_MAX_FILE_BYTES || stat.size > remaining) {
              if (stagedItems.length > 0) {
                return { ok: true, items: stagedItems };
              }
              return {
                ok: false,
                oversizedPath: candidatePath,
                error: `“${name}” exceeds the Managed Vault limit.`,
              };
            }
            const bytes = await fs.promises.readFile(candidatePath);
            if (bytes.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || bytes.byteLength > remaining) {
              if (stagedItems.length > 0) {
                return { ok: true, items: stagedItems };
              }
              return {
                ok: false,
                oversizedPath: candidatePath,
                error: `“${name}” exceeds the Managed Vault limit.`,
              };
            }
            const sha = ctx.workspace.imageStore.importVaultBuffer(bytes, ext);
            remaining -= bytes.byteLength;
            stagedItems.push({
              id: newUpperUUID(),
              name,
              mode: 'managed',
              assetSha256: sha,
              fileExt: ext,
              mimeType: 'application/octet-stream',
              byteSize: bytes.byteLength,
              addedAtMs: Date.now(),
            });
          }
          if (stagedItems.length > 0) {
            return { ok: true, items: stagedItems };
          }
        }

        // 2. Check clipboard text for a web URL or local file path
        const text = clipboard.readText().trim();
        if (!text) {
          return { ok: false, error: 'Clipboard does not contain an image, file path, or web URL.' };
        }
        if (/^https?:\/\//i.test(text)) {
          const v = validateLauncherUrlTarget(text);
          if (!v.ok) return { ok: false, error: v.error };
          return {
            ok: true,
            items: [
              {
                id: newUpperUUID(),
                name: v.url.replace(/^https?:\/\//i, '').slice(0, 48),
                mode: 'url',
                fileExt: 'url',
                mimeType: 'text/uri-list',
                byteSize: 0,
                webUrl: v.url,
                addedAtMs: Date.now(),
              },
            ],
          };
        }

        const unquoted = text.replace(/^["']|["']$/g, '');
        if (fs.existsSync(unquoted)) {
          const stat = await fs.promises.stat(unquoted);
          if (stat.isFile()) {
            const name = path.basename(unquoted);
            const ext = path.extname(name).replace(/^\./, '').toLowerCase() || 'bin';
            if (req.mode === 'shortcut') {
              return {
                ok: true,
                items: [
                  {
                    id: newUpperUUID(),
                    name,
                    mode: 'shortcut',
                    fileExt: ext,
                    mimeType: 'application/octet-stream',
                    byteSize: stat.size,
                    shortcutPath: unquoted,
                    addedAtMs: Date.now(),
                  },
                ],
              };
            }
            if (stat.size > MANAGED_VAULT_MAX_FILE_BYTES || stat.size > safeRemainingBoardBytes) {
              return {
                ok: false,
                oversizedPath: unquoted,
                error: `“${name}” exceeds the Managed Vault limit.`,
              };
            }
            const bytes = await fs.promises.readFile(unquoted);
            if (bytes.byteLength > MANAGED_VAULT_MAX_FILE_BYTES || bytes.byteLength > safeRemainingBoardBytes) {
              return {
                ok: false,
                oversizedPath: unquoted,
                error: `“${name}” exceeds the Managed Vault limit.`,
              };
            }
            const sha = ctx.workspace.imageStore.importVaultBuffer(bytes, ext);
            return {
              ok: true,
              items: [
                {
                  id: newUpperUUID(),
                  name,
                  mode: 'managed',
                  assetSha256: sha,
                  fileExt: ext,
                  mimeType: 'application/octet-stream',
                  byteSize: bytes.byteLength,
                  addedAtMs: Date.now(),
                },
              ],
            };
          }
        }

        return { ok: false, error: 'Clipboard text is neither a web URL nor an existing file path.' };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : 'Failed to paste into File Board.' };
      }
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_START_OUTWARD_DRAG,
    async (
      event,
      items: Array<{
        mode: 'managed' | 'shortcut';
        assetSha256: string | null;
        fileExt: string;
        shortcutPath: string | null;
        name: string;
      }>
    ) => {
      const files: string[] = [];
      let batchTempDir: string | undefined;
      for (const item of items) {
        if (item.mode === 'managed' && item.assetSha256) {
          const p = ctx.workspace.imageStore.findVaultAssetPath(item.assetSha256, item.fileExt);
          if (p && fs.existsSync(p)) {
            try {
              const staged = ctx.workspace.imageStore.stageVaultFileForOutwardDrag(p, item.name, batchTempDir);
              batchTempDir = staged.tempDir;
              files.push(staged.stagedPath);
            } catch {
              files.push(p);
            }
          }
        } else if (item.mode === 'shortcut' && item.shortcutPath && fs.existsSync(item.shortcutPath)) {
          files.push(item.shortcutPath);
        }
      }
      if (files.length === 0) {
        if (batchTempDir) {
          try {
            fs.rmSync(batchTempDir, { recursive: true, force: true });
          } catch {
            // ignore
          }
        }
        return;
      }

      // Windows Electron OLE `startDrag` silently aborts if given `nativeImage.createEmpty()`.
      let icon = nativeImage.createEmpty();
      try {
        icon = await app.getFileIcon(files[0], { size: 'normal' });
      } catch {
        // fallback below
      }
      if (icon.isEmpty()) {
        icon = nativeImage.createFromBitmap(Buffer.alloc(16 * 16 * 4, 220), { width: 16, height: 16 });
      }

      // Keep overlay window shown (NEVER win.hide() mid-drag!) while fading opacity to 0 + click-through
      const overlayWin = ctx.overlay.getWindow();
      const senderWin = BrowserWindow.fromWebContents(event.sender);
      const isOverlaySender = Boolean(overlayWin && senderWin && overlayWin.id === senderWin.id);
      if (isOverlaySender && overlayWin && !overlayWin.isDestroyed()) {
        overlayWin.setOpacity(0);
        overlayWin.setIgnoreMouseEvents(true);
      }
      try {
        if (files.length === 1) {
          event.sender.startDrag({ file: files[0], icon });
        } else {
          event.sender.startDrag({ file: files[0], files, icon });
        }
      } finally {
        if (isOverlaySender && overlayWin && !overlayWin.isDestroyed()) {
          // Hide FIRST while still transparent so restoring opacity=1 never flashes white!
          ctx.overlay.hide({ restoreFocus: false, fastFade: true });
          overlayWin.setIgnoreMouseEvents(false);
          overlayWin.setOpacity(1);
        }
        if (batchTempDir) {
          const dirToClean = batchTempDir;
          // Delay cleanup briefly so target apps finishing asynchronous OLE drop reads still see the staged file
          const cleanupTimer = setTimeout(() => {
            try {
              fs.rmSync(dirToClean, { recursive: true, force: true });
            } catch {
              // ignore locked temp file
            }
          }, 30_000);
          cleanupTimer.unref?.();
        }
      }
    }
  );

  const resolveAuthorizedFileBoardItem = (cardId: string, itemId: string) => {
    const card = ctx.workspace.getCard(cardId);
    if (!card || card.cardType !== 'file_board') return null;
    const payload = card.typePayload as { items?: Array<{
      id: string;
      mode: 'managed' | 'shortcut' | 'url';
      assetSha256: string | null;
      fileExt: string;
      shortcutPath: string | null;
      webUrl: string | null;
      name: string;
    }> } | null;
    if (!payload || !Array.isArray(payload.items)) return null;
    return payload.items.find((i) => i.id === itemId) ?? null;
  };

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_OPEN_ITEM,
    async (_e, req: { cardId: string; itemId: string }) => {
      if (!req?.cardId || !req?.itemId) {
        return { ok: false, error: 'Invalid File Board item reference.' };
      }
      const item = resolveAuthorizedFileBoardItem(req.cardId, req.itemId);
      if (!item) {
        return { ok: false, error: 'File Board item was not found.' };
      }
      if (item.mode === 'url' && item.webUrl) {
        const v = validateLauncherUrlTarget(item.webUrl);
        if (!v.ok) return { ok: false, error: v.error };
        await shell.openExternal(v.url);
        return { ok: true };
      }
      const targetPath =
        item.mode === 'managed' && item.assetSha256
          ? await ctx.workspace.imageStore.findVaultAssetPathAsync(item.assetSha256, item.fileExt)
          : item.shortcutPath;
      if (!targetPath) {
        return { ok: false, error: 'Staged file was not found on this PC.' };
      }
      try {
        await fs.promises.access(targetPath);
      } catch {
        return { ok: false, error: 'Staged file was not found on this PC.' };
      }
      const errMsg = await shell.openPath(targetPath);
      return errMsg ? { ok: false, error: errMsg } : { ok: true };
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_PREVIEW_ITEM,
    async (_e, req: { cardId: string; itemId: string }) => {
      if (!req?.cardId || !req?.itemId) {
        return { ok: false, error: 'Invalid File Board item reference.' };
      }
      const item = resolveAuthorizedFileBoardItem(req.cardId, req.itemId);
      if (!item || item.mode === 'url') {
        return { ok: false, error: 'File Board item was not found.' };
      }
      const targetPath =
        item.mode === 'managed' && item.assetSha256
          ? await ctx.workspace.imageStore.findVaultAssetPathAsync(item.assetSha256, item.fileExt)
          : item.shortcutPath;
      if (!targetPath) {
        return { ok: false, error: 'Staged file was not found on this PC.' };
      }
      try {
        const stat = await fs.promises.stat(targetPath);
        if (!stat.isFile()) {
          return { ok: true, kind: 'unsupported' as const, byteSize: 0 };
        }
        const ext = (item.fileExt || path.extname(targetPath).replace(/^\./, '')).toLowerCase();
        const imageMimes: Record<string, string> = {
          png: 'image/png',
          jpg: 'image/jpeg',
          jpeg: 'image/jpeg',
          gif: 'image/gif',
          webp: 'image/webp',
          bmp: 'image/bmp',
          svg: 'image/svg+xml',
        };
        if (imageMimes[ext]) {
          if (stat.size > 10 * 1024 * 1024) {
            return { ok: false, error: 'Image is larger than 10 MB preview limit. Use Open instead.' };
          }
          const buf = await fs.promises.readFile(targetPath);
          return {
            ok: true,
            kind: 'image' as const,
            dataUrl: `data:${imageMimes[ext]};base64,${buf.toString('base64')}`,
            byteSize: stat.size,
          };
        }
        if (ext === 'pdf') {
          if (stat.size > 12 * 1024 * 1024) {
            return { ok: false, error: 'PDF is larger than 12 MB preview limit. Use Open instead.' };
          }
          const buf = await fs.promises.readFile(targetPath);
          return {
            ok: true,
            kind: 'pdf' as const,
            pdfBase64: buf.toString('base64'),
            byteSize: stat.size,
          };
        }
        const textExts = new Set([
          'txt', 'md', 'markdown', 'json', 'yaml', 'yml', 'toml', 'xml', 'csv', 'tsv', 'log', 'env',
          'ts', 'tsx', 'js', 'jsx', 'mjs', 'cjs', 'swift', 'py', 'rb', 'rs', 'go', 'java', 'kt',
          'c', 'h', 'cpp', 'hpp', 'cs', 'php', 'sh', 'bash', 'zsh', 'ps1', 'sql', 'html', 'css', 'scss',
        ]);
        if (textExts.has(ext)) {
          const maxBytes = 256 * 1024;
          const fh = await fs.promises.open(targetPath, 'r');
          try {
            const readLen = Math.min(stat.size, maxBytes);
            const buf = Buffer.alloc(readLen);
            const { bytesRead } = await fh.read(buf, 0, readLen, 0);
            const actual = buf.subarray(0, bytesRead);
            // Reject disguised binary files containing NUL bytes in the leading 8 KB probe window
            const probeEnd = Math.min(actual.length, 8192);
            for (let i = 0; i < probeEnd; i++) {
              if (actual[i] === 0) {
                return { ok: true, kind: 'unsupported' as const, byteSize: stat.size };
              }
            }
            return {
              ok: true,
              kind: 'text' as const,
              text: actual.toString('utf8'),
              truncated: stat.size > maxBytes,
              byteSize: stat.size,
            };
          } finally {
            await fh.close();
          }
        }
        return { ok: true, kind: 'unsupported' as const, byteSize: stat.size };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : 'Unable to preview file.' };
      }
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.LAUNCHER_EXECUTE,
    async (_e, req: { kind: 'url' | 'open_target'; target: string }) => {
      if (req.kind === 'url') {
        const v = validateLauncherUrlTarget(req.target);
        if (!v.ok) return { ok: false, error: v.error };
        await shell.openExternal(v.url);
        return { ok: true };
      }
      const expanded = req.target.trim().replace(/^~(?=$|[\\/])/, os.homedir());
      if (!expanded || !fs.existsSync(expanded)) {
        return { ok: false, error: `Path not found on this PC: ${req.target}` };
      }
      const errMsg = await shell.openPath(expanded);
      return errMsg ? { ok: false, error: errMsg } : { ok: true };
    }
  );

  ipcMain.handle(IPC_CHANNELS.PIN_UNPIN_ALL, () => {
    ctx.pinned?.unpinAll();
  });

  // MARK: - Wave 3 Bundled Starter Boards (`EXP10`, `OQ-FLOW-05`)

  ipcMain.handle(IPC_CHANNELS.STARTER_INSTALL_BOARD, async (_e, filename: string) => {
    try {
      const safeName = path.basename(filename);
      if (!safeName.endsWith('.summon.json')) {
        return { ok: false, error: 'Invalid starter board filename.' };
      }
      const candidates = [
        path.join(process.resourcesPath ?? '', 'starter-boards', safeName),
        path.resolve(__dirname, '../../resources/starter-boards', safeName),
        path.resolve(__dirname, '../../../resources/starter-boards', safeName),
      ];
      const found = candidates.find((p) => fs.existsSync(p));
      if (!found) {
        return { ok: false, error: `Bundled starter board '${safeName}' not found.` };
      }
      const bytes = await fs.promises.readFile(found);
      const payload = inspectImportBytes(bytes);
      const result = ctx.workspace.commitValidatedImport(payload, {
        mode: 'importAsNewProfiles',
        importCustomThemes: true,
        applyImportedActiveTheme: false,
      });
      ctx.rebuildTrayMenu();
      ctx.sync?.scheduleDebouncedSync();
      return { ok: true, result };
    } catch (err) {
      return {
        ok: false,
        error: err instanceof Error ? err.message : 'Failed to install starter board.',
        ...(err instanceof WorkspaceExchangeError && err.planLimitViolation
          ? { planLimitViolation: err.planLimitViolation }
          : {}),
      };
    }
  });
}

/**
 * Extracts local file paths copied in Windows Explorer (`CF_HDROP` / `FileNameW`) or POSIX file managers
 * (`text/uri-list`) so Ctrl+V onto a File Board stages copied files natively.
 */
function readClipboardFilePaths(): string[] {
  const results: string[] = [];
  const seen = new Set<string>();
  const add = (p: string) => {
    const trimmed = p.trim();
    if (trimmed && !seen.has(trimmed)) {
      seen.add(trimmed);
      results.push(trimmed);
    }
  };

  try {
    // 1. Windows multi-file Explorer copy (`CF_HDROP` DROPFILES header = 20 bytes)
    const hdrop = clipboard.readBuffer('CF_HDROP');
    if (hdrop && hdrop.byteLength > 20) {
      const offset = hdrop.readUInt32LE(0);
      const isWide = hdrop.readUInt32LE(16) !== 0;
      if (offset >= 20 && offset < hdrop.byteLength) {
        const body = hdrop.subarray(offset);
        const decoded = isWide ? body.toString('utf16le') : body.toString('latin1');
        for (const segment of decoded.split('\0')) {
          if (!segment) break;
          add(segment);
        }
      }
    }
  } catch {
    // Ignore unsupported clipboard format
  }

  if (results.length === 0) {
    try {
      const fileNameW = clipboard.readBuffer('FileNameW');
      if (fileNameW && fileNameW.byteLength >= 2) {
        const decoded = fileNameW.toString('utf16le').replace(/\0+$/, '');
        if (decoded) add(decoded);
      }
    } catch {
      // Ignore unsupported clipboard format
    }
  }

  if (results.length === 0) {
    try {
      const uriBuf = clipboard.readBuffer('text/uri-list');
      if (uriBuf && uriBuf.byteLength > 0) {
        for (const line of uriBuf.toString('utf8').split(/\r?\n/)) {
          const trimmed = line.trim();
          if (!trimmed || trimmed.startsWith('#') || !trimmed.toLowerCase().startsWith('file://')) continue;
          try {
            add(fileURLToPath(trimmed));
          } catch {
            // Skip invalid file URI
          }
        }
      }
    } catch {
      // Ignore unsupported clipboard format
    }
  }

  return results;
}
