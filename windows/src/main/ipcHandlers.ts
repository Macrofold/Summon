// Centralized typed ipcMain.handle registration and multi-window event broadcast wiring.

import fs from 'node:fs';
import os from 'node:os';
import { BrowserWindow, dialog, ipcMain, shell } from 'electron';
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
import {
  buildExportJson,
  inspectImportFile,
  suggestedExportFilename,
} from './persistence/workspaceExchange';
import { SettingsWindowController } from './settingsWindow';
import { TerminalManager } from './terminalManager';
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
  broadcastToAllWindows: (channel: string, payload: unknown) => void;
  rebuildTrayMenu: () => void;
}

export function registerIpcHandlers(ctx: IpcWiringContext): void {
  const getParentForDialog = (): BrowserWindow | undefined => {
    const focused = BrowserWindow.getFocusedWindow();
    if (focused && !focused.isDestroyed()) return focused;
    return ctx.overlay.getWindow() ?? ctx.settingsWindow.getWindow() ?? undefined;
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

  // MARK: - Terminal PTY

  ipcMain.handle(IPC_CHANNELS.TERM_ENSURE_STARTED, (_e, cfg: TerminalStartConfig) =>
    ctx.terminal.ensureStarted(cfg)
  );

  ipcMain.handle(IPC_CHANNELS.TERM_RUN_IF_IDLE, (_e, req: TerminalRunRequest) =>
    ctx.terminal.runIfIdle(req)
  );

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

  ipcMain.handle(IPC_CHANNELS.TERM_RESTART, (_e, cfg: TerminalStartConfig) =>
    ctx.terminal.restart(cfg)
  );

  ipcMain.handle(IPC_CHANNELS.TERM_TERMINATE, (_e, cardId: string) => {
    ctx.terminal.terminate(cardId);
  });

  ipcMain.handle(IPC_CHANNELS.TERM_LIST_SHELLS, () => ctx.terminal.listAvailableShells(true));

  ipcMain.handle(IPC_CHANNELS.TERM_RESOLVE_CONFIG, (_e, cardId: string): ResolvedTerminalConfigResponse => {
    const homeDirectory = os.homedir();
    const card = ctx.workspace.getCard(cardId);
    const local = ctx.workspace.getLocalSettings();
    const override = local.cardLocalOverrides[cardId];
    const resolved = resolveEffectiveTerminalConfig(
      card ?? { terminalDirectory: '', terminalShell: null },
      override,
      {
        homeDirectory,
        defaultTerminalShell: local.defaultTerminalShell,
        directoryExists: (p) => {
          try {
            return fs.existsSync(p) && fs.statSync(p).isDirectory();
          } catch {
            return false;
          }
        },
        availableShellIds: ctx.terminal.getAvailableShellIdSet(),
        targetPlatform: process.platform === 'win32' ? 'win32' : 'posix',
      }
    );
    return { ...resolved, homeDirectory };
  });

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
      const parent = getParentForDialog();
      const res = await dialog.showOpenDialog(parent ?? (undefined as unknown as BrowserWindow), {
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
          const jsonText = buildExportJson({
            scope,
            profiles: ctx.workspace.getProfiles(),
            cards: Object.values(ctx.workspace.getCardsById()),
            portableSettings: ctx.workspace.getPortableSettings(),
            imageStore: ctx.workspace.imageStore,
            options,
          });
          const defaultFile = suggestedExportFilename(scope, profileName);
          const parent = getParentForDialog();
          const saveRes = await dialog.showSaveDialog(parent ?? (undefined as unknown as BrowserWindow), {
            title: scope.kind === 'workspace' ? 'Export Summon Workspace' : `Export Profile “${profileName ?? ''}”`,
            defaultPath: defaultFile,
            filters: [{ name: 'Summon Export', extensions: ['summon.json', 'json'] }],
          });
          if (saveRes.canceled || !saveRes.filePath) {
            return { ok: false, cancelled: true };
          }
          fs.writeFileSync(saveRes.filePath, jsonText, 'utf8');
          return { ok: true, filePath: saveRes.filePath };
        } catch (err) {
          return { ok: false, error: err instanceof Error ? err.message : String(err) };
        }
      });
    }
  );

  ipcMain.handle(IPC_CHANNELS.EXCHANGE_PICK_AND_INSPECT, async () => {
    return withAuxiliaryModal(async () => {
      const parent = getParentForDialog();
      const openRes = await dialog.showOpenDialog(parent ?? (undefined as unknown as BrowserWindow), {
        title: 'Import Summon Export (.summon.json)',
        properties: ['openFile'],
        filters: [{ name: 'Summon Export / JSON', extensions: ['json'] }],
      });
      if (openRes.canceled || openRes.filePaths.length === 0) {
        return { ok: false, cancelled: true };
      }
      try {
        const filePath = openRes.filePaths[0];
        const payload = inspectImportFile(filePath, {
          availableShellIds: ctx.terminal.getAvailableShellIdSet(),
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
        return { ok: true, result };
      } catch (err) {
        return { ok: false, error: err instanceof Error ? err.message : String(err) };
      }
    }
  );

  ipcMain.handle(IPC_CHANNELS.DIALOG_PICK_DIRECTORY, async (_e, defaultPath?: string) => {
    return withAuxiliaryModal(async () => {
      const parent = getParentForDialog();
      const res = await dialog.showOpenDialog(parent ?? (undefined as unknown as BrowserWindow), {
        title: 'Choose Working Directory',
        defaultPath: defaultPath && fs.existsSync(defaultPath) ? defaultPath : os.homedir(),
        properties: ['openDirectory'],
      });
      if (res.canceled || res.filePaths.length === 0) return null;
      return res.filePaths[0];
    });
  });
}
