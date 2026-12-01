# Future Work Needing Design & Open Decisions

This register tracks unresolved product decisions and design-readiness items across Summon's specifications. Focused trackers under [`docs/maintainers/`](README.md) own implementation and verification; this register keeps unresolved choices visible so agents resolve them with Mike before dependent engineering work starts.

## Dispositions

| Disposition | Meaning |
| --- | --- |
| **Decision required** | Product/owner choice needed before locking dependent design or implementation. |
| **Needs scoped design** | Wanted capability still needs a concrete UX or technical contract before coding. |
| **Open** | Recommended default exists in the spec; confirm or adjust before implementation. |

## Core Product & Windows Parity Specifications (`docs/features/`)

All product and UX decisions across the core specification suite (`platform/`, `workspace/`, `cards/`, `appearance/`, and `storage/`) are **resolved and incorporated directly into each canonical spec** (see [`docs/features/README.md`](../features/README.md#6-open-questions-status)).

Technical architecture and stack design for portable storage, `.summon.json` import/export, and Windows Direct Edition Phases W1–W3 is **complete** in [`docs/projects/portable-storage-and-json-io-design.md`](../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`) and [`docs/projects/windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md) (`WIN01`–`WIN03`, `THM04`). No product or technical design items remain open for these workstreams; implementation awaits Mike's go-ahead in [`storage-and-unification.md`](storage-and-unification.md) and [`windows-parity.md`](windows-parity.md).

## Personal Cloud Sync & Version History Open Questions (`SYNC-OQ-*`)

All product decisions (`SYNC-OQ-01`–`06`, `08`–`10`) and visual/component UI designs (`SYNC-OQ-07`) across [`docs/features/sync/`](../features/sync/README.md#6-decisions--open-design-items) are **resolved and designed** in:
- [Personal Cloud Sync Technical Design](../projects/personal-cloud-sync-design.md) (`summon.sqlite` WAL `RP01`, AWS TypeScript/CDK backend, Auth0 Universal Login + decoupled RDS Postgres `users`, direct StoreKit 2 + Stripe billing, sync/conflict/history engines, and `EXP-SYNC-*` experiments)
- [Personal Cloud Sync UI & Web Portal Design Blueprint](../projects/personal-cloud-sync-ui-design.md) *(resolves `SYNC-OQ-07` across Settings → Account, Sync badges & Option-B dialog, Merge modals, Version History drawer + `@`-ref diff, Trash, and `account.getsummon.app` / `auth.getsummon.app` in an OpenAI / Anthropic / Exa aesthetic)*

No open product or design blockers remain across the v1.0–v1.5 foundation, Windows parity, or Personal Cloud Sync workstreams. Implementation and verification live in [Personal Cloud Sync Tracker](personal-cloud-sync.md) (`SYN03`–`SYN06`), including subjective human visual sign-off once rendered.

## Composable Expansion & Open-Core Distribution (`OQ-COMP-*`, `OQ-CARD-*`, `OQ-FLOW-*`, `OQ-DIST-*`)

Feature specifications are complete across [`docs/features/composition/`](../features/composition/README.md), expanded [`docs/features/cards/`](../features/cards/README.md), [`docs/features/workspace/`](../features/workspace/README.md), and [`docs/features/distribution/`](../features/distribution/README.md). The following unresolved product decisions and scoped technical-design items remain open before implementation (tracked in [Open-Source & Expansion Tracker](open-source-and-v2-expansion.md)):

| ID | Owning Spec | Topic | Disposition | Recommended Default / Next Step |
| --- | --- | --- | --- | --- |
| `OQ-DIST-01` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Pro SKU structure: recurring Pro subscription only vs. also offering a one-time perpetual `"Local Pro"` unlock (local Pro features without Cloud Sync) | **Decision required** | Confirm preferred SKU lineup with Mike before wiring billing UI and App Store IAP products. |
| `OQ-DIST-03` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Canonical copyright holder string across `LICENSE`, `NOTICE`, `Info.plist`, and `electron-builder.yml` | **Decision required** | Confirm `Copyright © 2026 Macrofold` vs. `Copyright © 2026 Summon Contributors` before `OSS01`. |
| `OQ-CARD-06` | [Action & Macro Cards](../features/cards/action-and-macro-cards.md) | Sandboxed macOS Apple Shortcuts invocation (`shortcuts://` vs. `AppIntents`) | **Needs scoped design** | Verify clean App-Sandbox input passing and return behavior on macOS 14–26 during `EXP04` technical design. |
| `OQ-CARD-08` | [File Drop Shelf Cards](../features/cards/file-drop-shelf-cards.md) | Outward OS file drag overlay-fade timing on AppKit & Windows Electron | **Needs scoped design** | Verify `NSDraggingSession` and Electron `startDrag` completion when fading the overlay mid-drag during `EXP06` technical design. |
| `OQ-CARD-10` | [AI Transform Cards](../features/cards/ai-transform-cards.md) | macOS 26 Apple Foundation Models runtime availability & graceful fallback across macOS 14–15, Intel Macs, and Windows | **Needs scoped design** | Define exact runtime feature detection and fallback provider routing during `EXP07` technical design. |
| `OQ-FLOW-01` | [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md) | Modifier-hold detection (`Option` / `Alt`) to unlock Click-Through pinned windows | **Needs scoped design** | Verify reliable hover/modifier unlock on AppKit (`ignoresMouseEvents`) and Electron (`forward: true`), backed by Menu Bar / Tray menu fallback (`EXP08`). |
| `OQ-FLOW-06` | [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md) | OS `.summon.json` file association double-click import flow | **Needs scoped design** | Register `.summon.json` UTI (`Info.plist`) and Windows file association opening the non-destructive Import Preview Modal (`EXP10`). |
| `OQ-COMP-01` | [Dynamic Variables](../features/composition/dynamic-variables-and-tokens.md) | Existing `{{variable}}` cards resolving cleanly after Pro → Basic downgrade | **Open** | Keep existing cards resolving cleanly (non-destructive downgrade); badge net-new variable authoring as Pro. |
| `OQ-COMP-02` | [Dynamic Variables](../features/composition/dynamic-variables-and-tokens.md) | Soft cap of `50` distinct interactive fields per Fill-In Popover | **Open** | Cap at `50` distinct fields with clear inline error if exceeded. |
| `OQ-COMP-03` | [Composable Outputs](../features/composition/composable-outputs-and-token-metrics.md) | Fast zero-dependency local BPE-calibrated heuristic token estimator (`~` prefix) | **Open** | Use local heuristic (~5–10% accuracy, `< 2 ms`, zero network/bundle bloat). |
| `OQ-COMP-04` | [Composable Outputs](../features/composition/composable-outputs-and-token-metrics.md) | ANSI/TUI line-buffer stripping for `@TerminalCard` output composition | **Open** | Strip ANSI control sequences and trailing blank prompt padding from rendered line buffers. |
| `OQ-CARD-01` | [Checklist Cards](../features/cards/checklist-cards.md) | Soft cap of `200` items per Checklist card (virtualized above `40`) | **Open** | Confirm default soft cap during `EXP02`. |
| `OQ-CARD-02` | [Checklist Cards](../features/cards/checklist-cards.md) | Coalescing rapid on-canvas checkbox toggles in Version History | **Open** | Coalesce rapid toggles under standard revision coalescing window. |
| `OQ-CARD-03` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `2,048 px` max sanitized dimension for Reference Image cards (vs. `1,024 px` card labels) | **Open** | Preserve crispness for dense shortcut maps and architecture diagrams. |
| `OQ-CARD-04` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `"Keep overlay open after swatch copy"` default on Color Palette cards | **Open** | Default **OFF** (matches Snippet copy-and-dismiss); toggleable ON per palette card. |
| `OQ-CARD-05` | [Action & Macro Cards](../features/cards/action-and-macro-cards.md) | Maximum `25` expanded steps per Macro Stack execution | **Open** | Confirm step ceiling alongside hard cycle protection. |
| `OQ-CARD-07` | [Timer Cards](../features/cards/timer-cards.md) | Optional Menu Bar / System Tray active timer countdown indicator | **Open** | Default OFF; add opt-in Settings toggle if requested. |
| `OQ-CARD-09` | [File Drop Shelf Cards](../features/cards/file-drop-shelf-cards.md) | `25 MB` per-file / `100 MB` per-shelf Managed Vault caps | **Open** | Fits `2 GB` Cloud Sync soft quota and `100 MB` `.summon.json` cap. |
| `OQ-CARD-11` | [AI Transform Cards](../features/cards/ai-transform-cards.md) | Abort Auto-Paste if active external app changes during slow AI streaming | **Open** | Strictly abort Auto-Paste and copy to clipboard with non-activating toast. |
| `OQ-FLOW-02` | [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md) | Opt-in `"Hide pinned cards from screen sharing"` privacy toggle | **Open** | Strongly recommended via native window content-protection controls. |
| `OQ-FLOW-03` | [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md) | Clicking empty interior space of a Spatial Zone dismisses overlay | **Open** | Dismiss on empty body click; reserve header strip & 8 edges for Zone manipulation. |
| `OQ-FLOW-04` | [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md) | Overlapping Spatial Zones card drag ownership | **Open** | Top-most Zone (`highest zIndex`) containing card center owns it during Zone drag; no nested Zones. |
| `OQ-FLOW-05` | [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md) | Basic users installing first-run Starter Boards containing Pro preview cards | **Open** | Allow installing any Starter Board (`≤ 12` cards) within Basic limits with subtle Pro preview hints. |
| `OQ-DIST-02` | [Open-Core Tiers](../features/distribution/open-core-tiers-and-entitlements.md) | Local Pro-gate behavior in self-compiled unsigned GitHub dev builds | **Open** | Allow local open-core development/testing freely in unsigned builds; enforce canonical Basic/Pro entitlements in official signed Macrofold builds. |

## Maintenance Rules

- When an item is answered by Mike, update both the owning feature spec table and this register, record consequential product choices in [docs/documentation-changelog.md](../documentation-changelog.md), and move execution into the linked focused tracker.
- Do not invent answers to `Decision required` or `Needs scoped design` items while implementing dependent code.
