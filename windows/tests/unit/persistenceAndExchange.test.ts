import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  ImageAssetError,
  ImageAssetStore,
  parseImageHeaderBounds,
} from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import {
  WorkspaceExchangeError,
  buildExportJson,
  inspectImportBytes,
  inspectImportFile,
  isPrivateOrLocalURL,
} from '../../src/main/persistence/workspaceExchange';
import { WorkspaceController } from '../../src/main/workspaceController';

const FIXTURES_DIR = path.resolve(__dirname, '../../../shared/test-fixtures');
const MAC_PNG_SHA256 = '8a45727c554848f4072b3f11420b103b8e593abc464861977b3273a815b737e1';
const MAC_PNG_BASE64 =
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAGUlEQVR4nGOwbvr2nxLMMGrAqAGjBgwXAwCGGLIfFYFKqwAAAABJRU5ErkJggg==';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-test-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()!;
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe('Persistence, Image Sanitizer & Cross-OS .summon.json Golden Fixtures', () => {
  it('seeds local.json cleanly from legacy-mac-store-v1.json and isolates local writes from store.json', async () => {
    const dir = makeTempDir();
    const legacySrc = path.join(FIXTURES_DIR, 'legacy-mac-store-v1.json');
    fs.copyFileSync(legacySrc, path.join(dir, 'store.json'));

    const persistence = new StorePersistence(dir);
    const loaded = persistence.loadAll();
    expect(loaded.status).toBe('loaded');
    expect(loaded.seededLocalFromLegacy).toBe(true);
    expect(loaded.portable.profiles[0].name).toBe('Legacy Personal');
    expect(loaded.local.launchAtLogin).toBe(true);
    expect(loaded.local.showInDockOrTaskbar).toBe(true);
    expect(loaded.local.autoPasteEnabled).toBe(false);
    expect(loaded.local.shortcutsByOS.macos?.keyCode).toBe(49);
    expect(loaded.local.drafts).toHaveLength(1);
    expect(fs.existsSync(path.join(dir, 'local.json'))).toBe(true);

    // Dirty-flag isolation: switching profiles updates local.json WITHOUT touching store.json
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(persistence, imageStore);
    const created = controller.applyMutation({
      type: 'createProfile',
      name: 'Second Board',
      usableSize: { width: 1280, height: 800 },
    });
    expect(created.ok).toBe(true);
    await controller.waitForIdle();

    const storeBefore = fs.statSync(persistence.storePath).mtimeMs;
    await new Promise((r) => setTimeout(r, 25));
    const sw = controller.applyMutation({
      type: 'switchProfile',
      profileId: loaded.portable.profiles[0].id,
    });
    expect(sw.ok).toBe(true);
    await controller.waitForIdle();
    const storeAfter = fs.statSync(persistence.storePath).mtimeMs;
    expect(storeAfter).toBe(storeBefore);
  });

  it('recovers automatically from store.json.bak on primary corruption and silently resets bad local.json', () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const initial = persistence.loadAll();
    expect(initial.status).toBe('fresh');

    // Second save creates store.json.bak
    persistence.savePortableSync(initial.portable);
    expect(fs.existsSync(persistence.backupPath)).toBe(true);

    // Corrupt primary store.json and local.json
    fs.writeFileSync(persistence.storePath, '{not valid json', 'utf8');
    fs.writeFileSync(persistence.localPath, '{corrupt local', 'utf8');

    const recovered = persistence.loadAll();
    expect(recovered.status).toBe('recoveredFromBackup');
    expect(recovered.portable.profiles[0].name).toBe('Personal');
    expect(recovered.local.autoPasteEnabled).toBe(true);
  });

  it('validates image headers strictly (pixel bombs, dimensions, magic bytes) and deduplicates by SHA-256', () => {
    const dir = makeTempDir();
    const imageStore = new ImageAssetStore(dir);
    const validPng = Buffer.from(MAC_PNG_BASE64, 'base64');

    const header = parseImageHeaderBounds(validPng);
    expect(header).toEqual({ format: 'png', width: 16, height: 16 });

    const assetId = imageStore.importImageBuffer(validPng);
    expect(assetId).toBe(MAC_PNG_SHA256);
    expect(imageStore.getDataUrl(assetId)).toMatch(/^data:image\/png;base64,/);

    // Pixel bomb: valid PNG signature + IHDR claiming 10,000 x 10,000 = 100 MP (> 64 MP limit)
    const bomb = Buffer.alloc(32);
    validPng.copy(bomb, 0, 0, 24);
    bomb.writeUInt32BE(10_000, 16);
    bomb.writeUInt32BE(10_000, 20);
    expect(() => parseImageHeaderBounds(bomb)).toThrow(ImageAssetError);

    // Invalid magic bytes
    expect(() => parseImageHeaderBounds(Buffer.from('<html>not an image</html>'))).toThrow(ImageAssetError);

    // Prune unused assets
    expect(imageStore.pruneUnusedAssets(new Set())).toBe(1);
    expect(imageStore.readAssetBytes(assetId)).toBeNull();
  });

  it('imports macOS golden fixture mac-workspace-v1.summon.json losslessly with PNG staging & @ DAG remapping', () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(persistence, imageStore);

    const payload = inspectImportFile(path.join(FIXTURES_DIR, 'mac-workspace-v1.summon.json'), {
      homeDirectory: 'C:\\Users\\alex',
      directoryExists: () => false,
    });
    expect(payload.summary.profileCount).toBe(2);
    expect(payload.summary.snippetCount).toBe(3);
    expect(payload.summary.terminalCount).toBe(2);
    expect(payload.summary.browserCount).toBe(1);
    expect(payload.summary.embeddedImageCount).toBe(1);
    expect(payload.summary.customThemeCount).toBe(1);
    expect(payload.summary.missingTerminalPathCount).toBe(2);

    // Mode 1: importAsNewProfiles
    const commit = controller.commitValidatedImport(payload, {
      mode: 'importAsNewProfiles',
      importCustomThemes: true,
      applyImportedActiveTheme: false,
    });
    expect(commit.importedProfileCount).toBe(2);
    expect(commit.importedCardCount).toBe(6);
    expect(commit.importedImageCount).toBe(1);
    expect(commit.importedThemeCount).toBe(1);

    // Confirm existing "Personal" caused imported "Personal" to be suffixed cleanly
    const names = controller.getProfiles().map((p) => p.name);
    expect(names).toContain('Personal');
    expect(names).toContain('Personal (Imported)');
    expect(names).toContain('Work');

    // Verify 3-level @ reference chain got remapped to fresh uppercase UUIDs
    const importedReview = Object.values(controller.getCardsById()).find((c) => c.title === 'PR Review Prompt')!;
    expect(importedReview.id).not.toBe('AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA3');
    const refSeg = importedReview.segments.find((s) => s.type === 'reference');
    expect(refSeg?.type).toBe('reference');
    if (refSeg?.type === 'reference') {
      expect(controller.getCard(refSeg.reference.targetCardId)?.title).toBe('Review Checklist');
    }
  });

  it('decodes windows-workspace-v1.summon.json preserving unknown fields, legacy blur alias & fractional dates', () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(persistence, imageStore);

    const payload = inspectImportFile(path.join(FIXTURES_DIR, 'windows-workspace-v1.summon.json'), {
      homeDirectory: 'C:\\Users\\alex',
      directoryExists: () => false,
    });
    expect(payload.envelope.appearance?.backdropBlurStyle).toBe('clearFrost'); // decoded from legacy frostedGlass
    expect(payload.summary.canAddIntoActiveProfile).toBe(true);

    // Mode 3: replaceWorkspace writes store.pre-import.bak & preserves local.json
    controller.applyMutation({ type: 'updateLocalSettings', patch: { autoPasteEnabled: false } });
    controller.commitValidatedImport(payload, {
      mode: 'replaceWorkspace',
      importCustomThemes: true,
      applyImportedActiveTheme: true,
    });

    expect(fs.existsSync(persistence.preImportBackupPath)).toBe(true);
    expect(controller.getLocalSettings().autoPasteEnabled).toBe(false);

    // Verify futureUnknownMetadata survived round-trip into store.json!
    const rawSaved = JSON.parse(fs.readFileSync(persistence.storePath, 'utf8'));
    const basePrompt = rawSaved.cards.find((c: { title: string }) => c.title === 'Base Prompt');
    expect(basePrompt.futureUnknownMetadata).toEqual({ tag: 'preserve-or-ignore' });
  });

  it('handles raw store.json recovery and rejects/flags all invalid golden payloads safely', () => {
    const legacyRecovery = inspectImportFile(path.join(FIXTURES_DIR, 'legacy-mac-store-v1.json'));
    expect(legacyRecovery.summary.isRawStoreRecovery).toBe(true);
    expect(legacyRecovery.summary.profileCount).toBe(1);

    expect(() =>
      inspectImportFile(path.join(FIXTURES_DIR, 'invalid-payloads/future-schema-99.summon.json'))
    ).toThrow(WorkspaceExchangeError);

    const cyclic = inspectImportFile(path.join(FIXTURES_DIR, 'invalid-payloads/cyclic-refs.summon.json'));
    expect(cyclic.summary.cyclicReferenceCount).toBeGreaterThan(0);

    const badAsset = inspectImportFile(path.join(FIXTURES_DIR, 'invalid-payloads/bad-asset-id.summon.json'));
    expect(badAsset.summary.skippedInvalidAssetCount).toBeGreaterThan(0);

    const fakePng = inspectImportFile(path.join(FIXTURES_DIR, 'invalid-payloads/fake-png-asset.summon.json'));
    const dir = makeTempDir();
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir));
    const res = controller.commitValidatedImport(fakePng, {
      mode: 'importAsNewProfiles',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });
    expect(res.skippedImageCount).toBeGreaterThan(0);
    expect(res.importedCardCount).toBeGreaterThan(0);
  });

  it('exports sanitized .summon.json with whole-second dates, single customThemes array & private URL stripping', () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(persistence, imageStore);

    const term = controller.applyMutation({
      type: 'createCard',
      cardType: 'terminal',
      usableSize: { width: 1280, height: 800 },
    });
    controller.applyMutation({
      type: 'updateCard',
      cardId: term.createdCardId!,
      patch: { terminalDirectory: 'D:\\secret\\client', terminalCommand: 'secret-cli --token abc' },
    });
    const br = controller.applyMutation({
      type: 'createCard',
      cardType: 'browser',
      usableSize: { width: 1280, height: 800 },
    });
    controller.applyMutation({
      type: 'updateCard',
      cardId: br.createdCardId!,
      patch: { browserURL: 'http://localhost:3000/admin' },
    });

    const json = buildExportJson({
      scope: { kind: 'workspace' },
      profiles: controller.getProfiles(),
      cards: Object.values(controller.getCardsById()),
      portableSettings: controller.getPortableSettings(),
      imageStore,
      options: {
        sanitizeForSharing: true,
        clearTerminalCommands: true,
        clearPrivateBrowserURLs: true,
        omitImages: false,
      },
    });
    const parsed = JSON.parse(json);
    expect(parsed.sourcePlatform).toBe('windows');
    expect(parsed.exportedAt).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/);
    expect(parsed.appearance.customThemes).toEqual([]);
    expect(parsed.cards.find((c: { cardType: string }) => c.cardType === 'terminal').terminalDirectory).toBe('');
    expect(parsed.cards.find((c: { cardType: string }) => c.cardType === 'terminal').terminalCommand).toBe('');
    expect(parsed.cards.find((c: { cardType: string }) => c.cardType === 'browser').browserURL).toBe('');
    expect(isPrivateOrLocalURL('192.168.1.50:8080')).toBe(true);
    expect(isPrivateOrLocalURL('https://developer.mozilla.org')).toBe(false);

    // Round-trip inspect our own Windows export
    const rechecked = inspectImportBytes(json);
    expect(rechecked.summary.totalCardCount).toBe(2);
  });

  it('coalesces rapid mutations behind async debounce, flushes synchronously on quit, and prevents stale debounce overwrite on replaceWorkspace', async () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir, undefined, { saveDebounceMs: 60 });
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(persistence, imageStore);

    const saveAsyncSpy = vi.spyOn(persistence, 'savePortableAsync');

    // Rapid burst of 15 mutations should coalesce into a single async disk write
    const cId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Draft 0',
    }).createdCardId!;
    for (let i = 1; i <= 14; i++) {
      controller.applyMutation({ type: 'updateCard', cardId: cId, patch: { title: `Draft ${i}` } });
    }
    expect(persistence.hasPendingWrites()).toBe(true);
    expect(saveAsyncSpy).toHaveBeenCalledTimes(0);

    await new Promise((r) => setTimeout(r, 110));
    await persistence.waitForIdle();
    expect(saveAsyncSpy).toHaveBeenCalledTimes(1);
    const savedAfterBurst = JSON.parse(fs.readFileSync(persistence.storePath, 'utf8'));
    expect(savedAfterBurst.cards.find((c: { id: string }) => c.id === cId)?.title).toBe('Draft 14');

    // Queue another debounced edit, then immediately commit a `replaceWorkspace` import:
    // the older debounced timer MUST be cancelled so it never overwrites the newly imported workspace!
    controller.applyMutation({ type: 'updateCard', cardId: cId, patch: { title: 'Stale Pre-Import Edit' } });
    expect(persistence.hasPendingWrites()).toBe(true);

    const payload = inspectImportFile(path.join(FIXTURES_DIR, 'windows-workspace-v1.summon.json'), {
      homeDirectory: 'C:\\Users\\alex',
      directoryExists: () => false,
    });
    controller.commitValidatedImport(payload, {
      mode: 'replaceWorkspace',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });

    await new Promise((r) => setTimeout(r, 110));
    const afterWait = JSON.parse(fs.readFileSync(persistence.storePath, 'utf8'));
    expect(afterWait.cards.some((c: { title: string }) => c.title === 'Stale Pre-Import Edit')).toBe(false);
    expect(afterWait.cards.some((c: { title: string }) => c.title === 'Base Prompt')).toBe(true);

    // Orderly quit flush writes pending state synchronously before exit
    const nextCardId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Flush On Quit',
    }).createdCardId!;
    controller.flushSync();
    expect(persistence.hasPendingWrites()).toBe(false);
    const flushed = JSON.parse(fs.readFileSync(persistence.storePath, 'utf8'));
    expect(flushed.cards.some((c: { id: string }) => c.id === nextCardId)).toBe(true);
  });
});
