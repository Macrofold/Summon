# Summon

**Summon** is a fast, local-first, floating spatial workbench and composable AI prompt & agent cockpit for **macOS** and **Windows**.

Press one global shortcut (`⌃Space` on macOS, `Ctrl+Space` on Windows) from any app — including full-screen apps and Spaces — to summon your translucent spatial board in under 150 ms. Compose modular `@Card` prompts with live `{{placeholders}}`, run local AI CLI agents in isolated Git worktrees, jot down Markdown scratchpads, drag files out of a staging shelf, or pin any card above your desktop.

**Marketing website:** [Lumen site, preview commands & verification](site/README.md)

---

## Highlights

- **10 Composable Card Types:**
  - **Snippet** — modular text & prompt blocks with live `@Card` references, inline `{{placeholders}}` (`text`, `multiline`, `select`, `toggle`, `{{clipboard}}`, `{{date: +3 business days}}`, `{{shellquote: ...}}`, `{{urlencode: ...}}`), saved Presets, and 1-click copy / Auto-Paste.
  - **AI Task** — run your existing CLI coding agents (`Claude Code`, `Codex CLI`, `Gemini CLI`, `OpenCode`), local **Ollama** models, or BYOK APIs in an optional isolated **Git worktree** with structured streaming, tool approvals, and composable `@AITask` output piping.
  - **AI Quick Chat** — persistent floating interactive terminal chat sessions for CLI coding agents.
  - **Terminal** — live embedded shells (`zsh`/`bash`/`PowerShell`/`WSL`) with 1-click commands and composable `@Terminal` last-N-lines output injection.
  - **Browser** — expandable persistent-cookie web views right inside the overlay.
  - **Scratchpad** — always-ready rich Markdown notes with 1-click Read-Only Cheat Sheet Lock.
  - **Checklist** — interactive checklists, conditional prompt clauses (`@Checklist` joins checked items), and 1-click Reset.
  - **File Board** — stage screenshots, PDFs, links, and local files in a Managed Vault (`≤ 25 MB`/file, `≤ 100 MB`/board) or as Local Shortcuts, then drag them directly out into any app.
  - **Launcher** — 1-click URL templates, apps/folders, Apple Shortcuts (macOS), and workspace presets.
  - **Macro** — chain up to 25 cards, delays, profile switches, and pins with one unified up-front placeholder prompt and static cycle detection.
- **Zero-Friction Flow Multipliers:**
  - **550 ms Hold-to-Peek** without stealing keyboard focus from your underlying app.
  - **Tear-Off Pinning** with adjustable opacity, `Option`/`Alt` click-through unlock, and screen-sharing capture hide.
  - **Dual-Shape Minimizable Spatial Zones** with 120 Hz GPU group drag and pass-through interiors.
  - **Pre-Paint App-Aware Auto-Profile Switching**, `⌘1`–`⌘9` / `Ctrl+1`–`9` profile hotkeys, and `⌘K` / `Ctrl+K` Quick-Jump.
- **8 Built-In Role Starter Boards (`.summon.json`):**
  - *Builder*, *Life*, *Marketer*, *Designer*, *Seller*, *Writer*, *Leader*, and *Gamer* — paired to the 9 Lumen themes and installable in 1 click on first run with zero account wall.
- **Local-First & Portable:**
  - Everything lives locally in SQLite + content-addressed assets (`assets/` & `vault/`). Export/import single-file `.summon.json` workspaces across macOS and Windows anytime.

---

## Transparent Open-Core Model

Summon's entire codebase — macOS app, Windows app, Cloud Sync backend, and web portal — is open source under the **Apache License 2.0**.

| Edition / Plan | Price | What's Included |
| --- | --- | --- |
| **Summon Free** | **Free forever** | Local-only storage, up to **1 workspace & 15 active cards**, and **100% of local features unlocked** — all 10 card types (Terminal & CLI Agents on Direct editions), Inline Placeholders & Presets, Hold-to-Peek, Tear-Off Pinning, Spatial Zones, all 27 dual-mode themes + Theme Studio, 8 Starter Boards, and full `.summon.json` export/import. |
| **Summon Pro** | **$29 one-time** | Permanently unlocks **unlimited local workspaces & cards** and up to **500 local revisions per card** across macOS & Windows — 100% offline with no recurring fee. |
| **Summon Cloud Sync** *(optional)* | **$3.99 / month** *(or **$36 / year**)* | Cross-device macOS + Windows cloud sync, 2 GB cloud asset storage, 90-day Version History & synced 30-day Trash. Includes unlimited local workspaces & cards while active; cancelling Cloud Sync never revokes a purchased one-time Pro unlock. |

Building from source for your own use unlocks local features cleanly with no login wall. Official signed, notarized App Store / Direct releases and hosted Cloud Sync fund ongoing development.

---

## Repository Layout

| Path | Description |
| --- | --- |
| [`Summon/`](Summon/) & [`project.yml`](project.yml) | Native macOS app (Swift 6, SwiftUI + AppKit) with dual targets: `Summon` (App Store sandboxed) & `SummonDirect` (unsandboxed direct distribution) |
| [`SummonTests/`](SummonTests/) | macOS XCTest suite & isolated performance benchmarks |
| [`windows/`](windows/) | Native Windows desktop app (Electron + TypeScript + React + Zustand + ConPTY + Koffi Win32) |
| [`backend/`](backend/) | Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Resend + Auth0 + Stripe + StoreKit 2 Personal Cloud Sync & Billing API |
| [`web/`](web/) | React account, billing & device management web portal (`account.getsummon.app`) |
| [`site/`](site/) | Standalone Lumen marketing website (`getsummon.app`, including `/privacy`) with 9 interactive role previews, self-hosted fonts & verification scripts ([guide](site/README.md)) |
| [`shared/`](shared/) | Cross-OS JSON wire schemas, sync conflict vectors, capacity policy vectors, placeholder vectors & `.summon.json` golden fixtures |
| [`docs/`](docs/) | Feature specifications, technical designs, roadmap & release guides |

---

## Quick Start (Build & Test From Source)

### macOS (Requires macOS 14+, Xcode 16+, `xcodegen`)

```bash
# Regenerate Summon.xcodeproj from project.yml
xcodegen generate

# Run full App Store pre-flight (Release -O tests, Universal arm64+x86_64 archive, sandbox & dylib audits)
./scripts/verify_app_store_ready.sh

# Build macOS Direct edition (unsandboxed: Auto-Paste, Terminal, AI CLI Agents, Git Worktrees)
./scripts/build_direct.sh
```

### Windows Desktop (Node.js 22+)

```bash
npm --prefix windows ci
npm --prefix windows run typecheck
npm --prefix windows test
npm --prefix windows run build
```

### Cloud Sync Backend & Web Portal (Node.js 22+)

```bash
npm --prefix backend ci && npm --prefix backend run typecheck && npm --prefix backend test && npm --prefix backend run build
npm --prefix web ci && npm --prefix web run typecheck && npm --prefix web run build
```

---

## Contributing, Security & License

- **Contributing:** See [CONTRIBUTING.md](CONTRIBUTING.md) for local setup, coding conventions, and dual-edition guardrails.
- **Security:** Report security vulnerabilities responsibly via [SECURITY.md](SECURITY.md).
- **Code of Conduct:** See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
- **License & Trademark:** Licensed under the [Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE) for Macrofold trademark terms and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for open-source attributions.
