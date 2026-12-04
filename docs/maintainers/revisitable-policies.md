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
