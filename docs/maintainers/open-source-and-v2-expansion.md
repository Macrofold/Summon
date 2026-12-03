# Maintainer Tracker: Open-Source Prep & Composable Expansion Suite

- **Maintainer Index:** [Maintainer Work Index](README.md) · [Needs Design & Open Decisions](needs-design.md)
- **MVP Rollout & Sequencing:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md)
- **Feature Specs:** [Composition Engine](../features/composition/README.md) · [AI & Agent Suite](../features/ai/README.md) · [Card Types](../features/cards/README.md) · [Workspace Flow & Onboarding](../features/workspace/README.md) · [Open-Core Distribution](../features/distribution/README.md)
- **Supporting Research:** [Community Workflow Research](../research/desktop-agent-and-hud-workflows.md)

This tracker owns two distinct workstreams:
1. **Open-Source Public Launch Preparation (`OSS01`–`OSS05`)** for making the full `Macrofold/Summon` monorepo (`Summon/`, `windows/`, `backend/`, `web/`) public under Apache 2.0.
2. **Proposed Technical Design & Implementation Gates (`EXP01`–`EXP11`)** for the expanded composable feature suite across macOS (App Store & Direct) and Windows Direct. *(All `EXP*` items are **Proposed**—feature specs are complete, while technical designs and runtime implementation await explicit go-ahead and resolution of `Decision required` items in [Needs Design](needs-design.md).)*

---

## 1. Open-Source Repository Launch Prep (`OSS01`–`OSS05`)

- [ ] **OSS01 — License Copyright, `NOTICE` / Trademark Policy & Third-Party Attributions** *(Depends on `OQ-DIST-03` canonical copyright holder string)*
  - Fill in the `[yyyy] [name of copyright owner]` placeholder at the bottom of [LICENSE](../../LICENSE).
  - Add an Apache 2.0 `NOTICE` file (and optional `TRADEMARKS.md`) reserving the **Summon** name, logo, app icon, `com.summon.*` identifiers, and official signed builds under Apache 2.0 Section 6.
  - Align copyright strings across [Info.plist](../../Summon/Resources/Info.plist) and [electron-builder.yml](../../windows/electron-builder.yml).
  - Add `THIRD_PARTY_NOTICES.md` attributing bundled open-source packages (`SwiftTerm`, Lucide, Electron, `xterm.js`, `node-pty`, TipTap, `better-sqlite3`, React, etc.).
- [ ] **OSS02 — Public-Facing `README.md` Rewrite**
  - Rewrite [README.md](../../README.md) for external users and contributors: concise plain-English value pitch, hero demo video/GIF, official download links (**Mac App Store**, **macOS Direct**, **Windows**, **Build from Source**), transparent Open-Core / Apache 2.0 summary, Starter Board links, and up-to-date local build & test instructions across macOS, Windows, `backend/`, and `web/`.
- [ ] **OSS03 — Standard Open-Source Community Files**
  - Add `CONTRIBUTING.md` (local macOS Xcode/XcodeGen + Windows/Node setup, App Store sandbox vs. Direct rules, test commands, PR checklist).
  - Add `SECURITY.md` (private vulnerability reporting process for terminal, clipboard, browser, and auth surfaces).
  - Add `CODE_OF_CONDUCT.md` (Contributor Covenant).
- [ ] **OSS04 — `.github/` CI Workflows, Templates & Funding Metadata**
  - Add GitHub Actions CI workflows running macOS tests (`xcodebuild`), Windows checks (`typecheck`, `test`, `build`), backend/web checks, and `python3 scripts/check_docs_links.py` on pull requests.
  - Add issue templates (macOS App Store Bug, macOS Direct Bug, Windows Bug, Feature Request, Community Starter Board) and a PR template.
  - Optionally add `.github/FUNDING.yml` linking to official builds / sponsorship channels.
- [ ] **OSS05 — Pre-Public Repository Hygiene & Git History Audit** *(Human review before flipping repo visibility to Public)*
  - Neutralize internal personal/project notes and third-party inspiration URLs where desired (`"Mike"` in `AGENTS.md` / `.agents/`, internal AWS cost/account notes in [sync-auth-and-aws-hosting.md](../research/sync-auth-and-aws-hosting.md), legacy `"OpenLegend"` test/doc references, and external URL fixture in `SummonTests/GeometryAndLayoutTests.swift:169`).
  - Verify `git log --format="%an <%ae>" | sort -u` contains no unintended private email addresses and confirm zero secrets or user stores exist in commit history before toggling `Macrofold/Summon` public on GitHub.

---

## 2. Proposed Feature Expansion Roadmap (`EXP01`–`EXP11` — Sequenced in [`docs/roadmap/mvp.md`](../roadmap/mvp.md))

> **Status & Shared Schema Architecture:** Feature specifications are complete in `docs/features/` and sequenced into a 3-wave MVP in [`docs/roadmap/mvp.md`](../roadmap/mvp.md) (with `Reference` and `Focus Timer` deferred post-MVP). **Agreed database/sync rule:** store new card-type properties in a **single versioned `type_payload_json` column** on `cards` (plus `zones` for Spatial Zones) across macOS SQLite, Windows SQLite, and AWS Postgres so card types evolve without multi-database column sprawl or sync schema churn. Runtime implementation awaits Wave 1 go-ahead.

- [ ] **EXP01 — *(Wave 1)* Inline Merge-Tag Placeholders (`{{...}}`), Saved Presets, Last Used & Generalized `@` Outputs**
  - Specs: [Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md).
  - Needs: Technical design for placeholder parser, single-surface **Inline Merge-Tag Filler** (embedded text/multi-line/dropdown/toggle tags with live multi-occurrence sync), portable per-card **Named Presets**, local **Last Used** recall, and cross-type `@` output resolvers (macOS + Windows).
- [ ] **EXP02 — *(Wave 3)* Interactive Checklist Cards & Conditional `@` Clause Builders**
  - Spec: [Checklist Cards](../features/cards/checklist-cards.md).
  - Needs: `type_payload_json` schema (`checklist` type + ordered `items` + optional `linkedCardId` & `defaultChecked`), inline canvas card UI, undoable Reset, and item-level sync merge.
- [ ] **EXP03 — *(Wave 3: Scratchpad · Post-MVP Deferred: Reference)* Rich-Markdown Scratchpad Cards (With Read-Only Cheat Sheet Lock)**
  - Spec: [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md).
  - Needs (Wave 3): Rich-Markdown WYSIWYG/hybrid editor with contextual formatting bar (bold, italic, bullet/numbered lists, headings, inline checkboxes, code blocks, links, tables; one-way `@Scratchpad` outbound composition only) + 1-click Read-Only Lock (`🔒`). *(`Reference` Color Swatch Palettes & Lightbox Images deferred post-MVP.)*
- [ ] **EXP04 — *(Wave 3)* Launcher Cards & Composable Macro Cards** *(Includes `OQ-CARD-06` Apple Shortcuts sandbox verification)*
  - Spec: [Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md).
  - Needs: Technical design verifying sandboxed macOS Apple Shortcuts behavior (`OQ-CARD-06`), Windows launcher/URI handling, cross-OS local overrides, and cycle-checked Macro runner (including parallel/sequential `AI Task` steps) with unified up-front input prompting.
- [ ] **EXP05 — *(Deferred Post-MVP)* Focus Timer, Pomodoro & Stopwatch Cards**
  - Spec: [Timer Cards](../features/cards/timer-cards.md).
  - Needs (Post-MVP): Monotonic background timer service surviving overlay hide/profile switch/sleep, inline canvas dial/controls, built-in chimes, and non-activating completion banner.
- [ ] **EXP06 — *(Wave 3)* File Board Cards (Cross-Space File, Screenshot & Brand Staging)** *(Includes `OQ-CARD-08` outward drag verification)*
  - Spec: [File Board Cards](../features/cards/file-board-cards.md).
  - Needs: Technical design for Managed Vault (`≤ 25 MB`/file, `≤ 100 MB`/board) + macOS security-scoped bookmark live shortcuts, `⌘V`/`Ctrl+V` screenshot/file paste, `Drag All` batch drag, and reliable outward OS drag while fading the overlay (`OQ-CARD-08`).
- [ ] **EXP07 — *(Wave 2)* Unified `Settings → AI & Agents`, `AI Task` Cards & `AI Quick Chat` Cards** *(Includes `OQ-AI-02` & `OQ-AI-03`)*
  - Specs: [AI Models & Agent Settings](../features/ai/ai-models-and-agent-settings.md), [AI Task Cards](../features/ai/ai-task-cards.md), [AI Quick Chat Cards](../features/ai/ai-quick-chat-cards.md).
  - Needs: Technical design for CLI Agent subscription discovery/sign-in (`Claude Code`, `Codex`, `Gemini CLI`, custom harnesses), structured stream parsing + PTY fallback (`OQ-AI-03`), isolated Git worktree creation + `.env` copy + dirty-worktree cleanup guard, 4-state badges + OS notifications (`Running` / `Needs Input` / `Finished` / `Failed`), UI-fied Result & Follow-Up Chat window, On-Device Apple Foundation Models gating (`OQ-AI-02`), local Ollama/BYOK Keychain clients, and self-contained resizable `AI Quick Chat` terminal windows.
- [ ] **EXP08 — *(Wave 1: Peek, Pinning, Auto-Switch, Quick-Jump · Wave 3: Spatial Zones)* Spatial Flow Multipliers** *(Includes `OQ-FLOW-01` click-through modifier unlock)*
  - Specs: [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md).
  - Needs: `550 ms` press-and-hold Peek mode (with key-repeat suppression), independent floating pinned windows + Click-Through modifier unlock (`OQ-FLOW-01`), frontmost app-binding matcher, `⌘K`/`Ctrl+K` Quick-Jump palette (Wave 1), and Spatial Zones with independent resizable `expandedFrame` & `collapsedFrame` shapes (Wave 3).
- [ ] **EXP09 — *(Wave 2)* Live Resolved Token/Word/Char Counter & Terminal / AI Task `@` Output Composition**
  - Spec: [Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md) + [Terminal Cards](../features/cards/terminal-cards.md).
  - Needs: Fast off-main-actor BPE-calibrated local token counter with per-child breakdown popover, and clean ANSI-stripped line-buffer extraction from active Terminal sessions.
- [ ] **EXP10 — *(Wave 3)* First-Run Onboarding Welcome Card, Curated `.summon.json` Starter Boards & File Association** *(Includes `OQ-FLOW-06`)*
  - Spec: [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md).
  - Needs: Curated `.summon.json` starter templates, calm first-run picker, Starter Gallery, and `.summon.json` OS file association (`OQ-FLOW-06`).
- [ ] **EXP11 — *(Wave 3)* Open-Core Basic vs. `$29` Pro / `$3.99/mo` Cloud Sync Entitlement Enforcement** *(Includes `OQ-DIST-04` channel choice)*
  - Spec: [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md).
  - Needs: Local feature gating (Basic vs. `$29` one-time Pro vs. `$3.99/mo` Cloud Sync, avoiding dead-end card caps before live billing is active), non-destructive downgrade behavior, Stripe checkout wiring (plus StoreKit 2 only if Mac App Store listing is chosen under `OQ-DIST-04`), and self-build dev defaults.
