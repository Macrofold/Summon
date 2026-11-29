# Documentation ownership and reconciliation

For an explicitly requested exhaustive documentation, project and backlog reconciliation, use [Full Documentation Review](../skills/full-documentation-review/SKILL.md). Routine maintenance does not activate that workflow.

Give each substantive concept one canonical owner. Reuse an existing owner before creating a file; local reminders summarize and link rather than copying contracts or tasks. For creating, splitting, filing or reconciling records, read the relevant section of the [documentation system](../../docs/documentation-system.md#homes-and-filing-units). A small edit to an established owner needs no full handbook read. [Navigation](../../docs/README.md) locates current behavior, projects, TODOs, research and decision history; indexes are not required reading lists.

New or substantially changed feature/design documents follow [Feature documentation](../../docs/feature-documentation.md).

## Keep maintainer work and TODOs synchronized

Before code or design changes, discover relevant work through the [maintainer index](../../docs/maintainers/README.md) and focused trackers. Read affected feature specs, open decisions, dependencies and exit criteria; cite their paths/IDs in the handoff. Tasks, TODOs, blockers and acceptance have one focused owner under `docs/maintainers/<topic>.md`; use [TODO](../../docs/maintainers/TODO.md) only when no focused tracker fits.

**Always record remaining TODOs, follow-up verification steps and human/account-gated checks in the owning tracker**—never leave them only in chat messages.

For edit-authorized work, reconcile affected entries at coherent delivery checkpoints and before handoff in both directions: unfinished accepted requirements and concrete gaps needing follow-through have tracked coverage, and tracked work still accurately describes what remains. Include direct dependents when prerequisites change. This is an affected-scope check, not a whole-backlog audit. Findings-only reviews report discrepancies without editing.

If reconciliation finds no gaps or stale records, leave accurate entries unchanged; an empty remaining-work list is valid.

- **Missing work:** reuse or extend a matching entry; create one only for work needing durable follow-through. State the outcome, dependencies and completion criteria. Before a design handoff, reconcile proposed implementation and verification entries; label unapproved scope as proposed.
- **Satisfied criteria:** check only the satisfied scope and link/cite evidence. Separate delivered agent-verified work from remaining implementation or human/account-gated checks; do not close an unfinished parent.
- **Still-relevant deferred or blocked work:** keep it open with the actual reason and condition for resuming (for example, waiting on an Apple Developer `TEAM_ID`). Accurate entries need no rewrite.
- **Duplicate, superseded or no-longer-applicable work:** remove it from active work with a supported reason and replacement link where applicable; preserve unique requirements and repair dependencies. Record its actual disposition, not a false completion.
- **Regression:** reopen the affected scope and identify what invalidated completion; preserve the earlier evidence's original scope.

A task entry grants no execution authority. Routine edits and speculative ideas need no new task (long-term product ideas stay in [PRODUCT_IDEAS.md](../../PRODUCT_IDEAS.md)); significant actionable out-of-scope findings belong once in their owner. Keep IDs stable (e.g., `STO01`, `THM02`, `REL03`) and file closed standalone entries under `docs/maintainers/completed/<year>/`.

For multi-session development assignments, retain one compact current-progress section in the existing tracker or project plan: unfinished scope, consequential decisions, next action and verification status. Replace stale content; do not create a parallel progress diary.

Accepted policies expected to change later use [Policies to revisit](../../docs/maintainers/revisitable-policies.md): the current policy remains in its canonical owner; the register records why, when and by whom reconsideration is needed. A trigger grants no permission to relax a policy automatically.

## Project status and completion

Project plans, feature specifications in `docs/projects/` and technical designs have a compact status table immediately after the title. Supporting evidence and navigation indexes need not duplicate live status.

```markdown
| Status      | Current progress                                                                           | Last updated |
| ----------- | ------------------------------------------------------------------------------------------ | ------------ |
| In progress | Implementation and automated tests are complete; live signed App Group checks remain open. | YYYY-MM-DD   |
```

Use `Not started`, `In progress`, `Blocked` or `Completed`. The progress cell is one plain-language sentence, not a task inventory. Update status and dates when substantive content, progress, decisions or acceptance changes. Related documents must agree with the owning tracker.

Task completion applies to the outcome named by that task. Close a design-only entry when its requested documents, required decisions and review are complete, linking the design and remaining implementation entries. Required unanswered design questions keep it open. Design completion does not authorize implementation or satisfy delivery checks.

Mark a project `Completed` only when agreed scope, integration, documentation, review fixes and required evidence are complete. In the completion change, follow [contract promotion and completed filing](../../docs/documentation-system.md#current-contracts-and-completed-projects): retain discoverable current contracts in `docs/features/`, file completed project material under `docs/projects/completed/<year>/`, and repair incoming/internal references together. Intermediate checkpoints do not move files; unfinished human/signed verification keeps a project active.

## Project approval and current truth

Use [root authorization](../../AGENTS.md#task-scope-and-authorization) and [design transition](../skills/summon-design/SKILL.md#approval-to-implementation). Before implementation, reconcile missing or conflicting requirements and tracker coverage. Reconcile affected owners at coherent delivery checkpoints and before handoff; update consequential decisions or blockers when they change.

Current contracts distinguish implemented behavior, accepted-but-undelivered targets and draft proposals. Project documents own scope and engineering execution plans, linking persistent feature specs rather than competing with them. Explain consequential tradeoffs beside the final contract; use Git for editing history.

## Lightweight decision history

Record consequential accepted product/architecture decisions and major delivered milestones in the same change using the [weekly decision history](../../docs/documentation-changelog.md) (`docs/changelog/<year>/<monday-date>.md`). One coherent entry states what changed, why, material tradeoffs, consequences and links to current owners/work IDs. Distinguish accepted targets, delivered code and remaining verification. Skip typos, routine status edits and minor fixes; no entry per editing pass. Current rationale stays beside its contract; history is neither a specification nor another task list. Dates reflect actual decisions; never invent unknown historical dates.

## Reconcile documentation

Code and verification establish current behavior; accepted specs establish targets. Explain changed assumptions and reconcile owners without weakening a specification to excuse a defect or treating a proposal as accepted. Unresolved material choices stay in their focused owner and [Needs design](../../docs/maintainers/needs-design.md).

At coherent checkpoints and before handoff, reconcile affected feature specs, release checklists (such as [APP_STORE_SUBMISSION.md](../../APP_STORE_SUBMISSION.md) and `AppStore/Metadata/`), task dispositions, project status and navigation together. Replace stale descriptions of current behavior rather than appending contradictory corrections. Review this against the actual task and diff, not merely the files already touched; missing documentation updates are part of the change. Read-only requests report gaps instead.

For conversation capture, extract agreed decisions, requirements, constraints, evidence limits, TODOs and open questions into their existing owners without copying the chat transcript or a chain of revisions.

Review the affected diff for lost meaning, duplicate owners, stale status, stale test counts/entitlement claims and broken relative links. Search inbound references (including code comments) before moving or removing paths, headings or IDs, and repair them in the same change.
