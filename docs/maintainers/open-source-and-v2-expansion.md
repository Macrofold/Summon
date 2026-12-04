# Maintainer Tracker: Open-Source Prep & Composable Expansion Suite (`OSS01`–`OSS05`, `EXP00`–`EXP11`)

- **Maintainer Index:** [Maintainer Work Index](README.md) · [Needs Design & Open Decisions](needs-design.md)
- **MVP Rollout & Sequencing:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md)
- **Technical Designs (Execution Plans):** [Wave 1: Schema, Placeholders & Flow](../projects/composable-foundation-and-wave1-design.md) · [Wave 2: AI & Agents](../projects/ai-agents-and-wave2-design.md) · [Wave 3: Workbench, Zones & Billing](../projects/workbench-cards-and-wave3-design.md)
- **Feature Specs:** [Composition Engine](../features/composition/README.md) · [AI & Agent Suite](../features/ai/README.md) · [Card Types](../features/cards/README.md) · [Workspace Flow & Onboarding](../features/workspace/README.md) · [Open-Core Distribution](../features/distribution/README.md)
- **Supporting Research:** [Community Workflow Research](../research/desktop-agent-and-hud-workflows.md)

This tracker owns **actionable implementation & verification TODOs** across Waves 1–3 and public open-source repo launch. All agent-verifiable implementation, full-codebase audit & UX/performance hardening fixes, and automated test suites across Waves 1–3 (`EXP00`–`EXP04`, `EXP06`–`EXP11`, `OSS01`–`OSS04`) are complete on `feat/composable-mvp` (`115/115` macOS Release `-O` XCTests, `75/75` Windows Vitest across 12 files, `27/27` backend Vitest across 3 files, web build, and `1064` doc links verified on December 4, 2026); human/account-gated release steps (`OSS05`, live Auth0/Stripe/Apple credentials, AWS RDS CA PEM bundling via `DB_SSL_CA_PATH`, physical macOS/Windows 10/11 hardware verification, and subjective visual sign-off) remain open below.

---

## 1. Wave 1 — Shared Schema, Inline Placeholders & Flow Multipliers ([Wave 1 Design](../projects/composable-foundation-and-wave1-design.md))

- [x] **EXP00 — Shared Polymorphic Schema, `CardBehaviorRegistry` & Sync/Exchange Envelope**
  - [x] Expand `CardType` (10 active MVP cases), `CardPayload`, and `CardReference.options` in [Models.swift](../../Summon/Models/Models.swift) and [types.ts](../../windows/src/shared/types.ts); implement `CardBehaviorRegistry` (`remapCardReferences`, `referencedAssetIds`, `searchableLiteralText`, `sanitizeForSharing`) + `ActiveCardRuntimeRegistry`, and default `enforcePlanLimits = false` until live production checkout is enabled.
  - [x] Fold `app_bindings_json`, `presets_json`, `type_payload_json`, `zones`, and local Peek/Pin/Placeholder/CLI columns directly into `SummonSQLiteStore.swift` & `windows/src/main/sync/sqliteStore.ts` (`user_version = 1` + dev `ensureColumnExists` helper), and include `presets` + `typePayload` in `CardRevisionSnapshot` / `buildCardSnapshot`.
  - [x] Update [001_initial_schema.sql](../../backend/migrations/001_initial_schema.sql), [sync-wire-v1.schema.json](../../shared/sync-contract/sync-wire-v1.schema.json), [conflictResolver.ts](../../backend/src/sync/conflictResolver.ts), and `SummonExportEnvelope` (`zones`, `presets`, `typePayload`, `embeddedVaultAssets` alongside `embeddedAssets`, plus Option-B & additive UUID remapping).
  - [x] Verify round-trip SQLite, Version History restore, `.summon.json`, asset-pruning union (`referencedAssetIds` + `trash_items`), and sync conflict unit tests on macOS and Windows.
- [x] **EXP01 — `PlaceholderEngine`, Single-Surface Inline Merge-Tag Filler, Presets & Last Used**
  - [x] Implement `PlaceholderEngine.swift` & `placeholderEngine.ts` + shared test vectors (`shared/test-fixtures/placeholder-vectors.json`: `\{{` escapes, JSX `style={{ top: 0 }}` non-triggers, nested `{{Ticket={{clipboard}}}}`, graph deduplication).
  - [x] Build `InlineMergeTagFillerPopover.swift` (macOS `NSTextAttachmentViewProvider` inline pills) and `InlineMergeTagFillerModal.tsx` (Windows) with Preset dropdown, `+ Save Preset…`, `Remember Last Used`, `↓` recent values, and live multi-occurrence sync.
  - [x] Wire into `Snippet`, `Terminal`, and `Browser` activation paths + Card Editor `{{` autocomplete.
  - [x] Run isolated benchmark **`EXP-COMP-INLINE-PERF`** (`0.026 ms`/keystroke on macOS; `0.120 ms`/keystroke on Windows across 25 inline tags — well under `< 2 ms`).
- [x] **EXP08a — `550 ms` Hold-to-Peek, Tear-Off Pinning, App Auto-Profile Switching & `⌘K` Quick-Jump**
  - [x] Add `kEventHotKeyReleased` + `200 ms` modifier-release watchdog in [GlobalHotKeyManager.swift](../../Summon/App/GlobalHotKeyManager.swift) and `GetAsyncKeyState` poll in [win32Native.ts](../../windows/src/main/win32Native.ts) / [hotkeyManager.ts](../../windows/src/main/hotkeyManager.ts); wire `.pendingTapOrPeek` non-key state machine in `OverlayWindowController`.
  - [x] Run automated state-machine experiment **`EXP-W1-PEEK-FOCUS`** (`OverlayPeekStateMachine` verified on macOS & Windows; physical multi-app desktop focus verification tracked under human/hardware checks below).
  - [x] Implement `PinnedCardsWindowManager.swift` & `pinnedWindowManager.ts` (`≤ 6` cap, opacity slider, Click-Through + `Option`/`Alt` hover unlock, screen-sharing exclusion, Menu Bar/Tray `Pinned Cards` menu, zero-restart `NSView`/`WebContentsView` handoff).
  - [x] Run automated state-machine experiment **`EXP-W1-PIN-PASS`** (Click-Through + `Option`/`Alt` unlock verified in unit tests; physical elevated Windows app verification tracked under human/hardware checks below).
  - [x] Implement `CrossPlatformAppCatalog`, pre-paint `applyAutoProfileSwitchIfNeeded` (`< 0.2 ms`), HUD `Lock Profile` pill, `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` hotkeys, and `QuickJumpModalView` / `QuickJumpModal.tsx` (`3.46 ms` macOS / `1.75 ms` Windows at 3,000 cards).

---

## 2. Wave 2 — Unified AI & Subscription Agents ([Wave 2 Design](../projects/ai-agents-and-wave2-design.md))

- [x] **EXP09 — `< 1 ms` Token Estimator & `@Terminal` / `@AITask` Output Composition**
  - [x] Implement `TokenEstimator.swift` & `tokenEstimator.ts` + Card Editor footer badge & per-child breakdown popover.
  - [x] Wire ANSI-stripped `TerminalSession` scrollback (`last N` lines) and latest `AI Task` final Markdown into `ReferenceResolver`.
  - [x] Run isolated benchmark **`EXP-COMP-TOKEN-SPEED`** (`p50 = 1.38 ms` on Windows JS; Release `-O` verified on macOS across `250 KB` composed prompts).
- [x] **EXP07 — `Settings → AI & Agents`, `GitWorktreeManager`, `AI Task` & `AI Quick Chat` Cards**
  - [x] Build `AIAgentRegistry` + `AISettingsTabView` / `AISettingsTab.tsx` (off-main-actor login-shell `PATH` & WSL discovery for `claude`, `codex`, `gemini`, custom CLI profiles, 1-click `Sign In…` terminal, Keychain/`safeStorage` BYOK keys, Ollama probe, `#if canImport(FoundationModels)` macOS 26+ check).
  - [x] Build `GitWorktreeManager` (`worktrees/` storage, `git worktree add`, `0600` untracked `.env*` copy, dirty/unmerged 3-choice Clean Up guard, and Settings active-worktrees sweeper); verified **`EXP-AI-WORKTREE-PERF`** (`122–346 ms` real git worktree creation + `.env.local` copy + dirty guard).
  - [x] Implement `ClaudeCodeStreamAdapter` (`--input-format stream-json --output-format stream-json`, instant `control_request` → `.needsInput` Amber state & `control_response` approval), `CodexStreamAdapter` (`codex exec --json` + `resume`), `CustomPTYAdapter`, and `DirectLLMStreamClient`.
  - [x] Build `AITaskSessionManager` + `AITaskResultWindowView` / `AITaskResultWindow.tsx` (4 live badge states, OS notifications, app-switch Auto-Paste abort guard, collapsible thinking/tool trace, follow-up chat, Raw Terminal toggle); verified **`EXP-AI-STREAM-ADAPTER`**.
  - [x] Build `AIQuickChatManager` + `AIQuickChatWindowView` / `AIQuickChatWindow.tsx` reusing `TerminalSession` (`780 × 560` default, Minimize, Pin, New Session, Clean Up). Verified both `./scripts/verify_app_store_ready.sh` and `./scripts/build_direct.sh` pass cleanly.

---

## 3. Wave 3 — Workbench Cards, Spatial Zones, Open-Source Prep & Billing ([Wave 3 Design](../projects/workbench-cards-and-wave3-design.md))

- [x] **EXP03 — Rich-Markdown `Scratchpad` Cards (With Read-Only Cheat Sheet Lock)**
  - [x] Build `ScratchpadCardBodyView.swift` (AppKit TextKit 2 `MarkdownNSTextView`) and `ScratchpadCardBody.tsx` (Windows) with contextual formatting bar, `⌘K`/`Ctrl+K` link popover precedence, `🔒` Read-Only Lock, `5 s` Undo Clear + pre-clear revision snapshot, Tier 3 search indexing, and outbound `@Scratchpad` output.
  - [x] Run isolated benchmark **`EXP-W3-SCRATCH-BOOT`** (50 Scratchpad cards cold reload + search in `7.84 ms` on macOS, `4.42 ms` on Windows).
- [x] **EXP02 — Interactive `Checklist` Cards & Conditional `@` Clauses**
  - [x] Build `ChecklistCardBodyView` / `ChecklistCardBody.tsx` (`≤ 200` cap, `LazyVStack`), item-level LWW merge in `SyncConflictResolver.swift`, `syncConflictResolver.ts`, and `backend/src/sync/conflictResolver.ts`, `ReferenceGraph` `linkedCardId` edges, undoable Reset, and `@Checklist` conditional clause expansion.
- [x] **EXP08b — Dual-Shape Minimizable `Spatial Zones`**
  - [x] Build Layer 2.5 `SpatialZonesLayerView` / `SpatialZonesLayer` with translucent frosted blurred glass (no separate header bar), independent 8-edge-resizable `expandedFrame` & `collapsedFrame`, transient 120 Hz `activeZoneDrag` GPU offset (`Option`/`Alt` frame-only drag), clickable focus with dotted border + Delete-key removal, inline hover-pen title rename, and minimized running-glow dot bubbling.
  - [x] Run isolated benchmark **`EXP-W3-ZONE-DRAG`** (120-frame GPU drag + single commit in `0.459 ms` on macOS with `0` mid-drag SQLite writes; `0.303 ms` containment resolve on Windows).
- [x] **EXP06 — Cross-Space `File Board` Cards**
  - [x] Extend `ImageAssetStore` / `assetsHandler.ts` with `vault/<sha256>.<ext>` (`≤ 25 MB`/file, `≤ 100 MB`/board, 1-click Local Shortcut fallback), security-scoped bookmarks in `localCardOverrides`, `⌘V`/`Ctrl+V` paste, Quick Look / open item, and alpha-fade `OutwardFileDragStateMachine` (`NSDraggingSource` / Electron `startDrag`) with `Drag All (N)`.
  - [x] Run automated state-machine experiment **`EXP-W3-FILE-DRAG`** (verified overlay stays ordered-in at `alpha=0` + click-through until drag end on macOS & Windows; physical cross-Space/Explorer live drop check tracked under human/hardware checks below).
- [x] **EXP04 & EXP10 — `Launcher` & `Macro` Cards + Starter Boards & `.summon.json` File Association**
  - [x] Build `LauncherExecutor` (`/usr/bin/shortcuts run` on Direct, `shortcuts://run-shortcut` on Sandbox, scheme-validated URLs/paths) and `MacroExecutionEngine` (`≤ 25` flattened steps, cycle guard, unified up-front placeholder prompt, sequential + background `AI Task` steps).
  - [x] Bundle 5 curated `.summon.json` Starter Boards in both `Summon/Resources/StarterBoards/` and `windows/resources/starter-boards/`, first-run zero-account welcome picker (`OnboardingStarterBoardView` / `OnboardingModal`), and `.summon.json` OS file association (`Info.plist` UTI + `electron-builder.yml` `fileAssociations` → Import Preview Modal).
- [ ] **OSS01–OSS05 — Public Apache 2.0 Repository Readiness (`Copyright © 2026 Macrofold`)**
  - [x] **OSS01:** Update [LICENSE](../../LICENSE) (`Copyright 2026 Macrofold`), add [NOTICE](../../NOTICE) (Apache 2.0 Section 6 **Summon** trademark reservation) and [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md), and align [Info.plist](../../Summon/Resources/Info.plist) & [electron-builder.yml](../../windows/electron-builder.yml).
  - [x] **OSS02:** Rewrite public [README.md](../../README.md) (10 MVP card types, Starter Boards, Open-Core transparent pricing, Build from Source quick start).
  - [x] **OSS03 & OSS04:** Add [CONTRIBUTING.md](../../CONTRIBUTING.md), [SECURITY.md](../../SECURITY.md), [CODE_OF_CONDUCT.md](../../CODE_OF_CONDUCT.md), [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml), issue/PR templates, and `SummonDirectUpdateService.swift` (`#if DIRECT_DISTRIBUTION`, matching `WindowsUpdateService`).
  - [ ] **OSS05:** Audit internal notes/fixtures and verify `git log` author emails & zero secrets before flipping `Macrofold/Summon` public *(human review gate)*.
- [ ] **EXP11 — `$29` One-Time Pro + `$3.99/mo` Cloud Sync Entitlements & Live Billing Switch-On**
  - [x] Split `hasLocalPro` (`$29` Stripe `mode: 'payment'` / 14-day trial / unsigned OSS dev build) from `hasCloudSync` (`$3.99/mo` Stripe `mode: 'subscription'` / 14-day trial) across `backend/src/billing/`, `Summon/`, `windows/`, and `web/`, keeping `enforcePlanLimits = false` / `FEATURE_ENFORCE_PAID_GATES = false` by default while explicit `enforcePlanLimits = true` unit tests pass.
  - [ ] Provision live Auth0 + Stripe (`$29` Pro + `$3.99/mo` Cloud Sync) production keys when ready to charge *(human/account-gated, tracked alongside [Personal Cloud Sync](personal-cloud-sync.md) `SYN04`–`SYN06`)*.
- [ ] **Human / Hardware Interactive Verification Gates (macOS & Windows 10/11)**
  - [ ] Live macOS desktop verification of `550 ms` Hold-to-Peek over VS Code/Chrome, Tear-Off Pinning + `Option` Click-Through unlock, cross-Space File Board drag-out, `.summon.json` Finder double-click opening on a signed bundle, and subjective visual sign-off across Wave 1–3 UI.
  - [ ] Physical Windows 10/11 verification of `Ctrl+Space` Hold-to-Peek, elevated-app Click-Through (`EXP-W1-PIN-PASS`), OLE File Board drag-out into Explorer/Slack, and live `.summon.json` double-click file association.

---

## 4. Known Limitations, Next Steps & Future Improvements

- **Paid Gate Activation (`EXP11` / `SYN04`):** `enforcePlanLimits = false` (macOS) and `FEATURE_ENFORCE_PAID_GATES = false` (Windows) intentionally remain off in runtime builds until live Auth0, Stripe (`$29` one-time `pro_lifetime` + `$3.99/mo` Cloud Sync), and App Store Connect credentials are provisioned; explicit `enforcePlanLimits = true` unit tests already verify every gating rule.
- **macOS Finder Compound `.summon.json` Association:** macOS LaunchServices matches single filename extensions in `UTTypeTagSpecification`, so `Info.plist` registers `.summon` and `.json` alongside `.summon.json`. In-app Import and `File → Open` handle `.summon.json` directly today; double-clicking `.summon.json` in Finder should be verified on a signed app bundle during human desktop testing, and a single-extension `.summon` export alias can be considered if Finder defaults `.json` to another editor.
- **macOS Sandbox File Board Local Shortcuts:** `com.apple.security.files.bookmarks.app-scope` is enabled in `Summon.entitlements` so user-picked local shortcuts survive relaunches inside the Mac App Store sandbox; verify bookmark resolution across app restarts on a signed sandboxed archive alongside `REL03`.
- **Direct-Edition Multi-CLI Live Smoke Testing:** Structured stream adapters (`Claude Code`, `Codex`, `Gemini CLI`, custom CLIs) and `GitWorktreeManager` are verified with automated process/stream fixtures and real local `git` repos; run a live end-to-end check against installed CLI binaries on both macOS Direct and Windows 10/11 before public launch.
- **AWS Lambda RDS TLS CA Bundle (`backend/`):** `backend/src/db/pool.ts` enforces strict PostgreSQL TLS certificate verification (`rejectUnauthorized: true`) and reads `DB_SSL_CA_PATH` from `backend/src/config.ts`. Before deploying `ApiStack` to AWS, bundle the official AWS RDS regional/global CA PEM file (e.g., `global-bundle.pem`) into the Lambda package and set `DB_SSL_CA_PATH` in the CDK Lambda environment.
- **`AI Quick Chat` Idle-Prompt Notification (Deferred):** The macOS `notifyOnIdlePrompt` toggle was removed from `AICardEditorSections.swift` because no PTY idle-heuristic detector is implemented in MVP; `AI Task` completion and `Needs Input` OS notifications remain active. Revisit idle-prompt detection for interactive `AI Quick Chat` PTYs post-MVP if users ask for it.
- **Deferred Post-MVP Scope:**
  - [ ] **EXP05 — *(Deferred Post-MVP)* Focus Timer (`timer`) & `Reference` (`reference`) Cards:** Specs preserved in [Timer Cards](../features/cards/timer-cards.md) and [Scratchpad & Reference Cards §3](../features/cards/scratchpad-and-reference-cards.md#3-visual-reference-cards-cardtype--reference--deferred-post-mvp); revisit only if user demand warrants post-MVP.
