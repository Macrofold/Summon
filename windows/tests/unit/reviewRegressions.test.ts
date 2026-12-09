import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { sanitizeCardForSharing } from '../../src/shared/cardBehaviorRegistry';
import { parsePlaceholders, renderPlaceholders } from '../../src/shared/placeholderEngine';
import { validateReference } from '../../src/shared/referenceGraph';
import { resolveCard } from '../../src/shared/referenceResolver';
import { duplicateProfileAsLocalOnly } from '../../src/shared/syncConflictResolver';
import { segmentsToTiptapDoc, tiptapDocToSegments } from '../../src/shared/tiptapCodec';
import { getThemeById, resolveCardColorsForTheme, resolveTheme } from '../../src/shared/themes';
import {
  AITaskPayload,
  Card,
  ContentSegment,
  MacroPayload,
  Profile,
  SpatialZone,
  newUpperUUID,
  normalizeSegments,
} from '../../src/shared/types';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import { ClipboardService } from '../../src/main/clipboardService';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WorkspaceController } from '../../src/main/workspaceController';

const tempDirs: string[] = [];

function makeTempDir(prefix: string): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()!;
    try {
      fs.rmSync(dir, { recursive: true, force: true });
    } catch {
      // ignore
    }
  }
});

describe('Review regression guards (Windows)', () => {
  it('validates all 8 bundled starter boards for canonical provider IDs, syntax, and comfortable card heights', () => {
    const boardsDir = path.resolve(__dirname, '../../resources/starter-boards');
    const files = fs.readdirSync(boardsDir).filter((f) => f.endsWith('.summon.json')).sort();
    expect(files.length).toBe(8);

    for (const file of files) {
      const payload = inspectImportBytes(fs.readFileSync(path.join(boardsDir, file)));
      for (const card of payload.envelope.cards) {
        expect(card.frame.height, `${file}:${card.title}`).toBeGreaterThanOrEqual(108);
        if (card.cardType === 'ai_task' && card.typePayload && 'providerId' in card.typePayload) {
          const ai = card.typePayload as AITaskPayload;
          expect(ai.providerId, `${file}:${card.title}`).toContain(':');
          expect(ai.branchPattern, `${file}:${card.title}`).not.toContain('{{');
        }
        if (card.cardType === 'ai_chat' && card.typePayload && 'providerId' in card.typePayload) {
          expect((card.typePayload as { providerId: string }).providerId).toContain(':');
        }
        if (card.cardType === 'launcher' && card.typePayload && 'target' in card.typePayload) {
          expect((card.typePayload as { target: string }).target).not.toContain('clipboard|urlencode');
        }
        for (const seg of card.segments) {
          if (seg.type === 'text') {
            const doc = parsePlaceholders(seg.text);
            for (const f of doc.fields) {
              expect(f.displayLabel, `${file}:${card.title}:${f.rawSyntax}`).not.toContain('|');
            }
          }
        }
      }
    }
  });

  it('isolates per-occurrence placeholder transforms and clamps extreme date offsets', () => {
    const doc = parsePlaceholders('echo {{Branch}} && git checkout {{shellquote: Branch}}');
    const rendered = renderPlaceholders(doc, { branch: 'feat/a b' }, {
      now: new Date('2026-12-01T12:00:00Z'),
      clipboardText: '',
      activeAppName: '',
      shellDialect: 'posix',
    });
    expect(rendered).toBe("echo feat/a b && git checkout 'feat/a b'");

    const extreme = parsePlaceholders('Due {{date: +999999999 business days}}');
    const out = renderPlaceholders(extreme, {}, {
      now: new Date('2026-12-01T12:00:00Z'),
      clipboardText: '',
      activeAppName: '',
      shellDialect: 'posix',
    });
    expect(out.startsWith('Due 2')).toBe(true);
  });

  it('escapes untrusted @Terminal outputs and disablePlaceholders snippets, and omits dangling empty checklist bullets', () => {
    const profileId = newUpperUUID();
    const now = '2026-12-01T12:00:00Z';
    const base = {
      profileId,
      cardDescription: '',
      labelMode: 'text' as const,
      showTitleOnCard: true,
      symbolName: null,
      imageAssetId: null,
      terminalDirectory: '~',
      terminalCommand: '',
      terminalShell: null,
      showMiniTerminalOnCard: true,
      browserURL: 'https://example.com',
      browserExpandedFrame: null,
      presets: [],
      backgroundColorHex: '#18181B',
      foregroundColorHex: '#F4F4F5',
      colorPresetId: null,
      isDedicatedVisible: true,
      hasBeenDisplayedOnCanvas: true,
      frame: { x: 0, y: 0, width: 220, height: 120 },
      zIndex: 1,
      createdAt: now,
      updatedAt: now,
    };

    const term: Card = { ...base, id: newUpperUUID(), cardType: 'terminal', title: 'Logs', segments: [], typePayload: null };
    const disabled: Card = {
      ...base,
      id: newUpperUUID(),
      cardType: 'snippet',
      title: 'Raw',
      segments: [{ type: 'text', text: 'Literal {{clipboard}} and {{Secret}}' }],
      typePayload: { disablePlaceholders: true },
    };
    const checklist: Card = {
      ...base,
      id: newUpperUUID(),
      cardType: 'checklist',
      title: 'Tasks',
      segments: [],
      typePayload: {
        outputSeparator: 'markdown_bullets',
        items: [
          { id: newUpperUUID(), text: '   ', isChecked: true, defaultChecked: false, linkedCardId: null, updatedAtMs: 1 },
          { id: newUpperUUID(), text: 'Ship release', isChecked: true, defaultChecked: false, linkedCardId: null, updatedAtMs: 1 },
        ],
      },
    };
    const root: Card = {
      ...base,
      id: newUpperUUID(),
      cardType: 'snippet',
      title: 'Root',
      segments: [
        { type: 'text', text: 'Logs: ' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: term.id } },
        { type: 'text', text: '\nRaw: ' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: disabled.id } },
        { type: 'text', text: '\nChecklist:\n' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: checklist.id } },
        { type: 'text', text: '\nAuthor: {{Author}}' },
      ],
      typePayload: null,
    };

    const cardsById = { [term.id]: term, [disabled.id]: disabled, [checklist.id]: checklist, [root.id]: root };
    const resolved = resolveCard(root.id, profileId, cardsById, {
      runtimeOutputs: { terminalLinesByCardId: { [term.id]: ['Injected {{clipboard}} token'] } },
      escapeUntrustedPlaceholders: true,
    });
    expect(resolved.ok).toBe(true);
    if (!resolved.ok) return;

    const doc = parsePlaceholders(resolved.text);
    expect(doc.fields.map((f) => f.canonicalKey)).toEqual(['author']);
    expect(doc.pieces.some((p) => p.kind === 'system')).toBe(false);

    const rendered = renderPlaceholders(doc, { author: 'Mike' }, {
      now: new Date('2026-12-01T12:00:00Z'),
      clipboardText: 'TOP_SECRET',
      activeAppName: '',
      shellDialect: 'posix',
    });
    expect(rendered).toContain('Injected {{clipboard}} token');
    expect(rendered).toContain('Literal {{clipboard}} and {{Secret}}');
    expect(rendered).not.toContain('TOP_SECRET');
    expect(rendered).not.toContain('- \n');
    expect(rendered).toContain('- Ship release');
  });

  it('preserves CardReference.options through normalizeSegments and TipTap codec round-trip', () => {
    const segs: ContentSegment[] = [
      { type: 'text', text: 'Output: ' },
      {
        type: 'reference',
        reference: {
          occurrenceId: newUpperUUID(),
          targetCardId: newUpperUUID(),
          options: { terminalLineCount: 25, wrapInCodeFence: false },
        },
      },
    ];
    const normalized = normalizeSegments(segs);
    const doc = segmentsToTiptapDoc(normalized);
    const roundTripped = tiptapDocToSegments(doc);
    expect(roundTripped[1].type).toBe('reference');
    if (roundTripped[1].type === 'reference') {
      expect(roundTripped[1].reference.options).toEqual({ terminalLineCount: 25, wrapInCodeFence: false });
    }
  });

  it('commits Spatial Zone drag atomically with canonical sync field groups and strips setupCommand on sharing export', () => {
    const dir = makeTempDir('summon-win-review-');
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const sqlite = new SummonSqliteStore(dir);
    const ctrl = new WorkspaceController(persistence, imageStore, {
      sqliteStore: sqlite,
      isSyncOutboxEnabled: () => true,
    });

    const profileId = ctrl.getActiveProfileId();
    const cardRes = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'ai_task',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Fix Bug',
    });
    expect(cardRes.ok).toBe(true);
    const cardId = cardRes.createdCardId!;

    const zone: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Work',
      tint: 'blue',
      expandedFrame: { x: 40, y: 40, width: 400, height: 300 },
      collapsedFrame: { x: 40, y: 40, width: 200, height: 52 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 1,
      createdAt: '2026-12-01T12:00:00Z',
      updatedAt: '2026-12-01T12:00:00Z',
    };
    expect(ctrl.applyMutation({ type: 'upsertZone', zone }).ok).toBe(true);

    const deltas: string[] = [];
    ctrl.subscribeDelta((d) => deltas.push(d.kind));

    const movedZone: SpatialZone = {
      ...zone,
      expandedFrame: { ...zone.expandedFrame, x: 100, y: 90 },
    };
    const commitRes = ctrl.applyMutation({
      type: 'commitZoneDrag',
      zone: movedZone,
      cardMoves: [{ cardId, frame: { x: 120, y: 120, width: 220, height: 120 } }],
    });
    expect(commitRes.ok).toBe(true);
    expect(deltas).toEqual(['zoneDragCommitted']);
    expect(ctrl.getCard(cardId)?.frame.x).toBe(120);

    const outbox = sqlite.fetchReadyOutbox(50);
    const zoneOutbox = outbox.find((m) => m.entityType === 'zone' && m.entityId === zone.id);
    expect(zoneOutbox?.changedFields.sort()).toEqual([
      'appearance',
      'frame',
      'minimized',
      'tint',
      'title',
      'zoneDescription',
    ]);

    // Verify sanitizeForSharing strips AITask setupCommand and Option-B remaps minimizedCardIds & Macro targetProfileId
    const aiCard = ctrl.getCard(cardId)!;
    const withSetup: Card = {
      ...aiCard,
      typePayload: { ...(aiCard.typePayload as AITaskPayload), setupCommand: 'cp ~/.secret .env' },
    };
    const sanitized = sanitizeCardForSharing(
      withSetup,
      {
        sanitizeForSharing: true,
        clearTerminalCommands: false,
        clearPrivateBrowserURLs: false,
        omitImages: false,
      },
      { normalizeTerminalPath: (p) => p, isPrivateOrLocalURL: () => false }
    );
    expect((sanitized.typePayload as AITaskPayload).setupCommand).toBe('');

    const macroCard: Card = {
      ...aiCard,
      id: newUpperUUID(),
      cardType: 'macro',
      title: 'Switch & Run',
      typePayload: {
        steps: [
          {
            id: newUpperUUID(),
            kind: 'switch_profile',
            targetProfileId: profileId,
            aiRunMode: 'wait',
            browserAction: 'open',
            pinAction: 'pin',
            delaySeconds: 1,
          },
        ],
        errorPolicy: 'stop_on_error',
        dismissOverlayOnComplete: true,
      } satisfies MacroPayload,
    };
    const profile: Profile = ctrl.getProfiles()[0];
    const dup = duplicateProfileAsLocalOnly(
      profile,
      [aiCard, macroCard],
      1,
      new Set([profile.name.toLowerCase()]),
      [{ ...movedZone, isMinimized: true, minimizedCardIds: [aiCard.id] }]
    );
    expect(dup.zones[0].minimizedCardIds[0]).not.toBe(aiCard.id);
    const dupMacro = dup.cards.find((c) => c.cardType === 'macro')!;
    expect((dupMacro.typePayload as MacroPayload).steps[0].targetProfileId).toBe(dup.profile.id);

    // Non-prose target rejection in @ mention graph
    const browserCard: Card = { ...aiCard, id: newUpperUUID(), cardType: 'browser', title: 'Docs' };
    const rej = validateReference(
      aiCard.id,
      browserCard.id,
      profileId,
      { [aiCard.id]: aiCard, [browserCard.id]: browserCard },
      true
    );
    expect(rej).toEqual({ kind: 'unsupportedTargetType', targetTitle: 'Docs', cardType: 'browser' });

    // Verified vault asset storage round-trip
    const blob = Buffer.from('hello-vault-pdf-payload');
    const sha = crypto.createHash('sha256').update(blob).digest('hex');
    expect(imageStore.storeVerifiedVaultAsset(sha, 'pdf', blob)).toBe(true);
    expect(imageStore.storeVerifiedVaultAsset(sha, 'pdf', Buffer.from('tampered'))).toBe(false);
    expect(imageStore.readVaultAssetBytes(sha, 'pdf')?.bytes.equals(blob)).toBe(true);

    sqlite.closeAndCheckpoint();
  });

  it('round-trips developerMode, dark card colors, zones, and _unknownFields through SQLite WAL and store.json', () => {
    const dir = makeTempDir('summon-win-schema-rt-');
    const persistence = new StorePersistence(dir);
    const sqlite = new SummonSqliteStore(dir);

    const loaded = sqlite.loadWorkspace();
    const profileId = loaded.portable.profiles[0].id;
    const now = '2026-12-04T00:56:00Z';
    const card: Card = {
      id: newUpperUUID(),
      profileId,
      cardType: 'scratchpad',
      title: '',
      cardDescription: '',
      labelMode: 'text',
      showTitleOnCard: true,
      symbolName: null,
      imageAssetId: null,
      segments: [],
      terminalDirectory: '~',
      terminalCommand: '',
      terminalShell: null,
      showMiniTerminalOnCard: true,
      browserURL: 'https://example.com',
      browserExpandedFrame: null,
      presets: [],
      typePayload: { markdown: '# Hello', isLocked: false },
      backgroundColorHex: '#FFFDF7',
      foregroundColorHex: '#18181B',
      darkBackgroundColorHex: '#23202E',
      darkForegroundColorHex: '#F2EEFF',
      colorPresetId: 'lavender',
      isDedicatedVisible: true,
      hasBeenDisplayedOnCanvas: true,
      frame: { x: 80, y: 120, width: 260, height: 180 },
      zIndex: 2,
      createdAt: now,
      updatedAt: now,
      _unknownFields: { futureFlag: 'preserve-me' },
    };
    const zone: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Deep Focus',
      tint: 'violet',
      expandedFrame: { x: 40, y: 60, width: 420, height: 320 },
      collapsedFrame: { x: 40, y: 60, width: 210, height: 52 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 1,
      createdAt: now,
      updatedAt: now,
    };

    const portableToSave = {
      ...loaded.portable,
      cards: [card],
      zones: [zone],
    };
    const localToSave = {
      ...loaded.local,
      developerMode: true,
    };

    sqlite.replaceWorkspaceAtomic(portableToSave, localToSave, loaded.syncMetadata);
    sqlite.closeAndCheckpoint();

    const reopened = new SummonSqliteStore(dir);
    const afterSql = reopened.loadWorkspace();
    expect(afterSql.local.developerMode).toBe(true);
    expect(afterSql.portable.zones?.length).toBe(1);
    expect(afterSql.portable.zones?.[0].title).toBe('Deep Focus');
    expect(afterSql.portable.cards[0].darkBackgroundColorHex).toBe('#23202E');
    expect(afterSql.portable.cards[0].darkForegroundColorHex).toBe('#F2EEFF');
    expect(afterSql.portable.cards[0]._unknownFields).toEqual({ futureFlag: 'preserve-me' });
    reopened.closeAndCheckpoint();

    // Legacy store.json round-trip also preserves zones and dark card colors
    const jsonDir = makeTempDir('summon-win-json-rt-');
    const jsonPersistence = new StorePersistence(jsonDir);
    jsonPersistence.savePortableSync(portableToSave);
    const reloadedJson = jsonPersistence.loadAll();
    expect(reloadedJson.portable.zones?.length).toBe(1);
    expect(reloadedJson.portable.zones?.[0].id).toBe(zone.id);
    expect(reloadedJson.portable.cards[0].darkBackgroundColorHex).toBe('#23202E');
    expect(reloadedJson.portable.cards[0]._unknownFields).toEqual({ futureFlag: 'preserve-me' });
    void persistence;
  });

  it('allows blank titles on canvas capture cards, keeps new cards on theme_default after editing another card, and preserves CardReference.options on clipboard paste', () => {
    const dir = makeTempDir('summon-win-ux-rt-');
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const sqlite = new SummonSqliteStore(dir);
    const ctrl = new WorkspaceController(persistence, imageStore, { sqliteStore: sqlite });

    for (const cardType of ['scratchpad', 'checklist', 'file_board'] as const) {
      const created = ctrl.applyMutation({
        type: 'createCard',
        cardType,
        usableSize: { width: 1280, height: 800 },
        initialTitle: '',
      });
      expect(created.ok).toBe(true);
      expect(ctrl.getCard(created.createdCardId!)?.title).toBe('');
      expect(ctrl.getCard(created.createdCardId!)?.colorPresetId).toBe('theme_default');
      expect(ctrl.getCard(created.createdCardId!)?.darkBackgroundColorHex).toBeNull();
    }

    // Customizing one card's color must NOT override subsequent new cards away from theme_default
    const firstSnippet = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Prompt A',
    });
    expect(firstSnippet.ok).toBe(true);
    const colorUpdate = ctrl.applyMutation({
      type: 'updateCard',
      cardId: firstSnippet.createdCardId!,
      patch: {
        backgroundColorHex: '#FDF2F8',
        foregroundColorHex: '#4A044E',
        darkBackgroundColorHex: '#2E1426',
        darkForegroundColorHex: '#FCE7F3',
        colorPresetId: 'rose',
      },
    });
    expect(colorUpdate.ok).toBe(true);

    const secondSnippet = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Prompt B',
    });
    expect(secondSnippet.ok).toBe(true);
    const secondCard = ctrl.getCard(secondSnippet.createdCardId!)!;
    expect(secondCard.colorPresetId).toBe('theme_default');
    expect(secondCard.darkBackgroundColorHex).toBeNull();
    expect(secondCard.darkForegroundColorHex).toBeNull();

    // Snippet (like all 10 card types) allows clearing title to optional blank
    const blankRes = ctrl.applyMutation({
      type: 'updateCard',
      cardId: secondCard.id,
      patch: { title: '   ' },
    });
    expect(blankRes.ok).toBe(true);
    expect(ctrl.getCard(secondCard.id)?.title).toBe('');

    // ClipboardService preserves CardReference.options across internal copy/paste
    let clipboardText = '';
    const clip = new ClipboardService(
      { readText: () => clipboardText, writeText: (t) => { clipboardText = t; } },
      { getClipboardSequenceNumber: () => 42 } as unknown as ConstructorParameters<typeof ClipboardService>[1]
    );
    const profileId = ctrl.getActiveProfileId();
    const targetCardId = firstSnippet.createdCardId!;
    clip.writeEditorSelection({
      profileId,
      plainText: 'Hello Ref',
      segments: [
        { type: 'text', text: 'Hello ' },
        {
          type: 'reference',
          reference: {
            occurrenceId: newUpperUUID(),
            targetCardId,
            options: { terminalLineCount: 40, wrapInCodeFence: true },
          },
        },
      ],
    });
    const cardsById: Record<string, Card> = {
      [targetCardId]: ctrl.getCard(targetCardId)!,
      [secondCard.id]: secondCard,
    };
    const pasted = clip.readPastePayload(profileId, secondCard.id, cardsById);
    expect(pasted.mode).toBe('segments');
    if (pasted.mode === 'segments' && pasted.segments) {
      expect(pasted.segments[1].type).toBe('reference');
      if (pasted.segments[1].type === 'reference') {
        expect(pasted.segments[1].reference.options).toEqual({ terminalLineCount: 40, wrapInCodeFence: true });
      }
    }

    sqlite.closeAndCheckpoint();
  });

  it('isolates theme changes per profile, persists them in SQLite, and updates uncustomized cards in Light and Dark mode', () => {
    const dir = makeTempDir('summon-win-profile-theme-');
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const sqlite = new SummonSqliteStore(dir);
    const ctrl = new WorkspaceController(persistence, imageStore, { sqliteStore: sqlite });

    const personalId = ctrl.getBootstrapState().activeProfileId;
    const workRes = ctrl.applyMutation({
      type: 'createProfile',
      name: 'Work',
      usableSize: { width: 1280, height: 800 },
    });
    expect(workRes.ok).toBe(true);
    const workId = workRes.createdProfileId!;

    // Style Personal with Golden Hour + blur, and Work with Gridline + glow
    expect(
      ctrl.applyMutation({
        type: 'updateProfileTheme',
        profileId: personalId,
        patch: {
          themeId: 'golden-hour',
          backdropBlurStyle: 'softMist',
          backdropBlurIntensity: 0.4,
          runningGlowColorHex: '#D9480F',
          hasUnsavedThemeEdits: true,
        },
      }).ok
    ).toBe(true);
    expect(
      ctrl.applyMutation({
        type: 'updateProfileTheme',
        profileId: workId,
        patch: {
          themeId: 'gridline',
          backdropBlurStyle: 'none',
          runningGlowColorHex: '#2B5BFF',
          hasUnsavedThemeEdits: false,
        },
      }).ok
    ).toBe(true);

    // Changing Work's theme must NOT affect Personal's theme
    const state = ctrl.getBootstrapState();
    const personal = state.profiles.find((p) => p.id === personalId)!;
    const work = state.profiles.find((p) => p.id === workId)!;
    expect(personal.themeSettings?.themeId).toBe('golden-hour');
    expect(personal.themeSettings?.backdropBlurStyle).toBe('softMist');
    expect(work.themeSettings?.themeId).toBe('gridline');
    expect(work.themeSettings?.backdropBlurStyle).toBe('none');

    // Create a default card and a custom-colored card in Work
    const defaultCardRes = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Default Card',
    });
    const customCardRes = ctrl.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Custom Card',
    });
    expect(
      ctrl.applyMutation({
        type: 'updateCard',
        cardId: customCardRes.createdCardId!,
        patch: {
          backgroundColorHex: '#E5EAF1',
          foregroundColorHex: '#253244',
          darkBackgroundColorHex: '#212A37',
          darkForegroundColorHex: '#E7EEF8',
          colorPresetId: 'slate',
        },
      }).ok
    ).toBe(true);

    // Even if a theme_default card carries stale darkBackgroundColorHex (e.g. from a Starter Board),
    // switching themes must update it in BOTH Light and Dark mode while leaving custom cards untouched.
    const defaultCard = {
      ...ctrl.getCard(defaultCardRes.createdCardId!)!,
      darkBackgroundColorHex: '#1C1F26',
      darkForegroundColorHex: '#F4F5F7',
    };
    const customCard = ctrl.getCard(customCardRes.createdCardId!)!;

    const goldenLight = resolveTheme(getThemeById('golden-hour'), 'light');
    const goldenDark = resolveTheme(getThemeById('golden-hour'), 'dark');
    const gridDark = resolveTheme(getThemeById('gridline'), 'dark');

    expect(resolveCardColorsForTheme(defaultCard, goldenLight).backgroundHex).toBe(goldenLight.palette.panelSurfaceHex);
    expect(resolveCardColorsForTheme(defaultCard, goldenDark).backgroundHex).toBe(goldenDark.palette.panelSurfaceHex);
    expect(resolveCardColorsForTheme(defaultCard, gridDark).backgroundHex).toBe(gridDark.palette.panelSurfaceHex);
    expect(resolveCardColorsForTheme(defaultCard, goldenDark).backgroundHex).not.toBe(
      resolveCardColorsForTheme(defaultCard, gridDark).backgroundHex
    );
    expect(resolveCardColorsForTheme(customCard, goldenDark).backgroundHex).toBe('#212A37');
    expect(resolveCardColorsForTheme(customCard, gridDark).backgroundHex).toBe('#212A37');

    // Reopen SQLite and confirm both profiles retain their independent themes
    sqlite.closeAndCheckpoint();
    const reopenedSqlite = new SummonSqliteStore(dir);
    const reopenedCtrl = new WorkspaceController(persistence, imageStore, { sqliteStore: reopenedSqlite });
    const reopenedProfiles = reopenedCtrl.getBootstrapState().profiles;
    expect(reopenedProfiles.find((p) => p.id === personalId)?.themeSettings?.themeId).toBe('golden-hour');
    expect(reopenedProfiles.find((p) => p.id === personalId)?.themeSettings?.backdropBlurStyle).toBe('softMist');
    expect(reopenedProfiles.find((p) => p.id === workId)?.themeSettings?.themeId).toBe('gridline');
    expect(reopenedProfiles.find((p) => p.id === workId)?.themeSettings?.backdropBlurStyle).toBe('none');
    reopenedSqlite.closeAndCheckpoint();
  });
});
