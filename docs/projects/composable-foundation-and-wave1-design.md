# Technical Design: Shared Polymorphic Schema & Wave 1 Multipliers (Inline Placeholders, Hold-to-Peek, Pinning, Auto-Switch & Quick-Jump)

| Status | Current progress | Last updated |
| --- | --- | --- |
| Not started | Technical architecture complete across shared SQLite/Postgres/sync schema, inline merge-tag parser & filler, non-activating `550 ms` Hold-to-Peek, Tear-Off Pinning, App Auto-Profile Switching, and Quick-Jump; awaiting Wave 1 implementation go-ahead. | 2026-12-02 |

## Maintained records

- **MVP Rollout Sequence:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md) *(Wave 1)*
- **Implementation & TODOs:** [Open-Source & Expansion Tracker](../maintainers/open-source-and-v2-expansion.md) (`EXP00`, `EXP01`, `EXP08a`)
- **Companion Wave Designs:** [Wave 2: AI & Agents Design](ai-agents-and-wave2-design.md) · [Wave 3: Workbench Cards, Zones & Billing Design](workbench-cards-and-wave3-design.md)
- **Canonical Feature Specs:** [Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md) · [Composable Card Outputs](../features/composition/composable-outputs-and-token-metrics.md) · [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md) · [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md)
- **Existing Architecture Owners:** [Personal Cloud Sync & SQLite Design](personal-cloud-sync-design.md) · [Windows Direct Parity Design](windows-direct-parity-design.md)

---

## 1. Architectural Principles & Anti-Bloat Rules

1. **Zero production users today — update the canonical schema directly (`EXP00`):**
   - Because Summon has zero production users and live AWS RDS has not yet been deployed to external accounts, update `SummonSQLiteStore.swift`, `windows/src/main/sync/sqliteStore.ts`, `backend/migrations/001_initial_schema.sql`, and `shared/sync-contract/sync-wire-v1.schema.json` **directly in place** (with lightweight `ALTER TABLE ... ADD COLUMN` idempotent guards only so local developer `summon.sqlite` stores open cleanly without wiping dev boards). Do **not** build multi-version wire shims or legacy translation layers.
2. **One Polymorphic `type_payload_json` Column Instead of 35+ Nullable SQL Columns:**
   - Core shared card columns (`id`, `profile_id`, `card_type`, `title`, `card_description`, `segments_json`, appearance, `frame_json`, `z_index`) stay flat for `O(1)` indexing; all card-type-specific configurations (`checklist`, `scratchpad`, `file_board`, `launcher`, `macro`, `ai_task`, `ai_chat`) and saved placeholder `presets_json` live in structured JSON columns. Adding or evolving a card type requires **zero** backend SQL migrations, and older clients preserve unknown `card_type` / `type_payload_json` blobs untouched.
3. **Preserve Every Solved `< 150 ms` Performance & Focus Invariant:**
   - **Never steal focus on Peek:** Defer `OverlayPanel.makeKey()` on macOS (and use `BrowserWindow.showInactive()` on Windows) during the initial `0–550 ms` press-and-hold window so peeking never causes cursor blink/blur in the user's active IDE or call window.
   - **Pre-paint profile auto-switching:** Evaluate app bindings synchronously in `O(1)` inside `OverlayWindowController.showOverlay()` *before* `layoutSubtreeIfNeeded()` and `CATransaction.flush()` so frame 1 renders the target profile with zero wrong-profile flash.
   - **Main-thread purity:** All SQLite writes remain batched on `CanvasStorePersistence`'s serial writer queue (macOS) and `WorkspaceController`'s coalesced writer (Windows).

---

## 2. Shared Cross-Wave Schema & Sync Contract (`EXP00` — Implemented First in Wave 1)

### 2.1 Canonical `CardType` Enum (`Summon/Models/Models.swift` & `windows/src/shared/types.ts`)
Expand `CardType` cleanly with an `unknown(String)` fallback wrapper on decode so future card types never fail JSON/SQLite decoding:
- **MVP Active Types (10):** `snippet`, `terminal`, `browser`, `checklist`, `scratchpad`, `file_board`, `launcher`, `macro`, `ai_task`, `ai_chat`.
- **Reserved Post-MVP Cases (Hidden from `CardTypePicker` in MVP):** `reference`, `timer`.

Extend `CardReference` with optional per-occurrence formatting options:
```swift
public struct CardReference: Codable, Equatable, Hashable, Sendable {
    public var occurrenceId: UUID
    public var targetCardId: UUID
    public var options: CardReferenceOptions? // nil for snippet/scratchpad/ai_task; separator for checklist; lineCount + codeFence for terminal
}
```

### 2.2 SQLite Schema Additions (`SummonSQLiteStore.swift` & `windows/src/main/sync/sqliteStore.ts`)
Bump `currentSchemaVersion = 2` (running idempotent `ALTER TABLE` statements when upgrading an existing dev `user_version = 1` file, and including columns directly in fresh `CREATE TABLE` DDL):

```sql
-- 1. Profiles: add cross-OS app-binding rules (`AppBindingRule[]`)
ALTER TABLE profiles ADD COLUMN app_bindings_json TEXT NOT NULL DEFAULT '[]';

-- 2. Cards: add portable Named Presets + polymorphic card-type payload
ALTER TABLE cards ADD COLUMN presets_json      TEXT NOT NULL DEFAULT '[]';
ALTER TABLE cards ADD COLUMN type_payload_json TEXT NOT NULL DEFAULT '{}';

-- 3. Spatial Zones (synced entity `zone` — table created in EXP00 so schema settles once; UI built in Wave 3)
CREATE TABLE IF NOT EXISTS zones (
    id                      TEXT PRIMARY KEY,
    profile_id              TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    title                   TEXT NOT NULL,
    tint                    TEXT NOT NULL DEFAULT 'neutral',
    expanded_frame_json     TEXT NOT NULL,
    collapsed_frame_json    TEXT NOT NULL,
    is_minimized            INTEGER NOT NULL DEFAULT 0,
    minimized_card_ids_json TEXT NOT NULL DEFAULT '[]',
    z_index                 INTEGER NOT NULL DEFAULT 0,
    server_rev              INTEGER NOT NULL DEFAULT 0,
    field_timestamps_json   TEXT NOT NULL DEFAULT '{}',
    created_at_ms           INTEGER NOT NULL,
    updated_at_ms           INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_zones_profile ON zones(profile_id);

-- 4. Strictly Machine-Local Tables & Columns (NEVER synced or exported)
ALTER TABLE local_device_state ADD COLUMN hold_to_peek_enabled     INTEGER NOT NULL DEFAULT 1;
ALTER TABLE local_device_state ADD COLUMN hold_to_peek_ms          INTEGER NOT NULL DEFAULT 550;
ALTER TABLE local_device_state ADD COLUMN peek_shortcuts_by_os_json TEXT NOT NULL DEFAULT '{}';
ALTER TABLE local_device_state ADD COLUMN auto_switch_profiles     INTEGER NOT NULL DEFAULT 1;
ALTER TABLE local_device_state ADD COLUMN restore_pins_on_launch   INTEGER NOT NULL DEFAULT 1;
ALTER TABLE local_device_state ADD COLUMN cached_pro_unlocked      INTEGER NOT NULL DEFAULT 0;

ALTER TABLE card_local_overrides ADD COLUMN working_dir_bookmark_blob BLOB;       -- macOS security-scoped bookmark
ALTER TABLE card_local_overrides ADD COLUMN last_placeholder_values_json TEXT;    -- {"Client Name": "Acme", ...}
ALTER TABLE card_local_overrides ADD COLUMN recent_placeholder_values_json TEXT;  -- {"Client Name": ["Acme", "Globex"]}
ALTER TABLE card_local_overrides ADD COLUMN pinned_state_json TEXT;               -- {isPinned, frame, opacity, clickThrough, hideFromCapture}
```

### 2.3 Postgres & Sync Wire Updates (`backend/` & `shared/sync-contract/`)
1. **`backend/migrations/001_initial_schema.sql`:**
   - Add `app_bindings JSONB NOT NULL DEFAULT '[]'` to `workspaces`.
   - Add `presets JSONB NOT NULL DEFAULT '[]'` and `type_payload JSONB NOT NULL DEFAULT '{}'` to `cards`.
   - Add `zones` table (`id UUID PRIMARY KEY`, `workspace_id UUID REFERENCES workspaces(id) ON DELETE CASCADE`, `owner_user_id UUID REFERENCES users(id) ON DELETE CASCADE`, `title`, `tint`, `expanded_frame JSONB`, `collapsed_frame JSONB`, `is_minimized BOOLEAN`, `minimized_card_ids JSONB`, `z_index INT`, `server_rev BIGINT`, `field_timestamps JSONB`, `deleted_at TIMESTAMPTZ`, `deleted_by_device_id UUID`, `created_at`, `updated_at`).
   - Add `pro_unlocked_permanently BOOLEAN NOT NULL DEFAULT FALSE` and `stripe_pro_payment_intent_id TEXT UNIQUE` to `entitlements` (cleanly decoupling the `$29` one-time Pro unlock from the `$3.99/mo` Cloud Sync subscription!).
   - Add `mime_type TEXT NOT NULL DEFAULT 'image/png'` and `file_ext TEXT NOT NULL DEFAULT 'png'` to `assets` (reusing S3 content-addressed sync for Wave 3 `File Board` vault files).
2. **`shared/sync-contract/sync-wire-v1.schema.json` & `conflictResolver.ts`:**
   - Add `"zone"` to `entityType` (`UPSERT_ORDER`: `workspace: 0, zone: 1, card: 2, custom_theme: 3, preferences: 4, revision: 5, trash: 6`; `DELETE_ORDER` reversed).
   - Add `"presets"` and `"typePayload"` to `cardFieldGroup` (`ALL_CARD_FIELD_GROUPS`), and `"appBindings"` to workspace field groups so editing a card's Saved Presets on Mac merges cleanly with editing its frame or title on Windows.

---

## 3. Generalized `@` Composition Graph & Inline Placeholders (`EXP01`)

### 3.1 Extending `ReferenceGraph` & `ReferenceResolver`
- **Eligible Outbound Reference Carriers (Cards That Reference Others):**
  - `snippet` (`card.segments`), `ai_task` (`aiTaskPayload.promptSegments`), `checklist` (`item.linkedCardId`), and `macro` (`step.targetCardId`).
  - Add helper `Card.allOutgoingReferencedCardIds: [UUID]` in `Models.swift` and `types.ts`. `ReferenceGraph.directParents`, `ReferenceGraph.canReach`, and `CanvasStore.backlinksByTarget` read `card.allOutgoingReferencedCardIds` so **every** referenced card (whether embedded in a Snippet, linked in a Checklist, or invoked by a Macro) automatically gets live **"Used by"** backlinks and Reference-Safe Deletion Guard protection!
- **Eligible Prose `@` Mention Targets (Inside Snippet & `AI Task` Editors):**
  - Filter `AtMentionPickerView` / `SnippetEditor.tsx` strictly to `cardType ∈ {.snippet, .checklist, .scratchpad, .terminal, .ai_task}`.
- **Generalized `ReferenceResolver.resolveCard(...)`:**
  - Pass an immutable `RuntimeOutputSnapshot` alongside `snapshot: [UUID: Card]` containing ANSI-stripped terminal lines (`[UUID: [String]]`) and latest `AI Task` final Markdown (`[UUID: String]`) captured on `@MainActor` before off-thread resolution starts—keeping `ReferenceResolver` 100% pure, synchronous, and thread-safe!

### 3.2 Placeholder Tokenizer & AST (`Summon/Engine/PlaceholderEngine.swift` & `windows/src/shared/placeholderEngine.ts`)
Write a single-pass deterministic scanner (`O(N)` over resolved UTF-8 characters, zero catastrophic backtracking regexes):

1. **Escape Handling:** `\{{` emits literal `{{` and advances 3 bytes. Unclosed `{{` without matching `}}` within `512` chars emits literal text (never fails or corrupts code snippets like C++/Jinja/React `style={{ color: 'red' }}`—note: single-brace `{` is untouched, and unparsed invalid `{{...}}` expressions with newlines or `:` outside known prefixes fall back to literal text!).
2. **Grammar Disambiguation Rule (Preventing React JSX `style={{ top: 0 }}` False Positives!):**
   - A `{{ ... }}` span is parsed as a Summon tag **only** when:
     - Single-line inside `{{ ... }}` (no raw `\n`), AND
     - Trimmed head matches either:
       - Known system token: `clipboard`, `date` / `date:...`, `time` / `time:...`, `datetime`, `active_app`, OR
       - Known typed control prefix: `multiline:`, `select:`, `toggle:`, `toggle+:`, OR
       - Clean identifier/label (`^[A-Za-z0-9_][A-Za-z0-9_ \-/?#]{0,63}`) optionally followed by `=<default>` (where `<default>` itself may contain one nested system token like `{{clipboard}}` or `{{date:+7 days}}`).
     - Anything containing JS object punctuation like `{{ color: 'red', top: 0 }}` (colon not preceded by `date`/`time`/`multiline`/`select`/`toggle`/`toggle+`) is left **100% untouched as literal text** without needing `\{{`!
3. **Graph-Wide Deduplication (`collectInteractivePlaceholders`):**
   - Expand `@` references first into an annotated token stream `[ResolvedPiece]` (`literal(String)` | `placeholder(PlaceholderSpec)`).
   - Group interactive placeholders by **case-sensitive canonical `name`**. First occurrence with explicit type/options defines the control schema; subsequent `{{Name}}` occurrences bind live to the same value slot (`max 50` distinct interactive placeholders).
4. **Value Precedence When Opening the Inline Merge-Tag Filler:**
   1. Active selected **Named Preset** (`CardPlaceholderPreset`: `{ id, name, values: [String: String], isDefaultPreset: Bool }`), if the card defines a default preset;
   2. Else if `rememberLastUsed == true` on the card: `card_local_overrides.last_placeholder_values_json[name]`;
   3. Else the tag's inline default (evaluating nested system tokens like `{{clipboard}}` at open time);
   4. Else `""` (or first `*`-marked option for `select`, `false`/`true` for `toggle`/`toggle+`).

### 3.3 Single-Surface Inline Merge-Tag Filler UI
- **macOS (`Summon/Views/InlineMergeTagFillerPopover.swift`):**
  - Floating themed panel (`minWidth: 420, maxWidth: 640, maxHeight: 520`) anchored beside the clicked card (or centered when triggered via Quick-Jump / Macro).
  - **Header:** Card icon + title, **Preset Switcher** menu pill (`Presets ▾` + `Save Current as Preset…` + `Remember Last Used` toggle), and `Esc` close button.
  - **Body (Single Rendered Flow Surface):** Custom `NSTextView` (`isEditable = false` on surrounding prose literals so the user cannot accidentally delete template text!) embedding interactive `NSTextAttachmentViewProvider` tag pills at each placeholder range:
    - `text` tag: inline pill `NSTextField` auto-sizing to content width (`min 72 pt`), `Tab` / `Shift+Tab` jumps cleanly from pill to pill, `↓` opens recent-values menu (`recent_placeholder_values_json`, last 5), `Enter` submits immediately!
    - `multiline` tag: full-width inline rounded text editor block inside the paragraph flow (`Enter` inserts newline; `⌘Enter` submits).
    - `select` tag: compact inline accent dropdown chip (`NSPopUpButton` / custom menu pill); typing while focused type-matches options or `Space`/`↓` opens options.
    - `toggle` / `toggle+` tag: clickable inline chip (`[+ Unit Tests]` muted strikethrough when OFF → `[✓ Write comprehensive unit tests.]` accent tint when ON).
    - **Live Multi-Occurrence Sync:** Editing `{{Client Name}}` in sentence 1 mutates `fillerState.values["Client Name"]`, instantaneously updating every bound `{{Client Name}}` pill in sentences 3 and 8 in `< 1 ms`!
- **Windows (`windows/src/renderer/overlay/InlineMergeTagFillerModal.tsx`):**
  - Renders the `ResolvedPiece[]` array directly as inline React spans + interactive `<input>` (auto-width via hiddenizer/ch), `<textarea>`, `<select>`/Radix-style menu pill, and toggle `<button>` pills inside one scrollable `white-space: pre-wrap` prose surface, with identical `Tab` cycling, Preset dropdown, and `Enter` / `Ctrl+Enter` submit.

---

## 4. `550 ms` Hold-to-Peek Without Focus Theft (`EXP08a`)

### 4.1 Explicit Overlay Interaction State Machine
Replace the simple `isVisibleInternal: Bool` in `OverlayWindowController.swift` and `overlayWindow.ts` with a 4-state machine:
```text
.hidden
  ──(main hotkey keyDown)──► .pendingTapOrPeek(pressedAt)   [Overlay shown NON-KEY: 0 focus theft!]
       ├──(keyUp before 550 ms)────────────► .interactive   [Calls makeKey() / focus() immediately]
       ├──(550 ms timer fires while held)──► .peeking       [Shows "Peeking · release to hide" HUD pill; stays NON-KEY!]
       │     ├──(keyUp)────────────────────► .hidden        [90 ms fade-out; underlying app never lost focus!]
       │     └──(card click or Tab press)──► .interactive   [Promotes Peek -> normal interactive session; makeKey()]
       └──(card click before 550 ms)───────► .interactive   [Promotes immediately]
```
- **Pressing Main Hotkey When Already `.interactive` or `.peeking`:** Immediately calls `hideOverlay(restorePreviousApp: state == .interactive)` on key-down without entering `.pendingTapOrPeek`.
- **Dedicated Peek Hotkey (Optional, e.g., `⌥Space` / `Alt+Space`):** Jumps straight from `.hidden` to `.peeking` at `0 ms` on key-down and hides on key-up.

### 4.2 OS-Specific Key-Down / Key-Up Plumbing (Zero Extra Permissions!)
1. **macOS (`Summon/App/GlobalHotKeyManager.swift`):**
   - Register **both** `kEventHotKeyPressed` and `kEventHotKeyReleased` in `InstallEventHandler` (`eventTypes` count = `2`)! Carbon delivers `kEventHotKeyReleased` reliably in both `Summon` (App Sandbox) and `SummonDirect` with **zero** Accessibility or Input Monitoring permissions, and suppresses key-repeat `kEventHotKeyPressed` while held.
   - Add an explicit `isHotKeyDown: Bool` guard so duplicate presses without an intervening release are ignored.
   - **Missed Key-Up Watchdog:** While in `.pendingTapOrPeek` or `.peeking`, run a lightweight `200 ms` `Task` checking `CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(shortcut.keyCode))` and `NSEvent.modifierFlags`. If both the key and modifiers are up (e.g., Carbon dropped `kEventHotKeyReleased` during a Space transition), synthesize `handleHotKeyReleased()` so Summon can **never** get stuck in Peek mode.
2. **Windows (`windows/src/main/hotkeyManager.ts` & `win32Native.ts`):**
   - Electron's `globalShortcut.register` fires on key-down and does **not** emit key-up (and may re-fire on OS key-repeat if held!).
   - Extend `WindowsNativeBridge` (`win32Native.ts`) with `isAcceleratorPhysicallyDown(vkModifiers: number[], vkKey: number): boolean` using `user32.dll` **`GetAsyncKeyState(vk) & 0x8000`** (requires zero hooks, zero admin privileges, `< 0.01 ms` per call!).
   - When `globalShortcut` triggers while `.hidden`:
     - Ignore re-entrant `globalShortcut` triggers while `isMainHotkeyHeld === true` (suppressing OS auto-repeat!).
     - Call `win.showInactive()` (NOT `win.show()`, which steals Win32 foreground focus!).
     - Start a `16 ms` `setInterval` polling `win32.isAcceleratorPhysicallyDown(...)` until release (max `30 s` safety ceiling):
       - Released `< holdToPeekMs` (`550 ms` default) → promote to `.interactive` (`win.focus()`).
       - Still held at `550 ms` → send `IPC_CHANNELS.OVERLAY_PEEK_STATE_CHANGED({ peeking: true })` to renderer; when `isAcceleratorPhysicallyDown` turns `false`, fade out and `win.hide()` with zero foreground HWND churn!

---

## 5. Individual Card Tear-Off Pinning (`EXP08a` — Resolves `OQ-FLOW-01` & `OQ-FLOW-02`)

### 5.1 Window Pool & Lifecycle (`PinnedCardsWindowManager`)
- **Cap:** Maximum `6` simultaneously pinned cards (`MAX_PINNED_CARDS = 6`).
- **macOS (`Summon/App/PinnedCardsWindowManager.swift`):**
  - Each pinned card gets a lightweight `PinnedCardPanel: NSPanel` (`styleMask: [.borderless, .nonactivatingPanel, .resizable]`, `level: .floating`, `collectionBehavior: [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]`, `hidesOnDeactivate: false`, `becomesKeyOnlyIfNeeded: true`).
  - **Screen-Sharing Privacy (`OQ-FLOW-02` Resolved):** Each pinned card's hover bar includes `"Hide from screen sharing"`, setting `panel.sharingType = hideFromCapture ? .none : .readOnly` (public `NSWindow.SharingType` API, 100% App Store safe!).
  - **Click-Through Ghost Lock (`OQ-FLOW-01` Resolved):**
    - Toggling Click-Through ON sets `panel.ignoresMouseEvents = true`.
    - Whenever **at least 1** pinned panel has `clickThrough == true`, `PinnedCardsWindowManager` installs `NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .mouseMoved])` + local monitor (both allowed in App Sandbox without Accessibility permissions!). When `NSEvent.modifierFlags.contains(.option)` AND `NSEvent.mouseLocation` lies inside the pinned panel's screen `frame`, temporarily set `panel.ignoresMouseEvents = false` and show an `"Option held — Click-Through paused"` border ring so the user can click Unlock, adjust opacity, drag, or Unpin! Releasing `Option` or moving the cursor out re-engages `panel.ignoresMouseEvents = true`.
    - Guaranteed fallback: `StatusBarController.swift` adds a **`Pinned Cards (N)`** submenu with per-card `Unlock Click-Through`, `Bring to Center`, and `Unpin`, plus `Unpin All`.
  - **Zero-Restart Terminal & Browser Pinning:**
    - Because `TerminalSession.terminalView` (`LocalProcessTerminalView`) and `BrowserSessionManager` (`WKWebView`) live in `CanvasStore` managers independent of SwiftUI view destruction, pinning a Terminal or Browser card detaches its `NSView` cleanly from the canvas slot (which renders a calm `Pinned` placeholder badge) and attaches the **exact same live `NSView`** inside the `PinnedCardPanel`—zero PTY restart, zero web reload!
- **Windows (`windows/src/main/pinnedWindowManager.ts` & `win32Native.ts`):**
  - Each pinned card opens a frameless transparent `BrowserWindow` (`alwaysOnTop: true` `'screen-saver'`, `skipTaskbar: true`, loading `overlay.html?pinnedCardId=<id>`).
  - **Screen-Sharing Privacy (`OQ-FLOW-02`):** Calls `win.setContentProtection(hideFromCapture)` (Electron's native wrapper around Win32 `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)`).
  - **Click-Through Ghost Lock (`OQ-FLOW-01` — Avoiding Electron's UIPI `setIgnoreMouseEvents` Bug):**
    - Add `setWindowClickThrough(hwnd, enabled)` (`GetWindowLongPtrW` / `SetWindowLongPtrW` toggling `WS_EX_TRANSPARENT | WS_EX_LAYERED`) and `getCursorAndAltState()` (`GetCursorPos` + `GetAsyncKeyState(VK_MENU)`) to `win32Native.ts`.
    - While ≥1 pinned window has Click-Through ON, poll `getCursorAndAltState()` every `60 ms`: when `Alt` is held and the cursor is inside the pinned window's DIP bounds, clear `WS_EX_TRANSPARENT` temporarily so the user can click Unlock/Unpin even when an elevated Administrator app is in the foreground!

---

## 6. Context-Aware Auto-Profile Switching & `⌘K` Quick-Jump (`EXP08a`)

### 6.1 Pre-Paint App-Aware Auto-Profile Switching (`< 0.2 ms` Lookup)
- **Data Model (`AppBindingRule` on `Profile`):**
  ```swift
  public struct AppBindingRule: Codable, Equatable, Hashable, Sendable {
      public var canonicalAppId: String?     // e.g. "cursor", "vscode", "figma", "xcode", "chrome", "zoom", "slack"
      public var macBundleIds: [String]      // e.g. ["com.todesktop.230313mzl4w4u92"]
      public var windowsExeNames: [String]   // lowercase e.g. ["cursor.exe"]
      public var displayName: String         // "Cursor"
  }
  ```
  Maintain a curated 25-app static cross-OS dictionary (`CrossPlatformAppCatalog`) so picking `"Cursor"` or `"Figma"` on macOS automatically populates both `macBundleIds` and `windowsExeNames`!
- **macOS Evaluation (`OverlayWindowController.showOverlay`):**
  - Right after capturing `previousFrontmostApp` (line 101) and **before** `store.beginOverlayInvocation(...)` (line 121): pass `previousFrontmostApp?.bundleIdentifier` into `store.applyAutoProfileSwitchIfNeeded(bundleId:)`.
  - If `!store.isProfileLocked` and `settings.autoSwitchProfiles`, look up `bundleId` in a cached `[String: UUID]` dictionary (`bundleIdToProfileId`, rebuilt only when profile bindings mutate). If matched and `!= activeProfileId`, switch `activeProfileId` synchronously **before** `layoutSubtreeIfNeeded()` and `CATransaction.flush()`!
- **Windows Evaluation (`win32Native.ts` + `overlayWindow.ts`):**
  - Add `getForegroundProcessExeName(hwnd: bigint): string | null` to `win32Native.ts` using `GetWindowThreadProcessId` + `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)` + `QueryFullProcessImageNameW` (`kernel32.dll`, `< 0.15 ms`, works even for elevated apps!). Resolve target profile in `WorkspaceController` before sending `OVERLAY_SHOWN`.

### 6.2 Overlay Quick-Jump (`⌘K` / `Ctrl+K`) & `⌘1`–`⌘9` Profile Hotkeys
- **Shortcut Guard:** Inside `OverlayWindowController`'s local `keyDown` monitor (macOS) and `OverlayRoot.tsx` global `keydown` handler (Windows):
  - Check `!isTextInputOrScratchpadFocused && !TerminalSession.isAnyTerminalFocused && !store.browserManager.isAnyBrowserFocused`.
  - `⌘K` / `Ctrl+K` toggles `store.isQuickJumpOpen`.
  - `⌘1`..`⌘9` / `Ctrl+1`..`Ctrl+9` and `⌘[`/`⌘]` switch profiles directly.
- **Quick-Jump Palette (`QuickJumpModalView.swift` / `QuickJumpModal.tsx`):**
  - Reuses `SearchEngine.search(...)` across `Current Profile` (`O(M)` pre-folded cached entries) or `All Profiles` (iterating `searchIndexByProfile` across profiles, `< 12 ms` at 3,000 cards), boosting the last 6 activated card IDs (`recentActivatedCardIds` in RAM) when query is empty.
  - `handleEscapeKey()` layer priority: closes `isAtPickerOpen` / `InlineMergeTagFiller` → `isQuickJumpOpen` → expanded Browser / Quick Chat / Editor → Overlay.

---

## 7. Required Isolated Experiments (Measure Before & After)

| Experiment ID | Hypothesis & Risk Being Tested | Isolated Setup & Pass Criteria |
| --- | --- | --- |
| **`EXP-W1-PEEK-FOCUS`** | Deferring `panel.makeKey()` (macOS) and using `showInactive()` + `GetAsyncKeyState` (Windows) prevents focus bounce/caret interruption in underlying apps while keeping normal `< 550 ms` tap responsiveness `< 150 ms`. | Test over active Neovim terminal, VS Code, Chrome input, and Zoom: (1) `650 ms` hold causes **0** `windowDidResignKey` / `blur` events in target app; (2) `180 ms` tap focuses Summon cleanly so immediate `⌘K` works; (3) holding `3 s` triggers **0** auto-repeat flickers. |
| **`EXP-W1-PIN-PASS`** | `Option`/`Alt` hover modifier reliably unlocks Click-Through pinned windows without getting stuck, including over elevated Windows apps. | Pin card at `70%` opacity with Click-Through ON over VS Code (macOS) and an elevated Administrator PowerShell window (Windows): verify clicks pass through cleanly, holding `Option`/`Alt` while hovering restores hover toolbar within `< 80 ms`, and releasing re-locks cleanly. |
| **`EXP-COMP-INLINE-PERF`** | Rendering 25 inline placeholder pills (with 5 duplicate `{{Client}}` occurrences) inside `InlineMergeTagFiller` types at 60/120 Hz with `< 2 ms` keystroke latency. | Benchmark keystroke update latency in Release (`-O`) on a 4 KB prompt with 25 tags; verify `< 2 ms` main-thread work per character and zero full-canvas SwiftUI/React invalidation. |

---

## 8. Step-by-Step Implementation Order (Junior-Dev Execution Checklist)

1. **Step 1 — Shared Schema & Models (`EXP00`):** Update `Models.swift`, `types.ts`, `SummonSQLiteStore.swift`, `sqliteStore.ts`, `001_initial_schema.sql`, `sync-wire-v1.schema.json`, and `conflictResolver.ts` with `CardType` cases, `CardReference.options`, `presets_json`, `type_payload_json`, `app_bindings_json`, `zones`, and `pro_unlocked_permanently`. Add round-trip unit tests on both OSes.
2. **Step 2 — Placeholder Engine & Inline Merge-Tag Filler (`EXP01`):** Implement `PlaceholderEngine` + golden cross-OS test vectors (`shared/test-fixtures/placeholder-vectors.json` covering `\{{` escapes, JSX `style={{ top: 0 }}` non-triggers, nested `{{Ticket={{clipboard}}}}`, Presets, and `Last Used`). Build `InlineMergeTagFillerPopover.swift` and `InlineMergeTagFillerModal.tsx` and wire into `Snippet`, `Terminal`, and `Browser` activation paths. Run `EXP-COMP-INLINE-PERF`.
3. **Step 3 — `550 ms` Hold-to-Peek (`EXP08a`):** Add `kEventHotKeyReleased` + watchdog in `GlobalHotKeyManager.swift`, `GetAsyncKeyState` poll in `win32Native.ts`/`hotkeyManager.ts`, and the 4-state `.pendingTapOrPeek` machine in `OverlayWindowController`. Run `EXP-W1-PEEK-FOCUS`.
4. **Step 4 — Tear-Off Pinning (`EXP08a`):** Implement `PinnedCardsWindowManager.swift` and `pinnedWindowManager.ts` (`≤ 6` cap, opacity slider, Click-Through + `Option`/`Alt` unlock, screen-capture exclusion, StatusBar/Tray `Pinned Cards` menu, and live `NSView`/`WebContentsView` handoff). Run `EXP-W1-PIN-PASS`.
5. **Step 5 — App Auto-Profile Switching & `⌘K` Quick-Jump (`EXP08a`):** Add `CrossPlatformAppCatalog`, pre-paint `applyAutoProfileSwitchIfNeeded` in `OverlayWindowController`, `ProfileManagementSheet` app-binding picker + HUD `Lock Profile` pill, `⌘1`–`⌘9` hotkeys, and `QuickJumpModalView` / `QuickJumpModal.tsx`. Verify 3,000-card Quick-Jump stays `< 15 ms`.
