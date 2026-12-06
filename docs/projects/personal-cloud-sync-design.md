# Technical Design: Personal Cloud Sync, Accounts, Billing & Unified SQLite Storage

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | `SYN03`–`SYN06` and `BIL01`–`BIL05` implementation and automated verification (including Waves 1–3 polymorphic `type_payload`, `zones`, dual-mode dark card colors, 25 MB File Board vault sync, `1/15` Open-Core Free tier, and `$29` Pro + `$3.99/mo` & `$36/yr` Cloud Sync split) are complete across macOS, Windows (`WorkspaceController` SQLite cutover), Cloudflare Workers + Neon Postgres + R2 + Resend backend, and Lumen web portal ([Cloud Hosting & Billing Plan](cloud-hosting-and-billing-launch-plan.md)); remaining `BIL06` additive Neon migration (`002_composable_waves_1_3.sql`) + Worker redeploy, live auth/checkout (`EXP-SYNC-AUTH0-LINKING`), signed cross-app checks, and live Mac ↔ Windows hardware sync remain open. | 2026-12-06 |

## Maintained records

- **Active Hosting & Billing Delta (Supersedes AWS / `Basic` Trial Sections Below):** [Cloud Hosting & Billing Launch Plan](cloud-hosting-and-billing-launch-plan.md) (`BIL01`–`BIL06`)
- Implementation & TODOs: [Personal Cloud Sync, Hosting & Billing Tracker](../maintainers/personal-cloud-sync.md) (`SYN01`–`SYN06`, `BIL01`–`BIL06`)
- UI & Visual Design Blueprint: [Personal Cloud Sync UI & Web Portal Design](personal-cloud-sync-ui-design.md) *(resolves `SYNC-OQ-07`)*
- Canonical Feature Specs: [Sync Suite Index](../features/sync/README.md) ([Accounts & Authentication](../features/sync/accounts-and-authentication.md) · [Personal Cloud Sync](../features/sync/personal-cloud-sync.md) · [Version History](../features/sync/version-history.md)) · [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md) · [Billing, Checkout & Portal](../features/distribution/billing-checkout-and-portal.md)
- Research & Standards: [Cloud Hosting & Stripe Tax Strategy](../research/cloud-hosting-and-stripe-tax-strategy.md) · [Auth, Client Architecture & AWS Hosting Research (Historical)](../research/sync-auth-and-aws-hosting.md)
- Related Plans & Policies: [Unified Local Storage Plan](unified-storage-app-group-plan.md) · [Portable Storage & `.summon.json` Design](portable-storage-and-json-io-design.md) · [Windows Direct Parity Design](windows-direct-parity-design.md) · [`RP01`](../maintainers/revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal)

---

> [!IMPORTANT]
> **Superseded Cloud Hosting & Billing Sections (`2026-12-06`):** The original `SYN01`–`SYN04` architecture diagram (`§1.1`), `backend/infra/` directory layout (`§1.2`), and Stage 2/3 AWS CDK & `Basic` (`3` workspaces / `50` cards + `14`-day trial) notes below reflect the initial design before `BIL01`–`BIL05`. **Cloud hosting (Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Resend), Stripe Tax checkout, and the capacity-only `Summon Free` (`1` workspace / `15` cards, zero trial) / `$29` Pro / `$3.99/mo` or `$36/yr` Cloud Sync model are governed by [Cloud Hosting & Billing Launch Plan](cloud-hosting-and-billing-launch-plan.md) and [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md).** The local `summon.sqlite` WAL architecture, Auth0 PKCE, sync wire contract, conflict resolution, Version History, and Trash sections in this document remain canonical.

## 1. Architectural Overview & Monorepo Layout

This design covers **Personal Cloud Sync, Accounts/Auth, Freemium Billing (`Basic` vs. `Pro`), Card Version History, Workspace Activity/Trash**, and the **`RP01` storage upgrade** replacing `store.json` + `local.json` with a single unified **SQLite WAL database (`summon.sqlite`)** across macOS (`Summon` App Store & `SummonDirect`) and Windows (`windows/` Phase W3).

### 1.1 Big-Picture Architecture & Principles
1. **Zero users today — build the right clean foundation, skip legacy scaffolding:** Replace `store.json` + `local.json` cleanly with `summon.sqlite` now instead of maintaining a dual JSON + sidecar database. Keep a 1-time local import path for existing dev `store.json` files and preserve `.summon.json` (`exportVersion: 1`) verbatim.
2. **Preserve every solved macOS & Windows invariant:**
   - **Single Semantic Mutation Owner:** `CanvasStore` (`@MainActor` on macOS) and `WorkspaceController` (Electron Main on Windows) remain the sole state mutators; SQLite writes, HTTP sync, asset uploads/downloads, and Myers diffs run strictly off the UI thread.
   - **Zero `< 150 ms` summon tax:** Overlay summon never awaits network or disk; `card_revisions` and `trash_items` stay cold on disk in SQLite until the user opens Version History or Trash.
   - **Zero non-system frameworks on macOS:** `Summon.app` uses only Apple public system frameworks (`AuthenticationServices`, `StoreKit`, `Security`, `CryptoKit`, `Network`, `/usr/lib/libsqlite3.dylib`), keeping `./scripts/verify_app_store_ready.sh` (`otool -L` audit) and unsigned local builds (`CODE_SIGN_IDENTITY="-"`) passing cleanly.
   - **Decoupled identity:** Auth0 handles login UX (`auth.getsummon.app`), while RDS PostgreSQL owns Summon's stable `users.id` and `auth_identities` mapping so the identity provider remains swappable with zero schema rewrite.
   - **Multiplayer-ready without overbuilding:** Workspaces carry `owner_user_id`, revisions carry `actor_user_id` + `actor_device_id`, and v1.5 uses stateless HTTP pull/push (no WebSockets until v2.0 Multiplayer).

```text
┌──────────────────────────────┐   ┌──────────────────────────────┐   ┌──────────────────────────────┐
│ macOS: Summon / SummonDirect │   │ Windows: Summon (Phase W3)   │   │ Web Portal (web/)            │
│ • Swift 6 + SwiftUI          │   │ • Electron + TS + React      │   │ • React + Vite SPA           │
│ • summon.sqlite (libsqlite3) │   │ • summon.sqlite (SQLite WAL) │   │ • account.getsummon.app      │
│ • Shared App Group + Keychain│   │ • safeStorage (DPAPI)        │   │ • S3 + CloudFront            │
│ • ASWebAuthenticationSession │   │ • System Browser + Loopback  │   │ • Stripe Checkout / Portal   │
│ • StoreKit 2 (MAS only)      │   │ • Stripe via Web Portal      │   │ • .summon.json Cloud Export  │
└──────────────┬───────────────┘   └──────────────┬───────────────┘   └──────────────┬───────────────┘
               │                                  │                                  │
               ├─────────────── Auth0 Universal Login (auth.getsummon.app) ──────────┤
               │                PKCE + Rotating Refresh Tokens (10s overlap)         │
               ▼                                                                     ▼
┌────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ AWS Cloud (backend/ — TypeScript Node 22 + AWS CDK, us-east-1)                                     │
│                                                                                                    │
│  API Gateway HTTP API (api.getsummon.app) ──► AWS Lambda (ARM64 Graviton, TypeScript)              │
│    │   • Auth JWT verifier (Auth0 JWKS cached in RAM -> internal users.id + device revoke check)   │
│    │   • /v1/sync/push, /v1/sync/pull, /v1/assets/*, /v1/revisions/*, /v1/trash/*                  │
│    │   • /v1/account/*, /v1/devices/*, /v1/billing/apple/verify, /v1/billing/stripe/*              │
│    │   • Webhooks: /v1/billing/webhooks/apple (StoreKit 2 JWS) & /v1/billing/webhooks/stripe       │
│    │   • EventBridge Nightly Cron Lambda (90d revision pruning, 30d Trash purge, S3 orphan GC)     │
│    ├──► Private VPC: Always-On Amazon RDS PostgreSQL (db.t4g.micro, TLS enforced)                  │
│    ├──► Private S3 Bucket (SSE-KMS, presigned PUT/GET URLs for <sha256>.png & .summon.json)       │
│    ├──► Amazon SES (no-reply@getsummon.app, DKIM/SPF/DMARC) + Secrets Manager                      │
│    └──► Private Egress: S3 Gateway Endpoint ($0) + fck-nat t4g.nano (~$3/mo; swap to NAT GW later) │
└────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

### 1.2 Monorepo Directory Additions (`Macrofold/Summon`)

```text
Summon/                                  # Existing native macOS Swift app
├── Persistence/
│   ├── SQLiteDatabase.swift             # Thin Swift 6 wrapper around Apple /usr/lib/libsqlite3.dylib (WAL + prepared stmt cache)
│   ├── SummonSQLiteStore.swift          # Schema DDL + CRUD + atomic txns replacing JSON writes behind CanvasStorePersistence
│   └── CanvasStorePersistence.swift     # Facade over SummonSQLiteStore (preserves loadWorkspace / async write / quit flush API)
├── Sync/
│   ├── KeychainSessionStore.swift       # macOS Keychain (shared Access Group when signed; local fallback when unsigned)
│   ├── AuthSessionManager.swift         # ASWebAuthenticationSession + PKCE (Auth0 Universal Login) + token refresh
│   ├── StoreKitBillingManager.swift     # StoreKit 2 Product/Purchase/Transaction.updates (#if !DIRECT_DISTRIBUTION)
│   ├── SyncAPIClient.swift              # URLSession HTTP client for api.getsummon.app (JWT bearer + retry/backoff)
│   ├── SyncConflictResolver.swift       # Pure deterministic field-level merge + Conflict Backup + Option-B Sync OFF
│   ├── SyncCoordinator.swift            # Background actor draining sync_outbox, pulling cursor deltas, lazy PNG asset sync
│   ├── VersionHistoryRecorder.swift     # Pure coalescing state machine (2m idle, 10m chunk, 60s merge, no-op hash check)
│   └── SnippetDiffEngine.swift          # Off-main-actor Myers word + @-reference token diff (line fallback >100 KB)
└── Views/Sync/                          # SwiftUI views per personal-cloud-sync-ui-design.md
    ├── AccountSettingsTabView.swift
    ├── SyncStatusViews.swift            # Sync badges, Sync-OFF Option-B dialog, First Sign-In Merge modal, Basic cap prompt
    ├── VersionHistoryModalView.swift    # Split-pane card revision timeline + inline @-ref diff + Restore/Duplicate/Copy
    └── WorkspaceTrashModalView.swift    # Activity Log + 30-day Recently Deleted (Trash)

shared/
├── test-fixtures/                       # Existing cross-OS .summon.json golden vectors
└── sync-contract/                       # Shared wire JSON schemas & conflict/coalescing golden test vectors
    ├── sync-wire-v1.schema.json
    └── conflict-test-vectors.json       # Verified by Swift XCTest, Windows Vitest, and Backend Vitest

backend/                                 # AWS Lambda API + RDS Migrations + AWS CDK (TypeScript, Node 22)
├── package.json
├── tsconfig.json
├── infra/                               # AWS CDK (TypeScript) stacks
│   ├── bin/summon-cloud.ts
│   └── lib/
│       ├── network-stack.ts             # VPC + private RDS subnet + S3 Gateway Endpoint + fck-nat (t4g.nano)
│       ├── data-stack.ts                # RDS PostgreSQL (db.t4g.micro) + S3 SSE-KMS bucket + Secrets Manager
│       └── api-stack.ts                 # API Gateway HTTP API + ARM64 Lambdas + Nightly EventBridge cron + CloudFront/S3 web
├── migrations/
│   └── 001_initial_schema.sql           # Authoritative PostgreSQL schema (§3.1)
├── src/
│   ├── db/pool.ts                       # pg Pool (max: 2 per Lambda, TLS required, Secrets Manager creds)
│   ├── auth/
│   │   ├── jwtVerifier.ts               # Auth0 JWKS verifier (in-memory cache) -> internal users.id + device revoke check
│   │   └── auth0Management.ts           # M2M Auth0 Management API (link identity, delete user, revoke refresh tokens)
│   ├── billing/
│   │   ├── appleStoreKit.ts             # @apple/app-store-server-library SignedDataVerifier (Apple Root CA - G3)
│   │   ├── stripeBilling.ts             # Stripe Checkout/Portal session creation + webhook verification
│   │   └── entitlements.ts              # Unified Basic/Pro/14-day trial resolver + 90-day lapse archive
│   ├── sync/
│   │   ├── pushHandler.ts               # Transactional idempotent batch push + field-level conflict check + quota check
│   │   ├── pullHandler.ts               # Monotonic sync_changes cursor pull (up to 500 entities/page)
│   │   ├── assetsHandler.ts             # Presigned S3 PUT/GET URLs + SHA-256 & 2 GB quota validation
│   │   ├── revisionsHandler.ts          # Card revision list, snapshot fetch, pin/rename
│   │   └── trashHandler.ts              # Trash list, restore, permanent delete, empty trash
│   ├── account/
│   │   ├── accountHandler.ts            # GET /v1/me, devices CRUD/revoke, .summon.json cloud export
│   │   ├── linkingHandler.ts            # Explicit re-auth provider linking + pre-hijacking cleanup + last-method guard
│   │   └── deleteAccountHandler.ts      # Guideline 5.1.1(v) atomic purge (RDS + S3 + Auth0 + Apple/Google revoke + SES)
│   └── jobs/
│       └── nightlyCleanup.ts            # Prune >90d unpinned revisions, >30d Trash, >90d expired archives, orphan S3 PNGs
└── tests/                               # Vitest unit + local Postgres integration tests

web/                                     # Hosted Web Account Portal (account.getsummon.app)
├── package.json
├── vite.config.ts                       # Static React 19 + TypeScript build deployed to S3 + CloudFront
└── src/
    ├── auth/auth0Client.ts              # @auth0/auth0-spa-js (PKCE, custom domain auth.getsummon.app)
    ├── api/client.ts                    # Typed client for api.getsummon.app
    ├── styles/tokens.css                # OpenAI/Anthropic/Exa neutral design tokens (Light & Dark)
    └── pages/                           # Overview, Verified (/verify), Security & Linking, Devices, Billing, Export, Delete

windows/src/main/sync/                   # Phase W3 Windows Electron sync integration (same HTTP contract + summon.sqlite)
├── authSession.ts                       # Default browser Auth0 PKCE + 127.0.0.1 ephemeral loopback + Electron safeStorage
├── syncCoordinator.ts                   # Reuses shared/sync-contract conflict & coalescing logic
└── sqliteStore.ts                       # Unified summon.sqlite WAL replacing store.json + local.json on Windows
```

---

## 2. Unified Local SQLite WAL Database (`summon.sqlite`)

Per `RP01`, **`summon.sqlite`** replaces `store.json`, `store.json.bak`, and `local.json` with one unified transactional SQLite database inside `<baseDirectory>/` (macOS App Group `~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/` or unsigned fallback `~/Library/Application Support/Summon/`; Windows `%LOCALAPPDATA%\Summon\`), alongside `assets/<sha256>.png` and `.summon.lock`.

### 2.1 SQLite Engine Rules & Sandbox Constraints
- **macOS implementation:** Link Apple's built-in `libsqlite3.tbd` (`import SQLite3`) — zero external SwiftPM dependencies. Wrap C APIs in a strict-Swift-6 `SQLiteDatabase` class owned exclusively by a single serial `DispatchQueue` (`com.summon.sqlite.writer`, `.utility` QoS) so `@MainActor` never blocks on SQLite I/O.
- **Windows implementation (Phase W3 / consolidated storage):** Use `better-sqlite3` (unpacked via `asarUnpack` in `electron-builder.yml`) behind a dedicated worker/queue in Electron Main.
- **Mandatory PRAGMAs executed immediately on connection open:**
  ```sql
  PRAGMA journal_mode = WAL;
  PRAGMA synchronous = NORMAL;       -- Crash-safe in WAL mode; avoids double fsync per row update
  PRAGMA foreign_keys = ON;
  PRAGMA busy_timeout = 5000;
  PRAGMA temp_store = MEMORY;
  ```
- **Permissions & Lifecycle:**
  - Set `0o600` POSIX permissions on `summon.sqlite` (and `0o700` on `<baseDirectory>`).
  - `SingleInstanceLock` (`flock` on `.summon.lock` on macOS; `app.requestSingleInstanceLock()` on Windows) continues preventing two Summon processes on one computer from opening `summon.sqlite` concurrently.
  - Orderly Quit (`applicationWillTerminate` / `before-quit`) drains the serial writer queue synchronously and executes `PRAGMA wal_checkpoint(TRUNCATE)` before closing SQLite and releasing the lock.
  - **Destructive Replace Import Backup:** Before `WorkspaceExchangeService` commits a `.replaceWorkspace` import, run `VACUUM INTO '<baseDirectory>/summon.pre-import.sqlite'` inside the writer queue for a consistent single-file recovery backup.
  - **Corruption Recovery:** On launch, run `PRAGMA quick_check(1)`. If corruption is detected, rename `summon.sqlite` (and any `-wal`/`-shm` sidecars) to `summon.sqlite.corrupt-<timestamp>`, initialize a fresh database, and surface a non-blocking recovery banner (offering 1-click **Re-Sync From Cloud** when signed in on Pro or **Import `.summon.json` Backup**).
  - **Dev-Store One-Time Import:** If `summon.sqlite` does not exist yet on launch while a legacy `store.json` (and optional `local.json`) exists, load them via the existing `SummonJSONCoding` decoder, populate `summon.sqlite` inside one atomic transaction, and leave `store.json` untouched on disk (renamed `store.json.migrated` only after commit succeeds).

### 2.2 Complete Local SQLite Schema (`PRAGMA user_version = 1`)

All UUIDs are stored as canonical **UPPERCASE** RFC 4122 strings (matching `Models.swift` and `windows/src/shared/types.ts`). All timestamps are whole-second UTC ISO-8601 strings (`TEXT`) or Unix ms (`INTEGER`) — use **Unix milliseconds (`INTEGER`)** in SQLite for fast range sorting (`ORDER BY created_at_ms DESC`) and convert to UTC ISO-8601 on the HTTP/JSON wire.

```sql
-- 1. Workspaces (Profiles)
CREATE TABLE profiles (
    id                        TEXT PRIMARY KEY,
    name                      TEXT NOT NULL,
    created_at_ms             INTEGER NOT NULL,
    updated_at_ms             INTEGER NOT NULL,
    creation_order            INTEGER NOT NULL,
    master_list_frame_json    TEXT NOT NULL,     -- StoredRect JSON
    master_list_scroll_offset REAL NOT NULL DEFAULT 0,
    sync_enabled              INTEGER NOT NULL DEFAULT 1, -- 1 = Synced, 0 = Local Only
    server_rev                INTEGER NOT NULL DEFAULT 0,
    field_timestamps_json     TEXT NOT NULL DEFAULT '{}',
    extra_fields_json         TEXT NOT NULL DEFAULT '{}'
);

-- 2. Cards / Widgets (All types: snippet, terminal, browser, future types)
CREATE TABLE cards (
    id                        TEXT PRIMARY KEY,
    profile_id                TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    card_type                 TEXT NOT NULL,     -- 'snippet' | 'terminal' | 'browser'
    title                     TEXT NOT NULL,
    card_description          TEXT NOT NULL DEFAULT '',
    segments_json             TEXT NOT NULL DEFAULT '[]', -- ContentSegment[] + optional display hints
    label_mode                TEXT NOT NULL DEFAULT 'text',
    show_title_on_card        INTEGER NOT NULL DEFAULT 1,
    symbol_name               TEXT,
    image_asset_id            TEXT,              -- 64-char lowercase SHA-256 hex or NULL
    terminal_directory        TEXT NOT NULL DEFAULT '',
    terminal_command          TEXT NOT NULL DEFAULT '',
    terminal_shell            TEXT,
    show_mini_terminal        INTEGER NOT NULL DEFAULT 0,
    browser_url               TEXT NOT NULL DEFAULT 'https://google.com',
    browser_expanded_frame_json TEXT,
    background_color_hex      TEXT NOT NULL,
    foreground_color_hex      TEXT NOT NULL,
    color_preset_id           TEXT,
    is_dedicated_visible      INTEGER NOT NULL DEFAULT 1,
    has_been_displayed        INTEGER NOT NULL DEFAULT 1,
    frame_json                TEXT NOT NULL,     -- StoredRect JSON
    z_index                   INTEGER NOT NULL DEFAULT 0,
    sync_mode                 TEXT NOT NULL DEFAULT 'synced', -- 'synced' | 'local_only'
    server_rev                INTEGER NOT NULL DEFAULT 0,
    field_timestamps_json     TEXT NOT NULL DEFAULT '{}',
    extra_fields_json         TEXT NOT NULL DEFAULT '{}',
    created_at_ms             INTEGER NOT NULL,
    updated_at_ms             INTEGER NOT NULL
);
CREATE INDEX idx_cards_profile ON cards(profile_id);
CREATE INDEX idx_cards_asset ON cards(image_asset_id) WHERE image_asset_id IS NOT NULL;

-- 3. Saved Custom Themes ("My Themes") — always synced when signed in on Pro
CREATE TABLE custom_themes (
    id                    TEXT PRIMARY KEY,
    name                  TEXT NOT NULL,
    payload_json          TEXT NOT NULL,         -- CustomTheme JSON
    server_rev            INTEGER NOT NULL DEFAULT 0,
    field_timestamps_json TEXT NOT NULL DEFAULT '{}',
    created_at_ms         INTEGER NOT NULL,
    updated_at_ms         INTEGER NOT NULL
);

-- 4. Single-row Portable Preferences & Single-row Machine-Local State
CREATE TABLE portable_settings (
    singleton_id          INTEGER PRIMARY KEY CHECK (singleton_id = 1),
    payload_json          TEXT NOT NULL,         -- PortableSettings JSON (active appearance + ergonomics)
    sync_active_appearance INTEGER NOT NULL DEFAULT 0, -- Opt-in toggle (default OFF)
    server_rev            INTEGER NOT NULL DEFAULT 0,
    field_timestamps_json TEXT NOT NULL DEFAULT '{}',
    updated_at_ms         INTEGER NOT NULL
);

CREATE TABLE local_device_state (
    singleton_id                      INTEGER PRIMARY KEY CHECK (singleton_id = 1),
    device_id                         TEXT NOT NULL,          -- Stable per-computer UUID
    owner_user_id                     TEXT,                   -- Last signed-in Summon user_id (guards cross-account S2)
    shortcuts_by_os_json              TEXT NOT NULL,          -- ShortcutsByOS JSON
    shortcut_local_override           INTEGER NOT NULL DEFAULT 0,
    launch_at_login                   INTEGER NOT NULL DEFAULT 0,
    show_in_dock_or_taskbar           INTEGER NOT NULL DEFAULT 0,
    auto_paste_enabled                INTEGER NOT NULL DEFAULT 1,
    default_terminal_shell            TEXT,
    terminal_ctrl_c_copies_selected   INTEGER NOT NULL DEFAULT 1,
    last_selected_profile_id          TEXT,
    sync_cursor                       INTEGER NOT NULL DEFAULT 0, -- Last pulled server seq
    last_synced_at_ms                 INTEGER,
    cached_plan                       TEXT NOT NULL DEFAULT 'basic', -- 'basic' | 'pro'
    cached_trial_ends_at_ms           INTEGER,
    cached_entitlement_status         TEXT NOT NULL DEFAULT 'none'
);

-- 5. Per-Device Terminal Overrides & Blank-Title Drafts (strictly local)
CREATE TABLE card_local_overrides (
    card_id                     TEXT PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
    terminal_directory_override TEXT,
    terminal_shell_override     TEXT
);

CREATE TABLE card_drafts (
    card_id          TEXT PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
    profile_id       TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    unfinished_title TEXT,
    updated_at_ms    INTEGER NOT NULL
);

-- 6. Durable Sync Outbox (Offline FIFO Queue — uses canonical wire entity_type enum)
CREATE TABLE sync_outbox (
    seq              INTEGER PRIMARY KEY AUTOINCREMENT,
    mutation_id      TEXT NOT NULL UNIQUE,       -- Idempotency UUID sent to backend
    entity_type      TEXT NOT NULL,              -- 'workspace' | 'card' | 'custom_theme' | 'preferences' | 'revision' | 'trash'
    entity_id        TEXT NOT NULL,
    operation        TEXT NOT NULL,              -- 'upsert' | 'delete' | 'pin'
    changed_fields_json TEXT NOT NULL,           -- JSON array of mutated field groups for field-level merge
    payload_json     TEXT NOT NULL,
    base_rev         INTEGER NOT NULL DEFAULT 0,
    client_ts_ms     INTEGER NOT NULL,
    retry_count      INTEGER NOT NULL DEFAULT 0,
    next_retry_at_ms INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX idx_outbox_retry ON sync_outbox(next_retry_at_ms, seq);

-- 7. Card Version History (Cold on disk; never loaded at boot or summon!)
CREATE TABLE card_revisions (
    id                TEXT PRIMARY KEY,
    card_id           TEXT NOT NULL,             -- No FK cascade so Trash cards keep history for 30 days
    profile_id        TEXT NOT NULL,
    actor_device_id   TEXT NOT NULL,
    actor_device_name TEXT NOT NULL,
    revision_kind     TEXT NOT NULL,             -- 'auto' | 'named' | 'pre_restore' | 'conflict_backup' | 'pre_delete'
    label             TEXT,                      -- Custom name for Named Version or conflict label
    is_pinned         INTEGER NOT NULL DEFAULT 0,
    summary           TEXT NOT NULL,             -- e.g. 'Edited body (+42 words)'
    content_hash      TEXT NOT NULL,             -- SHA-256 of canonical tracked fields (no-op suppression)
    snapshot_json     TEXT NOT NULL,             -- Full tracked card content/config JSON
    conflict_dismissed INTEGER NOT NULL DEFAULT 0,
    synced_to_cloud   INTEGER NOT NULL DEFAULT 0,
    created_at_ms     INTEGER NOT NULL
);
CREATE INDEX idx_revisions_card ON card_revisions(card_id, created_at_ms DESC);
CREATE INDEX idx_revisions_conflict ON card_revisions(card_id, revision_kind, conflict_dismissed)
    WHERE revision_kind = 'conflict_backup' AND conflict_dismissed = 0;

-- 8. Recently Deleted (30-day Trash) & Workspace Activity Log
CREATE TABLE trash_items (
    id                TEXT PRIMARY KEY,          -- Matches original card/profile UUID for 1-click re-linking
    item_type         TEXT NOT NULL,             -- 'card' | 'profile'
    profile_id        TEXT NOT NULL,             -- Owning profile UUID (self for profile)
    title             TEXT NOT NULL,
    card_type         TEXT,                      -- NULL for profile
    snapshot_json     TEXT NOT NULL,             -- Full card JSON (or profile + child cards bundle)
    deleted_by_device TEXT NOT NULL,
    deleted_at_ms     INTEGER NOT NULL,
    expires_at_ms     INTEGER NOT NULL,          -- deleted_at_ms + 30 days
    synced_to_cloud   INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX idx_trash_profile ON trash_items(profile_id, deleted_at_ms DESC);
CREATE INDEX idx_trash_expires ON trash_items(expires_at_ms);

CREATE TABLE workspace_activity (
    id                TEXT PRIMARY KEY,
    profile_id        TEXT NOT NULL,
    actor_device_name TEXT NOT NULL,
    event_type        TEXT NOT NULL,             -- 'renamed' | 'card_created' | 'card_deleted' | 'card_restored' | 'conflict_saved'
    target_card_id    TEXT,
    target_title      TEXT NOT NULL,
    created_at_ms     INTEGER NOT NULL
);
CREATE INDEX idx_activity_profile ON workspace_activity(profile_id, created_at_ms DESC);
```

### 2.3 How `CanvasStore` Writes to SQLite Without Regressing Performance
- **In-memory hot path unchanged:** `CanvasStore` still loads active profiles, cards, overrides, drafts, and settings into `cardsById`, `cardIdsByProfile`, `backlinksByTarget`, and lazy `searchIndexByProfile` at launch. **`card_revisions`, `trash_items`, and `workspace_activity` are NOT loaded into RAM at launch.**
- **Granular dirty persistence (replaces full-file JSON rewrite):**
  - Instead of serializing all 3,000 cards to JSON on every edit, `CanvasStore` queues fine-grained `SQLiteWriteBatch` commands (`upsertCard(card, changedFields)`, `upsertProfile(profile)`, `deleteCard(id, trashSnapshot)`, `updateLocalState(...)`) onto `CanvasStorePersistence`'s serial queue.
  - High-frequency drags/resizes still run 100% in SwiftUI `@State` / Zustand local state at 60/120 Hz and execute **one single `UPDATE cards SET frame_json=?, z_index=?, updated_at_ms=? WHERE id=?` row write** on drag-end (`< 0.3 ms`!).
  - Typing in `CardEditorView` keeps the existing `250 ms` debounce for SQLite commits and a `1.5 s` debounce for enqueueing into `sync_outbox`.
  - When a synced card or profile mutates, the exact same SQLite transaction writes the row update AND inserts/coalesces the corresponding `sync_outbox` entry (so app crash mid-edit can never leave local state and `sync_outbox` out of sync!).
- **Safe Label-Image Pruning (History & Trash Aware):**
  - Update `CanvasStore.pruneUnreferencedImageAssets()` to run off-main-actor via `SummonSQLiteStore.allReferencedImageAssetIds()`, passing the **union** of `image_asset_id` across live `cards` ∪ `card_revisions` ∪ `trash_items` ∪ `sync_outbox` to `ImageAssetStore.pruneUnusedAssets(keeping:)`. Pruning only live `cardsById` would prematurely delete PNGs needed for Version History restores, 30-day Trash restores, or pending outbox uploads.

---

## 3. Cloud Backend Schema (RDS PostgreSQL) & REST API Contract

### 3.1 PostgreSQL Schema (`backend/migrations/001_initial_schema.sql`)

```sql
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Summon's own stable user identity (Auth0 stays cleanly swappable!)
-- users.email holds the primary contact email; auth_identities.email holds each linked provider's email (e.g. Apple Hide My Email + Google).
CREATE TABLE users (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email                TEXT NOT NULL,
    email_normalized     TEXT NOT NULL UNIQUE,
    email_verified       BOOLEAN NOT NULL DEFAULT FALSE,
    display_name         TEXT NOT NULL DEFAULT '',
    storage_bytes_used   BIGINT NOT NULL DEFAULT 0,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- External identity provider links (multiple Auth0 providers -> one users.id)
CREATE TABLE auth_identities (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    provider             TEXT NOT NULL,          -- 'auth0' | 'google-oauth2' | 'apple'
    provider_sub         TEXT NOT NULL,          -- Full Auth0 user_id e.g. 'google-oauth2|123...'
    email                TEXT,
    apple_refresh_token_enc TEXT,                -- AES-256-GCM encrypted IdP refresh token for Guideline 5.1.1(v) revocation
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_sub)
);
CREATE INDEX idx_auth_identities_user ON auth_identities(user_id);

-- Unified StoreKit 2 + Stripe orthogonal entitlement (one authoritative row per user)
CREATE TABLE entitlements (
    user_id                       UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    pro_unlocked_permanently      BOOLEAN NOT NULL DEFAULT FALSE,   -- True forever after $29 Summon Pro purchase
    stripe_pro_payment_intent_id  TEXT UNIQUE,
    source                        TEXT NOT NULL DEFAULT 'none',     -- 'none' | 'stripe' | 'apple_iap'
    status                        TEXT NOT NULL DEFAULT 'inactive', -- Cloud Sync status: 'active' | 'grace_period' | 'lapsed' | 'inactive'
    billing_interval              TEXT,                             -- 'monthly' | 'annual' | NULL
    cancel_at_period_end          BOOLEAN NOT NULL DEFAULT FALSE,
    stripe_customer_id            TEXT UNIQUE,
    stripe_subscription_id        TEXT UNIQUE,
    apple_original_transaction_id TEXT UNIQUE,
    current_period_end            TIMESTAMPTZ,
    cloud_archive_until           TIMESTAMPTZ,                      -- >= current_period_end + 90 days on lapse
    updated_at                    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE processed_stripe_events (
    event_id      TEXT PRIMARY KEY,
    event_type    TEXT NOT NULL,
    processed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_processed_stripe_events_processed_at ON processed_stripe_events(processed_at);

CREATE TABLE devices (
    id                   UUID PRIMARY KEY,                         -- Client-generated stable device UUID
    user_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_name          TEXT NOT NULL,
    platform             TEXT NOT NULL,                            -- 'macos' | 'windows'
    edition              TEXT NOT NULL,                            -- 'Summon' | 'Summon Direct' | 'Summon Windows'
    os_version           TEXT NOT NULL,
    app_version          TEXT NOT NULL,
    last_synced_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at           TIMESTAMPTZ,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_devices_user ON devices(user_id) WHERE revoked_at IS NULL;

-- Workspaces (owner_user_id ready for v2.0 Multiplayer workspace_members)
CREATE TABLE workspaces (
    id                        UUID PRIMARY KEY,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name                      TEXT NOT NULL,
    creation_order            INT NOT NULL,
    master_list_frame         JSONB NOT NULL,
    master_list_scroll_offset DOUBLE PRECISION NOT NULL DEFAULT 0,
    extra_fields              JSONB NOT NULL DEFAULT '{}',
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,                         -- Non-null = in 30-day Trash
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_workspaces_owner ON workspaces(owner_user_id);

CREATE TABLE cards (
    id                        UUID PRIMARY KEY,
    workspace_id              UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    card_type                 TEXT NOT NULL,
    title                     TEXT NOT NULL,
    card_description          TEXT NOT NULL DEFAULT '',
    segments                  JSONB NOT NULL DEFAULT '[]',
    label_mode                TEXT NOT NULL DEFAULT 'text',
    show_title_on_card        BOOLEAN NOT NULL DEFAULT TRUE,
    symbol_name               TEXT,
    image_asset_id            CHAR(64),
    terminal_directory        TEXT NOT NULL DEFAULT '',
    terminal_command          TEXT NOT NULL DEFAULT '',
    terminal_shell            TEXT,
    show_mini_terminal        BOOLEAN NOT NULL DEFAULT FALSE,
    browser_url               TEXT NOT NULL DEFAULT 'https://google.com',
    browser_expanded_frame    JSONB,
    background_color_hex      TEXT NOT NULL,
    foreground_color_hex      TEXT NOT NULL,
    color_preset_id           TEXT,
    is_dedicated_visible      BOOLEAN NOT NULL DEFAULT TRUE,
    has_been_displayed        BOOLEAN NOT NULL DEFAULT TRUE,
    frame                     JSONB NOT NULL,
    z_index                   INT NOT NULL DEFAULT 0,
    extra_fields              JSONB NOT NULL DEFAULT '{}',
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_cards_owner ON cards(owner_user_id);
CREATE INDEX idx_cards_workspace ON cards(workspace_id);

CREATE TABLE custom_themes (
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    id                   TEXT NOT NULL,
    name                 TEXT NOT NULL,
    payload              JSONB NOT NULL,
    server_rev           BIGINT NOT NULL DEFAULT 1,
    field_timestamps     JSONB NOT NULL DEFAULT '{}',
    deleted_at           TIMESTAMPTZ,
    created_at           TIMESTAMPTZ NOT NULL,
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_user_id, id)
);

CREATE TABLE user_preferences (
    user_id              UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    ergonomics           JSONB NOT NULL DEFAULT '{}',              -- editorFrame, recentCardTypes
    active_appearance    JSONB NOT NULL DEFAULT '{}',              -- opt-in synced appearance snapshot
    shortcuts_by_os      JSONB NOT NULL DEFAULT '{}',              -- { "macos": {...}, "windows": {...} }
    server_rev           BIGINT NOT NULL DEFAULT 1,
    field_timestamps     JSONB NOT NULL DEFAULT '{}',
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Monotonic per-user change log powering O(changed rows) cursor pulls (eliminates clock-skew bugs!)
CREATE TABLE sync_changes (
    seq                  BIGSERIAL PRIMARY KEY,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    entity_type          TEXT NOT NULL,                            -- 'workspace' | 'card' | 'custom_theme' | 'preferences' | 'revision' | 'trash'
    entity_id            TEXT NOT NULL,
    server_rev           BIGINT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_sync_changes_owner_seq ON sync_changes(owner_user_id, seq);

-- Idempotency table preventing duplicate mutations on network retries (pruned after 7 days)
CREATE TABLE applied_mutations (
    mutation_id          UUID PRIMARY KEY,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    response_json        JSONB NOT NULL,
    applied_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_applied_mutations_age ON applied_mutations(applied_at);

-- Card Version History (author + device attributed for seamless v2.0 Multiplayer reuse; JSONB TOAST-compressed in Postgres)
CREATE TABLE card_revisions (
    id                   UUID PRIMARY KEY,
    card_id              UUID NOT NULL,
    workspace_id         UUID NOT NULL,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_device_id      UUID,
    actor_device_name    TEXT NOT NULL,
    revision_kind        TEXT NOT NULL,                            -- 'auto' | 'named' | 'pre_restore' | 'conflict_backup' | 'pre_delete'
    label                TEXT,
    is_pinned            BOOLEAN NOT NULL DEFAULT FALSE,
    summary              TEXT NOT NULL,
    content_hash         CHAR(64) NOT NULL,
    snapshot             JSONB NOT NULL,
    byte_size            INT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_card_revisions_lookup ON card_revisions(owner_user_id, card_id, created_at DESC);
CREATE INDEX idx_card_revisions_prune ON card_revisions(created_at) WHERE is_pinned = FALSE;

CREATE TABLE workspace_activity (
    id                   UUID PRIMARY KEY,
    workspace_id         UUID NOT NULL,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_device_name    TEXT NOT NULL,
    event_type           TEXT NOT NULL,
    target_card_id       UUID,
    target_title         TEXT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_workspace_activity_lookup ON workspace_activity(owner_user_id, workspace_id, created_at DESC);

CREATE TABLE assets (
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    sha256               CHAR(64) NOT NULL,
    byte_size            INT NOT NULL,
    s3_key               TEXT NOT NULL,                            -- users/<user_id>/assets/<sha256>.png
    uploaded_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_user_id, sha256)
);
```

### 3.2 REST API Contract (`https://api.getsummon.app/v1`)

All authenticated routes require `Authorization: Bearer <Auth0 access JWT>` (audience `https://api.getsummon.app`) and `X-Summon-Device-Id: <device_uuid>` (for desktop clients). Middleware validates the JWT signature against Auth0 JWKS, resolves `users.id`, rejects revoked devices (`401 SESSION_REVOKED`), and checks email verification (`403 EMAIL_UNVERIFIED`) + active `hasCloudSync` entitlement (`402 PRO_REQUIRED`) on sync-write routes.

| Method & Path | Purpose | Request / Response Highlights |
| --- | --- | --- |
| `GET /v1/me` | Bootstrap user profile, linked providers, orthogonal entitlement (`tier`, `hasLocalPro`, `hasCloudSync`, `proUnlockedPermanently`, `cloudArchiveUntil`), quota (`storageBytesUsed`, `2 GB` limit), and `cloudWorkspaceCount` (used to detect Scenario A/B/C first sign-in!). | Returns `{ user, identities, entitlement, quota, cloudWorkspaceCount, latestCursor }` (zero automatic countdown trials; see [Cloud Hosting & Billing Plan §3.2](cloud-hosting-and-billing-launch-plan.md#32-shared-contract-pre-hijacking-paid-account-guard--resolvedentitlement-bil02)). |
| `POST /v1/devices/register` | Upserts current Mac/PC in `devices` (updates edition label when switching `Summon` ↔ `SummonDirect` on one Mac!). | `{ deviceId, deviceName, platform, edition, osVersion, appVersion }` → `{ device }`. |
| `GET /v1/devices` · `PATCH /v1/devices/:id` · `DELETE /v1/devices/:id` · `POST /v1/devices/revoke-others` | List signed-in computers, rename device, remotely sign out one device or all other devices (sets `revoked_at = now()` + revokes Auth0 refresh token). | Revoked device immediately gets `401 SESSION_REVOKED` on next sync, transitions cleanly to Session Expired, and keeps local data intact. |
| `POST /v1/account/link-identity` · `DELETE /v1/account/identities/:provider/:sub` | Explicit authenticated linking/unlinking of Google, Apple, or Email/Password. Enforces fresh auth (`auth_time <= 5 min`), `email_verified = true`, and last-method unlink guard (`400 LAST_AUTH_METHOD`). | Calls Auth0 Management API server-side + updates `auth_identities`. |
| `GET /v1/account/export` | Generates a downloadable `.summon.json` (`exportVersion: 1`) containing all synced workspaces, cards, `My Themes`, and Base64 PNGs (accessible even during 90-day lapse archive!). | Streams or returns short-lived presigned S3 download URL for large archives. |
| `DELETE /v1/account` | Permanent Account Deletion (Guideline 5.1.1(v)). Requires fresh auth (`auth_time <= 5 min`) + `{ confirm: "DELETE" }`. | Atomically cancels Stripe sub, revokes Apple/Google tokens, deletes S3 `users/<id>/*`, deletes `users` row (`CASCADE`), deletes Auth0 user, emails confirmation via SES. |
| `POST /v1/sync/push` | Idempotent batched push (max 100 mutations/request) executed in one Postgres transaction sorted parent→child (`workspace` → `card` → `custom_theme` → `preferences` → `revision` → `trash`; deletes reversed) with field-level merge, automatic `conflict_backup` creation, quota enforcement (`2 GB`, `25,000` cards, `200` named versions/card), and monotonic `sync_changes` logging. | `{ mutations: [...] }` → `{ results: [{ mutationId, status: "applied"|"merged"|"conflict_backup_saved", serverRev, conflictRevisionId? }], latestCursor }`. |
| `GET /v1/sync/pull?cursor=<seq>&limit=500` | Incremental cursor pull returning changed workspaces, cards, custom themes, preferences, Trash tombstones, and sync-relevant revisions (`conflict_backup` + pinned Named Versions so conflict banners appear on all devices immediately) since `cursor`. | Returns `{ changes: { workspaces, cards, customThemes, preferences, revisions, trash }, nextCursor, hasMore }`. |
| `POST /v1/assets/presign-upload` · `POST /v1/assets/presign-download` | Batch presigned S3 URLs (`5 min` TTL) for SHA-256 PNGs (`<= 5 MB` sanitized PNG cap; deduplicated via `assets` PK check). | Upload returns `{ alreadyExists: [...], uploadUrls: [{ sha256, putUrl }] }`. |
| `GET /v1/cards/:id/revisions` · `POST /v1/cards/:id/revisions` · `PATCH /v1/revisions/:id` | List revisions (paginated, filterable by `pinnedOnly`), push coalesced/named/pre-restore revisions, rename/pin/unpin a revision (enforcing `200` pinned/card soft cap). | Metadata list omits heavy `snapshot` JSON until a revision is clicked (`GET /v1/revisions/:id`), keeping drawer open instant! |
| `GET /v1/trash` · `POST /v1/trash/:id/restore` · `DELETE /v1/trash/:id` · `POST /v1/trash/empty` | List 30-day Trash (cards + workspaces), restore with original UUID, permanent delete, or empty Trash (immediately freeing quota). | Also returns `workspace_activity` via `GET /v1/workspaces/:id/activity`. |
| `POST /v1/billing/apple/verify` · `POST /v1/billing/webhooks/apple` | Direct StoreKit 2 JWS transaction verification (from macOS MAS client) + Apple App Store Server Notifications V2 webhook. | Uses `@apple/app-store-server-library` `SignedDataVerifier` with Apple Root CA - G3, `bundleId: "com.summon.app"`, `appAppleId`, `Environment.PRODUCTION`/`SANDBOX`. |
| `POST /v1/billing/stripe/checkout` · `POST /v1/billing/stripe/portal` · `GET /v1/billing/stripe/pro-receipt` · `POST /v1/billing/webhooks/stripe` | Multi-SKU Stripe Checkout (`pro_lifetime` `$29` one-time, `cloud_sync_monthly` `$3.99/mo`, `cloud_sync_annual` `$36/yr`), isolated `Summon Billing Portal`, on-demand `$29` receipt lookup, and 10-event idempotent webhook state machine. | Full specification in [Cloud Hosting & Billing Plan §4](cloud-hosting-and-billing-launch-plan.md#4-stripe-checkout-tax-isolated-portal-fresh-receipt--10-event-webhooks-bil03). |

**Canonical Wire Envelopes (`shared/sync-contract/sync-wire-v1.schema.json`):**

```json
// POST /v1/sync/push (request)
{
  "mutations": [
    {
      "mutationId": "A7E21C10-...", "entityType": "card", "entityId": "4B109F2E-...",
      "operation": "upsert", "baseRev": 4, "clientTimestamp": "2026-11-28T19:14:02Z",
      "changedFields": ["segments", "title"], "payload": { /* canonical Card JSON */ }
    }
  ]
}

// POST /v1/sync/push (response)
{
  "results": [
    { "mutationId": "A7E21C10-...", "status": "conflict_backup_saved", "serverRev": 6, "conflictRevisionId": "9D21F0..." }
  ],
  "latestCursor": 4812
}

// Error envelope (all 4xx/5xx responses)
{ "error": { "code": "PRO_REQUIRED", "message": "Upgrade to Pro to sync changes.", "retryAfterSeconds": null } }
```

---

## 4. Auth0, Keychain, Billing & Deletion Implementation Details

### 4.1 Auth0 Configuration & Native PKCE Flows
- **Auth0 Tenant Setup (`auth.getsummon.app`):**
  1. Create one **Native Application** (`Summon Desktop`, PKCE enabled, `Authorization Code` + `Refresh Token`, **Refresh Token Rotation ON** with **10-second reuse leeway**, allowed callbacks: `summon://auth/callback`, `http://127.0.0.1/callback`; allowed logout URLs matching).
  2. Create one **Single Page Application** (`Summon Web Portal`, callbacks `https://account.getsummon.app/callback`).
  3. Create one **API** (`https://api.getsummon.app`, RS256, `15 min` access token TTL) and one **Machine-to-Machine Application** (scoped strictly to `read:users`, `read:user_idp_tokens`, `update:users`, `delete:users` — credentials stored **only** in AWS Secrets Manager, never shipped in any client!).
  4. Enable **Connections**: Username-Password-Authentication (NIST policy: min `12` chars, max `128`, no forced symbol/case complexity, verification email enabled via custom **Amazon SES SMTP** `no-reply@getsummon.app`), **Google** (`openid email profile`), and **Sign in with Apple** (configured with Apple Services ID for web/Windows + macOS bundle IDs, Hide My Email relay domain `getsummon.app`).
  5. Attach one lightweight **Auth0 Pre-User-Registration Action** checking passwords against the free Have I Been Pwned k-anonymity range API (`https://api.pwnedpasswords.com/range/<5-char-sha1-prefix>`) and rejecting known-breached passphrases cleanly.
  6. Attach one **Auth0 Post-Login Action** performing two jobs:
     - **Custom Access-Token Claims (avoids per-request `/userinfo` calls):** Inject `https://getsummon.app/email`, `https://getsummon.app/email_verified`, and `https://getsummon.app/auth_time` (Unix epoch of interactive authentication) into the access JWT via `api.accessToken.setCustomClaim(...)` so backend JWT middleware can enforce verification and the 5-minute fresh-auth gate locally in RAM.
     - **Pre-Hijacking Defense:** If a Google/Apple verified login matches an existing **unverified** email/password Auth0 user, mark it for clean replacement; if it matches an existing **verified** different-provider user, return a structured `account_link_required` error query param so Summon displays the explicit password-sign-in-to-link interstitial (never silently merging!).
  7. **Apple & Google Token Revocation (`DELETE /v1/account`):** Because Auth0's `DELETE /api/v2/users/{id}` does not call Apple's revocation API automatically, the backend reads the user's Apple/Google IdP refresh token via the M2M Management API (`read:user_idp_tokens`) at first login/link, stores it KMS-encrypted in `auth_identities.apple_refresh_token_enc`, and on `DELETE /v1/account` mints a short-lived ES256 Apple client-secret JWT (from the Apple `.p8` key in Secrets Manager) to POST `https://appleid.apple.com/auth/revoke` (and `https://oauth2.googleapis.com/revoke` for Google) before deleting the Auth0 user.
- **macOS Native Implementation (`AuthSessionManager.swift` — Zero Auth0.swift SDK Required):**
  1. Generate `codeVerifier` (32 random bytes via `SecRandomCopyBytes`, base64url) and `codeChallenge = base64url(SHA256(codeVerifier))` via `CryptoKit`, plus random `state` and `nonce`.
  2. Set `store.isPresentingAuxiliaryModal = true` (matching `NativePanelPresenter` in `WorkspaceExchangeViews.swift` so `OverlayWindowController`'s blur handler never dismisses or fights the sheet), call `NSApp.activate(ignoringOtherApps: true)`, and present `ASWebAuthenticationSession(url: authorizeURL, callbackURLScheme: "summon")` with `presentationContextProvider` returning the active `settingsWindow` (or `OverlayPanel`), requesting scopes `openid profile email offline_access` and `audience=https://api.getsummon.app`. Reset `store.isPresentingAuxiliaryModal = false` on completion/cancel.
  3. On callback `summon://auth/callback?code=...&state=...`: verify `state`, POST to `https://auth.getsummon.app/oauth/token` with `code` + `codeVerifier`, store `{ accessToken, refreshToken, idToken, expiresAt }` in `KeychainSessionStore`.
  4. Register `CFBundleURLTypes` (`summon`) in `Summon/Resources/Info.plist`.
- **macOS Dual-Build Shared Keychain (`KeychainSessionStore.swift`):**
  - Signed `Summon.entitlements` and `SummonDirect.entitlements` both add:
    ```xml
    <key>keychain-access-groups</key>
    <array>
      <string>$(AppIdentifierPrefix)com.summon.shared</string>
    </array>
    ```
  - Unsigned entitlements (`Summon.unsigned.entitlements`, `SummonDirect.unsigned.entitlements`) intentionally omit `keychain-access-groups` so `CODE_SIGN_IDENTITY="-"` builds and `SummonTests` continue passing!
  - `KeychainSessionStore` checks `StorageLocationResolver.isValidMacOSAppGroupIdentifier(...)` (same 10-char Team ID guard): when signed, writes with `kSecAttrAccessGroup = "<TEAM_ID>.com.summon.shared"`; when unsigned, omits `kSecAttrAccessGroup` (falls back to default app Keychain). Always sets `kSecAttrAccessible = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and `kSecAttrSynchronizable = kCFBooleanFalse` (never synced via iCloud Keychain to avoid refresh-token rotation races!).
- **Windows Implementation (`windows/src/main/sync/authSession.ts`, Phase W3):**
  - Spin up an ephemeral `http.createServer` bound strictly to `127.0.0.1` on OS-assigned port `0`, open `https://auth.getsummon.app/authorize?...&redirect_uri=http://127.0.0.1:<port>/callback` via `shell.openExternal`, exchange PKCE code in Main, and encrypt tokens via Electron `safeStorage.encryptString()` (Windows DPAPI current-user scope) stored strictly outside portable folders.

### 4.2 Plan Capacity Policy & StoreKit 2 + Stripe Enforcement
- **`Summon Free` Capacity Policy (`1` Workspace, `15` Active Cards — Zero Feature Gating, Zero Countdown Trial):**
  - Enforced via pure `PlanCapacityPolicy` across `CanvasStore` and Windows `WorkspaceController` (full specification in [Cloud Hosting & Billing Plan §6.1](cloud-hosting-and-billing-launch-plan.md#61-pure-world-plancapacitypolicy--orthogonal-entitlementstate) and [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md)):
    - Allow unconditionally when `entitlement.hasLocalPro == true` (`$29` one-time `Summon Pro` or active `Cloud Sync`) or test toggle `enforcePlanLimits == false`.
    - Otherwise allow `createProfile` when `profiles.count < 1`, allow `createCard` when `totalActiveCardCount < 15`, replace an empty default workspace in place on Starter Board / single-workspace import, and never block reading, copying, running, editing, or exporting existing items above `1/15`.
- **Mac App Store (`StoreKitBillingManager.swift`, compiled under `#if !DIRECT_DISTRIBUTION`):**
  - Never display external Stripe checkout links inside the Mac App Store binary (Apple Guideline 3.1.3(b)).
  - At launch, attach a detached `Task` iterating `Transaction.updates`; on purchase, call `product.purchase(options: [.appAccountToken(internalUserId)])`, send `result.jwsRepresentation` to `POST /v1/billing/apple/verify`, and call `await transaction.finish()` only after server acknowledgment (or locally on verified StoreKit entitlement while offline, syncing JWS on reconnect).
- **Direct / Windows / Web Billing:** Opens `https://account.getsummon.app/billing?checkout=<sku>` (full Auth-first checkout, Stripe Tax, isolated portal, and `summon://billing/refresh` unlock specified in [Cloud Hosting & Billing Plan §4–§6](cloud-hosting-and-billing-launch-plan.md)).

---

## 5. Sync Engine, Conflict Resolution & Version History Internals

### 5.1 Sync Triggering, Hydration & First Sign-In Flows
1. **Triggers (All Off-Main-Actor inside `SyncCoordinator`):**
   - **Push:** Coalesced `1.5 s` after typing stops; immediate flush on Card Editor close, drag/resize commit, theme save, profile switch, Sync ON/OFF toggle, and orderly Quit (best-effort `2 s` timeout on Quit; remaining items stay safely in `sync_outbox` for next launch!).
   - **Pull:** App launch, macOS `NSWorkspace.didWakeNotification` / network recovery (`NWPathMonitor`), **non-blocking fire-and-forget on overlay summon** (strictly detached—never delays `< 150 ms` summon!), `45 s` background heartbeat while running, and manual **Sync Now**.
   - **Backoff:** Exponential with jitter (`2s, 4s, 8s, 16s, 32s, 60s, max 300s`) on `5xx`/network errors; pauses immediately on `401`/`402`/`403`/`413`.
2. **First Sign-In Decision Tree (Matches Spec Scenarios A–D Exactly):**
   - On sign-in, call `GET /v1/me`:
     - **Different `owner_user_id` stored in `local_device_state` (Scenario D — Account Switch):** Never auto-upload! Show Account Switch modal (**Start Clean [Default]** — exports a safety backup `summon.prev-account.sqlite`, clears local workspaces, pulls Account B — vs. **Import & Merge Local Workspaces**).
     - **`cloudWorkspaceCount == 0` (Scenario A — First Computer):** Enqueue all local profiles, cards, `My Themes`, and referenced assets into `sync_outbox` silently in background.
     - **`cloudWorkspaceCount > 0` AND local store is untouched default** (`profiles.count == 1 && profiles[0].name == "Personal" && cards.isEmpty && customThemes.isEmpty`) **(Scenario B — New Second Computer):** Silently replace empty default placeholder and pull full cloud state (`cursor = 0`).
     - **`cloudWorkspaceCount > 0` AND local store has user data (Scenario C — Collision):** Present **First Sign-In Merge modal** before pushing or pulling:
       - **Merge Both (Recommended):** Rename colliding local profile names (`"<Name> (<DeviceName>)"`) and colliding `My Themes` names (`"<Name> (This Device)"`), pull cloud, push local.
       - **Keep Local Data as Local-Only + Download Cloud:** Set `sync_enabled = 0` on existing local profiles, pull cloud.
       - **Replace This Computer With Cloud:** Write `summon.pre-sync.sqlite` backup via `VACUUM INTO`, wipe local synced tables, pull cloud.

### 5.2 Deterministic Field-Level Merge & Option-B Sync OFF (`SyncConflictResolver`)
Implemented as a **100% pure, zero-I/O module** in Swift (`SyncConflictResolver.swift`), TypeScript backend (`backend/src/sync/conflictResolver.ts`), and Windows (`windows/src/shared/syncConflictResolver.ts`), validated against `shared/sync-contract/conflict-test-vectors.json`:
- **Tracked Card Field Groups:** `title`, `cardDescription`, `segments`, `appearance` (`labelMode`, `showTitleOnCard`, `symbolName`, `imageAssetId`, colors), `frame` (`frame`, `zIndex`, `isDedicatedVisible`, `hasBeenDisplayedOnCanvas`), `terminalConfig` (`terminalDirectory`, `terminalCommand`, `terminalShell`, `showMiniTerminalOnCard`), `browserConfig` (`browserURL`, `browserExpandedFrame`).
- **Resolution Rules (Server-Authoritative on Push):**
  1. If `mutation.baseRev == current.serverRev`: fast-path apply, bump `server_rev += 1`.
  2. If `mutation.baseRev < current.serverRev`: compare `mutation.changedFields` against fields modified since `baseRev` (via `field_timestamps`):
     - **Disjoint fields (e.g., frame vs. segments):** Merge cleanly! Bump `server_rev += 1`, return `status: "merged"`.
     - **Overlapping field (e.g., both edited `segments` offline):** Keep the edit with the newer authoritative timestamp on the live card, AND insert the losing edit as a `conflict_backup` row in `card_revisions` (`label: "Conflict backup · <DeviceName>"`, `conflict_dismissed = 0`). Return `status: "conflict_backup_saved"`.
     - **Edit vs. Delete:** If target has `deleted_at != NULL`, clear `deleted_at = NULL` (reviving card/workspace), apply edit, log `workspace_activity` entry.
     - **Remote Workspace Delete vs. Local-Only Cards (Client Pull):** If a pulled workspace deletion arrives on a computer whose `cards` table contains `sync_mode = 'local_only'` cards in that workspace, move synced cards to Trash and flip that local workspace to `sync_enabled = 0` keeping its `local_only` cards untouched + surface banner.
     - **Custom Theme Same-Field Conflict:** Keep newer edit on `"<Name>"` and insert competing edit as new `CustomTheme` titled `"<Name> (Conflict — <DeviceName>)"`.
- **Open-Editor Live Protection:** If `SyncCoordinator` pulls an update for `store.editingCardId`:
  - Clean editor → apply smoothly and bump `store.editorReloadVersion`.
  - Dirty unsaved editor → merge untouched fields immediately; defer same-field remote updates until the user pauses/closes, routing cleanly through `conflict_backup` so the user's typing cursor is NEVER yanked mid-sentence!
- **Sync-OFF Option B Implementation (Zero `Local Fork` Complexity):**
  - **Keep Cloud Copy & Duplicate as Local-Only (Default):**
    - Card: clone row with fresh uppercase `UUID()`, `title = "\(card.title) (Local)"`, `sync_mode = "local_only"`, `server_rev = 0`. Original cloud card stays untouched.
    - Workspace: clone profile with fresh `UUID()`, `name = "\(profile.name) (Local)"`, `sync_enabled = 0`, clone all cards with fresh UUIDs and atomically remapped internal `@` `targetCardId`s (reusing `WorkspaceExchangeService`'s exact UUID-remap helper!).
  - **Move to Local Only (Remove From Cloud):**
    - Flip local card `sync_mode = "local_only"` (or profile `sync_enabled = 0`), enqueue a cloud `delete` mutation (moving the cloud copy to 30-day Trash so other computers remove it on next pull), and leave the local row intact with `server_rev = 0`.
- **Cross-Boundary `@` Reference Display Hints:**
  - When pushing a synced Snippet card containing a `.reference(CardReference)` whose target card is `local_only` on the origin computer, the outgoing wire JSON attaches optional non-sensitive metadata `{ occurrenceId, targetCardId, lastKnownTitle, originDeviceName }` (never body text!). Other computers preserve `targetCardId` verbatim (Invariant S1), display `@Title · Local on <DeviceName>`, block partial copy with Summon's standard error banner, and heal automatically the moment the target turns `Sync = ON`.

### 5.3 Version History Coalescer & Structured Diff Engine
- **`VersionHistoryRecorder` (Pure State Machine):**
  - Tracks canonical content hash (`SHA-256` of `title`, `cardDescription`, `segments`, `labelMode`, `symbolName`, `imageAssetId`, `colors`, `terminalDirectory`, `terminalCommand`, `terminalShell`, `showMiniTerminal`, `browserURL` — **strictly excluding `frame`, `zIndex`, `browserExpandedFrame`, and `isDedicatedVisible`** so dragging/resizing never creates history!).
  - Seals a `card_revisions` row on: `2 min` inactivity timer, `10 min` continuous-edit timer, or explicit session end (editor close, card switch, overlay dismiss, quit, sync push).
  - **60-second coalesce:** If the most recent revision on that card is `revision_kind == "auto"`, from the same `actor_device_id`, and `< 60 s` old, UPDATE that revision row in place instead of inserting a duplicate!
  - **No-op suppression:** If `newContentHash == lastSealedHash`, record nothing.
  - **Local pruning:** For `Basic` / `local_only` cards, keep the newest `30` non-pinned auto revisions per card (`DELETE FROM card_revisions WHERE card_id = ? AND is_pinned = 0 AND id NOT IN (SELECT id FROM card_revisions WHERE card_id = ? AND is_pinned = 0 ORDER BY created_at_ms DESC LIMIT 30)`).
- **`SnippetDiffEngine` (Off-Main-Actor Myers Diff):**
  - Flattens `ContentSegment[]` into an array of typed tokens: `.word(String)` (preserving exact whitespace/newlines) and `.reference(targetCardId: UUID, displayTitle: String)`.
  - Runs standard `O(ND)` Myers diff on `[DiffToken]` (`maxD = 2000` budget; if UTF-8 size `> 100 KB` or Myers exceeds `maxD`, falls back automatically to line-level diff) returning `[DiffChunk]` (`.unchanged`, `.added`, `.removed`) rendered as green/red text spans + green/red inline `@` chips!
- **Restore Safety & Smart Trash Healing:**
  1. Run `ReferenceGraph` cycle check on the target revision's `segments` against current live cards. If restoring would create a cycle (`A → B → A`), block live injection and offer **Duplicate as New Card** or **Restore Without Cyclic Reference**.
  2. Insert a `pre_restore` snapshot of the current card state first (Invariant S5).
  3. Apply revision content/config while preserving `card.id`, `card.frame`, `card.zIndex`, and `card_local_overrides` (never wiping local Terminal directory or shell overrides!).
  4. Check any `.reference(targetCardId)` in the restored revision that is missing from `cardsById`: if `targetCardId` exists in `trash_items`, surface the 1-click **`Restore @<Title> Too`** banner!

---

## 6. Cloud Infrastructure & Mac App Store Privacy Compliance

- **Edge Hosting Stack (`getsummon.app`):** Deployed on **Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Cloudflare Pages + Resend** (`$0/mo` early → `~$5/mo` at scale; full configuration, `wrangler.toml`, `NeonDbPool`, `R2ObjectStorageService`, and secret contract specified in [Cloud Hosting & Billing Plan §1–§2](cloud-hosting-and-billing-launch-plan.md)).
- **Mac App Store Privacy & Entitlement Reconciliation (`SYN05`):**
  - Update `Summon/Resources/PrivacyInfo.xcprivacy` to declare collected linked-to-user data types (Email Address, Name, User ID, Other User Content) with `NSPrivacyTracking = false`.
  - Update `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/privacy_policy.html` (hosted at `https://getsummon.app/privacy`), and `AppStore/Metadata/review_notes.txt` (including a reviewer demo account for App Store Review).
  - Keep `scripts/verify_app_store_ready.sh` asserting `keychain-access-groups` consistency (`$(AppIdentifierPrefix)com.summon.shared`) across signed `Summon.entitlements` and `SummonDirect.entitlements`, matching the App Group check.

---

## 7. Isolated Performance & Correctness Experiments (`EXP-SYNC-*`)

Per Summon's discipline, each non-trivial change below MUST be benchmarked/validated **isolated to that change** (before vs. after) before closing its milestone:

| Experiment ID | Hypothesis & Scope | Pass / Fail Metrics (Measured Before & After) | Fallback if Failed |
| --- | --- | --- | --- |
| **`EXP-SYNC-SQLITE-PERF`** | Replacing `store.json` + `local.json` with unified `summon.sqlite` WAL (`libsqlite3`) maintains or beats current macOS Release `-O` performance at 3,000 cards. | • App boot load (3,000 cards): `<= 120 ms` (vs. current JSON baseline)<br>• Single-card drag/edit SQLite commit: `<= 2 ms` p95<br>• 3,000-card profile switch: `< 30 ms` (preserve `3.43 ms / 30.63 ms` baseline)<br>• 3,000-card `@` search: `< 100 ms`<br>• Overlay summon latency: `< 150 ms` (zero main-actor SQLite calls)<br>• Orderly quit `wal_checkpoint(TRUNCATE)`: `< 100 ms` | Batch bulk imports inside explicit `BEGIN IMMEDIATE ... COMMIT` transactions and tune `sqlite3_prepare_v2` statement caching; verify `synchronous = NORMAL` and zero index bloat. |
| **`EXP-SYNC-DIFF-SCALE`** | Off-main-actor `SnippetDiffEngine` (Myers word + `@`-ref diff with `> 100 KB` line fallback) never stalls the floating Card Editor or Version History drawer. | • `10 KB` snippet diff: `< 10 ms`<br>• `100 KB` snippet diff with 50 `@` chips: `< 50 ms`<br>• `500 KB` fallback line diff: `< 80 ms`<br>• `0 ms` main-actor stall (100% async actor execution + task cancellation when pressing `↑`/`↓` rapidly in timeline). | Lower line-level fallback threshold from `100 KB` to `50 KB` or cap Myers `maxD` at `1000`. |
| **`EXP-SYNC-AUTH0-LINKING`** | Auth0 Universal Login + Post-Login Action + backend Management API reliably handle all 4 account-linking & deletion cases without silent pre-hijacking. | • Unverified password squat + verified Google login → clean claim, zero orphan<br>• Verified password + Google same email → explicit interstitial, never auto-merges<br>• Apple Hide My Email on macOS → seamless sign-in on Windows & Web Portal<br>• `DELETE /v1/account` → verifies RDS cascade, S3 purge, Auth0 deletion, and Apple/Google token revocation return `200`. | Move email-collision routing from Auth0 Action into explicit backend callback handler before issuing Summon session. |

---

## 8. Staged Implementation Plan & Verification Checklist

Execution is structured into four clean, independently testable milestones (tracked in [Personal Cloud Sync Tracker](../maintainers/personal-cloud-sync.md)):

### Stage 1 (`SYN03`): Unified SQLite WAL Storage (`summon.sqlite`) & Local Version History Engine (macOS)
1. Add `libsqlite3.tbd` to `project.yml` (`Summon` + `SummonDirect`) and run `xcodegen generate`.
2. Build `SQLiteDatabase.swift` + `SummonSQLiteStore.swift` implementing the exact §2.2 schema (`user_version = 1`), `0600` permissions, WAL mode, prepared statement cache, `VACUUM INTO` pre-import backup, and 1-time legacy `store.json` import.
3. Swap `CanvasStorePersistence.swift` internals to `SummonSQLiteStore` while keeping `CanvasStore`'s public mutation API and `WorkspaceExchangeService` `.summon.json` export/import 100% intact; update `StorageLocationResolver.swift` to copy `summon.sqlite` (after checkpoint) on App Group migration.
4. Implement `VersionHistoryRecorder.swift` (local 30-revision cap, 2m/10m/60s coalescing, pre-restore snapshots, 30-day local Trash, Activity Log) and `SnippetDiffEngine.swift` (Myers word + `@`-ref diff).
5. Implement `VersionHistoryModalView.swift` and `WorkspaceTrashModalView.swift` (per [UI Design Blueprint](personal-cloud-sync-ui-design.md)), plus Basic tier cap checks (`3` workspaces / `50` cards total; opt-in test flag for benchmark tests creating 3,000 cards).
6. **Automated Verification:** All existing 57+ XCTests pass + new SQLite durability, crash-recovery, coalescing, Myers diff, cycle-guard restore, and Trash tests pass in Release (`-O`); run **`EXP-SYNC-SQLITE-PERF`** and **`EXP-SYNC-DIFF-SCALE`**; `./scripts/verify_app_store_ready.sh` passes 6/6 stages with 0 Swift 6 warnings.

### Stage 2 (`SYN04`): AWS + Auth0 Cloud Backend, Billing & Web Account Portal (`backend/`, `web/`, `shared/sync-contract/`)
1. Create `shared/sync-contract/` JSON schema + conflict/coalescing golden test vectors.
2. Scaffold `backend/` (TypeScript Node 22 + Vitest + AWS CDK stacks: `NetworkStack`, `DataStack`, `ApiStack`) and apply `001_initial_schema.sql` against local Postgres (Docker) for automated integration tests.
3. Implement Auth0 JWT verifier, device management, safe account linking, permanent deletion (`DELETE /v1/account`), idempotent `/v1/sync/push` + field-level merge, cursor `/v1/sync/pull`, presigned S3 assets, revisions/Trash APIs, nightly cleanup job, StoreKit 2 JWS verifier (`@apple/app-store-server-library`), and Stripe checkout/portal/webhooks.
4. Scaffold `web/` (`account.getsummon.app` SPA + Auth0 Universal Login branding template matching OpenAI/Anthropic/Exa tokens in [UI Design Blueprint](personal-cloud-sync-ui-design.md)).
5. **Automated Verification:** `npm run typecheck`, `npm run test` (conflict golden vectors, idempotency, quota enforcement, 90-day lapse archive, Apple JWS & Stripe webhook signature unit tests, full deletion cascade against local Postgres), and `cdk synth` succeeds cleanly.
6. **Human / Account-Gated Setup:** Provision `getsummon.app` DNS in Route 53, request AWS SES production access (`no-reply@getsummon.app`), configure Auth0 tenant (`auth.getsummon.app` + Google + Apple connections), create Stripe products/webhooks, configure App Store Connect products + Server Notifications V2 URL, deploy staging CDK stack, and run **`EXP-SYNC-AUTH0-LINKING`**.

### Stage 3 (`SYN05`): macOS Auth, Sync Engine, StoreKit 2 Billing & Account UI (`Summon/Sync/`, `Summon/Views/Sync/`)
1. Add `AuthenticationServices.framework`, `StoreKit.framework`, `Security.framework` to `project.yml`; add `CFBundleURLTypes` (`summon`) to `Info.plist`; add `keychain-access-groups` (`$(AppIdentifierPrefix)com.summon.shared`) to signed `Summon.entitlements` and `SummonDirect.entitlements`; update `scripts/verify_app_store_ready.sh`.
2. Implement `KeychainSessionStore.swift`, `AuthSessionManager.swift` (`ASWebAuthenticationSession` + PKCE), `SyncAPIClient.swift`, `SyncConflictResolver.swift`, `SyncCoordinator.swift`, and `StoreKitBillingManager.swift` (`#if !DIRECT_DISTRIBUTION`).
3. Implement `AccountSettingsTabView.swift`, `SyncStatusViews.swift` (First Sign-In Merge modal, Account Switch modal, Option-B Sync-OFF dialog, `@LocalCard` chip popover, Basic cap prompt, HUD `•••` sync status + amber dot).
4. Reconcile `PrivacyInfo.xcprivacy`, `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/privacy_policy.html`, and `AppStore/Metadata/review_notes.txt`.
5. **Automated Verification:** Mocked HTTP sync tests covering Scenarios A–D, offline conflict backups, edit-wins-over-delete, remote workspace delete with local-only cards, Option-B Sync OFF, `@` cross-boundary healing, and Basic→Pro→Lapse transitions; full `./scripts/verify_app_store_ready.sh` & `./scripts/build_direct.sh` pass with 0 Swift 6 warnings.
6. **Human / Account-Gated Verification:** Signed dual-build (`Summon` + `SummonDirect`) shared Keychain login test on one Mac; StoreKit Sandbox purchase & renewal; Stripe checkout on `account.getsummon.app` unlocking Pro inside signed Mac App Store build; live 2-Mac sync & offline conflict test; visual sign-off on all new macOS & Web UI screens.

### Stage 4 (`SYN06` / `WIN03`): Windows Electron Sync Integration (`windows/`)
1. Upgrade Windows local store to the identical `summon.sqlite` WAL schema (`windows/src/main/sync/sqliteStore.ts`), preserving `.summon.json` golden fixture parity.
2. Implement `windows/src/main/sync/authSession.ts` (default browser Auth0 Universal Login + loopback PKCE + Electron `safeStorage` DPAPI), `syncCoordinator.ts` (sharing `shared/sync-contract` conflict & coalescing tests), and React Settings → Account + Version History + Trash views matching [UI Design Blueprint](personal-cloud-sync-ui-design.md).
3. **Human / Hardware Verification:** Live macOS ↔ Windows cross-OS sync test (including Sign in with Apple Hide My Email sign-in on Windows, per-device Terminal folder/shell override preservation, and Mac ↔ Windows offline conflict resolution).
