# Implement the agreed outcome

Use this workflow when authorized to change product behavior, maintained code or scripts, or build/entitlements configuration that affects behavior. Questions, research, prioritization, design-only work, prose edits, findings-only review and history reconciliation stay in their own workflows.

## Plan the outcome and evidence

1. **Define done.** Use the request, prior decisions, affected specs in `docs/features/`, active project plans in `docs/projects/` and trackers in `docs/maintainers/`. Identify what must work in `Summon` (Mac App Store, sandboxed) vs. `SummonDirect` (unsandboxed, `#if DIRECT_DISTRIBUTION`), and what checks will verify it. Distinguish agent-verifiable checks from human/account-gated checks (such as Apple Developer signing).
2. **Choose the size of the plan.** A small, well-understood fix needs only a concise plan in the conversation. Use a written plan under `docs/projects/` for substantial uncertainty, cross-layer data/storage contracts, new OS integrations or work spanning multiple sessions. Reuse an existing plan or tracker where available.
3. **Choose the order.** Verify risky platform or build assumptions early (for example, macOS App Sandbox entitlements, SwiftPM build settings, or `NSWindow`/`NSPanel` behavior). Preserve existing user data (`summon.sqlite`, legacy `store.json`, `assets/`, `vault/`), sandbox boundaries and zero-warning compilation throughout. Use reversible judgment for routine choices and resolve consequential questions with Mike before dependent work.
4. **Coordinate parallel work cleanly.** When fanning out independent subtasks, assign clear file ownership and keep one integrator for shared files (`project.yml`, `CanvasStore.swift`, `Models.swift`, generated `Summon.xcodeproj` and docs).

## Implement through existing owners

Trace the changed behavior from its producer through every consumer, including `Summon` (App Store), `SummonDirect`, Windows (`windows/`), and Cloud Sync (`backend/`, `web/`) when applicable—covering UI views, persistence schemas, conflict resolution, revision history/diffing, undo/recovery, and accessibility modes. Whenever changing a portable data field, update macOS, Windows, Backend, and `shared/sync-contract/` in lockstep so no platform silently drops or diverges on sync or restore.

Reuse existing semantic owners (`CanvasStore` / `WorkspaceController`, `SummonSQLiteStore`, `StorageLocationResolver`, `ResolvedTheme`, `AdaptiveSurface`, `ThemeStudioView`). Introduce a shared abstraction when it expresses shared meaning or a real second use.

Apply [Performance core](../skills/summon-performance/SKILL.md) before choosing data structures or rendering paths: protect `< 150 ms` summon responsiveness, off-main-actor serial disk writes, isolated `@Observable` canvas layers and 3,000-card search/switch budgets. Follow [Code comments](code-comments.md) for non-obvious contracts, platform quirks and hidden work.

Whenever Swift files are added/removed or `project.yml` changes, run `xcodegen generate` so `Summon.xcodeproj` stays synchronized.

## Verify and review by impact

Follow [Verification](verification.md#select-checks-for-the-task). Exercise changed behavior through the real path and a meaningful failure/edge case where feasible. Verify both `Summon` (sandboxed) and `SummonDirect` whenever shared code, entitlements, `project.yml` or `#if DIRECT_DISTRIBUTION` branches change. When changes affect the live macOS Direct app that Mike uses daily, reinstall and smoke-test `/Applications/Summon Direct.app` when requested or appropriate for the task.

Inspect the complete affected diff under [Review](../skills/summon-review/SKILL.md). After a fix, review the correction and affected checks.

## Resume and finish

For multi-session work, keep one compact current-progress section in the existing tracker or plan (unfinished scope, decisions, next action and verified evidence). On resumption, start from that section and the current diff.

At coherent checkpoints and before handoff, [reconcile affected specs, trackers, project status and changelog](documentation.md#reconcile-documentation). Record any newly discovered or remaining TODOs in their owning `docs/maintainers/` tracker. Follow [Completion and handoff](../../AGENTS.md#completion-and-handoff--every-task) for the final report.
