# Maintainer Work Index

[Documentation Map](../README.md) · [Active Projects](../projects/README.md) · [Needs Design & Open Decisions](needs-design.md) · [Policies to Revisit](revisitable-policies.md) · [Cross-Cutting TODO](TODO.md) · [Completed 2026 Records](completed/2026/summon-v1-mac-foundation.md)

Use this page to find the owner of any TODO, next step, bug or verification gate. Focused trackers own task status and acceptance; [`docs/features/`](../features/README.md) owns desired product behavior; [`docs/projects/`](../projects/README.md) owns active technical plans. A feature spec or completed design does not establish implemented or verified behavior.

## Focused Subsystem Trackers

| Workstream | Focused Tracker | Active Focus & Key Open Gates |
| --- | --- | --- |
| **Storage, Unification & Import/Export** | [storage-and-unification.md](storage-and-unification.md) (`STO01–STO04`) | `STO01` unified App Group code and **macOS + Windows `STO03`/`STO04`** (`local.json` split, `~/` normalization, `.summon.json` export/import, `shared/test-fixtures/` verified on both Swift 57/57 & TS 21/21) done; **`STO02` live signed verification** (needs `TEAM_ID`) and signed/live cross-OS manual checks open. |
| **Mac App Store Release & Submission** | [app-store-release.md](app-store-release.md) (`REL01–REL04`) | `REL01` automated pre-flight & `REL04` submission-doc reconciliation done; **`REL02` Apple Developer signing/upload + hosted privacy policy** and **`REL03` human macOS interactive checks** open. |
| **Appearance, Blur & Theme Studio** | [appearance-and-themes.md](appearance-and-themes.md) (`THM01–THM04`) | `THM01` Theme Studio / optical blur / hover glow & `THM02` hardcoded-green accent removal done; `THM03` macOS visual polish check open; `THM04` Windows Phase W2 parity designed (incl. `EXP-W2-BLUR`), depends on `WIN01` hardware verification. |
| **Windows Direct Edition Parity** | [windows-parity.md](windows-parity.md) (`WIN01–WIN03`) | **Phase W1 (`WIN01`) & `SYN06` sync/SQLite modules implemented & automated-verified** in `windows/` (`tsc`, `29/29` Vitest tests across 5 files, production Vite + Electron build); physical Windows 10/11 hardware gates, isolated hardware experiments (`EXP-W1-WSL-PROC`, `EXP-W1-XTERM-RENDERER`), Playwright E2E, `WIN02`, and `WorkspaceController` SQLite cutover (`WIN03`/`SYN06`) remain open. |
| **Personal Cloud Sync & Version History (v1.5)** | [personal-cloud-sync.md](personal-cloud-sync.md) (`SYN01–SYN06`) | **`SYN03` complete (`EXP-SYNC-SQLITE-PERF` & `EXP-SYNC-DIFF-SCALE` passed in Release `-O`); `SYN04`–`SYN06` core code & automated suites passing** (`64/64` macOS XCTests, `21/21` backend Vitest + CDK synth, `web/` build, `29/29` Windows Vitest). AWS/Auth0/Stripe/ASC live setup (`EXP-SYNC-AUTH0-LINKING`), signed cross-app/live-sync checks, and Windows `WorkspaceController` SQLite cutover remain open. |
| **Cross-Cutting & Misc TODOs** | [TODO.md](TODO.md) (`GEN01+`) | Small cross-cutting items (such as optional XCUITest automation or repo hygiene) that do not fit one focused tracker above. |
