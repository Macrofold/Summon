# Maintainer Tracker: Open-Source Prep & Composable Expansion Suite

- **Maintainer Index:** [Maintainer Work Index](README.md) · [Needs Design & Open Decisions](needs-design.md)
- **Feature Specs:** [Composition Engine](../features/composition/README.md) · [Card Types](../features/cards/README.md) · [Workspace Flow & Onboarding](../features/workspace/README.md) · [Open-Core Distribution](../features/distribution/README.md)

This tracker owns two distinct workstreams:
1. **Open-Source Public Launch Preparation (`OSS01`–`OSS05`)** for making the full `Macrofold/Summon` monorepo (`Summon/`, `windows/`, `backend/`, `web/`) public under Apache 2.0.
2. **Proposed Technical Design & Implementation Gates (`EXP01`–`EXP11`)** for the expanded composable feature suite targeting AI Developers & Builders and Visual Thinkers / Knowledge Workers across macOS (App Store & Direct) and Windows Direct. *(All `EXP*` items are **Proposed**—feature specs are complete, while technical designs and runtime implementation await explicit go-ahead and resolution of `Decision required` items in [Needs Design](needs-design.md).)*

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
  - Neutralize internal personal/project notes where desired (`"Mike"` in `AGENTS.md` / `.agents/`, internal AWS cost/account notes in [sync-auth-and-aws-hosting.md](../research/sync-auth-and-aws-hosting.md), and legacy `"OpenLegend"` test/doc references).
  - Verify `git log --format="%an <%ae>" | sort -u` contains no unintended private email addresses and confirm zero secrets or user stores exist in commit history before toggling `Macrofold/Summon` public on GitHub.

---

## 2. Proposed Feature Expansion Roadmap (`EXP01`–`EXP11` — Awaiting Tech Design & Go-Ahead)

> **Status:** Feature specifications complete in `docs/features/`. Technical architecture plans (`docs/projects/`) and runtime implementation have **not** started and require explicit authorization.

- [ ] **EXP01 — *(Proposed)* Dynamic Variables (`{{...}}`), Live System Tokens & Generalized Composable `@` Outputs**
  - Specs: [Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md).
  - Needs: Technical design for generalized tokenizer/AST parser, DAG-deduplicated Fill-In Popover, local recent-value recall store, and cross-type `@` output resolvers (macOS + Windows).
- [ ] **EXP02 — *(Proposed)* Interactive Checklist Cards & Conditional `@` Clause Builders**
  - Spec: [Checklist Cards](../features/cards/checklist-cards.md).
  - Needs: Schema extension (`checklist` type + ordered `items` + optional `linkedCardId` & `defaultChecked`), inline canvas card UI, undoable Reset, and item-level sync merge.
- [ ] **EXP03 — *(Proposed)* Scratchpad Cards & Glanceable Reference Cards (Markdown, Color Palette, Reference Image)**
  - Spec: [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md).
  - Needs: Live inline editable Scratchpad canvas view with Escape focus release, GFM Markdown + table renderer, interactive 1-click Color Swatch grid + bulk importer, and `≤ 2,048 px` Reference Image lightbox viewer.
- [ ] **EXP04 — *(Proposed)* Action Launcher Cards & Composable Macro Stacks** *(Includes `OQ-CARD-06` Apple Shortcuts sandbox verification)*
  - Spec: [Action & Macro Cards](../features/cards/action-and-macro-cards.md).
  - Needs: Technical design verifying sandboxed macOS `shortcuts://` / App Intents behavior (`OQ-CARD-06`), Windows launcher/URI handling, cross-OS local overrides, and cycle-checked step runner with live progress pill.
- [ ] **EXP05 — *(Proposed)* Focus Timer, Pomodoro & Stopwatch Cards**
  - Spec: [Timer Cards](../features/cards/timer-cards.md).
  - Needs: Monotonic background timer service surviving overlay hide/profile switch/sleep, inline canvas dial/controls, built-in chimes, and non-activating completion banner.
- [ ] **EXP06 — *(Proposed)* File & Asset Drop Shelf Cards & AI Context Packing** *(Includes `OQ-CARD-08` outward drag verification)*
  - Spec: [File Drop Shelf Cards](../features/cards/file-drop-shelf-cards.md).
  - Needs: Technical design for Managed Vault (`≤ 25 MB`/file, `≤ 100 MB`/shelf) + macOS security-scoped bookmark live references, reliable outward OS drag while fading overlay (`OQ-CARD-08`), and UTF-8 AI Context Pack composition + token estimator.
- [ ] **EXP07 — *(Proposed)* On-Device & BYOK AI Transform Cards** *(Includes `OQ-CARD-10` macOS 26 Foundation Models availability)*
  - Spec: [AI Transform Cards](../features/cards/ai-transform-cards.md).
  - Needs: Technical design for On-Device Apple Foundation Models runtime gating (`OQ-CARD-10`), local Ollama/OpenAI-compatible loopback client, direct BYOK Gemini/Anthropic/OpenAI streaming clients with strictly OS-Keychain/Credential-Manager key storage, and streaming Result Popover.
- [ ] **EXP08 — *(Proposed)* Hold-to-Peek Ghost Mode, Individual Card Tear-Off Pinning, Auto-Profile Switching, Spatial Zones & Quick-Jump (`⌘K` / `Ctrl+K`)** *(Includes `OQ-FLOW-01` click-through modifier unlock)*
  - Specs: [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md).
  - Needs: Technical design for non-focus-stealing Peek mode, independent floating pinned windows + Click-Through modifier unlock (`OQ-FLOW-01`), frontmost app-binding matcher, Spatial Zone containment/collapse, and Quick-Jump palette.
- [ ] **EXP09 — *(Proposed)* Live Resolved Token/Word/Char Counter & Terminal `@` Output Composition**
  - Spec: [Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md) + [Terminal Cards](../features/cards/terminal-cards.md).
  - Needs: Fast off-main-actor BPE-calibrated local token counter with per-child breakdown popover, and clean ANSI-stripped line-buffer extraction from `SwiftTerm` / `xterm.js` sessions.
- [ ] **EXP10 — *(Proposed)* First-Run Onboarding Welcome Card, 5 Bundled `.summon.json` Starter Boards & File Association** *(Includes `OQ-FLOW-06`)*
  - Spec: [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md).
  - Needs: Curated `.summon.json` starter templates (with Mac App Store adaptation for `AI Coding Cockpit`), calm first-run picker, Starter Gallery, and `.summon.json` OS file association (`OQ-FLOW-06`).
- [ ] **EXP11 — *(Proposed)* Open-Core Basic vs. Pro Feature Gating & Entitlement Enforcement** *(Depends on `OQ-DIST-01` pricing SKU decision)*
  - Spec: [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md).
  - Needs: Complete local feature gating (4 Basic themes vs. 18+ Pro Theme Studio, Basic vs. Pro card types & flow multipliers, non-destructive downgrade behavior, StoreKit 2 vs. Stripe guideline-compliant upgrade sheets, and self-build dev defaults).
