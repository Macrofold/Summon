// Centralized typed ipcMain.handle registration and multi-window event broadcast wiring.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { BrowserWindow, dialog, ipcMain, nativeImage, shell } from 'electron';
import {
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
import { PinnedWindowManager } from './pinnedWindowManager';
import { WindowsAIAgentRegistry } from './ai/aiAgentRegistry';
import { WindowsAITaskManager } from './ai/aiTaskManager';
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

  const withAuxiliaryModal = async <T>(fn: () => Promise<T>): Promise<T> => {
    ctx.overlay.setAuxiliaryModalOpen(true);
    try {
      return await fn();
    } finally {
      ctx.overlay.setAuxiliaryModalOpen(false);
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

  ipcMain.handle(IPC_CHANNELS.OVERLAY_OPEN_SETTINGS, () => {
    ctx.settingsWindow.open();
  });

  ipcMain.handle(IPC_CHANNELS.OVERLAY_SET_AUXILIARY_MODAL, (_e, open: boolean) => {
    ctx.overlay.setAuxiliaryModalOpen(Boolean(open));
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
    const res = ctx.pinned.pinCard(cardId);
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

  // MARK: - Terminal PTY

  ipcMain.handle(IPC_CHANNELS.TERM_ENSURE_STARTED, async (_e, cfg: TerminalStartConfig) => {
    await ctx.terminal.listAvailableShellsAsync(false);
    return ctx.terminal.ensureStarted(cfg);
  });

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
    (_e, cardId: string, url: string, viewportRect: StoredRect) =>
      ctx.browser.expand(cardId, url, viewportRect)
  );

  ipcMain.handle(IPC_CHANNELS.BROWSER_UPDATE_BOUNDS, (_e, cardId: string, viewportRect: StoredRect) => {
    ctx.browser.updateBounds(cardId, viewportRect);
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

  ipcMain.handle(IPC_CHANNELS.BROWSER_OPEN_EXTERNAL, (_e, url: string) =>
    ctx.browser.openExternal(url)
  );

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
        return { ok: false, error: err instanceof Error ? err.message : String(err) };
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

  ipcMain.handle(IPC_CHANNELS.AI_GET_REGISTRY, () => ctx.aiRegistry?.getSnapshot() ?? null);
  ipcMain.handle(IPC_CHANNELS.AI_REFRESH_REGISTRY, async () =>
    ctx.aiRegistry?.refreshAll(ctx.workspace.getLocalSettings().customCLIAgents) ?? null
  );
  ipcMain.handle(IPC_CHANNELS.AI_SAVE_API_KEY, (_e, providerId: string, apiKey: string) =>
    ctx.aiRegistry?.saveApiKey(providerId, apiKey) ?? false
  );
  ipcMain.handle(
    IPC_CHANNELS.AI_SET_ENDPOINTS,
    (_e, opts: { ollamaBaseURL?: string; customOpenAIBaseURL?: string }) => {
      if (opts?.ollamaBaseURL) ctx.aiRegistry?.setOllamaBaseURL(opts.ollamaBaseURL);
      if (opts?.customOpenAIBaseURL) ctx.aiRegistry?.setCustomOpenAIBaseURL(opts.customOpenAIBaseURL);
    }
  );
  ipcMain.handle(IPC_CHANNELS.AI_LIST_WORKTREES, () =>
    ctx.aiTaskManager?.worktreeManager.listManagedWorktreeDirs() ?? []
  );
  ipcMain.handle(IPC_CHANNELS.AI_TASK_GET_ALL_STATES, () => ctx.aiTaskManager?.getAllStates() ?? {});
  ipcMain.handle(IPC_CHANNELS.AI_TASK_START, async (_e, cardId: string, resolvedPrompt: string) => {
    const card = ctx.workspace.getCard(cardId);
    if (!card || !ctx.aiTaskManager) return null;
    const override = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.terminalDirectoryOverride ?? null;
    return ctx.aiTaskManager.startRun(card, resolvedPrompt, override);
  });
  ipcMain.handle(IPC_CHANNELS.AI_TASK_FOLLOW_UP, async (_e, cardId: string, text: string) => {
    const card = ctx.workspace.getCard(cardId);
    if (!card || !ctx.aiTaskManager) return null;
    const override = ctx.workspace.getLocalSettings().cardLocalOverrides[cardId]?.terminalDirectoryOverride ?? null;
    return ctx.aiTaskManager.sendFollowUp(card, text, override);
  });
  ipcMain.handle(
    IPC_CHANNELS.AI_TASK_RESPOND_APPROVAL,
    (_e, cardId: string, requestId: string, allow: boolean) => {
      ctx.aiTaskManager?.respondToApproval(cardId, requestId, allow);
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
    ): Promise<{ ok: boolean; item?: FileBoardItem; error?: string }> => {
      try {
        const stat = fs.statSync(req.filePath);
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
        if (stat.size > MANAGED_VAULT_MAX_FILE_BYTES) {
          return {
            ok: false,
            error: `“${name}” exceeds the 25 MB Managed Vault limit. Switch default storage to Local Shortcut to link it without copying.`,
          };
        }
        if (stat.size > req.remainingBoardVaultBytes) {
          return {
            ok: false,
            error: `“${name}” would exceed the 100 MB Managed Vault budget for this File Board.`,
          };
        }
        const bytes = fs.readFileSync(req.filePath);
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
    IPC_CHANNELS.FILE_BOARD_START_OUTWARD_DRAG,
    (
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
      for (const item of items) {
        if (item.mode === 'managed' && item.assetSha256) {
          const p = ctx.workspace.imageStore.findVaultAssetPath(item.assetSha256, item.fileExt);
          if (p && fs.existsSync(p)) files.push(p);
        } else if (item.mode === 'shortcut' && item.shortcutPath && fs.existsSync(item.shortcutPath)) {
          files.push(item.shortcutPath);
        }
      }
      if (files.length === 0) return;

      // Keep overlay window shown (NEVER win.hide() mid-drag!) while fading opacity to 0 + click-through
      const overlayWin = ctx.overlay.getWindow();
      if (overlayWin && !overlayWin.isDestroyed()) {
        overlayWin.setOpacity(0);
        overlayWin.setIgnoreMouseEvents(true);
      }
      try {
        const icon = nativeImage.createEmpty();
        if (files.length === 1) {
          event.sender.startDrag({ file: files[0], icon });
        } else {
          event.sender.startDrag({ file: files[0], files, icon });
        }
      } finally {
        if (overlayWin && !overlayWin.isDestroyed()) {
          overlayWin.setIgnoreMouseEvents(false);
          overlayWin.setOpacity(1);
          ctx.overlay.hide({ restoreFocus: false, fastFade: true });
        }
      }
    }
  );

  ipcMain.handle(
    IPC_CHANNELS.FILE_BOARD_OPEN_ITEM,
    async (
      _e,
      item: {
        mode: 'managed' | 'shortcut' | 'url';
        assetSha256: string | null;
        fileExt: string;
        shortcutPath: string | null;
        webUrl: string | null;
      }
    ) => {
      if (item.mode === 'url' && item.webUrl) {
        const v = validateLauncherUrlTarget(item.webUrl);
        if (!v.ok) return { ok: false, error: v.error };
        await shell.openExternal(v.url);
        return { ok: true };
      }
      const targetPath =
        item.mode === 'managed' && item.assetSha256
          ? ctx.workspace.imageStore.findVaultAssetPath(item.assetSha256, item.fileExt)
          : item.shortcutPath;
      if (!targetPath || !fs.existsSync(targetPath)) {
        return { ok: false, error: 'Staged file was not found on this PC.' };
      }
      const errMsg = await shell.openPath(targetPath);
      return errMsg ? { ok: false, error: errMsg } : { ok: true };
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
      const bytes = fs.readFileSync(found);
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
      return { ok: false, error: err instanceof Error ? err.message : 'Failed to install starter board.' };
    }
  });
}
