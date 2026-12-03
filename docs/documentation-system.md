# Documentation ownership, navigation and lifecycle

Read only the section relevant to creating, splitting, filing or reconciling documents. Known owners can be opened directly; [navigation](README.md) is a discovery aid. [Documentation ownership](../.agents/rules/documentation.md) owns preservation and update obligations.

## Homes and filing units

These conventions govern new and maintained documents. Existing useful contracts keep their established paths and stay indexed. Create folders and indexes only when they have real content—never an empty scaffold.

| Kind | Home and filing unit |
| --- | --- |
| Current feature behavior | [`docs/features/README.md`](features/README.md) indexes authoritative behavior specs grouped by area (`platform/`, `workspace/`, `cards/`, `appearance/`, `storage/`, `sync/`). Edit current truth in place; distinguish implemented behavior from accepted targets and draft proposals. |
| MVP & phased product roadmap | [`docs/roadmap/README.md`](roadmap/README.md) → [`docs/roadmap/mvp.md`](roadmap/mvp.md) defines agreed MVP scope, wave sequencing, pricing/architecture guardrails, and post-MVP deferrals without duplicating feature contracts. |
| Active project & technical plans | [`docs/projects/README.md`](projects/README.md) indexes active technical designs and implementation plans (`docs/projects/<project>-plan.md` or `<project>-tech-design.md`). Include the standard compact status table right below the title. |
| Completed / withdrawn projects | [`docs/projects/completed/README.md`](projects/completed/README.md) → `docs/projects/completed/<year>/` for genuinely finished projects; `docs/projects/archive/<year>/` for cancelled/superseded proposals. Move once at actual completion with links repaired. |
| TODOs, blockers & acceptance | Focused trackers under [`docs/maintainers/`](maintainers/README.md) (`storage-and-unification.md`, `appearance-and-themes.md`, `app-store-release.md`, `windows-parity.md`, `personal-cloud-sync.md`). Use [`docs/maintainers/TODO.md`](maintainers/TODO.md) only when no focused tracker fits. File closed standalone task bodies under `docs/maintainers/completed/<year>/`, retaining IDs and distinguishing completed work from retired work. |
| Open questions & design readiness | [`docs/maintainers/needs-design.md`](maintainers/needs-design.md) rolls up unresolved product/design questions (`OQ-*`, `SYNC-OQ-*`) and design dispositions linked to their canonical specs. |
| Accepted policies to revisit | [`docs/maintainers/revisitable-policies.md`](maintainers/revisitable-policies.md) tracks intentional v1 architectural/product policies with explicit review triggers and decision authority (`RP01+`). |
| Research & standards | [`docs/research/README.md`](research/README.md) holds external best-practice research, compliance analyses, hosting trade-offs and vendor evaluations. Promote accepted decisions to their feature/project owner. |
| Decision history (changelog) | [`docs/documentation-changelog.md`](documentation-changelog.md) → `docs/changelog/<year>/<monday-date>.md`: one Monday-starting week file with meaningful product/architecture decisions and delivered milestones; no empty weeks. |
| Release & vision root docs | [`APP_STORE_SUBMISSION.md`](../APP_STORE_SUBMISSION.md) (Mac App Store checklist), [`PRODUCT_IDEAS.md`](../PRODUCT_IDEAS.md) (long-term vision & roadmap), [`README.md`](../README.md) (repo overview & benchmarks). |
| Scratch & raw logs | Task-owned scratch outside Git. Promote accepted decisions, TODOs and verification results before cleanup. |

## Current contracts and completed projects

Filing a completed project must never hide the only description of a supported feature. When a project completes (all agreed scope, integration, documentation, review fixes and required evidence—including any required human/signed verification—are done):

1. Ensure the current behavior contract lives cleanly in `docs/features/` (reconciling any missing requirements in place rather than leaving them only in a project plan).
2. Move the project execution plan and completion record into `docs/projects/completed/<year>/` and file its completed standalone task record under `docs/maintainers/completed/<year>/`.
3. Update `docs/projects/README.md`, `docs/projects/completed/README.md`, `docs/maintainers/README.md` and all incoming relative links in the same change.

Intermediate checkpoints do not move project files: if code and automated tests are complete but live signed verification remains open, keep the project active in `docs/projects/` with status `In progress`.

## Growth rules

- **Current documents replace; historical records accumulate in bounded files.** Rewrite stale current-behavior descriptions in place rather than appending contradictory addenda.
- **Keep active trackers focused on open work.** At coherent delivery checkpoints, file closed standalone task bodies under `docs/maintainers/completed/<year>/` while keeping concise checked items inside an open parent only when needed to show what remains.
- **Indexes are navigation, not required reading lists.** List owners with concise one-line descriptions; do not duplicate full task tables, status tables or contract prose across indexes.
- **Update owners together.** Whenever adding, moving, renaming or completing a document, update the nearest index and search incoming references (including code comments and `.agents/` files) in the same change.
