---
name: summon-rebase
description: >-
  Select and refresh the correct development base, reconcile branch history safely, and stop
  immediately for any uncertain rebase or merge resolution.
---

# Reconcile before continuing

Use this workflow at initial implementation startup on a shared branch and before every requested rebase or merge. Compaction, resuming the same task or reviewing the same branch does not require another rebase.

## Select the target

Inspect branch/worktree status, remotes, tracking upstream, PR metadata and uncommitted work. Select the base in this order:

1. The task's explicitly specified base branch/ref and repository.
2. The current branch's PR target in its base repository (for a stacked PR, its parent branch).
3. The intended remote's verified default branch.

Report the selected repository/remote, exact ref and resolved commit, plus why that precedence applies. For a local-only ref with no remote, state so plainly. Report every worktree/branch creation, switch or rename immediately and in the final handoff (`previous → new`, absolute paths, detached commit if applicable).

## Refresh and reconcile safely

Refresh the selected remote/ref and verify its resolved commit before rebasing or merging. Preserve unrelated edits and other contributors' commits. Account for staged, unstaged and untracked work before any operation that could affect it; never auto-stash, silently reset or rewrite a shared branch without authorization. Never switch or mutate another active worktree.

## Conflict resolution

Resolve conflicts from both sides' intent and current authoritative contracts—never blanket ours/theirs. Inspect neighboring non-conflicting edits for semantic overlap (especially `project.yml`, entitlements, `CanvasStore`, `Models.swift`, persistence migrations and tracker IDs). Regenerate `Summon.xcodeproj` via `xcodegen generate` rather than hand-merging `.pbxproj` conflicts.

**Mandatory conflict stop:** If any resolution is not 100% certain or requires Mike's input, stop all work immediately and preserve the conflicted state. Explain each conflict in plain language: affected paths, what each side intends, consequences of each option, and your proposed resolution with rationale. Do not continue independent work or implementation while awaiting input.

Never force-push a shared branch without explicit authorization; an authorized rewrite uses `--force-with-lease`.

## Review and verify reconciliation

Compare the pre/post-rebase diff (`git range-diff` when rebasing) and inspect conflict resolutions and overlapping upstream edits. Run proportional checks under [Verification](../../rules/verification.md#select-checks-for-the-task) (at minimum regenerating `Summon.xcodeproj` if `project.yml` or file lists changed, plus affected tests/builds). Reconcile any newly stale docs or trackers, report reconciled refs and resolutions, then stop at the agreed boundary.
