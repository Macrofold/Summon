# Technical Design: Cloud Hosting (Cloudflare + Neon), Public-Site Checkout & Open-Core Billing

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | `BIL01`–`BIL05` implemented and automated-verified across `backend/`, `web/`, `windows/`, and macOS (`Summon` App Store + `Summon Direct`), with `EXP-BILLING-WORKER-BUNDLE` and `EXP-BILLING-WEBHOOK-IDEMPOTENCY` passing; human cloud/tax provisioning and live edge experiments (`BIL06`) remain open. | 2026-12-03 |

## Maintained records

- **Canonical Feature Specs:** [Distribution & Billing Index](../features/distribution/README.md) · [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md) · [Billing, Public Checkout, Stripe Tax & Customer Portal](../features/distribution/billing-checkout-and-portal.md) · [Accounts & Authentication](../features/sync/accounts-and-authentication.md) · [Personal Cloud Sync](../features/sync/personal-cloud-sync.md)
- **Research & Tax / Fee Analysis:** [Cloud Hosting & Stripe Tax Strategy](../research/cloud-hosting-and-stripe-tax-strategy.md) · [Market, Licensing & Launch Strategy](../research/market-licensing-and-launch-strategy.md)
- **Implementation & TODOs:** [Personal Cloud Sync & Billing Tracker](../maintainers/personal-cloud-sync.md) (`BIL01`–`BIL06`) · [Open-Source & Expansion Tracker](../maintainers/open-source-and-v2-expansion.md) (`EXP11`)
- **Revisitable Policies:** [`RP05` (Neon Serverless Postgres Scale-to-Zero)](../maintainers/revisitable-policies.md#rp05--neon-serverless-postgresql-scale-to-zero-vs-always-on-compute--hyperdrive) · [`RP06` (Stripe Tax NY-First vs. EU OSS / MoR)](../maintainers/revisitable-policies.md#rp06--stripe-tax-ny-first--threshold-monitoring-vs-eu-oss--uk-vat--merchant-of-record)
- **Companion Architecture Owners:** [Personal Cloud Sync & SQLite Design](personal-cloud-sync-design.md) · [Wave 1: Shared Schema & World/Engine Registry](composable-foundation-and-wave1-design.md) · [Wave 3: Workbench Cards, Zones & OSS](workbench-cards-and-wave3-design.md)

---

## 1. Architectural Principles, World vs. Engine Boundaries & Domain Map

### 1.1 Anti-Bloat & Modularity Rules
1. **Zero production users today — update canonical schemas directly, zero legacy shims:** Update `backend/migrations/001_initial_schema.sql`, `SummonSQLiteStore.swift`, `windows/src/main/sync/sqliteStore.ts`, and `shared/sync-contract/` **directly in place** (removing unused 14-day `trial_*` columns and `'trial'` enum cases rather than layering `002_...sql` migrations or dual request formats).
2. **Strict World vs. Engine Separation & DRY Shared Contract:**
   - **Shared Contract (`shared/sync-contract/`):** Defines the single source of truth for `BillingSku` (`'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual'`), `ResolvedEntitlement`, `FREE_TIER_LIMITS = { maxWorkspaces: 1, maxCards: 15 }`, and golden capacity test vectors (`plan-capacity-vectors.json`) consumed across `backend/`, `web/`, `windows/`, and `SummonTests`.
   - **World Layer (Pure Value Types & Synchronous `O(1)` Policy — Zero I/O, Zero Network, Zero UI):** `EntitlementState` and `PlanCapacityPolicy` (`Summon/Models/SyncModels.swift` & `windows/src/shared/planCapacityPolicy.ts`) evaluate workspace/card creation, Trash restore, `.summon.json` import, and empty-starter-workspace replacement as pure value functions over `O(1)` counts (`< 1 µs`, zero main-thread disk/network calls, zero `@Observable` card re-renders).
   - **Engine Layer (Side Effects, Keychain, SQLite, Edge HTTP, Deep Links):** `SyncCoordinator`, `AppDelegate` (`Summon/App/SummonApp.swift`), `windows/src/main/index.ts`, and Cloudflare Workers (`backend/src/worker.ts`) own Auth0 PKCE, `/v1/me` hydration, `summon://billing/refresh`, browser launch, and off-main-actor SQLite persistence—pushing updated `EntitlementState` values into `CanvasStore` / `WorkspaceController`.
3. **Preserve Every `< 150 ms` Summon, `40 ms` Fade & Zero-Telemetry Invariant:**
   - Overlay summoning (`⌃Space` / `Ctrl+Space`) **never** triggers `/v1/me` or billing network calls for `Summon Free` or `$29` `Summon Pro` users. Automatic focus-triggered `/v1/me` checks run **only** when `hasPendingCheckoutInBrowser == true` (set when opening a checkout URL) or while `Settings → Account` is visibly open.

### 1.2 Production Stack & Domain Map (`getsummon.app`)

All domains live under one Cloudflare DNS zone (`getsummon.app`) with automatic Universal SSL/TLS and `$0/mo` idle fixed cost:

| Subdomain / Service | Hosted Platform | Role & Codebase Owner | Monthly Cost (`0 → 1,000` Paid Users) |
| --- | --- | --- | --- |
| **`https://getsummon.app`** (`www` 301 → apex) | **Cloudflare Pages** | Static public marketing site & installer links. Zero Stripe keys, zero Auth0 SDK, zero API calls; Buy buttons link to `account.getsummon.app/billing?checkout=<sku>`. | `$0/mo` |
| **`https://account.getsummon.app`** | **Cloudflare Pages** | React + Vite Account & Billing SPA (`web/`). Preserves `?checkout=<sku>` across Auth0 PKCE login, guards against duplicate purchases, launches Stripe Checkout / isolated Billing Portal, fetches `$29` receipts, and triggers `summon://billing/refresh`. | `$0/mo` |
| **`https://api.getsummon.app`** | **Cloudflare Workers + Cron Triggers** | Edge TypeScript API (`backend/src/worker.ts` wrapping `createApiRouter` in `backend/src/http/router.ts`) + daily `04:00 UTC` Cron Trigger running `runNightlyCleanup`. | `$0/mo` Free (`100k req/day`) → `$5/mo` Workers Paid |
| **`https://auth.getsummon.app`** | **Auth0 Free Tier** (Custom Domain) | OAuth 2.0 + OIDC PKCE Universal Login (`Email + Password`, `Continue with Google`, `Sign in with Apple`). | `$0/mo` up to `25,000` MAUs |
| **PostgreSQL Database** | **Neon Serverless PostgreSQL** (`aws-us-east-1`) | Managed PostgreSQL 17 (`@neondatabase/serverless` WebSocket/HTTP pooler, scale-to-zero [`RP05`](../maintainers/revisitable-policies.md#rp05--neon-serverless-postgresql-scale-to-zero-vs-always-on-compute--hyperdrive)), running `backend/migrations/001_initial_schema.sql`. | `$0/mo` Free (`0.5 GB`, `100 CU-hrs/mo`) → `~$5–$15/mo` |
| **Object Storage** | **Cloudflare R2** (`summon-sync-assets-prod`) | Private S3-compatible bucket storing `users/<USER_ID>/assets/<sha256>.<ext>` via 5-minute presigned `PUT`/`GET` URLs (`aws4fetch`) with **`$0` egress fees**. | `$0/mo` Free (`10 GB`) → `$0.015/GB-mo`, `$0` egress |
| **`no-reply@getsummon.app`** + **`support@` / `billing@`** | **Resend** (outbound) + **Cloudflare Email Routing** (inbound) | Resend sends Auth0 verification/reset SMTP mail and `DELETE /v1/account` confirmations; Cloudflare Email Routing forwards `support@` & `billing@` to `mike@macrofold.ai`. | `$0/mo` (`3,000` emails/mo free) |
| **Payments & Tax** | **Stripe Billing + Checkout + Tax** (`Macrofold` `acct_1UCmoZ7SewKYT3PX`) | Hosted Checkout (`$29` one-time `Summon Pro`; `$3.99/mo` or `$36/yr` `Summon Cloud Sync`), exclusive automatic tax ([`RP06`](../maintainers/revisitable-policies.md#rp06--stripe-tax-ny-first--threshold-monitoring-vs-eu-oss--uk-vat--merchant-of-record)), isolated `Summon Billing Portal`, and 10-event signed webhooks. | Pay-as-you-go (`$0/mo` fixed) |

```text
┌──────────────────────────────┐   ┌──────────────────────────────┐   ┌──────────────────────────────┐
│ Public Site (getsummon.app)  │   │ Desktop Apps (macOS/Windows) │   │ Account SPA (web/)           │
│ • Cloudflare Pages (static)  │   │ • Summon Free: 1 ws / 15 crd │   │ • account.getsummon.app      │
│ • Buy buttons link to:       │   │ • 100% local features free   │   │ • Preserves ?checkout=<sku>  │
│   account.getsummon.app/     │   │ • Pure PlanCapacityPolicy    │   │   across Auth0 PKCE login    │
│   billing?checkout=<sku>     │   │ • summon://billing/refresh   │   │ • Launches Stripe Checkout   │
└──────────────┬───────────────┘   └──────────────┬───────────────┘   └──────────────┬───────────────┘
               │                                  │                                  │
               └──────────────────────────────────┼──────────────────────────────────┘
                                                  ▼
                    Auth0 Universal Login (auth.getsummon.app — Google / Apple / Email)
                                                  │
                                                  ▼
┌────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ Cloudflare Workers Edge API (api.getsummon.app — backend/src/worker.ts + Daily 04:00 UTC Cron)    │
│   • Dependency-injected createApiRouter() & pure Vitest-verified handlers                          │
│   • POST /v1/billing/stripe/checkout, /portal, GET /pro-receipt, POST /webhooks/stripe (10 events) │
│   • /v1/me, /v1/sync/push, /v1/sync/pull, /v1/assets/*, /v1/revisions/*, /v1/trash/*, /v1/account  │
├─────────────────────────────────┬──────────────────────────────────┬───────────────────────────────┤
│ Neon Serverless PostgreSQL      │ Cloudflare R2 Object Storage     │ Stripe + Resend + Auth0 M2M   │
│ • Request-scoped NeonDbPool     │ • Presigned PUT/GET (aws4fetch)  │ • Stripe Fetch + SubtleCrypto │
│ • 001_initial_schema.sql        │ • Native Worker R2Bucket binding │ • Resend HTTP email delivery  │
│   (processed_stripe_events)     │   for server get / list / delete │ • Web Crypto AES-256-GCM      │
└─────────────────────────────────┴──────────────────────────────────┴───────────────────────────────┘
```

---

## 2. Cloud Backend Runtime & Edge Adapters (`backend/` — `BIL01`)

### 2.1 Adapter Replacements Behind `createApiRouter(deps)`

`backend/src/http/router.ts` (`createApiRouter`) and all route handlers in `backend/src/sync/` and `backend/src/account/` remain intact; replace only the runtime entrypoint and 5 cloud adapters while deleting `backend/infra/`, `backend/src/lambda.ts`, `backend/cdk.json`, `backend/cdk.context.json`, `backend/tsconfig.infra.json`, and all `@aws-sdk/*` + `aws-cdk*` dependencies:

1. **Worker Entrypoint (`backend/src/worker.ts`):**
   - Exports `{ async fetch(request: Request, env: WorkerEnv, ctx: ExecutionContext): Promise<Response>, async scheduled(_ctrl: ScheduledController, env: WorkerEnv, ctx: ExecutionContext): Promise<void> }`.
   - Caches **stateless** dependencies at module scope (`verifyJwt` JWKS verifier, `ProductionStripeGateway`, `R2ObjectStorageService`, `ProductionAuth0ManagementService`, `ResendEmailNotificationService`).
   - Reads raw request bytes via `await request.text()` so `POST /v1/billing/webhooks/stripe` receives exact unmutated UTF-8 payload bytes for HMAC verification.
2. **Request-Scoped `NeonDbPool` (`backend/src/db/pool.ts` — Prevents Cross-Request Worker Socket Errors):**
   - Cloudflare Workers forbid sharing open WebSocket/TCP connections across separate `fetch()` invocations (`Cannot perform I/O on behalf of a different request`).
   - Instantiate `new NeonDbPool(env.DATABASE_URL)` **per `fetch()` / `scheduled()` invocation** and always register `ctx.waitUntil(db.close())` in a `finally` block:
     ```ts
     import { Pool, neon } from '@neondatabase/serverless';

     export class NeonDbPool implements DbPool {
       private readonly sqlHttp: ReturnType<typeof neon>;
       private wsPool: Pool | null = null;
       constructor(private readonly connectionString: string) {
         this.sqlHttp = neon(connectionString, { fullResults: true });
       }
       async query<T = Record<string, unknown>>(sql: string, params: unknown[] = []): Promise<QueryResultLike<T>> {
         const res = await this.sqlHttp(sql, params);
         return { rows: res.rows as T[], rowCount: res.rowCount ?? res.rows.length };
       }
       async withTransaction<T>(fn: (tx: QueryExecutor) => Promise<T>): Promise<T> {
         this.wsPool ??= new Pool({ connectionString: this.connectionString, max: 1 });
         const client = await this.wsPool.connect();
         try {
           await client.query('BEGIN');
           const out = await fn({
             query: async <R>(s: string, p: unknown[] = []) => {
               const r = await client.query(s, p);
               return { rows: r.rows as R[], rowCount: r.rowCount ?? r.rows.length };
             }
           });
           await client.query('COMMIT');
           return out;
         } catch (err) {
           await client.query('ROLLBACK');
           throw err;
         } finally {
           client.release();
         }
       }
       async close(): Promise<void> {
         if (this.wsPool) await this.wsPool.end();
       }
     }
     ```
   - Single-statement routes (`/v1/me`, `/v1/sync/pull`, `/v1/devices`) execute over stateless 1-RTT HTTPS (`neon()`), while transactional routes (`/v1/sync/push`, `/v1/assets/presign-upload`, `/v1/billing/webhooks/stripe`) open a request-scoped WebSocket transaction cleanly.
3. **`R2ObjectStorageService` (`backend/src/sync/assetsHandler.ts`):**
   - **Presigned `PUT` / `GET` (`aws4fetch`):** Uses `new AwsClient({ accessKeyId: config.r2AccessKeyId, secretAccessKey: config.r2SecretAccessKey, service: 's3', region: 'auto' })` against `https://${config.r2AccountId}.r2.cloudflarestorage.com/${config.r2BucketName}/${key}?X-Amz-Expires=${ttlSeconds}` with `{ aws: { signQuery: true } }`. Sign only `{ method: 'PUT', headers: { 'Content-Type': contentType } }` on uploads and `{ method: 'GET' }` on downloads (do **not** sign `Content-Length`, preventing `403 SignatureDoesNotMatch` across macOS `URLSession` and Node/Electron `fetch`; enforce `byteSize <= MAX_ASSET_BYTES` in `handlePresignUpload`).
   - **In-Worker Reads & Deletes (`env.ASSETS_BUCKET`):** `getObjectBuffer(key)` calls `await bucket.get(key)` → `arrayBuffer()`; `listKeysByPrefix(prefix)` loops `bucket.list({ prefix, cursor })`; `deleteKeys(keys)` batches `bucket.delete(slice)` in chunks of `1,000`.
4. **`ResendEmailNotificationService` (`backend/src/account/deleteAccountHandler.ts`):**
   - Sends `POST https://api.resend.com/emails` (`Authorization: Bearer ${config.resendApiKey}`, JSON `{ from: config.emailFrom, to: [toEmail], subject, text }`).
5. **Web Crypto `AES-256-GCM` Token Encryption (`backend/src/auth/auth0Management.ts`):**
   - Replaces `@aws-sdk/client-kms`. Imports `Buffer.from(config.tokenEncryptionKeyBase64, 'base64')` (`32` bytes) via `crypto.subtle.importKey('raw', ..., 'AES-GCM', false, ['encrypt', 'decrypt'])`, generates a fresh 12-byte `crypto.getRandomValues` IV per call, and encodes `v1:<iv_base64>:<ciphertext_base64>`.
6. **CORS Origin Allowlist (`backend/src/http/router.ts`):**
   - Match request `Origin` against `[config.webPortalOrigin, ...(config.stage !== 'prod' ? ['http://localhost:5173'] : [])]`, returning the matched origin in `Access-Control-Allow-Origin` plus `Vary: Origin`.

### 2.2 Exact `backend/wrangler.toml` & Environment Contract

```toml
name = "summon-cloud-api"
main = "src/worker.ts"
compatibility_date = "2026-11-01"
compatibility_flags = ["nodejs_compat"]

routes = [{ pattern = "api.getsummon.app", custom_domain = true }]

[triggers]
crons = ["0 4 * * *"] # Daily 04:00 UTC: 90d revision prune, 30d Trash purge, 90d stripe-event prune, R2 orphan GC

[[r2_buckets]]
binding = "ASSETS_BUCKET"
bucket_name = "summon-sync-assets-prod"
preview_bucket_name = "summon-sync-assets-dev"

[vars]
SUMMON_STAGE = "prod"
AUTH0_DOMAIN = "auth.getsummon.app"
AUTH0_AUDIENCE = "https://api.getsummon.app"
WEB_PORTAL_ORIGIN = "https://account.getsummon.app"
EMAIL_FROM = "Summon <no-reply@getsummon.app>"
APPLE_BUNDLE_ID = "com.summon.app"
APPLE_ENVIRONMENT = "PRODUCTION"
R2_BUCKET_NAME = "summon-sync-assets-prod"

# Non-secret Live Stripe catalog & isolated portal IDs (Macrofold acct_1UCmoZ7SewKYT3PX):
STRIPE_PRO_LIFETIME_PRICE_ID = "price_1UiRmc7SewKYT3PX1Bgl15PX"
STRIPE_CLOUD_SYNC_MONTHLY_PRICE_ID = "price_1UiRmh7SewKYT3PX02h04Bxe"
STRIPE_CLOUD_SYNC_ANNUAL_PRICE_ID = "price_1UiSEB7SewKYT3PX7eivFXt8"
STRIPE_BILLING_PORTAL_CONFIG_ID = "bpc_1UiRn47SewKYT3PXOUGWVCOL"
STRIPE_AUTOMATIC_TAX_ENABLED = "false"
```

| Secret Name (`npx wrangler secret put <NAME>`) | Purpose & Format (Never Commit to Git) |
| --- | --- |
| `DATABASE_URL` | Neon pooled PostgreSQL URL (`postgresql://...pooler.us-east-1.aws.neon.tech/summon?sslmode=require`). |
| `STRIPE_SECRET_KEY` | Stripe secret key (`sk_live_...` in prod; `sk_test_...` in dev/staging). |
| `STRIPE_WEBHOOK_SECRET` | Signing secret (`whsec_...`) for webhook `we_1UiRmm7SewKYT3PXhRkgKAOn`. |
| `AUTH0_M2M_CLIENT_ID` / `AUTH0_M2M_CLIENT_SECRET` | Auth0 M2M credentials (`read:users`, `read:user_idp_tokens`, `update:users`, `delete:users`). |
| `TOKEN_ENCRYPTION_KEY_BASE64` | 32-byte base64 key (`openssl rand -base64 32`) for `AES-256-GCM` IdP refresh-token encryption. |
| `R2_ACCOUNT_ID` / `R2_ACCESS_KEY_ID` / `R2_SECRET_ACCESS_KEY` | Bucket-scoped Cloudflare R2 S3 API credentials for `aws4fetch` presigning. |
| `RESEND_API_KEY` | Resend API key (`re_...`) for `no-reply@getsummon.app`. |
| `APPLE_REVOCATION_CREDENTIALS_JSON` / `APPLE_STOREKIT_CONFIG_JSON` | Optional until Mac App Store submission: Sign in with Apple `.p8` key + StoreKit Root CAs / `appAppleId`. |

---

## 3. Canonical Database Schema & Shared Orthogonal Entitlement Engine (`BIL02`)

### 3.1 Direct Canonical PostgreSQL Schema (`backend/migrations/001_initial_schema.sql`)

Update `users` and `entitlements` directly in `001_initial_schema.sql` (removing unused `trial_started_at`, `trial_ends_at`, and `'trial'`) and add `processed_stripe_events`:

```sql
-- On `users`: omit `trial_started_at` and `trial_ends_at` (no countdown trial exists).

CREATE TABLE entitlements (
    user_id                       UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    pro_unlocked_permanently      BOOLEAN NOT NULL DEFAULT FALSE,   -- True forever after $29 Summon Pro purchase
    stripe_pro_payment_intent_id  TEXT UNIQUE,                      -- PaymentIntent ID (`pi_...`) for $29 receipt lookup & refund matching
    source                        TEXT NOT NULL DEFAULT 'none',     -- 'none' | 'stripe' | 'apple_iap'
    status                        TEXT NOT NULL DEFAULT 'inactive', -- Cloud Sync status: 'active' | 'grace_period' | 'lapsed' | 'inactive'
    billing_interval              TEXT,                             -- 'monthly' | 'annual' | NULL
    cancel_at_period_end          BOOLEAN NOT NULL DEFAULT FALSE,
    stripe_customer_id            TEXT UNIQUE,
    stripe_subscription_id        TEXT UNIQUE,
    apple_original_transaction_id TEXT UNIQUE,
    current_period_end            TIMESTAMPTZ,
    cloud_archive_until           TIMESTAMPTZ,                      -- >= current_period_end + 90 days on Cloud Sync lapse
    updated_at                    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE processed_stripe_events (
    event_id      TEXT PRIMARY KEY,
    event_type    TEXT NOT NULL,
    processed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_processed_stripe_events_processed_at ON processed_stripe_events(processed_at);
```
*(In `backend/src/jobs/nightlyCleanup.ts`, add `DELETE FROM processed_stripe_events WHERE processed_at < $1` with a 90-day cutoff.)*

### 3.2 Shared Contract, Pre-Hijacking Paid-Account Guard & `ResolvedEntitlement` (`BIL02`)

1. **Shared Constants & Types (`shared/sync-contract/`):**
   ```ts
   export const FREE_TIER_LIMITS = { maxWorkspaces: 1, maxCards: 15 } as const;
   export type BillingSku = 'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual';

   export interface ResolvedEntitlement {
     tier: 'free' | 'pro' | 'cloud_sync';
     hasLocalPro: boolean;                     // Unlimited local workspaces & cards
     hasCloudSync: boolean;                    // Multi-device sync + 90d cloud history + synced Trash
     proUnlockedPermanently: boolean;          // Survives Cloud Sync cancellation & works offline forever
     source: 'none' | 'stripe' | 'apple_iap';
     status: 'active' | 'grace_period' | 'lapsed' | 'inactive';
     billingInterval: 'monthly' | 'annual' | null;
     cancelAtPeriodEnd: boolean;
     isSyncAllowed: boolean;                   // hasCloudSync && user.email_verified
     isCloudExportAllowed: boolean;            // hasCloudSync || (cloudArchiveUntil > now)
     currentPeriodEnd: string | null;
     cloudArchiveUntil: string | null;
     limits: { maxFreeWorkspaces: 1; maxFreeCards: 15 };
   }
   ```
2. **Pure Entitlement Formulas & Backend Callers (`backend/src/billing/entitlements.ts`, `appleStoreKit.ts`, `jwtVerifier.ts`, `types.ts`, `tests/inMemoryDb.ts`):**
   - Replace `ensureInitialTrialIfEligible` (`accountHandler.ts` line `74`) with `ensureEntitlementRow(db, userId, now)` inserting the default `Summon Free` row (`INSERT INTO entitlements (user_id, source, status, updated_at) VALUES ($1, 'none', 'inactive', $2) ON CONFLICT (user_id) DO NOTHING`); update `jwtVerifier.ts` (`line 211`) and `appleStoreKit.ts` (`lines 148, 226`) to omit the removed `plan` column and `TRIAL_DAYS` constant.
   - **Critical Paid-Unverified Account Protection (`backend/src/auth/jwtVerifier.ts` lines `174–181` & `auth0Actions.ts` `evaluatePreHijackingPolicy`):** Because brand-new `Email + Password` sign-ups (`email_verified = false`) are allowed to complete Stripe Checkout immediately, `authenticateRequest` MUST check `SELECT pro_unlocked_permanently, stripe_customer_id, apple_original_transaction_id FROM entitlements WHERE user_id = $1` before replacing an unverified user row on a subsequent Google/Apple login:
     - If `!pro_unlocked_permanently && !stripe_customer_id && !apple_original_transaction_id` (`$0` unverified squatter): delete and claim cleanly as today.
     - If **any** paid entitlement or billing customer ID exists on that unverified row: **never** `DELETE FROM users` (which would cascade-delete their `$29` `Summon Pro` license or active subscription!); throw `409 ACCOUNT_LINK_REQUIRED` instead so the user verifies their email or signs in with their password to link Google/Apple safely.
   - **Formulas (`computeResolvedEntitlement`):**
     - `isPeriodExpired = periodEnd !== null && periodEnd.getTime() <= now.getTime()`
     - `hasRecurringSub = Boolean(row?.stripe_subscription_id || row?.apple_original_transaction_id)`
     - `hasCloudSync = hasRecurringSub && (row?.status === 'active' || row?.status === 'grace_period') && !isPeriodExpired`
     - `proUnlockedPermanently = Boolean(row?.pro_unlocked_permanently)`
     - `hasLocalPro = proUnlockedPermanently || hasCloudSync`
     - `tier = hasCloudSync ? 'cloud_sync' : hasLocalPro ? 'pro' : 'free'`
     - If `(row.status === 'active' || row.status === 'grace_period') && isPeriodExpired`, report `status: 'lapsed'` and `cloudArchiveUntil = archiveUntil ?? (periodEnd + 90 days)` while keeping `proUnlockedPermanently` and `hasLocalPro` untouched (`true` if `$29` Pro was bought).

---

## 4. Stripe Checkout, Tax, Isolated Portal, Fresh Receipt & 10-Event Webhooks (`BIL03`)

### 4.1 Stripe Client Initialization & `POST /v1/billing/stripe/checkout`

- **Workers-Compatible Stripe Client:**
  ```ts
  this.stripe = new Stripe(secretConfig.secretKey, {
    apiVersion: '2025-02-24.acacia',
    httpClient: Stripe.createFetchHttpClient()
  });
  ```
- **Strict Request Validation:** Require `body.sku` ∈ `{'pro_lifetime', 'cloud_sync_monthly', 'cloud_sync_annual'}` (`400 INVALID_BILLING_SKU` otherwise; no legacy `interval` parameter). Allow authenticated callers even when `ctx.emailVerified === false` so new `getsummon.app` sign-ups never hit an email gate before paying.
- **Pre-Session Conflict Guards (`409 Conflict`):**
  1. `existing?.source === 'apple_iap' && resolved.hasCloudSync` → `APPLE_SUBSCRIPTION_ACTIVE`
  2. `sku === 'pro_lifetime' && resolved.proUnlockedPermanently` → `PRO_ALREADY_UNLOCKED`
  3. `(sku === 'cloud_sync_monthly' || sku === 'cloud_sync_annual') && resolved.hasCloudSync` → `CLOUD_SYNC_ALREADY_ACTIVE`
- **Exact `checkout.sessions.create` Payload:**
  ```ts
  const isLifetime = sku === 'pro_lifetime';
  const session = await this.stripe.checkout.sessions.create({
    mode: isLifetime ? 'payment' : 'subscription',
    customer: params.customerId ?? undefined,
    customer_email: params.customerId ? undefined : params.email,
    // Create reusable cus_... on first $29 purchase without enabling paid 0.4% `invoice_creation`:
    customer_creation: !params.customerId && isLifetime ? 'always' : undefined,
    customer_update: params.customerId ? { address: 'auto', name: 'auto' } : undefined,
    line_items: [{ price: priceId, quantity: 1 }],
    automatic_tax: { enabled: params.automaticTaxEnabled },
    billing_address_collection: 'required',
    tax_id_collection: { enabled: true },
    allow_promotion_codes: true,
    client_reference_id: params.userId,
    metadata: { summon_user_id: params.userId, summon_sku: sku },
    payment_intent_data: isLifetime
      ? {
          statement_descriptor: 'SUMMON PRO',
          metadata: { summon_user_id: params.userId, summon_sku: sku }
        }
      : undefined,
    subscription_data: !isLifetime
      ? { metadata: { summon_user_id: params.userId, summon_sku: sku } }
      : undefined,
    success_url: `${origin}/billing?status=success&sku=${sku}&session_id={CHECKOUT_SESSION_ID}`,
    cancel_url: `${origin}/billing?status=canceled&sku=${sku}`
  });
  ```

### 4.2 Isolated Portal (`POST /v1/billing/stripe/portal`) & On-Demand `$29` Receipt (`GET /v1/billing/stripe/pro-receipt`)

1. **Isolated Portal:** Calls `stripe.billingPortal.sessions.create({ customer: customerId, configuration: config.stripeBillingPortalConfigId, return_url: `${origin}/billing` })` (`bpc_1UiRn47SewKYT3PXOUGWVCOL`, scoped strictly to `prod_summon_cloud_sync` `$3.99/mo` ↔ `$36/yr` with proration).
2. **Fresh `$29` Receipt URL (`GET /v1/billing/stripe/pro-receipt`):**
   - Because Stripe `Charge.receipt_url` links expire after 30 days and are not expanded inside webhook payloads, do **not** cache `receipt_url` in PostgreSQL. Instead, when a `$29` buyer clicks **`View Receipt ↗`** on `account.getsummon.app/billing`, `GET /v1/billing/stripe/pro-receipt` checks `entitlement.pro_unlocked_permanently && stripe_pro_payment_intent_id`, calls `stripe.paymentIntents.retrieve(piId, { expand: ['latest_charge'] })`, and returns `{ receiptUrl: latestCharge.receipt_url }` (`$0` extra Stripe fee, never stale).

### 4.3 10-Event Idempotent Webhook State Machine (`POST /v1/billing/webhooks/stripe`)

Verify `Stripe-Signature` asynchronously via `stripe.webhooks.constructEventAsync(rawBody, sig, webhookSecret, undefined, Stripe.createSubtleCryptoProvider())`, then run inside `db.withTransaction(async (tx) => ...)`:
1. **Deduplicate `event.id`:** `INSERT INTO processed_stripe_events (event_id, event_type) VALUES ($1, $2) ON CONFLICT (event_id) DO NOTHING RETURNING event_id`. If `rowCount === 0`, return `{ received: true, duplicate: true }`.
2. **Apply Event Transition:**

| Stripe Event (`we_1UiRmm7SewKYT3PXhRkgKAOn`) | Exact Database Mutation on `entitlements` | Required Edge-Case Guards |
| --- | --- | --- |
| `checkout.session.completed` | • Resolve `userId` (`metadata.summon_user_id` → `client_reference_id` → `stripe_customer_id`); bind `stripe_customer_id`.<br>• **`mode === 'payment'` & `payment_status === 'paid'`:** Set `pro_unlocked_permanently = TRUE`, `stripe_pro_payment_intent_id = paymentIntentId`, and `source = COALESCE(NULLIF(source, 'none'), 'stripe')`.<br>• **`mode === 'subscription'` & `payment_status === 'paid'`:** Set `source = 'stripe'`, `status = 'active'`, `stripe_subscription_id = subId`, `billing_interval` (`'annual'` if `summon_sku === 'cloud_sync_annual'` else `'monthly'`), `cancel_at_period_end = FALSE`, provisional `current_period_end` (`+366d` or `+31d`). | If `payment_status !== 'paid'` (delayed bank redirect), bind `stripe_customer_id` ONLY and wait for `async_payment_succeeded`. Never overwrite an active `stripe_subscription_id` during a `$29` payment! |
| `checkout.session.async_payment_succeeded` | Same fulfillment as `checkout.session.completed` with `payment_status === 'paid'`. | Unlocks delayed bank-redirect checkouts once funds clear. |
| `checkout.session.async_payment_failed` | No entitlement change. | Never revokes an existing entitlement if a second checkout fails. |
| `customer.subscription.created` / `customer.subscription.updated` | Map `sub.status` (`active`/`trialing` → `'active'`; `past_due` → `'grace_period'`; `canceled`/`unpaid`/`incomplete_expired` → `'lapsed'`), read `interval = sub.items.data[0]?.price?.recurring?.interval` (`'year'` → `'annual'`, `'month'` → `'monthly'`), `cancel_at_period_end = Boolean(sub.cancel_at_period_end)`, `periodEndSec = sub.current_period_end ?? sub.items.data[0]?.current_period_end`, and `cloud_archive_until = periodEnd + 90 days`. | **Stale-Sub Guard:** If `entitlements.stripe_subscription_id` is set to a *different* currently `active` subscription ID and incoming `sub.status` is `canceled`, ignore it. **Never modify `pro_unlocked_permanently`.** |
| `customer.subscription.deleted` | If `stripe_subscription_id === sub.id` (or null): set `status = 'lapsed'`, `cancel_at_period_end = FALSE`, `current_period_end = periodEnd ?? now`, `cloud_archive_until = GREATEST(COALESCE(cloud_archive_until, now), (periodEnd ?? now) + 90 days)`. | Preserves `pro_unlocked_permanently` (`TRUE` stays `TRUE`). |
| `invoice.paid` | If `invoice.subscription` matches `stripe_subscription_id`: set `status = 'active'`, update `current_period_end` from `invoice.lines.data[0]?.period?.end`, extend `cloud_archive_until = current_period_end + 90 days`. | Immediately exits `grace_period` when a Smart Retry succeeds. |
| `invoice.payment_failed` | **Only if `invoice.billing_reason !== 'subscription_create'` and current `status === 'active'`:** set `status = 'grace_period'` and `current_period_end = GREATEST(COALESCE(current_period_end, now), now + 7 days)`. | Declined initial checkout never grants a free 7-day grace window; subsequent Smart Retries while already in `grace_period` never push the 7-day deadline out further. |
| `charge.refunded` | If `charge.payment_intent === stripe_pro_payment_intent_id` AND `charge.amount_refunded >= charge.amount`: set `pro_unlocked_permanently = FALSE`. | Partial courtesy refunds (`amount_refunded < amount`) leave `Summon Pro` active. |
| `charge.dispute.created` | If `dispute.payment_intent === stripe_pro_payment_intent_id`: set `pro_unlocked_permanently = FALSE`. If customer has an active Stripe subscription: cancel subscription and set `status = 'lapsed'`. | Revokes fraudulent card charges while preserving local user data. |

---

## 5. Public Marketing Site (`getsummon.app`) & Account Portal (`web/`) (`BIL04`)

### 5.1 Public Marketing Website Links (`getsummon.app` — 100% Static)

| Pricing Action on `getsummon.app` | Target URL |
| --- | --- |
| **Download Summon Free (`$0`)** | Direct notarized macOS `.dmg` / signed Windows `.exe` installer |
| **Buy Summon Pro (`$29` one-time, plus tax)** | `https://account.getsummon.app/billing?checkout=pro_lifetime` |
| **Subscribe Cloud Sync Monthly (`$3.99/mo`, plus tax)** | `https://account.getsummon.app/billing?checkout=cloud_sync_monthly` |
| **Subscribe Cloud Sync Annual (`$36/yr`, plus tax)** | `https://account.getsummon.app/billing?checkout=cloud_sync_annual` |

### 5.2 Account Portal Routing, Auto-Checkout & Two-Card Billing UI (`web/`)

1. **Preserve Query Strings Across Router & Auth0 PKCE (`web/src/App.tsx`):**
   - Store both `pathname` (`window.location.pathname`) and `search` (`window.location.search`) in `App` state; update `navigate(nextUrl)` to parse `const u = new URL(nextUrl, window.location.origin)`, call `window.history.pushState({}, '', u.pathname + u.search)`, and set `pathname = u.pathname`, `search = u.search`.
   - When signed out, pass `returnTo: `${pathname}${search}`` to `startAuthorize(...)` so `/billing?checkout=pro_lifetime` survives the Auth0 `/callback` round-trip intact, and display contextual copy on the sign-in card when `?checkout=<sku>` is present (*"Sign in or create your Summon account to continue to checkout"*).
2. **Auto-Checkout & Duplicate Guards (`web/src/pages/BillingPage.tsx`):**
   - When `profile` is loaded and `search` contains `checkout` ∈ `{'pro_lifetime', 'cloud_sync_monthly', 'cloud_sync_annual'}`:
     - Strip `?checkout=` immediately via `window.history.replaceState({}, '', '/billing')` so clicking Back on Stripe Checkout never re-triggers an infinite redirect loop.
     - If `checkout === 'pro_lifetime' && profile.entitlement.proUnlockedPermanently`: display confirmation banner (*"Summon Pro is already permanently unlocked on `<email>`"*) + **`Open Summon`** / **`Download`** buttons without calling Stripe.
     - If `checkout !== 'pro_lifetime' && profile.entitlement.hasCloudSync`: display *"Personal Cloud Sync is already active on `<email>`"* + **`Manage Billing & Switch Monthly ↔ Annual`**.
     - Otherwise call `portalApi.createStripeCheckout(checkout)` and `window.location.assign(url)`.
3. **Two-Card Billing Layout, Overview/Danger Alignment & Post-Purchase Return (`web/src/pages/BillingPage.tsx`, `OverviewPage.tsx`, `DataDangerPage.tsx`, `api/client.ts`):**
   - **Card 1 — `Summon Pro — $29 One-Time`:** Shows `Free Tier (1 Workspace · 15 Cards)` → **`Buy Summon Pro ($29 One-Time)`**, or `Included While Cloud Sync Is Active` → optional **`Buy Permanent Offline Pro ($29)`**, or **`Unlocked Permanently ✓`** → **`View Receipt ↗`** (`portalApi.getProReceiptUrl()` opening `receiptUrl` in a new tab).
   - **Card 2 — `Personal Cloud Sync — $3.99/mo or $36/yr`:** Shows **`Annual ($36/yr — Save 25%)`** (primary) + **`Monthly ($3.99/mo)`** (secondary) when unsubscribed; when active via Stripe, shows interval, renewal/cancellation date (`cancelAtPeriodEnd`), grace-period warning if `status === 'grace_period'`, and **`Manage Billing & Invoices`** (`portalApi.createStripePortal()`); when active via MAS, shows **`Manage in Apple Account ↗`**.
   - **`OverviewPage.tsx` & `DataDangerPage.tsx`:** Update `OverviewPage.tsx` (`lines 40, 120`) to display `Summon Free` / `Summon Pro` / `Summon Cloud Sync` badges from `entitlement.tier` (removing `source === 'trial'`), and update `DataDangerPage.tsx` (`lines 18–20`) to warn before permanent account deletion whenever `entitlement.hasCloudSync` **or** `entitlement.proUnlockedPermanently` is `true` (so `$29` Pro owners see an explicit warning before forfeiting their account's license).
   - **Post-Checkout Polling (`?status=success&sku=<sku>`):** Poll `GET /v1/me` every `1,000 ms` (max `5` attempts) until `proUnlockedPermanently` or `hasCloudSync` is `true`, then render **`Open Summon`** (`href="summon://billing/refresh"`) alongside **`Download for macOS (.dmg)`** and **`Download for Windows (.exe)`** (plus an email-verification reminder banner if `hasCloudSync && !profile.user.emailVerified`).

---

## 6. Desktop Client Architecture (`Summon/` macOS & `windows/` Electron) (`BIL05`)

### 6.1 Pure World `PlanCapacityPolicy` & Orthogonal `EntitlementState`

1. **`EntitlementState`, `AccountUIState` & Revision Pruning (`Summon/Models/SyncModels.swift`, `Summon/Sync/CanvasStore+SyncAndHistory.swift`, `Summon/Sync/SyncCoordinator.swift`, `windows/src/shared/types.ts`, `windows/src/main/sync/syncCoordinator.ts`):**
   - Replace `AccountPlan` + `trialEndsAt` + `isProOrTrial` with `{ tier: 'free' | 'pro' | 'cloud_sync', hasLocalPro: Bool, hasCloudSync: Bool, proUnlockedPermanently: Bool, source, status, billingInterval, cancelAtPeriodEnd, currentPeriodEnd, cloudArchiveUntil }`.
   - In `CanvasStore+SyncAndHistory.swift` (`line 36`), `SyncCoordinator.swift` (`lines 188, 219, 223`), and `windows/src/main/sync/syncCoordinator.ts` (`lines 273–287`): check **`entitlement.hasCloudSync`** (never `hasLocalPro`) for cloud push/pull eligibility, and update `AccountUIState` cases to `.signedOut`, `.verificationPending`, `.activeCloudSync`, `.localProOnly`, `.freeOrLapsed`, `.sessionExpired`.
   - In `CanvasStore+SyncAndHistory.swift` (`lines 201–204` local revision pruning) and Windows `WorkspaceController`: set `keepCount = entitlement.hasLocalPro ? 500 : 30` and `maxAgeMs = entitlement.hasCloudSync ? (90 * 86_400 * 1000) : nil` (so `$29` local-only Pro retains up to `500` local revisions per card without 90-day age pruning, matching [Version History §7](../features/sync/version-history.md#7-retention-policy--bounds)).
2. **Single Pure `PlanCapacityPolicy` Module (`Summon/Models/SyncModels.swift` & `windows/src/shared/planCapacityPolicy.ts`):**
   - Constants: `maxFreeWorkspaces = 1`, `maxFreeCards = 15`.
   - Pure helper `shouldReplaceEmptySingleWorkspace(profileCount: Int, activeCardCount: Int, zoneCount: Int) -> Bool`: returns `profileCount == 1 && activeCardCount == 0 && zoneCount == 0`. Used by Starter Board installation and single-workspace `.summon.json` import so `8–10`-card Starter Boards replace the empty `"Personal"` board in place (`1` workspace, `8–10` cards) instead of creating a 2nd workspace.
   - Pure gate `evaluateCapacity(entitlement, enforcePlanLimits, activeWorkspaces, activeCards, addWorkspaces, addCards) -> FreeLimitViolation?`:
     - Returns `nil` immediately if `!enforcePlanLimits || entitlement.hasLocalPro`.
     - Otherwise checks `(addWorkspaces > 0 && activeWorkspaces + addWorkspaces > 1)` → `.workspaces(limit: 1)` and `(addCards > 0 && activeCards + addCards > 15)` → `.cards(limit: 15)`.
   - Called at the 4 creation/restore/import entry points in `CanvasStore` and `WorkspaceController` (`createProfile` / `duplicateProfile`, `createCard` / `duplicateCard` / `saveRevisionAsNewCard`, `restoreTrashItem`, `importWorkspace`). Trashed items, Spatial Zones, Presets, Checklist items, File Board items, Macro steps, and `My Themes` never count toward `15`; zero card types, AI tools, or themes carry Pro gates; existing items above `1/15` remain 100% usable, editable, runnable, and exportable.
   - Validated identically in `SummonTests` and `windows/` Vitest against `shared/sync-contract/plan-capacity-vectors.json`.

### 6.2 Offline Persistence, `summon://billing/refresh` (Signed-In & Guest) & Zero-Summon-Tax Refresh

1. **Offline-Durable SQLite Cache (`SummonSQLiteStore.swift` & `windows/src/main/sync/sqliteStore.ts`):**
   - Persist `cached_pro_unlocked INTEGER NOT NULL DEFAULT 0` (alongside `cached_entitlement_json`) in `local_device_state` (removing legacy `cached_trial_ends_at_ms`).
   - Once `GET /v1/me` returns `proUnlockedPermanently == true`, `hasLocalPro` stays `true` across cold boots and 100% offline flights forever.
   - Explicit **Sign Out** clears `cached_pro_unlocked = 0` and resets the signed-out Guest session to `Summon Free` (`1/15` non-destructively, keeping all local workspaces/cards intact).
   - Unsigned developer builds compiled from source (`CODE_SIGN_IDENTITY="-"` / unpackaged Electron dev) default `hasLocalPro = true` unless `SUMMON_SIMULATE_TIER=free` is set (`OQ-DIST-02`).
2. **`summon://billing/refresh` Deep-Link Wiring (Handles Both Signed-In & Guest Desktop Buyers):**
   - **macOS (`Summon/App/SummonApp.swift`, `AppDelegate.application(_:open urls:)`, lines `168–177`):** Extend the existing `url.scheme == "summon"` loop alongside `auth/verified` to match `url.host == "billing" && url.path.contains("refresh")`.
   - **Windows (`windows/src/main/index.ts`):** Call `app.setAsDefaultProtocolClient('summon')` when packaged, parse `summon://...` URLs from both `app.on('second-instance', (_event, argv) => ...)` and initial `process.argv`, and route `summon://auth/verified` and `summon://billing/refresh` to `syncCoordinator`.
   - **Exact Handler Behavior When `summon://billing/refresh` Arrives:**
     - **Case A — Desktop App Already Signed In (`session != nil`):** Immediately call `GET /v1/me`, persist updated `EntitlementState` + `cached_pro_unlocked` to SQLite, clear `activeBasicLimitPrompt`, start `SyncCoordinator` if `isSyncAllowed` became `true`, and show confirmation toast.
     - **Case B — Desktop App Still in Guest Mode (`session == nil`, user signed in & paid in system browser):** Set `store.isPresentingAuxiliaryModal = true` (preventing `OverlayWindowController` blur auto-dismissal!), open `Settings → Account`, and immediately invoke `AuthSessionManager.signIn()` / `authManager.signIn()` — which reuses the browser's active `auth.getsummon.app` SSO cookie in 1 click, fetches `GET /v1/me`, caches `proUnlockedPermanently`, and unlocks immediately!
3. **Zero Summon-Time Network Calls (`hasPendingCheckoutInBrowser` Guard):**
   - Set a transient in-memory flag `hasPendingCheckoutInBrowser = true` **only** when the user clicks an external Upgrade / Billing button in Summon. When `Settings` or the app regains focus while `hasPendingCheckoutInBrowser == true` (and `session != nil`), clear the flag and trigger one detached `GET /v1/me` refresh. Ordinary `⌃Space` summons never fire billing network requests or mutate `@Observable` account state mid-fade.
4. **Strict Mac App Store Isolation (`#if !DIRECT_DISTRIBUTION`):**
   - External `account.getsummon.app/billing` upgrade links compile strictly under `#if DIRECT_DISTRIBUTION` (`SummonDirect`) and Windows (`windows/`); `Summon` (`com.summon.app`) keeps `./scripts/verify_app_store_ready.sh` passing 6/6 stages with zero external checkout links.

---

## 7. Isolated Verification Experiments, Execution Order & Provisioning Runbook

### 7.1 Required Isolated Experiments (Measure Before & After)

| Experiment ID | Risk / Hypothesis Tested in Isolation | Pass Criteria | Fallback if Threshold Missed |
| --- | --- | --- | --- |
| **`EXP-BILLING-WORKER-BUNDLE`** *(Passed 2026-12-03)* | Bundling `backend/src/worker.ts` with `nodejs_compat`, `@neondatabase/serverless`, `aws4fetch`, `stripe` (`FetchHttpClient` + `SubtleCryptoProvider`), `jose`, and Web Crypto `AES-256-GCM` fits cleanly inside Cloudflare Workers limits. | Zero-error `wrangler deploy --dry-run` bundle `< 1.5 MB` uncompressed (`< 400 KB` gzipped vs. `3 MB` Free limit), `0` `@aws-sdk/*` imports. **Measured:** `876.79 KiB` (`0.86 MB`) minified raw / `248.14 KiB` gzipped (`minify = true` in `wrangler.toml`), `0` `@aws-sdk/*` imports. | Tree-shake unused Stripe resource namespaces or call Stripe's REST endpoints directly via typed `fetch` (`~4 KB`). |
| **`EXP-BILLING-NEON-COLDSTART`** *(Warm baseline 2026-12-06; `> 5 min` cold wake open)* | Scale-to-zero Neon Serverless PostgreSQL (`RP05`) wakes fast enough after `> 5 min` idle that live `getsummon.app` checkout creation and Stripe webhook delivery never feel sluggish or time out. | Measured against live production Neon HTTP (`14/14` tables): initial query `189 ms`, warm queries `12–51 ms`. Still pending `> 5 min` idle cold-wake measurement (`< 2,000 ms` checkout, `< 3,000 ms` webhook). | Disable scale-to-zero on Neon Launch (`~$5–$10/mo` warm `0.25 CU`) or move relational tables to Cloudflare D1 SQLite (`0 ms` cold start, `$0–$5/mo`). |
| **`EXP-BILLING-R2-PRESIGN`** *(Passed 2026-12-06)* | `aws4fetch` S3-compatible presigned `PUT` and `GET` URLs against Cloudflare R2 work identically across macOS `URLSession` and Windows/Node `fetch` without header-signature `403` mismatches. | **Measured live against `summon-sync-assets-prod`:** `2,097,152`-byte presigned `PUT` (`907 ms`) → presigned `GET` (`168 ms`) with exact SHA-256 match and clean `204` delete (`100%` pass). | Proxy `<= 25 MB` asset uploads/downloads directly through the Worker `env.ASSETS_BUCKET` binding (`$0` R2 bandwidth, zero S3 presigning needed). |
| **`EXP-BILLING-WEBHOOK-IDEMPOTENCY`** *(Passed 2026-12-03)* | All 10 Stripe webhook events produce deterministic `entitlements` state across out-of-order delivery, duplicate `event.id` replays, delayed bank payments, Smart Retry grace windows, Cloud Sync cancellation on `$29` Pro accounts, and partial vs. full refunds. | `100%` pass across permutation suite: `0` duplicate mutations on replayed `event_id`; declined `subscription_create` grants `0` grace days; second failed retry never extends the 7-day grace deadline; canceling Cloud Sync never clears `pro_unlocked_permanently`. **Measured:** `27/27` Vitest tests passing (`backend/tests/billingAndHosting.test.ts` + existing sync/account suites). | Serialize per-customer webhook transactions via `SELECT ... FROM entitlements WHERE user_id = $1 FOR UPDATE`. |

### 7.2 Staged Engineering Execution Order (`BIL01`–`BIL06`)

1. **`BIL01` — Cloudflare Workers + Neon + R2 + Resend Backend (`backend/`):** Add `wrangler.toml` + `src/worker.ts`, implement `NeonDbPool`, `R2ObjectStorageService`, `ResendEmailNotificationService`, Web Crypto `AES-256-GCM`, and CORS allowlist; delete `backend/infra/`, `src/lambda.ts`, and `@aws-sdk/*` / `aws-cdk*`; pass **`EXP-BILLING-WORKER-BUNDLE`**.
2. **`BIL02` — Direct Canonical Schema & Shared Entitlement Contract (`shared/sync-contract/`, `backend/`):** Update `001_initial_schema.sql` in place (`pro_unlocked_permanently`, `stripe_pro_payment_intent_id`, `billing_interval`, `cancel_at_period_end`, `processed_stripe_events`; drop `trial_*`), add `FREE_TIER_LIMITS` + `plan-capacity-vectors.json` to `shared/sync-contract/`, and update `entitlements.ts` + `nightlyCleanup.ts`.
3. **`BIL03` — Multi-SKU Stripe Checkout, Tax, Portal, Fresh Receipt & 10-Event Webhooks (`backend/`):** Update `stripeBilling.ts` + `router.ts` (`FetchHttpClient`, `SubtleCryptoProvider`, `pro_lifetime` / `cloud_sync_monthly` / `cloud_sync_annual`, `SUMMON PRO` descriptor, `automatic_tax`, `billing_address_collection`, `tax_id_collection`, `allow_promotion_codes`, `bpc_1UiRn47SewKYT3PXOUGWVCOL`, `GET /v1/billing/stripe/pro-receipt`, 10-event idempotent webhook state machine); pass **`EXP-BILLING-WEBHOOK-IDEMPOTENCY`**.
4. **`BIL04` — Account & Billing Web Portal (`web/`):** Fix `App.tsx` query-preserving `returnTo` + `navigate()`, implement `?checkout=<sku>` auto-handoff + duplicate-purchase guards, build two-card `$29` Pro (`View Receipt ↗`) + `$36/yr` & `$3.99/mo` Cloud Sync UI on `BillingPage.tsx`, add `5 s` `/v1/me` post-purchase polling, and render **`Open Summon`** (`summon://billing/refresh`) + OS download buttons.
5. **`BIL05` — Desktop World `PlanCapacityPolicy`, Starter Board Replacement & Deep-Link Unlock (`Summon/` & `windows/`):** Implement pure `PlanCapacityPolicy` (`1` workspace / `15` active cards, empty-single-workspace replacement, `plan-capacity-vectors.json` parity), update `EntitlementState` & `canRunCloudSync` (`hasCloudSync` only), persist `cached_pro_unlocked` in `summon.sqlite` (clearing on Sign Out), wire `summon://billing/refresh` (Signed-In + Guest PKCE auto-sign-in with `isPresentingAuxiliaryModal = true`) in `Summon/App/SummonApp.swift` & `windows/src/main/index.ts`, guard focus refresh with `hasPendingCheckoutInBrowser`, update `AppStore/Metadata/review_notes.txt`, and pass `./scripts/verify_app_store_ready.sh` + `./scripts/build_direct.sh` + Windows Vitest.
6. **`BIL06` — Cloud Account Provisioning, Live Edge Experiments & Tax Switch-On *(Human / Account-Gated)*:**
   1. **Cloudflare (`getsummon.app`):** Point domain nameservers to Cloudflare; create R2 buckets `summon-sync-assets-prod` & `-dev` + bucket-scoped R2 S3 API token; enable Email Routing for `support@getsummon.app` & `billing@getsummon.app`.
   2. **Neon + Resend + Auth0:** Create Neon `summon` DB (`aws-us-east-1`) and apply `001_initial_schema.sql`; verify `getsummon.app` DNS in Resend (`no-reply@getsummon.app`); configure Auth0 Free tenant (`auth.getsummon.app`, Google + Apple + Email connections, Resend SMTP, callbacks `https://account.getsummon.app/callback`, `summon://auth/callback`, `http://127.0.0.1/callback`).
   3. **Deploy & Run Live Edge Experiments:** Set Worker secrets (`wrangler secret put`), deploy `api.getsummon.app` + Cloudflare Pages `account.getsummon.app`, mirror products/prices/portal/webhook in Stripe Sandbox, and execute **`EXP-BILLING-NEON-COLDSTART`**, **`EXP-BILLING-R2-PRESIGN`**, and **`EXP-SYNC-AUTH0-LINKING`**.
   4. **NY Sales Tax Activation:** Register free **New York Certificate of Authority** (`businessexpress.ny.gov`), set NY physical operating `head_office` + NY registration under **Stripe Dashboard → Tax**, and flip `STRIPE_AUTOMATIC_TAX_ENABLED = "true"` in `wrangler.toml`.
