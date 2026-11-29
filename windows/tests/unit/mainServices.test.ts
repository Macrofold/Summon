import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AutoPasteService } from '../../src/main/autoPasteService';
import { isOAuthOrPopupRequest, resolveBrowserNavigationInput } from '../../src/main/browserManager';
import { ClipboardService } from '../../src/main/clipboardService';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { Osc633ProcessParser, PtyProcessLike, TerminalManager } from '../../src/main/terminalManager';
import { WindowsNativeBridge, collectDescendants } from '../../src/main/win32Native';
import { WorkspaceController } from '../../src/main/workspaceController';
import { WorkspaceDeltaEvent } from '../../src/shared/ipcContract';
import { newUpperUUID } from '../../src/shared/types';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-svc-test-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    fs.rmSync(tempDirs.pop()!, { recursive: true, force: true });
  }
});

function createMockWin32(overrides: Partial<WindowsNativeBridge> = {}): WindowsNativeBridge {
  return {
    isNativeWindows: true,
    getForegroundWindow: () => 1234n,
    isWindow: () => true,
    isWindowElevated: () => false,
    restoreForegroundWindow: vi.fn(() => true),
    sendCtrlV: vi.fn(() => true),
    getClipboardSequenceNumber: () => 42,
    listDescendantProcesses: () => [],
    ...overrides,
  };
}

describe('Main Process Services (WorkspaceController, Clipboard, Auto-Paste/UIPI, Terminal, Browser)', () => {
  it('WorkspaceController broadcasts semantic deltas, enforces backlink delete guard, and prunes orphan overrides', () => {
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));
    const deltas: WorkspaceDeltaEvent[] = [];
    controller.subscribeDelta((d) => deltas.push(d));

    const child = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Child',
    });
    const parent = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Parent',
    });
    controller.applyMutation({
      type: 'updateCard',
      cardId: parent.createdCardId!,
      patch: {
        segments: [
          { type: 'text', text: 'Uses ' },
          { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: child.createdCardId! } },
        ],
      },
    });
    controller.applyMutation({
      type: 'setCardLocalOverride',
      cardId: child.createdCardId!,
      override: { terminalDirectoryOverride: 'D:\\temp' },
    });

    // Unforced delete rejected because Parent references Child
    const blocked = controller.applyMutation({
      type: 'deleteCard',
      cardId: child.createdCardId!,
      forceRemoveReferences: false,
    });
    expect(blocked.ok).toBe(false);

    // Forced delete removes Child, strips Parent's pill, and prunes Child's local override
    const forced = controller.applyMutation({
      type: 'deleteCard',
      cardId: child.createdCardId!,
      forceRemoveReferences: true,
    });
    expect(forced.ok).toBe(true);
    expect(controller.getCard(parent.createdCardId!)?.segments).toEqual([{ type: 'text', text: 'Uses ' }]);
    expect(controller.getLocalSettings().cardLocalOverrides[child.createdCardId!]).toBeUndefined();
    expect(deltas.some((d) => d.kind === 'cardDeleted' && d.cardId === child.createdCardId)).toBe(true);
  });

  it('ClipboardService verifies Main-RAM fragment via GetClipboardSequenceNumber + SHA-256 and degrades cleanly on external copy', () => {
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));
    const profileId = controller.getActiveProfileId();
    const c1 = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Target',
    }).createdCardId!;
    const c2 = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Editor',
    }).createdCardId!;

    let osText = '';
    let seq = 10;
    const win32 = createMockWin32({ getClipboardSequenceNumber: () => seq });
    const svc = new ClipboardService(
      {
        readText: () => osText,
        writeText: (t) => {
          osText = t;
          seq += 1;
        },
      },
      win32
    );

    const origOcc = newUpperUUID();
    svc.writeEditorSelection({
      plainText: 'Hello world',
      profileId,
      segments: [
        { type: 'text', text: 'Hello ' },
        { type: 'reference', reference: { occurrenceId: origOcc, targetCardId: c1 } },
      ],
    });

    // Matching sequence + hash returns structured segments with fresh occurrenceId
    const samePaste = svc.readPastePayload(profileId, c2, controller.getCardsById());
    expect(samePaste.mode).toBe('segments');
    if (samePaste.mode === 'segments' && samePaste.segments?.[1].type === 'reference') {
      expect(samePaste.segments[1].reference.targetCardId).toBe(c1);
      expect(samePaste.segments[1].reference.occurrenceId).not.toBe(origOcc);
    }

    // Pasting into self (`c1`) fails cycle validation and degrades cleanly to plain text
    const selfPaste = svc.readPastePayload(profileId, c1, controller.getCardsById());
    expect(selfPaste.mode).toBe('plainText');
    expect(selfPaste.rejectedReason).toContain('cannot reference itself');

    // External app modifies OS clipboard (sequence increments) -> never returns stale live pills
    seq += 1;
    osText = 'External text';
    const extPaste = svc.readPastePayload(profileId, c2, controller.getCardsById());
    expect(extPaste).toEqual({ mode: 'plainText', plainText: 'External text' });
  });

  it('AutoPasteService handles normal Ctrl+V, Alt+Click skip, UIPI elevated fallback toast & re-summon race guard', async () => {
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));
    const profileId = controller.getActiveProfileId();
    const cardId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Prompt',
    }).createdCardId!;
    controller.applyMutation({
      type: 'updateCard',
      cardId,
      patch: { segments: [{ type: 'text', text: 'Hello from Summon' }] },
    });

    let osText = '';
    const hideOverlay = vi.fn(async () => undefined);
    const showElevatedToast = vi.fn();
    let elevated = false;
    let token = 1;

    const win32 = createMockWin32({ isWindowElevated: () => elevated });
    const clipboard = new ClipboardService(
      { readText: () => osText, writeText: (t) => { osText = t; } },
      win32
    );

    const service = new AutoPasteService({
      clipboard,
      win32,
      getCardsSnapshot: () => controller.getCardsById(),
      isAutoPasteEnabled: () => true,
      isReducedMotion: () => true,
      getPreviousHwnd: () => 5555n,
      getOwnHwnds: () => new Set([9999n]),
      getInvocationToken: () => token,
      hideOverlay,
      showElevatedToast,
      delay: async () => undefined,
    });

    // 1. Normal non-elevated target -> restores HWND + SendInput Ctrl+V
    const normalRes = await service.copySnippetAndDismiss({ cardId, profileId, skipAutoPaste: false });
    expect(normalRes).toEqual({ ok: true, didAutoPaste: true, elevatedTargetFallback: false });
    expect(osText).toBe('Hello from Summon');
    expect(win32.sendCtrlV).toHaveBeenCalledTimes(1);

    // 2. Alt+Click -> copies & dismisses with focus restore, zero Ctrl+V
    const altRes = await service.copySnippetAndDismiss({ cardId, profileId, skipAutoPaste: true });
    expect(altRes).toEqual({ ok: true, didAutoPaste: false, elevatedTargetFallback: false });
    expect(win32.sendCtrlV).toHaveBeenCalledTimes(1);

    // 3. Elevated Administrator target (UIPI) -> NEVER sends Ctrl+V, triggers silent toast!
    elevated = true;
    const uipiRes = await service.copySnippetAndDismiss({ cardId, profileId, skipAutoPaste: false });
    expect(uipiRes).toEqual({ ok: true, didAutoPaste: false, elevatedTargetFallback: true });
    expect(showElevatedToast).toHaveBeenCalledTimes(1);
    expect(win32.sendCtrlV).toHaveBeenCalledTimes(1);

    // 4. Re-summon race guard during fade-out -> aborts focus/Ctrl+V cleanly
    elevated = false;
    const raceService = new AutoPasteService({
      clipboard,
      win32,
      getCardsSnapshot: () => controller.getCardsById(),
      isAutoPasteEnabled: () => true,
      isReducedMotion: () => false,
      getPreviousHwnd: () => 5555n,
      getOwnHwnds: () => new Set([9999n]),
      getInvocationToken: () => token,
      hideOverlay: async () => {
        token += 1; // Simulate user re-summoning during fade-out
      },
      showElevatedToast,
      delay: async () => undefined,
    });
    const raceRes = await raceService.copySnippetAndDismiss({ cardId, profileId, skipAutoPaste: false });
    expect(raceRes.didAutoPaste).toBe(false);
    expect(win32.sendCtrlV).toHaveBeenCalledTimes(1);
  });

  it('TerminalManager handles always-cd idle lock, Win32 descendant filtering, EXP-W1-WSL-PROC OSC 633 & tree kill', () => {
    // 1. ConPTY plumbing filtering
    const descendants = collectDescendants(100, [
      { pid: 100, parentPid: 1, exeName: 'pwsh.exe' },
      { pid: 101, parentPid: 100, exeName: 'conhost.exe' },
      { pid: 102, parentPid: 100, exeName: 'OpenConsole.exe' },
      { pid: 103, parentPid: 100, exeName: 'node.exe' },
    ]);
    expect(descendants.map((d) => d.exeName)).toEqual(['node.exe']);

    // 2. EXP-W1-WSL-PROC streaming OSC 633 parser across chunk splits
    const osc = new Osc633ProcessParser();
    const p1 = osc.feed('user@wsl:~$ \x1b]633;C;npm run ');
    expect(p1.cleanedChunk).toBe('user@wsl:~$ ');
    expect(p1.running).toBe(false);
    const p2 = osc.feed('dev\x07Server listening\r\n');
    expect(p2.cleanedChunk).toBe('Server listening\r\n');
    expect(p2.running).toBe(true);
    expect(p2.processName).toBe('npm');
    const p3 = osc.feed('\x1b]633;D;0\x07user@wsl:~$ ');
    expect(p3.cleanedChunk).toBe('user@wsl:~$ ');
    expect(p3.running).toBe(false);
    expect(p3.processName).toBeNull();

    // 3. TerminalManager mock PTY lifecycle + always-cd + idle lock + replay buffer
    const writes: string[] = [];
    const killedPids: number[] = [];
    const listeners: Array<(d: string) => void> = [];
    let runningDescendants: Array<{ pid: number; parentPid: number; exeName: string }> = [];

    const mockPty: PtyProcessLike = {
      pid: 777,
      write: (d) => writes.push(d),
      resize: vi.fn(),
      kill: vi.fn(),
      onData: (cb) => {
        listeners.push(cb);
        return { dispose: () => undefined };
      },
      onExit: () => ({ dispose: () => undefined }),
    };

    const manager = new TerminalManager({
      win32: createMockWin32({ listDescendantProcesses: () => runningDescendants }),
      callbacks: {
        onData: () => undefined,
        onProcessState: () => undefined,
        onExited: () => undefined,
      },
      spawner: () => mockPty,
      shellDiscovery: () => [
        { id: 'powershell', label: 'PowerShell 7', kind: 'powershell', executable: 'pwsh.exe', args: [] },
      ],
      killProcessTree: (pid) => killedPids.push(pid),
    });

    const startRes = manager.ensureStarted({
      cardId: 'CARD-1',
      effectiveDirectory: os.homedir(),
      effectiveShell: 'powershell',
      cols: 90,
      rows: 24,
    });
    expect(startRes.ok).toBe(true);
    for (const cb of listeners) cb('PS> ready\r\n');

    // Re-attach returns replay buffer without restarting
    const reattach = manager.ensureStarted({
      cardId: 'CARD-1',
      effectiveDirectory: os.homedir(),
      effectiveShell: 'powershell',
      cols: 100,
      rows: 30,
    });
    expect(reattach.replayBuffer).toBe('PS> ready\r\n');

    // Idle click sends always-cd + command
    const runIdle = manager.runIfIdle({
      cardId: 'CARD-1',
      effectiveDirectory: 'C:\\Work\\App',
      effectiveShell: 'powershell',
      command: 'npm test',
    });
    expect(runIdle).toEqual({ ok: true, busy: false });
    expect(writes[0]).toContain("Set-Location -LiteralPath 'C:\\Work\\App'");
    expect(writes[0]).toContain('npm test');

    // Busy click is safely ignored when child process exists
    runningDescendants = [{ pid: 888, parentPid: 777, exeName: 'node.exe' }];
    const runBusy = manager.runIfIdle({
      cardId: 'CARD-1',
      effectiveDirectory: 'C:\\Work\\App',
      effectiveShell: 'powershell',
      command: 'npm test',
    });
    expect(runBusy).toEqual({ ok: true, busy: true });
    expect(writes).toHaveLength(1);

    manager.terminate('CARD-1');
    expect(killedPids).toEqual([777]);
  });

  it('BrowserManager smart URL resolver & OAuth popup detector behave identically to macOS spec', () => {
    expect(resolveBrowserNavigationInput('localhost:3000')).toBe('http://localhost:3000');
    expect(resolveBrowserNavigationInput('127.0.0.1:8080/health')).toBe('http://127.0.0.1:8080/health');
    expect(resolveBrowserNavigationInput('github.com/openai')).toBe('https://github.com/openai');
    expect(resolveBrowserNavigationInput('how to center a div')).toBe(
      'https://www.google.com/search?q=how%20to%20center%20a%20div'
    );

    expect(isOAuthOrPopupRequest({ url: 'https://accounts.google.com/o/oauth2/v2/auth' })).toBe(true);
    expect(isOAuthOrPopupRequest({ url: 'https://github.com/login/oauth/authorize' })).toBe(true);
    expect(
      isOAuthOrPopupRequest({ url: 'https://example.com/auth', disposition: 'new-window', features: 'width=500,height=600' })
    ).toBe(true);
    expect(
      isOAuthOrPopupRequest({ url: 'https://developer.mozilla.org/en-US/', disposition: 'foreground-tab', features: '' })
    ).toBe(false);
  });
});
