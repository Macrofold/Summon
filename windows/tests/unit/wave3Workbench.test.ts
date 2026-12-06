// Wave 3 Workbench Unit & Isolated Experiment Tests (`EXP02`, `EXP04`, `EXP06`, `EXP08b`):
// - EXP-W3-SCRATCH-BOOT: 50 Scratchpad cards SQLite/search hydration benchmark
// - EXP-W3-ZONE-DRAG: Highest-zIndex Spatial Zone containment & minimized-zone translation
// - EXP-W3-FILE-DRAG: Safe Outward File Board drag state machine (never win.hide() mid-drag!)
// - Launcher URL scheme safety (`OQ-CARD-06`)
// - Macro flattening, cycle detection, 25-step cap & unified placeholder aggregation (`OQ-CARD-05`)
// - Checklist item-level LWW merge & Managed Vault GC protection (`referencedAssetIds`)

import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import { STARTER_BOARDS } from '../../src/shared/starterBoards';
import { getReferencedAssetIds } from '../../src/shared/cardBehaviorRegistry';
import {
  OutwardFileDragStateMachine,
  combinedMacroPlaceholderTemplate,
  flattenMacroSteps,
  getSpatialZoneMemberCardIds,
  validateLauncherUrlTarget,
} from '../../src/shared/launcherAndMacro';
import { parsePlaceholders } from '../../src/shared/placeholderEngine';
import { buildSearchIndex, searchIndexedCards } from '../../src/shared/searchEngine';
import { mergeCardDeterministic } from '../../src/shared/syncConflictResolver';
import { buildZoneMemberCardIdsMap } from '../../src/renderer/store/useCanvasStore';
import { Card, ChecklistItem, SpatialZone, newUpperUUID } from '../../src/shared/types';

function makeCard(partial: Partial<Card> & { id: string; profileId: string; title: string }): Card {
  const now = new Date().toISOString();
  return {
    cardType: 'snippet',
    cardDescription: '',
    segments: [],
    labelMode: 'text',
    showTitleOnCard: true,
    symbolName: null,
    imageAssetId: null,
    terminalDirectory: '~',
    terminalCommand: '',
    terminalShell: null,
    showMiniTerminalOnCard: true,
    browserURL: 'https://google.com',
    browserExpandedFrame: null,
    presets: [],
    typePayload: null,
    backgroundColorHex: '#1E293B',
    foregroundColorHex: '#FFFFFF',
    colorPresetId: null,
    frame: { x: 40, y: 40, width: 240, height: 144 },
    zIndex: 1,
    isDedicatedVisible: true,
    hasBeenDisplayedOnCanvas: true,
    createdAt: now,
    updatedAt: now,
    ...partial,
  };
}

describe('Wave 3 Workbench Cards & Spatial Zones', () => {
  it('EXP-W3-SCRATCH-BOOT: indexes & searches 50 Scratchpad cards in < 25 ms', () => {
    const profileId = newUpperUUID();
    const cards: Card[] = [];
    for (let i = 0; i < 50; i++) {
      cards.push(
        makeCard({
          id: newUpperUUID(),
          profileId,
          cardType: 'scratchpad',
          title: `Notes ${i}`,
          typePayload: {
            markdown: `# Scratchpad ${i}\n\n- **Bold** item with \`code_${i}\` and [link](https://example.com/${i})`,
            isLocked: i % 5 === 0,
          },
        })
      );
    }

    const t0 = performance.now();
    const index = buildSearchIndex(profileId, cards);
    const hits = searchIndexedCards('code_42', profileId, index, null);
    const elapsedMs = performance.now() - t0;

    console.log(`[EXP-W3-SCRATCH-BOOT Windows] 50 Scratchpad cards index + search = ${elapsedMs.toFixed(2)} ms`);
    expect(hits[0]?.card.title).toBe('Notes 42');
    expect(elapsedMs).toBeLessThan(25);
  });

  it('EXP-W3-ZONE-DRAG: resolves overlapping zones by highest zIndex and preserves minimized members', () => {
    const profileId = newUpperUUID();
    const now = new Date().toISOString();
    const cardA = makeCard({
      id: newUpperUUID(),
      profileId,
      title: 'Inside Lower',
      frame: { x: 60, y: 60, width: 100, height: 60 },
    });
    const cardOverlap = makeCard({
      id: newUpperUUID(),
      profileId,
      title: 'Inside Both',
      frame: { x: 200, y: 80, width: 100, height: 60 },
    });
    const cardOutside = makeCard({
      id: newUpperUUID(),
      profileId,
      title: 'Outside',
      frame: { x: 900, y: 600, width: 100, height: 60 },
    });

    const zoneLower: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Lower Zone',
      tint: 'blue',
      expandedFrame: { x: 20, y: 20, width: 340, height: 240 },
      collapsedFrame: { x: 20, y: 20, width: 210, height: 52 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 1,
      createdAt: now,
      updatedAt: now,
    };
    const zoneUpper: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Upper Zone',
      tint: 'violet',
      expandedFrame: { x: 160, y: 40, width: 280, height: 220 },
      collapsedFrame: { x: 160, y: 40, width: 210, height: 52 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 5,
      createdAt: now,
      updatedAt: now,
    };

    const t0 = performance.now();
    const lowerMembers = getSpatialZoneMemberCardIds(zoneLower, [zoneLower, zoneUpper], [cardA, cardOverlap, cardOutside]);
    const upperMembers = getSpatialZoneMemberCardIds(zoneUpper, [zoneLower, zoneUpper], [cardA, cardOverlap, cardOutside]);
    const elapsedMs = performance.now() - t0;

    console.log(`[EXP-W3-ZONE-DRAG Windows] Containment resolve = ${elapsedMs.toFixed(3)} ms`);
    expect(lowerMembers).toEqual([cardA.id]);
    expect(upperMembers).toEqual([cardOverlap.id]);

    const minimizedUpper: SpatialZone = { ...zoneUpper, isMinimized: true, minimizedCardIds: upperMembers };
    expect(getSpatialZoneMemberCardIds(minimizedUpper, [zoneLower, minimizedUpper], [cardA, cardOverlap])).toEqual([
      cardOverlap.id,
    ]);
  });

  it('EXP-W3-FILE-DRAG: fades overlay click-through without hiding mid-drag and hides only on session end', () => {
    const sm = new OutwardFileDragStateMachine();
    sm.beginDrag({ x: 100, y: 100, width: 260, height: 200 });
    expect(sm.phase).toBe('dragging_inside_card');

    expect(sm.pointerMoved({ x: 200, y: 200 })).toBe('none');
    expect(sm.pointerMoved({ x: 380, y: 200 })).toBe('none'); // within 24px exit margin
    expect(sm.pointerMoved({ x: 420, y: 200 })).toBe('fade_overlay_click_through_keep_shown');
    expect(sm.phase).toBe('dragging_faded_overlay');

    expect(sm.pointerMoved({ x: 600, y: 500 })).toBe('none');
    expect(sm.dragSessionEnded()).toBe('complete_drag_and_hide_overlay');
    expect(sm.phase).toBe('idle');

    sm.beginDrag({ x: 100, y: 100, width: 260, height: 200 });
    expect(sm.dragSessionEnded()).toBe('none');
  });

  it('Launcher URL validation blocks unsafe schemes and permits safe web & deep-link schemes', () => {
    expect(validateLauncherUrlTarget('javascript:alert(1)').ok).toBe(false);
    expect(validateLauncherUrlTarget('VBSCRIPT:msgbox(1)').ok).toBe(false);
    expect(validateLauncherUrlTarget('data:text/html,<h1>x</h1>').ok).toBe(false);
    expect(validateLauncherUrlTarget('file:///C:/Windows/System32').ok).toBe(false);

    const httpsRes = validateLauncherUrlTarget('https://github.com/macrofold/summon');
    expect(httpsRes.ok).toBe(true);
    const vscodeRes = validateLauncherUrlTarget('vscode://file/C:/Projects/summon');
    expect(vscodeRes.ok).toBe(true);
  });

  it('Macro preflight detects circular references, caps at 25 steps, and collects unified placeholders', () => {
    const profileId = newUpperUUID();
    const snippetId = newUpperUUID();
    const macroAId = newUpperUUID();
    const macroBId = newUpperUUID();

    const snippet = makeCard({
      id: snippetId,
      profileId,
      title: 'Greeting',
      segments: [{ type: 'text', text: 'Hello {{name}} on {{day}}' }],
    });
    const macroA = makeCard({
      id: macroAId,
      profileId,
      cardType: 'macro',
      title: 'Macro A',
      typePayload: {
        steps: [
          { id: newUpperUUID(), kind: 'card', targetCardId: snippetId, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 1 },
          { id: newUpperUUID(), kind: 'card', targetCardId: macroBId, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 1 },
        ],
        errorPolicy: 'stop_on_error',
        dismissOverlayOnComplete: true,
      },
    });
    const macroB = makeCard({
      id: macroBId,
      profileId,
      cardType: 'macro',
      title: 'Macro B',
      typePayload: {
        steps: [
          { id: newUpperUUID(), kind: 'card', targetCardId: macroAId, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 1 },
        ],
        errorPolicy: 'stop_on_error',
        dismissOverlayOnComplete: true,
      },
    });

    const cyc = flattenMacroSteps(macroAId, { [snippetId]: snippet, [macroAId]: macroA, [macroBId]: macroB });
    expect(cyc.ok).toBe(false);
    if (!cyc.ok) {
      expect(cyc.code).toBe('cycle_detected');
      expect(cyc.chain).toEqual(['Macro A', 'Macro B', 'Macro A']);
    }

    const hugeId = newUpperUUID();
    const huge = makeCard({
      id: hugeId,
      profileId,
      cardType: 'macro',
      title: 'Huge Macro',
      typePayload: {
        steps: Array.from({ length: 26 }, () => ({
          id: newUpperUUID(),
          kind: 'delay' as const,
          aiRunMode: 'wait' as const,
          browserAction: 'open' as const,
          pinAction: 'pin' as const,
          delaySeconds: 0.5,
        })),
        errorPolicy: 'stop_on_error',
        dismissOverlayOnComplete: true,
      },
    });
    const capRes = flattenMacroSteps(hugeId, { [hugeId]: huge });
    expect(capRes.ok).toBe(false);
    if (!capRes.ok) expect(capRes.code).toBe('step_limit_exceeded');

    const validId = newUpperUUID();
    const validMacro = makeCard({
      id: validId,
      profileId,
      cardType: 'macro',
      title: 'Valid',
      typePayload: {
        steps: [
          { id: newUpperUUID(), kind: 'card', targetCardId: snippetId, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 1 },
        ],
        errorPolicy: 'stop_on_error',
        dismissOverlayOnComplete: true,
      },
    });
    const flat = flattenMacroSteps(validId, { [snippetId]: snippet, [validId]: validMacro });
    expect(flat.ok).toBe(true);
    if (flat.ok) {
      const tpl = combinedMacroPlaceholderTemplate(flat.steps, { [snippetId]: snippet, [validId]: validMacro }, profileId);
      const doc = parsePlaceholders(tpl, false);
      expect(doc.fields.map((f) => f.canonicalKey)).toEqual(['name', 'day']);
    }
  });

  it('Checklist item-level LWW merge combines concurrent toggles cleanly & File Board protects Vault assets from GC', () => {
    const profileId = newUpperUUID();
    const item1: ChecklistItem = { id: newUpperUUID(), text: 'Run tests', isChecked: false, updatedAtMs: 1000 };
    const item2: ChecklistItem = { id: newUpperUUID(), text: 'Tag release', isChecked: false, updatedAtMs: 1000 };

    const serverCard = makeCard({
      id: newUpperUUID(),
      profileId,
      cardType: 'checklist',
      title: 'Ship Checklist',
      typePayload: {
        items: [{ ...item1, isChecked: true, updatedAtMs: 2000 }, item2],
        outputSeparator: 'double_newline',
      },
    });
    const incomingCard = {
      ...serverCard,
      typePayload: {
        items: [item1, { ...item2, isChecked: true, updatedAtMs: 2500 }],
        outputSeparator: 'double_newline' as const,
      },
    };

    const outcome = mergeCardDeterministic(
      { card: serverCard, serverRev: 3, deletedAtMs: null, fieldTimestamps: { typePayload: 2000 } },
      {
        baseRev: 2,
        clientTimestampMs: 2500,
        actorDeviceId: 'dev-mac',
        actorDeviceName: 'MacBook Pro',
        changedFields: ['typePayload'],
        incomingCard,
      }
    );
    expect(outcome.status).toBe('merged');
    expect(outcome.conflictBackup).toBeNull();
    const mergedItems = (outcome.winningCard.typePayload as { items: ChecklistItem[] }).items;
    expect(mergedItems.find((i) => i.id === item1.id)?.isChecked).toBe(true);
    expect(mergedItems.find((i) => i.id === item2.id)?.isChecked).toBe(true);

    const sha = 'a'.repeat(64);
    const fbCard = makeCard({
      id: newUpperUUID(),
      profileId,
      cardType: 'file_board',
      title: 'Brand Kit',
      typePayload: {
        viewMode: 'list',
        defaultStorageMode: 'managed',
        items: [
          {
            id: newUpperUUID(),
            name: 'logo.svg',
            mode: 'managed',
            assetSha256: sha,
            fileExt: 'svg',
            mimeType: 'image/svg+xml',
            byteSize: 2048,
            addedAtMs: Date.now(),
          },
        ],
      },
    });
    expect(getReferencedAssetIds(fbCard).has(sha)).toBe(true);
  });

  it('EXP10: all 8 bundled Lumen role Starter Board .summon.json templates pass strict cross-OS import inspection', () => {
    expect(STARTER_BOARDS).toHaveLength(8);
    const starterDir = path.resolve(__dirname, '../../resources/starter-boards');
    for (const board of STARTER_BOARDS) {
      const fullPath = path.join(starterDir, board.filename);
      expect(fs.existsSync(fullPath)).toBe(true);
      const payload = inspectImportBytes(fs.readFileSync(fullPath));
      expect(payload.envelope.profiles).toHaveLength(1);
      expect(payload.envelope.cards.length).toBeGreaterThanOrEqual(8);
      expect(payload.envelope.cards.length).toBeLessThanOrEqual(11);
      expect(payload.envelope.zones).toHaveLength(2);
      expect(payload.envelope.sanitized).toBe(true);
    }
  });

  it('buildZoneMemberCardIdsMap preserves array reference identity for unchanged zones', () => {
    const profileId = newUpperUUID();
    const zAId = newUpperUUID();
    const zBId = newUpperUUID();
    const c1Id = newUpperUUID();
    const c2Id = newUpperUUID();

    const zoneA: SpatialZone = {
      id: zAId,
      profileId,
      title: 'Zone A',
      tint: 'blue',
      expandedFrame: { x: 0, y: 0, width: 300, height: 300 },
      collapsedFrame: { x: 0, y: 0, width: 180, height: 48 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 1,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    const zoneB: SpatialZone = {
      ...zoneA,
      id: zBId,
      title: 'Zone B',
      expandedFrame: { x: 400, y: 0, width: 300, height: 300 },
      zIndex: 2,
    };
    const c1 = makeCard({ id: c1Id, profileId, title: 'Inside A', frame: { x: 40, y: 40, width: 140, height: 100 } });
    const c2 = makeCard({ id: c2Id, profileId, title: 'Inside B', frame: { x: 440, y: 40, width: 140, height: 100 } });

    const zonesById = { [zAId]: zoneA, [zBId]: zoneB };
    const first = buildZoneMemberCardIdsMap(profileId, { [c1Id]: c1, [c2Id]: c2 }, zonesById);
    expect(first[zAId]).toEqual([c1Id]);
    expect(first[zBId]).toEqual([c2Id]);

    // Moving c1 out of Zone A updates Zone A's array while preserving Zone B's exact array reference
    const c1Moved = { ...c1, frame: { x: 900, y: 900, width: 140, height: 100 } };
    const second = buildZoneMemberCardIdsMap(profileId, { [c1Id]: c1Moved, [c2Id]: c2 }, zonesById, first);
    expect(second[zAId]).toEqual([]);
    expect(second[zBId]).toBe(first[zBId]);
  });
});
