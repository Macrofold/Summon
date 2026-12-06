# Summon MVP Rollout & Launch Plan

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Waves 1–3 agent-verifiable MVP (`EXP00`–`EXP04`, `EXP06`–`EXP11`, `OSS01`–`OSS04`), Pass-1 & Pass-2 review hardening, TipTap Scratchpad (`EXP03`), Lumen Design System (`THM07`) + Marketing Site (`THM08`), and Open-Core `1/15` Free tier + Cloudflare/Neon/R2/Stripe billing (`BIL01`–`BIL05`) are implemented and unified on `main` across macOS, Windows, Cloudflare Workers + Neon + R2 backend, web portal, and `site/`; human/account/hardware launch gates (`OSS05`, `BIL06` additive Neon migration `002_composable_waves_1_3.sql` + Worker redeploy + live auth/checkout verification, physical macOS/Windows 10/11 desktop checks) remain open. | 2026-12-06 |

- **Technical Architecture & Execution Plans:** [Wave 1 Design](../projects/composable-foundation-and-wave1-design.md) · [Wave 2 Design](../projects/ai-agents-and-wave2-design.md) · [Wave 3 Design](../projects/workbench-cards-and-wave3-design.md) · [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md)
- **Behavioral Specifications:** [`docs/features/`](../features/README.md) *(Note: feature specs define desired user behavior, inputs, and outcomes—not pixel styling or UI libraries; visual components inherit Summon's theme tokens during implementation)*
- **Market, Hosting, Tax & Launch Strategy:** [Market, Licensing & Launch Research](../research/market-licensing-and-launch-strategy.md) · [Cloud Hosting & Stripe Tax Strategy](../research/cloud-hosting-and-stripe-tax-strategy.md) · [Community Workflow Research](../research/desktop-agent-and-hud-workflows.md)
- **Task & Launch Trackers:** [Open-Source & Expansion Tracker (`OSS01`–`OSS05`, `EXP00`–`EXP11`)](../maintainers/open-source-and-v2-expansion.md) · [Personal Cloud Sync & Billing Tracker (`SYN01`–`SYN06`, `BIL01`–`BIL06`)](../maintainers/personal-cloud-sync.md)
- **Open Decisions:** [Needs Design & Open Decisions](../maintainers/needs-design.md) *(0 open MVP blockers)*

---

## 1. Pre-Wave Baseline Foundation (Now Extended Through Waves 1–3)

Before Wave 1 began, the repository shipped the baseline foundation below across macOS (`Summon/`), Windows (`windows/`), cloud backend (`backend/`), and web portal (`web/`); all three waves in §3 have now been implemented and agent-verified on `feat/composable-mvp`:

- **Instant Spatial Canvas (`< 150 ms`):** Global hotkey overlay above full-screen apps and Spaces/Virtual Desktops, freeform drag, 8-edge resize, `16`-pt Shift-to-grid, Master List, 3-tier search, and non-destructive multi-monitor clamping.
- **Core 3 Card Types:** `Snippet` (recursive `@` live composition, backlinks, deletion guard, Auto-Paste), `Terminal` (embedded interactive PTY + live OS process glow on macOS Direct & Windows), and `Browser` (persistent cookies, remembered expanded window frame, OAuth popups).
- **Appearance & Theme Studio:** 18 WCAG AA dual-mode Light/Dark themes, 7 surface materials, 6 optical backdrop blur presets, and 3-route Theme Studio (`My Themes`).
- **Storage, Portability & Sync Stack:** Local SQLite WAL (`summon.sqlite`), `.summon.json` workspace/profile export & import, 30-day Trash & Version History, and Personal Cloud Sync + Web Account Portal codebase (awaiting live Auth0/Stripe production credentials when monetization switches on).

---

## 2. Agreed MVP Product, Pricing & Architecture Decisions

1. **Open-Source Licensing (`Apache 2.0`):**
   - Full monorepo (`Summon/`, `windows/`, `backend/`, `web/`, `docs/`) released publicly under **Apache License 2.0**, reserving the **Summon** name, app icon, and official signed builds under Apache 2.0 Section 6 ([Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md)).
2. **Simple, Developer-Friendly Pricing (`OQ-DIST-01`–`06` Resolved — Zero Feature Locks, Zero Countdown Trial):**
   - **Summon Free (`$0` — Free Forever, No Account Required, No 14-Day Trial):** Unlocks **100% of local features** inside **`1` Workspace (Profile) and `15` active Cards** — every card type (`Snippet`, `Terminal`, `Browser`, `AI Task`, `AI Quick Chat`, `Scratchpad`, `Checklist`, `File Board`, `Launcher`, `Macro`), `@` composition, Inline Merge-Tag Placeholders + Saved Presets + Last Used, `550 ms` Hold-to-Peek, Tear-Off Pinning, Spatial Zones, Quick-Jump (`⌘K`/`Ctrl+K`), Starter Boards, `.summon.json` export/import, and all 18+ Themes + Theme Studio (`My Themes`).
   - **Summon Pro (`$29` One-Time Unlock, Plus Applicable Tax):** Permanently unlocks **Unlimited Workspaces & Unlimited Local Cards** across macOS and Windows with zero recurring subscription (durable offline once activated; survives any future Cloud Sync cancellation).
   - **Summon Cloud Sync (`$3.99/month` or `$36/year` Optional Subscription, Plus Applicable Tax):** Automatic multi-computer **Personal Cloud Sync** (`2 GB` vault), **90-day Cloud Version History**, and synced 30-day Trash across macOS and Windows — and includes unlimited workspaces & cards for as long as the subscription remains active ([Billing, Public Checkout, Stripe Tax & Customer Portal](../features/distribution/billing-checkout-and-portal.md)).
   - *Cloud Stack & Pre-Billing Guardrail:* Hosted on **Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Cloudflare Pages + Resend** (`$0/mo` early → `~$5/mo` at scale; [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md)); never enforce a dead-end cap in public builds before live checkout is active.
3. **Polymorphic `type_payload_json` Database & Sync Architecture:**
   - Rather than adding 35+ nullable SQL columns across macOS SQLite, Windows SQLite, and Neon PostgreSQL for new card types, store card-type-specific properties in **one versioned `type_payload_json` column** on `cards` (plus a `zones` table for Spatial Zones).
   - **Why:** Zero PostgreSQL schema migrations when adding or evolving card types, clean solo maintenance, and safe forward compatibility—allowing macOS-first shipping per wave while Windows/Cloud Sync preserves newer card payloads intact without data loss.
4. **Simple `Scratchpad` Editor Boundary:**
   - `Scratchpad` cards stay a fast, clean rich-Markdown note editor (with contextual formatting buttons + 1-click Read-Only Cheat Sheet Lock `🔒`). Other cards (`Snippet`, `AI Task`) can pull in `@MyScratchpad`, while `Scratchpad` itself does not embed nested `@Card` chips inside its WYSIWYG body.
5. **MVP Card Lineup Capped at 10 High-Conviction Types:**
   - `Snippet`, `Terminal`, `Browser` *(built today)* + `AI Task`, `AI Quick Chat`, `Scratchpad`, `Checklist`, `File Board`, `Launcher`, `Macro`.
   - `Reference` (`Color Swatch Palettes` & `Lightbox Images`) and `Focus Timer` are **deferred post-MVP** (§4).

---

## 3. Three-Wave MVP Implementation Plan

Build and ship in three self-contained waves rather than one mega-branch. Every wave leaves `main` shippable.

### Wave 1 — Core Daily Multipliers (Fastest Daily Win)
*Goal: Multiply the daily usefulness of existing boards before adding any new card types.*

1. **Inline Merge-Tag Placeholders, Saved Presets & Last Used (`EXP01`):**
   - Single-surface **Inline Merge-Tag Filler** embedding interactive text, multi-line, dropdown, and toggle-clause pills directly inside the rendered sentence ([Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md)).
   - Per-card **Saved Named Presets** (pick 1 of 5 setups in a dropdown to fill 20 tags at once) + machine-local **Remember Last Used** recall + live system tokens (`{{clipboard}}`, `{{date}}`, `{{time}}`, `{{datetime}}`, `{{active_app}}`).
2. **`550 ms` Hold-to-Peek & Individual Card Tear-Off Pinning (`EXP08`):**
   - Press-and-hold `⌃Space` / `Ctrl+Space` (`≥ 550 ms`, with OS key-repeat suppressed) to glance at the board and release to dismiss with zero focus theft ([Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md)).
   - Click **Pin (`📌`)** on any card so that single card stays floating on the desktop above all apps even when Summon closes, with per-card opacity slider and Click-Through Ghost Lock (`Option`/`Alt` hover + Menu Bar unlock).
3. **App-Aware Auto-Profile Switching & `⌘K` / `Ctrl+K` Quick-Jump (`EXP08`):**
   - Bind profiles to specific apps (`Cursor`/`Xcode` → `Coding`, `Figma` → `Design`, `Zoom` → `Calls`) with instant pre-paint switching and a 1-click **Lock Profile** override ([Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md)).
   - Instant `⌘K` / `Ctrl+K` Quick-Jump command palette across the current profile or all profiles, plus `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` profile hotkeys.

### Wave 2 — AI Developer & Subscription Agent Flagship
*Goal: Deliver the #1 differentiator for AI Developers & Builders on macOS Direct and Windows.*

1. **Unified `Settings → AI & Agents` (`EXP07`):**
   - One central hub connecting existing **CLI Agent Subscriptions** (`Claude Code`, `Codex`, `Gemini CLI`, custom CLI agents—with auto-detection and 1-click terminal `Sign In…`), **Local Models** (`Ollama`, `LM Studio`), **BYOK API Keys** (OS Keychain / Credential Manager only), and **On-Device Apple Intelligence** ([AI Models & Agent Settings](../features/ai/ai-models-and-agent-settings.md)).
2. **`AI Task` Cards (`ai_task` — `EXP07`):**
   - Generalized 1-click or inline-input AI/agent workflows ([AI Task Cards](../features/ai/ai-task-cards.md)): configure agent/model, composable prompt (`@` refs + `{{...}}` tags + Presets), **Project Folder**, **Base Branch**, and optional **Isolated Git Worktree** per run (with untracked `.env*` copy and dirty-worktree cleanup safety guard).
   - Background execution with 4 clear states (`Idle`, `Running` spinner, **`Needs Input / Approval`** amber badge, `Finished`), optional **desktop notifications**, **UI-fied Markdown output** + collapsible *Thinking & Tool Activity*, inline **Continue Chat**, 1-click **Raw Terminal** toggle, and 1-click **Clean Up**.
3. **`AI Quick Chat` Cards (`ai_chat` — `EXP07`):**
   - 1-click portal opening a sizable, 8-edge-resizable, self-contained floating terminal window running a live interactive session with `Claude Code`, `Codex`, etc. (reusing Summon's `SwiftTerm` / `xterm.js` engine, supporting Minimize, Tear-Off Pinning, and optional worktrees) ([AI Quick Chat Cards](../features/ai/ai-quick-chat-cards.md)).
4. **Live Token Counter & `@Terminal` / `@AITask` Output Composition (`EXP09`):**
   - Off-main-thread estimated token counter with per-child breakdown in the Card Editor, plus referencing `@TerminalCard` (last `N` ANSI-stripped lines) and `@AITaskCard` (latest final answer) inside Snippets and downstream AI Tasks ([Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md)).

### Wave 3 — Workspace Cards, Spatial Zones, Open-Source Prep & Billing Launch
*Goal: Complete the everyday spatial workbench, curated onboarding, public Apache 2.0 repo readiness, Cloudflare + Neon cloud deployment, and live `$29` / `$3.99/mo` / `$36/yr` checkout.*

1. **Rich-Markdown `Scratchpad` Cards (`scratchpad` — `EXP03`):**
   - Inline rich-Markdown notes (bold, italics, bullet/numbered lists, headings, inline checkboxes, code blocks, links, tables + contextual formatting bar) and 1-click **Read-Only Cheat Sheet Lock (`🔒`)** ([Scratchpad & Reference Cards §2](../features/cards/scratchpad-and-reference-cards.md#2-rich-markdown-scratchpad-cards-cardtype--scratchpad)).
2. **Interactive `Checklist` Cards (`checklist` — `EXP02`):**
   - Resettable on-canvas checklists + conditional `@` prompt/template builders where checking items dynamically toggles linked `@Card` clauses ([Checklist Cards](../features/cards/checklist-cards.md)).
3. **Dual-Shape Minimizable `Spatial Zones` (`EXP08`):**
   - Subtle tinted grouping frames behind cards—drag header to move cards together, or minimize into a compact square tile (`112 × 112` default) that is freely draggable and independently 8-edge-resizable in both minimized and expanded states ([Context Switching, Zones & Quick-Jump §3](../features/workspace/context-switching-zones-and-quick-jump.md#3-spatial-zones-visual-grouping-frames)).
4. **Cross-Space `File Board` Cards (`file_board` — `EXP06`):**
   - Visual Grid/List staging board for files, `⌘V`/`Ctrl+V` pasted screenshots, brand logos, and PDFs (Managed Vault copies + Live Local Shortcuts) with 1-click `Drag All` ([File Board Cards](../features/cards/file-board-cards.md)).
5. **`Launcher` & Composable `Macro` Cards (`launcher`, `macro` — `EXP04`):**
   - 1-click URL/deep-link/Apple Shortcut/app/folder launchers and multi-step Macros chaining existing cards (including parallel or sequential `AI Task` runs) with unified up-front placeholder prompting ([Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md)).
6. **First-Run Welcome & Curated `.summon.json` Starter Boards (`EXP10`):**
   - Zero-account welcome card + bundled Starter Boards (replacing an empty sole default workspace so `8–10`-card boards fit cleanly inside `Summon Free`'s `1` workspace / `15` cards) + `.summon.json` double-click import ([Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md)).
7. **Public Open-Source Launch, Cloudflare + Neon Hosting & Live Billing Switch-On (`OSS01`–`OSS05`, `EXP11`, `BIL01`–`BIL06`):**
   - License copyright/NOTICE (`OSS01`), public `README.md` (`OSS02`), community docs & CI (`OSS03`–`OSS05`), Cloudflare Workers + Neon + R2 + Pages + Resend migration (`BIL01`), `Summon Free` (`1` workspace / `15` cards) + `$29` one-time Pro + `$3.99/mo` & `$36/yr` Cloud Sync + Stripe Tax + `?checkout=<sku>` public-website handoff (`BIL02`–`BIL06`, [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md)).

---

## 4. Explicitly Deferred Post-MVP (Out of Scope for Waves 1–3)

To keep solo maintenance light and avoid delaying launch, the following items are **deferred until after Waves 1–3 ship**:

1. **`Reference` Card Type (`reference` — Color Swatch Palettes & Zoomable Lightbox Images):**
   - *Why deferred:* Text cheat sheets now live in `Scratchpad` (with Read-Only Lock `🔒`), every card already supports full-bleed Hero Image labels, and `File Board` already handles visual assets with spacebar Quick Preview. Full spec remains preserved in [Scratchpad & Reference Cards §3](../features/cards/scratchpad-and-reference-cards.md#3-visual-reference-cards-cardtype--reference--deferred-post-mvp) if designer demand warrants adding it post-MVP.
2. **`Focus Timer` Card Type (`timer` — Pomodoro / Countdown / Stopwatch):**
   - *Why deferred:* Nice-to-have utility tile, non-essential for the primary AI developer & composable workbench launch. Full spec remains preserved in [Timer Cards](../features/cards/timer-cards.md) (`EXP05`).
3. **Mac App Store Listing vs. Direct-First Distribution (`OQ-DIST-04`):**
   - Recommended to launch **`Summon Direct`** (website `.dmg`, Homebrew Cask, Windows installer) first for MVP so 100% of features (`Auto-Paste`, `Terminal`, `Claude Code` / `Codex`, Git worktrees) and Stripe `$29` checkout work without Apple Sandbox capability gaps or dual StoreKit 2 maintenance; Mac App Store publication can follow later if desired while keeping `./scripts/verify_app_store_ready.sh` passing in CI.
4. **Long-Term Stage 3 Ideas ([`PRODUCT_IDEAS.md`](../../PRODUCT_IDEAS.md)):**
   - Calendar/telemetry tiles, stateful counters/dice, companion iPhone/iPad touch surface, and team multiplayer.
