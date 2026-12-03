# Future Work Needing Design & Open Decisions

This register tracks unresolved product decisions and design-readiness items across Summon's specifications. Focused trackers under [`docs/maintainers/`](README.md) own implementation and verification; this register keeps unresolved choices visible so agents resolve them with Mike before dependent engineering work starts.

## Dispositions

| Disposition | Meaning |
| --- | --- |
| **Decision required** | Product/owner choice needed before locking dependent design or implementation. |
| **Needs scoped design** | Wanted capability still needs a concrete UX or technical contract before coding. |
| **Open** | Recommended default exists in the spec; confirm or adjust before implementation. |

## Core Product & Windows Parity Specifications (`docs/features/`)

All product and UX decisions across the core v1.0–v1.5 specification suite (`platform/`, core `workspace/`, core `cards/`, `appearance/`, and `storage/`) are **resolved and incorporated directly into each canonical spec** (see [`docs/features/README.md`](../features/README.md#6-open-questions-status)).

Technical architecture and stack design for portable storage, `.summon.json` import/export, and Windows Direct Edition Phases W1–W3 is **complete** in [`docs/projects/portable-storage-and-json-io-design.md`](../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`) and [`docs/projects/windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md) (`WIN01`–`WIN03`, `THM04`).

## Personal Cloud Sync & Version History Open Questions (`SYNC-OQ-*`)

All product decisions (`SYNC-OQ-01`–`06`, `08`–`10`) and visual/component UI designs (`SYNC-OQ-07`) across [`docs/features/sync/`](../features/sync/README.md#6-decisions--open-design-items) are **resolved and designed** in:
- [Personal Cloud Sync Technical Design](../projects/personal-cloud-sync-design.md) (`summon.sqlite` WAL `RP01`, AWS TypeScript/CDK backend, Auth0 Universal Login + decoupled RDS Postgres `users`, direct StoreKit 2 + Stripe billing, sync/conflict/history engines, and `EXP-SYNC-*` experiments)
- [Personal Cloud Sync UI & Web Portal Design Blueprint](../projects/personal-cloud-sync-ui-design.md) *(resolves `SYNC-OQ-07` across Settings → Account, Sync badges & Option-B dialog, Merge modals, Version History drawer + `@`-ref diff, Trash, and `account.getsummon.app` / `auth.getsummon.app` in an OpenAI / Anthropic / Exa aesthetic)*

No open product or design blockers remain across the v1.0–v1.5 foundation, Windows parity, or Personal Cloud Sync workstreams. Implementation and verification live in [Personal Cloud Sync Tracker](personal-cloud-sync.md) (`SYN03`–`SYN06`), including subjective human visual sign-off once rendered.

## Composable Expansion, AI/Agent Suite & Open-Core Distribution (`OQ-COMP-*`, `OQ-CARD-*`, `OQ-AI-*`, `OQ-FLOW-*`, `OQ-DIST-*`)

Feature specifications are complete across [`docs/features/composition/`](../features/composition/README.md), [`docs/features/ai/`](../features/ai/README.md), expanded [`docs/features/cards/`](../features/cards/README.md), [`docs/features/workspace/`](../features/workspace/README.md), and [`docs/features/distribution/`](../features/distribution/README.md), and sequenced into a 3-wave MVP in [`docs/roadmap/mvp.md`](../roadmap/mvp.md). Pricing (`OQ-DIST-01`: **`$29` one-time Summon Pro** + **`$3.99/month` Cloud Sync**), the polymorphic **`type_payload_json`** card schema architecture, and pure-Markdown `Scratchpad` boundaries are **resolved**. The following open items remain (tracked in [Open-Source & Expansion Tracker](open-source-and-v2-expansion.md)):

| ID | Owning Spec | Topic | Disposition | Recommended Default / Next Step |
| --- | --- | --- | --- | --- |
| `OQ-DIST-03` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Canonical copyright holder string across license, notice, and app packaging metadata | **Decision required** | Confirm `Copyright © 2026 Macrofold` vs. `Copyright © 2026 Summon Contributors` before `OSS01`. |
| `OQ-DIST-04` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Launch **`Summon Direct` only** for MVP vs. also publishing a sandboxed **Mac App Store** listing (where Direct-only features must be silently hidden—never linked to an outside download) | **Decision required** | Recommend shipping `Summon Direct` (`.dmg` + Homebrew + Windows) first for MVP while keeping `verify_app_store_ready.sh` passing in CI. |
| `OQ-CARD-06` | [Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md) | Sandboxed macOS Apple Shortcuts invocation & text-input passing | **Needs scoped design** | Verify clean App-Sandbox Shortcut launching and input/return handling on macOS 14–26 during `EXP04` technical design. |
| `OQ-CARD-08` | [File Board Cards](../features/cards/file-board-cards.md) | Outward OS file drag overlay-fade timing on macOS & Windows | **Needs scoped design** | Verify native OS drag-session continuity when fading the overlay mid-drag during `EXP06` technical design. |
| `OQ-AI-02` | [AI Models & Agent Settings](../features/ai/ai-models-and-agent-settings.md) | macOS 26+ Apple Foundation Models runtime availability & graceful fallback across macOS 14–15, Intel Macs, and Windows | **Needs scoped design** | Define runtime availability check and clean compatibility labeling during `EXP07` technical design. |
| `OQ-AI-03` | [AI Task Cards](../features/ai/ai-task-cards.md) | Structured event-stream parsing + session resume vs. PTY fallback across CLI agent versions (`Claude Code`, `Codex`, custom CLIs) | **Needs scoped design** | Specify exact adapter protocol for UI-fied thinking/tool blocks and `Needs Input` detection during `EXP07` technical design. |
| `OQ-FLOW-01` | [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md) | Modifier-hold detection (`Option` / `Alt`) to unlock Click-Through pinned windows | **Needs scoped design** | Verify reliable hover/modifier unlock on macOS and Windows, backed by Menu Bar / Tray menu fallback (`EXP08`). |
| `OQ-FLOW-06` | [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md) | OS `.summon.json` file association double-click import flow | **Needs scoped design** | Register `.summon.json` document type on macOS and Windows opening the non-destructive Import Preview Modal (`EXP10`). |
| `OQ-COMP-01` | [Dynamic Variables](../features/composition/dynamic-variables-and-tokens.md) | Existing `{{placeholder}}` cards & saved Presets resolving cleanly after Pro → Basic downgrade | **Open** | Keep existing cards & Presets resolving cleanly; badge net-new placeholder/Preset authoring as Pro. |
| `OQ-COMP-02` | [Dynamic Variables](../features/composition/dynamic-variables-and-tokens.md) | Soft caps of `50` interactive placeholders per run and `25` saved Presets per card | **Open** | Confirm soft caps during `EXP01`. |
| `OQ-COMP-03` | [Composable Outputs](../features/composition/composable-outputs-and-token-metrics.md) | Fast zero-dependency local BPE-calibrated heuristic token estimator (`~` prefix) | **Open** | Use local heuristic (~5–10% accuracy, `< 2 ms`, zero network/bundle bloat). |
| `OQ-COMP-04` | [Composable Outputs](../features/composition/composable-outputs-and-token-metrics.md) | ANSI/TUI line-buffer stripping for `@TerminalCard` output composition | **Open** | Strip ANSI control sequences and trailing blank prompt padding from rendered line buffers. |
| `OQ-CARD-01` | [Checklist Cards](../features/cards/checklist-cards.md) | Soft cap of `200` items per Checklist card (virtualized above `40`) | **Open** | Confirm default soft cap during `EXP02`. |
| `OQ-CARD-02` | [Checklist Cards](../features/cards/checklist-cards.md) | Coalescing rapid on-canvas checkbox toggles in Version History | **Open** | Coalesce rapid toggles under standard revision coalescing window. |
| `OQ-CARD-03` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `2,048 px` max sanitized dimension for Reference Image cards (vs. `1,024 px` card labels) | **Open** | Preserve crispness for dense diagrams and charts. |
| `OQ-CARD-04` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `"Keep overlay open after swatch copy"` default on Color Palette cards | **Open** | Default **OFF** (matches Snippet copy-and-dismiss); toggleable ON per palette card. |
| `OQ-CARD-05` | [Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md) | Maximum `25` expanded steps per Macro execution | **Open** | Confirm step ceiling alongside hard cycle protection. |
| `OQ-CARD-07` | [Timer Cards](../features/cards/timer-cards.md) | Optional Menu Bar / System Tray active timer countdown indicator | **Open** | Default OFF; add opt-in Settings toggle if requested. |
| `OQ-CARD-09` | [File Board Cards](../features/cards/file-board-cards.md) | `25 MB` per-file / `100 MB` per-board Managed Vault caps (with 1-click Local Shortcut fallback) | **Open** | Fits `2 GB` Cloud Sync soft quota and `100 MB` `.summon.json` cap. |
| `OQ-AI-01` | [AI Models & Agent Settings](../features/ai/ai-models-and-agent-settings.md) | Custom user-defined CLI Agent harness profiles alongside built-in `Claude Code` / `Codex` / `Gemini CLI` | **Open** | Include `"Custom CLI Agent…"` option for open-source/internal CLI tools. |
| `OQ-AI-04` | [AI Task Cards](../features/ai/ai-task-cards.md) | Default managed directory for temporary Git worktrees + global `"Manage Active Worktrees"` settings list | **Open** | Store under Summon's local app folder (`worktrees/`) rather than cluttering parent repo directories. |
| `OQ-AI-05` | [AI Task Cards](../features/ai/ai-task-cards.md) | Abort synthetic Auto-Paste if frontmost external app changed while an `AI Task` was running | **Open** | Strictly abort Auto-Paste and copy to clipboard with non-activating toast. |
| `OQ-FLOW-02` | [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md) | Opt-in `"Hide pinned cards from screen sharing"` privacy toggle | **Open** | Strongly recommended via native OS window capture-exclusion controls. |
| `OQ-FLOW-03` | [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md) | Clicking empty interior space of an expanded Spatial Zone dismisses overlay | **Open** | Dismiss on empty body click; reserve header strip & 8 edges for Zone manipulation. |
| `OQ-FLOW-04` | [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md) | Overlapping Spatial Zones card drag ownership | **Open** | Top-most Zone (`highest zIndex`) containing card center owns it during Zone drag; no nested Zones. |
| `OQ-FLOW-05` | [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md) | Basic users installing first-run Starter Boards containing Pro preview cards | **Open** | Allow installing any Starter Board (`≤ 12` cards) within Basic limits with subtle Pro preview hints. |
| `OQ-DIST-02` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Local Pro-gate behavior in self-compiled unsigned open-source builds | **Open** | Allow local open-core development/testing freely in unsigned builds; enforce canonical Basic/Pro entitlements in official signed Macrofold builds. |

## Maintenance Rules

- When an item is answered by Mike, update both the owning feature spec table and this register, record consequential product choices in [docs/documentation-changelog.md](../documentation-changelog.md), and move execution into the linked focused tracker.
- Do not invent answers to `Decision required` or `Needs scoped design` items while implementing dependent code.
