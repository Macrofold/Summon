import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { combinedMacroPlaceholderTemplate } from '../../src/shared/launcherAndMacro';
import { LUMEN_THEMES } from '../../src/shared/themes';
import { Card, MacroPayload } from '../../src/shared/types';
import { buildSafeQuickChatCommand, extractChecklistItemsFromMarkdown } from '../../src/shared/aiHelpers';
import { WindowsAIAgentRegistry } from '../../src/main/ai/aiAgentRegistry';
import { parseGeminiSSEData } from '../../src/main/ai/directLlmClient';

const TEST_PROFILE_ID = '11111111-1111-4111-8111-111111111111';

function makeSnippet(id: string, text: string, disablePlaceholders = false): Card {
  return {
    id,
    profileId: TEST_PROFILE_ID,
    cardType: 'snippet',
    title: id,
    cardDescription: '',
    segments: [{ type: 'text', text }],
    labelMode: 'text',
    showTitleOnCard: true,
    symbolName: 'doc.on.doc',
    imageAssetId: null,
    terminalDirectory: '',
    terminalCommand: '',
    terminalShell: null,
    showMiniTerminalOnCard: false,
    browserURL: '',
    browserExpandedFrame: null,
    backgroundColorHex: '#FFFFFF',
    foregroundColorHex: '#0E0F12',
    colorPresetId: 'theme_default',
    isDedicatedVisible: true,
    hasBeenDisplayedOnCanvas: true,
    frame: { x: 40, y: 40, width: 220, height: 120 },
    zIndex: 1,
    presets: [],
    typePayload: { disablePlaceholders },
    createdAt: '2026-12-07T00:00:00Z',
    updatedAt: '2026-12-07T00:00:00Z',
  };
}

describe('Milestone 4 Windows bug & parity regressions', () => {
  it('combinedMacroPlaceholderTemplate skips steps whose target card has disablePlaceholders=true', () => {
    const literalCard = makeSnippet('LITERAL', 'Keep {{raw_token}} untouched', true);
    const activeCard = makeSnippet('ACTIVE', 'Deploy to {{env}}', false);
    const macro: MacroPayload = {
      steps: [
        {
          id: 's1',
          kind: 'card',
          targetCardId: literalCard.id,
          aiRunMode: 'wait',
          browserAction: 'open',
          pinAction: 'pin',
          delaySeconds: 0,
        },
        {
          id: 's2',
          kind: 'card',
          targetCardId: activeCard.id,
          aiRunMode: 'wait',
          browserAction: 'open',
          pinAction: 'pin',
          delaySeconds: 0,
        },
      ],
      errorPolicy: 'stop_on_error',
      dismissOverlayOnComplete: false,
    };
    const combined = combinedMacroPlaceholderTemplate(
      macro.steps,
      { [literalCard.id]: literalCard, [activeCard.id]: activeCard },
      TEST_PROFILE_ID
    );
    expect(combined).not.toContain('{{raw_token}}');
    expect(combined).toContain('{{env}}');
  });

  it('buildSafeQuickChatCommand supports agent:grok, permission flags, and sanitized custom interactiveArgs', () => {
    expect(
      buildSafeQuickChatCommand(
        {
          providerId: 'agent:grok',
          modelId: 'grok-4',
          workingDirectory: '~',
          worktreeMode: 'off',
          baseBranch: 'main',
          copyUntrackedEnv: true,
          initialPrompt: '',
          notifyOnIdlePrompt: true,
        },
        []
      )
    ).toBe('grok -m grok-4');

    expect(
      buildSafeQuickChatCommand(
        {
          providerId: 'agent:claude-code',
          modelId: 'sonnet',
          permissionMode: 'auto_edit',
          workingDirectory: '~',
          worktreeMode: 'off',
          baseBranch: 'main',
          copyUntrackedEnv: true,
          initialPrompt: '',
          notifyOnIdlePrompt: true,
        },
        []
      )
    ).toBe('claude --model sonnet --permission-mode acceptEdits');

    expect(
      buildSafeQuickChatCommand(
        {
          providerId: 'agent:custom:my-cli',
          modelId: 'default',
          workingDirectory: '~',
          worktreeMode: 'off',
          baseBranch: 'main',
          copyUntrackedEnv: true,
          initialPrompt: '',
          notifyOnIdlePrompt: true,
        },
        [
          {
            id: 'my-cli',
            executable: 'aider',
            interactiveArgs: ['--model', 'sonnet', '; rm -rf /', '--no-auto-commits'],
          },
        ]
      )
    ).toBe('aider --model sonnet --no-auto-commits');
  });

  it('extractChecklistItemsFromMarkdown extracts bullets, checkboxes, and skips fenced code blocks', () => {
    const md = [
      '## Launch Plan',
      '- [x] **Run tests** cleanly',
      '- [ ] Deploy marketing site',
      '1. Verify `getsummon.app` returns 200',
      '```bash',
      '- this is inside a code block',
      '```',
    ].join('\n');
    const items = extractChecklistItemsFromMarkdown(md);
    expect(items).toEqual([
      { text: 'Run tests cleanly', isChecked: true },
      { text: 'Deploy marketing site', isChecked: false },
      { text: 'Verify `getsummon.app` returns 200', isChecked: false },
    ]);
  });

  it('routes Gemini part.thought=true parts to thinking_delta rather than assistant text', () => {
    const events = parseGeminiSSEData(
      JSON.stringify({
        candidates: [
          {
            content: {
              parts: [
                { text: 'Internal reasoning step', thought: true },
                { text: 'Final visible answer' },
              ],
            },
          },
        ],
      })
    );
    expect(events).toEqual([
      { type: 'thinking_delta', text: 'Internal reasoning step' },
      { type: 'assistant_delta', text: 'Final visible answer' },
    ]);
  });

  it('all 9 Lumen themes use harmonized dark Light-Mode backdrop scrims (never washed-out white)', () => {
    expect(LUMEN_THEMES.length).toBe(9);
    for (const theme of LUMEN_THEMES) {
      const hex = theme.light.backdropScrimHex.replace('#', '');
      const r = parseInt(hex.slice(0, 2), 16) / 255;
      const g = parseInt(hex.slice(2, 4), 16) / 255;
      const b = parseInt(hex.slice(4, 6), 16) / 255;
      const luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      expect(luminance, `Theme ${theme.id} light scrim ${theme.light.backdropScrimHex} should be dark`).toBeLessThan(0.25);
    }
  });

  it('WindowsAIAgentRegistry exposes xAI Grok BYOK options in grouped picker data', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-m4-reg-'));
    try {
      const registry = new WindowsAIAgentRegistry(tmpDir);
      const snap = registry.getSnapshot();
      const taskOptions = snap.groupedOptionsForTask.flatMap((g) => g.options);
      expect(taskOptions.some((o) => o.providerId === 'byok:grok' && o.modelId === 'grok-4')).toBe(true);
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });
});
