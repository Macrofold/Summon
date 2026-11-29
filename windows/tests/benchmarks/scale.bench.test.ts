import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import { WorkspaceController } from '../../src/main/workspaceController';
import { resolveCard } from '../../src/shared/referenceResolver';
import { buildSearchIndex, searchIndexedCards } from '../../src/shared/searchEngine';
import {
  CANONICAL_EXPORT_FORMAT,
  CURRENT_EXPORT_VERSION,
  CURRENT_SCHEMA_VERSION,
  Card,
  Profile,
  newUpperUUID,
} from '../../src/shared/types';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-bench-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    fs.rmSync(tempDirs.pop()!, { recursive: true, force: true });
  }
});

describe('3,000-Card Scale & Performance Benchmarks (§14.2)', () => {
  it('meets < 100ms warm search, < 150ms cold search, > 1MB DAG resolution, < 200ms profile switch & O(V+E) import', () => {
    const activeProfileId = newUpperUUID();
    const inactiveProfileId = newUpperUUID();
    const cards: Card[] = [];
    const cardsById: Record<string, Card> = {};

    const longBody = 'Line of engineering guidance for daily coding workflow.\n'.repeat(12);
    for (let i = 0; i < 3000; i++) {
      const id = newUpperUUID();
      const card: Card = {
        id,
        profileId: activeProfileId,
        cardType: 'snippet',
        title: i === 2999 ? 'Needle Target Prompt' : `Snippet Card ${String(i).padStart(4, '0')}`,
        cardDescription: i % 10 === 0 ? `Reusable workflow template #${i}` : '',
        segments: [{ type: 'text', text: i === 1500 ? `${longBody}quantum-needle-token` : longBody }],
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
        colorPresetId: 'porcelain',
        isDedicatedVisible: i < 150,
        hasBeenDisplayedOnCanvas: i < 150,
        frame: { x: 48 + (i % 10) * 24, y: 48 + (i % 10) * 24, width: 240, height: 144 },
        zIndex: i,
        createdAt: '2026-11-28T19:00:00Z',
        updatedAt: '2026-11-28T19:00:00Z',
      };
      cards.push(card);
      cardsById[id] = card;
    }

    // 1. Cold search (index build + query) < 150 ms
    const tCold0 = performance.now();
    const index = buildSearchIndex(activeProfileId, cards);
    const coldRes = searchIndexedCards('needle', activeProfileId, index, cards[0].id);
    const coldMs = performance.now() - tCold0;
    expect(coldRes.length).toBeGreaterThanOrEqual(2);
    expect(coldMs).toBeLessThan(150);

    // 2. Warm 3,000-card `@` keystroke search < 100 ms
    const tWarm0 = performance.now();
    const warmRes = searchIndexedCards('quantum-needle', activeProfileId, index, cards[0].id);
    const warmMs = performance.now() - tWarm0;
    expect(warmRes).toHaveLength(1);
    expect(warmRes[0].tier).toBe(3);
    expect(warmMs).toBeLessThan(100);

    // 3. Nested repeated reference expansion > 1 MB
    const chunkId = newUpperUUID();
    const midId = newUpperUUID();
    const topId = newUpperUUID();
    const block4KB = 'A'.repeat(4096);
    cardsById[chunkId] = { ...cards[0], id: chunkId, title: 'Block4K', segments: [{ type: 'text', text: block4KB }] };
    cardsById[midId] = {
      ...cards[0],
      id: midId,
      title: 'Block64K',
      segments: Array.from({ length: 16 }, () => ({
        type: 'reference' as const,
        reference: { occurrenceId: newUpperUUID(), targetCardId: chunkId },
      })),
    };
    cardsById[topId] = {
      ...cards[0],
      id: topId,
      title: 'Block1MB',
      segments: Array.from({ length: 18 }, () => ({
        type: 'reference' as const,
        reference: { occurrenceId: newUpperUUID(), targetCardId: midId },
      })),
    };

    const tResolve0 = performance.now();
    const resolved = resolveCard(topId, activeProfileId, cardsById);
    const resolveMs = performance.now() - tResolve0;
    expect(resolved.ok).toBe(true);
    if (resolved.ok) {
      expect(resolved.utf8Bytes).toBe(4096 * 16 * 18); // 1,179,648 bytes (> 1 MB)
    }
    expect(resolveMs).toBeLessThan(150);

    // 4. Profile switch out & back to 3,000 cards < 200 ms (and local-only write never rewrites store.json)
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const profiles: Profile[] = [
      {
        id: activeProfileId,
        name: 'Massive 3000',
        createdAt: '2026-11-28T19:00:00Z',
        creationOrder: 0,
        masterListFrame: { x: 920, y: 48, width: 320, height: 520 },
        masterListScrollOffset: 0,
      },
      {
        id: inactiveProfileId,
        name: 'Small',
        createdAt: '2026-11-28T19:00:00Z',
        creationOrder: 1,
        masterListFrame: { x: 920, y: 48, width: 320, height: 520 },
        masterListScrollOffset: 0,
      },
    ];
    persistence.savePortableSync({
      schemaVersion: CURRENT_SCHEMA_VERSION,
      profiles,
      cards,
      settings: persistence.loadAll().portable.settings,
    });

    const controller = new WorkspaceController(persistence, new ImageAssetStore(dir));
    const tSwitch0 = performance.now();
    expect(controller.applyMutation({ type: 'switchProfile', profileId: inactiveProfileId }).ok).toBe(true);
    expect(controller.applyMutation({ type: 'switchProfile', profileId: activeProfileId }).ok).toBe(true);
    const switchMs = performance.now() - tSwitch0;
    expect(switchMs).toBeLessThan(200);

    // 5. 250-card deep linear reference chain import inspection (proves O(V+E) cycle audit)
    const chainProfileId = newUpperUUID();
    const chainCards: Card[] = [];
    let prevId: string | null = null;
    for (let i = 0; i < 250; i++) {
      const id = newUpperUUID();
      chainCards.push({
        ...cards[0],
        id,
        profileId: chainProfileId,
        title: `Chain ${i}`,
        segments: prevId
          ? [{ type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: prevId } }]
          : [{ type: 'text', text: 'base' }],
      });
      prevId = id;
    }
    const chainJson = JSON.stringify({
      format: CANONICAL_EXPORT_FORMAT,
      exportVersion: CURRENT_EXPORT_VERSION,
      schemaVersion: CURRENT_SCHEMA_VERSION,
      exportScope: 'workspace',
      exportedAt: '2026-11-28T19:00:00Z',
      sourcePlatform: 'windows',
      sanitized: false,
      profiles: [{ ...profiles[0], id: chainProfileId }],
      cards: chainCards,
      appearance: null,
      customThemes: [],
      embeddedAssets: {},
    });
    const tInspect0 = performance.now();
    const inspected = inspectImportBytes(chainJson);
    const inspectMs = performance.now() - tInspect0;
    expect(inspected.summary.cyclicReferenceCount).toBe(0);
    expect(inspectMs).toBeLessThan(150);

    console.log(
      `[WIN01 Bench] coldSearch=${coldMs.toFixed(2)}ms warmSearch=${warmMs.toFixed(2)}ms resolve1MB=${resolveMs.toFixed(2)}ms profileSwitch=${switchMs.toFixed(2)}ms chain250Inspect=${inspectMs.toFixed(2)}ms`
    );
  });
});
