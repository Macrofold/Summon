# Personal Cloud Sync & Version History Tracker (`SYN`)

- **Canonical Feature Specs (v1.5):** [Sync Suite Index](../features/sync/README.md) ([Accounts & Auth](../features/sync/accounts-and-authentication.md) · [Personal Cloud Sync](../features/sync/personal-cloud-sync.md) · [Version History](../features/sync/version-history.md))
- **Active Technical & UI Designs:** [Personal Cloud Sync Technical Design](../projects/personal-cloud-sync-design.md) · [UI & Web Portal Design Blueprint](../projects/personal-cloud-sync-ui-design.md)
- **Research:** [Sync Auth & AWS Hosting Research](../research/sync-auth-and-aws-hosting.md)
- **Revisitable Policy:** [`RP01`](revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal) (decided: replace `store.json` + `local.json` with unified `summon.sqlite` WAL in `SYN03`)

## Current Progress

Product specifications (`SYN01`), visual/component UI design (`SYNC-OQ-07`), and full-stack technical architecture (`SYN02`) are **complete**—covering unified `summon.sqlite` WAL storage, TypeScript/CDK AWS backend (`backend/`), Auth0 Universal Login + decoupled RDS Postgres `users`, direct StoreKit 2 + Stripe billing, `account.getsummon.app` web portal (`web/`), Windows Phase W3 integration, and three isolated experiments (`EXP-SYNC-SQLITE-PERF`, `EXP-SYNC-DIFF-SCALE`, `EXP-SYNC-AUTH0-LINKING`). No runtime code has been written yet; implementation awaits Mike's go-ahead.

## Completed Design Milestones

### `SYN01` — Product Decisions & Visual/Component UI Design (`SYNC-OQ-01`–`10`)
- [x] **Completed November 28, 2026.** Resolved all product/policy decisions (`Basic` 3 workspaces / 50 cards vs. `Pro` 14-day free trial; StoreKit 2 + Stripe unified billing; Auth0 Universal Login; stateless HTTP pull in v1.5; `My Themes` synced + opt-in active-appearance sync; Option-B Sync-OFF Duplicate Local-Only; 90-day Pro / 30-rev Basic card-content history; 30-day Trash; `getsummon.app`) and authored the OpenAI/Anthropic/Exa UI blueprint ([personal-cloud-sync-ui-design.md](../projects/personal-cloud-sync-ui-design.md)) resolving `SYNC-OQ-07`.

### `SYN02` — Technical Architecture & Full-Stack Engineering Design
- [x] **Completed November 28, 2026.** Authored [personal-cloud-sync-design.md](../projects/personal-cloud-sync-design.md): unified `summon.sqlite` WAL DDL (`RP01`), RDS PostgreSQL `001_initial_schema.sql`, `api.getsummon.app/v1` contract, Auth0 PKCE + shared Keychain Access Group / Windows DPAPI, direct StoreKit 2 JWS (`@apple/app-store-server-library`) + Stripe webhooks, `cdk-fck-nat` private RDS networking, `SyncConflictResolver`, `VersionHistoryRecorder`, `SnippetDiffEngine`, and isolated experiments (`EXP-SYNC-*`).

## Implementation & Verification Backlog (Awaiting Implementation Go-Ahead)

### `SYN03` — Unified SQLite WAL Local Storage (`summon.sqlite`) & Local Version History (macOS)
- [ ] **Not started — Technical design ready ([§2 & §5.3](../projects/personal-cloud-sync-design.md#2-unified-local-sqlite-wal-database-summonsqlite)).**
  - [ ] Link Apple `libsqlite3.tbd` in `project.yml` (`Summon` + `SummonDirect`, `xcodegen generate`); build strict-Swift-6 `SQLiteDatabase.swift` & `SummonSQLiteStore.swift` (exact §2.2 schema, `0600` perms, WAL + `synchronous=NORMAL`, prepared statement cache, `VACUUM INTO` pre-import backup, 1-time legacy `store.json` import, `wal_checkpoint(TRUNCATE)` on quit).
  - [ ] Swap `CanvasStorePersistence.swift` internals to `SummonSQLiteStore` with granular per-row writes (preserving `WorkspaceExchangeService` `.summon.json` and `StorageLocationResolver` App Group migration); enforce `Basic` creation caps (`3` workspaces / `50` cards total, never blocking reads/edits/exports).
  - [ ] Build `VersionHistoryRecorder.swift` (2m/10m/60s coalescing, no-op suppression, 30-rev Basic cap, pre-restore snapshots, 30-day Trash, Activity Log), `SnippetDiffEngine.swift` (off-main-actor Myers word + `@`-ref diff, `> 100 KB` line fallback), `VersionHistoryModalView.swift`, and `WorkspaceTrashModalView.swift`.
  - [ ] **`EXP-SYNC-SQLITE-PERF` (Isolated Experiment):** Measure before/after Release `-O` 3,000-card boot load (`<= 120 ms`), single-card write (`<= 2 ms` p95), profile switch (`< 30 ms`), `@` search (`< 100 ms`), summon latency (`< 150 ms`), and quit WAL checkpoint (`< 100 ms`).
  - [ ] **`EXP-SYNC-DIFF-SCALE` (Isolated Experiment):** Measure off-main-actor Myers diff across 10 KB / 100 KB / 500 KB snippets with dense `@` chips (`< 50 ms` @ 100 KB, `0 ms` main-actor stall).
  - [ ] **Agent-Verifiable Checks:** All existing 57+ XCTests + new SQLite durability, coalescing, diff, DAG cycle-guard restore, Trash healing, and Basic-cap tests pass in Release (`-O`); `./scripts/verify_app_store_ready.sh` passes 6/6 stages with 0 Swift 6 warnings.

### `SYN04` — AWS + Auth0 Cloud Backend, Billing & Web Account Portal (`backend/`, `web/`, `shared/sync-contract/`)
- [ ] **Not started — Technical design ready ([§3, §4 & §6](../projects/personal-cloud-sync-design.md#3-cloud-backend-schema-rds-postgresql--rest-api-contract)).**
  - [ ] Add `shared/sync-contract/` JSON schema and conflict/coalescing golden test vectors.
  - [ ] Scaffold `backend/` (TypeScript Node 22, AWS CDK `NetworkStack`/`DataStack`/`ApiStack` with private RDS `db.t4g.micro`, S3 SSE-KMS, S3 Gateway Endpoint, `cdk-fck-nat`, SES, EventBridge nightly cleanup, 14-day CloudWatch log cap + budget alarms) and `001_initial_schema.sql`.
  - [ ] Implement Auth0 JWKS middleware, `/v1/me` (auto 14-day Pro trial), `/v1/devices/*`, `/v1/account/*` (re-auth linking + Guideline 5.1.1(v) `DELETE /v1/account`), `/v1/sync/push` + `/v1/sync/pull`, `/v1/assets/*`, `/v1/revisions/*`, `/v1/trash/*`, direct StoreKit 2 JWS verifier (`@apple/app-store-server-library`) + Apple Server Notifications V2, and Stripe Checkout/Portal/webhooks.
  - [ ] Scaffold `web/` (`account.getsummon.app` SPA + `auth.getsummon.app` Universal Login template per [UI Blueprint §5](../projects/personal-cloud-sync-ui-design.md#5-hosted-web-account-portal-accountgetsummonapp--auth0-universal-login-sync-oq-07e)).
  - [ ] **Agent-Verifiable Checks:** `npm run typecheck`, `npm run test` (golden conflict vectors, idempotency, quotas, 90-day lapse archive, Apple JWS & Stripe webhook tests, Postgres cascade deletion tests), `cdk synth`, and `web/` production build.
  - [ ] **Human / Account-Gated Setup & Verification:** Provision `getsummon.app` DNS in Route 53, exit AWS SES sandbox (`no-reply@getsummon.app` SPF/DKIM/DMARC), configure Auth0 tenant (`auth.getsummon.app`, Google + Sign in with Apple + HIBP Action + SES SMTP), configure Stripe & App Store Connect products/webhooks, deploy staging stack, and execute **`EXP-SYNC-AUTH0-LINKING`**.

### `SYN05` — macOS Auth, Sync Engine, StoreKit 2 Billing & Account UI (`Summon/Sync/`, `Summon/Views/Sync/`)
- [ ] **Not started — Depends on `SYN03` and `SYN04` staging API ([§4 & §5](../projects/personal-cloud-sync-design.md#4-auth0-keychain-billing--deletion-implementation-details)).**
  - [ ] Wire `AuthenticationServices`, `StoreKit`, and `Security` frameworks in `project.yml`; register `summon://` URL scheme in `Info.plist`; add `keychain-access-groups` (`$(AppIdentifierPrefix)com.summon.shared`) to signed `Summon.entitlements` & `SummonDirect.entitlements`; add Keychain group audit to `scripts/verify_app_store_ready.sh`.
  - [ ] Build `KeychainSessionStore.swift` (signed shared group + unsigned dev fallback), `AuthSessionManager.swift` (`ASWebAuthenticationSession` + PKCE), `SyncAPIClient.swift`, `SyncConflictResolver.swift` (verified against `shared/sync-contract/`), `SyncCoordinator.swift`, and `StoreKitBillingManager.swift` (`#if !DIRECT_DISTRIBUTION`).
  - [ ] Build `AccountSettingsTabView.swift`, `SyncStatusViews.swift` (First Sign-In Merge, Account Switch, Option-B Sync-OFF dialog, `@LocalCard` popover, Basic limit sheet, HUD `•••` sync status + amber dot).
  - [ ] Reconcile `PrivacyInfo.xcprivacy`, `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/privacy_policy.html`, and `AppStore/Metadata/review_notes.txt` (including reviewer demo account).
  - [ ] **Agent-Verifiable Checks:** Mocked HTTP XCTests covering Scenarios A–D, offline conflict backups, edit-wins-over-delete, remote workspace delete preserving local-only cards, Option-B Sync OFF, `@` healing, Basic→Pro→Lapse; full `./scripts/verify_app_store_ready.sh` & `./scripts/build_direct.sh` pass with 0 Swift 6 warnings.
  - [ ] **Human / Account-Gated Verification:** Signed dual-build (`Summon` + `SummonDirect`) shared Keychain session test; StoreKit Sandbox purchase & Stripe cross-edition Pro unlock; live 2-Mac sync & offline conflict test; visual sign-off on all macOS & `account.getsummon.app` UI surfaces (Light/Dark, 18 themes, Reduce Transparency/Motion).

### `SYN06` — Windows Electron Sync & Unified SQLite Integration (`windows/` — Paired With `WIN03`)
- [ ] **Not started — Depends on `SYN04` and `WIN01`–`WIN02` ([§8 Stage 4](../projects/personal-cloud-sync-design.md#stage-4-syn06--win03-windows-electron-sync-integration-windows)).**
  - [ ] Migrate `windows/` persistence to the identical `summon.sqlite` WAL schema (`better-sqlite3` unpacked via `asarUnpack`), preserving `.summon.json` golden fixtures.
  - [ ] Implement `windows/src/main/sync/authSession.ts` (system browser Auth0 PKCE loopback `127.0.0.1` + Electron `safeStorage` DPAPI), `syncCoordinator.ts`, and React Account/Sync/History/Trash views matching [UI Blueprint](../projects/personal-cloud-sync-ui-design.md).
  - [ ] **Human / Hardware Verification:** Live macOS ↔ Windows sync test (including Apple Hide My Email sign-in on Windows, per-device Terminal folder/shell override preservation, and cross-OS conflict backup review).
