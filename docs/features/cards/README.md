# Card-Type Feature Specifications

This folder (together with [`../ai/`](../ai/README.md) for AI & Agent cards) defines the complete desired behavior, inputs, outputs, controls, and edge cases for all **12 immutable Card Types** supported by Summon across macOS and Windows.

## Documents Covering All 12 Card Types

| Document | Card Type(s) | Tier | Responsibility |
| --- | --- | --- | --- |
| [Snippet Cards & Composition](./snippet-cards-and-composition.md) | `snippet` | Basic *(placeholders & cross-type `@` in Pro)* | Composable multiline text cards, `@` live references, inline atomic reference chips, 3-tier field-priority search, `@@` escape, recursive resolution, backlinks, deletion guard, authenticated clipboard fragments, Auto-Paste, and live Token/Word/Char counters. |
| [Terminal Cards](./terminal-cards.md) | `terminal` | Basic *(Direct/Windows; `@` output in Pro)* | Embedded interactive PTY terminals (in both Card Editor and live canvas card), always-`cd` + idle-only command execution, OS-level running process detection, ANSI syntax highlighting, exact column/row wrapping, Windows per-card shell selection, parameterized commands, and composable recent output. |
| [Browser Cards](./browser-cards.md) | `browser` | Basic | Expandable persistent-cookie web browser cards, minimized/running/closed lifecycle, remembered expanded window frames, Open in System Browser (`↗`), navigation toolbar, Find, Zoom, Mobile viewport, Screenshot, History, Home URL controls, and parameterized URLs. |
| [Checklist Cards](./checklist-cards.md) | `checklist` | Basic *(standalone)* / Pro *(conditional `@` clauses)* | Interactive on-canvas resettable checklists and live conditional `@` prompt/template builders where checking or unchecking boxes dynamically rebuilds parent cards. |
| [Scratchpad & Reference Cards](./scratchpad-and-reference-cards.md) | `scratchpad`, `reference` | Basic *(`Palette` & `@` ref in Pro)* | Feature-complete **Rich-Markdown Scratchpad** cards (`scratchpad` — bold, italics, bullet/numbered lists, headings, code, tables, formatting toolbar + 1-click **Read-Only Cheat Sheet Lock**) and visual **Reference** cards (`reference` — 1-click **Color Swatch Palettes** & **Zoomable Reference Images**). |
| [Launcher & Macro Cards](./launcher-and-macro-cards.md) | `launcher`, `macro` | Pro | Zero-hardware software action deck: parameterized URL/deep-link launchers, macOS Apple Shortcuts & app/folder launchers (`launcher`), and user-created multi-step **Macros** (`macro`) chaining existing cards (including AI Tasks!) with unified input prompting and live step progress. |
| [Timer Cards](./timer-cards.md) | `timer` | Pro | Focus Timer, Pomodoro, and Stopwatch cards with live canvas controls, background monotonic accuracy, non-intrusive completion banners, composable elapsed/status output, and Tear-Off Pinning support. |
| [File Board Cards](./file-board-cards.md) | `file_board` | Pro | Cross-Space and cross-app drag-in/drag-out staging board for files, screenshots (`⌘V`/`Ctrl+V`), brand logos, PDFs, and links (Managed Vault copies + Live Local Shortcuts) with Visual Grid/List views and 1-click `Drag All`. |
| [AI Task Cards](../ai/ai-task-cards.md) | `ai_task` | Pro | Generalized 1-click or input-driven AI & Agent workflows powered by `Settings → AI & Agents` (Claude Code / Codex subscriptions, API keys, local Ollama, or Apple Intelligence)—supporting repo/branch/Git worktree isolation, background spinner, desktop notifications, UI-fied results, expandable thinking/tool traces, follow-up chat, and safe worktree cleanup. |
| [AI Quick Chat Cards](../ai/ai-quick-chat-cards.md) | `ai_chat` | Pro *(Direct/Windows)* | 1-click card opening a sizable, 8-edge-resizable, self-contained floating terminal chat window running a live interactive session with a configured subscription agent (`Claude Code`, `Codex`, etc.), supporting Minimize, Tear-Off Pinning, and optional worktrees. |

## Related Documents

- [Master Feature Index](../README.md)
- [AI Models & Agent Subscriptions Suite](../ai/README.md)
- [Generalized Composition Engine](../composition/README.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)
- [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md)
- [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)
- [Windows Platform Parity](../platform/windows-platform-parity.md)
