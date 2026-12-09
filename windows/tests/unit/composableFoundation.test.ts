import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { buildExportJson, inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WorkspaceController } from '../../src/main/workspaceController';
import { ActiveCardRuntimeRegistry } from '../../src/shared/activeCardRuntimeRegistry';
import { getReferencedAssetIds, remapCardReferences } from '../../src/shared/cardBehaviorRegistry';
import { mergeCardDeterministic } from '../../src/shared/syncConflictResolver';
import {
  ALL_CARD_TYPES,
  AITaskPayload,
  ChecklistPayload,
  FileBoardPayload,
  ScratchpadPayload,
  SpatialZone,
  decodeSpatialZone,
  newUpperUUID,
} from '../../src/shared/types';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-exp00-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()!;
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe('EXP00 Composable Foundation (Windows)', () => {
  it('round-trips all 10 active card types, presets, zones, and appBindings through SQLite', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const ctrl = new WorkspaceController(persistence, imageStore, { sqliteStore: sqlite });
    const profileId = ctrl.getActiveProfileId();

    ctrl.applyMutation({
      type: 'updateProfileAppBindings',
      profileId,
      appBindings: [
        {
          canonicalAppId: 'com.microsoft.VSCode',
          macBundleIds: ['com.microsoft.VSCode'],
          windowsExeNames: ['Code.exe'],
          displayName: 'VS Code',
        },
      ],
    });

    const createdIds: string[] = [];
    for (const cardType of ALL_CARD_TYPES) {
      const res = ctrl.applyMutation({
        type: 'createCard',
        cardType,
        usableSize: { width: 1280, height: 800 },
        initialTitle: `Card ${cardType}`,
      });
      expect(res.ok).toBe(true);
      createdIds.push(res.createdCardId!);
    }

    const snippetId = createdIds[0];
    ctrl.applyMutation({
      type: 'updateCard',
      cardId: snippetId,
      patch: {
        presets: [{ id: newUpperUUID(), name: 'Prod', values: { Env: 'prod' } }],
      },
    });

    const zone: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Dev Zone',
      tint: 'violet',
      expandedFrame: { x: 20, y: 20, width: 500, height: 400 },
      collapsedFrame: { x: 20, y: 20, width: 112, height: 112 },
      isMinimized: true,
      minimizedCardIds: [createdIds[0], createdIds[1]],
      zIndex: 1,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    expect(ctrl.applyMutation({ type: 'upsertZone', zone }).ok).toBe(true);
    sqlite.closeAndCheckpoint();

    const reopened = new SummonSqliteStore(dir);
    const loaded = reopened.loadWorkspace();
    expect(loaded.portable.profiles[0].appBindings?.[0].canonicalAppId).toBe('com.microsoft.VSCode');
    expect(loaded.portable.zones?.length).toBe(1);
    expect(loaded.portable.zones?.[0].tint).toBe('violet');
    expect(loaded.portable.zones?.[0].isMinimized).toBe(true);
    expect(loaded.portable.zones?.[0].minimizedCardIds).toEqual([createdIds[0], createdIds[1]]);
    expect(new Set(loaded.portable.cards.map((c) => c.cardType))).toEqual(new Set(ALL_CARD_TYPES));
    expect(loaded.portable.cards.find((c) => c.id === snippetId)?.presets?.[0].values.Env).toBe('prod');
    reopened.closeAndCheckpoint();
  });

  it('preserves presets & typePayload on Version History restore and protects vault files from GC', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const ctrl = new WorkspaceController(persistence, imageStore, { sqliteStore: sqlite });

    const vaultBuf = Buffer.from('managed-vault-bytes', 'utf8');
    const vaultSha = imageStore.importVaultBuffer(vaultBuf, 'txt');
    expect(imageStore.findVaultAssetPath(vaultSha, 'txt')).not.toBeNull();

    const created = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'file_board',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Vault Board',
    });
    const cardId = created.createdCardId!;
    const fbPayload: FileBoardPayload = {
      viewMode: 'grid',
      defaultStorageMode: 'managed',
      items: [
        {
          id: newUpperUUID(),
          name: 'notes.txt',
          mode: 'managed',
          assetSha256: vaultSha,
          fileExt: 'txt',
          mimeType: 'text/plain',
          byteSize: vaultBuf.byteLength,
          addedAtMs: Date.now(),
        },
      ],
    };
    ctrl.applyMutation({
      type: 'updateCard',
      cardId,
      patch: {
        presets: [{ id: newUpperUUID(), name: 'P1', values: { k: 'v' } }],
        typePayload: fbPayload,
      },
    });
    expect(ctrl.saveNamedRevision(cardId, 'v1-vault').ok).toBe(true);

    // Clear items from live card; vault file MUST stay on disk because revision references it
    ctrl.applyMutation({
      type: 'updateCard',
      cardId,
      patch: {
        presets: [],
        typePayload: { viewMode: 'grid', defaultStorageMode: 'managed', items: [] } satisfies FileBoardPayload,
      },
    });
    expect(imageStore.findVaultAssetPath(vaultSha, 'txt')).not.toBeNull();
    expect(sqlite.allReferencedImageAssetIds().has(vaultSha)).toBe(true);

    // Restore revision & verify presets + typePayload come back
    const rev = sqlite.fetchRevisions(cardId).find((r) => r.label === 'v1-vault')!;
    expect(ctrl.restoreRevision(cardId, rev.id).ok).toBe(true);
    const restored = ctrl.getCard(cardId)!;
    expect(restored.presets?.[0].name).toBe('P1');
    expect((restored.typePayload as FileBoardPayload).items[0].assetSha256).toBe(vaultSha);
    expect(getReferencedAssetIds(restored).has(vaultSha)).toBe(true);
    sqlite.closeAndCheckpoint();
  });

  it('exports & additively imports zones, embedded vault assets, and remapped AI Task references', () => {
    const srcDir = makeTempDir();
    const srcSqlite = new SummonSqliteStore(srcDir);
    const srcStore = new StorePersistence(srcDir);
    const srcImages = new ImageAssetStore(srcDir);
    const srcCtrl = new WorkspaceController(srcStore, srcImages, { sqliteStore: srcSqlite });

    const vaultBuf = Buffer.from('exported-vault-file', 'utf8');
    const vaultSha = srcImages.importVaultBuffer(vaultBuf, 'bin');

    const scratchId = srcCtrl.applyMutation({
      type: 'createCard',
      cardType: 'scratchpad',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Rules',
    }).createdCardId!;
    srcCtrl.applyMutation({
      type: 'updateCard',
      cardId: scratchId,
      patch: { typePayload: { markdown: '# Rules', isLocked: true } satisfies ScratchpadPayload },
    });

    const aiTaskId = srcCtrl.applyMutation({
      type: 'createCard',
      cardType: 'ai_task',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Review',
    }).createdCardId!;
    const currentTaskPayload = srcCtrl.getCard(aiTaskId)!.typePayload as AITaskPayload;
    srcCtrl.applyMutation({
      type: 'updateCard',
      cardId: aiTaskId,
      patch: {
        typePayload: {
          ...currentTaskPayload,
          promptSegments: [
            { type: 'text', text: 'Follow ' },
            { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: scratchId } },
          ],
        },
      },
    });

    const boardId = srcCtrl.applyMutation({
      type: 'createCard',
      cardType: 'file_board',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Files',
    }).createdCardId!;
    srcCtrl.applyMutation({
      type: 'updateCard',
      cardId: boardId,
      patch: {
        typePayload: {
          viewMode: 'grid',
          defaultStorageMode: 'managed',
          items: [
            {
              id: newUpperUUID(),
              name: 'file.bin',
              mode: 'managed',
              assetSha256: vaultSha,
              fileExt: 'bin',
              mimeType: 'application/octet-stream',
              byteSize: vaultBuf.byteLength,
              addedAtMs: Date.now(),
            },
          ],
        } satisfies FileBoardPayload,
      },
    });

    srcCtrl.applyMutation({
      type: 'upsertZone',
      zone: {
        id: newUpperUUID(),
        profileId: srcCtrl.getActiveProfileId(),
        title: 'Agents',
        tint: 'blue',
        expandedFrame: { x: 10, y: 10, width: 400, height: 300 },
        collapsedFrame: { x: 10, y: 10, width: 112, height: 112 },
        isMinimized: false,
        minimizedCardIds: [aiTaskId],
        zIndex: 0,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      },
    });

    const snapshot = srcCtrl.getPortableSnapshot();
    const jsonStr = buildExportJson({
      scope: { kind: 'profile', profileId: srcCtrl.getActiveProfileId() },
      profiles: snapshot.profiles,
      zones: snapshot.zones,
      cards: snapshot.cards,
      portableSettings: snapshot.settings,
      imageStore: srcImages,
      options: { sanitizeForSharing: false, omitImages: false },
    });
    const bytes = Buffer.from(jsonStr, 'utf8');

    const dstDir = makeTempDir();
    const dstSqlite = new SummonSqliteStore(dstDir);
    const dstStore = new StorePersistence(dstDir);
    const dstImages = new ImageAssetStore(dstDir);
    const dstCtrl = new WorkspaceController(dstStore, dstImages, { sqliteStore: dstSqlite });

    const validated = inspectImportBytes(bytes);
    expect(validated.envelope.zones?.length).toBe(1);
    expect(Object.keys(validated.envelope.embeddedVaultAssets ?? {}).length).toBe(1);

    const res = dstCtrl.commitValidatedImport(validated, {
      mode: 'importAsNewProfiles',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });
    expect(res.importedProfileCount).toBe(1);
    expect(dstImages.findVaultAssetPath(vaultSha, 'bin')).not.toBeNull();

    const importedCards = Object.values(dstCtrl.getCardsById()).filter(
      (c) => c.profileId === res.firstImportedProfileId
    );
    const impScratch = importedCards.find((c) => c.cardType === 'scratchpad')!;
    const impTask = importedCards.find((c) => c.cardType === 'ai_task')!;
    expect(impScratch.id).not.toBe(scratchId);
    const refSeg = (impTask.typePayload as AITaskPayload).promptSegments.find((s) => s.type === 'reference');
    expect(refSeg && refSeg.type === 'reference' ? refSeg.reference.targetCardId : null).toBe(impScratch.id);

    const impZone = dstCtrl.getZonesForProfile(res.firstImportedProfileId!)[0];
    expect(impZone.minimizedCardIds).toEqual([impTask.id]);

    // Also test remapCardReferences directly
    const directMap = new Map<string, string>([[impScratch.id, 'NEW-SCRATCH-ID']]);
    const remapped = remapCardReferences(impTask, directMap);
    const rSeg = (remapped.typePayload as AITaskPayload).promptSegments.find((s) => s.type === 'reference');
    expect(rSeg && rSeg.type === 'reference' ? rSeg.reference.targetCardId : null).toBe('NEW-SCRATCH-ID');

    srcSqlite.closeAndCheckpoint();
    dstSqlite.closeAndCheckpoint();
  });

  it('merges Checklist items with item-level LWW and prioritizes ActiveCardRuntimeRegistry badges', () => {
    const profileId = newUpperUUID();
    const cardId = newUpperUUID();
    const itemA = newUpperUUID();
    const itemB = newUpperUUID();
    const now = new Date().toISOString();

    const baseCard = {
      id: cardId,
      profileId,
      cardType: 'checklist' as const,
      title: 'Release',
      cardDescription: '',
      segments: [],
      labelMode: 'text' as const,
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
      backgroundColorHex: '#FFFFFF',
      foregroundColorHex: '#111111',
      colorPresetId: null,
      isDedicatedVisible: true,
      hasBeenDisplayedOnCanvas: true,
      frame: { x: 0, y: 0, width: 220, height: 140 },
      zIndex: 1,
      createdAt: now,
      updatedAt: now,
    };

    const serverCard = {
      ...baseCard,
      typePayload: {
        items: [
          { id: itemA, text: 'Lint', isChecked: true, defaultChecked: false, updatedAtMs: 2000 },
          { id: itemB, text: 'Test', isChecked: false, defaultChecked: false, updatedAtMs: 1000 },
        ],
        outputSeparator: 'double_newline',
      } satisfies ChecklistPayload,
    };
    const incomingCard = {
      ...baseCard,
      typePayload: {
        items: [
          { id: itemA, text: 'Lint', isChecked: false, defaultChecked: false, updatedAtMs: 1000 },
          { id: itemB, text: 'Test', isChecked: true, defaultChecked: false, updatedAtMs: 2500 },
        ],
        outputSeparator: 'double_newline',
      } satisfies ChecklistPayload,
    };

    const outcome = mergeCardDeterministic(
      { card: serverCard, serverRev: 5, deletedAtMs: null, fieldTimestamps: { typePayload: 2000 } },
      {
        baseRev: 4,
        clientTimestampMs: 2500,
        actorDeviceId: 'DEV-B',
        actorDeviceName: 'Win B',
        changedFields: ['typePayload'],
        incomingCard,
      }
    );
    const items = (outcome.winningCard.typePayload as ChecklistPayload).items;
    expect(items.find((i) => i.id === itemA)?.isChecked).toBe(true);
    expect(items.find((i) => i.id === itemB)?.isChecked).toBe(true);

    const reg = new ActiveCardRuntimeRegistry();
    reg.setState('c1', { kind: 'completed', unread: true });
    reg.setState('c2', { kind: 'running', detail: 'Claude Code' });
    reg.setState('c3', { kind: 'needsInput', prompt: 'Approve edit?' });
    expect(reg.aggregateState(['c1', 'c2']).kind).toBe('running');
    expect(reg.aggregateState(['c1', 'c2', 'c3']).kind).toBe('needsInput');
  });

  it('defaults Spatial Zones to frosted_blur and round-trips zone description, surfaceStyle, and Light/Dark colors through SQLite', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const store = new StorePersistence(dir);
    const images = new ImageAssetStore(dir);
    const ctrl = new WorkspaceController(store, images, { sqliteStore: sqlite });

    const zoneId = newUpperUUID();
    const now = new Date().toISOString();
    ctrl.applyMutation({
      type: 'upsertZone',
      zone: {
        id: zoneId,
        profileId: ctrl.getActiveProfileId(),
        title: 'Sprint Cluster',
        zoneDescription: 'Active sprint prompts and terminals',
        tint: 'violet',
        surfaceStyle: 'frosted_blur',
        backgroundColorHex: '#EEF2FF',
        foregroundColorHex: '#1E1B4B',
        darkBackgroundColorHex: '#1E1B4B',
        darkForegroundColorHex: '#EEF2FF',
        colorPresetId: null,
        expandedFrame: { x: 20, y: 20, width: 420, height: 300 },
        collapsedFrame: { x: 20, y: 20, width: 180, height: 48 },
        isMinimized: false,
        minimizedCardIds: [],
        zIndex: 2,
        createdAt: now,
        updatedAt: now,
      },
    });
    sqlite.closeAndCheckpoint();

    // Reload from disk SQLite and confirm every new inspector field survives intact
    const sqlite2 = new SummonSqliteStore(dir);
    const store2 = new StorePersistence(dir);
    const images2 = new ImageAssetStore(dir);
    const ctrl2 = new WorkspaceController(store2, images2, { sqliteStore: sqlite2 });
    const loaded = ctrl2.getZonesForProfile(ctrl2.getActiveProfileId()).find((z) => z.id === zoneId)!;
    expect(loaded.zoneDescription).toBe('Active sprint prompts and terminals');
    expect(loaded.surfaceStyle).toBe('frosted_blur');
    expect(loaded.backgroundColorHex).toBe('#EEF2FF');
    expect(loaded.foregroundColorHex).toBe('#1E1B4B');
    expect(loaded.darkBackgroundColorHex).toBe('#1E1B4B');
    expect(loaded.darkForegroundColorHex).toBe('#EEF2FF');

    // Legacy zone without `surfaceStyle` decodes to frosted_blur by default
    const legacy = decodeSpatialZone({
      id: newUpperUUID(),
      profileId: ctrl2.getActiveProfileId(),
      title: 'Legacy Zone',
      tint: 'neutral',
      expandedFrame: { x: 0, y: 0, width: 320, height: 220 },
      collapsedFrame: { x: 0, y: 0, width: 160, height: 44 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 0,
    });
    expect(legacy).not.toBeNull();
    expect(legacy!.surfaceStyle).toBe('frosted_blur');
    expect(legacy!.zoneDescription).toBe('');

    sqlite2.closeAndCheckpoint();
  });
});
