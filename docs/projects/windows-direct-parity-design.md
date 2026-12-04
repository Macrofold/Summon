# Technical Design: Summon Windows Direct Edition (Phases W1–W3)

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Phases W1 (`WIN01`), W2 (`WIN02`/`THM04`), and W3 (`WIN03`/`SYN06`) implementation & automated verification complete in `windows/` (`tsc --noEmit`, `73/73` Vitest tests incl. live `summon.sqlite` WAL cutover, dual-mode card colors, GPU-isolated drags, `EXP-W2-BLUR`, `WindowsUpdateService`, golden cross-OS fixtures & 3,000-card benchmarks, production Vite + Electron build); physical Windows 10/11 hardware gates, hardware benchmarks, Azure Trusted Signing, and optional Playwright E2E remain open. | 2026-12-04 00:56 EST |

## Maintained records

- Implementation & TODOs: [Windows Parity Tracker](../maintainers/windows-parity.md) (`WIN01`–`WIN03`) · [Appearance Tracker](../maintainers/appearance-and-themes.md) (`THM04`) · [Storage Tracker](../maintainers/storage-and-unification.md) (`STO03`, `STO04`)
- Canonical Specs: [Feature Specifications Index](../features/README.md) · [Windows Platform Parity](../features/platform/windows-platform-parity.md) · [Overlay Lifecycle](../features/platform/overlay-lifecycle-and-focus.md) · [Terminal Cards](../features/cards/terminal-cards.md) · [Browser Cards](../features/cards/browser-cards.md) · [Snippet Cards](../features/cards/snippet-cards-and-composition.md) · [Themes & Theme Studio](../features/appearance/themes-and-theme-studio.md)
- Companion Design: [Portable Storage & `.summon.json` Design](portable-storage-and-json-io-design.md)
- Future Cloud Sync Reference: [Sync Feature Suite](../features/sync/README.md) (`SYN02`–`SYN04`)

---

## 1. Architecture Choice & Repository Layout

### 1.1 Confirmed Stack (Direct-Only Windows Edition)
- **Runtime:** **Electron (latest stable 33+ / Chromium + Node 20/22 LTS)** with strict renderer isolation (`contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`).
- **UI & State:** **TypeScript + React 19 + Vite** + **Zustand** (with atomic per-slice / per-card selectors so 60/120 Hz drag/resize & hover never re-render unrelated cards).
- **Rich `@` Snippet Editor:** **TipTap (ProseMirror)** with a custom atomic inline `cardReference` node view.
- **Interactive PTY Terminals:** **`node-pty`** (ConPTY backend, unpacked via `asarUnpack`) + **`@xterm/xterm`** + `@xterm/addon-fit` + `@xterm/addon-web-links`.
- **Embedded Browser Cards:** Electron **`WebContentsView`** (replaces deprecated `BrowserView`) sharing persistent Chromium session `session.fromPartition('persist:summon-browser')`.
- **Win32 Native Bridge:** **`koffi`** (zero-compile prebuilt N-API FFI to `user32.dll`, `kernel32.dll`, `advapi32.dll`) wrapped behind an injectable `WindowsNativeBridge` TypeScript interface so unit tests run identically on macOS, Linux, and Windows CI.
- **Icons:** **`lucide-react`** mapped 1:1 from Summon's 142 curated `SymbolCatalog` IDs (tree-shaken named imports verified programmatically against `Summon/Models/SymbolCatalog.swift`).
- **Testing & Packaging:** **`vitest`** (unit, cross-OS fixture, and 3,000-card benchmark tests) + **Playwright (`_electron`)** smoke tests + **`electron-builder`** (NSIS installer & Phase W3 portable target).

#### Architecture Rationale (Recorded Decisions)
| Decision | Why We Chose It Over Alternatives |
| --- | --- |
| **Keep native Swift on macOS + separate Electron app on Windows (sharing JSON schema & golden fixtures)** | Summon's macOS codebase is ~18% pure logic (~2.8k LOC), ~20% OS plumbing (~3.1k LOC), and ~62% UI/widgets (~9.7k LOC). Extracting that ~18% into a shared Rust/C++ core behind two FFI bridges adds dual build toolchains and debugging friction while still requiring two complete UIs and OS layers. Sharing one canonical JSON schema + `shared/test-fixtures/` keeps macOS ultra-fast and Mac App Store eligible while shipping Windows fast (revisit a shared core only if Summon later builds heavy cross-platform engine code like E2E CRDT sync or local vector search). |
| **Electron over Tauri v2 and C# / WinUI 3 for Windows** | Embedded Browser cards cannot use `<iframe>` (`X-Frame-Options`/CSP blocks real websites). Electron's `WebContentsView` + `setWindowOpenHandler` solves persistent multi-browser cards and OAuth popups cleanly out of the box, alongside `node-pty` + `xterm.js` + TipTap. Tauri v2 adds more child-webview/Win32 plumbing, and WinUI 3 lacks turnkey transparent click-through overlays, PTY controls, and inline `@mention` rich editors. |
| **Azure Trusted Signing (~\$10/mo) in Phase W3** | Unsigned Windows `.exe`/`.msi` installers trigger Microsoft SmartScreen warnings; code signing with Azure Trusted Signing resolves SmartScreen cleanly without needing an EV hardware token. |

### 1.2 Monorepo Layout (`windows/` Alongside `Summon/`)
```text
Summon/                         # Existing native macOS Swift app (unchanged build pipeline)
shared/
└── test-fixtures/              # Cross-OS .summon.json & legacy store golden test vectors
windows/
├── package.json
├── electron-builder.yml        # NSIS installer + asarUnpack for node-pty & koffi
├── tsconfig.json
├── vite.config.ts              # Builds main, preload, renderer (overlay), and settings entrypoints
├── src/
│   ├── shared/                 # 100% pure, zero-Electron domain logic (unit-testable on any OS)
│   │   ├── types.ts            # 1:1 mirror of Models.swift + LocalDeviceSettings + Export envelope
│   │   ├── geometryAdapter.ts  # 16-pt grid snap, 8-edge resize, multi-DPI clamping, cascading
│   │   ├── searchEngine.ts     # 3-tier Title -> Desc -> Own Literal Content search + excerpts
│   │   ├── referenceGraph.ts   # BFS cycle check + O(1) derived backlinks
│   │   ├── referenceResolver.ts# Iterative DFS verbatim expansion + 50 MB UTF-8 cap + abort
│   │   ├── terminalPathNormalizer.ts # ~/ normalization, Windows/WSL path translation, quoting
│   │   ├── themes.ts           # All 18 dual-mode Light/Dark themes (exact hex tokens)
│   │   ├── colorPalette.ts     # 10 curated card presets + WCAG 2.1 AA contrast math
│   │   ├── iconCatalog.ts      # 142 SymbolCatalog IDs + 3 badges -> Lucide icon names
│   │   └── ipcContract.ts      # Strictly typed IPC request/event channel schemas
│   ├── preload/
│   │   └── index.ts            # Minimal contextBridge.exposeInMainWorld('summon', ...) API
│   ├── main/                   # Electron Main Process (Single Semantic Mutation Owner + OS / PTY / WebContentsView / Disk I/O)
│   │   ├── index.ts            # app.requestSingleInstanceLock, tray, login item, lifecycle, sync quit flush
│   │   ├── workspaceController.ts # Authoritative in-memory StoreState (mirror of CanvasStore); broadcasts delta events
│   │   ├── overlayWindow.ts    # Transparent frameless topmost overlay, monitor lock, fade, Esc
│   │   ├── settingsWindow.ts   # Dedicated Settings BrowserWindow (subscribes to WorkspaceController)
│   │   ├── elevatedToastWindow.ts # Non-activating click-through UIPI fallback pill (2.5 s)
│   │   ├── hotkeyManager.ts    # globalShortcut registration + conflict detection + alternates
│   │   ├── win32Native.ts      # koffi DLL calls behind mockable WindowsNativeBridge interface
│   │   ├── autoPasteService.ts # Capture HWND, dismiss, restore focus, UIPI check, SendInput Ctrl+V
│   │   ├── clipboardService.ts # Plain text + Main-RAM internal fragment verified by GetClipboardSequenceNumber + SHA-256
│   │   ├── terminalManager.ts  # node-pty ConPTY sessions, shell resolver, hybrid process monitor
│   │   ├── browserManager.ts   # WebContentsView pool, OAuth popup handler, z-order coordinator
│   │   ├── ipcHandlers.ts      # Typed ipcMain.handle / event broadcast wiring
│   │   └── persistence/
│   │       ├── storePersistence.ts  # One shared atomic JSON writer for store.json (+ .bak) & local.json
│   │       ├── imageAssetStore.ts   # Pure header-bounds check (25MB/64MP) + nativeImage PNG sanitizer + SHA-256 + 48MB cache
│   │       └── workspaceExchange.ts # .summon.json export/import + UUID remapping + single store.pre-import.bak
│   └── renderer/               # React 19 UI (thin mirror of WorkspaceController + local 60/120Hz UI state)
│       ├── store/useCanvasStore.ts  # Zustand mirror subscribing to Main delta events + local UI-only transient state
│       ├── overlay/
│       │   ├── OverlayRoot.tsx      # 10 isolated z-layers (backdrop -> modals)
│       │   ├── DedicatedCard.tsx    # Header-only card / live xterm mini-terminal + 8-edge resize
│       │   ├── EdgeResizeOverlay.tsx# 8-edge / 14px corner hit strips + CSS cursors + Shift snap
│       │   ├── MasterListPanel.tsx  # Virtualized (@tanstack/react-virtual) movable/resizable list
│       │   ├── CardEditorModal.tsx  # Shared movable/resizable editor + Back stack
│       │   ├── SnippetEditor.tsx    # TipTap ProseMirror editor + @ picker + atomic pill NodeView
│       │   ├── EmbeddedTerminal.tsx # xterm.js host (fit BEFORE start + Tokyo Night ANSI)
│       │   ├── ExpandedBrowserChrome.tsx # Toolbar, Find bar, Mobile 390px frame, resize perimeter
│       │   ├── CardTypePickerModal.tsx   # Most Recent + typeahead filter + keyboard nav
│       │   ├── ThemeStudio.tsx      # 3-route studio (Overview / Edit / Browse + My Themes)
│       │   └── HoverDescriptionPopover.tsx
│       └── settings/
│           └── SettingsApp.tsx      # Themes, Shortcut, General (Default Shell / Auto-Paste), Privacy & Import/Export
└── tests/
    ├── unit/                   # Vitest suites (shared logic, persistence, mock Win32, fixtures)
    ├── benchmarks/             # 3,000-card search, DAG expansion, profile switch benchmarks
    └── e2e/                    # Playwright Electron headless launch + core flow smoke tests
```

---

## 2. Process Boundaries, Security & Typed IPC

### 2.1 Process Responsibilities (Single Semantic Mutation Owner)
- **Main Process (`WorkspaceController`) is the Single Semantic Mutation Owner** (1:1 mirror of macOS `CanvasStore`): because Electron runs `overlayWindow` (`OverlayRoot.tsx`) and `settingsWindow` (`SettingsApp.tsx`) in **two separate Chromium renderer processes** alongside the Main-process System Tray, keeping authoritative state in Main eliminates multi-window split-brain desync and ensures `before-quit` flushes the exact latest state synchronously with zero renderer round-trips.
- **Delta Broadcasts Keep 3,000-Card IPC Fast:** Every mutation validates in Main, marks `storeDirty` / `localDirty` for serial background disk writes, and broadcasts a small **semantic delta** (`cardUpserted`, `cardDeleted`, `profileChanged`, `settingsUpdated`, `draftUpdated`) to all open windows (`< 2 KB` per edit; `fullReset` only on initial load or `.summon.json` import).
- **Renderer Process is a Pure Sandboxed UI Mirror:** Never imports `fs`, `child_process`, `node-pty`, or `koffi`. Zustand mirrors Main's state with per-card selectors and owns only ephemeral UI state (active 60/120 Hz drag/resize preview coordinates committed via one IPC call on `pointerup`, hover highlight, search query, active modals).

### 2.2 Core IPC Channel Contract (`src/shared/ipcContract.ts`)
| Domain | Invoke (`renderer → main`) | Push Events (`main → all renderers`) |
| --- | --- | --- |
| **Workspace & Persistence** | `store:getSnapshot`, `store:mutate(cmd)` (typed union: card CRUD / frame / zIndex, profile CRUD / switch, settings / theme updates, draft updates), `store:revealFolder` | `store:delta(event)` (`fullReset` \| `cardUpserted` \| `cardDeleted` \| `profileChanged` \| `settingsUpdated` \| `draftUpdated`), `store:healthChanged` |
| **Overlay & Focus** | `overlay:hide(opts)`, `overlay:openSettings`, `overlay:setAuxiliaryModal(bool)`, `hotkey:register(accel)` | `overlay:shown(workArea, token)`, `overlay:hidden`, `overlay:shiftChanged(bool)`, `system:appearanceChanged` |
| **Clipboard & Auto-Paste** | `clipboard:copySnippetAndDismiss(req)`, `clipboard:writeEditorSelection(req)`, `clipboard:readPastePayload(targetProfileId)` | — |
| **Terminal PTY** | `term:ensureStarted(cardId, cfg, cols, rows)`, `term:runIfIdle(cardId, cfg)`, `term:write(cardId, data)`, `term:resize(cardId, cols, rows)`, `term:interrupt(cardId)`, `term:clear(cardId)`, `term:restart(cardId, cfg)`, `term:terminate(cardId)`, `term:listAvailableShells()` | `term:data(cardId, chunk)`, `term:processState(cardId, { running, processName })`, `term:exited(cardId)` |
| **Browser Cards** | `browser:expand(cardId, url, viewportRect)`, `browser:updateBounds(cardId, viewportRect)`, `browser:minimize(cardId)`, `browser:close(cardId)`, `browser:navigate(cardId, input)`, `browser:navAction(cardId, 'back'\|'forward'\|'reload'\|'stop')`, `browser:find(cardId, q, opts)`, `browser:setZoom(cardId, z)`, `browser:setMobile(cardId, bool)`, `browser:print(cardId)`, `browser:screenshot(cardId)`, `browser:clearData()`, `browser:openExternal(url)`, `browser:setOccluded(bool)`, `browser:popupMenu(cardId, anchor)` | `browser:state(cardId, { isAlive, isExpanded, url, title, isLoading, progress, canGoBack, canGoForward, history })`, `browser:toast(cardId, msg)` |
| **Images & Exchange** | `images:pickAndImport()`, `images:getDataUrl(assetId)`, `exchange:export(scope, opts)`, `exchange:pickAndInspectImport()`, `exchange:commitImport(payload, opts)`, `dialog:pickDirectory(defaultPath)` | — |

---

## 3. Subsystem Deep-Dive (Junior-Developer Implementation Blueprint)

### 3.1 Single Instance, Tray & Startup (`src/main/index.ts`)
1. Call `app.requestSingleInstanceLock()` **first** before creating any window (Windows ships a single Direct edition, so Electron's built-in kernel-managed single-instance lock replaces macOS's cross-app `.summon.lock` cleanly with zero stale-lock risk).
   - If `false`: quit immediately; the primary instance's `second-instance` handler fires and calls `overlayWindow.show()` so relaunching Summon from Start Menu / Desktop opens the canvas.
2. **System Tray (`Tray`):** Left-click toggles overlay; right-click shows context menu (`Show / Hide Canvas (Ctrl+Space)`, `Profiles` submenu wired directly to `WorkspaceController`, `Settings…`, `Show App in Taskbar` checkbox, `Quit Summon`).
3. **Launch at Login:** `app.setLoginItemSettings({ openAtLogin, args: ['--launched-at-login'] })`. Suppress initial auto-show ONLY when `--launched-at-login` or `--no-initial-overlay` is present; manual launches show the overlay immediately!
4. **Orderly Quit (`before-quit`):** Unregister global shortcuts → kill all Terminal process trees → close all Browser `WebContentsView`s → flush `WorkspaceController`'s pending `store.json` / `local.json` writes synchronously.

### 3.2 Floating Overlay Window, Multi-DPI & Focus (`src/main/overlayWindow.ts`)
1. **Window Creation (Pre-Warmed Once at Startup — Keeps Summon `< 150 ms`!):**
   - `new BrowserWindow({ show: false, frame: false, transparent: true, hasShadow: false, resizable: false, movable: false, minimizable: false, maximizable: false, fullscreenable: false, skipTaskbar: !local.showInDockOrTaskbar, alwaysOnTop: true, backgroundColor: '#00000000' })`.
   - Call `win.setAlwaysOnTop(true, 'screen-saver')` and `win.setVisibleOnAllWorkspaces(true)` so it floats over borderless full-screen apps and active Windows Virtual Desktops without switching desktops.
   - Load renderer once at boot and wait for `ready-to-show` while hidden (`opacity = 0`) so there is **zero white flash** on first summon!
2. **Summon Sequence (`showOverlay()`):**
   - Step 1: Capture `previousHwnd = win32.getForegroundWindow()` (ignoring Summon's own windows) **before** showing the overlay!
   - Step 2: Resolve pointer monitor: `const display = screen.getDisplayNearestPoint(screen.getCursorScreenPoint())`. Use `display.workArea` (DPI-independent DIP coordinates excluding Taskbar!).
   - Step 3: Call `win.setBounds(display.workArea, false)` (fix per-monitor DPI snap by calling `setBounds` twice if moving across differently scaled displays — a well-known Electron multi-DPI Windows quirk!).
   - Step 4: Send `overlay:shown(workArea, invocationToken)` to renderer and clear any stray focused element (`document.activeElement?.blur()`).
   - Step 5: Present with `win.show()` + `win.focus()` and smooth **150 ms** CSS opacity fade-in (`0 ms` when Windows `systemPreferences.getAnimationSettings().shouldRenderRichAnimation === false` / `prefers-reduced-motion: reduce`).
   - Record `lastShownAt = performance.now()` (300 ms grace period against spurious initial blur).
3. **Deliberate App-Switch Dismissal (`blur` event):**
   - Ignore `blur` during the 300 ms grace period, or when `isAuxiliaryModalOpen` is true (native File/Folder dialog, Print dialog, Settings window, or an active Browser OAuth popup window owned by Summon!).
   - Otherwise hide overlay cleanly with `restorePreviousFocus: false` so the user stays in whichever app they clicked!
4. **Live `Shift` Tracking:** Track `keydown`/`keyup` for `Shift` inside the renderer (plus window blur reset) to toggle 16-pt grid guides mid-drag/resize even while the pointer is stationary.
5. **11-Tier Innermost-First `Escape` Stack:** Mirrors `CanvasStore.handleEscapeKey()` 1:1 in `useCanvasStore.ts`. **Critical guard:** if `document.activeElement` is inside `.xterm` (Terminal card or Editor terminal), `Escape` returns early and passes straight to the PTY!

### 3.3 Win32 Native Bridge & Auto-Paste (`win32Native.ts` + `autoPasteService.ts`)
Wrapped behind `WindowsNativeBridge` (`koffi` loading `user32.dll`, `kernel32.dll`, `advapi32.dll`):
1. **`getForegroundWindow(): bigint`:** `user32.GetForegroundWindow()`.
2. **`isWindowElevated(hwnd: bigint): boolean`:**
   - `GetWindowThreadProcessId(hwnd, &pid)` → `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid)` → `OpenProcessToken(hProc, TOKEN_QUERY, &hToken)` → `GetTokenInformation(hToken, TokenElevation, &elevated, 4, &len)`.
   - Close handles in `finally`. If `OpenProcess` returns `ERROR_ACCESS_DENIED` (`5`), treat as **elevated (`true`)** (safer default—triggers the clean fallback toast instead of silently dropping `Ctrl+V`!).
3. **`restoreForegroundWindow(hwnd: bigint): boolean`:** `SetForegroundWindow(hwnd)` (only if `IsWindow(hwnd)` is true and `hwnd !== overlayHwnd`).
4. **`sendCtrlV(): boolean`:** `SendInput` with 4 `INPUT` keyboard structs (`VK_CONTROL` down → `'V'` down → `'V'` up → `VK_CONTROL` up, waiting ~40 ms after focus restore).
5. **`getClipboardSequenceNumber(): number`:** `user32.GetClipboardSequenceNumber()` (zero-argument DWORD call used by `clipboardService.ts` to detect any external clipboard write cleanly without custom clipboard formats).
6. **Auto-Paste Flow (`copySnippetAndDismiss`):**
   - Write resolved plain text via `clipboard.writeText(text)` (UTF-8 `\n`).
   - If `skipAutoPaste` (`Alt+Click`) or `!local.autoPasteEnabled`: fade out (`125 ms`) and restore focus. Done.
   - Else (`autoPasteEnabled == true`):
     - Fade out briskly (`75 ms`, or `0 ms` under Reduce Motion) and call `win.hide()`.
     - Check race guard: if user re-summoned during fade-out, abort!
     - Restore focus to `previousHwnd`.
     - If `isWindowElevated(previousHwnd)` is `true` → **do NOT call `sendCtrlV()`**; instead display `elevatedToastWindow` (a frameless `focusable: false`, `skipTaskbar: true`, `alwaysOnTop: true`, click-through `setIgnoreMouseEvents(true)` frosted pill anchored bottom-center `48 px` above `workArea.height`) for **2,500 ms**: **`Copied — press Ctrl+V to paste`** · *Target window is running as Administrator*.
     - Else wait `45 ms` for Windows focus handoff and dispatch `sendCtrlV()`.

### 3.4 Terminal Cards: ConPTY, Per-Card Shell Selector & Process Detection (`terminalManager.ts` + `EmbeddedTerminal.tsx`)
1. **Dynamic Shell Discovery (`listAvailableShells()`):**
   - Cached on demand (refreshed when Settings or Terminal card editor opens):
     - `powershell`: probe `pwsh.exe` in `PATH` and `%ProgramFiles%\PowerShell\7\pwsh.exe` (falls back to `powershell.exe` if PowerShell 7 isn't installed).
     - `windows-powershell`: `%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe`.
     - `wsl` + dynamic distros: run `wsl.exe -l -q` (timeout `1500 ms`, decode UTF-16LE, strip NULs & blank lines) → emit `"wsl"` (`WSL (Default Distro)`) first, followed by `"wsl:<DistroName>"` for each installed distro!
     - `git-bash`: probe `%ProgramFiles%\Git\bin\bash.exe` and `%LocalAppData%\Programs\Git\bin\bash.exe`.
     - `cmd`: `%ComSpec%` / `cmd.exe`.
2. **Exact Frame-First Sizing & ANSI Palette (Prevents macOS Past Wrapping Bug!):**
   - `EmbeddedTerminal.tsx` mounts `@xterm/xterm` inside a padded dark container (`padding: 6px 8px` on card, `8px 10px` in editor, uniform `11.5px` monospace font `'Cascadia Mono', 'Consolas', monospace`).
   - Apply the exact Tokyo Night / One Dark Pro 16-color ANSI palettes matching `TerminalSessionManager.swift`:
     - **Dark (`background: #161821`, `foreground: #E0E8F7`, `cursor: #7AA3F7`):** `[#24283B, #F7768E, #9ECE6A, #E0AF68, #7AA2F7, #BB9AF7, #7DCFFF, #C0CAF5]` (normal 0–7) and `[#565F89, #FF899D, #B9F27C, #FFC777, #89B4FA, #D0B3FF, #9AE6FF, #ECF0FF]` (bright 8–15).
     - **Light (`background: #F7F7FA`, `foreground: #1C2129`, `cursor: #2E59B8`):** `[#24292F, #CF222E, #116329, #9A6700, #0969DA, #8250DF, #1B7C83, #57606A]` (normal 0–7) and `[#6E7781, #E5534B, #2DA44E, #BF8700, #218BFF, #A475F9, #3192AA, #24292F]` (bright 8–15).
   - A `ResizeObserver` runs `fitAddon.fit()` to measure exact `(cols, rows)` **before** calling `term:ensureStarted(cardId, cfg, cols, rows)`—guaranteeing exact ConPTY columns/rows on frame 1!
   - Re-attaching the same `cardId` between canvas card and Card Editor reuses the live Main-process PTY (`term:ensureStarted` returns recent scrollback replay buffer cleanly without restarting the shell!).
3. **Always-`cd` + Idle-Only Execution (`term:runIfIdle`):**
   - Synchronously checks live process state first; if `running == true`, returns no-op immediately!
   - Uses `TerminalPathNormalizer.buildRunCommand(shellKind, effectiveDir, command)`:
     - PowerShell: `Set-Location -LiteralPath '<dir>'; if ($?) { <cmd> }\r` (escaping `'` as `''`).
     - WSL: translates `C:\...` → `/mnt/c/...`, sends `cd '<dir>' && <cmd>\r` (escaping `'` as `'\''`).
     - Git Bash: `cd '<dir>' && <cmd>\r`.
     - CMD: `cd /d "<dir>" && <cmd>\r`.
4. **Hybrid OS-Level Running Process Detection (400 ms poll only for active started sessions):**
   - **Native Windows Shells (`pwsh`, `powershell`, `cmd`, `git-bash`):** Call `win32.listDescendantProcesses(shellPid)` via `CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0)` walking parent PIDs, filtering out ConPTY host plumbing (`conhost.exe`, `OpenConsole.exe`). If any descendant exists → `running = true, processName = firstDescendant.exeName` (stripped of `.exe`).
   - **WSL Shells (`wsl`, `wsl:<distro>`):** Because Linux processes live inside the WSL2 VM outside Win32's process table, inject a minimal non-intrusive **OSC 633 shell integration hook** (`EXP-W1-WSL-PROC`, see §5) emitting `\x1b]633;C;<cmd>\x07` on `preexec` and `\x1b]633;D\x07` on `precmd`, parsed cleanly by `terminalManager.ts` from the PTY byte stream without spawning extra `wsl.exe` processes!
5. **Process Tree Teardown:** On Restart / Card Delete / Profile Delete / Quit, run `taskkill /PID <shellPid> /T /F` (async with 2 s timeout) so dev servers (`node`, `vite`, `python`) never leak as orphan processes.
6. **Windows Terminal Keybindings:** In `xterm.attachCustomKeyEventHandler`:
   - `Ctrl+Shift+C` → copy selection, return `false`.
   - `Ctrl+Shift+V` → read clipboard & paste via `term.paste(...)`, return `false`.
   - `Ctrl+C` → if `term.hasSelection()` AND `local.terminalCtrlCCopiesWhenSelected`: copy selection, clear selection, return `false`; otherwise return `true` (sends `\x03` `SIGINT`!).
   - `Escape`, `Enter`, `Space`, arrows, `Tab` → stop propagation so overlay shortcuts never hijack terminal input!

### 3.5 Browser Cards: `WebContentsView`, OAuth Popups & Z-Order (`browserManager.ts`)
1. **Persistent Shared Cookie Partition:** Every Browser card's `WebContentsView` uses `webPreferences: { partition: 'persist:summon-browser', contextIsolation: true, nodeIntegration: false, sandbox: true }`. Stored in `%LOCALAPPDATA%\Summon\Partitions\summon-browser` (strictly local, never exported!).
2. **3-State Lifecycle:**
   - **Closed:** `WebContentsView` destroyed (zero RAM).
   - **Expanded:** Attached to `overlayWindow.contentView.addChildView(view)` with exact inset bounds synced via `browser:updateBounds` during drag/resize (`390px` centered viewport in Mobile Mode with mobile UA string).
   - **Minimized:** Detached via `overlayWindow.contentView.removeChildView(view)` (keeps `WebContents` alive in memory with cookies, DOM, forms, and media running, lighting up the card's glowing globe badge!).
3. **OAuth / SSO Popups vs. `target="_blank"` (`setWindowOpenHandler`):**
   - Look at `details.disposition` and `details.features`:
     - If script-initiated popup (`details.disposition === 'new-window'` with popup `features` OR known OAuth/SSO URLs like `accounts.google.com`, `appleid.apple.com`, `github.com/login/oauth`, `login.microsoftonline.com`, `/oauth`, `/authorize`): return `{ action: 'allow', createWindow: (opts) => spawnLinkedPopupWindow(opts, overlayWindow, session) }` (a `520 × 680` child `BrowserWindow` with `parent: overlayWindow`, `alwaysOnTop: true`, sharing `persist:summon-browser` so `window.opener.postMessage` completes sign-in and auto-closes!).
     - For standard `target="_blank"` navigation links: call `view.webContents.loadURL(details.url)` and return `{ action: 'deny' }` so links stay cleanly inside the card!
4. **Native Z-Order Protection (Solves Chromium Child-View Occlusion!):**
   - Whenever the Card Editor, Theme Studio popover, Card Type Picker, or any modal opens above an Expanded Browser Card, renderer calls `browser:setOccluded(true)`: Main attempts a fast bitmap snapshot (`capturePage()`, bounded by a **`50 ms` timeout** falling back cleanly to a solid themed placeholder so a stalled webpage can never delay modal opening!) and temporarily removes the `WebContentsView` child until `browser:setOccluded(false)` restores it seamlessly!
   - The Browser card's **`•••` settings menu** renders via a native Electron `Menu.popup()` (or tiny frameless popup `BrowserWindow({ parent: overlayWindow })` for the inline Zoom `– 100% +` stepper row) so it floats crisply **above** the `WebContentsView` with zero clipping!
5. **All Toolbar & Menu Features:** Back/Forward/Reload/Stop, smart URL/search resolver (`localhost` → `http://`, bare host → `https://`, text → Google search), `webContents.findInPage`, `webContents.setZoomFactor(0.5..2.5)`, `webContents.print()`, `webContents.capturePage()` → `clipboard.writeImage()`, `navigationHistory.getAllEntries()`, `session.clearStorageData()` (after confirmation modal!), and `shell.openExternal()` for `↗`.

### 3.6 Snippet Editor: TipTap `@` Mention Pills & Safe Internal Clipboard (`SnippetEditor.tsx`)
- **Custom ProseMirror Node (`cardReference`):** `{ group: 'inline', inline: true, atom: true, selectable: true, attrs: { occurrenceId, targetCardId } }`.
  - Renders an atomic React `NodeViewWrapper` pill displaying live `card.title` + `embeddedReferenceSubtitle`, hover target highlight (`setHighlightedCardId`), and clickable `✎` button that pushes `{ cardId, profileId, caretLocation: editor.state.selection.from }` onto `editorBackStack`!
- **Lossless Serialization (`segmentsToDoc` / `docToSegments`):** Exact 1:1 round-trip between `ContentSegment[]` (`{ type: 'text', text }` | `{ type: 'reference', reference: { occurrenceId, targetCardId } }`) and ProseMirror paragraphs (`\n` joins paragraphs cleanly with zero trailing-newline drift).
- **`@` Trigger & `@@` Escape:** Custom ProseMirror plugin opens `AtMentionPicker` anchored to `editor.view.coordsAtPos(from)`; typing a second `@` immediately after `@` deletes the trigger and inserts literal `@`; uses the exact `searchEngine.ts` 3-tier ranking and disables self/cycle targets with explicit reasons.
- **Process-Private Internal Copy/Paste (`clipboardService.ts` — Zero Custom Clipboard Quirk!):**
  - Calling `clipboard.writeText()` followed by `clipboard.writeBuffer()` in Electron on Windows clears the first format. Instead, on `Ctrl+C` / `Ctrl+X` inside the editor, Main writes plain resolved text via `clipboard.writeText(plainText)` and records `{ clipboardSeq: win32.getClipboardSequenceNumber(), plainTextSha256, profileId, segments }` **purely in Main-process RAM** (never exposed on the OS clipboard, making external spoofing impossible).
  - On `Ctrl+V`, Main checks `win32.getClipboardSequenceNumber() === stored.clipboardSeq && sha256(clipboard.readText()) === stored.plainTextSha256 && targetProfileId === stored.profileId` plus `ReferenceGraph.validateSegments` → pastes live chips if valid, otherwise pastes `clipboard.readText()` as plain text. `Ctrl+Shift+V` always pastes plain text.

### 3.7 Zero-Dependency Label Image Sanitizer (`src/main/persistence/imageAssetStore.ts`)
- Validate raw byte size (`≤ 25 MB`) and parse image header dimensions in pure TypeScript (PNG IHDR, JPEG SOF, GIF, WebP VP8/VP8L/VP8X, BMP) **before** decoding pixels—rejecting unknown magic bytes, dimensions `> 16,384 px`, or total pixels `> 64,000,000` (pixel-bomb defense matching macOS `ImageAssetStore.swift`).
- Decode and re-encode via Electron's built-in `nativeImage.createFromBuffer(buf)` → resize proportionally if `max(w, h) > 1024` → `.toPNG()` (strips all EXIF/GPS/XMP metadata cleanly with **zero extra C++ image dependency** like `sharp`), then SHA-256 hash into `assets/<sha256>.png` and cap in-memory thumbnail cache at `48 MB` / `256` entries.

### 3.8 Cross-OS Icon Mapping (`src/shared/iconCatalog.ts`)
- Stores the exact existing **142 curated `SymbolCatalog` IDs** (plus 3 card-type badge fallbacks) as the canonical key—**zero migration needed for existing macOS `store.json` files**—and maps every single ID 1:1 to a tree-shaken `lucide-react` component across all 9 categories (`Writing`, `Code`, `Research`, `Planning`, `People`, `Personal`, `Communication`, `Media`, `Tools`).
- Unknown/future macOS-only SF Symbol strings render the card type's default Lucide badge (`Copy`, `Terminal`, `Globe`) while preserving `card.symbolName` untouched in JSON!

---

## 4. Past-Bug Prevention & Performance Guardrails

Every major bug previously solved on macOS is structurally prevented in `windows/`:

| Past macOS Issue Solved | How `windows/` Prevents It Structurally |
| --- | --- |
| **Giant focus ring / leaked click bounds (`.position` bug)** | Cards use `position: absolute; left: 0; top: 0; transform: translate3d(x, y, 0); width; height;` with `outline: none` on pointer focus (`:focus-visible` ring only). |
| **Flickering 8-edge resize cursors** | Zero hover `scale()` transform on cards; 8 fixed `8px` edge strips + `14px` corner strips with native CSS directional cursors (`ew-resize`, `ns-resize`, `nwse-resize`, `nesw-resize`). |
| **Frame-1 Terminal wrapping / clipped prompts** | `ResizeObserver` + `fitAddon.fit()` computes exact `(cols, rows)` inside padded inner bounds **before** spawning `node-pty`; uniform `11.5px` font avoids mid-session font-reset bugs. |
| **Terminal click skipping `cd`** | `term:runIfIdle` ALWAYS emits shell-safe `cd` + command whenever `effectiveDir` is non-empty and `running == false`. |
| **Grayed-out folder/file dialogs behind overlay** | Main process passes `overlayWindow` as modal parent to `dialog.showOpenDialog(overlayWindow, ...)` with `isAuxiliaryModalOpen = true` so blur dismissal never triggers. |
| **Summon tint flash** | Overlay `BrowserWindow` pre-loads once at startup (`show: false`), updates bounds & theme classes before `show()`, and fades opacity smoothly from `0 → 1`. |
| **60 Hz drag re-rendering 150 cards** | Each `DedicatedCard` subscribes via Zustand `useCanvasStore(s => s.cardsById[cardId])`; active drag/resize coordinates stay in component-local state until pointer-up; Shift grid guides live in an isolated `<canvas>` layer. |
| **3,000-card `@` search & DAG explosion** | Per-profile cached NFD-folded search index (`< 15 ms` target at 3,000 cards) + iterative DFS resolver with `50 MB` UTF-8 cap + `AbortSignal` cancellation on profile switch / dismiss. |
| **Dual-instance `store.json` corruption & multi-window desync** | `app.requestSingleInstanceLock()` prevents duplicate instances; Main-process `WorkspaceController` is the single mutation owner broadcasting small delta events to Overlay + Settings + Tray; serial background atomic writes (`temp → fsyncSync → .bak → renameSync`). |

---

## 5. Isolated Experiments (Must Be Benchmarked Before/After in Isolation)

Per Summon's engineering standard, three platform-sensitive mechanisms carry real Windows hardware/OS risk and MUST be validated as isolated experiments before locking into production:

### `EXP-W2-BLUR` — Windows Dynamic Behind-Overlay Backdrop Blur (Phase W2)
- **Risk:** Windows 11 DWM Acrylic (`backgroundMaterial: 'acrylic'`) suffers focus-loss grey-out and lacks variable blur radius for `Soft Mist` (`~8 px`) vs. `Cinema Bokeh` (`~42 px`), whereas continuous `desktopCapturer` polling destroys FPS and CPU.
- **Experiment Setup (Isolated Behind a Feature Flag in Phase W2; Phase W1 Ships Zero-Risk Transparent Scrim):**
  - **Candidate A (DWM Acrylic + CSS Overlay):** Apply native `setBackgroundMaterial('acrylic')` (Win11) / `SetWindowCompositionAttribute` `ACCENT_ENABLE_ACRYLICBLURBEHIND` (Win10) layered with CSS saturation/grain/tint overlays.
  - **Candidate B (One-Shot Summon-Time Monitor Snapshot + GPU CSS Filter):** Capture **one single** frame of the target monitor right as the summon hotkey fires (using `DXGI` / `desktopCapturer` — **zero polling while open!**) and apply hardware-accelerated CSS `filter: blur(Npx) saturate(M)` + optional etched-grain overlay behind the cards.
- **Pass/Fail Acceptance Gates (Measured on Real Windows 10 & 11 Multi-DPI Hardware):**
  - Summon-to-interactive p95 latency MUST stay **`< 150 ms`** (including capture/composition).
  - `0 px` visual offset at `100%`, `125%`, `150%`, and `200%` display scaling.
  - Zero black/white flash on summon, dismiss, or opening Settings/OAuth popups.
  - Visually distinct appearance across all 6 `BackdropBlurStyle` presets (`None`, `Clear Frost`, `Vibrant Glass`, `Soft Mist`, `Cinema Bokeh`, `Etched Glass`).

### `EXP-W1-WSL-PROC` — WSL2 Running-Process Detection via OSC 633 Shell Integration
- **Risk:** `CreateToolhelp32Snapshot` cannot see Linux child processes inside WSL2's Hyper-V VM; injecting `preexec`/`precmd` into user shells can occasionally interact with custom prompts (Powerlevel10k, Starship, Oh My Zsh).
- **Experiment Setup (Isolated to WSL Shell Launch Path):** Launch `wsl.exe` with an opt-in lightweight `PROMPT_COMMAND` / zsh `preexec`+`precmd` hook emitting `\x1b]633;C;<cmd>\x07` and `\x1b]633;D\x07`, tested against default bash, zsh + Oh My Zsh, Powerlevel10k, and Starship on real Windows 11 WSL2 Ubuntu.
- **Pass/Fail Gate:** Running `npm run dev`, `claude`, and `sleep 5` toggles the glowing badge on within `500 ms` and off within `500 ms` on exit/`Ctrl+C`, with **zero** visible prompt corruption or extra escape characters printed.

### `EXP-W1-XTERM-RENDERER` — `xterm.js` Canvas vs. WebGL Addon With Multiple Live Mini-Terminals
- **Risk:** Chromium caps concurrent WebGL contexts (often ~8–16 per page); spawning 6+ simultaneous interactive mini-terminals on one canvas with `@xterm/addon-webgl` could evict earlier contexts and blank terminals.
- **Experiment Setup:** Benchmark 1 vs. 6 simultaneous interactive mini-terminals streaming `git log` / build output using default Canvas/DOM renderer vs. WebGL addon.
- **Pass/Fail Gate:** Zero blanked terminals at 8 concurrent mini-terminals, `< 20 MB` incremental renderer RAM per mini-terminal, and 60 FPS card drag/resize smoothness; default to Canvas renderer unless WebGL passes context-pooling stress testing cleanly.

---

## 6. Phased Implementation Roadmap (Junior-Developer Sequence)

### Phase W1 — Daily-Driver Core (`WIN01`)
1. **Scaffold & Pure Domain (`windows/src/shared/` + `tests/unit/`):** Initialize Vite + Electron + React + Vitest; port & unit-test `types`, `geometryAdapter`, `searchEngine`, `referenceGraph`, `referenceResolver`, `terminalPathNormalizer`, `colorPalette`, `themes` (core Light/Dark + 18-theme WCAG AA test!), and `iconCatalog` (126 Lucide mappings) against `shared/test-fixtures/`. *(100% runnable & verifiable on macOS or Windows before touching Win32!)*
2. **Persistence & `.summon.json` (`src/main/persistence/`):** Implement atomic `store.json` + `local.json` split, `.bak` recovery, `ImageAssetStore` pixel-bomb sanitizer, and `workspaceExchange` (`STO03` + `STO04` parity).
3. **Overlay, Hotkey, Tray & Win32 Bridge (`src/main/`):** Implement `workspaceController` (single semantic mutation owner + delta broadcasts), `overlayWindow`, `hotkeyManager` (`Ctrl+Space` + conflict detection), `Tray`, `win32Native` (`koffi` behind mockable interface), `autoPasteService` + `elevatedToastWindow`, and `clipboardService` (Main-RAM fragment + `GetClipboardSequenceNumber()`).
4. **Canvas, Profiles, Master List & Card Type Picker (`src/renderer/`):** Implement Zustand store, 10 isolated layers, 8-edge resize + 16-pt Shift snap, non-destructive multi-DPI clamping, header-only cards + hover descriptions, Master List (`@tanstack/react-virtual`), Profile CRUD, and Card Type Picker.
5. **Snippet Editor (`SnippetEditor.tsx`):** TipTap ProseMirror editor with atomic `cardReference` NodeView, `@` picker + `@@` escape, Back stack + caret restore, live **Used by** backlinks, deletion guard, `Alt+Click` copy-without-auto-paste.
6. **Terminal Cards (`terminalManager.ts` + `EmbeddedTerminal.tsx`):** `node-pty` ConPTY, dynamic shell discovery (`pwsh` / `powershell` / WSL distros / Git Bash / `cmd`), always-`cd`, `CreateToolhelp32Snapshot` + `EXP-W1-WSL-PROC`, interactive card mini-terminal + seamless editor handoff, Tokyo Night ANSI palette.
7. **Browser Cards (`browserManager.ts` + `ExpandedBrowserChrome.tsx`):** `WebContentsView` (`persist:summon-browser`), 3-state lifecycle, `↗` Open in System Browser, OAuth linked popup window, z-order occlusion swap, Find, Zoom, Mobile 390px view, Screenshot, Print, History, Clear browsing data confirmation.
8. **Settings Window:** Appearance (System/Light/Dark + core themes), Shortcut recorder, General (Launch at Login, Show in Taskbar, Auto-Paste, Global Default Shell, Ctrl+C copy-when-selected), Privacy & Storage (`Reveal in Explorer`, `.summon.json` Export/Import preview modal).

### Phase W2 — Full Visual Craft & Theme Studio Parity (`WIN02` / `THM04`)
1. Port all 18 dual-mode themes (4 categories), all 7 surface material CSS/SVG treatments (`Clear Glass` through `CRT Phosphor`), and full 3-route `ThemeStudio` (`Overview` / `Edit` / `Browse` + `My Themes` CRUD + live HUD quick-switcher popover).
2. Run isolated `EXP-W2-BLUR` experiment on Windows 10 & 11 and ship the winning behind-overlay blur implementation across all 6 `BackdropBlurStyle` presets + Blur Strength + independent Light/Dark tint sliders.
3. Wire Reading Text Scale (`1.0×` / `1.18×` / `1.36×`), Windows Transparency Effects & Animation Effects listeners, and Windows High Contrast border/opacity enhancement.

### Phase W3 — Distribution & Cloud Sync Integration (`WIN03` / `SYN03`–`SYN04`)
1. Configure `electron-builder.yml` for a code-signed user-level NSIS installer (Azure Trusted Signing — SmartScreen-clean) + `electron-updater`.
2. Harden multi-DPI (`100%`/`150%`/`200%`) and Windows Virtual Desktop edge cases.
3. Wire Windows client into [Personal Cloud Sync & Version History](../features/sync/README.md) (`getsummon.app` API, system-browser PKCE OAuth for Google & Sign in with Apple via `summon://auth/callback` / loopback, Windows DPAPI / `safeStorage` credential persistence, OS-neutral `This PC` device registration).

---

## 7. Verification Plan (Agent-Verifiable vs. Physical Windows Hardware)

### Agent-Verifiable Automated Checks (Run on Every Change)
- [x] `vitest` unit suite: `geometryAdapter`, `searchEngine`, `referenceGraph`/`referenceResolver`, `terminalPathNormalizer`, `colorPalette` + 18-theme WCAG 2.1 AA audit, `iconCatalog` (all 142 macOS `SymbolCatalog.swift` IDs verified 1:1 against `ICON_REGISTRY`), `storePersistence` + unified `SummonSqliteStore` live `WorkspaceController` WAL cutover (Basic plan caps, Version History restore, 30-day Trash restore, Activity Log, `sync_outbox`, custom theme CRUD), `imageAssetStore`, `workspaceExchange` (all 7 `.summon.json` cross-OS fixtures), `EXP-W2-BLUR` filter specs, `WindowsUpdateService`, and mock `WindowsNativeBridge` Auto-Paste/UIPI/process-tree/OSC 633 tests (**31/31 passing across 5 files**).
- [x] `vitest` 3,000-card performance benchmark: warm `@` search **2.62 ms** (`< 100 ms`), cold search **22.22 ms** (`< 150 ms`), nested `> 1 MB` resolution **12.23 ms**, profile switch **0.21 ms** (`< 200 ms`), 250-card chain import inspection **3.73 ms**.
- [x] `tsc --noEmit` strict TypeScript check (0 errors) + production Vite/Electron bundle build (`dist/` + `dist-electron/main.cjs` + `dist-electron/preload.cjs`; `electron-builder.yml` unpacks `node-pty` & `koffi` and registers `summon://`).
- [ ] Playwright Electron E2E smoke test: app boots cleanly, creates all 3 card types, edits `@` reference, exports/imports `.summon.json`, verifies zero console/uncaught errors.

### Physical Windows 10/11 Human Verification Gates
- [ ] **Overlay & Multi-DPI:** Summon (`Ctrl+Space`) on mixed-DPI dual monitors (`100%` + `150%`/`200%`), across Windows Virtual Desktops, and over maximized/borderless full-screen apps (`< 150 ms`, zero white flash).
- [ ] **Auto-Paste & UIPI:** Verify `Ctrl+V` lands cleanly in VS Code, Windows Terminal, Chrome, and Slack; verify targeting an **elevated Administrator PowerShell** copies to clipboard, restores focus, and shows the silent click-through bottom pill toast for 2.5 s.
- [ ] **Live Terminals:** Test PowerShell 7, Windows PowerShell, Git Bash, CMD (`cd /d D:\...`), and WSL2 (`EXP-W1-WSL-PROC` with `npm run dev` and `claude`), confirming always-`cd`, idle-only click lock, live glowing badge, interactive card mini-terminal, and zero leaked child processes on Quit.
- [ ] **Live Browser Cards:** Test persistent sign-in + **Google/GitHub OAuth popup** inside a Browser card, Minimize/re-expand, `↗` Open in System Browser, Mobile 390px mode, screenshot-to-clipboard, and Clear browsing data confirmation.
- [ ] **Cross-OS Transfer:** Export real macOS `.summon.json` → import on Windows PC → verify all cards, `@` chains, label PNGs, custom themes, and missing-path amber override UI.
- [ ] **Phase W2 Visual & Phase W3 Installer:** Execute `EXP-W2-BLUR` gate on Windows 10/11; verify SmartScreen-clean signed NSIS install & auto-update.

---

## 8. Companion macOS Parity Follow-Ups (Tracked Without Bloat)

While auditing macOS against the finalized cross-platform specs, two small macOS-side gaps surfaced that keep macOS 100% consistent with Windows — **both completed and verified on November 30, 2026** ([docs/maintainers/TODO.md](../maintainers/TODO.md)):
1. **macOS Browser OAuth Popups & Clear-Data Confirmation (`GEN04` — done):** Updated `Summon/Engine/BrowserSessionManager.swift` (`webView(_:createWebViewWith:for:windowFeatures:)`) so JS-initiated OAuth/SSO/sized popups open in a linked floating `NSPanel` sharing `WKWebViewConfiguration` (preserving `window.opener`), and added confirmation prompts before **Clear browsing data** in `ExpandedBrowserCardView.swift` and `SettingsView.swift`.
2. **macOS `Option+Click` Copy-Without-Auto-Paste (`GEN05` — done):** Propagated `skipAutoPaste` via `NSEvent.modifierFlags.contains(.option)` on Snippet card activation across `CanvasStore`, `OverlayWindowController`, `DedicatedCardView`, `MasterListView`, and `CardEditorView`.
