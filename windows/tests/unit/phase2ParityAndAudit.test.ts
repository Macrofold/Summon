import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { parseCLIAuthStatusOutput } from '../../src/main/ai/aiAgentRegistry';
import {
  isSafeRelativeRepoPath,
  parseMarkdownCommandFrontmatter,
} from '../../src/main/ai/gitDiffService';
import { isOAuthOrPopupRequest } from '../../src/main/browserManager';
import { canvasFrameToScreenRect, screenRectToCanvasFrame } from '../../src/main/pinnedWindowManager';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { WorkspaceExchangeError, inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import { SafeStorageLike, WindowsAuthSessionManager } from '../../src/main/sync/authSession';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WindowsSyncCoordinator } from '../../src/main/sync/syncCoordinator';
import { WorkspaceController } from '../../src/main/workspaceController';
import {
  BUILT_IN_AI_SLASH_COMMANDS,
  annotateDiffLines,
  estimateTokens,
  extractActiveAtQuery,
  extractActiveSlashQuery,
  filterWorkspaceFiles,
  getAIProviderCapability,
  parseNumstat,
  parsePorcelainStatus,
  splitUnifiedDiffByFile,
  starterPromptsForProfile,
  suggestedCardTitleFromMarkdown,
  unifiedAITaskPayload,
  validateAIBaseURL,
} from '../../src/shared/aiHelpers';
import {
  computeCardRevisionDiff,
  computeTextDiff,
  makeCardRevisionSnapshot,
} from '../../src/shared/syncConflictResolver';
import {
  CANONICAL_EXPORT_FORMAT,
  CURRENT_EXPORT_VERSION,
  CURRENT_SCHEMA_VERSION,
  Card,
  createFirstLaunchSnapshot,
  newUpperUUID,
} from '../../src/shared/types';

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-p2-'));
  tempDirs.push(dir);
  return dir;
}

const mockSafeStorage: SafeStorageLike = {
  isEncryptionAvailable: () => true,
  encryptString: (plain) => Buffer.from(plain, 'utf8'),
  decryptString: (buf) => buf.toString('utf8'),
};

afterEach(() => {
  while (tempDirs.length > 0) {
    fs.rmSync(tempDirs.pop()!, { recursive: true, force: true });
  }
});

function makeSnippetCard(profileId: string, overrides: Partial<Card> = {}): Card {
  return {
    id: newUpperUUID(),
    profileId,
    cardType: 'snippet',
    title: 'Sample Card',
    cardDescription: 'Desc',
    segments: [{ type: 'text', text: 'hello' }],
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
    presets: [],
    typePayload: null,
    backgroundColorHex: '#FFFFFF',
    foregroundColorHex: '#18181B',
    darkBackgroundColorHex: null,
    darkForegroundColorHex: null,
    colorPresetId: 'theme_default',
    isDedicatedVisible: true,
    hasBeenDisplayedOnCanvas: true,
    frame: { x: 40, y: 40, width: 220, height: 112 },
    zIndex: 1,
    createdAt: '2026-12-07T12:00:00Z',
    updatedAt: '2026-12-07T12:00:00Z',
    ...overrides,
  };
}

describe('Windows Phase 2: Floating AI Helpers, Diff Parsing, Security & Audit Fixes', () => {
  it('unifies ai_chat and ai_task payloads and computes accurate provider capabilities', () => {
    const snap = createFirstLaunchSnapshot().portable;
    const chatCard: Card = makeSnippetCard(snap.profiles[0].id, {
      cardType: 'ai_chat',
      title: 'Quick Claude',
      typePayload: {
        providerId: 'byok:anthropic',
        modelId: 'claude-sonnet-4-5',
        workingDirectory: '~/repo',
        worktreeMode: 'isolated_worktree',
        baseBranch: 'main',
        copyUntrackedEnv: true,
        initialPrompt: 'Explain this diff',
        systemInstructions: 'Be concise',
        permissionMode: 'plan',
        reasoningEffort: 'high',
        notifyOnIdlePrompt: true,
        expandedFrame: null,
      },
    });

    const unified = unifiedAITaskPayload(chatCard);
    expect(unified.providerId).toBe('byok:anthropic');
    expect(unified.modelId).toBe('claude-sonnet-4-5');
    expect(unified.permissionMode).toBe('plan');
    expect(unified.reasoningEffort).toBe('high');
    expect(unified.systemInstructions).toBe('Be concise');
    expect(unified.promptSegments).toEqual([{ type: 'text', text: 'Explain this diff' }]);

    const cliCap = getAIProviderCapability('agent:claude-code', 'sonnet');
    expect(cliCap.isCLIAgent).toBe(true);
    expect(cliCap.supportsTerminalChat).toBe(true);
    expect(cliCap.supportsPermissionMode).toBe(true);
    expect(cliCap.supportsReasoningEffort).toBe(true);

    const ollamaCap = getAIProviderCapability('ollama:local', 'llama3.2');
    expect(ollamaCap.isCLIAgent).toBe(false);
    expect(ollamaCap.supportsTerminalChat).toBe(false);
    expect(ollamaCap.supportsPermissionMode).toBe(false);
  });

  it('validates AI base URLs safely and handles slash/@ autocomplete + token/title helpers', () => {
    expect(validateAIBaseURL('http://127.0.0.1:11434', false).ok).toBe(true);
    expect(validateAIBaseURL('https://openrouter.ai/api/v1', false).ok).toBe(true);
    expect(validateAIBaseURL('http://evil.example.com/v1', false).ok).toBe(false);
    expect(validateAIBaseURL('file:///etc/passwd', true).ok).toBe(false);

    expect(BUILT_IN_AI_SLASH_COMMANDS.map((c) => c.name)).toContain('diff');
    expect(BUILT_IN_AI_SLASH_COMMANDS.map((c) => c.name)).toContain('clipboard');
    expect(extractActiveSlashQuery('/di')).toBe('di');
    expect(extractActiveSlashQuery('hello /diff')).toBeNull();
    expect(extractActiveAtQuery('check @CardEd')).toBe('CardEd');
    expect(extractActiveAtQuery('email@domain.com')).toBeNull();

    expect(filterWorkspaceFiles(['src/App.tsx', 'src/main/index.ts', 'README.md'], 'main')).toEqual([
      'src/main/index.ts',
    ]);
    expect(estimateTokens('hello world')).toBeGreaterThan(0);
    expect(suggestedCardTitleFromMarkdown('## **Release Checklist**\n- step 1', 'Fallback')).toBe(
      'Release Checklist'
    );
  });

  it('returns role-aware starter prompts across Builders and all website roles', () => {
    const dev = starterPromptsForProfile('AI Coding Cockpit', true);
    const gm = starterPromptsForProfile('Tabletop GM Screen', false);
    const marketer = starterPromptsForProfile('Launch Marketing', false);
    const life = starterPromptsForProfile('Personal Life OS', false);

    expect(dev.some((s) => s.title.toLowerCase().includes('diff'))).toBe(true);
    expect(gm.some((s) => s.title.toLowerCase().includes('npc'))).toBe(true);
    expect(marketer.some((s) => s.title.toLowerCase().includes('headline'))).toBe(true);
    expect(life.some((s) => s.title.toLowerCase().includes('plan'))).toBe(true);
  });

  it('parses Git porcelain status, numstat, unified diffs, and clickable line numbers accurately', () => {
    const statusEntries = parsePorcelainStatus(' M src/app.ts\n?? docs/new.md\nR  old.ts -> src/renamed.ts\n');
    expect(statusEntries).toEqual([
      { path: 'src/app.ts', statusCode: 'M', isUntracked: false },
      { path: 'docs/new.md', statusCode: '?', isUntracked: true },
      { path: 'src/renamed.ts', statusCode: 'R', isUntracked: false },
    ]);

    const stats = parseNumstat('12\t3\tsrc/app.ts\n-\t-\tassets/logo.png\n');
    expect(stats['src/app.ts']).toEqual({ additions: 12, deletions: 3 });
    expect(stats['assets/logo.png']).toEqual({ additions: 0, deletions: 0 });

    const diff = [
      'diff --git a/src/app.ts b/src/app.ts',
      '--- a/src/app.ts',
      '+++ b/src/app.ts',
      '@@ -10,2 +10,3 @@ export function run() {',
      ' const a = 1;',
      '-const b = 2;',
      '+const b = 3;',
      '+const c = 4;',
    ].join('\n');

    const byFile = splitUnifiedDiffByFile(diff);
    expect(Object.keys(byFile)).toEqual(['src/app.ts']);

    const lines = annotateDiffLines(byFile['src/app.ts']);
    const delLine = lines.find((l) => l.isDeletion);
    const addLines = lines.filter((l) => l.isAddition);
    expect(delLine?.oldLineNumber).toBe(11);
    expect(delLine?.newLineNumber).toBeNull();
    expect(addLines.map((l) => l.newLineNumber)).toEqual([11, 12]);
  });

  it('validates safe relative Git paths and parses slash-command markdown frontmatter', () => {
    expect(isSafeRelativeRepoPath('src/renderer/App.tsx')).toBe(true);
    expect(isSafeRelativeRepoPath('../secret.txt')).toBe(false);
    expect(isSafeRelativeRepoPath('/etc/passwd')).toBe(false);
    expect(isSafeRelativeRepoPath('C:\\Windows\\System32\\cmd.exe')).toBe(false);
    expect(isSafeRelativeRepoPath('bad\0path.ts')).toBe(false);

    const parsed = parseMarkdownCommandFrontmatter(
      '---\ndescription: Audit performance bottlenecks\n---\nInspect hot loops and disk I/O.\n'
    );
    expect(parsed.description).toBe('Audit performance bottlenecks');
    expect(parsed.body).toBe('Inspect hot loops and disk I/O.');
  });

  it('strictly blocks file:// and javascript: URLs in Browser OAuth/popup detection', () => {
    expect(isOAuthOrPopupRequest({ url: 'file:///Users/test/oauth/authorize' })).toBe(false);
    expect(isOAuthOrPopupRequest({ url: "javascript:alert('auth0.com/signin')" })).toBe(false);
    expect(isOAuthOrPopupRequest({ url: 'https://accounts.google.com/o/oauth2/v2/auth' })).toBe(true);
    expect(
      isOAuthOrPopupRequest({ url: 'about:blank', disposition: 'new-window', features: 'width=500,height=600' })
    ).toBe(true);
  });

  it('protects local_only cards & merges pending outbox edits in applyPulledCard, preserves empty drafts, and prunes stale overrides', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    try {
      const { portable, local } = sqlite.loadWorkspace();
      const profileId = portable.profiles[0].id;
      const baseCard: Card = makeSnippetCard(profileId, {
        title: 'Local Draft Title',
        cardDescription: 'Original desc',
        segments: [{ type: 'text', text: 'Local body edit' }],
        updatedAt: '2026-12-07T12:00:05Z',
      });
      sqlite.upsertCardRow(baseCard);

      // 1. Empty string unfinishedTitle must round-trip cleanly as "" (not dropped)
      sqlite.upsertCardDraftRow({
        cardId: baseCard.id,
        profileId,
        unfinishedTitle: '',
        updatedAt: '2026-12-07T12:00:05Z',
      });
      expect(sqlite.loadWorkspace().local.drafts.find((d) => d.cardId === baseCard.id)?.unfinishedTitle).toBe('');

      // 2. Pending outbox edit prevents remote overwrite of newer local segment AND blocks remote delete
      sqlite.enqueueOutbox({
        mutationId: newUpperUUID(),
        entityType: 'card',
        entityId: baseCard.id,
        operation: 'upsert',
        changedFields: ['segments'],
        payloadJSON: JSON.stringify(baseCard),
        baseRev: 1,
        clientTimestampMs: Date.parse('2026-12-07T12:00:05Z'),
        retryCount: 0,
        nextRetryAtMs: 0,
      });

      const remoteUpdated: Card = {
        ...baseCard,
        title: 'Remote Renamed Title',
        segments: [{ type: 'text', text: 'Older remote body' }],
        updatedAt: '2026-12-07T12:00:02Z',
      };
      sqlite.applyPulledCard(remoteUpdated, {
        serverRev: 2,
        fieldTimestamps: {
          title: Date.parse('2026-12-07T12:00:08Z'),
          segments: Date.parse('2026-12-07T12:00:02Z'),
        },
        deletedAtMs: null,
      });

      const merged = sqlite.loadWorkspace().portable.cards.find((c) => c.id === baseCard.id);
      expect(merged?.title).toBe('Remote Renamed Title');
      expect(merged?.segments).toEqual([{ type: 'text', text: 'Local body edit' }]);

      // Remote soft-delete must NOT erase card while local outbox edits remain pending
      sqlite.applyPulledCard(remoteUpdated, {
        serverRev: 3,
        fieldTimestamps: {},
        deletedAtMs: Date.parse('2026-12-07T12:00:10Z'),
      });
      expect(sqlite.loadWorkspace().portable.cards.some((c) => c.id === baseCard.id)).toBe(true);

      // 3. Local-only card is never overwritten or deleted by remote pull
      const localOnlyId = newUpperUUID();
      const localOnlyCard: Card = { ...baseCard, id: localOnlyId, title: 'Secret Local Only' };
      sqlite.upsertCardRow(localOnlyCard);
      sqlite.setCardSyncEnabled(localOnlyId, false);
      sqlite.applyPulledCard(
        { ...localOnlyCard, title: 'Remote Clobber' },
        { serverRev: 5, fieldTimestamps: {}, deletedAtMs: null }
      );
      expect(sqlite.loadWorkspace().portable.cards.find((c) => c.id === localOnlyId)?.title).toBe('Secret Local Only');

      // 4. replaceWorkspaceAtomic prunes stale local overrides & drafts
      sqlite.upsertCardLocalOverrideRow(baseCard.id, { terminalDirectoryOverride: 'C:\\stale' });
      sqlite.replaceWorkspaceAtomic(
        sqlite.loadWorkspace().portable,
        { ...local, cardLocalOverrides: {}, drafts: [] },
        sqlite.getSyncMetadata()
      );
      const reloadedLocal = sqlite.loadWorkspace().local;
      expect(Object.keys(reloadedLocal.cardLocalOverrides)).toHaveLength(0);
      expect(reloadedLocal.drafts).toHaveLength(0);
    } finally {
      sqlite.closeAndCheckpoint();
    }
  });

  it('commits atomic createCard with initialPatch and attaches planLimitViolation on Free import limit', () => {
    const dir = makeTempDir();
    const persistence = new StorePersistence(dir);
    const imageStore = new ImageAssetStore(dir);
    const sqlite = new SummonSqliteStore(dir);
    try {
      const controller = new WorkspaceController(persistence, imageStore, {
        sqliteStore: sqlite,
        enforcePlanLimits: true,
        hasLocalPro: () => false,
      });

      const res = controller.applyMutation({
        type: 'createCard',
        cardType: 'browser',
        usableSize: { width: 1280, height: 800 },
        initialTitle: 'Linear',
        initialPatch: {
          cardDescription: 'Sprint issues',
          browserURL: 'https://linear.app',
          colorPresetId: 'theme_default',
          darkBackgroundColorHex: '#123456', // must be cleared to null for theme_default!
        },
      });
      expect(res.ok).toBe(true);
      const created = controller.getCard(res.createdCardId!);
      expect(created?.title).toBe('Linear');
      expect(created?.cardDescription).toBe('Sprint issues');
      expect(created?.browserURL).toBe('https://linear.app');
      expect(created?.darkBackgroundColorHex).toBeNull();

      // Now try importing a second profile on Free tier (active board already has cards) -> planLimitViolation='workspaces'
      const snap = createFirstLaunchSnapshot().portable;
      const exportBytes = Buffer.from(
        JSON.stringify({
          format: CANONICAL_EXPORT_FORMAT,
          exportVersion: CURRENT_EXPORT_VERSION,
          schemaVersion: CURRENT_SCHEMA_VERSION,
          exportedAt: '2026-12-07T12:00:00Z',
          sourcePlatform: 'windows',
          scope: 'profile',
          profiles: snap.profiles,
          zones: [],
          cards: snap.cards,
          customThemes: [],
          embeddedAssets: {},
          embeddedVaultAssets: {},
        }),
        'utf8'
      );
      const payload = inspectImportBytes(exportBytes);
      let caught: unknown = null;
      try {
        controller.commitValidatedImport(payload, {
          mode: 'importAsNewProfiles',
          importCustomThemes: false,
          applyImportedActiveTheme: false,
        });
      } catch (err) {
        caught = err;
      }
      expect(caught).toBeInstanceOf(WorkspaceExchangeError);
      expect((caught as WorkspaceExchangeError).planLimitViolation).toBe('workspaces');
    } finally {
      sqlite.closeAndCheckpoint();
    }
  });

  it('prevents zombie re-sign-in when signOut() races an in-flight bootstrapAndSync()', async () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    try {
      const auth = new WindowsAuthSessionManager({
        baseDirectory: dir,
        safeStorage: mockSafeStorage,
      });
      auth.saveSession({
        accessToken: 'tok-abc',
        refreshToken: 'ref-abc',
        expiresAtMs: Date.now() + 3600_000,
        idToken: null,
      });

      let resolveMe!: (resp: Response) => void;
      let notifyFetchStarted!: () => void;
      const fetchStarted = new Promise<void>((resolve) => {
        notifyFetchStarted = resolve;
      });
      const slowFetch: typeof fetch = () => {
        notifyFetchStarted();
        return new Promise<Response>((resolve) => {
          resolveMe = resolve;
        });
      };

      const coord = new WindowsSyncCoordinator({
        sqlite,
        auth,
        fetchImpl: slowFetch,
      });

      const inFlight = coord.bootstrapAndSync();
      await fetchStarted;
      // Sign out while `/v1/me` is still pending
      const signedOutStatus = coord.signOut();
      expect(signedOutStatus.accountState).toBe('signedOut');

      // Now resolve the stale `/v1/me` response — coordinator MUST ignore it!
      resolveMe(
        new Response(
          JSON.stringify({
            user: { id: 'U-1', email: 'mike@getsummon.app', displayName: 'Mike', emailVerified: true },
            entitlement: {
              tier: 'cloud_sync',
              status: 'active',
              source: 'stripe',
              proUnlockedPermanently: true,
              hasLocalPro: true,
              hasCloudSync: true,
            },
            devices: [],
            storageBytesUsed: 0,
            storageBytesLimit: 100_000_000,
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } }
        )
      );

      await inFlight;
      expect(coord.getStatus().accountState).toBe('signedOut');
      expect(coord.getStatus().email).toBeNull();
      coord.dispose();
    } finally {
      sqlite.closeAndCheckpoint();
    }
  });

  it('parses Claude Code and Codex CLI auth status outputs cleanly and fails open on unknown flags', () => {
    expect(parseCLIAuthStatusOutput('agent:claude-code', 0, '{"loggedIn": true, "email": "mike@example.com"}')).toBe(
      'ready'
    );
    expect(parseCLIAuthStatusOutput('agent:claude-code', 0, '{"loggedIn": false}')).toBe('sign_in_needed');
    expect(parseCLIAuthStatusOutput('agent:claude-code', 1, 'Not logged in. Run `claude login`')).toBe(
      'sign_in_needed'
    );
    expect(parseCLIAuthStatusOutput('agent:claude-code', 1, 'error: unknown command "auth"')).toBe('ready');

    expect(parseCLIAuthStatusOutput('agent:codex', 0, 'Logged in using ChatGPT')).toBe('ready');
    expect(parseCLIAuthStatusOutput('agent:codex', 1, 'Not logged in')).toBe('sign_in_needed');
    expect(parseCLIAuthStatusOutput('agent:codex', 2, 'unrecognized subcommand "login"')).toBe('ready');
  });

  it('maps canvas card frames to screen rects for in-place tear-off pinning and syncs back on unpin', () => {
    // Secondary monitor positioned left of primary (-1920..0)
    const workArea = { x: -1920, y: 0, width: 1920, height: 1040 };
    const cardFrame = { x: 320, y: 180, width: 280, height: 190 };

    const screenRect = canvasFrameToScreenRect(cardFrame, workArea);
    expect(screenRect).toEqual({ x: -1600, y: 180, width: 280, height: 190 });

    // User drags pinned window 140px right and 60px down, then unpins
    const movedScreenRect = { x: screenRect.x + 140, y: screenRect.y + 60, width: 320, height: 240 };
    const syncedCanvasFrame = screenRectToCanvasFrame(movedScreenRect, workArea);
    expect(syncedCanvasFrame).toEqual({ x: 460, y: 240, width: 320, height: 240 });

    // Oversized browser pin near right edge stays clamped inside display workArea
    const edgeCard = { x: 1750, y: 900, width: 140, height: 80 };
    const browserScreen = canvasFrameToScreenRect(edgeCard, workArea, {
      minSize: { width: 320, height: 240 },
      preferredSize: { width: 640, height: 460 },
    });
    expect(browserScreen.x + browserScreen.width).toBeLessThanOrEqual(workArea.x + workArea.width - 8);
    expect(browserScreen.y + browserScreen.height).toBeLessThanOrEqual(workArea.y + workArea.height - 8);
    expect(browserScreen.width).toBe(640);
    expect(browserScreen.height).toBe(460);
  });

  it('computes word-level diffs, metadata field changes, identical detection, and >100 KB line fallback for Version History', () => {
    const snap = createFirstLaunchSnapshot().portable;
    const profileId = snap.profiles[0].id;
    const targetCard = makeSnippetCard(profileId, { title: 'Style Guide' });
    const cardV1 = makeSnippetCard(profileId, {
      title: 'Release Prompt',
      cardDescription: 'Old desc',
      segments: [
        { type: 'text', text: 'Ship the fast macOS build with ' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: targetCard.id } },
      ],
    });
    const revSnap = makeCardRevisionSnapshot(cardV1);
    const cardsById = { [targetCard.id]: targetCard, [cardV1.id]: cardV1 };

    // Identical comparison
    const sameDiff = computeCardRevisionDiff(revSnap, cardV1, cardsById);
    expect(sameDiff.isIdentical).toBe(true);
    expect(sameDiff.fieldChanges).toEqual([]);

    // Edited title + word edit in body
    const cardV2: Card = {
      ...cardV1,
      title: 'Release Prompt v2',
      segments: [
        { type: 'text', text: 'Ship the ultra-fast universal build with ' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: targetCard.id } },
      ],
    };
    const editDiff = computeCardRevisionDiff(revSnap, cardV2, cardsById);
    expect(editDiff.isIdentical).toBe(false);
    expect(editDiff.usedLineFallback).toBe(false);
    expect(editDiff.fieldChanges).toEqual([{ field: 'Title', oldValue: 'Release Prompt', newValue: 'Release Prompt v2' }]);
    expect(editDiff.textChunks.some((c) => c.kind === 'removed' && c.text === 'fast')).toBe(true);
    expect(editDiff.textChunks.some((c) => c.kind === 'removed' && c.text === 'macOS')).toBe(true);
    expect(editDiff.textChunks.some((c) => c.kind === 'added' && c.text === 'ultra-fast')).toBe(true);
    expect(editDiff.textChunks.some((c) => c.kind === 'added' && c.text === 'universal')).toBe(true);
    expect(editDiff.textChunks.some((c) => c.kind === 'equal' && c.text.includes('@[Style Guide]'))).toBe(true);

    // > 100 KB line fallback stays fast and accurate
    const bigPrefix = `${'line-unchanged-0123456789\n'.repeat(2200)}`;
    const bigOld = `${bigPrefix}old-tail-line\n`;
    const bigNew = `${bigPrefix}new-tail-line\n`;
    const bigRes = computeTextDiff(bigOld, bigNew);
    expect(bigRes.usedLineFallback).toBe(true);
    expect(bigRes.chunks.some((c) => c.kind === 'removed' && c.text === 'old-tail-line\n')).toBe(true);
    expect(bigRes.chunks.some((c) => c.kind === 'added' && c.text === 'new-tail-line\n')).toBe(true);
  });
});
