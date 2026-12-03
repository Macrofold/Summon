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
  it('validates all 5 bundled starter boards for canonical provider IDs, syntax, and comfortable card heights', () => {
    const boardsDir = path.resolve(__dirname, '../../resources/starter-boards');
    const files = fs.readdirSync(boardsDir).filter((f) => f.endsWith('.summon.json')).sort();
    expect(files.length).toBe(5);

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
    expect(zoneOutbox?.changedFields.sort()).toEqual(['frame', 'minimized', 'tint', 'title']);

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
});
