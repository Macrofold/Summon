---
name: summon-review
description: >-
  Review Summon changes for correctness, App Store sandbox isolation, Swift 6 concurrency,
  storage durability, performance, UX/accessibility and documentation accuracy; explicit
  findings-only/read-only requests prohibit edits.
---

# Review the complete change

## Required review

Before completion, inspect the complete affected diff and relevant contracts/callers for correctness, lifecycle/ownership, App Store vs. Direct isolation, unnecessary work, simplification and documentation accuracy. Fix in-scope issues unless the task is read-only. After a correction, review its diff and affected checks. Scale routine checks to [Low-risk changes](../../../AGENTS.md#low-risk-changes); use the full review below for substantial changes or an explicit review request.

Check [documentation reconciliation](../../rules/documentation.md#reconcile-documentation) against the actual change, including missing or stale TODO entries, project status, release checklists (`APP_STORE_SUBMISSION.md`, `AppStore/Metadata/`), completion evidence and relative links. Findings-only reviews report gaps without editing.

## Substantial or requested reviews

A request to review code includes in-scope fixes, documentation updates and verification of affected behavior unless Mike asks for findings-only or read-only review.

Review the complete scope from multiple angles:

1. **Correctness, schema lockstep & real user data safety:** Trace state mutations through `CanvasStore` / `WorkspaceController` → `SummonSQLiteStore` / `ImageAssetStore`. Check atomic writes, `NSFileCoordinator`, `SingleInstanceLock`, backup recovery, unknown-field round-trips, cross-platform schema lockstep (`Summon/`, `windows/`, `backend/`, `shared/sync-contract/`), and full cleanup of ephemeral UI/z-order state when entities are deleted or reset.
2. **Security, fail-closed boundaries & dual-edition isolation:** Confirm zero private APIs, Accessibility/`CGEvent` symbols, PTY spawning, or CLI execution leak into `Summon` (`com.summon.app`). Verify `#if DIRECT_DISTRIBUTION` guards, `project.yml`, entitlements (`SUMMON_ENTITLEMENTS_FILE`), and fail-closed validation at trust boundaries (auth timestamps/UUIDs, KMS/encryption fallbacks, `http`/`https` redirect allowlists, pixel-bomb decoders, and Main-process Electron IPC byte-limit checks).
3. **Concurrency, process & resource lifecycle:** Check `@MainActor` isolation, `Sendable` closures, KVO/event-monitor/delegate cleanup, concurrent subprocess pipe draining with bounded timeouts and process-group teardown (`setpgid`/group kill), PTY file-descriptor cleanup, `WKWebView`/`WebContentsView` visibility/retention, and zero compiler warnings.
4. **Performance & responsiveness:** Apply [Performance core](../summon-performance/SKILL.md). Check for main-thread disk I/O, unnecessary `@Observable` redraw fan-out across 150+ visible cards, cold/warm 3,000-card search regressions, blur/layer allocation storms and summon-open flashes.
5. **UX, themes & accessibility:** Apply [UI/UX rules](../../rules/ui-ux.md). Verify shared Settings & HUD Popover parity, Light/Dark modes, WCAG AA contrast, Reduce Transparency/Motion, focus restoration, Escape layering and zero hardcoded accent leaks.
6. **Code clarity & comments:** Apply [Code comments](../../rules/code-comments.md). Check for dead code, duplicated owners, stale comments or silent constraint loss.

Distinguish confirmed defects, plausible risks and optional improvements. Fix in-scope defects and re-verify. Record significant actionable out-of-scope findings once in their owning `docs/maintainers/` tracker (or report location, impact and proposed owner in a read-only review). “No actionable findings” is a valid outcome when supported by inspection.
