# Summon

A fast, local-first native macOS floating spatial HUD and composable workbench for organizing reusable **Snippet**, **Terminal**, and **Browser** cards on a freeform overlay canvas. Invoke Summon above any working app (such as Codex, Claude, or a code editor) via a global shortcut, click a card to copy/auto-paste its full resolved text or interact with a live mini-terminal/browser, and stay in flow.

Ships as two targets from the same codebase (`project.yml`):
- **`Summon` (`com.summon.app`)** — 100% App-Sandboxed Mac App Store edition (public Apple frameworks only, zero Accessibility/`CGEvent`/PTY symbols).
- **`SummonDirect` (`com.summon.direct`)** — Unsandboxed Direct edition (`DIRECT_DISTRIBUTION`), enabling native Auto-Paste (`⌘V`), interactive embedded `SwiftTerm` PTY terminals, and hardware optical `CABackdropLayer` frosted-glass blur.

**Marketing website:** [Lumen site, preview commands & verification](site/README.md)

**Documentation & Guidelines:** [AGENTS.md](AGENTS.md) · [Documentation Index](docs/README.md) · [Feature Specs](docs/features/README.md) · [Maintainer TODOs & Trackers](docs/maintainers/README.md) · [Decision History](docs/documentation-changelog.md)

## Implemented Capabilities (macOS v1.0)

- [x] **Floating Overlay & Focus Lifecycle (`R01`, `R02`)**: Borderless `.nonactivatingPanel` configured with `.canJoinAllSpaces`, `.fullScreenAuxiliary`, and `.canJoinAllApplications`; pointer-display targeting; pre-flushed zero-flash 150 ms / 125 ms fade transitions (instant under Reduce Motion); innermost-first Escape dismissal; deliberate app-switch dismissal without stealing focus back; automatic previous-app focus restoration; configurable Carbon `RegisterEventHotKey` global shortcut (default `⌃Space`) with conflict advisories and zero Accessibility permissions.
- [x] **Freeform Spatial Canvas & Shift-to-Grid (`R03`)**: Independent `(x, y, width, height, zIndex)` per card; 4-point drag threshold; continuous independent resizing (min `64 × 48` pt); live mid-drag 16-point Shift-to-grid snapping and release; non-destructive smaller-display clamping; cascading new-card placement.
- [x] **Snippet, Terminal & Browser Cards (`R04`–`R06`)**: Canonical Title + optional Description + multiline composable body; Text/Symbol/Image labels; curated color presets + WCAG contrast indicators; live interactive `SwiftTerm` PTY mini-terminals with 16-color Tokyo Night ANSI palette on canvas cards (Direct); persistent-cookie embedded `WKWebView` Browser cards; configurable running-process & hover highlight glow color.
- [x] **TextKit 2 Editor, `@` Picker & Live Composition (`R07`–`R10`, `R13`)**: Movable/resizable floating editor with 250 ms debounced non-blocking autosave, recoverable blank-title drafts, Back navigation stack, atomic inline `NSTextAttachmentViewProvider` reference pills, strict 3-tier `@` search, `@@` escape, recursive verbatim text expansion, derived **Used by** backlinks, cycle/cross-profile/deletion guards, and HMAC-authenticated same-profile live-reference paste vs. `⇧⌥⌘V` plain-text paste.
- [x] **Movable Master List & Independent Profiles (`R11`, `R12`, `R14`)**: Movable, resizable, virtualized list preserving per-profile frame and scroll offset; Create/Rename/Delete profiles with card-count confirmation; in-row visibility toggles; fade-in card hover glow keyed per card ID.
- [x] **Theme Studio (`My Themes`), 18 Dual-Mode Themes & Optical Backdrop Blur (`R15`)**: Live System / Light / Dark appearance; 18 WCAG AA-validated dual-mode themes; 7 surface materials; 6 optical frosted-glass backdrop blur styles + blur strength and independent Light (`20%`) / Dark (`25%`) tint sliders; shared progressive-disclosure Theme Studio (`Overview` / `Edit Theme` / `Change Theme`) in both Settings and the floating HUD popover with custom theme save/rename/duplicate/revert/delete; OS System Accent respected with theme-driven focus/selection highlights.
- [x] **Unified Local Storage, Portable Split & `.summon.json` Export/Import (`STO01`, `STO03`, `STO04`)**: `StorageLocationResolver` unifies `store.json`, `store.json.bak`, `local.json`, and `assets/` across signed `Summon` and `SummonDirect` via macOS App Group `$(TeamIdentifierPrefix)com.summon.shared` with crash-safe one-time legacy migration, unsigned `Application Support/Summon/` fallback, `NSFileCoordinator`, and POSIX `flock` `SingleInstanceLock`. `CanvasStorePersistence` separates portable workspace data (`store.json`) from strictly machine-local settings and per-device Terminal overrides (`local.json`) with independent dirty flags, `TerminalPathNormalizer` (`~/` home-folder normalization), and off-main-actor `.summon.json` Full Workspace / Single Profile export and 3-mode import (shared cross-OS fixtures in `shared/test-fixtures/`).

## Architecture & Scalability Highlights

- **O(1) Indexed State Store (`CanvasStore`)**: Single canonical `cardsById` dictionary backed by `cardIdsByProfile`, O(1) `activeMaxZIndex`, incrementally maintained derived reverse-reference index (`backlinksByTarget`), and lazily cached per-profile pre-folded UTF-8 search indexes (`searchIndexByProfile`).
- **Non-Blocking Serial Atomic Persistence (`CanvasStorePersistence`)**: Snapshots immutable state on `@MainActor` and writes asynchronously on a serial writer queue (`0700` dir, `0600` temp file, `fsync`, `.bak` recovery, `NSFileCoordinator`, `replaceItemAt`), with synchronous flush on Quit and `SingleInstanceLock` protection against dual-edition corruption.
- **Isolated `@Observable` Canvas Layers (`OverlayRootView`)**: Separates Shift-drag guides, dedicated cards, hover description, master list, editor, top-most target highlight, chrome, and modals into independent views so 60/120 Hz pointer interactions do not re-evaluate unrelated cards.
- **Hardened Security & Privacy**: Minimal Mac App Store sandbox entitlements (`app-sandbox`, `files.user-selected.read-write` strictly for user-initiated label-image import and `.summon.json` export/import, `network.client` strictly for user-initiated Browser cards, `application-groups` for signed same-team unification); Hardened Runtime with zero relaxation exceptions; pixel-bomb/EXIF-stripped SHA-256 `ImageAssetStore`; ephemeral per-process HMAC-SHA256 internal clipboard signing; 50 MB DAG-explosion budget in `ReferenceResolver`.

## Requirements & Building

- **Deployment Target**: macOS 14.0+ (Universal Binary: Apple Silicon `arm64` + Intel `x86_64`)
- **Toolchain**: Xcode 26+ (Swift 6 strict concurrency), `xcodegen`

```bash
# Run full automated App Store pre-flight (xcodegen + Release tests + Universal archive + audits + launch smoke test)
./scripts/verify_app_store_ready.sh

# Build Universal Release Direct edition (unsigned local dev, or pass --team-id <TEAM_ID> for signed unified App Group)
./scripts/build_direct.sh

# Sign, archive, validate, and upload Mac App Store edition (requires Apple Developer Team ID)
./scripts/release_app_store.sh --team-id <YOUR_APPLE_TEAM_ID> --upload

# Windows Direct Edition (Phase W1 in windows/ — Electron + TypeScript + React)
npm --prefix windows install
npm --prefix windows run typecheck && npm --prefix windows run test && npm --prefix windows run build
```

## Verified Benchmarks (Release `-O`, macOS 15.7.3, Apple Silicon)

Evaluated against the 3,000-card baseline dataset (3,000 cards in active profile, 150 visible dedicated cards, long multiline bodies, plus inactive profiles):

| Benchmark | Measured (Release `-O`) | Spec Target |
| --- | --- | --- |
| Warm 3,000-card `@` keystroke search | **3.83 ms** | `< 100 ms` |
| Cold 3,000-card `@` search (incl. index build) | **10.93 ms** | `< 100 ms` |
| Nested repeated reference expansion (> 1 MB) | **0.62 ms** | Explicit large-content handling |
| Profile switch (off-main-actor `local.json` persistence) | **3.43 ms (out) / 30.63 ms (to 3,000 cards)** | `< 200 ms` |
| Full XCTest Suite | **57 passed, 0 failed (~2.46 s, 0 Swift 6 warnings)** | 100% pass (incl. 18-theme WCAG AA, unified storage & `.summon.json` cross-OS tests) |

## Active Next Steps & Backlog

All remaining TODOs, open questions and release gates are maintained in [`docs/maintainers/README.md`](docs/maintainers/README.md):
- **Mac App Store & Signed App Group Gates:** [`STO02`](docs/maintainers/storage-and-unification.md#sto02--live-signed-cross-app-app-group-verification), [`REL02`–`REL03`](docs/maintainers/app-store-release.md), and [`APP_STORE_SUBMISSION.md`](APP_STORE_SUBMISSION.md).
- **Upcoming Features & Roadmap:** [Storage Split & JSON Export/Import](docs/maintainers/storage-and-unification.md), [Windows Direct Parity](docs/maintainers/windows-parity.md), [Personal Cloud Sync (v1.5 Draft)](docs/maintainers/personal-cloud-sync.md), and [PRODUCT_IDEAS.md](PRODUCT_IDEAS.md).
