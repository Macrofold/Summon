# Windows Feature Parity & Gap Register

- **Owner Tracker:** [Windows Direct Edition Parity (`WIN01`–`WIN03`)](windows-parity.md)
- **Canonical Spec:** [Windows Platform Parity](../features/platform/windows-platform-parity.md)
- **Last Audited:** December 8, 2026 (against macOS `Summon` / `SummonDirect` and Windows `windows/`)

This document is the maintained single source of truth comparing Summon on **Windows (`windows/`)** against **macOS Direct (`SummonDirect`)**. It separates what is already at parity, concrete code gaps remaining on Windows, intentional OS-level differences, and checks that require physical Windows 10/11 hardware.

---

## 1. At Parity Across macOS & Windows

| Capability | Windows Implementation (`windows/`) | Notes |
| --- | --- | --- |
| **All 10 Card Types & 1-Click Creation** | `Snippet`, `Terminal`, `Browser`, `Checklist`, `Scratchpad`, `File Board`, `Launcher`, `Macro`, `AI Task`, `AI Quick Chat`, plus 1-click `Spatial Zone` via `CardTypePickerModal.tsx` | All card types create immediately onto the canvas with optional blank titles; configurable types open the Card Editor positioned beside the new card (`contextualEditorFrame`) with Appearance collapsed. |
| **Lumen Design System & Theme Studio** | 27 dual-mode themes (54 WCAG AA palettes), 8 surface materials (`Clean Flat` + glass/paper/matte/CRT + cursor-follow sheen), 6 backdrop blur styles, harmonized dark Light-Mode backdrop scrims, 3-route `ThemeStudio` + `My Themes` | Per-profile theme settings sync cleanly and untinted (`theme_default`) cards follow profile theme changes. |
| **UI-ified AI Agent & Model Picker** | `AIAgentModelPicker.tsx` (searchable, brand logos, All/Ready/Agents/Local/API Keys filters, inline model chips, custom Model ID input, 1-click Configure Agents & API Keys) | Wired into AI Task Editor, AI Quick Chat Editor, and the live floating AI Composer. |
| **Unified Structured AI Quick Chat & Floating Composer** | `AITaskResultWindow.tsx` + `AIComposerBar.tsx` + `AIGitDiffSheet.tsx` + `ActiveAIRunsHudPill.tsx` + `QuickChatTerminalPane.tsx` + `gitDiffService.ts` | Both `AI Task` and `AI Quick Chat` run every provider (CLI Agents, Ollama, Anthropic, OpenAI, Gemini, xAI Grok, OpenRouter) in one structured streaming UI with an optional `Chat \| Terminal` PTY toggle for CLI agents; includes line-annotated 2-pane Git Diff Review Sheet (`Changes (N) +X -Y`, clickable `@file:line`, **Draft Commit / PR**, 2-step **Revert**, **Send to Agent**), `/slash` & unified `@Card`/`@file` autocomplete, file/image & clipboard attachments, Retry on error, live token pill, role-aware Starter Prompts, capability-filtered permissions, Reasoning Effort selector, and top-bar multi-agent HUD pill. |
| **AI Providers & Models** | Claude Code (`--append-system-prompt`, `--permission-prompt-tool stdio`), OpenAI Codex (`exec` vs `exec resume -c sandbox_mode=...`, `-i` images), Gemini CLI (`-o stream-json`, `--approval-mode`, `-r`), Grok CLI (`--rules`, `-r`), Custom CLI agents (with `interactiveArgs` + WSL distro shell routing), CLI auth pre-probe, worktree isolation, Ollama local models, BYOK Anthropic / OpenAI / Google Gemini / xAI Grok / OpenRouter with read-only **Test** button | Direct API history replays Turn-1 context (`modelPrompt`), inlines bounded UTF-8 text attachments alongside base64 images, and guards provider-specific thinking/reasoning budgets. |
| **AI Canvas Output Actions** | 1-click **Save Note** (Scratchpad), **Save Snippet** (Snippet), **→ Checklist** (extracts Markdown bullets/steps), Copy & Code Block Copy | Matches macOS `AIOutputCanvasActions` extraction and smart title suggestion. |
| **Pop-Out & Mini Terminal Cards** | `ExpandedTerminalWindow.tsx` (movable, 8-edge-resizable pop-out window) + inline Mini Terminal + `EmbeddedTerminal` (`node-pty` + `@xterm/xterm`) + safe ANSI viewport clear (`clear()` never injects `cls\r` into interactive apps) | Supports PowerShell 7 (`pwsh`), Windows PowerShell, WSL distros (`wsl:<distro>`), Git Bash, and CMD. |
| **Scratchpad `/` Slash Menu & File Board In-App Preview** | Shared TipTap `/` block-insert menu (`scratchpadExtensions.ts`) and Spacebar / Eye-icon in-app File Board preview modal (`FILE_BOARD_PREVIEW_ITEM` for images, PDFs, and text/code) | Matches macOS Scratchpad slash commands and Quick Look file preview. |
| **Spatial Zones & Canvas Ergonomics** | Dual-shape minimizable Spatial Zones (frame-wide drag + `Alt`-drag frame-only + 8-edge resize + inline rename), fluid movement by default with crisp 16-pt Shift-to-snap alignment grid, `Ctrl+K` Quick Jump, `Ctrl+1..9` / `Ctrl+[` / `Ctrl+]` profile switching, and hide/show preserving open editors & modals | Clicking card edges/header focuses or drags; clicking inside a card's preview well triggers its primary action (icon-only fade-in copy on Snippets). |
| **Pinned Floating Windows (incl. Live Embedded Browser)** | In-place tear-off pinning (seeds window at the card's canvas position, hides duplicate canvas tile while pinned, syncs moved frame back to canvas on unpin), inline double-click Title rename, header **Edit** button (summons overlay & opens Card Editor), 2-step **Delete**, opacity slider, Click-Through Ghost Lock indicator (`Hold Alt`), Hide from Screen Share (`setContentProtection`), display-bounds clamping on restore, Reduce Transparency reactivity, `restorePinsOnLaunch`, live embedded `WebContentsView` for pinned Browser cards (`PinnedBrowserBody`), and rich Markdown (`RichAssistantMarkdown`) + live chat/terminal for pinned AI cards | `BrowserManager` routes host-aware `WebContentsView` attachment (`overlay` vs `pinned`) cleanly and suppresses duplicate overlay chrome while pinned. |
| **Composable Engine & Placeholders** | Live `@Card` references (`@Terminal`, `@AITask`, `@Checklist`, `@Scratchpad`, `@Snippet`), `{{merge_tags}}` with `disablePlaceholders` respected in Macros, Inline Merge Tag Filler, Presets, and Token Metrics Footer | Identical golden-vector behavior verified via `shared/test-fixtures/`. |
| **Storage, `.summon.json` & Personal Cloud Sync** | Unified `summon.sqlite` WAL (`node:sqlite`), conflict-safe `applyPulledCard` (protects `local_only` and merges pending outbox via `mergeCardDeterministic`), epoch-safe `signOut()` + cancellable loopback OAuth, File Board Managed Vault (`25 MB`/file, `100 MB`/board) + `Ctrl+V` keyboard paste + multi-URL `text/uri-list` drop, Version History with visual word/line diff viewer (`computeCardRevisionDiff`), 30-day Soft-Delete Trash (with 2-step permanent-delete confirm), Activity Log, `.summon.json` cross-OS exchange, and Auth0 + Stripe + Cloudflare Cloud Sync | Unknown fields (`_unknownFields`) round-trip losslessly between macOS and Windows. |

---

## 2. Remaining Windows Code Gaps (Prioritized)

All 4 previously tracked High-Value feature gaps (Unified Structured AI Quick Chat, Floating AI Composer & Line-Annotated Git Diff Sheet, Guided 2-Step Card Creation, and Live Embedded Pinned Browser) are now **closed at parity** on Windows (`windows/`). The remaining real code and release-infrastructure gaps are:

### Medium / Release Infrastructure Gaps
1. **Voice Dictation in AI Composer:** macOS supports native `SFSpeechRecognizer` push-to-talk dictation in the AI composer; Windows does not yet integrate Windows Speech / Web Speech dictation.
2. **Deferred Auto-Update Installer (`electron-updater`):** `WindowsUpdateService` checks a configured HTTPS feed on demand and opens the verified download URL, rather than downloading & staging an NSIS delta install-on-quit via `electron-updater`.
3. **Windows Code Signing & SmartScreen:** NSIS packaging and `electron-builder.yml` hooks exist, but signed release builds require Azure Artifact Signing Individual or an OV Code Signing certificate on a Windows CI runner.
4. **Playwright `_electron` Automated UI E2E:** Core logic and Main services are covered by Vitest (`windows/tests/unit/`, 108 tests across 15 files), while automated Electron UI smoke tests (`tests/e2e/`) remain open for a Windows runner.

---

## 3. Intentional OS Platform Differences (Not Gaps)

These differences exist by platform design and do not require 1:1 cloning:

- **Single Direct Edition on Windows vs. Dual Editions on macOS:** Windows ships one Direct edition (`windows/`) with full ConPTY, Auto-Paste (`SendInput`), CLI coding agents, and Git worktrees enabled; there is no Microsoft Store sandbox-restricted variant.
- **Apple-Only Integrations:** macOS supports **Apple Intelligence (`FoundationModels`)** on macOS 26+ Apple Silicon and **Apple Shortcuts** (`shortcuts://`) in Launcher cards. On Windows, cross-OS cards targeting Apple Shortcuts gracefully surface an informative platform notice while preserving the card intact for macOS sync.
- **Backdrop Blur Pipeline:** macOS Direct uses private `CABackdropLayer` + `CAFilter("gaussianBlur")`; Windows uses DWM Acrylic (`dwm-acrylic`) or a `40 ms`-bounded summon-time desktop snapshot CSS blur (`snapshot-filter`, experiment `EXP-W2-BLUR`), both degrading cleanly under OS Reduce Transparency.
- **Global Hotkey & Copy Modifiers:** macOS defaults to `⌃Space` and `⌘`-based shortcuts (`⌘K`, `⌘E`, `⌘P`, `⌘W`, `⌥+Click` copy-without-paste); Windows uses `Ctrl+Space` and `Ctrl`-based shortcuts (`Ctrl+K`, `Ctrl+E`, `Ctrl+P`, `Ctrl+W`, `Alt+Click` copy-without-paste).
- **Storage Paths:** macOS uses `~/Library/Application Support/Summon/` (or App Group container); Windows uses `%LOCALAPPDATA%\Summon\`. Portable `~/` paths and WSL `/mnt/<drive>/` translations normalize automatically across both OSes.

---

## 4. Physical Windows 10/11 Hardware Verification Checklist (Open Human Gates)

Because agent builds run on macOS, the following checks remain open until verified on physical Windows 10 and Windows 11 hardware:

- [ ] **Overlay Summon & Focus Restoration:** `< 150 ms` summon/hide over VS Code, Chrome, Windows Terminal, and borderless fullscreen apps; verify `Ctrl+V` Auto-Paste into standard apps and non-activating UIPI elevated toast over Administrator PowerShell.
- [ ] **Multi-Monitor & Mixed-DPI (`100% + 150% / 200%`):** Verify `0 px` coordinate drift on overlay summon, display hot-plug (`workAreaUpdateOnly` preserves backdrop snapshot), and restored Pinned window bounds clamping.
- [ ] **`EXP-W1-WSL-PROC` Live Benchmark:** Validate `Osc633ProcessParser` + WSL2 `preexec`/`precmd` across bash, zsh, Oh My Zsh, Powerlevel10k, and Starship (`< 500 ms` running badge toggle, zero prompt artifacts), plus WSL-hosted CLI agents launching inside `AI Quick Chat`.
- [ ] **`EXP-W1-XTERM-RENDERER` Multi-Terminal Benchmark:** Verify 6–8 concurrent Mini / Pop-Out Terminals for RAM delta, 60 FPS drag smoothness, and zero blanked contexts.
- [ ] **`EXP-W2-BLUR` Hardware A/B & Visual Audit:** Benchmark `dwm-acrylic` vs. `snapshot-filter` across all 6 blur styles, 8 surface materials, harmonized dark Light-Mode backdrop scrims, and OS Reduce Transparency / High Contrast modes.
- [ ] **Live Mac ↔ Windows Personal Cloud Sync & `.summon.json` Round-Trip:** Sign in with the same Auth0 account on both machines, sync all 10 card types + Spatial Zones + File Board vault assets + per-profile Lumen themes, and confirm zero corruption or echo loops.
- [ ] **Signed NSIS Installer & `summon://` Deep Link:** Build and sign installer on Windows CI, verify SmartScreen behavior, Auth0 `summon://auth/callback` deep-link sign-in, and Start Menu / Launch-at-Login toggle.
