---
name: full-documentation-review
description: >-
  Reconcile an explicitly requested exhaustive documentation, project and maintainer backlog
  review against current code, accepted intent and evidence. Not routine documentation maintenance.
---

# Full Documentation Review

Use this workflow only for an explicitly requested exhaustive documentation and backlog review. Its breadth does not authorize implementing planned features, weakening acceptance criteria or treating draft proposals as approved.

Start with [AGENTS.md](../../../AGENTS.md) and [Documentation](../../rules/documentation.md).

## 1. Establish an auditable scope

Record the exact branch/commit and local working-tree state being reviewed. Inventory every relevant document across the repository—not just `docs/README.md`: root docs (`README.md`, `PRODUCT_IDEAS.md`, `APP_STORE_SUBMISSION.md`), `AppStore/Metadata/`, `docs/features/`, `docs/projects/`, `docs/maintainers/`, `docs/research/`, `docs/changelog/`, `AGENTS.md` and `.agents/`. Read each in-scope document completely before marking it reconciled.

## 2. Resolve intent against code and evidence

For every claim or tracker item, distinguish:
- **Implemented behavior:** established by actual Swift code, scripts, entitlements and observed verification results.
- **Accepted target behavior:** established by canonical specs in `docs/features/` and approved plans in `docs/projects/`.
- **Draft proposals & open questions:** clearly labeled drafts (such as `docs/features/sync/`), `OQ-*` / `SYNC-OQ-*` items and `PRODUCT_IDEAS.md`.

Never weaken a specification to excuse a code defect, and never mark an unverified or human-gated item complete.

## 3. Reconcile trackers, specs, release docs and links together

- Reconcile every open tracker item under `docs/maintainers/`: complete satisfied criteria with evidence, split delivered work from remaining human/signed checks, keep blocked work honestly blocked with reasons, retire duplicate/obsolete work with disposition notes and keep IDs stable.
- Reverse-check: ensure every accepted unimplemented requirement, open release gate and concrete bug has an owner in `docs/maintainers/` (using `TODO.md` only when no focused tracker fits).
- Check `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/review_notes.txt` and `README.md` against actual `Summon.entitlements`, `SummonDirect.entitlements`, `project.yml`, test counts and benchmark numbers.
- Check all relative Markdown links and heading anchors across updated docs.
- Record consequential decisions or major reconciliations in [docs/documentation-changelog.md](../../../docs/documentation-changelog.md) (current week's file).

## 4. Finish with honest reporting

Report reviewed revision/scope, concrete updates, reconciled contradictions, remaining open work and any verification limits using [Reporting work](../../../AGENTS.md#reporting-work). “No changes needed” is valid when docs are already accurate.
