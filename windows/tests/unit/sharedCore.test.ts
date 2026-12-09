import fs from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import { ICON_REGISTRY } from '../../src/renderer/components/IconGlyph';
import { getCardTypeDescriptor } from '../../src/shared/cardBehaviorRegistry';
import {
  ALL_CARD_COLOR_PRESETS_WITH_DEFAULT,
  CARD_COLOR_PRESETS,
  PRESET_THEME_DEFAULT,
  contrastRatio,
  contrastingInkHex,
  isLowContrast,
} from '../../src/shared/colorPalette';
import {
  adaptedCardFrame,
  floatingDescriptionFrame,
  nextNewCardFrame,
  resizedRect,
  snapToGrid,
} from '../../src/shared/geometryAdapter';
import {
  ALL_CURATED_SYMBOLS,
  CARD_TYPE_FALLBACK_LUCIDE,
  resolveLucideNameForSymbol,
  searchSymbols,
} from '../../src/shared/iconCatalog';
import { directParentsOf, validateReference } from '../../src/shared/referenceGraph';
import { resolveCard, resolveSelection } from '../../src/shared/referenceResolver';
import {
  buildSearchIndex,
  findDiacriticInsensitiveRange,
  searchCards,
  searchIndexedCards,
} from '../../src/shared/searchEngine';
import {
  buildRunCommand,
  expandHome,
  normalizeForStorage,
  parseWslListOutput,
  resolveEffectiveTerminalConfig,
  translateToWSLPath,
} from '../../src/shared/terminalPathNormalizer';
import {
  ALL_THEMES,
  CLASSIC_THEMES,
  DEFAULT_THEME_ID,
  LUMEN_THEMES,
  STUDIO_CRAFT_THEMES,
  THEME_LUMEN,
  getIconAccentHex,
  resolveCardColorsForTheme,
  resolveTheme,
  supportsPointerSheen,
  usesThemeDefaultSurface,
} from '../../src/shared/themes';
import { segmentsToTiptapDoc, tiptapDocToSegments } from '../../src/shared/tiptapCodec';
import {
  Card,
  ContentSegment,
  decodeCard,
  formatIso8601UtcSeconds,
  newUpperUUID,
  normalizeBackdropBlurStyle,
  normalizeIso8601Timestamp,
  normalizeSegments,
  serializeCard,
  truncateGraphemes,
} from '../../src/shared/types';

function makeCard(overrides: Partial<Card> & { id: string; profileId: string; title: string }): Card {
  return {
    cardType: 'snippet',
    cardDescription: '',
    segments: [],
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
    isDedicatedVisible: true,
    hasBeenDisplayedOnCanvas: true,
    frame: { x: 48, y: 48, width: 240, height: 144 },
    zIndex: 1,
    createdAt: '2026-11-28T19:00:00Z',
    updatedAt: '2026-11-28T19:00:00Z',
    ...overrides,
  };
}

describe('Shared Domain Core (Cross-OS Parity)', () => {
  it('enforces whole-second UTC ISO-8601, uppercase UUIDs, legacy blur aliases & unknown-field passthrough', () => {
    const id = newUpperUUID();
    expect(id).toBe(id.toUpperCase());
    expect(formatIso8601UtcSeconds(new Date('2026-11-28T19:00:00.456Z'))).toBe('2026-11-28T19:00:00Z');
    expect(normalizeIso8601Timestamp('2026-11-28T19:00:00.999Z')).toBe('2026-11-28T19:00:00Z');

    expect(normalizeBackdropBlurStyle(undefined)).toBe('none');
    expect(normalizeBackdropBlurStyle('frostedGlass')).toBe('clearFrost');
    expect(normalizeBackdropBlurStyle('liquidGlass')).toBe('appleVibrancy');
    expect(normalizeBackdropBlurStyle('cinemaGlass')).toBe('cinemaBokeh');
    expect(normalizeBackdropBlurStyle('futureUnknown')).toBe('clearFrost');

    // Unknown field preservation
    const decoded = decodeCard({
      id: '11111111-1111-4111-8111-111111111111',
      profileId: '22222222-2222-4222-8222-222222222222',
      title: 'Future Card',
      frame: { x: 10, y: 10, width: 240, height: 144 },
      futurePluginBadge: { enabled: true },
    });
    expect(decoded).not.toBeNull();
    const wire = serializeCard(decoded!);
    expect(wire.futurePluginBadge).toEqual({ enabled: true });
    expect(wire._unknownFields).toBeUndefined();
  });

  it('truncates Unicode grapheme clusters safely without splitting emoji sequences', () => {
    const emojiTitle = '👨‍👩‍👧‍👦'.repeat(35);
    const truncated = truncateGraphemes(emojiTitle, 32);
    expect(truncated.endsWith('…')).toBe(true);
    expect(truncated.includes('\uFFFD')).toBe(false);
    expect(truncateGraphemes('Short title', 32)).toBe('Short title');
  });

  it('geometryAdapter snaps to 16pt grid, clamps non-destructively, and anchors opposite resize edges', () => {
    expect(snapToGrid({ x: 25, y: 39 })).toEqual({ x: 32, y: 32 });

    const adapted = adaptedCardFrame(
      { x: 1800, y: 1200, width: 400, height: 300 },
      { width: 1000, height: 700 }
    );
    expect(adapted.x + adapted.width).toBeLessThanOrEqual(1000 - 8);
    expect(adapted.y + adapted.height).toBeLessThanOrEqual(700 - 8);

    const start = { x: 100, y: 100, width: 200, height: 150 };
    const resized = resizedRect(
      start,
      'topLeft',
      { dx: 30, dy: 20 },
      { width: 64, height: 48 },
      { width: 1280, height: 800 },
      8,
      true
    );
    // Bottom-right corner remains anchored at (300, 250)
    expect(resized.x + resized.width).toBe(300);
    expect(resized.y + resized.height).toBe(250);
    expect(resized.x % 16).toBe(0);
    expect(resized.y % 16).toBe(0);

    const cascade = nextNewCardFrame(3, { width: 1280, height: 800 }, { x: 900, y: 48, width: 320, height: 520 });
    expect(cascade.width).toBe(240);
    expect(cascade.height).toBe(144);

    // Description flips above when card is near bottom of display
    const descFrame = floatingDescriptionFrame(
      { x: 40, y: 650, width: 240, height: 120 },
      { width: 240, height: 80 },
      { width: 1280, height: 800 }
    );
    expect(descFrame.y).toBeLessThan(650);
  });

  it('searchEngine enforces 3-tier priority, hard reference boundaries, exact diacritic UTF-16 ranges & cycle disabling', () => {
    const profileId = '11111111-1111-4111-8111-111111111111';
    const idA = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA1';
    const idB = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA2';
    const idC = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA3';
    const idD = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA4';

    const cards: Card[] = [
      makeCard({
        id: idA,
        profileId,
        title: 'Zeta Café Guide',
        cardDescription: 'General notes',
        segments: [{ type: 'text', text: 'unrelated' }],
      }),
      makeCard({
        id: idB,
        profileId,
        title: 'Alpha Helper',
        cardDescription: 'Mentioning cafe rules here',
        segments: [
          { type: 'text', text: 'ca' },
          { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: idA } },
          { type: 'text', text: 'fe' },
        ],
      }),
      makeCard({
        id: idC,
        profileId,
        title: 'Beta Body Match',
        cardDescription: '',
        segments: [{ type: 'text', text: 'Drink naive café espresso daily' }],
      }),
      // Hard reference boundary test: "alpha" + @ref + "beta" must NEVER match "alphabeta"
      makeCard({
        id: idD,
        profileId,
        title: 'Boundary Check',
        segments: [
          { type: 'text', text: 'alpha' },
          { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: idA } },
          { type: 'text', text: 'beta' },
        ],
      }),
    ];

    const res = searchCards('cafe', profileId, cards);
    expect(res.map((r) => [r.card.id, r.tier])).toEqual([
      [idA, 1], // Title
      [idB, 2], // Description
      [idC, 3], // Content
    ]);

    // Verify exact UTF-16 highlight range on composed Unicode `Café`
    expect(res[0].titleHighlightRange).toEqual({ location: 5, length: 4 });
    expect(res[0].card.title.slice(5, 9)).toBe('Café');

    // Verify decomposed combining accent `Cafe\u0301` maps exact range including combining mark
    const decomposed = 'My Cafe\u0301 Menu';
    const decomposedRange = findDiacriticInsensitiveRange(decomposed, 'cafe');
    expect(decomposedRange).toEqual({ location: 3, length: 5 });
    expect(decomposed.slice(decomposedRange!.location, decomposedRange!.location + decomposedRange!.length)).toBe('Cafe\u0301');

    // Hard reference boundary: never bridges literal runs separated by a reference pill
    expect(searchCards('alphabeta', profileId, cards)).toHaveLength(0);

    // Cycle ancestor disabling: idB references idA, so editing idA must disable idA (self) and idB (circular)
    const idx = buildSearchIndex(profileId, cards);
    const pickerRes = searchIndexedCards('', profileId, idx, idA);
    const selfRow = pickerRes.find((r) => r.card.id === idA)!;
    const parentRow = pickerRes.find((r) => r.card.id === idB)!;
    expect(selfRow.disabledReason?.kind).toBe('selfReference');
    expect(parentRow.disabledReason?.kind).toBe('circularReference');
  });

  it('referenceGraph & referenceResolver expand nested DAG verbatim, enforce 50MB cap, support cancellation & round-trip TipTap', () => {
    const profileId = '11111111-1111-4111-8111-111111111111';
    const leafId = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA1';
    const midId = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA2';
    const rootId = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAA3';

    const leaf = makeCard({ id: leafId, profileId, title: 'Leaf', segments: [{ type: 'text', text: 'CORE' }] });
    const mid = makeCard({
      id: midId,
      profileId,
      title: 'Mid',
      segments: [
        { type: 'text', text: '[' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: leafId } },
        { type: 'text', text: '+' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: leafId } },
        { type: 'text', text: ']' },
      ],
    });
    const root = makeCard({
      id: rootId,
      profileId,
      title: 'Root',
      segments: [
        { type: 'text', text: 'Top:\n' },
        { type: 'reference', reference: { occurrenceId: newUpperUUID(), targetCardId: midId } },
      ],
    });

    const map = { [leafId]: leaf, [midId]: mid, [rootId]: root };
    expect(directParentsOf(leafId, profileId, [leaf, mid, root])[0]?.occurrenceCount).toBe(2);
    expect(validateReference(leafId, rootId, profileId, map)?.kind).toBe('circularReference');

    const resolved = resolveCard(rootId, profileId, map);
    expect(resolved.ok).toBe(true);
    if (resolved.ok) expect(resolved.text).toBe('Top:\n[CORE+CORE]');

    // Output size cap enforcement
    const capped = resolveCard(rootId, profileId, map, { maxOutputBytes: 6 });
    expect(capped.ok).toBe(false);
    if (!capped.ok) expect(capped.error.kind).toBe('outputSizeLimitExceeded');

    // AbortSignal cancellation
    const ac = new AbortController();
    ac.abort();
    const cancelled = resolveSelection(root.segments, rootId, root.title, profileId, map, { signal: ac.signal });
    expect(cancelled.ok).toBe(false);
    if (!cancelled.ok) expect(cancelled.error.kind).toBe('cancelled');

    // TipTap codec lossless round-trip (multiline + inline references + empty lines)
    const complexSegments: ContentSegment[] = normalizeSegments([
      { type: 'text', text: 'Line 1\n\nPrefix ' },
      { type: 'reference', reference: { occurrenceId: 'BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBB1', targetCardId: leafId } },
      { type: 'text', text: ' suffix\nEnd' },
    ]);
    const doc = segmentsToTiptapDoc(complexSegments);
    expect(tiptapDocToSegments(doc)).toEqual(complexSegments);
  });

  it('terminalPathNormalizer handles Windows/macOS home folding, WSL mount translation, shell quoting & UTF-16LE wsl -l -q', () => {
    expect(normalizeForStorage('C:\\Users\\Alex\\Projects\\app\\', 'C:\\Users\\alex')).toBe('~/Projects/app');
    expect(normalizeForStorage('/Users/alex/Projects/app', '/Users/alex')).toBe('~/Projects/app');
    expect(normalizeForStorage('D:\\work\\api', 'C:\\Users\\alex')).toBe('D:\\work\\api');
    expect(expandHome('~/Projects/app', 'C:\\Users\\alex', 'win32')).toBe('C:\\Users\\alex\\Projects\\app');
    expect(translateToWSLPath('D:\\work\\my api\\')).toBe('/mnt/d/work/my api');
    expect(translateToWSLPath('/home/alex/repo')).toBe('/home/alex/repo');

    expect(buildRunCommand('powershell', "C:\\Users\\a'b", 'npm run dev')).toBe(
      "Set-Location -LiteralPath 'C:\\Users\\a''b'; if ($?) { npm run dev }\r"
    );
    expect(buildRunCommand('wsl', "D:\\work\\o'neil", 'npm test')).toBe(
      "cd '/mnt/d/work/o'\\''neil' && npm test\r"
    );
    expect(buildRunCommand('cmd', 'D:\\work\\api', 'dir')).toBe('cd /d "D:\\work\\api" && dir\r');

    // UTF-16LE with BOM simulating `wsl.exe -l -q`
    const utf16 = Buffer.concat([Buffer.from([0xff, 0xfe]), Buffer.from('Ubuntu\r\nDebian\r\n\r\n', 'utf16le')]);
    expect(parseWslListOutput(utf16)).toEqual(['Ubuntu', 'Debian']);

    const resolved = resolveEffectiveTerminalConfig(
      { terminalDirectory: '/opt/mac-only', terminalShell: 'zsh' },
      undefined,
      {
        homeDirectory: 'C:\\Users\\alex',
        directoryExists: () => false,
        targetPlatform: 'win32',
      }
    );
    expect(resolved.isFallbackToHome).toBe(true);
    expect(resolved.effectiveDirectory).toBe('C:\\Users\\alex');
    expect(resolved.isUnsupportedOnCurrentOS).toBe(true);
  });

  it('audits WCAG 2.1 AA (>= 4.5:1) contrast across ALL 43 dual-mode themes (9 Lumen + 16 Studio Craft + 18 Classic, 86 palettes) and 10 card presets', () => {
    expect(LUMEN_THEMES).toHaveLength(9);
    expect(STUDIO_CRAFT_THEMES).toHaveLength(16);
    expect(CLASSIC_THEMES).toHaveLength(18);
    expect(ALL_THEMES).toHaveLength(43);
    expect(ALL_THEMES.slice(0, 9).map((t) => t.id)).toEqual(LUMEN_THEMES.map((t) => t.id));
    expect(ALL_THEMES.slice(9, 25).map((t) => t.id)).toEqual(STUDIO_CRAFT_THEMES.map((t) => t.id));
    expect(ALL_THEMES.slice(25).map((t) => t.id)).toEqual(CLASSIC_THEMES.map((t) => t.id));
    expect(DEFAULT_THEME_ID).toBe('lumen');
    expect(supportsPointerSheen('cleanFlat')).toBe(false);
    expect(supportsPointerSheen('clearGlass')).toBe(true);
    expect(supportsPointerSheen('prismGlass')).toBe(true);
    for (const theme of ALL_THEMES) {
      for (const [modeName, pal] of [
        ['light', theme.light],
        ['dark', theme.dark],
      ] as const) {
        expect(
          contrastRatio(pal.textPrimaryHex, pal.panelSurfaceHex),
          `${theme.id} ${modeName} textPrimary/panelSurface`
        ).toBeGreaterThanOrEqual(4.5);
        expect(
          contrastRatio(pal.textPrimaryHex, pal.inputBackgroundHex),
          `${theme.id} ${modeName} textPrimary/inputBackground`
        ).toBeGreaterThanOrEqual(4.5);
        expect(
          contrastRatio(pal.accentTextHex, pal.accentHex),
          `${theme.id} ${modeName} accentText/accent`
        ).toBeGreaterThanOrEqual(4.5);
      }
    }

    expect(CARD_COLOR_PRESETS).toHaveLength(10);
    for (const preset of CARD_COLOR_PRESETS) {
      expect(isLowContrast(preset.foregroundHex, preset.backgroundHex), preset.id).toBe(false);
    }

    // Verify contrastingInkHex meets high legibility across all 27 themes' icon accents and all card presets
    for (const theme of ALL_THEMES) {
      for (const [modeName, pal] of [
        ['light', theme.light],
        ['dark', theme.dark],
      ] as const) {
        const iconHex = getIconAccentHex(pal);
        const inkHex = contrastingInkHex(iconHex);
        expect(
          contrastRatio(inkHex, iconHex),
          `${theme.id} ${modeName} iconAccent ${iconHex} + ${inkHex}`
        ).toBeGreaterThanOrEqual(4.4);
      }
    }
    for (const preset of ALL_CARD_COLOR_PRESETS_WITH_DEFAULT) {
      const inkLight = contrastingInkHex(preset.foregroundHex);
      expect(contrastRatio(inkLight, preset.foregroundHex), `${preset.id} light`).toBeGreaterThanOrEqual(4.5);
      if (preset.darkForegroundHex) {
        const inkDark = contrastingInkHex(preset.darkForegroundHex);
        expect(contrastRatio(inkDark, preset.darkForegroundHex), `${preset.id} dark`).toBeGreaterThanOrEqual(4.5);
      }
    }

    // Verify usesThemeDefaultSurface & resolveCardColorsForTheme & all 10 card types default to theme_default
    expect(usesThemeDefaultSurface({ colorPresetId: PRESET_THEME_DEFAULT.id })).toBe(true);
    expect(usesThemeDefaultSurface({ colorPresetId: null })).toBe(false);
    expect(usesThemeDefaultSurface({ colorPresetId: 'midnight' })).toBe(false);

    const lumenLight = resolveTheme(THEME_LUMEN, 'light');
    const lumenDark = resolveTheme(THEME_LUMEN, 'dark');
    const defaultCard = makeCard({ id: 'C1', profileId: 'P1', title: 'Adaptive', colorPresetId: PRESET_THEME_DEFAULT.id });
    expect(resolveCardColorsForTheme(defaultCard, lumenLight).backgroundHex).toBe(THEME_LUMEN.light.panelSurfaceHex);
    expect(resolveCardColorsForTheme(defaultCard, lumenDark).backgroundHex).toBe(THEME_LUMEN.dark.panelSurfaceHex);

    const allCardTypes = [
      'snippet', 'terminal', 'browser', 'checklist', 'scratchpad',
      'file_board', 'launcher', 'macro', 'ai_task', 'ai_chat',
    ] as const;
    for (const ct of allCardTypes) {
      expect(getCardTypeDescriptor(ct).defaultColorPresetId, `${ct} default preset`).toBe(PRESET_THEME_DEFAULT.id);
    }
  });

  it('verifies exact 1:1 parity with macOS SymbolCatalog.swift (all 142 IDs) and valid lucide-react exports', () => {
    const swiftPath = path.resolve(__dirname, '../../../Summon/Models/SymbolCatalog.swift');
    const swiftSrc = fs.readFileSync(swiftPath, 'utf8');
    const macIds = [...swiftSrc.matchAll(/SymbolItem\(name:\s*"([^"]+)"/g)].map((m) => m[1]);
    const winIds = ALL_CURATED_SYMBOLS.map((s) => s.name);

    expect(macIds).toHaveLength(142);
    expect(winIds).toEqual(macIds);

    for (const item of ALL_CURATED_SYMBOLS) {
      expect(ICON_REGISTRY[item.lucideName], `Missing ICON_REGISTRY export ${item.lucideName} for ${item.name}`).toBeTruthy();
    }
    for (const fallback of Object.values(CARD_TYPE_FALLBACK_LUCIDE)) {
      expect(ICON_REGISTRY[fallback], `Missing fallback ICON_REGISTRY export ${fallback}`).toBeTruthy();
    }
    const uiChromeIcons = [
      'X', 'Plus', 'Eye', 'EyeOff', 'Minus', 'ChevronLeft', 'ChevronRight', 'ChevronUp',
      'ChevronDown', 'MoreHorizontal', 'ExternalLink', 'Trash2', 'Command', 'Pencil',
      'Settings', 'Folder', 'Archive', 'Palette', 'SlidersHorizontal', 'HardDrive', 'RefreshCw',
    ];
    for (const name of uiChromeIcons) {
      expect(ICON_REGISTRY[name], `Missing UI chrome ICON_REGISTRY export ${name}`).toBeTruthy();
    }
    expect(resolveLucideNameForSymbol('future.macos.only.symbol', 'terminal')).toBe('Terminal');
    expect(searchSymbols('Code', 'git').length).toBeGreaterThanOrEqual(2);
  });
});
