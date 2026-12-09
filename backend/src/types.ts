export type EntityType =
  | 'workspace'
  | 'zone'
  | 'card'
  | 'custom_theme'
  | 'preferences'
  | 'revision'
  | 'trash';

export type MutationOperation = 'upsert' | 'delete' | 'pin';

export type CardFieldGroup =
  | 'title'
  | 'cardDescription'
  | 'segments'
  | 'appearance'
  | 'frame'
  | 'terminalConfig'
  | 'browserConfig'
  | 'presets'
  | 'typePayload';

export type RevisionKind =
  | 'auto'
  | 'named'
  | 'pre_restore'
  | 'conflict_backup'
  | 'pre_delete';

export type PushResultStatus =
  | 'applied'
  | 'merged'
  | 'conflict_backup_saved'
  | 'revived';

export type BillingSku = 'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual';
export type PlanTier = 'free' | 'pro' | 'cloud_sync';
export type EntitlementSource = 'none' | 'apple_iap' | 'stripe';
export type EntitlementStatus = 'active' | 'grace_period' | 'lapsed' | 'inactive';
export type BillingInterval = 'monthly' | 'annual';

export const FREE_TIER_LIMITS = {
  maxFreeWorkspaces: 1,
  maxFreeCards: 15
} as const;

export interface StoredRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface CardReferencePayload {
  occurrenceId: string;
  targetCardId: string;
  lastKnownTitle?: string;
  originDeviceName?: string;
}

export type ContentSegment =
  | { type: 'text'; text: string }
  | { type: 'reference'; reference: CardReferencePayload };

export interface SyncMutation {
  mutationId: string;
  entityType: EntityType;
  entityId: string;
  operation: MutationOperation;
  baseRev: number;
  clientTimestamp: string;
  changedFields: string[];
  payload: Record<string, unknown>;
}

export interface PushRequest {
  mutations: SyncMutation[];
}

export interface PushResultItem {
  mutationId: string;
  status: PushResultStatus;
  serverRev: number;
  conflictRevisionId: string | null;
}

export interface PushResponse {
  results: PushResultItem[];
  latestCursor: number;
}

export interface PullChanges {
  workspaces: Record<string, unknown>[];
  zones: Record<string, unknown>[];
  cards: Record<string, unknown>[];
  customThemes: Record<string, unknown>[];
  preferences: Record<string, unknown> | null;
  revisions: Record<string, unknown>[];
  trash: Record<string, unknown>[];
}

export interface PullResponse {
  changes: PullChanges;
  nextCursor: number;
  hasMore: boolean;
}

export interface UserRow {
  id: string;
  email: string;
  email_normalized: string;
  email_verified: boolean;
  display_name: string;
  storage_bytes_used: number | string;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface AuthIdentityRow {
  id: string;
  user_id: string;
  provider: string;
  provider_sub: string;
  email: string | null;
  apple_refresh_token_enc: string | null;
  created_at: Date | string;
}

export interface EntitlementRow {
  user_id: string;
  pro_unlocked_permanently: boolean;
  stripe_pro_payment_intent_id: string | null;
  source: EntitlementSource;
  status: EntitlementStatus;
  billing_interval: BillingInterval | null;
  cancel_at_period_end: boolean;
  stripe_customer_id: string | null;
  stripe_subscription_id: string | null;
  apple_original_transaction_id: string | null;
  apple_pro_original_transaction_id?: string | null;
  current_period_end: Date | string | null;
  cloud_archive_until: Date | string | null;
  updated_at: Date | string;
}

export interface DeviceRow {
  id: string;
  user_id: string;
  device_name: string;
  platform: string;
  edition: string;
  os_version: string;
  app_version: string;
  last_synced_at: Date | string;
  revoked_at: Date | string | null;
  created_at: Date | string;
}

export interface WorkspaceRow {
  id: string;
  owner_user_id: string;
  name: string;
  creation_order: number;
  master_list_frame: StoredRect;
  master_list_scroll_offset: number;
  app_bindings: Record<string, unknown>[];
  theme_settings?: Record<string, unknown> | null;
  extra_fields: Record<string, unknown>;
  server_rev: number | string;
  field_timestamps: Record<string, unknown>;
  deleted_at: Date | string | null;
  deleted_by_device_id: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface ZoneRow {
  id: string;
  workspace_id: string;
  owner_user_id: string;
  title: string;
  zone_description: string;
  tint: string;
  surface_style: string;
  background_color_hex: string | null;
  foreground_color_hex: string | null;
  dark_background_color_hex: string | null;
  dark_foreground_color_hex: string | null;
  color_preset_id: string | null;
  appearance_json?: Record<string, unknown> | null;
  expanded_frame: StoredRect;
  collapsed_frame: StoredRect;
  is_minimized: boolean;
  minimized_card_ids: string[];
  z_index: number;
  extra_fields: Record<string, unknown>;
  server_rev: number | string;
  field_timestamps: Record<string, unknown>;
  deleted_at: Date | string | null;
  deleted_by_device_id: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface CardRow {
  id: string;
  workspace_id: string;
  owner_user_id: string;
  card_type: string;
  title: string;
  card_description: string;
  segments: ContentSegment[];
  label_mode: string;
  show_title_on_card: boolean;
  symbol_name: string | null;
  image_asset_id: string | null;
  terminal_directory: string;
  terminal_command: string;
  terminal_shell: string | null;
  show_mini_terminal: boolean;
  browser_url: string;
  browser_expanded_frame: StoredRect | null;
  background_color_hex: string;
  foreground_color_hex: string;
  dark_background_color_hex?: string | null;
  dark_foreground_color_hex?: string | null;
  color_preset_id: string | null;
  appearance_json?: Record<string, unknown> | null;
  is_dedicated_visible: boolean;
  has_been_displayed: boolean;
  frame: StoredRect;
  z_index: number;
  presets: Record<string, unknown>[];
  type_payload: Record<string, unknown>;
  extra_fields: Record<string, unknown>;
  server_rev: number | string;
  field_timestamps: Record<string, unknown>;
  deleted_at: Date | string | null;
  deleted_by_device_id: string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface CustomThemeRow {
  owner_user_id: string;
  id: string;
  name: string;
  payload: Record<string, unknown>;
  server_rev: number | string;
  field_timestamps: Record<string, unknown>;
  deleted_at: Date | string | null;
  created_at: Date | string;
  updated_at: Date | string;
}

export interface UserPreferencesRow {
  user_id: string;
  ergonomics: Record<string, unknown>;
  active_appearance: Record<string, unknown>;
  shortcuts_by_os: Record<string, unknown>;
  server_rev: number | string;
  field_timestamps: Record<string, unknown>;
  updated_at: Date | string;
}

export interface SyncChangeRow {
  seq: number | string;
  owner_user_id: string;
  entity_type: EntityType;
  entity_id: string;
  server_rev: number | string;
  created_at: Date | string;
}

export interface CardRevisionRow {
  id: string;
  card_id: string;
  workspace_id: string;
  owner_user_id: string;
  actor_user_id: string;
  actor_device_id: string | null;
  actor_device_name: string;
  revision_kind: RevisionKind;
  label: string | null;
  is_pinned: boolean;
  summary: string;
  content_hash: string;
  snapshot: Record<string, unknown>;
  byte_size: number;
  created_at: Date | string;
}

export interface WorkspaceActivityRow {
  id: string;
  workspace_id: string;
  owner_user_id: string;
  actor_device_name: string;
  event_type: string;
  target_card_id: string | null;
  target_title: string;
  created_at: Date | string;
}

export interface AssetRow {
  owner_user_id: string;
  sha256: string;
  byte_size: number;
  mime_type?: string;
  file_ext?: string;
  s3_key: string;
  uploaded_at: Date | string;
}

export interface AuthenticatedContext {
  userId: string;
  provider: string;
  providerSub: string;
  email: string;
  emailVerified: boolean;
  displayName: string;
  authTimeSeconds: number;
  deviceId: string | null;
  deviceName: string;
}

export const SYNC_QUOTAS = {
  MAX_MUTATIONS_PER_PUSH: 100,
  MAX_PULL_LIMIT: 500,
  MAX_STORAGE_BYTES: 2 * 1024 * 1024 * 1024, // 2 GB
  MAX_CARDS: 25_000,
  MAX_PINNED_REVISIONS_PER_CARD: 200,
  MAX_ASSET_BYTES: 25 * 1024 * 1024, // 25 MB (covers both <=5 MB label PNGs & <=25 MB File Board vault files)
  FRESH_AUTH_MAX_AGE_SECONDS: 300, // 5 minutes
  LAPSE_ARCHIVE_DAYS: 90,
  TRASH_RETENTION_DAYS: 30,
  AUTO_REVISION_RETENTION_DAYS: 90,
  APPLIED_MUTATIONS_RETENTION_DAYS: 7,
  STRIPE_EVENTS_RETENTION_DAYS: 90,
  GRACE_PERIOD_DAYS: 7,
  PRESIGN_TTL_SECONDS: 300
} as const;

export function toIsoWholeSecond(input: Date | string | number): string {
  const date = input instanceof Date ? input : new Date(input);
  return date.toISOString().replace(/\.\d{3}Z$/, 'Z');
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isValidUuid(id: string): boolean {
  return UUID_RE.test(id.trim());
}

export function normalizeUuid(id: string): string {
  return id.trim().toUpperCase();
}
