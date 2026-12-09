// Pure cross-OS domain models and wire-format helpers mirroring Summon/Models/Models.swift 1:1.

export const CURRENT_SCHEMA_VERSION = 1;
export const CURRENT_EXPORT_VERSION = 1;
export const CANONICAL_EXPORT_FORMAT = 'summon-export';

export const DEFAULT_CARD_SIZE = { width: 240, height: 144 } as const;
export const MIN_CARD_SIZE = { width: 64, height: 48 } as const;
export const DEFAULT_BROWSER_EXPANDED_SIZE = { width: 860, height: 620 } as const;
export const MIN_BROWSER_EXPANDED_SIZE = { width: 440, height: 340 } as const;
export const DEFAULT_MASTER_LIST_SIZE = { width: 320, height: 520 } as const;
export const MIN_MASTER_LIST_SIZE = { width: 300, height: 200 } as const;

export const DEFAULT_BACKDROP_TINT_LIGHT = 0.20;
export const DEFAULT_BACKDROP_TINT_DARK = 0.25;
export const DEFAULT_BACKDROP_BLUR_STYLE: BackdropBlurStyle = 'none';
export const DEFAULT_BACKDROP_BLUR_INTENSITY = 0.50;
export const DEFAULT_RUNNING_GLOW_COLOR_HEX = '#3B82F6';
export const DEFAULT_WINDOWS_ACCELERATOR = 'Control+Space';
export const DEFAULT_BROWSER_URL = 'https://google.com';

// MARK: - Geometry

export interface StoredRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface Point {
  x: number;
  y: number;
}

export interface Size {
  width: number;
  height: number;
}

// MARK: - Content & References

export type ChecklistOutputSeparator = 'double_newline' | 'single_newline' | 'markdown_bullets';

export interface CardReferenceOptions {
  checklistSeparator?: ChecklistOutputSeparator;
  terminalLineCount?: number;
  wrapInCodeFence?: boolean;
  allowEmpty?: boolean;
  autoRunIfNoResult?: boolean;
}

export interface CardReference {
  occurrenceId: string;
  targetCardId: string;
  options?: CardReferenceOptions | null;
}

export type ContentSegment =
  | { type: 'text'; text: string }
  | { type: 'reference'; reference: CardReference };

// MARK: - Composable Payloads, Presets, Spatial Zones & App Bindings (EXP00)
// Matches Summon/Models/ComposableModels.swift 1:1 on the wire (flat `typePayload`, discriminated by `card.cardType`).

export interface CardPlaceholderPreset {
  id: string;
  name: string;
  values: Record<string, string>;
  isDefaultPreset?: boolean;
}

export interface ChecklistItem {
  id: string;
  text: string;
  isChecked: boolean;
  defaultChecked?: boolean;
  linkedCardId?: string | null;
  updatedAtMs: number;
}

export interface ChecklistPayload {
  items: ChecklistItem[];
  outputSeparator: ChecklistOutputSeparator;
}

export interface ScratchpadPayload {
  markdown: string;
  isLocked: boolean;
  tokenBudgetWarning?: number | null;
}

export type FileBoardViewMode = 'grid' | 'list';
export type FileBoardStorageMode = 'managed' | 'shortcut';
export type FileBoardItemMode = 'managed' | 'shortcut' | 'url';

export interface FileBoardItem {
  id: string;
  name: string;
  mode: FileBoardItemMode;
  assetSha256?: string | null;
  fileExt: string;
  mimeType: string;
  byteSize: number;
  shortcutPath?: string | null;
  webUrl?: string | null;
  addedAtMs: number;
}

export interface FileBoardPayload {
  viewMode: FileBoardViewMode;
  defaultStorageMode: FileBoardStorageMode;
  items: FileBoardItem[];
}

export type LauncherKind = 'url' | 'apple_shortcut' | 'open_target' | 'system_preset';

export interface LauncherPayload {
  kind: LauncherKind;
  target: string;
  shortcutInputSegments: ContentSegment[];
  confirmBeforeLaunch: boolean;
  dismissOverlayOnLaunch: boolean;
  disablePlaceholders?: boolean;
  rememberLastUsedInputs?: boolean;
}

export type MacroStepKind = 'card' | 'delay' | 'pin_toggle' | 'switch_profile';
export type MacroAIRunMode = 'wait' | 'background';
export type MacroBrowserAction = 'open' | 'minimize' | 'close';
export type MacroPinAction = 'pin' | 'unpin';
export type MacroErrorPolicy = 'stop_on_error' | 'continue';

export interface MacroStep {
  id: string;
  kind: MacroStepKind;
  targetCardId?: string | null;
  aiRunMode: MacroAIRunMode;
  browserAction: MacroBrowserAction;
  pinAction: MacroPinAction;
  delaySeconds: number;
  targetProfileId?: string | null;
}

export interface MacroPayload {
  steps: MacroStep[];
  errorPolicy: MacroErrorPolicy;
  dismissOverlayOnComplete: boolean;
  rememberLastUsedInputs?: boolean;
}

export type AITaskNotifyMode = 'off' | 'finished_or_input' | 'input_only';
export type AITaskDeliveryMode = 'save_in_card' | 'open_window_live' | 'auto_copy_paste';
export type AITaskWorktreeMode = 'direct' | 'isolated_worktree';
export type AITaskPermissionMode = 'interactive' | 'auto_edit' | 'autonomous_in_worktree' | 'auto' | 'plan';
export type AIReasoningEffort = 'default' | 'low' | 'medium' | 'high' | 'max';

export interface AITaskPayload {
  providerId: string;
  modelId: string;
  promptSegments: ContentSegment[];
  systemInstructions: string;
  rememberLastUsedInputs: boolean;
  disablePlaceholders?: boolean;
  tokenBudgetWarning?: number | null;
  notifyMode: AITaskNotifyMode;
  deliveryMode: AITaskDeliveryMode;
  workingDirectory: string;
  worktreeMode: AITaskWorktreeMode;
  baseBranch: string;
  branchPattern: string;
  copyUntrackedEnv: boolean;
  setupCommand: string;
  permissionMode: AITaskPermissionMode;
  reasoningEffort?: AIReasoningEffort;
  expandedFrame?: StoredRect | null;
}

export type AIChatWorktreeMode = 'off' | 'isolated_worktree';

export interface AIChatPayload {
  providerId: string;
  modelId: string;
  workingDirectory: string;
  worktreeMode: AIChatWorktreeMode;
  baseBranch: string;
  copyUntrackedEnv: boolean;
  initialPrompt: string;
  systemInstructions?: string;
  permissionMode?: AITaskPermissionMode;
  reasoningEffort?: AIReasoningEffort;
  notifyOnIdlePrompt: boolean;
  expandedFrame?: StoredRect | null;
}

export interface BaseCardOptionsPayload {
  disablePlaceholders?: boolean;
  rememberLastUsedInputs?: boolean;
  tokenBudgetWarning?: number | null;
}

export type CardPayload =
  | BaseCardOptionsPayload
  | ChecklistPayload
  | ScratchpadPayload
  | FileBoardPayload
  | LauncherPayload
  | MacroPayload
  | AITaskPayload
  | AIChatPayload;

export type SpatialZoneTint = 'neutral' | 'slate' | 'blue' | 'teal' | 'green' | 'amber' | 'rose' | 'violet';

export type SpatialZoneSurfaceStyle = 'frosted_blur' | 'clean_flat';

export interface SurfaceColorAppearance {
  backgroundColorHex?: string | null;
  foregroundColorHex?: string | null;
  darkBackgroundColorHex?: string | null;
  darkForegroundColorHex?: string | null;
  colorPresetId?: string | null;
}

export type ElementAppearanceSource = 'workspace' | 'theme' | 'custom';

export type CardFrameStyle =
  | 'standard'
  | 'spectralRim'
  | 'cutMetal'
  | 'boundLeaf'
  | 'ticketMark'
  | 'draftingSheet'
  | 'photoMount'
  | 'keycapBevel'
  | 'decoDouble'
  | 'steppedShell'
  | 'recessedBay'
  | 'inkedHalftone'
  | 'seaGlass';

export type SurfaceBorderStyle = 'solid' | 'dashed' | 'double' | 'accentRail' | 'none';

export type SurfaceShadowStyle = 'ambient' | 'none' | 'crispOffset' | 'elevated';

export type SurfaceFontFamily =
  | 'geist'
  | 'geist-mono'
  | 'space-grotesk'
  | 'fraunces'
  | 'nunito'
  | 'jetbrains-mono'
  | 'unbounded'
  | 'syne'
  | 'instrument-sans'
  | 'newsreader'
  | 'crimson-pro'
  | 'cinzel';

export interface SurfaceModeAppearance {
  backgroundColorHex?: string | null;
  backgroundOpacity?: number | null;
  foregroundColorHex?: string | null;
  accentColorHex?: string | null;
  borderColorHex?: string | null;
}

export interface ComponentAppearanceSpec {
  light?: SurfaceModeAppearance;
  dark?: SurfaceModeAppearance;
  materialStyle?: ThemeMaterialStyle | null;
  frameStyle?: CardFrameStyle | null;
  blurStyle?: BackdropBlurStyle | null;
  blurIntensity?: number | null;
  borderStyle?: SurfaceBorderStyle | null;
  borderWidth?: number | null;
  cornerRadius?: number | null;
  shadowStyle?: SurfaceShadowStyle | null;
  titleFontStyle?: ThemeFontStyle | null;
  titleFontFamily?: string | null;
  bodyFontStyle?: ThemeFontStyle | null;
  bodyFontFamily?: string | null;
}

export interface ElementAppearanceConfig {
  source: ElementAppearanceSource;
  themeId?: string | null;
  customStyle?: ComponentAppearanceSpec | null;
}

export interface SpatialZone extends SurfaceColorAppearance {
  id: string;
  profileId: string;
  title: string;
  zoneDescription?: string;
  tint: SpatialZoneTint;
  surfaceStyle?: SpatialZoneSurfaceStyle;
  appearance?: ElementAppearanceConfig | null;
  expandedFrame: StoredRect;
  collapsedFrame: StoredRect;
  isMinimized: boolean;
  minimizedCardIds: string[];
  zIndex: number;
  createdAt: string;
  updatedAt: string;
  _unknownFields?: Record<string, unknown>;
}

export interface AppBindingRule {
  canonicalAppId?: string | null;
  macBundleIds: string[];
  windowsExeNames: string[];
  displayName: string;
}

export interface PinnedCardLocalState {
  isPinned: boolean;
  frame: StoredRect;
  opacity: number;
  clickThrough: boolean;
  hideFromCapture: boolean;
}

export interface CustomCLIAgentProfile {
  id: string;
  name: string;
  executable: string;
  interactiveArgs: string[];
  headlessTemplateArgs: string[];
}

export interface EmbeddedVaultAsset {
  base64: string;
  mimeType: string;
  fileExt: string;
}

export type CardPickerCategory = 'composeAndVisuals' | 'runAndStage' | 'aiAndAgents';

// MARK: - Card Type, Label Mode & Card (10 Active MVP Types)

export type CardType =
  | 'snippet'
  | 'terminal'
  | 'browser'
  | 'checklist'
  | 'scratchpad'
  | 'file_board'
  | 'launcher'
  | 'macro'
  | 'ai_task'
  | 'ai_chat';

export const ALL_CARD_TYPES: readonly CardType[] = [
  'snippet',
  'terminal',
  'browser',
  'checklist',
  'scratchpad',
  'file_board',
  'launcher',
  'macro',
  'ai_task',
  'ai_chat',
] as const;

export interface CardTypeMeta {
  id: CardType;
  displayName: string;
  subtitle: string;
  badgeIconName: string;
  defaultTitle: string;
  searchKeywords: string;
}

export const CARD_TYPE_META: Record<CardType, CardTypeMeta> = {
  snippet: {
    id: 'snippet',
    displayName: 'Snippet',
    subtitle: 'Composable text snippet with live @ references, {{variables}}, and 1-click copy',
    badgeIconName: 'doc.on.doc',
    defaultTitle: 'Untitled Snippet',
    searchKeywords: 'snippet copy paste text prompt template note variable merge tag',
  },
  terminal: {
    id: 'terminal',
    displayName: 'Terminal',
    subtitle: 'Embedded interactive shell & 1-click command runner (servers, CLIs, scripts)',
    badgeIconName: 'terminal',
    defaultTitle: 'Terminal Action',
    searchKeywords: 'terminal shell command cli bash zsh powershell wsl cmd server npm python claude script run',
  },
  browser: {
    id: 'browser',
    displayName: 'Browser',
    subtitle: 'Expandable persistent-cookie web browser card with saved home URL',
    badgeIconName: 'globe',
    defaultTitle: 'Web Page',
    searchKeywords: 'browser web url chrome edge site page localhost docs',
  },
  checklist: {
    id: 'checklist',
    displayName: 'Checklist',
    subtitle: 'Interactive checklist & conditional prompt clause builder',
    badgeIconName: 'checklist',
    defaultTitle: 'Checklist',
    searchKeywords: 'checklist todo task check list review clause conditional',
  },
  scratchpad: {
    id: 'scratchpad',
    displayName: 'Scratchpad',
    subtitle: 'Always-ready rich Markdown note with 1-click Read-Only lock and Raw Markdown toggle',
    badgeIconName: 'note.text',
    defaultTitle: 'Scratchpad',
    searchKeywords: 'scratchpad note markdown memo doc text lock',
  },
  file_board: {
    id: 'file_board',
    displayName: 'File Board',
    subtitle: 'Stage screenshots, PDFs, links, and local files for cross-app drag-and-drop',
    badgeIconName: 'folder.badge.plus',
    defaultTitle: 'File Board',
    searchKeywords: 'file board dropzone shelf drop drag vault pdf attachment',
  },
  launcher: {
    id: 'launcher',
    displayName: 'Launcher',
    subtitle: '1-click launcher for apps, URL templates, folders, and OS Shortcuts',
    badgeIconName: 'arrow.up.forward.app',
    defaultTitle: 'Launcher',
    searchKeywords: 'launcher open app url folder shortcut deeplink',
  },
  macro: {
    id: 'macro',
    displayName: 'Macro',
    subtitle: 'Chain multiple cards, URLs, AI tasks, and pin toggles into one action',
    badgeIconName: 'bolt.circle',
    defaultTitle: 'Macro',
    searchKeywords: 'macro workflow chain sequence batch automate multi step',
  },
  ai_task: {
    id: 'ai_task',
    displayName: 'AI Task',
    subtitle: 'Composable AI prompt or coding agent run with streaming Markdown & git worktrees',
    badgeIconName: 'sparkles',
    defaultTitle: 'AI Task',
    searchKeywords: 'ai task agent claude codex gemini openai ollama prompt llm worktree',
  },
  ai_chat: {
    id: 'ai_chat',
    displayName: 'AI Quick Chat',
    subtitle: 'Instant interactive CLI coding agent terminal (Claude Code, Codex, custom CLIs)',
    badgeIconName: 'bubble.left.and.text.bubble.right',
    defaultTitle: 'AI Quick Chat',
    searchKeywords: 'ai chat claude code codex interactive agent cli repl',
  },
};

/**
 * Canonical non-empty display title for any card, falling back to its card-type display name
 * when the user leaves the optional title blank.
 */
export function cardDisplayTitle(card: Pick<Card, 'title' | 'cardType'>): string {
  const trimmed = card.title.trim();
  return trimmed.length > 0 ? trimmed : CARD_TYPE_META[card.cardType].displayName;
}

export type LabelMode = 'text' | 'icon' | 'image';

export interface Card {
  id: string;
  profileId: string;
  cardType: CardType;
  title: string;
  cardDescription: string;
  segments: ContentSegment[];

  labelMode: LabelMode;
  showTitleOnCard: boolean;
  symbolName: string | null;
  imageAssetId: string | null;

  terminalDirectory: string;
  terminalCommand: string;
  terminalShell: string | null;
  showMiniTerminalOnCard: boolean;

  browserURL: string;
  browserExpandedFrame: StoredRect | null;

  presets?: CardPlaceholderPreset[];
  typePayload?: CardPayload | null;

  backgroundColorHex: string;
  foregroundColorHex: string;
  darkBackgroundColorHex?: string | null;
  darkForegroundColorHex?: string | null;
  colorPresetId: string | null;
  appearance?: ElementAppearanceConfig | null;

  isDedicatedVisible: boolean;
  hasBeenDisplayedOnCanvas: boolean;
  frame: StoredRect;
  zIndex: number;

  createdAt: string;
  updatedAt: string;

  /** Preserves unknown fields from future/cross-OS clients cleanly on disk round-trips (omitted from JSON wire output directly). */
  _unknownFields?: Record<string, unknown>;
}

// MARK: - Profile & Drafts

export interface ProfileThemeSettings {
  themeId: string;
  surfaceEffect: SurfaceEffectPreference;
  backdropTintLight: number;
  backdropTintDark: number;
  backdropBlurStyle: BackdropBlurStyle;
  backdropBlurIntensity: number;
  runningGlowColorHex: string;
  themeOverrides: ThemeOverrides;
  hasUnsavedThemeEdits: boolean;
}

export interface Profile {
  id: string;
  name: string;
  createdAt: string;
  creationOrder: number;
  masterListFrame: StoredRect;
  masterListScrollOffset: number;
  appBindings?: AppBindingRule[];
  themeSettings?: ProfileThemeSettings | null;
  _unknownFields?: Record<string, unknown>;
}

export interface CardDraft {
  cardId: string;
  profileId: string;
  unfinishedTitle: string | null;
  updatedAt: string;
}

// MARK: - Appearance & Theme Settings

export type AppearancePreference = 'system' | 'light' | 'dark';

export type ThemeFontStyle = 'system' | 'serif' | 'rounded' | 'monospaced';

export type ThemeMaterialStyle =
  | 'cleanFlat'
  | 'clearGlass'
  | 'frostedGlass'
  | 'luminousGlass'
  | 'tactilePaper'
  | 'industrialMatte'
  | 'prismGlass'
  | 'crtPhosphor';

export type SurfaceEffectPreference = 'themeDefault' | ThemeMaterialStyle;

export type BackdropBlurStyle =
  | 'none'
  | 'clearFrost'
  | 'appleVibrancy'
  | 'softMist'
  | 'cinemaBokeh'
  | 'etchedGlass';

export type ReadingTextScale = 'standard' | 'large' | 'extraLarge';

export const READING_TEXT_SCALE_MULTIPLIER: Record<ReadingTextScale, number> = {
  standard: 1.0,
  large: 1.18,
  extraLarge: 1.36,
};

export interface ThemeOverrides {
  lightAccentHex?: string | null;
  darkAccentHex?: string | null;
  lightPanelSurfaceHex?: string | null;
  darkPanelSurfaceHex?: string | null;
  lightBackdropScrimHex?: string | null;
  darkBackdropScrimHex?: string | null;
  cardCornerRadius?: number | null;
  titleFontStyle?: ThemeFontStyle | null;
  cardDefaults?: ComponentAppearanceSpec | null;
  zoneDefaults?: ComponentAppearanceSpec | null;
  _unknownFields?: Record<string, unknown>;
}

export interface CustomTheme {
  id: string;
  name: string;
  baseThemeId: string;
  surfaceEffect: SurfaceEffectPreference;
  backdropBlurStyle: BackdropBlurStyle;
  backdropBlurIntensity: number;
  backdropTintLight: number;
  backdropTintDark: number;
  runningGlowColorHex: string;
  overrides: ThemeOverrides;
  createdAt: string;
  updatedAt: string;
  _unknownFields?: Record<string, unknown>;
}

export interface PortableSettings {
  appearancePreference: AppearancePreference;
  themeId: string;
  surfaceEffect: SurfaceEffectPreference;
  backdropTintLight: number;
  backdropTintDark: number;
  backdropBlurStyle: BackdropBlurStyle;
  backdropBlurIntensity: number;
  runningGlowColorHex: string;
  themeOverrides: ThemeOverrides;
  customThemes: CustomTheme[];
  hasUnsavedThemeEdits: boolean;
  recentCardTypes: CardType[];
  readingTextScale: ReadingTextScale;
  editorFrame: StoredRect | null;
  _unknownFields?: Record<string, unknown>;
}

export interface PortableStoreSnapshot {
  schemaVersion: number;
  profiles: Profile[];
  zones?: SpatialZone[];
  cards: Card[];
  settings: PortableSettings;
  _unknownFields?: Record<string, unknown>;
}

// MARK: - Machine-Local Store (local.json)

export interface MacOSGlobalShortcut {
  keyCode: number;
  carbonModifiers: number;
}

export interface WindowsShortcut {
  accelerator: string;
}

export interface ShortcutsByOS {
  macos?: MacOSGlobalShortcut | null;
  windows?: WindowsShortcut | null;
}

export interface CardLocalOverride {
  terminalDirectoryOverride?: string | null;
  terminalShellOverride?: string | null;
  bookmarksByKey?: Record<string, string>;
  lastPlaceholderValues?: Record<string, string>;
  recentPlaceholderValues?: Record<string, string[]>;
  pinnedState?: PinnedCardLocalState | null;
}

export interface LocalDeviceSettings {
  schemaVersion: number;
  shortcutsByOS: ShortcutsByOS;
  launchAtLogin: boolean;
  showInDockOrTaskbar: boolean;
  autoPasteEnabled: boolean;
  defaultTerminalShell: string | null;
  terminalCtrlCCopiesWhenSelected: boolean;
  lastSelectedProfileId: string | null;
  holdToPeekEnabled?: boolean;
  holdToPeekThresholdMs?: number;
  peekShortcutsByOS?: ShortcutsByOS;
  autoSwitchProfiles?: boolean;
  restorePinsOnLaunch?: boolean;
  customCLIAgents?: CustomCLIAgentProfile[];
  hasCompletedOnboarding?: boolean;
  developerMode?: boolean;
  cardLocalOverrides: Record<string, CardLocalOverride>;
  drafts: CardDraft[];
  _unknownFields?: Record<string, unknown>;
}

// MARK: - Exchange (.summon.json) Models

export type ExportScope =
  | { kind: 'workspace' }
  | { kind: 'profile'; profileId: string };

export interface ExportOptions {
  sanitizeForSharing: boolean;
  clearTerminalCommands: boolean;
  clearPrivateBrowserURLs: boolean;
  stripPresets?: boolean;
  omitImages: boolean;
}

export type ImportMode =
  | 'importAsNewProfiles'
  | 'addIntoActiveProfile'
  | 'replaceWorkspace';

export interface ImportOptions {
  mode: ImportMode;
  importCustomThemes: boolean;
  applyImportedActiveTheme: boolean;
}

export interface SummonExportEnvelope {
  format: string;
  exportVersion: number;
  schemaVersion: number;
  exportScope: string;
  exportedAt: string;
  sourcePlatform: string;
  sanitized: boolean;
  profiles: Profile[];
  zones?: SpatialZone[];
  cards: Card[];
  appearance: PortableSettings | null;
  customThemes: CustomTheme[];
  embeddedAssets: Record<string, string>;
  embeddedVaultAssets?: Record<string, EmbeddedVaultAsset>;
}

export interface ImportPreviewSummary {
  exportScope: string;
  isWorkspaceScope: boolean;
  exportedAt: string;
  sourcePlatform: string;
  isRawStoreRecovery: boolean;
  profileCount: number;
  singleProfileName: string | null;
  zoneCount?: number;
  snippetCount: number;
  terminalCount: number;
  browserCount: number;
  cardCountsByType?: Partial<Record<CardType, number>>;
  totalCardCount: number;
  embeddedImageCount: number;
  embeddedVaultFileCount?: number;
  skippedInvalidAssetCount: number;
  customThemeCount: number;
  orphanCardsDropped: number;
  missingTerminalPathCount: number;
  crossOSTerminalShellCount: number;
  danglingReferenceCount: number;
  cyclicReferenceCount: number;
  canAddIntoActiveProfile: boolean;
  canReplaceWorkspace: boolean;
}

export interface ValidatedImportPayload {
  envelope: SummonExportEnvelope;
  summary: ImportPreviewSummary;
  advisories: string[];
}

export interface ImportCommitResult {
  importedProfileCount: number;
  importedCardCount: number;
  importedImageCount: number;
  skippedImageCount: number;
  importedThemeCount: number;
  firstImportedProfileId: string | null;
}

// MARK: - Wire Helpers & Pure Model Utilities

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ASSET_ID_REGEX = /^[0-9a-f]{64}$/;

export function newUpperUUID(): string {
  return globalThis.crypto.randomUUID().toUpperCase();
}

export function normalizeUUID(value: string): string {
  const trimmed = value.trim();
  return UUID_REGEX.test(trimmed) ? trimmed.toUpperCase() : trimmed;
}

export function isValidUUID(value: unknown): value is string {
  return typeof value === 'string' && UUID_REGEX.test(value.trim());
}

export function isValidAssetId(value: unknown): value is string {
  return typeof value === 'string' && ASSET_ID_REGEX.test(value);
}

/**
 * Emits whole-second UTC ISO-8601 (`"2026-11-28T19:00:00Z"`) so macOS Swift's `.iso8601`
 * encoder/decoder round-trips without fractional-second drift.
 */
export function formatIso8601UtcSeconds(date: Date = new Date()): string {
  const ms = Number.isFinite(date.getTime()) ? date.getTime() : Date.now();
  return new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');
}

/**
 * Accepts both whole-second and fractional-second ISO-8601 strings; normalizes to whole-second UTC ISO-8601.
 */
export function normalizeIso8601Timestamp(raw: unknown, fallback: Date = new Date()): string {
  if (typeof raw === 'string' && raw.trim().length > 0) {
    const parsed = new Date(raw.trim());
    if (Number.isFinite(parsed.getTime())) {
      return formatIso8601UtcSeconds(parsed);
    }
  }
  return formatIso8601UtcSeconds(fallback);
}

export function normalizeBackdropBlurStyle(raw: unknown): BackdropBlurStyle {
  if (typeof raw !== 'string') return DEFAULT_BACKDROP_BLUR_STYLE;
  switch (raw) {
    case 'none':
      return 'none';
    case 'clearFrost':
    case 'frostedGlass':
      return 'clearFrost';
    case 'appleVibrancy':
    case 'liquidGlass':
      return 'appleVibrancy';
    case 'softMist':
      return 'softMist';
    case 'cinemaBokeh':
    case 'cinemaGlass':
      return 'cinemaBokeh';
    case 'etchedGlass':
      return 'etchedGlass';
    default:
      return 'clearFrost';
  }
}

export function clampNumber(value: number, min: number, max: number): number {
  if (!Number.isFinite(value)) return min;
  return Math.max(min, Math.min(max, value));
}

/** Normalizes legacy/shorthand AI provider IDs (e.g. `"claude"` -> `"agent:claude-code"`) consistently across macOS & Windows. */
export function canonicalizeAIProviderId(raw: string | null | undefined): string {
  const trimmed = (raw ?? '').trim();
  switch (trimmed.toLowerCase()) {
    case 'claude':
    case 'claude-code':
    case 'agent:claude':
      return 'agent:claude-code';
    case 'codex':
      return 'agent:codex';
    case 'gemini':
      return 'agent:gemini';
    case 'grok':
    case 'grok-cli':
    case 'xai':
      return 'agent:grok';
    case 'opencode':
      return 'agent:opencode';
    default:
      return trimmed || 'agent:claude-code';
  }
}

export function normalizeSegments(segments: readonly ContentSegment[]): ContentSegment[] {
  const result: ContentSegment[] = [];
  for (const seg of segments) {
    if (seg.type === 'text') {
      if (!seg.text) continue;
      const last = result[result.length - 1];
      if (last && last.type === 'text') {
        result[result.length - 1] = { type: 'text', text: last.text + seg.text };
      } else {
        result.push({ type: 'text', text: seg.text });
      }
    } else if (seg.type === 'reference' && seg.reference) {
      const ref: CardReference = {
        occurrenceId: normalizeUUID(seg.reference.occurrenceId || newUpperUUID()),
        targetCardId: normalizeUUID(seg.reference.targetCardId),
      };
      if (seg.reference.options && Object.keys(seg.reference.options).length > 0) {
        ref.options = { ...seg.reference.options };
      }
      result.push({
        type: 'reference',
        reference: ref,
      });
    }
  }
  return result;
}

export function getCardLiteralTextRuns(card: Pick<Card, 'segments'>): string[] {
  const runs: string[] = [];
  for (const seg of card.segments) {
    if (seg.type === 'text') runs.push(seg.text);
  }
  return runs;
}

export function getCardReferencedIds(card: Pick<Card, 'segments'>): string[] {
  const ids: string[] = [];
  for (const seg of card.segments) {
    if (seg.type === 'reference') ids.push(seg.reference.targetCardId);
  }
  return ids;
}

export function getEmbeddedReferenceSubtitle(card: Pick<Card, 'title' | 'cardDescription'>): string {
  return card.cardDescription.trim().length === 0 ? card.title : card.cardDescription;
}

const graphemeSegmenter =
  typeof Intl !== 'undefined' && typeof Intl.Segmenter === 'function'
    ? new Intl.Segmenter(undefined, { granularity: 'grapheme' })
    : null;

/**
 * Truncates text to `maxGraphemes` Unicode grapheme clusters with an ellipsis (`…`),
 * matching `UnicodeDisplayLimiter.truncate(_:maxGraphemes:32)` on macOS.
 */
export function truncateGraphemes(text: string, maxGraphemes = 32): string {
  if (maxGraphemes <= 0 || text.length === 0) return '';
  if (graphemeSegmenter) {
    const out: string[] = [];
    let count = 0;
    for (const seg of graphemeSegmenter.segment(text)) {
      if (count >= maxGraphemes) {
        return out.slice(0, Math.max(0, maxGraphemes - 1)).join('') + '…';
      }
      out.push(seg.segment);
      count += 1;
    }
    return text;
  }
  const chars = Array.from(text);
  if (chars.length <= maxGraphemes) return text;
  return chars.slice(0, Math.max(0, maxGraphemes - 1)).join('') + '…';
}

export function compareCardsByTitleAndId(lhs: Pick<Card, 'title' | 'id'>, rhs: Pick<Card, 'title' | 'id'>): number {
  const cmp = lhs.title.localeCompare(rhs.title, undefined, { sensitivity: 'base' });
  if (cmp !== 0) return cmp;
  const caseExact = lhs.title.toLowerCase().localeCompare(rhs.title.toLowerCase());
  if (caseExact !== 0) return caseExact;
  return lhs.id < rhs.id ? -1 : lhs.id > rhs.id ? 1 : 0;
}

export function isCardLocalOverrideEmpty(override: CardLocalOverride | undefined | null): boolean {
  if (!override) return true;
  const dirEmpty = !override.terminalDirectoryOverride || override.terminalDirectoryOverride.trim().length === 0;
  const shellEmpty = !override.terminalShellOverride || override.terminalShellOverride.trim().length === 0;
  const bmEmpty = !override.bookmarksByKey || Object.keys(override.bookmarksByKey).length === 0;
  const lastEmpty = !override.lastPlaceholderValues || Object.keys(override.lastPlaceholderValues).length === 0;
  const recentEmpty = !override.recentPlaceholderValues || Object.keys(override.recentPlaceholderValues).length === 0;
  const pinnedEmpty = !override.pinnedState;
  return dirEmpty && shellEmpty && bmEmpty && lastEmpty && recentEmpty && pinnedEmpty;
}

// MARK: - Factory Defaults & Unknown-Field-Preserving Decoding/Encoding

function extractUnknownFields(
  raw: Record<string, unknown>,
  knownKeys: ReadonlySet<string>
): Record<string, unknown> | undefined {
  let extras: Record<string, unknown> | undefined;
  for (const key of Object.keys(raw)) {
    if (!knownKeys.has(key) && key !== '_unknownFields') {
      if (!extras) extras = {};
      extras[key] = raw[key];
    }
  }
  return extras;
}

function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function decodeStoredRect(raw: unknown, fallback: StoredRect): StoredRect {
  if (!isPlainRecord(raw)) return { ...fallback };
  const x = typeof raw.x === 'number' && Number.isFinite(raw.x) ? raw.x : fallback.x;
  const y = typeof raw.y === 'number' && Number.isFinite(raw.y) ? raw.y : fallback.y;
  const width = typeof raw.width === 'number' && Number.isFinite(raw.width) ? raw.width : fallback.width;
  const height = typeof raw.height === 'number' && Number.isFinite(raw.height) ? raw.height : fallback.height;
  return { x, y, width, height };
}

function decodeOptionalStoredRect(raw: unknown): StoredRect | null {
  if (!isPlainRecord(raw)) return null;
  if (
    typeof raw.x !== 'number' ||
    typeof raw.y !== 'number' ||
    typeof raw.width !== 'number' ||
    typeof raw.height !== 'number'
  ) {
    return null;
  }
  return { x: raw.x, y: raw.y, width: raw.width, height: raw.height };
}

const VALID_CARD_TYPES = new Set<string>(ALL_CARD_TYPES);
const VALID_LABEL_MODES = new Set<string>(['text', 'icon', 'image']);
const VALID_APPEARANCE_PREFS = new Set<string>(['system', 'light', 'dark']);
const VALID_FONT_STYLES = new Set<string>(['system', 'serif', 'rounded', 'monospaced']);
const VALID_SURFACE_EFFECTS = new Set<string>([
  'themeDefault',
  'cleanFlat',
  'clearGlass',
  'frostedGlass',
  'luminousGlass',
  'tactilePaper',
  'industrialMatte',
  'prismGlass',
  'crtPhosphor',
]);
const VALID_TEXT_SCALES = new Set<string>(['standard', 'large', 'extraLarge']);
const VALID_ZONE_TINTS = new Set<string>(['neutral', 'slate', 'blue', 'teal', 'green', 'amber', 'rose', 'violet']);
const VALID_APPEARANCE_SOURCES = new Set<string>(['workspace', 'theme', 'custom']);
const VALID_CARD_FRAME_STYLES = new Set<string>([
  'standard', 'spectralRim', 'cutMetal', 'boundLeaf', 'ticketMark',
  'draftingSheet', 'photoMount', 'keycapBevel', 'decoDouble',
  'steppedShell', 'recessedBay', 'inkedHalftone', 'seaGlass',
]);
const VALID_BORDER_STYLES = new Set<string>(['solid', 'dashed', 'double', 'accentRail', 'none']);
const VALID_SHADOW_STYLES = new Set<string>(['ambient', 'none', 'crispOffset', 'elevated']);
const VALID_MATERIAL_STYLES = new Set<string>([
  'cleanFlat', 'clearGlass', 'frostedGlass', 'luminousGlass',
  'tactilePaper', 'industrialMatte', 'prismGlass', 'crtPhosphor',
]);

const CARD_KNOWN_KEYS = new Set([
  'id', 'profileId', 'cardType', 'title', 'cardDescription', 'segments',
  'labelMode', 'showTitleOnCard', 'symbolName', 'imageAssetId',
  'terminalDirectory', 'terminalCommand', 'terminalShell', 'showMiniTerminalOnCard',
  'browserURL', 'browserExpandedFrame', 'presets', 'typePayload',
  'backgroundColorHex', 'foregroundColorHex', 'darkBackgroundColorHex', 'darkForegroundColorHex', 'colorPresetId',
  'appearance',
  'isDedicatedVisible', 'hasBeenDisplayedOnCanvas', 'frame', 'zIndex',
  'createdAt', 'updatedAt',
]);

const PROFILE_KNOWN_KEYS = new Set([
  'id', 'name', 'createdAt', 'creationOrder', 'masterListFrame', 'masterListScrollOffset', 'appBindings', 'themeSettings',
]);

const ZONE_KNOWN_KEYS = new Set([
  'id', 'profileId', 'title', 'zoneDescription', 'tint', 'surfaceStyle',
  'backgroundColorHex', 'foregroundColorHex', 'darkBackgroundColorHex', 'darkForegroundColorHex', 'colorPresetId',
  'appearance',
  'expandedFrame', 'collapsedFrame', 'isMinimized', 'minimizedCardIds', 'zIndex', 'createdAt', 'updatedAt',
]);

const OVERRIDES_KNOWN_KEYS = new Set([
  'lightAccentHex', 'darkAccentHex', 'lightPanelSurfaceHex', 'darkPanelSurfaceHex',
  'lightBackdropScrimHex', 'darkBackdropScrimHex', 'cardCornerRadius', 'titleFontStyle',
  'cardDefaults', 'zoneDefaults',
]);

const CUSTOM_THEME_KNOWN_KEYS = new Set([
  'id', 'name', 'baseThemeId', 'surfaceEffect', 'backdropBlurStyle',
  'backdropBlurIntensity', 'backdropTintLight', 'backdropTintDark',
  'runningGlowColorHex', 'overrides', 'createdAt', 'updatedAt',
]);

const PORTABLE_SETTINGS_KNOWN_KEYS = new Set([
  'appearancePreference', 'themeId', 'surfaceEffect',
  'backdropTintLight', 'backdropTintDark', 'backdropBlurStyle', 'backdropBlurIntensity',
  'runningGlowColorHex', 'themeOverrides', 'customThemes', 'hasUnsavedThemeEdits',
  'recentCardTypes', 'readingTextScale', 'editorFrame',
  // Legacy Tier-3 fields live in local.json now; exclude from portable unknown passthrough
  'lastSelectedProfileId', 'shortcut', 'launchAtLogin', 'showInDock', 'autoPasteEnabled',
]);

export function createDefaultPortableSettings(): PortableSettings {
  return {
    appearancePreference: 'system',
    themeId: 'lumen',
    surfaceEffect: 'themeDefault',
    backdropTintLight: DEFAULT_BACKDROP_TINT_LIGHT,
    backdropTintDark: DEFAULT_BACKDROP_TINT_DARK,
    backdropBlurStyle: DEFAULT_BACKDROP_BLUR_STYLE,
    backdropBlurIntensity: DEFAULT_BACKDROP_BLUR_INTENSITY,
    runningGlowColorHex: '#4B55C8',
    themeOverrides: {},
    customThemes: [],
    hasUnsavedThemeEdits: false,
    recentCardTypes: [...ALL_CARD_TYPES],
    readingTextScale: 'standard',
    editorFrame: null,
  };
}

export function createDefaultLocalDeviceSettings(lastSelectedProfileId: string | null = null): LocalDeviceSettings {
  return {
    schemaVersion: CURRENT_SCHEMA_VERSION,
    shortcutsByOS: {
      macos: null,
      windows: { accelerator: DEFAULT_WINDOWS_ACCELERATOR },
    },
    launchAtLogin: false,
    showInDockOrTaskbar: false,
    autoPasteEnabled: true,
    defaultTerminalShell: null,
    terminalCtrlCCopiesWhenSelected: true,
    lastSelectedProfileId,
    holdToPeekEnabled: true,
    holdToPeekThresholdMs: 550,
    peekShortcutsByOS: { macos: null, windows: null },
    autoSwitchProfiles: true,
    restorePinsOnLaunch: true,
    customCLIAgents: [],
    hasCompletedOnboarding: false,
    developerMode: false,
    cardLocalOverrides: {},
    drafts: [],
  };
}

export function createDefaultProfileThemeSettings(): ProfileThemeSettings {
  return {
    themeId: 'lumen',
    surfaceEffect: 'themeDefault',
    backdropTintLight: DEFAULT_BACKDROP_TINT_LIGHT,
    backdropTintDark: DEFAULT_BACKDROP_TINT_DARK,
    backdropBlurStyle: DEFAULT_BACKDROP_BLUR_STYLE,
    backdropBlurIntensity: DEFAULT_BACKDROP_BLUR_INTENSITY,
    runningGlowColorHex: '#4B55C8',
    themeOverrides: {},
    hasUnsavedThemeEdits: false,
  };
}

export function profileThemeSettingsFromPortable(settings: PortableSettings): ProfileThemeSettings {
  return {
    themeId: settings.themeId,
    surfaceEffect: settings.surfaceEffect,
    backdropTintLight: clampNumber(settings.backdropTintLight, 0, 0.6),
    backdropTintDark: clampNumber(settings.backdropTintDark, 0, 0.6),
    backdropBlurStyle: settings.backdropBlurStyle,
    backdropBlurIntensity: clampNumber(settings.backdropBlurIntensity, 0, 1),
    runningGlowColorHex: settings.runningGlowColorHex,
    themeOverrides: { ...settings.themeOverrides },
    hasUnsavedThemeEdits: settings.hasUnsavedThemeEdits,
  };
}

export function profileThemeSettingsFromCustomTheme(ct: CustomTheme): ProfileThemeSettings {
  return {
    themeId: ct.id,
    surfaceEffect: ct.surfaceEffect,
    backdropTintLight: clampNumber(ct.backdropTintLight, 0, 0.6),
    backdropTintDark: clampNumber(ct.backdropTintDark, 0, 0.6),
    backdropBlurStyle: ct.backdropBlurStyle,
    backdropBlurIntensity: clampNumber(ct.backdropBlurIntensity, 0, 1),
    runningGlowColorHex: ct.runningGlowColorHex,
    themeOverrides: { ...ct.overrides },
    hasUnsavedThemeEdits: false,
  };
}

export function resolveProfileThemeSettings(
  profile: Profile | null | undefined,
  fallbackSettings: PortableSettings
): ProfileThemeSettings {
  if (profile?.themeSettings) {
    return profile.themeSettings;
  }
  return profileThemeSettingsFromPortable(fallbackSettings);
}

export function decodeProfileThemeSettings(raw: unknown): ProfileThemeSettings | null {
  if (!isPlainRecord(raw)) return null;
  const defaults = createDefaultProfileThemeSettings();
  return {
    themeId: typeof raw.themeId === 'string' && raw.themeId.trim() ? raw.themeId : defaults.themeId,
    surfaceEffect:
      typeof raw.surfaceEffect === 'string' && VALID_SURFACE_EFFECTS.has(raw.surfaceEffect)
        ? (raw.surfaceEffect as SurfaceEffectPreference)
        : defaults.surfaceEffect,
    backdropTintLight:
      typeof raw.backdropTintLight === 'number' && Number.isFinite(raw.backdropTintLight)
        ? clampNumber(raw.backdropTintLight, 0, 0.6)
        : defaults.backdropTintLight,
    backdropTintDark:
      typeof raw.backdropTintDark === 'number' && Number.isFinite(raw.backdropTintDark)
        ? clampNumber(raw.backdropTintDark, 0, 0.6)
        : defaults.backdropTintDark,
    backdropBlurStyle: normalizeBackdropBlurStyle(raw.backdropBlurStyle),
    backdropBlurIntensity:
      typeof raw.backdropBlurIntensity === 'number' && Number.isFinite(raw.backdropBlurIntensity)
        ? clampNumber(raw.backdropBlurIntensity, 0, 1)
        : defaults.backdropBlurIntensity,
    runningGlowColorHex:
      typeof raw.runningGlowColorHex === 'string' && raw.runningGlowColorHex.trim()
        ? raw.runningGlowColorHex
        : defaults.runningGlowColorHex,
    themeOverrides: decodeThemeOverrides(raw.themeOverrides),
    hasUnsavedThemeEdits: typeof raw.hasUnsavedThemeEdits === 'boolean' ? raw.hasUnsavedThemeEdits : false,
  };
}

export function createFirstLaunchSnapshot(now: Date = new Date()): {
  portable: PortableStoreSnapshot;
  local: LocalDeviceSettings;
} {
  const personalId = newUpperUUID();
  const stamp = formatIso8601UtcSeconds(now);
  const personal: Profile = {
    id: personalId,
    name: 'Personal',
    createdAt: stamp,
    creationOrder: 0,
    masterListFrame: { x: 920, y: 48, width: 320, height: 520 },
    masterListScrollOffset: 0,
    appBindings: [],
    themeSettings: createDefaultProfileThemeSettings(),
  };
  return {
    portable: {
      schemaVersion: CURRENT_SCHEMA_VERSION,
      profiles: [personal],
      zones: [],
      cards: [],
      settings: createDefaultPortableSettings(),
    },
    local: createDefaultLocalDeviceSettings(personalId),
  };
}

export function decodeSurfaceModeAppearance(raw: unknown): SurfaceModeAppearance | undefined {
  if (!isPlainRecord(raw)) return undefined;
  const out: SurfaceModeAppearance = {};
  if (typeof raw.backgroundColorHex === 'string') out.backgroundColorHex = raw.backgroundColorHex;
  if (typeof raw.backgroundOpacity === 'number' && Number.isFinite(raw.backgroundOpacity)) {
    out.backgroundOpacity = clampNumber(raw.backgroundOpacity, 0, 1);
  }
  if (typeof raw.foregroundColorHex === 'string') out.foregroundColorHex = raw.foregroundColorHex;
  if (typeof raw.accentColorHex === 'string') out.accentColorHex = raw.accentColorHex;
  if (typeof raw.borderColorHex === 'string') out.borderColorHex = raw.borderColorHex;
  return Object.keys(out).length > 0 ? out : undefined;
}

export function decodeComponentAppearanceSpec(raw: unknown): ComponentAppearanceSpec | null {
  if (!isPlainRecord(raw)) return null;
  const out: ComponentAppearanceSpec = {};
  const light = decodeSurfaceModeAppearance(raw.light);
  if (light) out.light = light;
  const dark = decodeSurfaceModeAppearance(raw.dark);
  if (dark) out.dark = dark;
  if (typeof raw.materialStyle === 'string' && VALID_MATERIAL_STYLES.has(raw.materialStyle)) {
    out.materialStyle = raw.materialStyle as ThemeMaterialStyle;
  }
  if (typeof raw.frameStyle === 'string' && VALID_CARD_FRAME_STYLES.has(raw.frameStyle)) {
    out.frameStyle = raw.frameStyle as CardFrameStyle;
  }
  if (typeof raw.blurStyle === 'string') {
    out.blurStyle = normalizeBackdropBlurStyle(raw.blurStyle);
  }
  if (typeof raw.blurIntensity === 'number' && Number.isFinite(raw.blurIntensity)) {
    out.blurIntensity = clampNumber(raw.blurIntensity, 0, 1);
  }
  if (typeof raw.borderStyle === 'string' && VALID_BORDER_STYLES.has(raw.borderStyle)) {
    out.borderStyle = raw.borderStyle as SurfaceBorderStyle;
  }
  if (typeof raw.borderWidth === 'number' && Number.isFinite(raw.borderWidth)) {
    out.borderWidth = clampNumber(raw.borderWidth, 0, 4);
  }
  if (typeof raw.cornerRadius === 'number' && Number.isFinite(raw.cornerRadius)) {
    out.cornerRadius = clampNumber(raw.cornerRadius, 0, 24);
  }
  if (typeof raw.shadowStyle === 'string' && VALID_SHADOW_STYLES.has(raw.shadowStyle)) {
    out.shadowStyle = raw.shadowStyle as SurfaceShadowStyle;
  }
  if (typeof raw.titleFontStyle === 'string' && VALID_FONT_STYLES.has(raw.titleFontStyle)) {
    out.titleFontStyle = raw.titleFontStyle as ThemeFontStyle;
  }
  if (typeof raw.titleFontFamily === 'string' && raw.titleFontFamily.trim().length > 0) {
    out.titleFontFamily = raw.titleFontFamily;
  }
  if (typeof raw.bodyFontStyle === 'string' && VALID_FONT_STYLES.has(raw.bodyFontStyle)) {
    out.bodyFontStyle = raw.bodyFontStyle as ThemeFontStyle;
  }
  if (typeof raw.bodyFontFamily === 'string' && raw.bodyFontFamily.trim().length > 0) {
    out.bodyFontFamily = raw.bodyFontFamily;
  }
  return Object.keys(out).length > 0 ? out : null;
}

export function decodeElementAppearanceConfig(raw: unknown): ElementAppearanceConfig | null {
  if (!isPlainRecord(raw)) return null;
  if (typeof raw.source !== 'string' || !VALID_APPEARANCE_SOURCES.has(raw.source)) return null;
  const source = raw.source as ElementAppearanceSource;
  const themeId = typeof raw.themeId === 'string' && raw.themeId.trim().length > 0 ? raw.themeId : null;
  const customStyle = decodeComponentAppearanceSpec(raw.customStyle);
  return {
    source,
    ...(themeId ? { themeId } : {}),
    ...(customStyle ? { customStyle } : {}),
  };
}

export function decodeThemeOverrides(raw: unknown): ThemeOverrides {
  if (!isPlainRecord(raw)) return {};
  const result: ThemeOverrides = {};
  if (typeof raw.lightAccentHex === 'string') result.lightAccentHex = raw.lightAccentHex;
  if (typeof raw.darkAccentHex === 'string') result.darkAccentHex = raw.darkAccentHex;
  if (typeof raw.lightPanelSurfaceHex === 'string') result.lightPanelSurfaceHex = raw.lightPanelSurfaceHex;
  if (typeof raw.darkPanelSurfaceHex === 'string') result.darkPanelSurfaceHex = raw.darkPanelSurfaceHex;
  if (typeof raw.lightBackdropScrimHex === 'string') result.lightBackdropScrimHex = raw.lightBackdropScrimHex;
  if (typeof raw.darkBackdropScrimHex === 'string') result.darkBackdropScrimHex = raw.darkBackdropScrimHex;
  if (typeof raw.cardCornerRadius === 'number' && Number.isFinite(raw.cardCornerRadius)) {
    result.cardCornerRadius = raw.cardCornerRadius;
  }
  if (typeof raw.titleFontStyle === 'string' && VALID_FONT_STYLES.has(raw.titleFontStyle)) {
    result.titleFontStyle = raw.titleFontStyle as ThemeFontStyle;
  }
  const cardDefaults = decodeComponentAppearanceSpec(raw.cardDefaults);
  if (cardDefaults) result.cardDefaults = cardDefaults;
  const zoneDefaults = decodeComponentAppearanceSpec(raw.zoneDefaults);
  if (zoneDefaults) result.zoneDefaults = zoneDefaults;
  const extras = extractUnknownFields(raw, OVERRIDES_KNOWN_KEYS);
  if (extras) result._unknownFields = extras;
  return result;
}

export function decodeCustomTheme(raw: unknown): CustomTheme | null {
  if (!isPlainRecord(raw)) return null;
  if (typeof raw.id !== 'string' || typeof raw.name !== 'string') return null;
  const now = new Date();
  const theme: CustomTheme = {
    id: raw.id,
    name: raw.name,
    baseThemeId: typeof raw.baseThemeId === 'string' ? raw.baseThemeId : 'studio',
    surfaceEffect:
      typeof raw.surfaceEffect === 'string' && VALID_SURFACE_EFFECTS.has(raw.surfaceEffect)
        ? (raw.surfaceEffect as SurfaceEffectPreference)
        : 'themeDefault',
    backdropBlurStyle: normalizeBackdropBlurStyle(raw.backdropBlurStyle),
    backdropBlurIntensity: clampNumber(
      typeof raw.backdropBlurIntensity === 'number' ? raw.backdropBlurIntensity : DEFAULT_BACKDROP_BLUR_INTENSITY,
      0,
      1
    ),
    backdropTintLight: clampNumber(
      typeof raw.backdropTintLight === 'number' ? raw.backdropTintLight : DEFAULT_BACKDROP_TINT_LIGHT,
      0,
      0.6
    ),
    backdropTintDark: clampNumber(
      typeof raw.backdropTintDark === 'number' ? raw.backdropTintDark : DEFAULT_BACKDROP_TINT_DARK,
      0,
      0.6
    ),
    runningGlowColorHex:
      typeof raw.runningGlowColorHex === 'string' ? raw.runningGlowColorHex : DEFAULT_RUNNING_GLOW_COLOR_HEX,
    overrides: decodeThemeOverrides(raw.overrides),
    createdAt: normalizeIso8601Timestamp(raw.createdAt, now),
    updatedAt: normalizeIso8601Timestamp(raw.updatedAt, now),
  };
  const extras = extractUnknownFields(raw, CUSTOM_THEME_KNOWN_KEYS);
  if (extras) theme._unknownFields = extras;
  return theme;
}

export function decodePortableSettings(raw: unknown): PortableSettings {
  const defaults = createDefaultPortableSettings();
  if (!isPlainRecord(raw)) return defaults;

  const rawRecents = Array.isArray(raw.recentCardTypes)
    ? raw.recentCardTypes.filter((v): v is CardType => typeof v === 'string' && VALID_CARD_TYPES.has(v))
    : [];

  const customThemes: CustomTheme[] = Array.isArray(raw.customThemes)
    ? raw.customThemes.map(decodeCustomTheme).filter((t): t is CustomTheme => t !== null)
    : [];

  const settings: PortableSettings = {
    appearancePreference:
      typeof raw.appearancePreference === 'string' && VALID_APPEARANCE_PREFS.has(raw.appearancePreference)
        ? (raw.appearancePreference as AppearancePreference)
        : defaults.appearancePreference,
    themeId: typeof raw.themeId === 'string' && raw.themeId.length > 0 ? raw.themeId : defaults.themeId,
    surfaceEffect:
      typeof raw.surfaceEffect === 'string' && VALID_SURFACE_EFFECTS.has(raw.surfaceEffect)
        ? (raw.surfaceEffect as SurfaceEffectPreference)
        : defaults.surfaceEffect,
    backdropTintLight: clampNumber(
      typeof raw.backdropTintLight === 'number' ? raw.backdropTintLight : defaults.backdropTintLight,
      0,
      0.6
    ),
    backdropTintDark: clampNumber(
      typeof raw.backdropTintDark === 'number' ? raw.backdropTintDark : defaults.backdropTintDark,
      0,
      0.6
    ),
    backdropBlurStyle: normalizeBackdropBlurStyle(raw.backdropBlurStyle),
    backdropBlurIntensity: clampNumber(
      typeof raw.backdropBlurIntensity === 'number' ? raw.backdropBlurIntensity : defaults.backdropBlurIntensity,
      0,
      1
    ),
    runningGlowColorHex:
      typeof raw.runningGlowColorHex === 'string' ? raw.runningGlowColorHex : defaults.runningGlowColorHex,
    themeOverrides: decodeThemeOverrides(raw.themeOverrides),
    customThemes,
    hasUnsavedThemeEdits: typeof raw.hasUnsavedThemeEdits === 'boolean' ? raw.hasUnsavedThemeEdits : false,
    recentCardTypes: rawRecents.length > 0 ? rawRecents : [...ALL_CARD_TYPES],
    readingTextScale:
      typeof raw.readingTextScale === 'string' && VALID_TEXT_SCALES.has(raw.readingTextScale)
        ? (raw.readingTextScale as ReadingTextScale)
        : 'standard',
    editorFrame: decodeOptionalStoredRect(raw.editorFrame),
  };

  const extras = extractUnknownFields(raw, PORTABLE_SETTINGS_KNOWN_KEYS);
  if (extras) settings._unknownFields = extras;
  return settings;
}

export function decodeProfile(raw: unknown): Profile | null {
  if (!isPlainRecord(raw)) return null;
  if (!isValidUUID(raw.id) || typeof raw.name !== 'string') return null;
  const now = new Date();
  const decodedThemeSettings = decodeProfileThemeSettings(raw.themeSettings);
  const profile: Profile = {
    id: normalizeUUID(raw.id),
    name: raw.name,
    createdAt: normalizeIso8601Timestamp(raw.createdAt, now),
    creationOrder: typeof raw.creationOrder === 'number' && Number.isFinite(raw.creationOrder) ? raw.creationOrder : 0,
    masterListFrame: decodeStoredRect(raw.masterListFrame, { x: 920, y: 48, width: 320, height: 520 }),
    masterListScrollOffset:
      typeof raw.masterListScrollOffset === 'number' && Number.isFinite(raw.masterListScrollOffset)
        ? raw.masterListScrollOffset
        : 0,
    appBindings: Array.isArray(raw.appBindings) ? (raw.appBindings as AppBindingRule[]) : [],
    ...(decodedThemeSettings ? { themeSettings: decodedThemeSettings } : {}),
  };
  const extras = extractUnknownFields(raw, PROFILE_KNOWN_KEYS);
  if (extras) profile._unknownFields = extras;
  return profile;
}

export function decodeSpatialZone(raw: unknown): SpatialZone | null {
  if (!isPlainRecord(raw)) return null;
  if (!isValidUUID(raw.id) || !isValidUUID(raw.profileId) || typeof raw.title !== 'string') return null;
  const now = new Date();
  const expanded = decodeStoredRect(raw.expandedFrame, { x: 48, y: 48, width: 420, height: 280 });
  const collapsed = decodeStoredRect(raw.collapsedFrame, { x: expanded.x, y: expanded.y, width: 112, height: 112 });
  const zone: SpatialZone = {
    id: normalizeUUID(raw.id),
    profileId: normalizeUUID(raw.profileId),
    title: raw.title,
    zoneDescription: typeof raw.zoneDescription === 'string' ? raw.zoneDescription : '',
    tint: typeof raw.tint === 'string' && VALID_ZONE_TINTS.has(raw.tint) ? (raw.tint as SpatialZoneTint) : 'neutral',
    surfaceStyle: raw.surfaceStyle === 'clean_flat' ? 'clean_flat' : 'frosted_blur',
    backgroundColorHex: typeof raw.backgroundColorHex === 'string' ? raw.backgroundColorHex : null,
    foregroundColorHex: typeof raw.foregroundColorHex === 'string' ? raw.foregroundColorHex : null,
    darkBackgroundColorHex: typeof raw.darkBackgroundColorHex === 'string' ? raw.darkBackgroundColorHex : null,
    darkForegroundColorHex: typeof raw.darkForegroundColorHex === 'string' ? raw.darkForegroundColorHex : null,
    colorPresetId: typeof raw.colorPresetId === 'string' ? raw.colorPresetId : null,
    appearance: decodeElementAppearanceConfig(raw.appearance),
    expandedFrame: expanded,
    collapsedFrame: collapsed,
    isMinimized: typeof raw.isMinimized === 'boolean' ? raw.isMinimized : false,
    minimizedCardIds: Array.isArray(raw.minimizedCardIds)
      ? raw.minimizedCardIds.filter((v): v is string => isValidUUID(v)).map(normalizeUUID)
      : [],
    zIndex: typeof raw.zIndex === 'number' && Number.isFinite(raw.zIndex) ? Math.trunc(raw.zIndex) : 0,
    createdAt: normalizeIso8601Timestamp(raw.createdAt, now),
    updatedAt: normalizeIso8601Timestamp(raw.updatedAt, now),
  };
  const extras = extractUnknownFields(raw, ZONE_KNOWN_KEYS);
  if (extras) zone._unknownFields = extras;
  return zone;
}

export function serializeSpatialZone(zone: SpatialZone): Record<string, unknown> {
  const { _unknownFields, ...known } = zone;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    id: normalizeUUID(zone.id),
    profileId: normalizeUUID(zone.profileId),
    createdAt: normalizeIso8601Timestamp(zone.createdAt),
    updatedAt: normalizeIso8601Timestamp(zone.updatedAt),
  };
}

function decodeSegments(raw: unknown): ContentSegment[] {
  if (!Array.isArray(raw)) return [];
  const parsed: ContentSegment[] = [];
  for (const item of raw) {
    if (!isPlainRecord(item)) continue;
    if (item.type === 'text' && typeof item.text === 'string') {
      parsed.push({ type: 'text', text: item.text });
    } else if (item.type === 'reference' && isPlainRecord(item.reference)) {
      const ref = item.reference;
      if (isValidUUID(ref.targetCardId)) {
        const nextRef: CardReference = {
          occurrenceId: isValidUUID(ref.occurrenceId) ? normalizeUUID(ref.occurrenceId) : newUpperUUID(),
          targetCardId: normalizeUUID(ref.targetCardId),
        };
        if (isPlainRecord(ref.options)) {
          nextRef.options = ref.options as CardReferenceOptions;
        }
        parsed.push({ type: 'reference', reference: nextRef });
      }
    }
  }
  return normalizeSegments(parsed);
}

export function decodeCard(raw: unknown): Card | null {
  if (!isPlainRecord(raw)) return null;
  if (!isValidUUID(raw.id) || !isValidUUID(raw.profileId) || typeof raw.title !== 'string') return null;
  if (!isPlainRecord(raw.frame)) return null;

  const now = new Date();
  const card: Card = {
    id: normalizeUUID(raw.id),
    profileId: normalizeUUID(raw.profileId),
    cardType:
      typeof raw.cardType === 'string' && VALID_CARD_TYPES.has(raw.cardType)
        ? (raw.cardType as CardType)
        : 'snippet',
    title: raw.title,
    cardDescription: typeof raw.cardDescription === 'string' ? raw.cardDescription : '',
    segments: decodeSegments(raw.segments),
    labelMode:
      typeof raw.labelMode === 'string' && VALID_LABEL_MODES.has(raw.labelMode)
        ? (raw.labelMode as LabelMode)
        : 'text',
    showTitleOnCard: typeof raw.showTitleOnCard === 'boolean' ? raw.showTitleOnCard : true,
    symbolName: typeof raw.symbolName === 'string' ? raw.symbolName : null,
    imageAssetId: typeof raw.imageAssetId === 'string' ? raw.imageAssetId : null,
    terminalDirectory: typeof raw.terminalDirectory === 'string' ? raw.terminalDirectory : '',
    terminalCommand: typeof raw.terminalCommand === 'string' ? raw.terminalCommand : '',
    terminalShell: typeof raw.terminalShell === 'string' ? raw.terminalShell : null,
    showMiniTerminalOnCard: typeof raw.showMiniTerminalOnCard === 'boolean' ? raw.showMiniTerminalOnCard : false,
    browserURL: typeof raw.browserURL === 'string' ? raw.browserURL : DEFAULT_BROWSER_URL,
    browserExpandedFrame: decodeOptionalStoredRect(raw.browserExpandedFrame),
    presets: Array.isArray(raw.presets) ? (raw.presets as CardPlaceholderPreset[]) : [],
    typePayload: isPlainRecord(raw.typePayload) && Object.keys(raw.typePayload).length > 0
      ? (raw.typePayload as unknown as CardPayload)
      : null,
    backgroundColorHex: typeof raw.backgroundColorHex === 'string' ? raw.backgroundColorHex : '#F5F2EC',
    foregroundColorHex: typeof raw.foregroundColorHex === 'string' ? raw.foregroundColorHex : '#332F2A',
    darkBackgroundColorHex: typeof raw.darkBackgroundColorHex === 'string' ? raw.darkBackgroundColorHex : null,
    darkForegroundColorHex: typeof raw.darkForegroundColorHex === 'string' ? raw.darkForegroundColorHex : null,
    colorPresetId: typeof raw.colorPresetId === 'string' ? raw.colorPresetId : null,
    appearance: decodeElementAppearanceConfig(raw.appearance),
    isDedicatedVisible: typeof raw.isDedicatedVisible === 'boolean' ? raw.isDedicatedVisible : true,
    hasBeenDisplayedOnCanvas: typeof raw.hasBeenDisplayedOnCanvas === 'boolean' ? raw.hasBeenDisplayedOnCanvas : true,
    frame: decodeStoredRect(raw.frame, { x: 48, y: 48, width: 240, height: 144 }),
    zIndex: typeof raw.zIndex === 'number' && Number.isFinite(raw.zIndex) ? Math.trunc(raw.zIndex) : 0,
    createdAt: normalizeIso8601Timestamp(raw.createdAt, now),
    updatedAt: normalizeIso8601Timestamp(raw.updatedAt, now),
  };

  const extras = extractUnknownFields(raw, CARD_KNOWN_KEYS);
  if (extras) card._unknownFields = extras;
  return card;
}

export function decodeDraft(raw: unknown): CardDraft | null {
  if (!isPlainRecord(raw)) return null;
  if (!isValidUUID(raw.cardId) || !isValidUUID(raw.profileId)) return null;
  return {
    cardId: normalizeUUID(raw.cardId),
    profileId: normalizeUUID(raw.profileId),
    unfinishedTitle: typeof raw.unfinishedTitle === 'string' ? raw.unfinishedTitle : null,
    updatedAt: normalizeIso8601Timestamp(raw.updatedAt),
  };
}

export function decodeLocalDeviceSettings(raw: unknown): LocalDeviceSettings {
  const defaults = createDefaultLocalDeviceSettings();
  if (!isPlainRecord(raw)) return defaults;

  const shortcutsRaw = isPlainRecord(raw.shortcutsByOS) ? raw.shortcutsByOS : {};
  const macosShortcut =
    isPlainRecord(shortcutsRaw.macos) &&
    typeof shortcutsRaw.macos.keyCode === 'number' &&
    typeof shortcutsRaw.macos.carbonModifiers === 'number'
      ? { keyCode: shortcutsRaw.macos.keyCode, carbonModifiers: shortcutsRaw.macos.carbonModifiers }
      : null;
  const winShortcut =
    isPlainRecord(shortcutsRaw.windows) && typeof shortcutsRaw.windows.accelerator === 'string'
      ? { accelerator: shortcutsRaw.windows.accelerator }
      : { accelerator: DEFAULT_WINDOWS_ACCELERATOR };

  const overrides: Record<string, CardLocalOverride> = {};
  if (isPlainRecord(raw.cardLocalOverrides)) {
    for (const [key, val] of Object.entries(raw.cardLocalOverrides)) {
      if (!isValidUUID(key) || !isPlainRecord(val)) continue;
      const entry: CardLocalOverride = {
        terminalDirectoryOverride:
          typeof val.terminalDirectoryOverride === 'string' ? val.terminalDirectoryOverride : null,
        terminalShellOverride:
          typeof val.terminalShellOverride === 'string' ? val.terminalShellOverride : null,
        bookmarksByKey: isPlainRecord(val.bookmarksByKey) ? (val.bookmarksByKey as Record<string, string>) : undefined,
        lastPlaceholderValues: isPlainRecord(val.lastPlaceholderValues)
          ? (val.lastPlaceholderValues as Record<string, string>)
          : undefined,
        recentPlaceholderValues: isPlainRecord(val.recentPlaceholderValues)
          ? (val.recentPlaceholderValues as Record<string, string[]>)
          : undefined,
        pinnedState: isPlainRecord(val.pinnedState) ? (val.pinnedState as unknown as PinnedCardLocalState) : null,
      };
      if (!isCardLocalOverrideEmpty(entry)) {
        overrides[normalizeUUID(key)] = entry;
      }
    }
  }

  const drafts: CardDraft[] = Array.isArray(raw.drafts)
    ? raw.drafts.map(decodeDraft).filter((d): d is CardDraft => d !== null)
    : [];

  const knownLocalKeys = new Set([
    'schemaVersion', 'shortcutsByOS', 'launchAtLogin', 'showInDockOrTaskbar',
    'autoPasteEnabled', 'defaultTerminalShell', 'terminalCtrlCCopiesWhenSelected',
    'lastSelectedProfileId', 'holdToPeekEnabled', 'holdToPeekThresholdMs',
    'peekShortcutsByOS', 'autoSwitchProfiles', 'restorePinsOnLaunch',
    'customCLIAgents', 'hasCompletedOnboarding', 'developerMode', 'cardLocalOverrides', 'drafts',
  ]);

  const result: LocalDeviceSettings = {
    schemaVersion:
      typeof raw.schemaVersion === 'number' && Number.isFinite(raw.schemaVersion)
        ? raw.schemaVersion
        : CURRENT_SCHEMA_VERSION,
    shortcutsByOS: {
      macos: macosShortcut,
      windows: winShortcut,
    },
    launchAtLogin: typeof raw.launchAtLogin === 'boolean' ? raw.launchAtLogin : defaults.launchAtLogin,
    showInDockOrTaskbar:
      typeof raw.showInDockOrTaskbar === 'boolean' ? raw.showInDockOrTaskbar : defaults.showInDockOrTaskbar,
    autoPasteEnabled: typeof raw.autoPasteEnabled === 'boolean' ? raw.autoPasteEnabled : defaults.autoPasteEnabled,
    defaultTerminalShell: typeof raw.defaultTerminalShell === 'string' ? raw.defaultTerminalShell : null,
    terminalCtrlCCopiesWhenSelected:
      typeof raw.terminalCtrlCCopiesWhenSelected === 'boolean'
        ? raw.terminalCtrlCCopiesWhenSelected
        : defaults.terminalCtrlCCopiesWhenSelected,
    lastSelectedProfileId: isValidUUID(raw.lastSelectedProfileId) ? normalizeUUID(raw.lastSelectedProfileId) : null,
    holdToPeekEnabled: typeof raw.holdToPeekEnabled === 'boolean' ? raw.holdToPeekEnabled : true,
    holdToPeekThresholdMs:
      typeof raw.holdToPeekThresholdMs === 'number' && Number.isFinite(raw.holdToPeekThresholdMs)
        ? clampNumber(Math.round(raw.holdToPeekThresholdMs), 350, 1000)
        : 550,
    peekShortcutsByOS: isPlainRecord(raw.peekShortcutsByOS) ? (raw.peekShortcutsByOS as ShortcutsByOS) : { macos: null, windows: null },
    autoSwitchProfiles: typeof raw.autoSwitchProfiles === 'boolean' ? raw.autoSwitchProfiles : true,
    restorePinsOnLaunch: typeof raw.restorePinsOnLaunch === 'boolean' ? raw.restorePinsOnLaunch : true,
    customCLIAgents: Array.isArray(raw.customCLIAgents) ? (raw.customCLIAgents as CustomCLIAgentProfile[]) : [],
    hasCompletedOnboarding: typeof raw.hasCompletedOnboarding === 'boolean' ? raw.hasCompletedOnboarding : false,
    developerMode: typeof raw.developerMode === 'boolean' ? raw.developerMode : false,
    cardLocalOverrides: overrides,
    drafts,
  };
  const extras = extractUnknownFields(raw, knownLocalKeys);
  if (extras) result._unknownFields = extras;
  return result;
}

/**
 * Seeds `LocalDeviceSettings` from a pre-split legacy `store.json` raw JSON object without losing
 * any existing preference (macOS shortcut, launchAtLogin, showInDock, autoPasteEnabled, drafts).
 */
export function seedLocalFromLegacyStoreRaw(rawStore: Record<string, unknown>): LocalDeviceSettings {
  const defaults = createDefaultLocalDeviceSettings();
  const settingsRaw = isPlainRecord(rawStore.settings) ? rawStore.settings : {};

  let macosShortcut: MacOSGlobalShortcut | null = null;
  if (
    isPlainRecord(settingsRaw.shortcut) &&
    typeof settingsRaw.shortcut.keyCode === 'number' &&
    typeof settingsRaw.shortcut.carbonModifiers === 'number'
  ) {
    macosShortcut = {
      keyCode: settingsRaw.shortcut.keyCode,
      carbonModifiers: settingsRaw.shortcut.carbonModifiers,
    };
  }

  const drafts: CardDraft[] = Array.isArray(rawStore.drafts)
    ? rawStore.drafts.map(decodeDraft).filter((d): d is CardDraft => d !== null)
    : [];

  return {
    ...defaults,
    shortcutsByOS: {
      macos: macosShortcut,
      windows: { accelerator: DEFAULT_WINDOWS_ACCELERATOR },
    },
    launchAtLogin: typeof settingsRaw.launchAtLogin === 'boolean' ? settingsRaw.launchAtLogin : false,
    showInDockOrTaskbar: typeof settingsRaw.showInDock === 'boolean' ? settingsRaw.showInDock : false,
    autoPasteEnabled: typeof settingsRaw.autoPasteEnabled === 'boolean' ? settingsRaw.autoPasteEnabled : true,
    lastSelectedProfileId: isValidUUID(settingsRaw.lastSelectedProfileId)
      ? normalizeUUID(settingsRaw.lastSelectedProfileId)
      : null,
    drafts,
  };
}

// MARK: - Canonical Wire Serialization (Preserving Unknown Fields & Whole-Second Timestamps)

export function serializeThemeOverrides(overrides: ThemeOverrides): Record<string, unknown> {
  const { _unknownFields, ...known } = overrides;
  const out: Record<string, unknown> = { ...(_unknownFields ?? {}) };
  for (const [k, v] of Object.entries(known)) {
    if (v !== undefined && v !== null) {
      out[k] = v;
    }
  }
  return out;
}

export function serializeCustomTheme(theme: CustomTheme): Record<string, unknown> {
  const { _unknownFields, overrides, ...known } = theme;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    overrides: serializeThemeOverrides(overrides),
    createdAt: normalizeIso8601Timestamp(theme.createdAt),
    updatedAt: normalizeIso8601Timestamp(theme.updatedAt),
  };
}

export function serializePortableSettings(settings: PortableSettings): Record<string, unknown> {
  const { _unknownFields, themeOverrides, customThemes, ...known } = settings;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    themeOverrides: serializeThemeOverrides(themeOverrides),
    customThemes: customThemes.map(serializeCustomTheme),
  };
}

export function serializeProfile(profile: Profile): Record<string, unknown> {
  const { _unknownFields, themeSettings, ...known } = profile;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    ...(themeSettings
      ? {
          themeSettings: {
            ...themeSettings,
            themeOverrides: serializeThemeOverrides(themeSettings.themeOverrides),
          },
        }
      : {}),
    id: normalizeUUID(profile.id),
    createdAt: normalizeIso8601Timestamp(profile.createdAt),
  };
}

export function serializeCard(card: Card): Record<string, unknown> {
  const { _unknownFields, ...known } = card;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    id: normalizeUUID(card.id),
    profileId: normalizeUUID(card.profileId),
    segments: normalizeSegments(card.segments),
    createdAt: normalizeIso8601Timestamp(card.createdAt),
    updatedAt: normalizeIso8601Timestamp(card.updatedAt),
  };
}

export function serializePortableStoreSnapshot(snapshot: PortableStoreSnapshot): Record<string, unknown> {
  const { _unknownFields, ...known } = snapshot;
  return {
    ...(_unknownFields ?? {}),
    schemaVersion: known.schemaVersion,
    profiles: known.profiles.map(serializeProfile),
    zones: (known.zones ?? []).map(serializeSpatialZone),
    cards: known.cards.map(serializeCard),
    settings: serializePortableSettings(known.settings),
  };
}

export function serializeLocalDeviceSettings(local: LocalDeviceSettings): Record<string, unknown> {
  const { _unknownFields, ...known } = local;
  return {
    ...(_unknownFields ?? {}),
    ...known,
    lastSelectedProfileId: known.lastSelectedProfileId ? normalizeUUID(known.lastSelectedProfileId) : null,
    drafts: known.drafts.map((d) => ({
      cardId: normalizeUUID(d.cardId),
      profileId: normalizeUUID(d.profileId),
      unfinishedTitle: d.unfinishedTitle,
      updatedAt: normalizeIso8601Timestamp(d.updatedAt),
    })),
  };
}

/**
 * Deterministic key-sorted JSON serialization for clean cross-OS diffs and Git readability.
 */
export function stringifySortedJson(value: unknown, pretty = true): string {
  const replacer = (_key: string, val: unknown): unknown => {
    if (val && typeof val === 'object' && !Array.isArray(val)) {
      const sorted: Record<string, unknown> = {};
      for (const k of Object.keys(val as Record<string, unknown>).sort()) {
        sorted[k] = (val as Record<string, unknown>)[k];
      }
      return sorted;
    }
    return val;
  };
  return JSON.stringify(value, replacer, pretty ? 2 : undefined);
}
