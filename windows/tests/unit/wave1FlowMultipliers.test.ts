import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
import { afterEach, describe, expect, it } from 'vitest';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import {
  clampEffectivePinOpacity,
  shouldTemporarilyUnlockClickThrough,
} from '../../src/main/pinnedWindowManager';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WorkspaceController } from '../../src/main/workspaceController';
import {
  CROSS_PLATFORM_APP_CATALOG,
  parseAcceleratorToWin32Vks,
} from '../../src/shared/crossPlatformAppCatalog';
import { buildSearchIndex, searchIndexedCards } from '../../src/shared/searchEngine';
import { Card, newUpperUUID } from '../../src/shared/types';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-w1-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    fs.rmSync(tempDirs.pop()!, { recursive: true, force: true });
  }
});

describe('EXP08a Flow Multipliers (Windows)', () => {
  it('EXP-W1-PIN-PASS: evaluates Alt-hover click-through unlock and Reduce Transparency >= 85% floor', () => {
    const bounds = { x: 100, y: 100, width: 320, height: 220 };
    expect(
      shouldTemporarilyUnlockClickThrough({
        isClickThroughEnabled: true,
        altDown: false,
        cursorX: 200,
        cursorY: 200,
        bounds,
      })
    ).toBe(false);
    expect(
      shouldTemporarilyUnlockClickThrough({
        isClickThroughEnabled: true,
        altDown: true,
        cursorX: 50,
        cursorY: 50,
        bounds,
      })
    ).toBe(false);
    expect(
      shouldTemporarilyUnlockClickThrough({
        isClickThroughEnabled: true,
        altDown: true,
        cursorX: 220,
        cursorY: 180,
        bounds,
      })
    ).toBe(true);

    expect(clampEffectivePinOpacity(0.1, false)).toBeCloseTo(0.3, 3);
    expect(clampEffectivePinOpacity(0.5, false)).toBeCloseTo(0.5, 3);
    expect(clampEffectivePinOpacity(0.5, true)).toBeCloseTo(0.85, 3);
    expect(clampEffectivePinOpacity(0.95, true)).toBeCloseTo(0.95, 3);
  });

  it('EXP-W1-PEEK-FOCUS: maps Electron accelerators cleanly to Win32 VK codes for GetAsyncKeyState polling', () => {
    const parsed = parseAcceleratorToWin32Vks('Control+Space');
    expect(parsed.vkModifiers).toEqual([0x11]);
    expect(parsed.vkKey).toBe(0x20);

    const altS = parseAcceleratorToWin32Vks('Control+Alt+S');
    expect(altS.vkModifiers).toEqual([0x11, 0x12]);
    expect(altS.vkKey).toBe(0x53);
  });

  it('switches profiles pre-paint via Windows exe binding and searches 3,000 cards for Quick-Jump in < 15 ms', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const ctrl = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir), {
      sqliteStore: sqlite,
    });
    const firstId = ctrl.getActiveProfileId();
    const devRes = ctrl.applyMutation({
      type: 'createProfile',
      name: 'Coding',
      usableSize: { width: 1280, height: 800 },
    });
    const devId = devRes.createdProfileId!;
    const cursorRule = CROSS_PLATFORM_APP_CATALOG.find((a) => a.canonicalAppId === 'cursor')!;
    ctrl.applyMutation({
      type: 'updateProfileAppBindings',
      profileId: devId,
      appBindings: [cursorRule],
    });

    ctrl.applyMutation({ type: 'switchProfile', profileId: firstId });
    expect(ctrl.getActiveProfileId()).toBe(firstId);

    const switched = ctrl.applyAutoProfileSwitchIfNeeded('Cursor.exe', false);
    expect(switched.switched).toBe(true);
    expect(switched.autoSwitchedAppName).toBe('Cursor');
    expect(ctrl.getActiveProfileId()).toBe(devId);

    // Locked profile refuses auto-switch
    ctrl.applyMutation({ type: 'switchProfile', profileId: firstId });
    const locked = ctrl.applyAutoProfileSwitchIfNeeded('Cursor.exe', true);
    expect(locked.switched).toBe(false);
    expect(ctrl.getActiveProfileId()).toBe(firstId);

    // 3,000-card Quick-Jump latency check (< 15 ms)
    const now = new Date().toISOString();
    const cards: Card[] = [];
    for (let i = 0; i < 3000; i++) {
      cards.push({
        id: newUpperUUID(),
        profileId: devId,
        cardType: 'snippet',
        title: i === 2500 ? 'Production Kubernetes Rollout' : `Template Card ${i}`,
        cardDescription: `Desc ${i}`,
        segments: [{ type: 'text', text: `Body text for item ${i}` }],
        labelMode: 'text',
        showTitleOnCard: true,
        symbolName: null,
        imageAssetId: null,
        terminalDirectory: '',
        terminalCommand: '',
        terminalShell: null,
        showMiniTerminalOnCard: false,
        browserURL: '',
        browserExpandedFrame: null,
        presets: [],
        typePayload: null,
        backgroundColorHex: '#FFFFFF',
        foregroundColorHex: '#111111',
        colorPresetId: null,
        isDedicatedVisible: true,
        hasBeenDisplayedOnCanvas: true,
        frame: { x: 0, y: 0, width: 200, height: 100 },
        zIndex: i,
        createdAt: now,
        updatedAt: now,
      });
    }
    const index = buildSearchIndex(devId, cards);
    const t0 = performance.now();
    const matches = searchIndexedCards('kubernetes', devId, index);
    const elapsedMs = performance.now() - t0;
    console.log(`[EXP-W1-QUICKJUMP Windows] 3000-card query=${elapsedMs.toFixed(3)}ms matches=${matches.length}`);
    expect(matches.length).toBe(1);
    expect(elapsedMs).toBeLessThan(15.0);
    sqlite.closeAndCheckpoint();
  });
});
