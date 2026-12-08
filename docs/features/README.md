# Summon — Feature Specifications Index

> **Canonical Product Source of Truth** for **Summon** across **macOS** and **Windows**. *(Last reconciled: `2026-12-04 00:56 EST`)*
>
> These specifications define the **desired user-facing behavior, inputs, outputs, invariants, edge cases, and examples** of every feature in Summon. They are intentionally decoupled from technical architecture and current implementation state; implementation plans and technical design documents belong in [`docs/projects/`](../projects/).

---

## 1. Product Vision & Core Principles

**Summon** is a fast, local-first, open-source summonable spatial HUD and composable workbench for macOS and Windows. Invoked above any active application via a global keyboard shortcut, Summon presents an instant 2D canvas of reusable cards, live terminals, persistent web views, notes, files, and AI agents organized into independent profiles—allowing users to act in seconds and return straight to flow.

Every feature decision across Summon MUST adhere to six core principles:

1. **Instant Flow (`< 150 ms` Summon & Frictionless Dismissal):** Summon appears smoothly above the user's current work (including full-screen apps and virtual desktops) on the display containing the cursor, executes an action, and gets out of the way while restoring focus to the previously active application.
2. **Spatial Muscle Memory Over Linear Recall:** Users remember *where* a card sits on a 2D canvas far faster than remembering exact command names. Geometry, size, visual styling, and color carry semantic hierarchy—never forced into rigid grids unless the user holds `Shift`.
3. **Composable First:** Cards compose cleanly through a live `@` reference graph with zero hidden duplication. Updating one foundational snippet updates every parent card that embeds it immediately.
4. **Local-First & Zero-Creep Privacy:** All workspace data lives locally on the user's device with zero mandatory cloud accounts, zero telemetry, and zero background scanning. Any network use is strictly user-initiated (e.g., opening a URL inside a Browser card or running a CLI command in a Terminal card).
5. **1:1 Cross-Platform Product Parity (With Idiomatic OS Respect):** macOS and Windows deliver the same core capabilities, visual craft, keyboard ergonomics, and portable data schema, while adapting OS conventions naturally (e.g., `⌘V` vs `Ctrl+V`, Menu Bar vs System Tray, Login Shell vs Windows per-card Shell Selector).
6. **Portable Data Separated From Machine-Local Preferences:** Moving or sharing a workspace between macOS and Windows (via JSON Export/Import or [Personal Cloud Sync](./sync/README.md)) MUST preserve all cards, references, layouts, themes, and assets without clobbering machine-specific shortcuts, local directory paths, or OS-specific preferences.

> **Terminology Note:** Across this suite, **Profile** (the current UI label) and **Workspace** (used in [`sync/`](./sync/README.md)) refer to the exact same isolated spatial board entity, and **Card** and **Widget** refer to the exact same canvas item entity.

---

## 2. Specification Directory Map

| Folder | Role | Key Specifications |
| --- | --- | --- |
| [`platform/`](./platform/README.md) | OS lifecycle, overlay presentation, focus, Windows parity, accessibility & performance | [Overlay Lifecycle & Focus](./platform/overlay-lifecycle-and-focus.md), [Windows Platform Parity](./platform/windows-platform-parity.md), [Accessibility & Performance](./platform/accessibility-and-performance.md) |
| [`workspace/`](./workspace/README.md) | Spatial canvas mechanics, profiles, Master List, generalized card types, tear-off pinning, Hold-to-Peek, auto-switching, zones, Quick-Jump, and starter boards | [Spatial Canvas & Layout](./workspace/spatial-canvas-and-layout.md), [Profiles & Master List](./workspace/profiles-and-master-list.md), [Card Creation & Type System](./workspace/card-creation-and-type-system.md), [Tear-Off Pinning & Hold-to-Peek](./workspace/tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](./workspace/context-switching-zones-and-quick-jump.md), [Onboarding & Starter Boards](./workspace/onboarding-and-starter-boards.md) |
| [`composition/`](./composition/README.md) | Generalized `{{placeholder}}` inline merge-tag filler, Presets, Last Used recall, cross-card `@` outputs, and live Token/Word/Char counters | [Dynamic Variables & Live System Tokens](./composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](./composition/composable-outputs-and-token-metrics.md) |
| [`cards/`](./cards/README.md) | Complete behavioral specs for core, visual, staging, launcher, macro, and timer card types | [Snippet Cards & Composition](./cards/snippet-cards-and-composition.md), [Terminal Cards](./cards/terminal-cards.md), [Browser Cards](./cards/browser-cards.md), [Checklist Cards](./cards/checklist-cards.md), [Scratchpad & Reference Cards](./cards/scratchpad-and-reference-cards.md), [Launcher & Macro Cards](./cards/launcher-and-macro-cards.md), [Timer Cards](./cards/timer-cards.md), [File Board Cards](./cards/file-board-cards.md) |
| [`ai/`](./ai/README.md) | Unified `Settings → AI & Agents` (Claude Code / Codex subscriptions, API keys, local models, Apple Intelligence), **AI Task**, and **AI Quick Chat** cards | [AI Models & Agent Settings](./ai/ai-models-and-agent-settings.md), [AI Task Cards](./ai/ai-task-cards.md), [AI Quick Chat Cards](./ai/ai-quick-chat-cards.md) |
| [`integrations/`](./integrations/README.md) | Proposed connected cards and provider recipes for desktop workspaces | [Provider catalog](./integrations/catalog/README.md), [Card behavior](./integrations/card-behavior.md), [Workspace examples](./integrations/workspace-examples.md) |
| [`appearance/`](./appearance/README.md) | Dual-mode themes, tactile materials, backdrop blur, and Theme Studio | [Themes & Theme Studio](./appearance/themes-and-theme-studio.md) |
| [`storage/`](./storage/README.md) | Local storage unification, portable vs machine-local data split, and JSON export/import | [Local Storage & Unification](./storage/local-storage-and-unification.md), [JSON Import & Export](./storage/json-import-export.md) |
| [`sync/`](./sync/README.md) | Opt-in personal cloud sync, accounts/authentication, granular workspace/widget sync toggles, and version history | [Accounts & Authentication](./sync/accounts-and-authentication.md), [Personal Cloud Sync](./sync/personal-cloud-sync.md), [Version History](./sync/version-history.md) |
| [`distribution/`](./distribution/README.md) | Open-Core Free (`1 workspace / 15 cards`, all local features) vs. `$29` one-time Pro vs. `$3.99/mo` or `$36/yr` Cloud Sync, public website checkout handoff, sales tax, non-destructive guarantees, and Apache 2.0 rules | [Open-Core Tiers & Entitlements](./distribution/open-core-tiers-and-entitlements.md), [Billing, Checkout & Portal](./distribution/billing-checkout-and-portal.md) |

---

## 3. Platform & Edition Capability Matrix

Summon ships as **two macOS editions** (to accommodate Mac App Store sandbox rules alongside full power-user capabilities) and **one Direct Windows edition** (full unsandboxed capabilities out of the box):

| Capability | macOS — App Store Edition | macOS — Direct Edition | Windows — Direct Edition |
| --- | --- | --- | --- |
| **Distribution Model** | App-Sandboxed (Mac App Store) | Unsandboxed (Direct Download) | Unsandboxed (Direct Installer) |
| **Floating Overlay & Global Hotkey** | Full (`⌃Space` default) | Full (`⌃Space` default) | Full (`Ctrl+Space` default) |
| **Snippet Cards (`@` References, Variables & Copy)** | Copy to clipboard (manual `⌘V`) + dynamic `{{variables}}` & token counts | Copy + optional Auto-Paste (`⌘V`) + dynamic `{{variables}}` & token counts | Copy + optional Auto-Paste (`Ctrl+V` + elevated fallback toast) + dynamic `{{variables}}` & token counts |
| **Terminal Cards (Live Interactive PTY & `@` Output)** | Omitted in App Sandbox (`#if DIRECT_DISTRIBUTION`) | Full (login shell, interactive mini-terminal, `@` output composition) | Full (per-card Shell Selector: Default / PowerShell / WSL / Git Bash / CMD, `@` output composition) |
| **Browser Cards (Persistent Cookies)** | Full | Full | Full |
| **Checklist & Rich-Markdown Scratchpad Cards** *(Target; `Reference` & `Focus Timer` Post-MVP)* | Full | Full | Full |
| **Launcher & Composable Macro Cards** *(Target)* | Full (URLs, deep links, Apple Shortcuts, Macros) | Full (incl. Terminal & CLI Agent steps) | Full (URLs, launchers, Macros incl. Terminal & CLI Agent steps; Apple Shortcut cards support local Windows overrides) |
| **File Board Cards (Cross-Space File, Screenshot & Brand Staging)** *(Target)* | Full (Managed Vault + security-scoped local shortcuts) | Full (Managed Vault + live local shortcuts) | Full (Managed Vault + live local shortcuts) |
| **AI Task & AI Quick Chat Cards (`Settings → AI & Agents`)** *(Target)* | AI Task and native AI Quick Chat via supported BYOK, local models or Apple Intelligence on eligible Macs. CLI agents require Direct. | **Full** (`Claude Code` / `Codex` CLI subscriptions + isolated Git worktrees, Apple Intelligence, Ollama, BYOK API keys, & floating `AI Quick Chat`) | **Full** (`Claude Code` / `Codex` CLI subscriptions native or WSL + isolated Git worktrees, Ollama, BYOK API keys, & floating `AI Quick Chat`) |
| **Connected integration recipes** *(Proposed beyond MVP)* | Native/API and supported web/app surfaces within the sandbox. Device and provider restrictions apply. | Same core catalog, including eligible local routes. | Same core catalog, with Windows alternatives for Mac-only services. [Coverage and states](./integrations/README.md) |
| **`550 ms` Hold-to-Peek, Tear-Off Pinning, Dual-Shape Spatial Zones, Auto-Profile Switching & Quick-Jump** *(Target)* | Full | Full | Full |
| **18 Themes, Theme Studio & Backdrop Blur** | Full (all 18 themes + Theme Studio unlocked in Free) | Full (all 18 themes + Theme Studio + optical blur unlocked in Free) | Full (all 18 themes + Theme Studio unlocked in Free; phased rollout §4) |
| **Same-Machine Unified Storage** | Shared macOS App Group with Direct | Shared macOS App Group with App Store | Single unified Windows local data directory |
| **Portable JSON Export / Import (`.summon.json`) & Starter Boards** | Full | Full | Full |
| **Personal Cloud Sync & Version History** | Opt-in ([`sync/`](./sync/README.md)) | Opt-in ([`sync/`](./sync/README.md)) | Opt-in ([`sync/`](./sync/README.md)) |
| **Open-Core Tier Model & License** | Free (`$0`, `1` workspace / `15` cards) / Pro (`$29` one-time) / Cloud Sync (`$3.99/mo` or `$36/yr`); Apache 2.0 source *(optional post-MVP channel)* | **Primary MVP Channel:** Free (`$0`, `1` workspace / `15` cards, all local features) / Pro (`$29` one-time) / Cloud Sync (`$3.99/mo` or `$36/yr`) via Stripe; Apache 2.0 source | **Primary MVP Channel:** Free (`$0`, `1` workspace / `15` cards, all local features) / Pro (`$29` one-time) / Cloud Sync (`$3.99/mo` or `$36/yr`) via Stripe; Apache 2.0 source |

---

## 4. Windows Rollout Phases (1:1 Target Parity)

While every specification in `docs/features/` defines **full 1:1 target parity** across macOS and Windows, Windows delivery is structured into three phases so personal daily-driver usage unlocks immediately:

| Phase | Goal | Included Capabilities |
| --- | --- | --- |
| **Phase W1 — Daily-Driver Core** | Usable on Windows immediately for daily snippet, terminal, and browser workflows | Global hotkey (`Ctrl+Space`) + floating overlay + focus restoration; freeform canvas (drag, 8-edge resize, Shift-to-grid); Profiles & Master List; Card Type Picker + Lucide cross-OS icon mapping; full Snippet cards (`@` picker, inline pills, recursive resolution, backlinks, Auto-Paste `Ctrl+V` + elevated-window toast); full Terminal cards (per-card Shell Selector, always-`cd`, process detection, interactive mini-terminal, ANSI colors); full Browser cards (persistent cookies, OAuth popups, toolbar, `↗` open in system browser); System/Light/Dark appearance + core themes; Unified local storage + `.summon.json` Export/Import. |
| **Phase W2 — Full Visual Craft & Theme Studio Parity** | 1:1 visual fidelity with macOS | Full 18 curated dual-mode themes, all 7 surface materials, all 6 backdrop blur styles + blur strength & tint sliders, full Theme Studio (Overview / Edit / Browse + My Themes custom save/rename/delete/revert), configurable running-process glow color, Reading Text Scale, and full accessibility overrides. |
| **Phase W3 — Distribution & Cloud Sync Integration** | Frictionless deployment & multi-machine sync | Code-signed installer (SmartScreen-clean), auto-update, multi-DPI / virtual-desktop hardening, and Windows client integration with [Personal Cloud Sync & Version History](./sync/README.md) (including system-browser Google & Apple Sign-In). |

---

## 5. Related Documentation

- **Maintainer TODOs & Delivery Trackers:** [`docs/maintainers/README.md`](../maintainers/README.md), [`docs/maintainers/open-source-and-v2-expansion.md`](../maintainers/open-source-and-v2-expansion.md), & [`docs/maintainers/needs-design.md`](../maintainers/needs-design.md).
- **MVP Rollout & Active Technical Designs (`docs/roadmap/` & `docs/projects/`):** [`mvp.md`](../roadmap/mvp.md) (3-wave MVP sequence), [`composable-foundation-and-wave1-design.md`](../projects/composable-foundation-and-wave1-design.md) (Wave 1), [`ai-agents-and-wave2-design.md`](../projects/ai-agents-and-wave2-design.md) (Wave 2), [`workbench-cards-and-wave3-design.md`](../projects/workbench-cards-and-wave3-design.md) (Wave 3), [`personal-cloud-sync-design.md`](../projects/personal-cloud-sync-design.md), and [`windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md).
- **Product Vision & Future Expansion:** [`PRODUCT_IDEAS.md`](../../PRODUCT_IDEAS.md) — Long-term roadmap & moonshots.
- **Mac App Store Submission & Audit:** [`APP_STORE_SUBMISSION.md`](../../APP_STORE_SUBMISSION.md) — macOS App Store packaging, privacy, and verification checklist.
- **Project Overview & Benchmarks:** [`README.md`](../../README.md) — Current macOS build summary and verified performance benchmarks.
- **Personal Cloud Sync & Auth Research:** [`docs/features/sync/`](./sync/README.md) & [`docs/research/sync-auth-and-aws-hosting.md`](../research/sync-auth-and-aws-hosting.md) — Opt-in personal cloud sync, authentication, granular sync controls, and version history.

---

## 6. Open Questions Status

- **v1.0–v1.5 Foundation, Cloud Sync & MVP Waves 1–3 (`platform/`, `workspace/`, `composition/`, `ai/`, MVP `cards/`, `appearance/`, `storage/`, `sync/`, `distribution/`):** All MVP product and technical design decisions are **resolved and designed** across [`docs/projects/`](../projects/README.md) (0 open MVP blockers; only deferred post-MVP `Reference` / `Focus Timer` items remain parked in [`docs/maintainers/needs-design.md`](../maintainers/needs-design.md)).
