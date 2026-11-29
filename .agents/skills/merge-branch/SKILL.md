---
name: merge-branch
description: >-
  Squash-merge the newest local or origin source branch into a destination, summarize its actual
  net changes and provenance, report conflicts, and push to origin when explicitly requested.
---

# Squash-merge a branch and push

Usage: `merge-branch <source>` or `merge-branch <source> into <destination>`. An explicit invocation authorizes the selected integration and normal destination push. Reading/editing this skill or an ordinary discussion does not authorize publication.

Follow [Rebase](../summon-rebase/SKILL.md) for history protection and the mandatory conflict stop, and [Verification](../../rules/verification.md#select-checks-for-the-task) for proportional reconciliation checks.

## 1. Select the source

Inspect current branch/worktrees, pending Git operations, working-tree edits and `origin` URL. Check both `refs/heads/<source>` and `origin/<source>` (fetch the exact remote branch first; network failure is a blocker, not proof of absence).

Compare full tip hashes by ancestry:
- Only one exists: use it. Neither exists: report missing branch.
- Equal hashes: same tip.
- Local is an ancestor of origin: use origin.
- Origin is an ancestor of local: use local.
- Neither is an ancestor: report both hashes and unique commits, then ask Mike which to use.

Freeze the chosen full hash for both merge and provenance; never include uncommitted source-worktree edits.

## 2. Prepare the destination

Use the explicit destination when supplied, otherwise query `origin` for its verified default branch. Require a clean destination with no unfinished merge/rebase/cherry-pick/revert. Fast-forward a behind local destination; retain an ahead destination; stop for Mike if local and origin diverged. Never reset/rebase shared history or force-push. Report exact source/destination refs and hashes before merging. Inspect earlier unpublished destination commits before pushing.

## 3. Integrate and resolve

Record the destination's pre-merge commit, then run `git merge --squash <frozen-source-hash>`. Resolve certain conflicts from both sides' intent and current specs; regenerate `Summon.xcodeproj` via `xcodegen generate` instead of hand-merging `.pbxproj`. If any conflict is uncertain, stop immediately under the mandatory conflict stop.

Review the staged diff against the recorded destination, reconcile affected docs/trackers, and run proportional checks for the integrated changes. If there are no net changes, create no empty commit.

## 4. Commit and push

Format the squash commit message cleanly:
- Concise one-line subject; blank line; 1–10 bullets summarizing the actual net integration changes (largest impact first).
- Include `Completed-tasks: <completed tracker IDs, or None>` and `Work-context: <relevant doc/tracker paths>` before provenance.
- Blank line, then `Squashed-from: <source-branch-name> at <full-frozen-tip-commit-hash>`.

Verify one new commit above the recorded destination, then push with `git push origin <summary-commit>:refs/heads/<destination>`. Confirm origin contains the commit and report source/destination hashes, conflicts (or none), checks run, push result and final status.
