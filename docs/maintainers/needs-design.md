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

Technical architecture and stack design for portable storage, `.summon.json` import/export, and Windows Direct Edition Phases W1–W3 is **complete** in [`docs/projects/portable-storage-and-json-io-design.md`](../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`) and [`docs/projects/windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md) (`WIN01`–`WIN03`, `THM04`). No product or technical design items remain open for these workstreams; implementation status and remaining verification are owned by [`storage-and-unification.md`](storage-and-unification.md) and [`windows-parity.md`](windows-parity.md).

## Personal Cloud Sync & Version History Open Questions (`SYNC-OQ-*`)

All product decisions (`SYNC-OQ-01`–`06`, `08`–`10`) and visual/component UI designs (`SYNC-OQ-07`) across [`docs/features/sync/`](../features/sync/README.md#6-decisions--open-design-items) are **resolved and designed** in:
- [Personal Cloud Sync Technical Design](../projects/personal-cloud-sync-design.md) (`summon.sqlite` WAL `RP01`, AWS TypeScript/CDK backend, Auth0 Universal Login + decoupled RDS Postgres `users`, direct StoreKit 2 + Stripe billing, sync/conflict/history engines, and `EXP-SYNC-*` experiments)
- [Personal Cloud Sync UI & Web Portal Design Blueprint](../projects/personal-cloud-sync-ui-design.md) *(resolves `SYNC-OQ-07` across Settings → Account, Sync badges & Option-B dialog, Merge modals, Version History drawer + `@`-ref diff, Trash, and `account.getsummon.app` / `auth.getsummon.app` in an OpenAI / Anthropic / Exa aesthetic)*

No open product or design blockers remain for the contracted Personal Cloud Sync work. Implementation and verification live in [Personal Cloud Sync Tracker](personal-cloud-sync.md) (`SYN03`–`SYN06`), including subjective human visual sign-off once rendered. The separate visual-language exploration below does not reopen those contracts.

## Visual Language and Marketing Direction (`OQ-VIS-01`)

| ID | Disposition | Decision and evidence | Owner |
| --- | --- | --- | --- |
| `OQ-VIS-01` | Decision required before adopting a shared brand and component system | Select the shared Summon visual direction and initial marketing audience using the [ten implemented marketing websites](../../archive/research/design/marketing-sites/index.html), their [comparison guide](../../archive/research/design/marketing-sites/README.md), and the [six researched directions](../../archive/research/design/04-design-directions.md). Mike authorized implementing these alternatives; a final brand, native theme replacement, pricing, and public installer release remain unselected. | [Appearance & Themes — THM05](appearance-and-themes.md#thm05--design-language-and-marketing-research) |

## Maintenance Rules

- When an item is answered by Mike, update both the owning feature spec table and this register, record consequential product choices in [docs/documentation-changelog.md](../documentation-changelog.md), and move execution into the linked focused tracker.
- Do not invent answers to `Decision required` or `Needs scoped design` items while implementing dependent code.

