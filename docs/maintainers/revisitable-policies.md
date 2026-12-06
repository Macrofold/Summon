# Policies to Revisit

This register tracks accepted v1 Summon architectural and product policies that are intentionally bounded for now and expected to be reconsidered when concrete triggers occur. The linked canonical spec or code owns current requirements; a trigger here never authorizes relaxing or changing a policy without explicit review.

## RP01 — Single-file atomic JSON (`store.json`) vs. SQLite (WAL)

- **Current implemented policy (cut over in `SYN03` / `SYN06`):** Both macOS ([`SummonSQLiteStore.swift`](../../Summon/Persistence/SummonSQLiteStore.swift) behind [`CanvasStorePersistence.swift`](../../Summon/Persistence/CanvasStorePersistence.swift)) and Windows ([`sqliteStore.ts`](../../windows/src/main/sync/sqliteStore.ts) behind [`workspaceController.ts`](../../windows/src/main/workspaceController.ts)) now persist live workspaces, Version History, Trash, and `sync_outbox` in unified **SQLite WAL (`summon.sqlite`)**, preserving `.summon.json` export/import and non-destructive one-time legacy `store.json` + `local.json` migration. Verified via `EXP-SYNC-SQLITE-PERF` (`boot3000 = 67.41–69.24 ms`, `p95SingleWrite = 0.44–0.68 ms`).
- **Why keep on register:** Legacy JSON fallback/exchange code remains encapsulated behind `CanvasStorePersistence` / `StorePersistence`; revisit removing legacy `store.json` import shims only after all existing local users have migrated onto `summon.sqlite`.
- **Decision authority:** Mike + Engineering; keep storage changes strictly encapsulated behind the persistence layer.

## RP02 — Dual macOS editions (App Store sandboxed vs. Direct unsandboxed)

- **Current policy:** [`AGENTS.md`](../../AGENTS.md#boundaries) and [`docs/features/README.md`](../features/README.md#3-platform--edition-capability-matrix) ship `Summon` (Mac App Store, App-Sandboxed, zero private/Accessibility/PTY symbols) alongside `SummonDirect` (`#if DIRECT_DISTRIBUTION` enabling Auto-Paste `⌘V`, interactive `SwiftTerm` PTY and hardware optical `CABackdropLayer` blur), unified on-disk via macOS App Group `$(TeamIdentifierPrefix)com.summon.shared`.
- **Why revisit:** Dual targets maintain Mac App Store reach while delivering full power-user capabilities, at the cost of maintaining `#if DIRECT_DISTRIBUTION` branches, dual build scripts and signed App Group verification.
- **Review trigger:** Mac App Store review feedback, Apple policy changes around sandboxed utilities, or a product decision to distribute exclusively Direct (or adjust edition parity).
- **Decision authority:** Mike.

## RP03 — Shared Browser card cookie jar

- **Current policy:** [`docs/features/cards/browser-cards.md`](../features/cards/browser-cards.md) and [`BrowserSessionManager.swift`](../../Summon/Engine/BrowserSessionManager.swift) share one persistent local cookie/web-storage profile across Browser cards in a Summon installation so signing into a service once works across cards.
- **Why revisit:** Users managing separate work and personal accounts in different Summon profiles may want isolated login sessions per profile (`OQ-06` resolved as shared-by-default for W1, optional per-profile isolation deferred post-W1).
- **Review trigger:** User/Mike demand for multi-account work/personal isolation inside Browser cards, or Windows Phase W1/W2 Browser card implementation.
- **Decision authority:** Mike.

## RP04 — Direct-only optical `CABackdropLayer` blur vs. public blur APIs

- **Current policy:** [`Summon/Views/AdaptiveSurface.swift`](../../Summon/Views/AdaptiveSurface.swift) uses `OpticalBackdropBlurNSView` (adjusting `NSVisualEffectView`'s backdrop layer `gaussianBlur.inputRadius` and `colorSaturate.inputAmount` and hiding opaque fill/tone layers) strictly under `#if DIRECT_DISTRIBUTION`, while `Summon` (Mac App Store) uses pure public `NSVisualEffectView`.
- **Why revisit:** Layer sublayer names (`backdrop`, `fill`, `tone`, `Chameleon`) are AppKit internals that could change in future macOS releases; conversely, newer macOS SDKs (macOS 26+) may expose public continuous optical glass/blur controls that achieve the same visual clarity cleanly on both editions.
- **Review trigger:** Any macOS OS update that alters `NSVisualEffectView` layer structure, or availability of a public macOS API offering equivalent tint-free variable frosted blur for Mac App Store builds.
- **Decision authority:** Engineering (with visual verification by Mike).

## RP05 — Neon Serverless PostgreSQL scale-to-zero vs. always-on compute / Hyperdrive

- **Current accepted target (`2026-12-03`):** [`docs/projects/cloud-hosting-and-billing-launch-plan.md`](../projects/cloud-hosting-and-billing-launch-plan.md) and [`docs/research/cloud-hosting-and-stripe-tax-strategy.md`](../research/cloud-hosting-and-stripe-tax-strategy.md) run Summon's cloud PostgreSQL database on **Neon Serverless PostgreSQL** (`aws-us-east-1`, `@neondatabase/serverless` HTTP/WebSocket pooler) with automatic scale-to-zero after inactivity so early hosting costs stay `$0/mo` with zero VPC/NAT maintenance.
- **Why revisit:** Waking a cold Neon compute after idle periods adds a one-time `~300–500 ms` latency spike on background sync or `/v1/me` (never affecting `< 150 ms` local overlay summon). At sustained global sync traffic, keeping 1 small compute warm (`0.25 CU`) or enabling Cloudflare Hyperdrive connection pooling removes cold database wakeups altogether.
- **Review trigger:** Exceeding Neon Free tier (`100 CU-hrs/mo` or `0.5 GB` storage), p95 `/v1/me` or `/v1/billing/stripe/checkout` latency exceeding `500 ms` due to cold starts, or launching v2.0 real-time Multiplayer.
- **Decision authority:** Mike + Engineering.

## RP06 — Stripe Tax NY-first + Threshold Monitoring vs. EU OSS / UK VAT / Merchant of Record

- **Current accepted target (`2026-12-03`):** [`docs/features/distribution/billing-checkout-and-portal.md`](../features/distribution/billing-checkout-and-portal.md) and [`docs/research/cloud-hosting-and-stripe-tax-strategy.md`](../research/cloud-hosting-and-stripe-tax-strategy.md) use direct **Stripe Billing + Stripe Tax** (`tax_behavior: exclusive` across `$29` Pro, `$3.99/mo`, and `$36/yr` Cloud Sync), registering initially in Macrofold's home state (**New York** Certificate of Authority) while monitoring other US state economic nexus thresholds (`$100k` revenue or `200` transactions/yr) and international B2C sales in Stripe Tax Threshold Monitoring.
- **Why revisit:** Crossing `200` annual transactions in additional US states (`~17` monthly `$3.99/mo` subscribers in a 200-transaction state) or reaching meaningful UK/EU consumer volume requires either registering in those jurisdictions (e.g., single EU Non-Union OSS return + UK HMRC VAT, or automated filing via TaxJar/Numeral) OR switching international/all web checkout to **Stripe Managed Payments** (`3.5%` Merchant of Record fee on top of standard card processing, where Stripe files global taxes and handles disputes on Macrofold's behalf).
- **Review trigger:** Approaching `80%` of any US state's economic nexus threshold in Stripe Dashboard (`Settings → Tax → Thresholds`), exceeding `~$5k–$10k/yr` in combined UK/EU B2C sales, or founder preference to trade `+3.5%` margin for zero multi-jurisdiction tax returns via Stripe Managed Payments.
- **Decision authority:** Mike.
