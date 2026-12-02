# Research & Recommendations Index

This folder holds external best-practice research, compliance audits, platform/tooling evaluations, and cloud hosting recommendations that inform Summon's feature specifications and future technical design docs.

| Document | Scope | Referenced By |
| --- | --- | --- |
| [sync-auth-and-aws-hosting.md](sync-auth-and-aws-hosting.md) | Email/Password auth best practices (NIST SP 800-63B, OWASP), Google Sign-In & Sign in with Apple on native macOS (RFC 8252, `ASWebAuthenticationSession`, PKCE, App Store Guidelines 4.8 & 5.1.1(v)), Native Swift vs. Electron vs. Hosted Web Account Portal analysis, AWS hosting architecture & cost modeling, and Unified App Group / Keychain alignment. | [Personal Cloud Sync Suite](../features/sync/README.md) |
| [desktop-agent-and-hud-workflows.md](desktop-agent-and-hud-workflows.md) | High-engagement Hacker News, Reddit (`r/ClaudeAI`, `r/macapps`), and X workflow analysis covering parallel CLI agent worktrees, permission-stall notifications, `.env` & dirty-worktree guards, single rich-Markdown scratchpads, cross-Space file boards, inline merge-tag UX, and `550 ms` Hold-to-Peek ergonomics. | [AI & Agent Suite](../features/ai/README.md), [Composition Engine](../features/composition/README.md), [Card Specs](../features/cards/README.md), [Workspace Specs](../features/workspace/README.md) |
