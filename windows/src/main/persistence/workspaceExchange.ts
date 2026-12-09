// Portable `.summon.json` export, 3-stage validation & embedded image staging (`STO04`).
// Mirrors Summon/Persistence/WorkspaceExchangeService.swift 1:1.

import fs from 'node:fs';
import os from 'node:os';
import { countCyclicReferencesLinear } from '../../shared/referenceGraph';
import {
  normalizeForStorage,
  resolveEffectiveTerminalConfig,
} from '../../shared/terminalPathNormalizer';
import {
  CANONICAL_EXPORT_FORMAT,
  CURRENT_EXPORT_VERSION,
  CURRENT_SCHEMA_VERSION,
  Card,
  CardType,
  CustomTheme,
  EmbeddedVaultAsset,
  ExportOptions,
  ExportScope,
  FileBoardPayload,
  ImportPreviewSummary,
  PortableSettings,
  Profile,
  SpatialZone,
  SummonExportEnvelope,
  ValidatedImportPayload,
  compareCardsByTitleAndId,
  decodeCard,
  decodeCustomTheme,
  decodePortableSettings,
  decodeProfile,
  decodeSpatialZone,
  formatIso8601UtcSeconds,
  isValidAssetId,
  normalizeIso8601Timestamp,
  serializeCard,
  serializeCustomTheme,
  serializePortableSettings,
  serializeProfile,
  serializeSpatialZone,
  stringifySortedJson,
} from '../../shared/types';
import { getOutgoingReferencedCardIds, sanitizeCardForSharing } from '../../shared/cardBehaviorRegistry';
import { ImageAssetStore, MAX_IMAGE_INPUT_BYTES, MAX_VAULT_FILE_BYTES, sanitizeVaultExtension } from './imageAssetStore';

export const MAX_IMPORT_FILE_BYTES = 100 * 1024 * 1024; // 100 MB safety cap

export class WorkspaceExchangeError extends Error {
  public readonly code:
    | 'fileTooLarge'
    | 'unreadableFile'
    | 'invalidFormat'
    | 'unsupportedExportVersion'
    | 'unsupportedSchemaVersion'
    | 'emptyProfiles'
    | 'profileNotFound'
    | 'preImportBackupFailed'
    | 'writeFailed';
  public readonly planLimitViolation?: 'workspaces' | 'cards';

  constructor(
    code: WorkspaceExchangeError['code'],
    message: string,
    planLimitViolation?: 'workspaces' | 'cards'
  ) {
    super(message);
    this.name = 'WorkspaceExchangeError';
    this.code = code;
    this.planLimitViolation = planLimitViolation;
  }
}

export interface StagedImportAssets {
  assetIdRemap: Record<string, string>;
  importedCount: number;
  skippedCount: number;
}

export function suggestedExportFilename(
  scope: ExportScope,
  profileName?: string | null,
  date: Date = new Date()
): string {
  const yyyy = date.getFullYear();
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const dd = String(date.getDate()).padStart(2, '0');
  const stamp = `${yyyy}-${mm}-${dd}`;
  if (scope.kind === 'workspace') {
    return `Summon-Workspace-${stamp}.summon.json`;
  }
  const safeName = sanitizeFilenameSegment(profileName ?? 'Profile');
  return `Summon-${safeName}-${stamp}.summon.json`;
}

export function isPrivateOrLocalURL(rawURL: string): boolean {
  const trimmed = rawURL.trim();
  if (!trimmed) return false;
  const normalized = trimmed.includes('://') ? trimmed : `http://${trimmed}`;
  let host = '';
  try {
    host = new URL(normalized).hostname.toLowerCase();
  } catch {
    return false;
  }
  if (!host) return false;
  if (host === 'localhost' || host === '127.0.0.1' || host === '::1' || host === '[::1]' || host.endsWith('.local')) {
    return true;
  }
  const parts = host.split('.');
  if (parts.length === 4 && parts.every((p) => /^\d+$/.test(p))) {
    const octets = parts.map((p) => Number.parseInt(p, 10));
    if (octets[0] === 10) return true;
    if (octets[0] === 192 && octets[1] === 168) return true;
    if (octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31) return true;
  }
  return false;
}

export function buildExportJson(params: {
  scope: ExportScope;
  profiles: readonly Profile[];
  zones?: readonly SpatialZone[];
  cards: readonly Card[];
  portableSettings: PortableSettings;
  imageStore: ImageAssetStore;
  options?: Partial<ExportOptions>;
  exportedAt?: Date;
  homeDirectory?: string;
}): string {
  const options: ExportOptions = {
    sanitizeForSharing: params.options?.sanitizeForSharing ?? false,
    clearTerminalCommands: params.options?.clearTerminalCommands ?? false,
    clearPrivateBrowserURLs: params.options?.clearPrivateBrowserURLs ?? false,
    stripPresets: params.options?.stripPresets ?? false,
    omitImages: params.options?.omitImages ?? false,
  };
  const homeDir = params.homeDirectory ?? os.homedir();
  const exportedAt = params.exportedAt ?? new Date();
  const allZones = params.zones ?? [];

  let scopedProfiles: Profile[];
  let scopedZones: SpatialZone[];
  let scopedCardsRaw: Card[];
  let scopedAppearance: PortableSettings | null;
  let scopedCustomThemes: CustomTheme[];

  if (params.scope.kind === 'workspace') {
    scopedProfiles = [...params.profiles].sort((a, b) => a.creationOrder - b.creationOrder);
    const validProfileIds = new Set(scopedProfiles.map((p) => p.id));
    scopedZones = allZones
      .filter((z) => validProfileIds.has(z.profileId))
      .sort((a, b) => a.zIndex - b.zIndex || a.id.localeCompare(b.id));
    scopedCardsRaw = params.cards
      .filter((c) => validProfileIds.has(c.profileId))
      .sort(compareCardsByTitleAndId);
    // Keep top-level `customThemes` canonical; zero out appearance.customThemes to prevent duplication
    scopedAppearance = { ...params.portableSettings, customThemes: [] };
    scopedCustomThemes = [...params.portableSettings.customThemes];
  } else {
    const targetId = params.scope.profileId;
    const target = params.profiles.find((p) => p.id === targetId);
    if (!target) {
      throw new WorkspaceExchangeError('profileNotFound', 'The selected profile could not be found.');
    }
    scopedProfiles = [target];
    scopedZones = allZones
      .filter((z) => z.profileId === targetId)
      .sort((a, b) => a.zIndex - b.zIndex || a.id.localeCompare(b.id));
    scopedCardsRaw = params.cards
      .filter((c) => c.profileId === targetId)
      .sort(compareCardsByTitleAndId);
    scopedAppearance = null;
    const referencedThemeIds = new Set<string>([
      target.themeSettings?.themeId ?? params.portableSettings.themeId,
    ]);
    for (const c of scopedCardsRaw) {
      if (c.appearance?.source === 'theme' && c.appearance.themeId) {
        referencedThemeIds.add(c.appearance.themeId);
      }
    }
    for (const z of scopedZones) {
      if (z.appearance?.source === 'theme' && z.appearance.themeId) {
        referencedThemeIds.add(z.appearance.themeId);
      }
    }
    scopedCustomThemes = params.portableSettings.customThemes.filter((t) =>
      referencedThemeIds.has(t.id)
    );
  }

  const sanitizedCards: Card[] = scopedCardsRaw.map((card) =>
    sanitizeCardForSharing(card, options, {
      normalizeTerminalPath: (p) => normalizeForStorage(p, homeDir),
      isPrivateOrLocalURL,
    })
  );

  const embeddedAssets: Record<string, string> = {};
  const embeddedVaultAssets: Record<string, EmbeddedVaultAsset> = {};
  if (!options.omitImages) {
    const uniqueAssetIds = new Set<string>();
    const vaultMetaBySha = new Map<string, { ext: string; mime: string }>();
    for (const card of sanitizedCards) {
      if (card.imageAssetId && isValidAssetId(card.imageAssetId)) {
        uniqueAssetIds.add(card.imageAssetId);
      }
      if (card.cardType === 'file_board' && card.typePayload) {
        const fb = card.typePayload as FileBoardPayload;
        for (const item of fb.items ?? []) {
          if (item.mode === 'managed' && item.assetSha256 && isValidAssetId(item.assetSha256)) {
            vaultMetaBySha.set(item.assetSha256, {
              ext: sanitizeVaultExtension(item.fileExt),
              mime: item.mimeType || 'application/octet-stream',
            });
          }
        }
      }
    }
    for (const assetId of [...uniqueAssetIds].sort()) {
      const pngBytes = params.imageStore.readAssetBytes(assetId);
      if (pngBytes && pngBytes.byteLength > 0) {
        embeddedAssets[assetId] = pngBytes.toString('base64');
      }
    }
    for (const [sha, meta] of [...vaultMetaBySha.entries()].sort((a, b) => a[0].localeCompare(b[0]))) {
      const vaultPath = params.imageStore.findVaultAssetPath(sha, meta.ext);
      if (vaultPath) {
        try {
          const bytes = fs.readFileSync(vaultPath);
          if (bytes.byteLength > 0 && bytes.byteLength <= MAX_VAULT_FILE_BYTES) {
            embeddedVaultAssets[sha] = {
              base64: bytes.toString('base64'),
              mimeType: meta.mime,
              fileExt: meta.ext,
            };
          }
        } catch {
          // Skip unreadable vault file
        }
      }
    }
  }

  const wireEnvelope = {
    format: CANONICAL_EXPORT_FORMAT,
    exportVersion: CURRENT_EXPORT_VERSION,
    schemaVersion: CURRENT_SCHEMA_VERSION,
    exportScope: params.scope.kind === 'workspace' ? 'workspace' : 'profile',
    exportedAt: formatIso8601UtcSeconds(exportedAt),
    sourcePlatform: 'windows',
    sanitized: options.sanitizeForSharing,
    profiles: scopedProfiles.map(serializeProfile),
    zones: scopedZones.map(serializeSpatialZone),
    cards: sanitizedCards.map(serializeCard),
    appearance: scopedAppearance ? serializePortableSettings(scopedAppearance) : null,
    customThemes: scopedCustomThemes.map(serializeCustomTheme),
    embeddedAssets,
    embeddedVaultAssets,
  };

  return stringifySortedJson(wireEnvelope, true);
}

export function inspectImportFile(
  filePath: string,
  options?: {
    homeDirectory?: string;
    directoryExists?: (p: string) => boolean;
    availableShellIds?: ReadonlySet<string>;
  }
): ValidatedImportPayload {
  let stat: fs.Stats;
  try {
    stat = fs.statSync(filePath);
  } catch (err) {
    throw new WorkspaceExchangeError(
      'unreadableFile',
      `Could not read the selected file: ${err instanceof Error ? err.message : String(err)}`
    );
  }
  if (!stat.isFile()) {
    throw new WorkspaceExchangeError('unreadableFile', 'Selected item is not a regular file.');
  }
  if (stat.size > MAX_IMPORT_FILE_BYTES) {
    throw new WorkspaceExchangeError(
      'fileTooLarge',
      `Import file exceeds the ${MAX_IMPORT_FILE_BYTES / (1024 * 1024)} MB safety limit.`
    );
  }
  let rawBytes: Buffer;
  try {
    rawBytes = fs.readFileSync(filePath);
  } catch (err) {
    throw new WorkspaceExchangeError(
      'unreadableFile',
      `Could not read the selected file: ${err instanceof Error ? err.message : String(err)}`
    );
  }
  return inspectImportBytes(rawBytes, options);
}

export function inspectImportBytes(
  rawBytes: Buffer | string,
  options?: {
    homeDirectory?: string;
    directoryExists?: (p: string) => boolean;
    availableShellIds?: ReadonlySet<string>;
  }
): ValidatedImportPayload {
  const byteLen = typeof rawBytes === 'string' ? Buffer.byteLength(rawBytes, 'utf8') : rawBytes.byteLength;
  if (byteLen > MAX_IMPORT_FILE_BYTES) {
    throw new WorkspaceExchangeError(
      'fileTooLarge',
      `Import file exceeds the ${MAX_IMPORT_FILE_BYTES / (1024 * 1024)} MB safety limit.`
    );
  }
  if (byteLen === 0) {
    throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
  }

  let parsed: unknown;
  try {
    const text = typeof rawBytes === 'string' ? rawBytes : rawBytes.toString('utf8');
    parsed = JSON.parse(text);
  } catch {
    throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
  }

  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
  }
  const obj = parsed as Record<string, unknown>;

  let rawProfiles: unknown[];
  let rawZones: unknown[] = [];
  let rawCards: unknown[];
  let exportScope: string;
  let exportedAt: string;
  let sourcePlatform: string;
  let sanitized: boolean;
  let appearance: PortableSettings | null;
  let customThemes: CustomTheme[];
  let rawEmbeddedAssets: Record<string, unknown>;
  let rawEmbeddedVaultAssets: Record<string, unknown> = {};
  let isRawRecovery = false;

  if (typeof obj.format === 'string') {
    if (obj.format !== CANONICAL_EXPORT_FORMAT) {
      throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
    }
    if (typeof obj.exportVersion !== 'number' || !Number.isFinite(obj.exportVersion)) {
      throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
    }
    if (obj.exportVersion > CURRENT_EXPORT_VERSION) {
      throw new WorkspaceExchangeError(
        'unsupportedExportVersion',
        `This file uses export format v${obj.exportVersion}, which requires a newer version of Summon.`
      );
    }
    if (typeof obj.schemaVersion === 'number' && obj.schemaVersion > CURRENT_SCHEMA_VERSION) {
      throw new WorkspaceExchangeError(
        'unsupportedSchemaVersion',
        `This file uses workspace schema v${obj.schemaVersion}, which requires a newer version of Summon.`
      );
    }
    if (!Array.isArray(obj.profiles) || !Array.isArray(obj.cards)) {
      throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
    }
    rawProfiles = obj.profiles;
    rawZones = Array.isArray(obj.zones) ? obj.zones : [];
    rawCards = obj.cards;
    exportScope = typeof obj.exportScope === 'string' ? obj.exportScope : 'workspace';
    exportedAt = normalizeIso8601Timestamp(obj.exportedAt);
    sourcePlatform = typeof obj.sourcePlatform === 'string' ? obj.sourcePlatform : 'unknown';
    sanitized = typeof obj.sanitized === 'boolean' ? obj.sanitized : false;
    appearance =
      obj.appearance && typeof obj.appearance === 'object' && !Array.isArray(obj.appearance)
        ? decodePortableSettings(obj.appearance)
        : null;
    customThemes = Array.isArray(obj.customThemes)
      ? obj.customThemes.map(decodeCustomTheme).filter((t): t is CustomTheme => t !== null)
      : [];
    if (customThemes.length === 0 && appearance && appearance.customThemes.length > 0) {
      customThemes = [...appearance.customThemes];
    }
    rawEmbeddedAssets =
      obj.embeddedAssets && typeof obj.embeddedAssets === 'object' && !Array.isArray(obj.embeddedAssets)
        ? (obj.embeddedAssets as Record<string, unknown>)
        : {};
    rawEmbeddedVaultAssets =
      obj.embeddedVaultAssets && typeof obj.embeddedVaultAssets === 'object' && !Array.isArray(obj.embeddedVaultAssets)
        ? (obj.embeddedVaultAssets as Record<string, unknown>)
        : {};
  } else {
    // Raw `store.json` backup recovery import
    if (typeof obj.schemaVersion === 'number' && obj.schemaVersion > CURRENT_SCHEMA_VERSION) {
      throw new WorkspaceExchangeError(
        'unsupportedSchemaVersion',
        `This file uses workspace schema v${obj.schemaVersion}, which requires a newer version of Summon.`
      );
    }
    if (!Array.isArray(obj.profiles) || !Array.isArray(obj.cards)) {
      throw new WorkspaceExchangeError('invalidFormat', 'Selected file is not a valid Summon export.');
    }
    rawProfiles = obj.profiles;
    rawZones = Array.isArray(obj.zones) ? obj.zones : [];
    rawCards = obj.cards;
    exportScope = 'workspace';
    exportedAt = formatIso8601UtcSeconds(new Date());
    sourcePlatform = 'recovery-backup';
    sanitized = false;
    const decodedSettings = decodePortableSettings(obj.settings);
    customThemes = [...decodedSettings.customThemes];
    appearance = { ...decodedSettings, customThemes: [] };
    rawEmbeddedAssets = {};
    isRawRecovery = true;
  }

  // Deduplicate profiles defensively by ID (first-wins)
  const seenProfileIds = new Set<string>();
  const uniqueProfiles: Profile[] = [];
  for (const rawP of rawProfiles) {
    const p = decodeProfile(rawP);
    if (p && !seenProfileIds.has(p.id)) {
      seenProfileIds.add(p.id);
      uniqueProfiles.push(p);
    }
  }
  if (uniqueProfiles.length === 0) {
    throw new WorkspaceExchangeError('emptyProfiles', 'The selected export file contains no profiles.');
  }

  // Deduplicate zones belonging to valid profiles
  const seenZoneIds = new Set<string>();
  const survivingZones: SpatialZone[] = [];
  for (const rawZ of rawZones) {
    const z = decodeSpatialZone(rawZ);
    if (z && seenProfileIds.has(z.profileId) && !seenZoneIds.has(z.id)) {
      seenZoneIds.add(z.id);
      survivingZones.push(z);
    }
  }

  // Filter orphan cards & deduplicate card IDs
  const seenCardIds = new Set<string>();
  const survivingCards: Card[] = [];
  let orphanCount = 0;
  for (const rawC of rawCards) {
    const c = decodeCard(rawC);
    if (!c) continue;
    if (!seenProfileIds.has(c.profileId)) {
      orphanCount += 1;
      continue;
    }
    if (!seenCardIds.has(c.id)) {
      seenCardIds.add(c.id);
      survivingCards.push(c);
    }
  }

  // Validate embedded asset keys (strict 64-char lowercase hex)
  const validEmbeddedAssets: Record<string, string> = {};
  const validEmbeddedVaultAssets: Record<string, EmbeddedVaultAsset> = {};
  let skippedInvalidAssetCount = 0;
  for (const [assetId, value] of Object.entries(rawEmbeddedAssets)) {
    if (isValidAssetId(assetId) && typeof value === 'string' && value.length > 0) {
      validEmbeddedAssets[assetId] = value;
    } else {
      skippedInvalidAssetCount += 1;
    }
  }
  for (const [sha, value] of Object.entries(rawEmbeddedVaultAssets)) {
    const v = value as Record<string, unknown> | null;
    if (isValidAssetId(sha) && v && typeof v.base64 === 'string' && v.base64.length > 0) {
      validEmbeddedVaultAssets[sha] = {
        base64: v.base64,
        mimeType: typeof v.mimeType === 'string' ? v.mimeType : 'application/octet-stream',
        fileExt: sanitizeVaultExtension(typeof v.fileExt === 'string' ? v.fileExt : 'bin'),
      };
    } else {
      skippedInvalidAssetCount += 1;
    }
  }

  const homeDir = options?.homeDirectory ?? os.homedir();
  const dirExists =
    options?.directoryExists ??
    ((p: string) => {
      try {
        return fs.existsSync(p) && fs.statSync(p).isDirectory();
      } catch {
        return false;
      }
    });

  const cardsById: Record<string, Card> = {};
  for (const c of survivingCards) cardsById[c.id] = c;

  const cardCountsByType: Partial<Record<CardType, number>> = {};
  let missingTerminalPaths = 0;
  let crossOSShells = 0;
  let danglingRefs = 0;
  const refCardIdsByProfile = new Map<string, string[]>();

  for (const card of survivingCards) {
    cardCountsByType[card.cardType] = (cardCountsByType[card.cardType] ?? 0) + 1;
    const outgoing = getOutgoingReferencedCardIds(card);
    if (outgoing.length > 0) {
      let list = refCardIdsByProfile.get(card.profileId);
      if (!list) {
        list = [];
        refCardIdsByProfile.set(card.profileId, list);
      }
      list.push(card.id);
      for (const targetId of outgoing) {
        const target = cardsById[targetId];
        if (!target || target.profileId !== card.profileId) {
          danglingRefs += 1;
        }
      }
    }
    if (card.cardType === 'terminal') {
      const resolved = resolveEffectiveTerminalConfig(card, undefined, {
        homeDirectory: homeDir,
        directoryExists: dirExists,
        availableShellIds: options?.availableShellIds,
        targetPlatform: 'win32',
      });
      if (resolved.isFallbackToHome) missingTerminalPaths += 1;
      if (resolved.isUnsupportedOnCurrentOS) crossOSShells += 1;
    }
  }

  const cyclicRefs = countCyclicReferencesLinear(refCardIdsByProfile, cardsById);

  const advisories: string[] = [];
  if (isRawRecovery) {
    advisories.push('Detected raw local store.json backup (label images are not embedded in raw store backups).');
  }
  if (missingTerminalPaths > 0) {
    advisories.push(
      `${missingTerminalPaths} terminal ${missingTerminalPaths === 1 ? 'card uses' : 'cards use'} a working directory not found on this PC (will safely fall back to Home with a 1-click local override).`
    );
  }
  if (crossOSShells > 0) {
    advisories.push(
      `${crossOSShells} terminal ${crossOSShells === 1 ? 'card targets' : 'cards target'} a shell not available on this PC (will use your Windows default shell while preserving the setting).`
    );
  }
  if (skippedInvalidAssetCount > 0) {
    advisories.push(
      `${skippedInvalidAssetCount} embedded image ${skippedInvalidAssetCount === 1 ? 'entry had' : 'entries had'} an invalid asset ID and will be skipped.`
    );
  }
  if (orphanCount > 0) {
    advisories.push(`${orphanCount} orphan ${orphanCount === 1 ? 'card' : 'cards'} with unknown profile IDs were ignored.`);
  }
  if (danglingRefs > 0) {
    advisories.push(
      `${danglingRefs} broken or cross-profile @ ${danglingRefs === 1 ? 'reference was' : 'references were'} detected and will remain visible for repair.`
    );
  }
  if (cyclicRefs > 0) {
    advisories.push(
      `${cyclicRefs} circular @ ${cyclicRefs === 1 ? 'reference was' : 'references were'} detected in imported snippets.`
    );
  }

  const envelope: SummonExportEnvelope = {
    format: CANONICAL_EXPORT_FORMAT,
    exportVersion: CURRENT_EXPORT_VERSION,
    schemaVersion: CURRENT_SCHEMA_VERSION,
    exportScope,
    exportedAt,
    sourcePlatform,
    sanitized,
    profiles: uniqueProfiles,
    zones: survivingZones,
    cards: survivingCards,
    appearance,
    customThemes,
    embeddedAssets: validEmbeddedAssets,
    embeddedVaultAssets: validEmbeddedVaultAssets,
  };

  const isWorkspaceScope = exportScope !== 'profile' || isRawRecovery;
  const summary: ImportPreviewSummary = {
    exportScope,
    isWorkspaceScope,
    exportedAt,
    sourcePlatform,
    isRawStoreRecovery: isRawRecovery,
    profileCount: uniqueProfiles.length,
    singleProfileName: uniqueProfiles.length === 1 ? uniqueProfiles[0].name : null,
    zoneCount: survivingZones.length,
    snippetCount: cardCountsByType.snippet ?? 0,
    terminalCount: cardCountsByType.terminal ?? 0,
    browserCount: cardCountsByType.browser ?? 0,
    cardCountsByType,
    totalCardCount: survivingCards.length,
    embeddedImageCount: Object.keys(validEmbeddedAssets).length,
    embeddedVaultFileCount: Object.keys(validEmbeddedVaultAssets).length,
    skippedInvalidAssetCount,
    customThemeCount: customThemes.length,
    orphanCardsDropped: orphanCount,
    missingTerminalPathCount: missingTerminalPaths,
    crossOSTerminalShellCount: crossOSShells,
    danglingReferenceCount: danglingRefs,
    cyclicReferenceCount: cyclicRefs,
    canAddIntoActiveProfile: uniqueProfiles.length === 1,
    canReplaceWorkspace: isWorkspaceScope,
  };

  return { envelope, summary, advisories };
}

export function stageEmbeddedVaultAssets(
  embeddedVaultAssets: Readonly<Record<string, EmbeddedVaultAsset>> | undefined,
  imageStore: ImageAssetStore
): StagedImportAssets {
  const assetIdRemap: Record<string, string> = {};
  let importedCount = 0;
  let skippedCount = 0;
  if (!embeddedVaultAssets) return { assetIdRemap, importedCount, skippedCount };

  for (const [oldSha, asset] of Object.entries(embeddedVaultAssets)) {
    if (!isValidAssetId(oldSha) || !asset?.base64) {
      skippedCount += 1;
      continue;
    }
    try {
      const bytes = Buffer.from(asset.base64.replace(/\s+/g, ''), 'base64');
      if (bytes.byteLength === 0 || bytes.byteLength > MAX_VAULT_FILE_BYTES) {
        skippedCount += 1;
        continue;
      }
      const storedSha = imageStore.importVaultBuffer(bytes, asset.fileExt || 'bin');
      assetIdRemap[oldSha] = storedSha;
      importedCount += 1;
    } catch {
      skippedCount += 1;
    }
  }
  return { assetIdRemap, importedCount, skippedCount };
}

/**
 * Decodes Base64 images and pipes every entry through `ImageAssetStore.importImageBuffer`
 * (25 MB / 64 MP pixel-bomb guard, magic-byte validation, EXIF stripping, SHA-256 deduplication).
 */
export function stageEmbeddedImages(
  embeddedAssets: Readonly<Record<string, string>>,
  imageStore: ImageAssetStore
): StagedImportAssets {
  const assetIdRemap: Record<string, string> = {};
  let importedCount = 0;
  let skippedCount = 0;

  for (const [oldId, base64] of Object.entries(embeddedAssets)) {
    if (!isValidAssetId(oldId) || !base64) {
      skippedCount += 1;
      continue;
    }
    try {
      const cleaned = base64.replace(/\s+/g, '');
      const rawBytes = Buffer.from(cleaned, 'base64');
      if (rawBytes.byteLength === 0 || rawBytes.byteLength > MAX_IMAGE_INPUT_BYTES) {
        skippedCount += 1;
        continue;
      }
      const sanitizedId = imageStore.importImageBuffer(rawBytes);
      assetIdRemap[oldId] = sanitizedId;
      importedCount += 1;
    } catch {
      skippedCount += 1;
    }
  }

  return { assetIdRemap, importedCount, skippedCount };
}

function sanitizeFilenameSegment(raw: string): string {
  const cleaned = raw
    .trim()
    .replace(/\s+/g, '-')
    .replace(/[^A-Za-z0-9\-_]/g, '-')
    .replace(/--+/g, '-')
    .replace(/^-+|-+$/g, '');
  return cleaned.length > 0 ? cleaned.slice(0, 40) : 'Profile';
}
