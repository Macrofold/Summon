# Maintainer Work Index

[Documentation Map](../README.md) · [Active Projects](../projects/README.md) · [Needs Design & Open Decisions](needs-design.md) · [Policies to Revisit](revisitable-policies.md) · [Cross-Cutting TODO](TODO.md) · [Completed 2026 Records](completed/2026/summon-v1-mac-foundation.md)

Use this page to find the owner of any TODO, next step, bug or verification gate. Focused trackers own task status and acceptance; [`docs/features/`](../features/README.md) owns desired product behavior; [`docs/projects/`](../projects/README.md) owns active technical plans. A feature spec or completed design does not establish implemented or verified behavior.

## Focused Subsystem Trackers

| Workstream | Focused Tracker | Active Focus & Key Open Gates |
| --- | --- | --- |
| **Storage, Unification & Import/Export** | [storage-and-unification.md](storage-and-unification.md) (`STO01–STO04`) | `STO01` unified App Group code and **macOS + Windows `STO03`/`STO04`** (`local.json` split, `~/` normalization, `.summon.json` export/import, `shared/test-fixtures/` verified on both Swift 57/57 & TS 21/21) done; **`STO02` live signed verification** (needs `TEAM_ID`) and signed/live cross-OS manual checks open. |
| **Mac App Store Release & Submission** | [app-store-release.md](app-store-release.md) (`REL01–REL04`) | `REL01` automated pre-flight & `REL04` submission-doc reconciliation done; **`REL02` Apple Developer signing/upload + hosted privacy policy** and **`REL03` human macOS interactive checks** open. |
| **Appearance, Blur & Theme Studio** | [appearance-and-themes.md](appearance-and-themes.md) (`THM01–THM04`) | `THM01` Theme Studio / optical blur / hover glow & `THM02` hardcoded-green accent removal done; `THM03` macOS visual polish check open; `THM04` Windows Phase W2 parity designed (incl. `EXP-W2-BLUR`), depends on `WIN01` hardware verification. |
| **Windows Direct Edition Parity** | [windows-parity.md](windows-parity.md) (`WIN01–WIN03`) | **Phase W1 (`WIN01`) implemented & automated-verified** in `windows/` (`tsc`, 21/21 Vitest unit/fixture/3,000-card benchmark tests, production Vite + Electron build); physical Windows 10/11 hardware gates, isolated hardware experiments (`EXP-W1-WSL-PROC`, `EXP-W1-XTERM-RENDERER`), Playwright E2E, and Phases W2–W3 remain open. |
| **Personal Cloud Sync & Version History (v1.5)** | [personal-cloud-sync.md](personal-cloud-sync.md) (`SYN01–SYN06`) | Product specs, UI blueprint (`SYNC-OQ-07`), and full-stack technical design (`summon.sqlite` WAL, AWS TypeScript/CDK, Auth0 Universal Login, StoreKit 2 + Stripe) complete; implementation (`SYN03–SYN06`) not started. |
| **Cross-Cutting & Misc TODOs** | [TODO.md](TODO.md) (`GEN01+`) | Small cross-cutting items (such as optional XCUITest automation or repo hygiene) that do not fit one focused tracker above. |
