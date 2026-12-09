import type { DbPool, QueryExecutor, QueryResultLike } from '../src/db/pool';
import type {
  AssetRow,
  AuthIdentityRow,
  CardRevisionRow,
  CardRow,
  CustomThemeRow,
  DeviceRow,
  EntitlementRow,
  EntityType,
  PushResultItem,
  SyncChangeRow,
  UserPreferencesRow,
  UserRow,
  WorkspaceActivityRow,
  WorkspaceRow,
  ZoneRow
} from '../src/types';

interface AppliedMutationRow {
  mutation_id: string;
  owner_user_id: string;
  response_json: PushResultItem;
  applied_at: string;
}

interface ProcessedStripeEventRow {
  event_id: string;
  event_type: string;
  processed_at: string;
}

export interface InMemorySchemaState {
  users: UserRow[];
  authIdentities: AuthIdentityRow[];
  entitlements: EntitlementRow[];
  processedStripeEvents: ProcessedStripeEventRow[];
  devices: DeviceRow[];
  workspaces: WorkspaceRow[];
  zones: ZoneRow[];
  cards: CardRow[];
  customThemes: CustomThemeRow[];
  userPreferences: UserPreferencesRow[];
  syncChanges: SyncChangeRow[];
  appliedMutations: AppliedMutationRow[];
  cardRevisions: CardRevisionRow[];
  workspaceActivity: WorkspaceActivityRow[];
  assets: AssetRow[];
  nextSeq: number;
}

function createEmptyState(): InMemorySchemaState {
  return {
    users: [],
    authIdentities: [],
    entitlements: [],
    processedStripeEvents: [],
    devices: [],
    workspaces: [],
    zones: [],
    cards: [],
    customThemes: [],
    userPreferences: [],
    syncChanges: [],
    appliedMutations: [],
    cardRevisions: [],
    workspaceActivity: [],
    assets: [],
    nextSeq: 1
  };
}

function extractQueryTag(sql: string): string {
  const match = /\/\*\s*query:([a-zA-Z0-9_.-]+)\s*\*\//.exec(sql);
  if (!match) {
    throw new Error(`InMemoryDbPool received untagged SQL: ${sql.slice(0, 120)}`);
  }
  return match[1];
}

function toMs(val: Date | string): number {
  return val instanceof Date ? val.getTime() : new Date(val).getTime();
}

function eqId(a: string | null | undefined, b: string | null | undefined): boolean {
  if (!a || !b) return false;
  return a.trim().toUpperCase() === b.trim().toUpperCase();
}

/**
 * Transactional, Postgres-faithful in-memory `DbPool` adapter for Vitest.
 * Enforces foreign-key constraints (`cards.workspace_id -> workspaces.id`), `ON DELETE CASCADE`,
 * `UNIQUE` constraints, and full transaction rollback on errors without requiring Docker.
 */
export class InMemoryDbPool implements DbPool {
  public state: InMemorySchemaState = createEmptyState();

  async close(): Promise<void> {
    // Nothing to release in memory.
  }

  async withTransaction<T>(fn: (tx: QueryExecutor) => Promise<T>): Promise<T> {
    const snapshot = structuredClone(this.state);
    try {
      return await fn(this);
    } catch (error) {
      this.state = snapshot;
      throw error;
    }
  }

  async query<T = Record<string, unknown>>(
    sql: string,
    params: unknown[] = []
  ): Promise<QueryResultLike<T>> {
    const tag = extractQueryTag(sql);
    const rows = this.execute(tag, params);
    return {
      rows: structuredClone(rows) as unknown as T[],
      rowCount: rows.length
    };
  }

  private cascadeDeleteUser(userId: string): UserRow[] {
    const deleted = this.state.users.filter((u) => eqId(u.id, userId));
    this.state.users = this.state.users.filter((u) => !eqId(u.id, userId));
    this.state.authIdentities = this.state.authIdentities.filter((r) => !eqId(r.user_id, userId));
    this.state.entitlements = this.state.entitlements.filter((r) => !eqId(r.user_id, userId));
    this.state.devices = this.state.devices.filter((r) => !eqId(r.user_id, userId));
    this.state.workspaces = this.state.workspaces.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.zones = this.state.zones.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.cards = this.state.cards.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.customThemes = this.state.customThemes.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.userPreferences = this.state.userPreferences.filter((r) => !eqId(r.user_id, userId));
    this.state.syncChanges = this.state.syncChanges.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.appliedMutations = this.state.appliedMutations.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.cardRevisions = this.state.cardRevisions.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.workspaceActivity = this.state.workspaceActivity.filter((r) => !eqId(r.owner_user_id, userId));
    this.state.assets = this.state.assets.filter((r) => !eqId(r.owner_user_id, userId));
    return deleted;
  }

  private cascadeDeleteWorkspace(wsId: string): void {
    this.state.zones = this.state.zones.filter((z) => !eqId(z.workspace_id, wsId));
    this.state.cards = this.state.cards.filter((c) => !eqId(c.workspace_id, wsId));
  }

  private execute(tag: string, p: unknown[]): unknown[] {
    switch (tag) {
      // ── locks ────────────────────────────────────────────────────────────
      case 'locks.userSync':
        return [];

      // ── users ────────────────────────────────────────────────────────────
      case 'users.findById':
        return this.state.users.filter((u) => eqId(u.id, String(p[0])));

      case 'users.findByEmailNormalized':
        return this.state.users.filter((u) => u.email_normalized === String(p[0]));

      case 'users.insert': {
        const emailNorm = String(p[2]);
        if (this.state.users.some((u) => u.email_normalized === emailNorm)) {
          throw new Error(`duplicate key value violates unique constraint "users_email_normalized_key"`);
        }
        const row: UserRow = {
          id: String(p[0]),
          email: String(p[1]),
          email_normalized: emailNorm,
          email_verified: Boolean(p[3]),
          display_name: String(p[4]),
          storage_bytes_used: 0,
          created_at: String(p[5]),
          updated_at: String(p[5])
        };
        this.state.users.push(row);
        return [row];
      }

      case 'users.markEmailVerified': {
        const u = this.state.users.find((x) => eqId(x.id, String(p[0])));
        if (!u) return [];
        u.email_verified = true;
        u.updated_at = String(p[1]);
        return [u];
      }

      case 'users.updateDisplayName': {
        const u = this.state.users.find((x) => eqId(x.id, String(p[0])));
        if (!u) return [];
        u.display_name = String(p[1]);
        u.updated_at = String(p[2]);
        return [u];
      }

      case 'users.incrementStorageBytes': {
        const u = this.state.users.find((x) => eqId(x.id, String(p[0])));
        if (!u) return [];
        u.storage_bytes_used = Math.max(0, Number(u.storage_bytes_used) + Number(p[1]));
        u.updated_at = String(p[2]);
        return [u];
      }

      case 'users.resetStorageBytes': {
        const u = this.state.users.find((x) => eqId(x.id, String(p[0])));
        if (!u) return [];
        u.storage_bytes_used = 0;
        u.updated_at = String(p[1]);
        return [u];
      }

      case 'users.deleteById':
        return this.cascadeDeleteUser(String(p[0]));

      // ── auth_identities ──────────────────────────────────────────────────
      case 'auth_identities.findByProviderSub':
        return this.state.authIdentities.filter(
          (i) => i.provider === String(p[0]) && i.provider_sub === String(p[1])
        );

      case 'auth_identities.listByUser':
        return this.state.authIdentities
          .filter((i) => eqId(i.user_id, String(p[0])))
          .sort((a, b) => toMs(a.created_at) - toMs(b.created_at));

      case 'auth_identities.insert': {
        const provider = String(p[2]);
        const providerSub = String(p[3]);
        if (
          this.state.authIdentities.some(
            (i) => i.provider === provider && i.provider_sub === providerSub
          )
        ) {
          throw new Error('duplicate key value violates unique constraint "auth_identities_provider_provider_sub_key"');
        }
        const row: AuthIdentityRow = {
          id: String(p[0]),
          user_id: String(p[1]),
          provider,
          provider_sub: providerSub,
          email: p[4] === null ? null : String(p[4]),
          apple_refresh_token_enc: p[5] === null ? null : String(p[5]),
          created_at: String(p[6])
        };
        this.state.authIdentities.push(row);
        return [row];
      }

      case 'auth_identities.deleteById': {
        const before = this.state.authIdentities.length;
        this.state.authIdentities = this.state.authIdentities.filter(
          (i) => !(eqId(i.id, String(p[0])) && eqId(i.user_id, String(p[1])))
        );
        return this.state.authIdentities.length < before ? [{ deleted: true }] : [];
      }

      // ── entitlements ─────────────────────────────────────────────────────
      case 'entitlements.findByUserId':
        return this.state.entitlements.filter((e) => eqId(e.user_id, String(p[0])));

      case 'entitlements.findByAppleOriginalTxId':
        return this.state.entitlements.filter(
          (e) =>
            e.apple_original_transaction_id === String(p[0]) ||
            e.apple_pro_original_transaction_id === String(p[0])
        );

      case 'entitlements.findByStripeSubscriptionId':
        return this.state.entitlements.filter((e) => e.stripe_subscription_id === String(p[0]));

      case 'entitlements.findByStripeCustomerId':
        return this.state.entitlements.filter((e) => e.stripe_customer_id === String(p[0]));

      case 'entitlements.findByStripeProPaymentIntentId':
        return this.state.entitlements.filter(
          (e) => e.stripe_pro_payment_intent_id === String(p[0])
        );

      case 'entitlements.insertDefault': {
        const existing = this.state.entitlements.find((e) => eqId(e.user_id, String(p[0])));
        if (existing) return [existing];
        const row: EntitlementRow = {
          user_id: String(p[0]),
          pro_unlocked_permanently: false,
          stripe_pro_payment_intent_id: null,
          source: 'none',
          status: 'inactive',
          billing_interval: null,
          cancel_at_period_end: false,
          stripe_customer_id: null,
          stripe_subscription_id: null,
          apple_original_transaction_id: null,
          current_period_end: null,
          cloud_archive_until: null,
          updated_at: String(p[1])
        };
        this.state.entitlements.push(row);
        return [row];
      }

      case 'entitlements.grantPermanentPro': {
        const userId = String(p[0]);
        const piId = (p[1] as string | null) ?? null;
        const customerId = (p[2] as string | null) ?? null;
        const updatedAt = String(p[3]);
        let row = this.state.entitlements.find((e) => eqId(e.user_id, userId));
        if (!row) {
          row = {
            user_id: userId,
            pro_unlocked_permanently: true,
            stripe_pro_payment_intent_id: piId,
            source: 'stripe',
            status: 'inactive',
            billing_interval: null,
            cancel_at_period_end: false,
            stripe_customer_id: customerId,
            stripe_subscription_id: null,
            apple_original_transaction_id: null,
            current_period_end: null,
            cloud_archive_until: null,
            updated_at: updatedAt
          };
          this.state.entitlements.push(row);
        } else {
          row.pro_unlocked_permanently = true;
          if (piId) row.stripe_pro_payment_intent_id = piId;
          if (customerId) row.stripe_customer_id = customerId;
          if (row.source === 'none') row.source = 'stripe';
          row.updated_at = updatedAt;
        }
        return [row];
      }

      case 'entitlements.revokePermanentPro': {
        const row = this.state.entitlements.find((e) => eqId(e.user_id, String(p[0])));
        if (!row) return [];
        row.pro_unlocked_permanently = false;
        row.updated_at = String(p[1]);
        return [row];
      }

      case 'entitlements.bindStripeCustomer': {
        const userId = String(p[0]);
        const customerId = String(p[1]);
        const updatedAt = String(p[2]);
        let row = this.state.entitlements.find((e) => eqId(e.user_id, userId));
        if (!row) {
          row = {
            user_id: userId,
            pro_unlocked_permanently: false,
            stripe_pro_payment_intent_id: null,
            source: 'none',
            status: 'inactive',
            billing_interval: null,
            cancel_at_period_end: false,
            stripe_customer_id: customerId,
            stripe_subscription_id: null,
            apple_original_transaction_id: null,
            current_period_end: null,
            cloud_archive_until: null,
            updated_at: updatedAt
          };
          this.state.entitlements.push(row);
        } else {
          row.stripe_customer_id = row.stripe_customer_id ?? customerId;
          row.updated_at = updatedAt;
        }
        return [row];
      }

      case 'entitlements.upsertBilling': {
        const userId = String(p[0]);
        const incomingArchive = (p[9] as string | null) ?? null;
        const unlockPro = Boolean(p[11]);
        const paymentIntentId = (p[12] as string | null | undefined) ?? null;
        const revokePermanentPro = Boolean(p[13]);
        const appleProTxId = (p[14] as string | null | undefined) ?? null;
        let row = this.state.entitlements.find((e) => eqId(e.user_id, userId));
        if (!row) {
          row = {
            user_id: userId,
            pro_unlocked_permanently: revokePermanentPro ? false : unlockPro,
            stripe_pro_payment_intent_id: revokePermanentPro ? null : paymentIntentId,
            source: p[1] as EntitlementRow['source'],
            status: p[2] as EntitlementRow['status'],
            billing_interval: (p[3] as EntitlementRow['billing_interval']) ?? null,
            cancel_at_period_end: Boolean(p[4]),
            stripe_customer_id: (p[5] as string | null) ?? null,
            stripe_subscription_id: (p[6] as string | null) ?? null,
            apple_original_transaction_id: (p[7] as string | null) ?? null,
            apple_pro_original_transaction_id: revokePermanentPro ? null : appleProTxId,
            current_period_end: (p[8] as string | null) ?? null,
            cloud_archive_until: incomingArchive,
            updated_at: String(p[10])
          };
          this.state.entitlements.push(row);
        } else {
          row.source = p[1] as EntitlementRow['source'];
          row.status = p[2] as EntitlementRow['status'];
          if (p[3] !== null && p[3] !== undefined) {
            row.billing_interval = p[3] as EntitlementRow['billing_interval'];
          }
          row.cancel_at_period_end = Boolean(p[4]);
          row.pro_unlocked_permanently = revokePermanentPro
            ? false
            : Boolean(row.pro_unlocked_permanently) || unlockPro;
          if (p[5] !== null && p[5] !== undefined) row.stripe_customer_id = String(p[5]);
          if (p[6] !== null && p[6] !== undefined) row.stripe_subscription_id = String(p[6]);
          if (p[7] !== null && p[7] !== undefined) {
            row.apple_original_transaction_id = String(p[7]);
          }
          if (revokePermanentPro) {
            row.stripe_pro_payment_intent_id = null;
            row.apple_pro_original_transaction_id = null;
          } else {
            if (paymentIntentId !== null) row.stripe_pro_payment_intent_id = paymentIntentId;
            if (appleProTxId !== null) row.apple_pro_original_transaction_id = appleProTxId;
          }
          row.current_period_end = (p[8] as string | null) ?? null;
          if (incomingArchive) {
            if (!row.cloud_archive_until || toMs(incomingArchive) > toMs(row.cloud_archive_until)) {
              row.cloud_archive_until = incomingArchive;
            }
          }
          row.updated_at = String(p[10]);
        }
        return [row];
      }

      case 'processed_stripe_events.insertIfNew': {
        const eventId = String(p[0]);
        if (this.state.processedStripeEvents.some((e) => e.event_id === eventId)) {
          return [];
        }
        const row: ProcessedStripeEventRow = {
          event_id: eventId,
          event_type: String(p[1]),
          processed_at: String(p[2])
        };
        this.state.processedStripeEvents.push(row);
        return [{ event_id: eventId }];
      }

      // ── devices ──────────────────────────────────────────────────────────
      case 'devices.findById':
        return this.state.devices.filter((d) => eqId(d.id, String(p[0])));

      case 'devices.findByIdAndUser':
        return this.state.devices.filter(
          (d) => eqId(d.id, String(p[0])) && eqId(d.user_id, String(p[1]))
        );

      case 'devices.upsert': {
        const id = String(p[0]);
        let d = this.state.devices.find((x) => eqId(x.id, id));
        if (!d) {
          d = {
            id,
            user_id: String(p[1]),
            device_name: String(p[2]),
            platform: String(p[3]),
            edition: String(p[4]),
            os_version: String(p[5]),
            app_version: String(p[6]),
            last_synced_at: String(p[7]),
            revoked_at: null,
            created_at: String(p[7])
          };
          this.state.devices.push(d);
        } else {
          d.user_id = String(p[1]);
          d.device_name = String(p[2]);
          d.platform = String(p[3]);
          d.edition = String(p[4]);
          d.os_version = String(p[5]);
          d.app_version = String(p[6]);
          d.last_synced_at = String(p[7]);
          d.revoked_at = null;
        }
        return [d];
      }

      case 'devices.listActiveByUser':
        return this.state.devices
          .filter((d) => eqId(d.user_id, String(p[0])) && d.revoked_at === null)
          .sort((a, b) => toMs(b.last_synced_at) - toMs(a.last_synced_at));

      case 'devices.rename': {
        const d = this.state.devices.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.user_id, String(p[1])) && x.revoked_at === null
        );
        if (!d) return [];
        d.device_name = String(p[2]);
        return [d];
      }

      case 'devices.revokeOne': {
        const d = this.state.devices.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.user_id, String(p[1])) && x.revoked_at === null
        );
        if (!d) return [];
        d.revoked_at = String(p[2]);
        return [d];
      }

      case 'devices.revokeOthers': {
        const keepId = p[1] ? String(p[1]) : null;
        const revoked: DeviceRow[] = [];
        for (const d of this.state.devices) {
          if (
            eqId(d.user_id, String(p[0])) &&
            d.revoked_at === null &&
            (!keepId || !eqId(d.id, keepId))
          ) {
            d.revoked_at = String(p[2]);
            revoked.push(d);
          }
        }
        return revoked;
      }

      case 'devices.touchLastSynced': {
        const d = this.state.devices.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.user_id, String(p[1])) && x.revoked_at === null
        );
        if (d) d.last_synced_at = String(p[2]);
        return d ? [d] : [];
      }

      // ── workspaces ───────────────────────────────────────────────────────
      case 'workspaces.findByIdAndOwner':
        return this.state.workspaces.filter(
          (w) => eqId(w.id, String(p[0])) && eqId(w.owner_user_id, String(p[1]))
        );

      case 'workspaces.findByOwnerAndIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        return this.state.workspaces.filter(
          (w) => eqId(w.owner_user_id, String(p[0])) && ids.includes(w.id.toUpperCase())
        );
      }

      case 'workspaces.countLiveByOwner': {
        const count = this.state.workspaces.filter(
          (w) => eqId(w.owner_user_id, String(p[0])) && w.deleted_at === null
        ).length;
        return [{ count }];
      }

      case 'workspaces.listLiveByOwner':
        return this.state.workspaces
          .filter((w) => eqId(w.owner_user_id, String(p[0])) && w.deleted_at === null)
          .sort((a, b) => a.creation_order - b.creation_order);

      case 'workspaces.listDeletedByOwner':
        return this.state.workspaces
          .filter((w) => eqId(w.owner_user_id, String(p[0])) && w.deleted_at !== null)
          .sort((a, b) => toMs(b.deleted_at!) - toMs(a.deleted_at!));

      case 'workspaces.insert': {
        const row: WorkspaceRow = {
          id: String(p[0]),
          owner_user_id: String(p[1]),
          name: String(p[2]),
          creation_order: Number(p[3]),
          master_list_frame: p[4] as WorkspaceRow['master_list_frame'],
          master_list_scroll_offset: Number(p[5]),
          app_bindings: (typeof p[6] === 'string' ? JSON.parse(p[6]) : p[6]) ?? [],
          theme_settings:
            p[7] == null ? null : ((typeof p[7] === 'string' ? JSON.parse(p[7]) : p[7]) as Record<string, unknown>),
          extra_fields: (p[8] as Record<string, unknown>) ?? {},
          server_rev: 1,
          field_timestamps: (p[9] as Record<string, unknown>) ?? {},
          deleted_at: null,
          deleted_by_device_id: null,
          created_at: String(p[10]),
          updated_at: String(p[11])
        };
        this.state.workspaces.push(row);
        return [row];
      }

      case 'workspaces.update': {
        const w = this.state.workspaces.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!w) return [];
        w.name = String(p[2]);
        w.creation_order = Number(p[3]);
        w.master_list_frame = p[4] as WorkspaceRow['master_list_frame'];
        w.master_list_scroll_offset = Number(p[5]);
        w.app_bindings = (typeof p[6] === 'string' ? JSON.parse(p[6]) : p[6]) ?? [];
        w.theme_settings =
          p[7] == null ? null : ((typeof p[7] === 'string' ? JSON.parse(p[7]) : p[7]) as Record<string, unknown>);
        w.extra_fields = (p[8] as Record<string, unknown>) ?? {};
        w.server_rev = Number(p[9]);
        w.field_timestamps = (p[10] as Record<string, unknown>) ?? {};
        w.deleted_at = null;
        w.deleted_by_device_id = null;
        w.updated_at = String(p[11]);
        return [w];
      }

      case 'workspaces.softDelete': {
        const w = this.state.workspaces.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!w) return [];
        w.deleted_at = String(p[2]);
        w.deleted_by_device_id = p[3] ? String(p[3]) : null;
        w.server_rev = Number(p[4]);
        w.updated_at = String(p[2]);
        return [w];
      }

      case 'workspaces.revive': {
        const w = this.state.workspaces.find(
          (x) =>
            eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1])) && x.deleted_at !== null
        );
        if (!w) return [];
        w.deleted_at = null;
        w.deleted_by_device_id = null;
        w.server_rev = Number(w.server_rev) + 1;
        w.updated_at = String(p[2]);
        return [w];
      }

      case 'workspaces.restoreFromTrash': {
        const w = this.state.workspaces.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!w) return [];
        w.name = String(p[2]);
        w.deleted_at = null;
        w.deleted_by_device_id = null;
        w.server_rev = Number(p[3]);
        w.updated_at = String(p[4]);
        return [w];
      }

      case 'workspaces.hardDeleteById': {
        const match = this.state.workspaces.filter(
          (w) =>
            eqId(w.id, String(p[0])) &&
            eqId(w.owner_user_id, String(p[1])) &&
            w.deleted_at !== null
        );
        for (const w of match) this.cascadeDeleteWorkspace(w.id);
        this.state.workspaces = this.state.workspaces.filter((w) => !match.includes(w));
        return match;
      }

      case 'workspaces.hardDeleteAllDeletedByOwner': {
        const match = this.state.workspaces.filter(
          (w) => eqId(w.owner_user_id, String(p[0])) && w.deleted_at !== null
        );
        for (const w of match) this.cascadeDeleteWorkspace(w.id);
        this.state.workspaces = this.state.workspaces.filter((w) => !match.includes(w));
        return match;
      }

      // ── zones ────────────────────────────────────────────────────────────
      case 'zones.findByIdAndOwner':
        return this.state.zones.filter(
          (z) => eqId(z.id, String(p[0])) && eqId(z.owner_user_id, String(p[1]))
        );

      case 'zones.findByOwnerAndIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        return this.state.zones.filter(
          (z) => eqId(z.owner_user_id, String(p[0])) && ids.includes(z.id.toUpperCase())
        );
      }

      case 'zones.listLiveByOwner':
        return this.state.zones.filter(
          (z) => eqId(z.owner_user_id, String(p[0])) && z.deleted_at === null
        );

      case 'zones.listDeletedByOwner':
        return this.state.zones
          .filter((z) => eqId(z.owner_user_id, String(p[0])) && z.deleted_at !== null)
          .sort((a, b) => toMs(b.deleted_at!) - toMs(a.deleted_at!));

      case 'zones.insert': {
        const wsId = String(p[1]);
        const parentWorkspace = this.state.workspaces.find((w) => eqId(w.id, wsId));
        if (!parentWorkspace) {
          throw new Error(`insert on table "zones" violates foreign key constraint "zones_workspace_id_fkey"`);
        }
        const row: ZoneRow = {
          id: String(p[0]),
          workspace_id: wsId,
          owner_user_id: String(p[2]),
          title: String(p[3]),
          zone_description: String(p[4] ?? ''),
          tint: String(p[5]),
          surface_style: String(p[6] || 'frosted_blur'),
          background_color_hex: p[7] == null ? null : String(p[7]),
          foreground_color_hex: p[8] == null ? null : String(p[8]),
          dark_background_color_hex: p[9] == null ? null : String(p[9]),
          dark_foreground_color_hex: p[10] == null ? null : String(p[10]),
          color_preset_id: p[11] == null ? null : String(p[11]),
          appearance_json:
            p[21] === undefined || p[21] === null ? null : (p[21] as Record<string, unknown>),
          expanded_frame: p[12] as ZoneRow['expanded_frame'],
          collapsed_frame: p[13] as ZoneRow['collapsed_frame'],
          is_minimized: Boolean(p[14]),
          minimized_card_ids: (typeof p[15] === 'string' ? JSON.parse(p[15]) : p[15]) ?? [],
          z_index: Number(p[16]),
          extra_fields: (p[17] as Record<string, unknown>) ?? {},
          server_rev: 1,
          field_timestamps: (p[18] as Record<string, unknown>) ?? {},
          deleted_at: null,
          deleted_by_device_id: null,
          created_at: String(p[19]),
          updated_at: String(p[20])
        };
        this.state.zones.push(row);
        return [row];
      }

      case 'zones.update': {
        const z = this.state.zones.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!z) return [];
        z.title = String(p[2]);
        z.zone_description = String(p[3] ?? '');
        z.tint = String(p[4]);
        z.surface_style = String(p[5] || 'frosted_blur');
        z.background_color_hex = p[6] == null ? null : String(p[6]);
        z.foreground_color_hex = p[7] == null ? null : String(p[7]);
        z.dark_background_color_hex = p[8] == null ? null : String(p[8]);
        z.dark_foreground_color_hex = p[9] == null ? null : String(p[9]);
        z.color_preset_id = p[10] == null ? null : String(p[10]);
        z.expanded_frame = p[11] as ZoneRow['expanded_frame'];
        z.collapsed_frame = p[12] as ZoneRow['collapsed_frame'];
        z.is_minimized = Boolean(p[13]);
        z.minimized_card_ids = (typeof p[14] === 'string' ? JSON.parse(p[14]) : p[14]) ?? [];
        z.z_index = Number(p[15]);
        z.extra_fields = (p[16] as Record<string, unknown>) ?? {};
        z.server_rev = Number(p[17]);
        z.field_timestamps = (p[18] as Record<string, unknown>) ?? {};
        z.deleted_at = null;
        z.deleted_by_device_id = null;
        z.updated_at = String(p[19]);
        if (p.length > 20) {
          z.appearance_json = p[20] === null ? null : (p[20] as Record<string, unknown>);
        }
        return [z];
      }

      case 'zones.softDelete': {
        const z = this.state.zones.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!z) return [];
        z.deleted_at = String(p[2]);
        z.deleted_by_device_id = p[3] ? String(p[3]) : null;
        z.server_rev = Number(p[4]);
        z.updated_at = String(p[2]);
        return [z];
      }

      case 'zones.softDeleteByWorkspace': {
        const updated: ZoneRow[] = [];
        for (const z of this.state.zones) {
          if (
            eqId(z.workspace_id, String(p[0])) &&
            eqId(z.owner_user_id, String(p[1])) &&
            z.deleted_at === null
          ) {
            z.deleted_at = String(p[2]);
            z.deleted_by_device_id = p[3] ? String(p[3]) : null;
            z.server_rev = Number(z.server_rev) + 1;
            z.updated_at = String(p[2]);
            updated.push(z);
          }
        }
        return updated;
      }

      case 'zones.restoreByWorkspace': {
        const minDeletedAtMs = p[3] ? toMs(String(p[3])) : Number.NEGATIVE_INFINITY;
        const restored: ZoneRow[] = [];
        for (const z of this.state.zones) {
          if (
            eqId(z.workspace_id, String(p[0])) &&
            eqId(z.owner_user_id, String(p[1])) &&
            z.deleted_at !== null &&
            toMs(z.deleted_at) >= minDeletedAtMs
          ) {
            z.deleted_at = null;
            z.deleted_by_device_id = null;
            z.server_rev = Number(z.server_rev) + 1;
            z.updated_at = String(p[2]);
            restored.push(z);
          }
        }
        return restored;
      }

      case 'zones.hardDeleteByWorkspaceId': {
        const match = this.state.zones.filter(
          (z) => eqId(z.workspace_id, String(p[0])) && eqId(z.owner_user_id, String(p[1]))
        );
        this.state.zones = this.state.zones.filter((z) => !match.includes(z));
        return match;
      }

      case 'zones.hardDeleteAllDeletedByOwner': {
        const match = this.state.zones.filter(
          (z) => eqId(z.owner_user_id, String(p[0])) && z.deleted_at !== null
        );
        this.state.zones = this.state.zones.filter((z) => !match.includes(z));
        return match;
      }

      // ── cards ────────────────────────────────────────────────────────────
      case 'cards.findByIdAndOwner':
        return this.state.cards.filter(
          (c) => eqId(c.id, String(p[0])) && eqId(c.owner_user_id, String(p[1]))
        );

      case 'cards.findByOwnerAndIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        return this.state.cards.filter(
          (c) => eqId(c.owner_user_id, String(p[0])) && ids.includes(c.id.toUpperCase())
        );
      }

      case 'cards.countLiveByOwner': {
        const count = this.state.cards.filter(
          (c) => eqId(c.owner_user_id, String(p[0])) && c.deleted_at === null
        ).length;
        return [{ count }];
      }

      case 'cards.listLiveByOwner':
        return this.state.cards.filter(
          (c) => eqId(c.owner_user_id, String(p[0])) && c.deleted_at === null
        );

      case 'cards.listDeletedByOwner':
        return this.state.cards
          .filter((c) => eqId(c.owner_user_id, String(p[0])) && c.deleted_at !== null)
          .sort((a, b) => toMs(b.deleted_at!) - toMs(a.deleted_at!));

      case 'cards.insert': {
        const wsId = String(p[1]);
        // Real Postgres foreign-key constraint enforcement!
        const parentWorkspace = this.state.workspaces.find((w) => eqId(w.id, wsId));
        if (!parentWorkspace) {
          throw new Error(
            `insert or update on table "cards" violates foreign key constraint "cards_workspace_id_fkey" (workspace ${wsId} missing)`
          );
        }
        const row: CardRow = {
          id: String(p[0]),
          workspace_id: wsId,
          owner_user_id: String(p[2]),
          card_type: String(p[3]),
          title: String(p[4]),
          card_description: String(p[5]),
          segments: (typeof p[6] === 'string' ? JSON.parse(p[6]) : p[6]) as CardRow['segments'],
          label_mode: String(p[7]),
          show_title_on_card: Boolean(p[8]),
          symbol_name: p[9] === null ? null : String(p[9]),
          image_asset_id: p[10] === null ? null : String(p[10]),
          terminal_directory: String(p[11]),
          terminal_command: String(p[12]),
          terminal_shell: p[13] === null ? null : String(p[13]),
          show_mini_terminal: Boolean(p[14]),
          browser_url: String(p[15]),
          browser_expanded_frame: p[16] as CardRow['browser_expanded_frame'],
          background_color_hex: String(p[17]),
          foreground_color_hex: String(p[18]),
          dark_background_color_hex: p[30] === undefined || p[30] === null ? null : String(p[30]),
          dark_foreground_color_hex: p[31] === undefined || p[31] === null ? null : String(p[31]),
          color_preset_id: p[19] === null ? null : String(p[19]),
          appearance_json:
            p[32] === undefined || p[32] === null ? null : (p[32] as Record<string, unknown>),
          is_dedicated_visible: Boolean(p[20]),
          has_been_displayed: Boolean(p[21]),
          frame: p[22] as CardRow['frame'],
          z_index: Number(p[23]),
          presets: (typeof p[24] === 'string' ? JSON.parse(p[24]) : p[24]) ?? [],
          type_payload: (p[25] as Record<string, unknown>) ?? {},
          extra_fields: (p[26] as Record<string, unknown>) ?? {},
          server_rev: 1,
          field_timestamps: (p[27] as Record<string, unknown>) ?? {},
          deleted_at: null,
          deleted_by_device_id: null,
          created_at: String(p[28]),
          updated_at: String(p[29])
        };
        this.state.cards.push(row);
        return [row];
      }

      case 'cards.update': {
        const c = this.state.cards.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!c) return [];
        c.title = String(p[2]);
        c.card_description = String(p[3]);
        c.segments = (typeof p[4] === 'string' ? JSON.parse(p[4]) : p[4]) as CardRow['segments'];
        c.label_mode = String(p[5]);
        c.show_title_on_card = Boolean(p[6]);
        c.symbol_name = p[7] === null ? null : String(p[7]);
        c.image_asset_id = p[8] === null ? null : String(p[8]);
        c.terminal_directory = String(p[9]);
        c.terminal_command = String(p[10]);
        c.terminal_shell = p[11] === null ? null : String(p[11]);
        c.show_mini_terminal = Boolean(p[12]);
        c.browser_url = String(p[13]);
        c.browser_expanded_frame = p[14] as CardRow['browser_expanded_frame'];
        c.background_color_hex = String(p[15]);
        c.foreground_color_hex = String(p[16]);
        c.color_preset_id = p[17] === null ? null : String(p[17]);
        c.is_dedicated_visible = Boolean(p[18]);
        c.has_been_displayed = Boolean(p[19]);
        c.frame = p[20] as CardRow['frame'];
        c.z_index = Number(p[21]);
        c.presets = (typeof p[22] === 'string' ? JSON.parse(p[22]) : p[22]) ?? [];
        c.type_payload = (p[23] as Record<string, unknown>) ?? {};
        c.extra_fields = (p[24] as Record<string, unknown>) ?? {};
        c.server_rev = Number(p[25]);
        c.field_timestamps = (p[26] as Record<string, unknown>) ?? {};
        c.deleted_at = null;
        c.deleted_by_device_id = null;
        c.updated_at = String(p[27]);
        if (typeof p[28] === 'string' && p[28]) {
          c.workspace_id = String(p[28]);
        }
        if (p.length > 29) {
          c.dark_background_color_hex = p[29] === null ? null : String(p[29]);
        }
        if (p.length > 30) {
          c.dark_foreground_color_hex = p[30] === null ? null : String(p[30]);
        }
        if (p.length > 31) {
          c.appearance_json = p[31] === null ? null : (p[31] as Record<string, unknown>);
        }
        return [c];
      }

      case 'cards.softDelete': {
        const c = this.state.cards.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!c) return [];
        c.deleted_at = String(p[2]);
        c.deleted_by_device_id = p[3] ? String(p[3]) : null;
        c.server_rev = Number(p[4]);
        c.updated_at = String(p[2]);
        return [c];
      }

      case 'cards.softDeleteByWorkspace': {
        const updated: CardRow[] = [];
        for (const c of this.state.cards) {
          if (
            eqId(c.workspace_id, String(p[0])) &&
            eqId(c.owner_user_id, String(p[1])) &&
            c.deleted_at === null
          ) {
            c.deleted_at = String(p[2]);
            c.deleted_by_device_id = p[3] ? String(p[3]) : null;
            c.server_rev = Number(c.server_rev) + 1;
            c.updated_at = String(p[2]);
            updated.push(c);
          }
        }
        return updated;
      }

      case 'cards.restoreFromTrash': {
        const c = this.state.cards.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!c) return [];
        c.workspace_id = String(p[2]);
        c.deleted_at = null;
        c.deleted_by_device_id = null;
        c.server_rev = Number(p[3]);
        c.updated_at = String(p[4]);
        return [c];
      }

      case 'cards.restoreByWorkspace': {
        const minDeletedAtMs = p[3] ? toMs(String(p[3])) : Number.NEGATIVE_INFINITY;
        const restored: CardRow[] = [];
        for (const c of this.state.cards) {
          if (
            eqId(c.workspace_id, String(p[0])) &&
            eqId(c.owner_user_id, String(p[1])) &&
            c.deleted_at !== null &&
            toMs(c.deleted_at) >= minDeletedAtMs
          ) {
            c.deleted_at = null;
            c.deleted_by_device_id = null;
            c.server_rev = Number(c.server_rev) + 1;
            c.updated_at = String(p[2]);
            restored.push(c);
          }
        }
        return restored;
      }

      case 'cards.hardDeleteById': {
        const match = this.state.cards.filter(
          (c) =>
            eqId(c.id, String(p[0])) &&
            eqId(c.owner_user_id, String(p[1])) &&
            c.deleted_at !== null
        );
        this.state.cards = this.state.cards.filter((c) => !match.includes(c));
        return match;
      }

      case 'cards.hardDeleteByWorkspaceId': {
        const match = this.state.cards.filter(
          (c) => eqId(c.workspace_id, String(p[0])) && eqId(c.owner_user_id, String(p[1]))
        );
        this.state.cards = this.state.cards.filter((c) => !match.includes(c));
        return match;
      }

      case 'cards.hardDeleteAllDeletedByOwner': {
        const match = this.state.cards.filter(
          (c) => eqId(c.owner_user_id, String(p[0])) && c.deleted_at !== null
        );
        this.state.cards = this.state.cards.filter((c) => !match.includes(c));
        return match;
      }

      // ── custom_themes ────────────────────────────────────────────────────
      case 'custom_themes.findByOwnerAndId':
        return this.state.customThemes.filter(
          (t) => eqId(t.owner_user_id, String(p[0])) && t.id === String(p[1])
        );

      case 'custom_themes.findByOwnerAndIds': {
        const ids = p[1] as string[];
        return this.state.customThemes.filter(
          (t) => eqId(t.owner_user_id, String(p[0])) && ids.includes(t.id)
        );
      }

      case 'custom_themes.listLiveByOwner':
        return this.state.customThemes.filter(
          (t) => eqId(t.owner_user_id, String(p[0])) && t.deleted_at === null
        );

      case 'custom_themes.insert': {
        const row: CustomThemeRow = {
          owner_user_id: String(p[0]),
          id: String(p[1]),
          name: String(p[2]),
          payload: (p[3] as Record<string, unknown>) ?? {},
          server_rev: 1,
          field_timestamps: (p[4] as Record<string, unknown>) ?? {},
          deleted_at: null,
          created_at: String(p[5]),
          updated_at: String(p[5])
        };
        this.state.customThemes.push(row);
        return [row];
      }

      case 'custom_themes.update': {
        const t = this.state.customThemes.find(
          (x) => eqId(x.owner_user_id, String(p[0])) && x.id === String(p[1])
        );
        if (!t) return [];
        t.name = String(p[2]);
        t.payload = (p[3] as Record<string, unknown>) ?? {};
        t.server_rev = Number(p[4]);
        t.field_timestamps = (p[5] as Record<string, unknown>) ?? {};
        t.deleted_at = null;
        t.updated_at = String(p[6]);
        return [t];
      }

      case 'custom_themes.softDelete': {
        const t = this.state.customThemes.find(
          (x) => eqId(x.owner_user_id, String(p[0])) && x.id === String(p[1])
        );
        if (!t) return [];
        t.deleted_at = String(p[2]);
        t.server_rev = Number(p[3]);
        t.updated_at = String(p[2]);
        return [t];
      }

      // ── user_preferences ─────────────────────────────────────────────────
      case 'user_preferences.findByUserId':
        return this.state.userPreferences.filter((r) => eqId(r.user_id, String(p[0])));

      case 'user_preferences.upsert': {
        const userId = String(p[0]);
        let row = this.state.userPreferences.find((r) => eqId(r.user_id, userId));
        if (!row) {
          row = {
            user_id: userId,
            ergonomics: (p[1] as Record<string, unknown>) ?? {},
            active_appearance: (p[2] as Record<string, unknown>) ?? {},
            shortcuts_by_os: (p[3] as Record<string, unknown>) ?? {},
            server_rev: Number(p[4]),
            field_timestamps: (p[5] as Record<string, unknown>) ?? {},
            updated_at: String(p[6])
          };
          this.state.userPreferences.push(row);
        } else {
          row.ergonomics = (p[1] as Record<string, unknown>) ?? {};
          row.active_appearance = (p[2] as Record<string, unknown>) ?? {};
          row.shortcuts_by_os = (p[3] as Record<string, unknown>) ?? {};
          row.server_rev = Number(p[4]);
          row.field_timestamps = (p[5] as Record<string, unknown>) ?? {};
          row.updated_at = String(p[6]);
        }
        return [row];
      }

      // ── sync_changes ─────────────────────────────────────────────────────
      case 'sync_changes.insert': {
        const seq = this.state.nextSeq++;
        const row: SyncChangeRow = {
          seq,
          owner_user_id: String(p[0]),
          entity_type: p[1] as EntityType,
          entity_id: String(p[2]),
          server_rev: Number(p[3]),
          created_at: String(p[4])
        };
        this.state.syncChanges.push(row);
        return [{ seq }];
      }

      case 'sync_changes.latestCursor': {
        const ownerSeqs = this.state.syncChanges
          .filter((s) => eqId(s.owner_user_id, String(p[0])))
          .map((s) => Number(s.seq));
        return [{ max_seq: ownerSeqs.length > 0 ? Math.max(...ownerSeqs) : 0 }];
      }

      case 'sync_changes.listAfterCursor': {
        const ownerId = String(p[0]);
        const cursor = Number(p[1]);
        const limit = Number(p[2]);
        return this.state.syncChanges
          .filter((s) => eqId(s.owner_user_id, ownerId) && Number(s.seq) > cursor)
          .sort((a, b) => Number(a.seq) - Number(b.seq))
          .slice(0, limit);
      }

      // ── applied_mutations ────────────────────────────────────────────────
      case 'applied_mutations.findById':
        return this.state.appliedMutations.filter(
          (m) => eqId(m.mutation_id, String(p[0])) && eqId(m.owner_user_id, String(p[1]))
        );

      case 'applied_mutations.findByIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        return this.state.appliedMutations.filter(
          (m) => eqId(m.owner_user_id, String(p[0])) && ids.includes(m.mutation_id.toUpperCase())
        );
      }

      case 'applied_mutations.insert': {
        const id = String(p[0]);
        if (!this.state.appliedMutations.some((m) => eqId(m.mutation_id, id))) {
          this.state.appliedMutations.push({
            mutation_id: id,
            owner_user_id: String(p[1]),
            response_json: p[2] as PushResultItem,
            applied_at: String(p[3])
          });
        }
        return [];
      }

      // ── card_revisions ───────────────────────────────────────────────────
      case 'card_revisions.insert': {
        const revId = String(p[0]);
        if (this.state.cardRevisions.some((r) => eqId(r.id, revId))) {
          return [];
        }
        const row: CardRevisionRow = {
          id: revId,
          card_id: String(p[1]),
          workspace_id: String(p[2]),
          owner_user_id: String(p[3]),
          actor_user_id: String(p[4]),
          actor_device_id: p[5] === null ? null : String(p[5]),
          actor_device_name: String(p[6]),
          revision_kind: p[7] as CardRevisionRow['revision_kind'],
          label: p[8] === null ? null : String(p[8]),
          is_pinned: Boolean(p[9]),
          summary: String(p[10]),
          content_hash: String(p[11]),
          snapshot: (p[12] as Record<string, unknown>) ?? {},
          byte_size: Number(p[13]),
          created_at: String(p[14])
        };
        this.state.cardRevisions.push(row);
        return [row];
      }

      case 'card_revisions.findByIdAndOwner':
        return this.state.cardRevisions.filter(
          (r) => eqId(r.id, String(p[0])) && eqId(r.owner_user_id, String(p[1]))
        );

      case 'card_revisions.findByOwnerAndIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        return this.state.cardRevisions.filter(
          (r) => eqId(r.owner_user_id, String(p[0])) && ids.includes(r.id.toUpperCase())
        );
      }

      case 'card_revisions.countPinnedByCard': {
        const count = this.state.cardRevisions.filter(
          (r) =>
            eqId(r.owner_user_id, String(p[0])) &&
            eqId(r.card_id, String(p[1])) &&
            r.is_pinned
        ).length;
        return [{ count }];
      }

      case 'card_revisions.findLatestByCard':
        return this.state.cardRevisions
          .filter((r) => eqId(r.owner_user_id, String(p[0])) && eqId(r.card_id, String(p[1])))
          .sort((a, b) => toMs(b.created_at) - toMs(a.created_at))
          .slice(0, 1);

      case 'card_revisions.listByCard': {
        const pinnedOnly = Boolean(p[2]);
        const limit = Number(p[3]);
        const offset = Number(p[4]);
        return this.state.cardRevisions
          .filter(
            (r) =>
              eqId(r.owner_user_id, String(p[0])) &&
              eqId(r.card_id, String(p[1])) &&
              (!pinnedOnly || r.is_pinned)
          )
          .sort((a, b) => toMs(b.created_at) - toMs(a.created_at))
          .slice(offset, offset + limit);
      }

      case 'card_revisions.updateInPlace': {
        const r = this.state.cardRevisions.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!r) return [];
        r.summary = String(p[2]);
        r.content_hash = String(p[3]);
        r.snapshot = (p[4] as Record<string, unknown>) ?? {};
        r.byte_size = Number(p[5]);
        r.created_at = String(p[6]);
        return [r];
      }

      case 'card_revisions.updateMeta': {
        const r = this.state.cardRevisions.find(
          (x) => eqId(x.id, String(p[0])) && eqId(x.owner_user_id, String(p[1]))
        );
        if (!r) return [];
        r.is_pinned = Boolean(p[2]);
        r.label = p[3] === null ? null : String(p[3]);
        return [r];
      }

      case 'card_revisions.deleteByCardId': {
        const match = this.state.cardRevisions.filter(
          (r) => eqId(r.owner_user_id, String(p[0])) && eqId(r.card_id, String(p[1]))
        );
        const total = match.reduce((sum, r) => sum + r.byte_size, 0);
        this.state.cardRevisions = this.state.cardRevisions.filter((r) => !match.includes(r));
        return [{ total_bytes: total }];
      }

      case 'card_revisions.deleteByCardIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        const match = this.state.cardRevisions.filter(
          (r) => eqId(r.owner_user_id, String(p[0])) && ids.includes(r.card_id.toUpperCase())
        );
        const total = match.reduce((sum, r) => sum + r.byte_size, 0);
        this.state.cardRevisions = this.state.cardRevisions.filter((r) => !match.includes(r));
        return [{ total_bytes: total }];
      }

      case 'card_revisions.deleteByWorkspaceId': {
        const match = this.state.cardRevisions.filter(
          (r) => eqId(r.owner_user_id, String(p[0])) && eqId(r.workspace_id, String(p[1]))
        );
        const total = match.reduce((sum, r) => sum + r.byte_size, 0);
        this.state.cardRevisions = this.state.cardRevisions.filter((r) => !match.includes(r));
        return [{ total_bytes: total }];
      }

      case 'card_revisions.deleteByWorkspaceIds': {
        const ids = (p[1] as string[]).map((id) => id.toUpperCase());
        const match = this.state.cardRevisions.filter(
          (r) => eqId(r.owner_user_id, String(p[0])) && ids.includes(r.workspace_id.toUpperCase())
        );
        const total = match.reduce((sum, r) => sum + r.byte_size, 0);
        this.state.cardRevisions = this.state.cardRevisions.filter((r) => !match.includes(r));
        return [{ total_bytes: total }];
      }

      // ── workspace_activity ───────────────────────────────────────────────
      case 'workspace_activity.insert': {
        const row: WorkspaceActivityRow = {
          id: String(p[0]),
          workspace_id: String(p[1]),
          owner_user_id: String(p[2]),
          actor_device_name: String(p[3]),
          event_type: String(p[4]),
          target_card_id: p[5] === null ? null : String(p[5]),
          target_title: String(p[6]),
          created_at: String(p[7])
        };
        this.state.workspaceActivity.push(row);
        return [row];
      }

      case 'workspace_activity.listByWorkspace':
        return this.state.workspaceActivity
          .filter(
            (e) => eqId(e.owner_user_id, String(p[0])) && eqId(e.workspace_id, String(p[1]))
          )
          .sort((a, b) => toMs(b.created_at) - toMs(a.created_at))
          .slice(0, Number(p[2]));

      // ── assets ───────────────────────────────────────────────────────────
      case 'assets.findByOwnerAndHashes': {
        const hashes = (p[1] as string[]).map((h) => h.trim().toLowerCase());
        return this.state.assets.filter(
          (a) => eqId(a.owner_user_id, String(p[0])) && hashes.includes(a.sha256.trim().toLowerCase())
        );
      }

      case 'assets.insert': {
        const ownerId = String(p[0]);
        const sha = String(p[1]).trim().toLowerCase();
        if (
          !this.state.assets.some(
            (a) => eqId(a.owner_user_id, ownerId) && a.sha256.trim().toLowerCase() === sha
          )
        ) {
          const byteSize = Number(p[2]);
          const hasMimeCols = p.length >= 7;
          this.state.assets.push({
            owner_user_id: ownerId,
            sha256: sha,
            byte_size: byteSize,
            mime_type: hasMimeCols ? String(p[3]) : 'image/png',
            file_ext: hasMimeCols ? String(p[4]) : 'png',
            s3_key: hasMimeCols ? String(p[5]) : String(p[3]),
            uploaded_at: hasMimeCols ? String(p[6]) : String(p[4])
          });
          return [{ byte_size: byteSize }];
        }
        return [];
      }

      case 'assets.deleteOne': {
        const ownerId = String(p[0]);
        const sha = String(p[1]).trim().toLowerCase();
        this.state.assets = this.state.assets.filter(
          (a) => !(eqId(a.owner_user_id, ownerId) && a.sha256.trim().toLowerCase() === sha)
        );
        return [];
      }

      case 'assets.deleteByOwnerAndHashes': {
        const ownerId = String(p[0]);
        const hashes = new Set((p[1] as string[]).map((h) => h.trim().toLowerCase()));
        this.state.assets = this.state.assets.filter(
          (a) => !(eqId(a.owner_user_id, ownerId) && hashes.has(a.sha256.trim().toLowerCase()))
        );
        return [];
      }

      // ── nightly cleanup ──────────────────────────────────────────────────
      case 'cleanup.pruneAutoRevisions': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.cardRevisions.filter(
          (r) => !r.is_pinned && toMs(r.created_at) < cutoff
        );
        this.state.cardRevisions = this.state.cardRevisions.filter((r) => !toDelete.includes(r));
        return toDelete.map((r) => ({
          id: r.id,
          owner_user_id: r.owner_user_id,
          byte_size: r.byte_size
        }));
      }

      case 'cleanup.purgeExpiredTrashCards': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.cards.filter(
          (c) => c.deleted_at !== null && toMs(c.deleted_at) < cutoff
        );
        this.state.cards = this.state.cards.filter((c) => !toDelete.includes(c));
        return toDelete;
      }

      case 'cleanup.purgeCardsOfExpiredWorkspaces': {
        const cutoff = toMs(String(p[0]));
        const expiredWsIds = new Set(
          this.state.workspaces
            .filter((w) => w.deleted_at !== null && toMs(w.deleted_at) < cutoff)
            .map((w) => w.id.toUpperCase())
        );
        const toDelete = this.state.cards.filter((c) => expiredWsIds.has(c.workspace_id.toUpperCase()));
        this.state.cards = this.state.cards.filter((c) => !toDelete.includes(c));
        return toDelete;
      }

      case 'cleanup.purgeExpiredTrashZones': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.zones.filter(
          (z) => z.deleted_at !== null && toMs(z.deleted_at) < cutoff
        );
        this.state.zones = this.state.zones.filter((z) => !toDelete.includes(z));
        return toDelete;
      }

      case 'cleanup.purgeExpiredTrashWorkspaces': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.workspaces.filter(
          (w) => w.deleted_at !== null && toMs(w.deleted_at) < cutoff
        );
        for (const w of toDelete) this.cascadeDeleteWorkspace(w.id);
        this.state.workspaces = this.state.workspaces.filter((w) => !toDelete.includes(w));
        return toDelete;
      }

      case 'cleanup.findExpiredLapseArchiveUsers': {
        const nowMs = toMs(String(p[0]));
        return this.state.entitlements
          .filter(
            (e) =>
              e.cloud_archive_until !== null &&
              toMs(e.cloud_archive_until) < nowMs &&
              (e.status === 'lapsed' ||
                ((e.status === 'active' || e.status === 'grace_period') &&
                  e.current_period_end !== null &&
                  toMs(e.current_period_end) < nowMs))
          )
          .map((e) => ({ user_id: e.user_id }));
      }

      case 'cleanup.purgeUserCloudData': {
        const uid = String(p[0]);
        const ownedWs = this.state.workspaces.filter((w) => eqId(w.owner_user_id, uid));
        for (const w of ownedWs) this.cascadeDeleteWorkspace(w.id);
        this.state.workspaces = this.state.workspaces.filter((w) => !eqId(w.owner_user_id, uid));
        return [];
      }

      case 'cleanup.purgeUserThemes':
        this.state.customThemes = this.state.customThemes.filter(
          (t) => !eqId(t.owner_user_id, String(p[0]))
        );
        return [];

      case 'cleanup.purgeUserPreferences':
        this.state.userPreferences = this.state.userPreferences.filter(
          (u) => !eqId(u.user_id, String(p[0]))
        );
        return [];

      case 'cleanup.purgeUserRevisions':
        this.state.cardRevisions = this.state.cardRevisions.filter(
          (r) => !eqId(r.owner_user_id, String(p[0]))
        );
        return [];

      case 'cleanup.purgeUserActivity':
        this.state.workspaceActivity = this.state.workspaceActivity.filter(
          (a) => !eqId(a.owner_user_id, String(p[0]))
        );
        return [];

      case 'cleanup.purgeUserSyncChanges':
        this.state.syncChanges = this.state.syncChanges.filter(
          (s) => !eqId(s.owner_user_id, String(p[0]))
        );
        return [];

      case 'cleanup.markArchivePurged': {
        const e = this.state.entitlements.find((x) => eqId(x.user_id, String(p[0])));
        if (e) {
          e.status = 'inactive';
          e.cloud_archive_until = null;
          e.updated_at = String(p[1]);
        }
        return [];
      }

      case 'cleanup.pruneAppliedMutations': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.appliedMutations.filter((m) => toMs(m.applied_at) < cutoff);
        this.state.appliedMutations = this.state.appliedMutations.filter(
          (m) => !toDelete.includes(m)
        );
        return toDelete.map((m) => ({ mutation_id: m.mutation_id }));
      }

      case 'cleanup.pruneProcessedStripeEvents': {
        const cutoff = toMs(String(p[0]));
        const toDelete = this.state.processedStripeEvents.filter(
          (e) => toMs(e.processed_at) < cutoff
        );
        this.state.processedStripeEvents = this.state.processedStripeEvents.filter(
          (e) => !toDelete.includes(e)
        );
        return toDelete.map((e) => ({ event_id: e.event_id }));
      }

      case 'cleanup.findOrphanAssets': {
        const graceCutoffMs = p[0] ? toMs(String(p[0])) : Number.POSITIVE_INFINITY;
        return this.state.assets.filter((a) => {
          if (toMs(a.uploaded_at) >= graceCutoffMs) return false;
          const sha = a.sha256.trim().toLowerCase();
          const usedByCard = this.state.cards.some((c) => {
            if (!eqId(c.owner_user_id, a.owner_user_id)) return false;
            if (c.image_asset_id?.trim().toLowerCase() === sha) return true;
            if (c.card_type === 'file_board' && Array.isArray(c.type_payload?.items)) {
              return (c.type_payload.items as Array<Record<string, unknown>>).some((item) => {
                const rawHash =
                  typeof item?.assetSha256 === 'string'
                    ? item.assetSha256
                    : typeof item?.vaultAssetHash === 'string'
                      ? item.vaultAssetHash
                      : '';
                return rawHash.trim().toLowerCase() === sha;
              });
            }
            return false;
          });
          if (usedByCard) return false;
          const usedByRev = this.state.cardRevisions.some((r) => {
            if (!eqId(r.owner_user_id, a.owner_user_id)) return false;
            const snapAsset = r.snapshot?.imageAssetId;
            if (typeof snapAsset === 'string' && snapAsset.trim().toLowerCase() === sha) return true;
            const tp = r.snapshot?.typePayload as Record<string, unknown> | undefined;
            if (tp && Array.isArray(tp.items)) {
              return (tp.items as Array<Record<string, unknown>>).some((item) => {
                const rawHash =
                  typeof item?.assetSha256 === 'string'
                    ? item.assetSha256
                    : typeof item?.vaultAssetHash === 'string'
                      ? item.vaultAssetHash
                      : '';
                return rawHash.trim().toLowerCase() === sha;
              });
            }
            return false;
          });
          return !usedByRev;
        });
      }

      default:
        throw new Error(`Unhandled InMemoryDbPool query tag: ${tag}`);
    }
  }
}
