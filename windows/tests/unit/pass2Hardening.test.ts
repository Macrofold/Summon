// Pass-2 Hardening Unit Tests (Windows):
// Covers ICON_REGISTRY completeness, npm `.cmd` shim resolution, Claude `control_response` wire schema,
// WindowsAuthSessionManager RAM caching, punctuation Win32 VK parsing, quoted CLI arg parsing,
// SQLite local-only card preservation on remote workspace delete, and human-readable Vault outward drag staging.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  buildClaudeControlResponseFrame,
  resolveNpmCmdShimToNode,
} from '../../src/main/ai/agentHarnessAdapters';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { WindowsAuthSessionManager } from '../../src/main/sync/authSession';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { ICON_REGISTRY } from '../../src/renderer/components/IconGlyph';
import { parseQuotedCliArgs } from '../../src/renderer/settings/AISettingsTab';
import { parseAcceleratorToWin32Vks } from '../../src/shared/crossPlatformAppCatalog';
import { ALL_CURATED_SYMBOLS } from '../../src/shared/iconCatalog';
import { STARTER_BOARDS } from '../../src/shared/starterBoards';
import { createFirstLaunchSnapshot, newUpperUUID } from '../../src/shared/types';

function collectRendererFiles(dir: string): string[] {
  const out: string[] = [];
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) out.push(...collectRendererFiles(full));
    else if (ent.name.endsWith('.ts') || ent.name.endsWith('.tsx')) out.push(full);
  }
  return out;
}

describe('Pass-2 Hardening (Windows)', () => {
  it('registers every Lucide icon used by renderer components, SYMBOL_CATALOG, and STARTER_BOARDS', () => {
    const requiredPass2Icons = [
      'MousePointerClick',
      'PinOff',
      'RotateCcw',
      'Eraser',
      'Rocket',
      'Lock',
      'LockOpen',
    ];
    for (const icon of requiredPass2Icons) {
      expect(ICON_REGISTRY[icon], `Missing icon ${icon} in ICON_REGISTRY`).toBeDefined();
    }

    for (const sym of ALL_CURATED_SYMBOLS) {
      expect(ICON_REGISTRY[sym.lucideName], `Missing catalog icon ${sym.lucideName}`).toBeDefined();
    }
    for (const board of STARTER_BOARDS) {
      expect(ICON_REGISTRY[board.iconName], `Missing starter board icon ${board.iconName}`).toBeDefined();
    }

    const rendererDir = path.resolve(__dirname, '../../src/renderer');
    const regex = /lucideName="([A-Za-z0-9]+)"/g;
    for (const file of collectRendererFiles(rendererDir)) {
      const text = fs.readFileSync(file, 'utf8');
      let match: RegExpExecArray | null;
      while ((match = regex.exec(text)) !== null) {
        expect(
          ICON_REGISTRY[match[1]],
          `Missing lucideName="${match[1]}" referenced in ${path.relative(rendererDir, file)}`
        ).toBeDefined();
      }
    }
  });

  it('resolves Windows npm .cmd shims directly to node.exe + cli.js without cmd.exe shell escaping', () => {
    const fakeDir = path.join(os.tmpdir(), 'summon-npm-shim-test');
    const cmdPath = path.join(fakeDir, 'claude.cmd');
    const jsPath = path.join(fakeDir, 'node_modules', '@anthropic-ai', 'claude-code', 'cli.js');
    const shimBody = `@ECHO off\r\n"%_prog%"  "%dp0%\\node_modules\\@anthropic-ai\\claude-code\\cli.js" %*\r\n`;

    const resolved = resolveNpmCmdShimToNode(
      cmdPath,
      () => shimBody,
      (candidate) => path.normalize(candidate) === path.normalize(jsPath)
    );
    expect(resolved).not.toBeNull();
    expect(resolved!.executable).toBe('node.exe');
    expect(path.normalize(resolved!.prefixArgs[0])).toBe(path.normalize(jsPath));
    expect(resolveNpmCmdShimToNode('/usr/local/bin/claude')).toBeNull();
  });

  it('emits exact Claude control_response wire schema with updatedInput echo', () => {
    const allowJson = JSON.parse(
      buildClaudeControlResponseFrame('req-1', true, { command: 'npm test' })
    ) as {
      type: string;
      response: { subtype: string; request_id: string; response: { behavior: string; updatedInput?: unknown } };
    };
    expect(allowJson.type).toBe('control_response');
    expect(allowJson.response.subtype).toBe('success');
    expect(allowJson.response.request_id).toBe('req-1');
    expect(allowJson.response.response.behavior).toBe('allow');
    expect(allowJson.response.response.updatedInput).toEqual({ command: 'npm test' });

    const denyJson = JSON.parse(buildClaudeControlResponseFrame('req-2', false, undefined, 'Blocked')) as {
      response: { response: { behavior: string; message?: string } };
    };
    expect(denyJson.response.response.behavior).toBe('deny');
    expect(denyJson.response.response.message).toBe('Blocked');
  });

  it('caches decrypted auth session in RAM so repeated loadSession calls avoid redundant DPAPI decrypts', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-auth-cache-'));
    try {
      let decryptCount = 0;
      const fakeSafeStorage = {
        isEncryptionAvailable: () => true,
        encryptString: (plain: string) => Buffer.from(plain, 'utf8'),
        decryptString: (buf: Buffer) => {
          decryptCount += 1;
          return buf.toString('utf8');
        },
      };
      const mgr = new WindowsAuthSessionManager({
        baseDirectory: tmpDir,
        safeStorage: fakeSafeStorage,
        openExternal: async () => undefined,
      });
      mgr.saveSession({
        accessToken: 'tok-abc',
        refreshToken: 'ref-xyz',
        idToken: null,
        expiresAtMs: Date.now() + 3_600_000,
      });

      // Fresh instance loads from disk once, then serves from RAM cache
      const mgr2 = new WindowsAuthSessionManager({
        baseDirectory: tmpDir,
        safeStorage: fakeSafeStorage,
        openExternal: async () => undefined,
      });
      expect(mgr2.loadSession()?.accessToken).toBe('tok-abc');
      expect(mgr2.loadSession()?.accessToken).toBe('tok-abc');
      expect(mgr2.loadSession()?.accessToken).toBe('tok-abc');
      expect(decryptCount).toBe(1);

      mgr2.clearSession();
      expect(mgr2.loadSession()).toBeNull();
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  it('maps punctuation and navigation keys cleanly in parseAcceleratorToWin32Vks', () => {
    expect(parseAcceleratorToWin32Vks('Control+;')).toEqual({ vkModifiers: [0x11], vkKey: 0xba });
    expect(parseAcceleratorToWin32Vks('Alt+Shift+[')).toEqual({ vkModifiers: [0x12, 0x10], vkKey: 0xdb });
    expect(parseAcceleratorToWin32Vks('Control+Backquote')).toEqual({ vkModifiers: [0x11], vkKey: 0xc0 });
    expect(parseAcceleratorToWin32Vks('Control+Tab')).toEqual({ vkModifiers: [0x11], vkKey: 0x09 });
    expect(parseAcceleratorToWin32Vks('Alt+F12')).toEqual({ vkModifiers: [0x12], vkKey: 0x7b });
  });

  it('preserves quoted phrases cleanly in parseQuotedCliArgs', () => {
    expect(parseQuotedCliArgs('--system "be concise and direct" -p \'{prompt}\' --yes')).toEqual([
      '--system',
      'be concise and direct',
      '-p',
      '{prompt}',
      '--yes',
    ]);
  });

  it('preserves local-only cards when a synced workspace is remotely soft-deleted', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-sqlite-p2-'));
    try {
      const store = new SummonSqliteStore(tmpDir);
      const snap = createFirstLaunchSnapshot();
      const ws1 = snap.portable.profiles[0];
      const ws2 = {
        ...ws1,
        id: newUpperUUID(),
        name: 'Work',
        creationOrder: 1,
      };
      snap.portable.profiles.push(ws2);
      const localOnlyCardId = newUpperUUID();
      const syncedCardId = newUpperUUID();
      snap.portable.cards.push(
        {
          id: localOnlyCardId,
          profileId: ws2.id,
          cardType: 'snippet',
          title: 'Local Secret',
          cardDescription: '',
          segments: [{ type: 'text', text: 'local only' }],
          labelMode: 'text',
          showTitleOnCard: true,
          symbolName: null,
          imageAssetId: null,
          terminalDirectory: '',
          terminalCommand: '',
          terminalShell: null,
          showMiniTerminalOnCard: false,
          browserURL: 'https://google.com',
          browserExpandedFrame: null,
          backgroundColorHex: '#F5F2EC',
          foregroundColorHex: '#332F2A',
          colorPresetId: null,
          isDedicatedVisible: true,
          hasBeenDisplayedOnCanvas: true,
          frame: { x: 40, y: 40, width: 220, height: 120 },
          zIndex: 1,
          presets: [],
          typePayload: null,
          createdAt: '2026-12-01T00:00:00Z',
          updatedAt: '2026-12-01T00:00:00Z',
        },
        {
          id: syncedCardId,
          profileId: ws2.id,
          cardType: 'snippet',
          title: 'Synced Card',
          cardDescription: '',
          segments: [{ type: 'text', text: 'synced' }],
          labelMode: 'text',
          showTitleOnCard: true,
          symbolName: null,
          imageAssetId: null,
          terminalDirectory: '',
          terminalCommand: '',
          terminalShell: null,
          showMiniTerminalOnCard: false,
          browserURL: 'https://google.com',
          browserExpandedFrame: null,
          backgroundColorHex: '#F5F2EC',
          foregroundColorHex: '#332F2A',
          colorPresetId: null,
          isDedicatedVisible: true,
          hasBeenDisplayedOnCanvas: true,
          frame: { x: 280, y: 40, width: 220, height: 120 },
          zIndex: 2,
          presets: [],
          typePayload: null,
          createdAt: '2026-12-01T00:00:00Z',
          updatedAt: '2026-12-01T00:00:00Z',
        }
      );
      store.replaceWorkspaceAtomic(snap.portable, snap.local, store.getSyncMetadata());
      // Mark one card as local-only (sync_enabled = 0)
      store.setCardSyncEnabled(localOnlyCardId, false);

      // Remote tombstone arrives for ws2
      store.applyPulledProfile(ws2, { serverRev: 5, fieldTimestamps: {}, deletedAtMs: Date.now() });

      const after = store.loadWorkspace();
      expect(after.portable.profiles.some((p) => p.id === ws2.id)).toBe(true);
      expect(after.portable.cards.some((c) => c.id === localOnlyCardId)).toBe(true);
      expect(after.portable.cards.some((c) => c.id === syncedCardId)).toBe(false);
      store.closeAndCheckpoint();
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  it('stages Managed Vault blobs under sanitized human-readable filenames for outward drag', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-vault-drag-'));
    let dragTempDir: string | null = null;
    try {
      const store = new ImageAssetStore(tmpDir);
      const sha = store.importVaultBuffer(Buffer.from('Hello Spec PDF'), 'pdf');
      const vaultPath = store.findVaultAssetPath(sha, 'pdf')!;
      expect(vaultPath).toBeTruthy();

      const first = store.stageVaultFileForOutwardDrag(vaultPath, 'Q4:Spec/Draft*.pdf');
      dragTempDir = first.tempDir;
      expect(path.basename(first.stagedPath)).toBe('Draft_.pdf');
      expect(fs.readFileSync(first.stagedPath, 'utf8')).toBe('Hello Spec PDF');

      const second = store.stageVaultFileForOutwardDrag(vaultPath, 'Q4:Spec/Draft*.pdf', first.tempDir);
      expect(path.basename(second.stagedPath)).toBe('Draft_ (2).pdf');
    } finally {
      if (dragTempDir) fs.rmSync(dragTempDir, { recursive: true, force: true });
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  it('tracks focused surface and closes expanded browser on Ctrl+W only when focused', async () => {
    const { useCanvasStore } = await import('../../src/renderer/store/useCanvasStore');
    const closedBrowsers: string[] = [];
    (globalThis as unknown as { window?: unknown }).window = {
      location: { search: '', pathname: '/overlay.html' },
      summon: {
        browserClose: (cardId: string) => {
          closedBrowsers.push(cardId);
          return Promise.resolve();
        },
        browserSetOccluded: () => Promise.resolve({}),
      },
    };

    try {
      useCanvasStore.setState({
        browserStatesByCardId: {
          'BR-1': {
            cardId: 'BR-1',
            isAlive: true,
            isExpanded: true,
            url: 'https://example.com',
            title: 'Example',
            isLoading: false,
            progress: 1,
            canGoBack: false,
            canGoForward: false,
            zoomFactor: 1,
            isMobileMode: false,
            history: [],
            findMatchCount: 0,
            findActiveOrdinal: 0,
          },
        },
        focusedSurface: { kind: 'expandedBrowser', cardId: 'BR-1' },
        browserZOrder: ['BR-1'],
        editingCardId: null,
        cardTypePickerOpen: false,
      });

      // Clicking a card shifts focus away -> closeFocusedWindow MUST NOT close unfocused browser
      useCanvasStore.getState().focusSurface({ kind: 'card', cardId: 'CARD-1' });
      expect(useCanvasStore.getState().closeFocusedWindow()).toBe(false);
      expect(closedBrowsers).toEqual([]);

      // Clicking Master List shifts focus -> still MUST NOT close unfocused browser
      useCanvasStore.getState().focusSurface({ kind: 'masterList' });
      expect(useCanvasStore.getState().closeFocusedWindow()).toBe(false);
      expect(closedBrowsers).toEqual([]);

      // Clicking back into browser focuses it -> closeFocusedWindow closes ONLY that browser
      useCanvasStore.getState().focusSurface({ kind: 'expandedBrowser', cardId: 'BR-1' });
      expect(useCanvasStore.getState().closeFocusedWindow()).toBe(true);
      expect(closedBrowsers).toEqual(['BR-1']);
      expect(useCanvasStore.getState().focusedSurface).toEqual({ kind: 'none' });
    } finally {
      delete (globalThis as unknown as { window?: unknown }).window;
    }
  });
});
