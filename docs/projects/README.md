# Active Projects

Projects own concrete technical designs and phased execution plans; their focused trackers under [`docs/maintainers/`](../maintainers/README.md) own individual TODOs, blockers and verification checklists. Open the project you need rather than reading every linked document.

| Project | Plan / Design | Focused Tracker | Scope Summary |
| --- | --- | --- | --- |
| **Unified Local Storage (macOS App Group)** | [unified-storage-app-group-plan.md](unified-storage-app-group-plan.md) | [Storage & Unification](../maintainers/storage-and-unification.md) (`STO01–STO02`) | Unifies `store.json`, backups, single-instance lock and `assets/` across signed `Summon` (Mac App Store) and `SummonDirect`, with unsigned local fallback. Code & automated tests done; live signed verification (`STO02`) open. |
| **Portable Storage & `.summon.json` Import/Export** | [portable-storage-and-json-io-design.md](portable-storage-and-json-io-design.md) | [Storage & Unification](../maintainers/storage-and-unification.md) (`STO03–STO04`) | Separates portable `store.json` from machine-local `local.json` (dirty-flag saves + `~/` Terminal path normalization), adds single-file `.summon.json` export/import + `shared/test-fixtures/`, and upgrades Mac App Store to `files.user-selected.read-write`. Both macOS (57/57 tests) and Windows (21/21 tests) implemented & automated-verified; signed `NSSavePanel` & live cross-OS PC checks open. |
| **Windows Direct Edition Parity (Phases W1–W3)** | [windows-direct-parity-design.md](windows-direct-parity-design.md) | [Windows Parity](../maintainers/windows-parity.md) (`WIN01–WIN03`) · [Appearance](../maintainers/appearance-and-themes.md) (`THM04`) | Electron + TypeScript + React monorepo (`windows/` alongside `Summon/`) with `koffi` Win32 Auto-Paste/UIPI bridge, `node-pty` ConPTY + per-card Shell Selector, `WebContentsView` + OAuth popups, TipTap `@` pills, 142-icon Lucide mapping, and 3 isolated experiments (`EXP-W1-WSL-PROC`, `EXP-W1-XTERM-RENDERER`, `EXP-W2-BLUR`). Phase W1 (`WIN01`) implemented & automated-verified; physical Windows 10/11 hardware gates & Phases W2–W3 open. |

For planned work whose technical design has not started yet (Personal Cloud Sync v1.5, awaiting `SYNC-OQ-07` visual mockups), see the [Maintainer Work Index](../maintainers/README.md) and [Needs Design](../maintainers/needs-design.md).

Finished projects are filed under [Completed Projects](completed/README.md) once all agreed scope and required verification are complete.
