# Windows Feature Parity & Gap Register

- **Owner Tracker:** [Windows Direct Edition Parity (`WIN01`–`WIN03`)](windows-parity.md)
- **Canonical Spec:** [Windows Platform Parity](../features/platform/windows-platform-parity.md)
- **Last Audited:** December 7, 2026 (against macOS `Summon` / `SummonDirect` and Windows `windows/`)

This document is the maintained single source of truth comparing Summon on **Windows (`windows/`)** against **macOS Direct (`SummonDirect`)**. It separates what is already at parity, concrete code gaps remaining on Windows, intentional OS-level differences, and checks that require physical Windows 10/11 hardware.

---

## 1. At Parity Across macOS & Windows

| Capability | Windows Implementation (`windows/`) | Notes |
| --- | --- | --- |
| **All 10 Card Types** | `Snippet`, `Terminal`, `Browser`, `Checklist`, `Scratchpad`, `File Board`, `Launcher`, `Macro`, `AI Task`, `AI Quick Chat` | Flat `typePayload` + `summon.sqlite` WAL wire schema stays 1:1 with macOS. |
| **Lumen Design System & Theme Studio** | 27 dual-mode themes (54 WCAG AA palettes), 8 surface materials (`Clean Flat` + glass/paper/matte/CRT + cursor-follow sheen), 6 backdrop blur styles, harmonized dark Light-Mode backdrop scrims, 3-route `ThemeStudio` + `My Themes` | Per-profile theme settings sync cleanly and untinted (`theme_default`) cards follow profile theme changes. |
| **UI-ified AI Agent & Model Picker** | `AIAgentModelPicker.tsx` (searchable, brand logos, All/Ready/Agents/Local/API Keys filters, inline model chips, 1-click Configure Agents & API Keys) | Wired into AI Task Editor, AI Quick Chat Editor, and live AI Task Window header switcher. |
| **AI Providers & Models** | Claude Code, OpenAI Codex, Gemini CLI, Grok CLI, Custom CLI agents (with `interactiveArgs` + WSL distro shell routing), Ollama local models, BYOK Anthropic / OpenAI / Google Gemini (with `thought` → collapsible thinking stream) / xAI Grok / OpenRouter | Direct API history sanitizer prevents consecutive same-role HTTP 400 errors; failed empty turns are pruned cleanly. |
| **AI Canvas Output Actions** | 1-click **Save Note** (creates a Scratchpad card) and **→ Checklist** (extracts Markdown bullets/steps into a live Checklist card) + Copy & Code Block Copy | Matches macOS `AIOutputCanvasActions` extraction behavior. |
| **Pop-Out & Mini Terminal Cards** | `ExpandedTerminalWindow.tsx` (movable, 8-edge-resizable pop-out window) + inline Mini Terminal + `EmbeddedTerminal` (`node-pty` + `@xterm/xterm`) + safe ANSI viewport clear (`clear()` never injects `cls\r` into interactive apps) | Supports PowerShell 7 (`pwsh`), Windows PowerShell, WSL distros (`wsl:<distro>`), Git Bash, and CMD. |
| **Spatial Zones & Canvas Ergonomics** | Dual-shape minimizable Spatial Zones (frame-wide drag + `Alt`-drag frame-only + 8-edge resize + tint menu), 16-pt Shift snap grid, `Ctrl+K` Quick Jump (`Enter`, `Alt+Enter`, `Ctrl+E`, `Ctrl+P` Pin, `Ctrl+L` Lock), `Ctrl+1..9` / `Ctrl+[` / `Ctrl+]` profile switching | Clicking inside any embedded card (Scratchpad, Checklist, File Board, Mini Terminal) brings it to front without disrupting editing. |
| **Pinned Floating Windows** | Always-on-top tear-off cards with opacity slider, Hide from Screen Share (`setContentProtection`), display-bounds clamping on restore, Reduce Transparency reactivity, and `restorePinsOnLaunch` persistence | App quit preserves `isPinned: true` flags via `isDisposing` guard in `PinnedWindowManager`. |
| **Composable Engine & Placeholders** | Live `@Card` references (`@Terminal`, `@AITask`, `@Checklist`, `@Scratchpad`, `@Snippet`), `{{merge_tags}}` with `disablePlaceholders` respected in Macros, Inline Merge Tag Filler, Presets, and Token Metrics Footer | Identical golden-vector behavior verified via `shared/test-fixtures/`. |
| **Storage, `.summon.json` & Personal Cloud Sync** | Unified `summon.sqlite` WAL (`node:sqlite`), File Board Managed Vault (`25 MB`/file, `100 MB`/board) + `Ctrl+V` keyboard paste + multi-URL `text/uri-list` drop, Version History, 30-day Soft-Delete Trash, Activity Log, `.summon.json` cross-OS exchange, and Auth0 + Stripe + Cloudflare Cloud Sync | Unknown fields (`_unknownFields`) round-trip losslessly between macOS and Windows. |

---

## 2. Remaining Windows Code Gaps (Prioritized)

These are real functional differences where macOS (`SummonDirect`) currently goes further than `windows/`:

### High Value (Next Windows Parity Wave)
1. **Unified Structured AI Quick Chat UI:**
   - *macOS:* `AI Quick Chat` shares the rich native streaming chat composer (`AITaskResultWindowView`) with Markdown rendering, thinking disclosures, tool call cards, live provider switching, and attachments.
   - *Windows:* `AIQuickChatWindow.tsx` currently launches CLI agents inside an interactive `EmbeddedTerminal` PTY (`claude`, `codex`, `gemini`, `grok`), so BYOK API keys and Ollama cannot run inside an `AI Quick Chat` card on Windows (they run in `AI Task` cards instead).
2. **Floating AI Composer Power Features (`AIGitDiffSheetView` & `@Card` / `@file` / `/slash` Autocomplete):**
   - *macOS:* Includes a floating 2-pane **Git Diff Review Sheet** (`Changes (N) +X -Y`) with **"Send Review Note to Agent"**, unified `@` autocomplete searching both **Summon Profile Cards (`@Card`)** and **Workspace Files (`@file`)**, `/slash` command autocomplete, **Attach Clipboard** (screenshot PNG or text context chip), role-aware **Starter Prompt** chips, and live **Reasoning Effort** / **`auto`/`plan`** mode controls.
   - *Windows:* `AITaskResultWindow.tsx` currently provides a clean plain follow-up text input + live Agent/Model picker + **Save Note** / **→ Checklist** / **Copy**, without the Git Diff sheet, `@`/`/` autocomplete, clipboard image attachment, or Reasoning Effort pill yet.
3. **2-Step Card Creation Configuration Modal:**
   - *macOS:* `CardTypePickerModalView` offers a guided 2-step flow for configurable cards (`Snippet`, `Terminal`, `Browser`, `Launcher`, `Macro`, `AI Task`, `AI Quick Chat`) while keeping `Scratchpad`, `Checklist`, and `File Board` 1-click instant.
   - *Windows:* `CardTypePickerModal.tsx` creates the card first and opens `CardEditorModal.tsx` for configurable cards (functional, slightly less guided on first creation).
4. **Live Embedded Pinned Browser (`WebContentsView`):**
   - *macOS:* Pinning a Browser card keeps a live interactive `WKWebView` with a compact Back/Forward/Reload/URL toolbar floating above other apps.
   - *Windows:* `PinnedCardWindow.tsx` currently displays the card's URL with an **Open in Default Browser** button rather than attaching a live `WebContentsView` inside the tear-off pinned window.

### Medium / Release Infrastructure Gaps
5. **Voice Dictation in AI Composer:** macOS supports native `SFSpeechRecognizer` push-to-talk dictation in the AI composer; Windows does not yet integrate Windows Speech / Web Speech dictation.
6. **Card Hover Zoom / Quick Look File Preview:** File Board items on Windows open via `shell.openPath` on double-click rather than an in-app Spacebar Quick Look preview.
7. **Deferred Auto-Update Installer (`electron-updater`):** `WindowsUpdateService` checks a configured HTTPS feed on demand and opens the verified download URL, rather than downloading & staging an NSIS delta install-on-quit via `electron-updater`.
8. **Windows Code Signing & SmartScreen:** NSIS packaging and `electron-builder.yml` hooks exist, but signed release builds require Azure Artifact Signing Individual or an OV Code Signing certificate on a Windows CI runner.
9. **Playwright `_electron` Automated UI E2E:** Core logic and Main services are covered by Vitest (`windows/tests/unit/`), while automated Electron UI smoke tests (`tests/e2e/`) remain open for a Windows runner.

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
