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
import { buildSearchIndex, searchIndexedCards } from '../../src/shared/searchEngine';
import { segmentsToTiptapInlineNodes, tiptapDocToSegments } from '../../src/shared/tiptapCodec';
import { Card, newUpperUUID } from '../../src/shared/types';
import {
  buildBacklinksForProfile,
  getSortedBacklinksForCard,
  updateBacklinksOnCardChange,
  upsertInSearchIndex,
} from '../../src/renderer/store/useCanvasStore';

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

  it('WorkspaceController.updateCard rejects self-refs, indirect cycles, missing & cross-profile refs and supports unbounded zIndex', () => {
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));

    const aId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Card A',
    }).createdCardId!;
    const bId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Card B',
    }).createdCardId!;

    // Valid A -> B succeeds
    expect(
      controller.applyMutation({
        type: 'updateCard',
        cardId: aId,
        patch: {
          segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: bId } }],
        },
      }).ok
    ).toBe(true);

    // Self-reference A -> A rejected at Main boundary
    const selfRes = controller.applyMutation({
      type: 'updateCard',
      cardId: aId,
      patch: {
        segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: aId } }],
      },
    });
    expect(selfRes.ok).toBe(false);

    // Cycle B -> A rejected at Main boundary
    const cycleRes = controller.applyMutation({
      type: 'updateCard',
      cardId: bId,
      patch: {
        segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: aId } }],
      },
    });
    expect(cycleRes.ok).toBe(false);
    expect(controller.getCard(bId)?.segments).toEqual([]);

    // Missing target rejected
    const missingRes = controller.applyMutation({
      type: 'updateCard',
      cardId: bId,
      patch: {
        segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: newUpperUUID() } }],
      },
    });
    expect(missingRes.ok).toBe(false);

    // Cross-profile reference rejected
    controller.applyMutation({
      type: 'createProfile',
      name: 'Other Profile',
      usableSize: { width: 1280, height: 800 },
    });
    const otherId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Other Card',
    }).createdCardId!;
    const crossRes = controller.applyMutation({
      type: 'updateCard',
      cardId: otherId,
      patch: {
        segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: aId } }],
      },
    });
    expect(crossRes.ok).toBe(false);

    // Unbounded O(1) bringCardToFront ordering past 200 clicks
    for (let i = 0; i < 210; i++) {
      const target = i % 2 === 0 ? aId : bId;
      controller.applyMutation({ type: 'bringCardToFront', cardId: target });
    }
    const zA = controller.getCard(aId)!.zIndex;
    const zB = controller.getCard(bId)!.zIndex;
    expect(Math.max(zA, zB)).toBeGreaterThan(200);
    expect(zB).toBeGreaterThan(zA);
  });

  it('TerminalManager shares a single Win32 process snapshot across multiple native sessions per poll tick', () => {
    const snapshotAllProcesses = vi.fn(() => [
      { pid: 100, parentPid: 1, exeName: 'pwsh.exe' },
      { pid: 101, parentPid: 100, exeName: 'vite.exe' },
      { pid: 200, parentPid: 1, exeName: 'pwsh.exe' },
    ]);
    let nextPid = 100;
    const makePty = (): PtyProcessLike => {
      const pid = nextPid;
      nextPid += 100;
      return {
        pid,
        write: vi.fn(),
        resize: vi.fn(),
        kill: vi.fn(),
        onData: () => ({ dispose: () => undefined }),
        onExit: () => ({ dispose: () => undefined }),
      };
    };

    const manager = new TerminalManager({
      win32: createMockWin32({ snapshotAllProcesses }),
      callbacks: {
        onData: () => undefined,
        onProcessState: () => undefined,
        onExited: () => undefined,
      },
      spawner: makePty,
      shellDiscovery: () => [
        { id: 'powershell', label: 'PowerShell 7', kind: 'powershell', executable: 'pwsh.exe', args: [] },
      ],
    });

    manager.ensureStarted({ cardId: 'T1', effectiveDirectory: os.homedir(), effectiveShell: 'powershell', cols: 80, rows: 24 });
    manager.ensureStarted({ cardId: 'T2', effectiveDirectory: os.homedir(), effectiveShell: 'powershell', cols: 80, rows: 24 });

    manager.pollAllSessionsNow();
    expect(snapshotAllProcesses).toHaveBeenCalledTimes(1);
    expect(manager.getState('T1').running).toBe(true);
    expect(manager.getState('T1').processName).toBe('vite');
    expect(manager.getState('T2').running).toBe(false);

    manager.terminateAll();
  });

  it('useCanvasStore incremental searchIndex & backlinks skip sorts on geometry edits and preserve TipTap inline paste fidelity', () => {
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));
    const profileId = controller.getActiveProfileId();

    const alphaId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Alpha',
    }).createdCardId!;
    const gammaId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Gamma',
    }).createdCardId!;

    const cards = controller.getCardsById();
    const idx0 = buildSearchIndex(profileId, Object.values(cards));
    const alpha = cards[alphaId];

    // 1. Geometry / zIndex change preserves exact `searchIndex` reference identity (zero copy, zero sort)
    const movedAlpha: Card = { ...alpha, zIndex: 99, frame: { x: 400, y: 200, width: 220, height: 96 } };
    const idxAfterMove = upsertInSearchIndex(idx0, alpha, movedAlpha, profileId);
    expect(idxAfterMove).toBe(idx0);

    // 2. Rename binary-inserts into exact sorted order (`Gamma` -> `Beta`, placed after `Alpha`)
    const gamma = cards[gammaId];
    const renamedBeta: Card = { ...gamma, title: 'Beta' };
    const idxAfterRename = upsertInSearchIndex(idx0, gamma, renamedBeta, profileId);
    expect(idxAfterRename.map((e) => e.card.title)).toEqual(['Alpha', 'Beta']);

    // 3. Incremental backlinks stay exact and accelerate `searchIndexedCards` ancestor disabling
    let backlinks = buildBacklinksForProfile(profileId, cards);
    const updatedAlpha: Card = {
      ...alpha,
      segments: [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: gammaId } }],
    };
    backlinks = updateBacklinksOnCardChange(backlinks, alpha, updatedAlpha, profileId);
    const cardsAfterLink = { ...cards, [alphaId]: updatedAlpha };
    const sortedParents = getSortedBacklinksForCard(gammaId, backlinks, cardsAfterLink);
    expect(sortedParents.map((p) => p.parentCard.id)).toEqual([alphaId]);

    // Searching from `gammaId` with precomputed `backlinks` disables `alphaId` as a circular ancestor
    const idxLinked = upsertInSearchIndex(idx0, alpha, updatedAlpha, profileId);
    const mentionResults = searchIndexedCards('Alpha', profileId, idxLinked, gammaId, backlinks);
    expect(mentionResults[0].isSelectable).toBe(false);
    expect(mentionResults[0].disabledReason?.kind).toBe('circularReference');

    // 4. `segmentsToTiptapInlineNodes` preserves literal HTML tags & newlines losslessly
    const rawHtmlLine = '<script>alert(1)</script>\nconst x: Array<string> = [];';
    const inlineNodes = segmentsToTiptapInlineNodes([{ type: 'text', text: rawHtmlLine }]);
    const roundTripped = tiptapDocToSegments({ type: 'doc', content: [{ type: 'paragraph', content: inlineNodes }] });
    expect(roundTripped).toEqual([{ type: 'text', text: rawHtmlLine }]);
  });

  it('TerminalManager suppresses delayed WSL OSC 633 hook injection when runIfIdle sends input immediately', () => {
    vi.useFakeTimers();
    try {
      const writes: string[] = [];
      const mockPty: PtyProcessLike = {
        pid: 901,
        write: (d) => writes.push(d),
        resize: vi.fn(),
        kill: vi.fn(),
        onData: () => ({ dispose: () => undefined }),
        onExit: () => ({ dispose: () => undefined }),
      };
      const manager = new TerminalManager({
        win32: createMockWin32(),
        callbacks: {
          onData: () => undefined,
          onProcessState: () => undefined,
          onExited: () => undefined,
        },
        spawner: () => mockPty,
        shellDiscovery: () => [
          { id: 'wsl:Ubuntu', label: 'WSL — Ubuntu', kind: 'wsl', executable: 'wsl.exe', args: ['-d', 'Ubuntu'] },
        ],
        enableWslOsc633Experiment: true,
      });

      const res = manager.runIfIdle({
        cardId: 'WSL-1',
        effectiveDirectory: '/mnt/c/Work',
        effectiveShell: 'wsl:Ubuntu',
        command: 'npm run dev',
      });
      expect(res).toEqual({ ok: true, busy: false });
      expect(writes).toHaveLength(1);
      expect(writes[0]).toContain('npm run dev');

      // Advancing past the 250 ms WSL hook timer must NOT inject raw bash/zsh hook + `clear` into the running command
      vi.advanceTimersByTime(500);
      expect(writes).toHaveLength(1);
      manager.terminateAll();
    } finally {
      vi.useRealTimers();
    }
  });
});
