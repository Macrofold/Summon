# Code comments

Help the next agent or developer choose, use and change code correctly with the least total reading. Optimize useful information, not comment density or character count. Use plain, precise language and established Summon terms; cryptic shorthand increases interpretation cost. A short behavior summary is valuable when reconstructing it requires substantial code traversal.

## What deserves a comment

Document a callable boundary when its signature and nearby context leave a consequential use or change decision unclear. This includes private/shared helpers, not just `public` APIs. Select only the relevant facts below; they are not mandatory sections for every function.

- **Contract:** purpose, meaningful input/result semantics, units (`pt`, `ms`, normalized `0...1`), ordering and scope. Explain ambiguous `Bool`, `nil`, empty, fallback and stale outcomes. Distinguish what the function does from what its caller must do (for example, resolving a storage URL is not acquiring the single-instance lock; snapshotting state is not synchronously flushing to disk).
- **Effects and failure:** significant mutation, disk I/O, `NSFileCoordinator` / `flock` locking, PTY/process spawning, clipboard mutation, `CATransaction` flushes and partial completion; rollback, retry/idempotency, timeout and cancellation behavior when callers depend on them. State what remains changed or retained after failure rather than implying an error means nothing happened.
- **Cost and reuse:** hidden disk reads/writes, full-profile scans, JSON encoding/decoding, image decoding, blocking waits, locks and SwiftUI view-invalidation fan-out. Name the scaling input or repetition (such as “scans all cards in the active profile on cold search cache build”), not just “expensive.” Explain when cached/prepared results stay valid, what invalidates them and who releases retained resources (such as file descriptors, PTY handles or `WKWebView` sessions).
- **Platform, sandbox and edition constraints:** explain `#if DIRECT_DISTRIBUTION` boundaries, App Sandbox restrictions, macOS version guards (`#available(macOS 26.0, *)`), Reduce Transparency / Reduce Motion fallbacks and Swift 6 actor-isolation invariants whenever changing them could silently break Mac App Store compliance, focus restoration or concurrency safety.

Before reusing a helper, check whether an earlier stage already prepared the result within the required lifetime and actor isolation. Do not infer zero cost or thread safety solely from a short function name or `async`.

## Put information where the decision happens

| Place | Content |
| --- | --- |
| File/type `///` | Non-obvious responsibility, single-owner authority, lifecycle invariants and edition/sandbox scope needed to navigate the type. |
| Method/property `///` | Caller-facing contract, side effects, fallback outcomes, cost and reuse facts needed before calling the symbol. |
| Local `//` | Non-obvious constraint or tradeoff behind an ordering, AppKit/CoreAnimation quirk, entitlement rule, arithmetic or seemingly redundant step. |
| Canonical doc (`docs/features/` or `docs/projects/`) | Cross-system behavior, full UX spec or project plan; link it rather than copying it into every caller. |

Keep the critical fact near the decision even when a deeper explanation exists elsewhere. Do not replace a necessary local fact with only “see docs.”

For non-obvious requirements, tradeoffs or macOS AppKit/SwiftTerm/WebKit workarounds, state the condition, reason and consequence of changing them. “Do not remove,” “intentional” and “for performance” are insufficient by themselves. Preserve real bug-prevention rationale (such as why `OpticalBackdropBlurNSView` skips `CABackdropLayer` when Reduce Transparency is on, or why `SwiftTerm` avoids `resetFont()`) without copying a debugging diary. Explain why the tempting alternative fails. Do not invent historical intent; a verified present constraint is enough.

Describe current behavior precisely, separating caller guarantees from implementation details that may change. Keep proposals and unfinished work in `docs/maintainers/`, with a local pointer only when it helps avoid misuse.

## References and Swift conventions

Use exact Swift symbols and canonical repository paths/headings. Avoid bare “see above,” fragile line-number references and lists of every caller.

Avoid restating Swift types, obvious control flow, self-evident getters, exhaustive parameter lists, decorative banners or agent-specific commands. Do not enforce a comment quota or blanket doc-comment gate. Prefer expressive names, strong types (`enum`, `Sendable`, `@MainActor`) and narrow APIs when an authorized code change can enforce a constraint; prose explains what the type system cannot enforce.

## Keep comments true as code changes

When behavior, effects, cost, ownership or a documented assumption changes, inspect affected callers, callees and canonical contracts until the impact is understood. Update affected comments and links in the same change.

Review removed comments as carefully as added ones. Preserve relevant constraints and bug-prevention rationale with their semantic owner; correct or remove stale, redundant or obvious wording without losing unique information needed for safe use or change. Check the final wording against the actual implementation, including failure paths and words such as “only,” “never,” “before” and “unchanged.”

If code, comments and accepted specs disagree, establish the intended contract before reconciling them. Do not rewrite a comment to excuse a defect or preserve a stale restriction by default.
