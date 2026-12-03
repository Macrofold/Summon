# Maintainer Tracker: Open-Source Prep & Composable Expansion Suite (`OSS01`–`OSS05`, `EXP00`–`EXP11`)

- **Maintainer Index:** [Maintainer Work Index](README.md) · [Needs Design & Open Decisions](needs-design.md)
- **MVP Rollout & Sequencing:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md)
- **Technical Designs (Execution Plans):** [Wave 1: Schema, Placeholders & Flow](../projects/composable-foundation-and-wave1-design.md) · [Wave 2: AI & Agents](../projects/ai-agents-and-wave2-design.md) · [Wave 3: Workbench, Zones & Billing](../projects/workbench-cards-and-wave3-design.md)
- **Feature Specs:** [Composition Engine](../features/composition/README.md) · [AI & Agent Suite](../features/ai/README.md) · [Card Types](../features/cards/README.md) · [Workspace Flow & Onboarding](../features/workspace/README.md) · [Open-Core Distribution](../features/distribution/README.md)
- **Supporting Research:** [Community Workflow Research](../research/desktop-agent-and-hud-workflows.md)

This tracker owns **actionable implementation & verification TODOs** across Waves 1–3 and public open-source repo launch. All MVP product and technical designs are complete; implementation awaits explicit Wave 1 go-ahead.

---

## 1. Wave 1 — Shared Schema, Inline Placeholders & Flow Multipliers ([Wave 1 Design](../projects/composable-foundation-and-wave1-design.md))

- [ ] **EXP00 — Shared Polymorphic Schema, `CardBehaviorRegistry` & Sync/Exchange Envelope**
  - [ ] Expand `CardType` (10 active MVP cases), `CardPayload`, and `CardReference.options` in [Models.swift](../../Summon/Models/Models.swift) and [types.ts](../../windows/src/shared/types.ts); implement `CardBehaviorRegistry` (`remapCardReferences`, `referencedAssetIds`, `searchableLiteralText`, `sanitizeForSharing`) + `ActiveCardRuntimeRegistry`, and default `enforcePlanLimits = false` until Wave 3 `EXP11`.
  - [ ] Fold `app_bindings_json`, `presets_json`, `type_payload_json`, `zones`, and local Peek/Pin/Placeholder/CLI columns directly into `SummonSQLiteStore.swift` & `windows/src/main/sync/sqliteStore.ts` (`user_version = 1` + dev `ensureColumnExists` helper), and include `presets` + `typePayload` in `CardRevisionSnapshot` / `buildCardSnapshot`.
  - [ ] Update [001_initial_schema.sql](../../backend/migrations/001_initial_schema.sql), [sync-wire-v1.schema.json](../../shared/sync-contract/sync-wire-v1.schema.json), [conflictResolver.ts](../../backend/src/sync/conflictResolver.ts), and `SummonExportEnvelope` (`zones`, `presets`, `typePayload`, `embeddedVaultAssets` alongside `embeddedAssets`, plus Option-B & additive UUID remapping).
  - [ ] Verify round-trip SQLite, Version History restore, `.summon.json`, asset-pruning union (`referencedAssetIds` + `trash_items`), and sync conflict unit tests on macOS and Windows.
- [ ] **EXP01 — `PlaceholderEngine`, Single-Surface Inline Merge-Tag Filler, Presets & Last Used**
  - [ ] Implement `PlaceholderEngine.swift` & `placeholderEngine.ts` + shared test vectors (`shared/test-fixtures/placeholder-vectors.json`: `\{{` escapes, JSX `style={{ top: 0 }}` non-triggers, nested `{{Ticket={{clipboard}}}}`, graph deduplication).
  - [ ] Build `InlineMergeTagFillerPopover.swift` (macOS `NSTextAttachmentViewProvider` inline pills) and `InlineMergeTagFillerModal.tsx` (Windows) with Preset dropdown, `+ Save Preset…`, `Remember Last Used`, `↓` recent values, and live multi-occurrence sync.
  - [ ] Wire into `Snippet`, `Terminal`, and `Browser` activation paths + Card Editor `{{` autocomplete.
  - [ ] Run isolated benchmark **`EXP-COMP-INLINE-PERF`** (`< 2 ms` keystroke update across 25 inline tags in Release `-O`).
- [ ] **EXP08a — `550 ms` Hold-to-Peek, Tear-Off Pinning, App Auto-Profile Switching & `⌘K` Quick-Jump**
  - [ ] Add `kEventHotKeyReleased` + `200 ms` modifier-release watchdog in [GlobalHotKeyManager.swift](../../Summon/App/GlobalHotKeyManager.swift) and `GetAsyncKeyState` poll in [win32Native.ts](../../windows/src/main/win32Native.ts) / [hotkeyManager.ts](../../windows/src/main/hotkeyManager.ts); wire `.pendingTapOrPeek` non-key state machine in `OverlayWindowController`.
  - [ ] Run isolated experiment **`EXP-W1-PEEK-FOCUS`** (verify `0` focus-theft/blur events over Neovim/VS Code/Chrome and `0` auto-repeat flickers).
  - [ ] Implement `PinnedCardsWindowManager.swift` & `pinnedWindowManager.ts` (`≤ 6` cap, opacity slider, Click-Through + `Option`/`Alt` hover unlock, screen-sharing exclusion, Menu Bar/Tray `Pinned Cards` menu, zero-restart `NSView`/`WebContentsView` handoff).
  - [ ] Run isolated experiment **`EXP-W1-PIN-PASS`** (verify Click-Through + `Option`/`Alt` unlock including over elevated Windows apps).
  - [ ] Implement `CrossPlatformAppCatalog`, pre-paint `applyAutoProfileSwitchIfNeeded` (`< 0.2 ms`), HUD `Lock Profile` pill, `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` hotkeys, and `QuickJumpModalView` / `QuickJumpModal.tsx` (`< 15 ms` at 3,000 cards).

---

## 2. Wave 2 — Unified AI & Subscription Agents ([Wave 2 Design](../projects/ai-agents-and-wave2-design.md))

- [ ] **EXP09 — `< 1 ms` Token Estimator & `@Terminal` / `@AITask` Output Composition**
  - [ ] Implement `TokenEstimator.swift` & `tokenEstimator.ts` + Card Editor footer badge & per-child breakdown popover.
  - [ ] Wire ANSI-stripped `TerminalSession` scrollback (`last N` lines) and latest `AI Task` final Markdown into `ReferenceResolver`.
  - [ ] Run isolated benchmark **`EXP-COMP-TOKEN-SPEED`** (`< 2 ms` p95 on `250 KB` composed prompt in Release `-O`).
- [ ] **EXP07 — `Settings → AI & Agents`, `GitWorktreeManager`, `AI Task` & `AI Quick Chat` Cards**
  - [ ] Build `AIAgentRegistry` + `AISettingsTabView` (off-main-actor login-shell `PATH` & WSL discovery for `claude`, `codex`, `gemini`, custom CLI profiles, 1-click `Sign In…` terminal, Keychain/`safeStorage` BYOK keys, Ollama probe, `#if canImport(FoundationModels)` macOS 26+ check).
  - [ ] Build `GitWorktreeManager` (`worktrees/` storage, `git worktree add`, `0600` untracked `.env*` copy, dirty/unmerged 3-choice Clean Up guard, and Settings active-worktrees sweeper); run **`EXP-AI-WORKTREE-PERF`** (`0` main-thread frame drops).
  - [ ] Implement `ClaudeCodeStreamAdapter` (`--input-format stream-json --output-format stream-json`, instant `control_request` → `.needsInput` Amber state & `control_response` approval), `CodexStreamAdapter` (`codex exec --json` + `resume`), `CustomPTYAdapter`, and `DirectLLMStreamClient`.
  - [ ] Build `AITaskSessionManager` + `AITaskResultWindowView` / `AITaskResultWindow.tsx` (4 live badge states, OS notifications, app-switch Auto-Paste abort guard, collapsible thinking/tool trace, follow-up chat, Raw Terminal toggle); run **`EXP-AI-STREAM-ADAPTER`**.
  - [ ] Build `AIQuickChatManager` + `AIQuickChatWindowView` / `AIQuickChatWindow.tsx` reusing `TerminalSession` (`780 × 560` default, Minimize, Pin, New Session, Clean Up). Verify `./scripts/verify_app_store_ready.sh` and `./scripts/build_direct.sh` both pass.

---

## 3. Wave 3 — Workbench Cards, Spatial Zones, Open-Source Prep & Billing ([Wave 3 Design](../projects/workbench-cards-and-wave3-design.md))

- [ ] **EXP03 — Rich-Markdown `Scratchpad` Cards (With Read-Only Cheat Sheet Lock)**
  - [ ] Build `MarkdownTextView.swift` + `ScratchpadCardBodyView.swift` (macOS) and TipTap `ScratchpadCardBody.tsx` (Windows) with contextual formatting bar, `⌘K`/`Ctrl+K` link popover precedence, `🔒` Read-Only Lock, `5 s` Undo Clear + revision snapshot, Tier 3 search indexing, and outbound `@Scratchpad` output.
  - [ ] Run isolated benchmark **`EXP-W3-SCRATCH-BOOT`** (`10` Scratchpads add `< 15 ms` to cold summon).
- [ ] **EXP02 — Interactive `Checklist` Cards & Conditional `@` Clauses**
  - [ ] Build `ChecklistCardBodyView` / `ChecklistCardBody.tsx` (`≤ 200` cap, virtualized `> 40`), item-level LWW merge in `conflictResolver.ts`, `ReferenceGraph` `linkedCardId` edges, undoable Reset, and `@Checklist` conditional clause expansion.
- [ ] **EXP08b — Dual-Shape Minimizable `Spatial Zones`**
  - [ ] Build Layer 2.5 `SpatialZonesLayer`, independent 8-edge-resizable `expandedFrame` & `collapsedFrame` (`112 × 112` default square), transient 120 Hz `activeZoneDrag` GPU offset (`Option`/`Alt` frame-only drag), pass-through interior click dismissal, and minimized running-glow dot bubbling.
  - [ ] Run isolated benchmark **`EXP-W3-ZONE-DRAG`** (`< 1 ms` per tick dragging 30 cards, `0` mid-drag SQLite writes).
- [ ] **EXP06 — Cross-Space `File Board` Cards**
  - [ ] Extend `ImageAssetStore` / `assetsHandler.ts` with `vault/<sha256>.<ext>` (`≤ 25 MB`/file, `≤ 100 MB`/board, 1-click Local Shortcut fallback), security-scoped bookmarks in `card_local_overrides`, `⌘V`/`Ctrl+V` screenshot/file paste, Quick Look / Preview, and alpha-fade `NSDraggingSession` / Windows `Drag All`.
  - [ ] Run isolated experiment **`EXP-W3-FILE-DRAG`** (verify native single-file & multi-file `Drag All` drops across macOS Spaces and Windows Explorer/Slack/Mail).
- [ ] **EXP04 & EXP10 — `Launcher` & `Macro` Cards + Starter Boards & `.summon.json` File Association**
  - [ ] Build `LauncherExecutor` (`/usr/bin/shortcuts run` on Direct, `shortcuts://run-shortcut` on Sandbox, scheme-validated URLs/paths) and `MacroExecutionEngine` (`≤ 25` flattened steps, cycle guard, unified up-front placeholder prompt, parallel/sequential `AI Task` steps).
  - [ ] Bundle 5 curated `.summon.json` Starter Boards, first-run welcome picker, and `.summon.json` OS file association (`Info.plist` UTI + `electron-builder.yml` `fileAssociations` → Import Preview Modal).
- [ ] **OSS01–OSS05 — Public Apache 2.0 Repository Readiness (`Copyright © 2026 Macrofold`)**
  - [ ] **OSS01:** Update [LICENSE](../../LICENSE) (`Copyright © 2026 Macrofold`), add `NOTICE` (Apache 2.0 Section 6 **Summon** trademark reservation) and `THIRD_PARTY_NOTICES.md`, and align [Info.plist](../../Summon/Resources/Info.plist) & [electron-builder.yml](../../windows/electron-builder.yml).
  - [ ] **OSS02:** Rewrite public [README.md](../../README.md) (`Summon Direct` `.dmg` + Homebrew + Windows + Build from Source, Starter Boards, Open-Core overview).
  - [ ] **OSS03 & OSS04:** Add `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `.github/workflows/ci.yml` (`xcodebuild`, Windows `typecheck`/`test`/`build`, backend/web tests, `check_docs_links.py`), issue/PR templates, and on-demand `SummonDirectUpdateService` (`#if DIRECT_DISTRIBUTION`, matching `WindowsUpdateService` for `.dmg` Direct installs).
  - [ ] **OSS05:** Audit internal notes/fixtures and verify `git log` author emails & zero secrets before flipping `Macrofold/Summon` public *(human review gate)*.
- [ ] **EXP11 — `$29` One-Time Pro + `$3.99/mo` Cloud Sync Entitlements & Live Billing Switch-On**
  - [ ] Split `hasLocalPro` (`$29` Stripe `mode: 'payment'` / 14-day trial / unsigned OSS dev build) from `hasCloudSync` (`$3.99/mo` Stripe `mode: 'subscription'` / 14-day trial) across `backend/src/billing/`, `Summon/`, `windows/`, and `web/`, keeping `FEATURE_ENFORCE_PAID_GATES = false` until live credentials are active.
  - [ ] Provision live Auth0 + Stripe (`$29` Pro + `$3.99/mo` Cloud Sync) production keys when ready to charge *(human/account-gated, tracked alongside [Personal Cloud Sync](personal-cloud-sync.md) `SYN04`–`SYN06`)*.

---

## 4. Explicitly Deferred Post-MVP

- [ ] **EXP05 — *(Deferred Post-MVP)* Focus Timer (`timer`) & `Reference` (`reference`) Cards**
  - Specs preserved in [Timer Cards](../features/cards/timer-cards.md) and [Scratchpad & Reference Cards §3](../features/cards/scratchpad-and-reference-cards.md#3-visual-reference-cards-cardtype--reference--deferred-post-mvp); revisit only if user demand warrants post-MVP.
