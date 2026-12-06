# Contributing to Summon

Thank you for your interest in contributing to Summon!

## Architecture at a Glance

Summon ships two native desktop clients backed by shared schemas and an optional self-hostable sync API:

- **macOS (`Summon/`, `project.yml`)** — Swift 6 with strict concurrency (`SWIFT_STRICT_CONCURRENCY: complete`).
  - `Summon` target: Mac App Store sandboxed build (`ENABLE_APP_SANDBOX: YES`).
  - `SummonDirect` target: Direct distribution unsandboxed build (`DIRECT_DISTRIBUTION` compiler flag), enabling Terminal PTYs, AI Quick Chat, CLI Agent subprocesses, Git Worktrees, `/usr/bin/shortcuts`, `CGEvent` Auto-Paste, and on-demand update checks.
- **Windows (`windows/`)** — Electron + TypeScript + React + Zustand + `node-pty` + `koffi`.
- **Backend (`backend/`)** — AWS Lambda (API Gateway HTTP API v2) + AWS CDK + PostgreSQL + S3 + KMS + SES + Auth0 + Stripe + StoreKit 2.
- **Web (`web/`)** — React + Vite account portal.
- **Shared (`shared/`)** — Golden test vectors and wire schemas verified across Swift and TypeScript.

## Key Guardrails Before Opening a PR

1. **Maintain Strict Dual-Edition Isolation on macOS:**
   - Guard all unsandboxed APIs (`Terminal`, `AI Quick Chat`, CLI Agent `Process`, `GitWorktreeManager`, `/usr/bin/shortcuts`, `CGEvent`, `CABackdropLayer`, `SummonDirectUpdateService`) behind `#if DIRECT_DISTRIBUTION`.
   - Never link external Stripe checkout or Direct download URLs inside `#if !DIRECT_DISTRIBUTION` (Mac App Store) views.
   - Whenever adding, moving, or removing Swift files or resources, update `project.yml` and run `xcodegen generate`.
2. **Preserve Cross-OS Parity & Shared Golden Vectors:**
   - Placeholder syntax changes must pass `shared/test-fixtures/placeholder-vectors.json` on both macOS and Windows.
   - Sync conflict rules must pass `shared/sync-contract/conflict-test-vectors.json` across Swift, Windows TS, and Backend TS.
   - Register any new card type behaviors exhaustively in `CardBehaviorRegistry` (`Summon/Engine/CardBehaviorRegistry.swift` and `windows/src/shared/cardBehaviorRegistry.ts`).
3. **Protect Latency & UX Invariants:**
   - Summon open latency must stay `< 150 ms` with zero focus theft during Hold-to-Peek.
   - Do not write to SQLite on every frame during drag/resize — commit once on pointer release.
   - Never reassign `terminalView.font` after a PTY has started (`isStarted == true`).

## Local Verification Commands

```bash
# macOS (App Store + Direct + docs links)
./scripts/verify_app_store_ready.sh
./scripts/build_direct.sh

# Windows
npm --prefix windows run typecheck && npm --prefix windows test && npm --prefix windows run build

# Backend & Web
npm --prefix backend run typecheck && npm --prefix backend test && npm --prefix backend run build
npm --prefix web run typecheck && npm --prefix web run build

# Documentation link integrity
python3 scripts/check_docs_links.py
```

## License

By contributing to Summon, you agree that your contributions will be licensed under the [Apache License, Version 2.0](LICENSE).
