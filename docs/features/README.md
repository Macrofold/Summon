# Summon — Feature Specifications Index

> **Canonical Product Source of Truth** for **Summon** across **macOS** and **Windows**.
>
> These specifications define the **desired user-facing behavior, inputs, outputs, invariants, edge cases, and examples** of every feature in Summon. They are intentionally decoupled from technical architecture and current implementation state; implementation plans and technical design documents belong in [`docs/projects/`](../projects/).

---

## 1. Product Vision & Core Principles

**Summon** is a fast, local-first, summonable spatial HUD and composable workbench for macOS and Windows. Invoked above any active application via a global keyboard shortcut, Summon presents an instant 2D canvas of reusable **Snippet**, **Terminal**, and **Browser** cards organized into independent profiles—allowing users to copy/auto-paste composable prompts, run and monitor live terminal workflows, and access persistent web pages without breaking flow.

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
| [`workspace/`](./workspace/README.md) | Spatial canvas mechanics, profiles, Master List, and the generalized card type system | [Spatial Canvas & Layout](./workspace/spatial-canvas-and-layout.md), [Profiles & Master List](./workspace/profiles-and-master-list.md), [Card Creation & Type System](./workspace/card-creation-and-type-system.md) |
| [`cards/`](./cards/README.md) | Complete behavioral specs for every card type | [Snippet Cards & Composition](./cards/snippet-cards-and-composition.md), [Terminal Cards](./cards/terminal-cards.md), [Browser Cards](./cards/browser-cards.md) |
| [`appearance/`](./appearance/README.md) | Dual-mode themes, tactile materials, backdrop blur, and Theme Studio | [Themes & Theme Studio](./appearance/themes-and-theme-studio.md) |
| [`storage/`](./storage/README.md) | Local storage unification, portable vs machine-local data split, and JSON export/import | [Local Storage & Unification](./storage/local-storage-and-unification.md), [JSON Import & Export](./storage/json-import-export.md) |
| [`sync/`](./sync/README.md) | Opt-in personal cloud sync, accounts/authentication, granular workspace/widget sync toggles, and version history | [Accounts & Authentication](./sync/accounts-and-authentication.md), [Personal Cloud Sync](./sync/personal-cloud-sync.md), [Version History](./sync/version-history.md) |

---

## 3. Platform & Edition Capability Matrix

Summon ships as **two macOS editions** (to accommodate Mac App Store sandbox rules alongside full power-user capabilities) and **one Direct Windows edition** (full unsandboxed capabilities out of the box):

| Capability | macOS — App Store Edition | macOS — Direct Edition | Windows — Direct Edition |
| --- | --- | --- | --- |
| **Distribution Model** | App-Sandboxed (Mac App Store) | Unsandboxed (Direct Download) | Unsandboxed (Direct Installer) |
| **Floating Overlay & Global Hotkey** | Full (`⌃Space` default) | Full (`⌃Space` default) | Full (`Ctrl+Space` default) |
| **Snippet Cards (`@` References & Copy)** | Copy to clipboard (manual `⌘V`) | Copy + optional Auto-Paste (`⌘V`) | Copy + optional Auto-Paste (`Ctrl+V` + elevated fallback toast) |
| **Terminal Cards (Live Interactive PTY)** | Unavailable (explains Direct edition) | Full (login shell, interactive mini-terminal) | Full (per-card Shell Selector: Default / PowerShell / WSL / Git Bash / CMD) |
| **Browser Cards (Persistent Cookies)** | Full | Full | Full |
| **18 Themes, Theme Studio & Backdrop Blur** | Full | Full | Full (phased rollout; see §4) |
| **Same-Machine Unified Storage** | Shared macOS App Group with Direct | Shared macOS App Group with App Store | Single unified Windows local data directory |
| **Portable JSON Export / Import (`.summon.json`)** | Full | Full | Full |
| **Personal Cloud Sync & Version History** | Opt-in ([`sync/`](./sync/README.md)) | Opt-in ([`sync/`](./sync/README.md)) | Opt-in ([`sync/`](./sync/README.md)) |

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

- **Maintainer TODOs & Delivery Trackers:** [`docs/maintainers/README.md`](../maintainers/README.md) & [`docs/maintainers/needs-design.md`](../maintainers/needs-design.md) — Active implementation status, verification gates, and consolidated open design questions.
- **Active Technical Designs (`docs/projects/`):** [`unified-storage-app-group-plan.md`](../projects/unified-storage-app-group-plan.md) (macOS App Group storage), [`portable-storage-and-json-io-design.md`](../projects/portable-storage-and-json-io-design.md) (`local.json` split, `~/` normalization & `.summon.json` export/import), and [`windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md) (Windows Direct Edition Phases W1–W3).
- **Product Vision & Future Expansion:** [`PRODUCT_IDEAS.md`](../../PRODUCT_IDEAS.md) — Long-term roadmap (dynamic fill-in variables, checklists, tear-off pinning, hold-to-peek, cloud sync, multiplayer).
- **Mac App Store Submission & Audit:** [`APP_STORE_SUBMISSION.md`](../../APP_STORE_SUBMISSION.md) — macOS App Store packaging, privacy, and verification checklist.
- **Project Overview & Benchmarks:** [`README.md`](../../README.md) — Current macOS build summary and verified performance benchmarks.
- **Personal Cloud Sync & Auth Research:** [`docs/features/sync/`](./sync/README.md) & [`docs/research/sync-auth-and-aws-hosting.md`](../research/sync-auth-and-aws-hosting.md) — Opt-in personal cloud sync, authentication (Email/Password, Google, Sign in with Apple), granular sync controls, and Notion/Google Docs-style version history (distinct from future Multiplayer team collaboration). All data contracts in [`storage/`](./storage/README.md) remain forward-compatible with both.

---

## 6. Open Questions Status

All product and UX decisions across this specification suite (`platform/`, `workspace/`, `cards/`, `appearance/`, and `storage/`) are **resolved and incorporated directly into each specification**.

*(The v1.5 Personal Cloud Sync workstream in [`sync/`](./sync/README.md#6-decisions--open-design-items) also has all product decisions, [technical architecture](../projects/personal-cloud-sync-design.md), and [UI/web design blueprints](../projects/personal-cloud-sync-ui-design.md) complete.)*
