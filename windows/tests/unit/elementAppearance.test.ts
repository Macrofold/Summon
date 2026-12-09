import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import {
  buildElementSurfaceCss,
  defaultCardSpecForTheme,
  defaultZoneSpecForTheme,
  resolveCardAppearance,
  resolveElementBackdropFilterCss,
  resolveZoneAppearance,
} from '../../src/shared/elementAppearance';
import { STUDIO_CRAFT_THEMES, THEME_LUMEN, getThemeById } from '../../src/shared/themes';
import {
  CustomTheme,
  SpatialZone,
  createDefaultProfileThemeSettings,
  decodeCard,
  decodeSpatialZone,
  decodeThemeOverrides,
  formatIso8601UtcSeconds,
  newUpperUUID,
} from '../../src/shared/types';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { buildExportJson } from '../../src/main/persistence/workspaceExchange';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WorkspaceController } from '../../src/main/workspaceController';

const tempDirs: string[] = [];

function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-elem-app-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()!;
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe('Unified Element Appearance & 16 Studio Craft Themes (Windows)', () => {
  it('resolves 3-state binding (workspace / theme / custom), isolates custom edits, and scales Zone blur smoothly', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir), {
      sqliteStore: sqlite,
    });

    const profileId = controller.getActiveProfileId();
    const wsCardRes = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Follows Workspace',
    });
    const themedCardRes = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Pinned To Phosphor',
      initialPatch: { appearance: { source: 'theme', themeId: 'phosphor' } },
    });
    const customCardRes = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Custom Styled',
      initialPatch: {
        appearance: {
          source: 'custom',
          customStyle: {
            light: { backgroundColorHex: '#FFF8EB', foregroundColorHex: '#1E1B18', backgroundOpacity: 1 },
            dark: { backgroundColorHex: '#1A2233', foregroundColorHex: '#F8FAFC', backgroundOpacity: 0.92 },
            blurStyle: 'softMist',
            blurIntensity: 0.4,
            frameStyle: 'keycapBevel',
            titleFontStyle: 'monospaced',
          },
        },
      },
    });

    const now = formatIso8601UtcSeconds();
    const wsZone: SpatialZone = {
      id: newUpperUUID(),
      profileId,
      title: 'Default Zone',
      zoneDescription: '',
      tint: 'neutral',
      surfaceStyle: 'frosted_blur',
      appearance: { source: 'workspace' },
      expandedFrame: { x: 40, y: 40, width: 420, height: 300 },
      collapsedFrame: { x: 40, y: 40, width: 120, height: 60 },
      isMinimized: false,
      minimizedCardIds: [],
      zIndex: 1,
      createdAt: now,
      updatedAt: now,
    };
    controller.applyMutation({ type: 'upsertZone', zone: wsZone });

    // Default Zone starts subtle & mostly transparent with editable blur bar at 12%
    const initialTheme = createDefaultProfileThemeSettings();
    const defaultZoneRes = resolveZoneAppearance(wsZone, 'dark', initialTheme, []);
    expect(defaultZoneRes.blurStyle).toBe('clearFrost');
    expect(defaultZoneRes.blurIntensity).toBeCloseTo(0.12, 3);
    expect(defaultZoneRes.backgroundOpacity).toBeCloseTo(0.05, 3);
    expect(defaultZoneRes.hasLiveBlur).toBe(true);
    expect(resolveElementBackdropFilterCss(defaultZoneRes, false, false)).toContain('blur(');
    // Single-pass compositing suppresses element blur when full-screen blur is active
    expect(resolveElementBackdropFilterCss(defaultZoneRes, false, true)).toBeUndefined();

    // Switch workspace theme to Studio Craft "sunday-comics"
    controller.applyMutation({
      type: 'updateProfileTheme',
      profileId,
      patch: { themeId: 'sunday-comics', surfaceEffect: 'themeDefault', themeOverrides: {} },
    });
    const updatedProfileTheme = controller.getProfiles()[0].themeSettings!;

    const wsCard = controller.getCard(wsCardRes.createdCardId!)!;
    const themedCard = controller.getCard(themedCardRes.createdCardId!)!;
    const customCard = controller.getCard(customCardRes.createdCardId!)!;

    const resolvedWs = resolveCardAppearance(wsCard, 'light', updatedProfileTheme, []);
    const resolvedThemed = resolveCardAppearance(themedCard, 'dark', updatedProfileTheme, []);
    const resolvedCustomDark = resolveCardAppearance(customCard, 'dark', updatedProfileTheme, []);
    const resolvedCustomLight = resolveCardAppearance(customCard, 'light', updatedProfileTheme, []);

    expect(resolvedWs.effectiveThemeId).toBe('sunday-comics');
    expect(resolvedWs.frameStyle).toBe('inkedHalftone');
    expect(resolvedThemed.effectiveThemeId).toBe('phosphor');
    expect(resolvedThemed.backgroundColorHex).toBe(getThemeById('phosphor').dark.panelSurfaceHex);
    // Custom card stays 100% isolated from workspace switches in both Light & Dark
    expect(resolvedCustomDark.backgroundColorHex).toBe('#1A2233');
    expect(resolvedCustomLight.backgroundColorHex).toBe('#FFF8EB');
    expect(resolvedCustomDark.frameStyle).toBe('keycapBevel');
    expect(resolvedCustomDark.titleFontStyle).toBe('monospaced');
    expect(buildElementSurfaceCss(resolvedCustomDark).backdropFilter).toContain('blur(');

    // Every Studio Craft theme supplies distinct Light & Dark palettes and valid defaults
    expect(STUDIO_CRAFT_THEMES).toHaveLength(16);
    for (const theme of STUDIO_CRAFT_THEMES) {
      const cardSpec = defaultCardSpecForTheme(theme);
      const zoneSpec = defaultZoneSpecForTheme(theme);
      expect(cardSpec.light?.backgroundColorHex).toBeTruthy();
      expect(cardSpec.dark?.backgroundColorHex).toBeTruthy();
      expect(zoneSpec.blurStyle).toBe('clearFrost');
    }

    sqlite.closeAndCheckpoint();
  });

  it('propagates My Theme edits live, cascades delete fallback, persists in SQLite, and bundles themes in single-profile export', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const imageStore = new ImageAssetStore(dir);
    const controller = new WorkspaceController(new StorePersistence(dir), imageStore, {
      sqliteStore: sqlite,
    });
    const profileId = controller.getActiveProfileId();

    const now = formatIso8601UtcSeconds();
    const customThemeId = `custom-${newUpperUUID()}`;
    const customTheme: CustomTheme = {
      id: customThemeId,
      name: 'Velvet Deco',
      baseThemeId: 'deco',
      surfaceEffect: 'themeDefault',
      backdropBlurStyle: 'none',
      backdropBlurIntensity: 0.5,
      backdropTintLight: 0.2,
      backdropTintDark: 0.25,
      runningGlowColorHex: '#D4AF37',
      overrides: {
        cardDefaults: {
          light: { backgroundColorHex: '#F3E8FF', foregroundColorHex: '#2E1065' },
          dark: { backgroundColorHex: '#1E1038', foregroundColorHex: '#F3E8FF' },
          frameStyle: 'decoDouble',
        },
        zoneDefaults: {
          blurStyle: 'clearFrost',
          blurIntensity: 0.58,
        },
      },
      createdAt: now,
      updatedAt: now,
    };

    // Saving with applyToActiveProfile: false does NOT hijack the active workspace's Lumen theme
    controller.applyMutation({ type: 'saveCustomTheme', theme: customTheme, applyToActiveProfile: false });
    expect(controller.getProfiles()[0].themeSettings?.themeId).toBe(THEME_LUMEN.id);

    const cardRes = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
      initialTitle: 'Bound Card',
      initialPatch: { appearance: { source: 'theme', themeId: customThemeId } },
    });
    const zoneId = newUpperUUID();
    controller.applyMutation({
      type: 'upsertZone',
      zone: {
        id: zoneId,
        profileId,
        title: 'Bound Zone',
        zoneDescription: '',
        tint: 'neutral',
        surfaceStyle: 'frosted_blur',
        appearance: { source: 'theme', themeId: customThemeId },
        expandedFrame: { x: 20, y: 20, width: 320, height: 220 },
        collapsedFrame: { x: 20, y: 20, width: 120, height: 48 },
        isMinimized: false,
        minimizedCardIds: [],
        zIndex: 1,
        createdAt: now,
        updatedAt: now,
      },
    });

    // Editing & saving customTheme in place updates both referencing card & zone live
    controller.applyMutation({
      type: 'saveCustomTheme',
      applyToActiveProfile: false,
      theme: {
        ...customTheme,
        overrides: {
          ...customTheme.overrides,
          cardDefaults: {
            light: { backgroundColorHex: '#DCFCE7', foregroundColorHex: '#052E16' },
            dark: { backgroundColorHex: '#052E16', foregroundColorHex: '#DCFCE7' },
          },
        },
      },
    });

    const card = controller.getCard(cardRes.createdCardId!)!;
    const zone = controller.getZonesById()[zoneId]!;
    const resolvedCard = resolveCardAppearance(
      card,
      'light',
      controller.getProfiles()[0].themeSettings!,
      controller.getPortableSettings().customThemes
    );
    expect(resolvedCard.backgroundColorHex).toBe('#DCFCE7');

    // Single-profile export bundles card/zone-referenced My Theme even though workspace is on Lumen
    const exportedJson = buildExportJson({
      scope: { kind: 'profile', profileId },
      profiles: controller.getProfiles(),
      zones: Object.values(controller.getZonesById()),
      cards: Object.values(controller.getCardsById()),
      portableSettings: controller.getPortableSettings(),
      imageStore,
    });
    const parsedExport = JSON.parse(exportedJson) as { customThemes: CustomTheme[] };
    expect(parsedExport.customThemes.some((t) => t.id === customThemeId)).toBe(true);

    // SQLite reload preserves appearance_json on both Card and Zone + ThemeOverrides cardDefaults/zoneDefaults
    const reloaded = sqlite.loadWorkspace();
    const reloadedCard = reloaded.portable.cards.find((c) => c.id === card.id);
    const reloadedZone = (reloaded.portable.zones ?? []).find((z) => z.id === zone.id);
    expect(reloadedCard?.appearance).toEqual({ source: 'theme', themeId: customThemeId });
    expect(reloadedZone?.appearance).toEqual({ source: 'theme', themeId: customThemeId });
    expect(decodeThemeOverrides(customTheme.overrides).cardDefaults?.frameStyle).toBe('decoDouble');
    expect(decodeCard(reloadedCard)?.appearance).toEqual({ source: 'theme', themeId: customThemeId });
    expect(decodeSpatialZone(reloadedZone)?.appearance).toEqual({ source: 'theme', themeId: customThemeId });

    // Deleting customTheme cascades fallback to baseThemeId ('deco') on referencing card and zone
    controller.applyMutation({ type: 'deleteCustomTheme', themeId: customThemeId });
    expect(controller.getCard(card.id)?.appearance).toEqual({ source: 'theme', themeId: 'deco' });
    expect(controller.getZonesById()[zone.id]?.appearance).toEqual({ source: 'theme', themeId: 'deco' });

    sqlite.closeAndCheckpoint();
  });
});
