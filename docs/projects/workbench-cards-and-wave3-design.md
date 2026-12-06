# Technical Design: Wave 3 Workbench Cards, Spatial Zones, Starter Boards, Open-Source Prep & Billing Switch-On

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Wave 3 (`EXP02`–`EXP04`, `EXP06`, `EXP08b`, `EXP10`–`EXP11`, `OSS01`–`OSS04`) implementation and automated tests are complete across macOS, Windows, Cloudflare Workers + Neon + R2 backend, Lumen web portal, and root OSS governance files (including the December 6 TipTap/ProseMirror rich Scratchpad upgrade, 8 Lumen role Starter Boards, and `1/15` Open-Core + `$29` Pro / `$3.99/mo` & `$36/yr` Cloud Sync billing per [cloud-hosting-and-billing-launch-plan.md](cloud-hosting-and-billing-launch-plan.md)); `OSS05` pre-public audit, remaining `BIL06` live auth/checkout/Neon `002` migration steps, and physical macOS/Windows 10/11 hardware checks remain open. | 2026-12-06 |

## Maintained records

- **MVP Rollout Sequence:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md) *(Wave 3)*
- **Implementation & TODOs:** [Open-Source & Expansion Tracker](../maintainers/open-source-and-v2-expansion.md) (`EXP02`–`EXP04`, `EXP06`, `EXP08b`, `EXP10`–`EXP11`, `OSS01`–`OSS05`) · [Personal Cloud Sync Tracker](../maintainers/personal-cloud-sync.md) (`SYN04`–`SYN06`)
- **Companion Wave Designs:** [Wave 1: Shared Schema & Flow Multipliers](composable-foundation-and-wave1-design.md) · [Wave 2: AI & Agents Design](ai-agents-and-wave2-design.md)
- **Canonical Feature Specs:** [Scratchpad Cards](../features/cards/scratchpad-and-reference-cards.md) · [Checklist Cards](../features/cards/checklist-cards.md) · [File Board Cards](../features/cards/file-board-cards.md) · [Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md) · [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md) · [Onboarding & Starter Boards](../features/workspace/onboarding-and-starter-boards.md) · [Open-Core Tiers & Entitlements](../features/distribution/open-core-tiers-and-entitlements.md)

---

## 1. Architectural Principles & Reuse Strategy

1. **Reuse Existing Engines Instead of Adding Heavy Dependencies:**
   - **Shared Rich Markdown (`Scratchpad` — macOS & Windows):** Reuse `@tiptap/react` + `@tiptap/starter-kit` (already installed in `windows/package.json`) with `@tiptap/extension-link`, `@tiptap/extension-underline`, `@tiptap/extension-task-list`, `@tiptap/extension-task-item`, `@tiptap/extension-table`, and `@tiptap/extension-placeholder` plus our bidirectional GFM codec (`windows/src/shared/scratchpadMarkdownCodec.ts`), shared extension/theme helpers (`scratchpadExtensions.ts`), and CSS (`scratchpadEditor.css`). Windows mounts TipTap directly in React (`ScratchpadCardBody.tsx`), while macOS compiles the exact same TipTap/codec/CSS into a self-contained offline HTML bundle (`Summon/Resources/scratchpad-editor.html` via `scripts/build-macos-scratchpad.mjs`) hosted in a 100% public-API `WKWebView` with strict offline CSP (`default-src 'none'`), `nonPersistent()` website data store, and zero private AppKit APIs or KVC.
   - **`File Board` Managed Vault:** Reuse Summon's existing SHA-256 content-addressed asset store (`assets/<sha256>.<ext>`) and S3 presigned sync pipeline (`backend/src/sync/assetsHandler.ts`) rather than inventing a second blob storage service.
2. **Zero 60/120 Hz Drag Re-Render Storms (`Spatial Zones`):**
   - Dragging a `Spatial Zone` containing 25 cards MUST NOT mutate 25 `Card.frame` entries on every pointer-move tick. Instead, track a single transient `@Observable` / Zustand vector `activeZoneDrag: (zoneId, cardIds: Set<UUID>, delta: CGSize)` applied via GPU `.offset(delta)` / CSS `transform: translate3d(...)`, committing the updated frames to `CanvasStore` / SQLite **once** on `mouseUp`!

---

## 2. Rich-Markdown `Scratchpad` Cards (`EXP03` — `ScratchpadPayload`)

### 2.1 Payload & One-Way Composition Contract
```json
{
  "markdown": "## Call Notes\n- **Action 1:** Ship Wave 1\n- [ ] Verify benchmarks",
  "isLocked": false
}
```
- **Outbound `@Scratchpad` Only:** `ReferenceResolver` emits `scratchpadPayload.markdown` verbatim when another `Snippet` or `AI Task` references `@WorkScratchpad`. `Scratchpad` itself does not host `@Card` attachment chips, avoiding dual rich-text + chip complexity.
- **3-Tier Search Indexing:** `SearchEngine` indexes `scratchpadPayload.markdown` under Tier 3 (Own Literal Content) so `⌘K` Quick-Jump and Master List search find Scratchpad notes instantaneously.

### 2.2 Editor Implementation & `⌘K` Priority
- **Shared Core (`windows/src/shared/scratchpadMarkdownCodec.ts`, `scratchpadExtensions.ts`, `scratchpadEditor.css`):**
  - Bidirectional GFM Markdown ↔ TipTap JSON codec with single-pass HTML entity unescaping, nested inline Markdown inside `<u>...</u>`, URL parenthesis percent-encoding & label bracket escaping, verbatim blank-line preservation inside fenced code blocks, and safe URL scheme sanitization (`http`/`https`/`mailto`).
  - Live Notion-like Markdown typing rules (`# `–`#### `, `- `, `1. `, `- [ ] ` / `[] `, `> `, `---`, ` ``` `, `**bold**`, `*italic*`, `` `code` ``, `~~strike~~`), keyboard shortcuts (`⌘B`/`Ctrl+B`, `⌘I`/`Ctrl+I`, `⌘U`/`Ctrl+U`, `⇧⌘X`, `⌘E`, `⇧⌘7/8/9`, `⌘⇧D` timestamp, `Tab`/`Shift+Tab` list & table navigation, `⌘K`/`Ctrl+K` link bar), clickable checkboxes, editable GFM tables, hover-copy code blocks, smart Markdown/HTML paste, and shared WCAG `--sp-accent-text` theme variable builder.
  - Notes up to `8,000` chars serialize synchronously (`< 0.3 ms`) for zero-drop persistence; larger docs coalesce briefly (`70–80 ms`) and expose deterministic flush-before-toggle/copy/lock (`flushNow()`).
- **macOS (`Summon/Views/Cards/ScratchpadRichWebView.swift`, `ScratchpadCardBodyView.swift`, `windows/src/shared/macosScratchpadEntry.ts`):**
  - Direct single-click rich editing inside a public-API `WKWebView` (`underPageBackgroundColor` matched to card surface — zero private KVC), stripping WebKit's browser context menu actions (`Reload`, `Inspect Element`, navigation) and rejecting `.fileURL` drops.
  - Keeps the `WKWebView` warm and suspended underneath `MarkdownTextView` (`NSTextView`) when the **`M↓` Raw Markdown** toggle is active, making Raw ↔ Rich switching `0 ms` instant with zero reload flash.
  - **Contextual Formatting Bar:** Shown below the compact Lock / Copy / `M↓` row only while focused and unlocked (with a `120 ms` cancellable blur debounce so clicking toolbar buttons never loses the tap), and permanently inside `CardEditorView`.
  - **`⌘K` & `Esc` Precedence:** `ScratchpadRichWebView.performKeyEquivalent(with:)` intercepts `⌘K` when unlocked to open the inline URL bar (preventing Overlay Quick-Jump), while `OverlayWindowController` checks `ScratchpadRichWebView.isFirstResponderInsideScratchpadWebView(_:)` so `Esc` releases editor focus before dismissing Summon.
  - **Read-Only Cheat Sheet Lock (`isLocked == true`):** Sets `editor.setEditable(false)`, hides formatting controls, makes hyperlinks single-click openable (`NSWorkspace.shared.open`), and keeps hover `Copy` buttons active on code blocks. Destructive Clear (`⌫`) is intentionally omitted in favor of standard Undo (`⌘Z`) and Select-All + Delete.
- **Windows (`windows/src/renderer/overlay/cards/ScratchpadCardBody.tsx`):**
  - Mounts the exact same shared TipTap extensions, codec, CSS, WCAG `accentTextHex`, `ReadingTextScale`, 1-click creation auto-focus (`pendingScratchpadFocusCardId`), and `M↓` Raw Markdown monospace toggle directly in React.

---

## 3. Interactive `Checklist` Cards & Conditional `@` Clauses (`EXP02` — `ChecklistPayload` — Resolves `OQ-CARD-01` & `OQ-CARD-02`)

### 3.1 Payload & Item-Level Sync Merge
```json
{
  "items": [
    { "id": "UUID-1", "text": "Security Audit", "isChecked": true, "defaultChecked": true, "linkedCardId": "UUID-CARD-A", "updatedAtMs": 1764720000000 },
    { "id": "UUID-2", "text": "DB Migration Check", "isChecked": false, "defaultChecked": false, "linkedCardId": null, "updatedAtMs": 1764720005000 }
  ],
  "outputSeparator": "double_newline"
}
```
- **Soft Cap & Virtualization (`OQ-CARD-01` Resolved):** Enforce `MAX_CHECKLIST_ITEMS = 200`; use `LazyVStack` (macOS) and `@tanstack/react-virtual` (already installed on Windows!) when `items.count > 40`.
- **Item-Level Conflict Resolution:** When `conflictResolver.ts` merges `typePayload` on two `checklist` cards concurrently edited on different devices, merge `items` by `item.id` using per-item `updatedAtMs` (preserving order from the newer list edit) so checking Item 1 on Mac and Item 2 on Windows keeps **both** checked!
- **Revision Coalescing (`OQ-CARD-02` Resolved):** Rapid checkbox clicks on the canvas coalesce under Summon's standard `10-minute` same-card `auto` revision window in `VersionHistoryRecorder` so toggling 8 checkboxes creates at most **1** revision row.
- **`ReferenceGraph` Integration:** `Card.allOutgoingReferencedCardIds` includes every non-null `item.linkedCardId` so linked clause cards show `"Used by: <Checklist>"` and cannot be deleted without unlinking first.

---

## 4. Dual-Shape Minimizable `Spatial Zones` (`EXP08b` — Resolves `OQ-FLOW-03` & `OQ-FLOW-04`)

### 4.1 Layering & Data Model (`SpatialZone`)
- Rendered at **Layer 2.5** in `OverlayRootView.swift` and `OverlayRoot.tsx`: strictly above `ShiftGridOverlayLayer` (Layer 2) and strictly below `DedicatedCardsLayer` (Layer 3).
- **Independent Dual Geometry:**
  - `expandedFrame: StoredRect` (`default 420 × 320`, `min 180 × 120`)
  - `collapsedFrame: StoredRect` (`default 112 × 112` square anchored initially at `expandedFrame.origin`, `min 72 × 48`)
  - Resizing or dragging while `!isMinimized` updates **only** `expandedFrame`; resizing or dragging from any of the **8 outer edges/corners** while `isMinimized` updates **only** `collapsedFrame`!

### 4.2 Containment, 120 Hz Group Drag & Backdrop Click (`OQ-FLOW-03` & `OQ-FLOW-04` Resolved)
1. **Dynamic Center-Point Containment (`OQ-FLOW-04` Resolved):**
   - Nested Zones are disallowed. When a card's center `CGPoint(x: card.frame.midX, y: card.frame.midY)` lies inside multiple overlapping expanded Zones, the Zone with the **highest `zIndex`** owns the card during group drag or minimize.
2. **Zero-Allocation 60/120 Hz Group Drag:**
   - On Zone header `dragStart` (without `Option`/`Alt` held): compute `memberCardIds` once (`O(K)` over visible cards in active profile).
   - On `dragMove`: update `store.activeZoneDrag = ActiveZoneDrag(zoneId: zone.id, memberCardIds: set, delta: snappedDelta)`. Only the dragged Zone view and member `DedicatedCardView`s read `delta` and apply `.offset(delta)`—zero SQLite writes or array sorting during drag!
   - Holding `Option` (macOS) / `Alt` (Windows) sets `memberCardIds = []`, moving only the Zone frame itself.
   - On `dragEnd`: add `delta` to `zone.expandedFrame` (or `collapsedFrame`—and if dragging a **minimized** Zone, translate its hidden `minimizedCardIds` frames by the same `delta` so expanding later opens every card right inside the Zone's new screen location!) in one batched SQLite transaction.
3. **Empty Interior Click Behavior (`OQ-FLOW-03` Resolved):**
   - Set `.allowsHitTesting(false)` / `pointer-events: none` on the Zone's translucent interior fill while keeping `.allowsHitTesting(true)` / `pointer-events: auto` on the **Zone Header Strip** (`28 pt` tall) and **8 Perimeter Resize Handles** (`6 pt` band). Clicking empty space inside an expanded Zone naturally hits the backdrop scrim and dismisses Summon cleanly!
4. **Minimized Zone Running Indicator:**
   - While `zone.isMinimized == true`, member cards (`minimizedCardIds`) are filtered out of `activeDedicatedCardsOrdered` on the canvas (staying visible in Master List & Quick-Jump), while any active Terminal, Browser, Macro, or `AI Task` (`Running` glow or `Needs Input` amber dot) inside `minimizedCardIds` bubbles its live badge dot directly onto the minimized Zone tile!

---

## 5. Cross-Space `File Board` Cards (`EXP06` — Resolves `OQ-CARD-08` & `OQ-CARD-09`)

### 5.1 Payload, Vault Asset GC Guard & Security-Scoped Bookmarks (`OQ-CARD-09` Resolved)
```typescript
export interface FileBoardPayload {
  viewMode: 'grid' | 'list';
  defaultStorageMode: 'managed' | 'shortcut';
  items: Array<{
    id: string;
    name: string;
    mode: 'managed' | 'shortcut' | 'url';
    assetSha256: string | null;   // 64-char hex when mode === 'managed'
    fileExt: string;              // Sanitized lowercase ext e.g. "png", "pdf", "svg", "zip"
    mimeType: string;
    byteSize: number;
    shortcutPath: string | null;  // ~/ normalized path when mode === 'shortcut'
    webUrl: string | null;        // When mode === 'url'
    addedAtMs: number;
  }>;
}
```
- **Managed Vault Mode (`managed` — Default, `≤ 25 MB`/file, `≤ 100 MB`/board):**
  - Hashing & storage off-main-thread in `<appSupport>/assets/<sha256>.<safeExt>` (`0600` permissions), reusing `backend/src/sync/assetsHandler.ts` (`users/<userId>/assets/<sha256>.<ext>`) for Cloud Sync within the `2 GB` account cap.
  - **Mandatory Orphan-GC Union Rule (Anti-Data-Loss Invariant):** `SummonSQLiteStore` and `ImageAssetStore` asset pruning MUST union `card.imageAssetId` + `custom_themes` + **`CardBehaviorRegistry.referencedAssetIds(card)`** + **`trash_items` snapshots** + unflushed in-memory refs so `File Board` vault files are never pruned while on an active or 30-day-trashed board!
  - Dropping a file `> 25 MB` displays an inline prompt with a 1-click **`Add as Local Shortcut Instead`** action.
- **Live Local Shortcut Mode (`shortcut`):**
  - Stores portable `~/`-normalized `shortcutPath` in `FileBoardPayload.items` AND stores macOS `URL.bookmarkData(options: .withSecurityScope)` in `card_local_overrides.bookmarks_by_key_json[item.id]` so sandboxed builds retain persistent read/open access across restarts.

### 5.2 Outward OS Drag-Session Continuity While Fading Overlay (`OQ-CARD-08` Resolved + `EXP-W3-FILE-DRAG`)
- **Critical AppKit / Win32 Rule:** Calling `panel.orderOut(nil)` or `win.hide()` **mid-drag** destroys/cancels the active OS drag session in both AppKit and Chromium!
- **Exact Safe Implementation:**
  1. **macOS (`FileBoardDraggingSource: NSView, NSDraggingSource`):**
     - Start native multi-file drag via `beginDraggingSession(with: draggingItems, event: mouseDownEvent, source: self)` (handles both single files and **`Drag All (N)`** natively in AppKit!).
     - In `draggingSession(_:movedTo screenPoint:)`: as soon as `screenPoint` leaves the File Board card's screen rect by `> 24 pt`, set `overlayPanel.ignoresMouseEvents = true` and animate `overlayPanel.animator().alphaValue = 0.0` (`100 ms`), **keeping `overlayPanel` ordered in (`isVisible == true`) at `alpha = 0`** until `draggingSession(_:endedAt:operation:)` fires—then call `hideOverlay()` cleanly! Underlying apps (Mail, Slack, Figma, Finder) receive the native drop with 100% reliability across Spaces!
  2. **Windows (`EXP-W3-FILE-DRAG`):**
     - On outward drag past card bounds, set `win.setOpacity(0)` + `setWindowClickThrough(hwnd, true)` until drag completion before calling `win.hide()`.
     - Run isolated experiment **`EXP-W3-FILE-DRAG`** on Windows 11 testing multi-file `Drag All (N)`: if Electron `35.x` `webContents.startDrag({ files })` drops only 1 file on Explorer/Slack, invoke Win32 `SHDoDragDrop` (`shell32.dll` / `ole32.dll` `CF_HDROP` `IDataObject` helper) so multi-file `Drag All` drops all `N` files natively on Windows too!

---

## 6. `Launcher` & Composable `Macro` Cards (`EXP04` — Resolves `OQ-CARD-05` & `OQ-CARD-06`)

### 6.1 `LauncherPayload` & Execution (`OQ-CARD-06` Resolved)
```typescript
export interface LauncherPayload {
  kind: 'url' | 'apple_shortcut' | 'open_target' | 'system_preset';
  target: string;                        // URL/deep link, Shortcut name, ~/ path, or preset ID ("switch_profile:<uuid>", "unpin_all", "clear_clipboard")
  shortcutInputSegments: ContentSegment[]; // Optional @ + {{...}} input piped to Apple Shortcut
  confirmBeforeLaunch: boolean;          // Default false
  dismissOverlayOnLaunch: boolean;       // Default true for url/shortcut/open_target; false for system_preset
}
```
- **URL / Deep Link:** Validate non-dangerous scheme (block `javascript:`, `vbscript:`, `data:`, `file:` unless `open_target` mode), resolve `{{...}}` placeholders, and open via `NSWorkspace.shared.open(url)` / `shell.openExternal(url)`.
- **macOS Apple Shortcuts (`OQ-CARD-06` Resolved):**
  - **`SummonDirect` (`#if DIRECT_DISTRIBUTION`):** Execute `/usr/bin/shortcuts run <shortcutName>` asynchronously off `@MainActor`, piping resolved `inputText` to `stdin` (runs cleanly in the background without flashing the Shortcuts app window!).
  - **Sandboxed `Summon` Target:** Open `shortcuts://run-shortcut?name=<urlEncodedName>&input=text&text=<urlEncodedText>` via `NSWorkspace.shared.open(url)` (100% App-Sandbox compliant with zero Automation entitlements!).
  - On Windows, cards with `kind == "apple_shortcut"` display a calm `"macOS Apple Shortcut — skipped on Windows"` badge.

### 6.2 `MacroPayload` & `MacroExecutionEngine` (`OQ-CARD-05` Resolved)
```typescript
export interface MacroPayload {
  steps: Array<{
    id: string;
    kind: 'card' | 'delay' | 'pin_toggle' | 'switch_profile';
    targetCardId: string | null;
    aiRunMode: 'wait' | 'background';          // Default 'wait' if referenced downstream, else configurable
    browserAction: 'open' | 'minimize' | 'close';
    pinAction: 'pin' | 'unpin';
    delaySeconds: number;                      // 0.5 .. 30
    targetProfileId: string | null;
  }>;
  errorPolicy: 'stop_on_error' | 'continue';   // Default 'stop_on_error'
  dismissOverlayOnComplete: boolean;           // Default false
}
```
1. **Static Preflight (Cycle & `25`-Step Ceiling):**
   - Expand nested `@Macro` steps iteratively before running: reject cycles (`A → B → A`) via `ReferenceGraph` and cap total flattened steps at `MAX_MACRO_STEPS = 25` (`OQ-CARD-05` Resolved).
2. **Unified Up-Front Placeholder Collection:**
   - Traverse all steps in the flattened Macro, deduplicate every interactive `{{placeholder}}` across all target Snippets / `AI Tasks` / Terminal commands / Browser URLs / Launchers, and present **one** `InlineMergeTagFiller` before Step 1 executes!
3. **Sequential & Background-Parallel Execution:**
   - Executes steps sequentially on `@MainActor` / `WorkspaceController` (`Task.checkCancellation()` before every step so `Esc` or clicking the Macro's `Stop` button halts remaining steps immediately).
   - For `AI Task` steps: supports `aiRunMode = 'background'` (allowing a `"Morning Kickoff"` Macro to spin up 3 parallel isolated-worktree `AI Task` runs in `< 1 s`!) or `'wait'` (automatically forced when a later step in the same Macro embeds `@ThatAITask`!).

---

## 7. Starter Boards, `.summon.json` File Association & Open-Source / Billing Launch (`EXP10`, `EXP11`, `OSS01`–`OSS05`)

### 7.1 Bundled Starter Boards & Double-Click `.summon.json` (`OQ-FLOW-05` & `OQ-FLOW-06` Resolved)
- Bundle 5 curated `.summon.json` files under `Summon/Resources/StarterBoards/` and `windows/resources/starter-boards/` (shared via symlink/copy verified in CI).
- **`Summon Free` Compatibility (`1` Workspace / `15` Active Cards — `OQ-FLOW-05` Resolved):** Each Starter Board has `1` workspace and `8–10` cards (`<= 15` Free cap), and 100% of local card types are unlocked in `Summon Free`. When installed while the user's sole default workspace is empty (`0` cards, `0` zones), Summon replaces that empty default workspace in place (`1` workspace, `8–10` cards — see [Cloud Hosting & Billing Plan `§6.1`](cloud-hosting-and-billing-launch-plan.md#61-pure-world-plancapacitypolicy--orthogonal-entitlementstate)) so `Summon Free` users can install and use any Starter Board immediately on first launch with `5–7` card slots still free!
- **OS File Association (`OQ-FLOW-06` Resolved):**
  - macOS (`Info.plist` / `project.yml`): Declare exported UTI `app.getsummon.workspace` (`public.json`, filename extension `.summon.json` / `.summon`) and implement `AppDelegate.application(_:open urls: [URL])` opening Summon's existing **Import Preview Modal** (`Import as New Profile` selected by default, or replacing an empty default workspace cleanly).
  - Windows (`electron-builder.yml`): Add `fileAssociations: [{ ext: "summon", name: "Summon Workspace", role: "Editor" }]` + single-instance `second-instance` `argv` `.summon.json` handler routing to `ExchangeModals.tsx`.

### 7.2 Open-Core Entitlements, Hosting & Stripe Wiring (`EXP11` / `BIL01`–`BIL06` — Resolves `OQ-DIST-01`–`OQ-DIST-06`)

Full edge hosting (`Cloudflare Workers + Neon + R2 + Pages + Resend`), `PlanCapacityPolicy`, Stripe Tax, isolated Billing Portal (`bpc_1UiRn47SewKYT3PXOUGWVCOL`), `?checkout=<sku>` public-website handoff, and 10-event webhook state machine live in **[Cloud Hosting & Billing Plan](cloud-hosting-and-billing-launch-plan.md)**:

1. **Two Orthogonal Entitlement Booleans (`hasLocalPro` vs. `hasCloudSync` — Zero 14-Day Trial):**
   - `Summon Free` (`$0`, no account, **no 14-day trial**) unlocks **100% of local features** inside **`1` Workspace and `15` active Cards**.
   - **`hasLocalPro: Bool`** = `true` if `pro_unlocked_permanently == true` (`$29` Stripe `mode: 'payment'` one-time checkout) OR `hasCloudSync == true` OR `isUnsignedOpenSourceDevBuild == true` (`OQ-DIST-02` Resolved: unsigned developer builds compiled from GitHub unlock local capacity out of the box unless `SUMMON_SIMULATE_TIER=free` is set for testing!).
   - **`hasCloudSync: Bool`** = `true` if active/grace-period `$3.99/mo` or `$36/yr` `Summon Cloud Sync` subscription (or active MAS StoreKit 2 subscription).
2. **Stripe Checkout SKUs (`backend/src/billing/stripeBilling.ts` & `web/`):**
   - `POST /v1/billing/stripe/checkout` accepts `sku: "pro_lifetime" | "cloud_sync_monthly" | "cloud_sync_annual"` (`price_1UiRmc7SewKYT3PX1Bgl15PX` `$29.00` one-time, `price_1UiRmh7SewKYT3PX02h04Bxe` `$3.99/mo`, `price_1UiSEB7SewKYT3PX7eivFXt8` `$36.00/yr`, `tax_behavior: exclusive`), with `summon://billing/refresh` instant desktop unlock.
3. **Direct-First MVP Distribution, Auto-Updates & Copyright (`OQ-DIST-03` & `OQ-DIST-04` Resolved):**
   - **Distribution & Update Parity (`OQ-DIST-04` Resolved):** Launch **`Summon Direct`** (notarized macOS `.dmg` + Homebrew Cask + signed Windows NSIS installer) as the MVP release channel while keeping `./scripts/verify_app_store_ready.sh` green in CI. Add a privacy-preserving on-demand **`SummonDirectUpdateService`** in `SummonDirect` (`#if DIRECT_DISTRIBUTION`) mirroring Windows's existing `WindowsUpdateService` (zero background network calls unless user clicks `Check for Updates…` or enables release checks against GitHub Releases / `getsummon.app`).
   - **Copyright & Apache 2.0 Prep (`OQ-DIST-03` Resolved — `OSS01`–`OSS05`):** Set canonical copyright string to **`Copyright © 2026 Macrofold`** across `LICENSE`, `NOTICE`, `Info.plist`, and `electron-builder.yml`, reserving **Summon** trademarks under Apache 2.0 Section 6.

---

## 8. Required Isolated Experiments (Measure Before & After)

| Experiment ID | Hypothesis & Risk Being Tested | Isolated Setup & Pass Criteria |
| --- | --- | --- |
| **`EXP-W3-ZONE-DRAG`** | Dragging a `Spatial Zone` containing `30` cards via transient GPU `.offset(delta)` / `translate3d` maintains locked 60/120 Hz frame pacing (`< 1 ms` per move event) vs. per-tick `Card.frame` mutations. | Benchmark 120-frame synthetic Zone drag on a 100-card profile in Release (`-O`); verify `0` SQLite writes during drag, `< 1 ms` main-thread cost per tick, and exact frame persistence on `dragEnd`. |
| **`EXP-W3-FILE-DRAG`** | Deferring `orderOut` / `win.hide()` while fading overlay `alpha = 0` preserves native single-file and `Drag All (N)` OS drops across macOS Spaces and Windows Explorer/Slack/Mail. | Test dragging 1 file and `Drag All (4)` from a `File Board` into Finder/Explorer, Chrome upload zone, and Mail/Slack on macOS and Windows 11; if Electron `startDrag` drops `< 4` files on Windows, enable the Win32 `SHDoDragDrop` `CF_HDROP` helper. |
| **`EXP-W3-SCRATCH-BOOT`** | Rendering `10` visible Rich-Markdown `Scratchpad` cards on a single profile adds `< 15 ms` to cold overlay summon (`total < 150 ms`). | Benchmark `showOverlay()` with 10 populated `Scratchpad` cards (`2 KB` GFM each) in Release (`-O`); verify total summon-to-visible stays `< 150 ms`. |

---

## 9. Step-by-Step Implementation Order (Junior-Dev Execution Checklist)

1. **Step 1 — Rich-Markdown `Scratchpad` (`EXP03`):** Build the shared TipTap (ProseMirror) rich-Markdown engine (`scratchpadMarkdownCodec.ts`, `scratchpadExtensions.ts`, `scratchpadEditor.css`), macOS offline `WKWebView` bundle (`ScratchpadRichWebView.swift` + `ScratchpadCardBodyView.swift` with warm `M↓` Raw toggle), and Windows React `ScratchpadCardBody.tsx` with contextual toolbar, `⌘K`/`Ctrl+K` link bar, Read-Only Lock (`🔒`), Search indexing, and `@Scratchpad` output. Run `EXP-W3-SCRATCH-BOOT`.
2. **Step 2 — Interactive `Checklist` (`EXP02`):** Implement `ChecklistCardBodyView` / `ChecklistCardBody.tsx`, item-level LWW merge in `conflictResolver.ts`, `ReferenceGraph` `linkedCardId` edges, and `@Checklist` conditional clause resolution.
3. **Step 3 — Dual-Shape `Spatial Zones` (`EXP08b`):** Add `zones` CRUD + sync in `CanvasStore` / `WorkspaceController`, Layer 2.5 `SpatialZonesLayer`, transient `activeZoneDrag` 120 Hz offset, independent `expandedFrame` & `collapsedFrame` 8-edge resizing, and minimized running-glow bubbling. Run `EXP-W3-ZONE-DRAG`.
4. **Step 4 — `File Board` (`EXP06`):** Extend `ImageAssetStore` / `assetsHandler.ts` with `vault/<sha256>.<ext>` (`≤ 25 MB`), security-scoped bookmarks in `card_local_overrides`, `⌘V`/`Ctrl+V` screenshot/file paste, Quick Look / Preview, and alpha-fade `NSDraggingSession` / Windows `Drag All`. Run `EXP-W3-FILE-DRAG`.
5. **Step 5 — `Launcher` & `Macro` (`EXP04`) + Starter Boards (`EXP10`):** Implement `LauncherExecutor` (`shortcuts` CLI on Direct, `shortcuts://` URL on Sandbox), `MacroExecutionEngine` (`≤ 25` step preflight + unified up-front placeholder prompt), 5 bundled `.summon.json` Starter Boards, first-run welcome picker, and `.summon.json` OS file association.
6. **Step 6 — Open-Source Repo Prep & `$29` / `$3.99/mo` Billing Switch-On (`OSS01`–`OSS05`, `EXP11`):** Complete `LICENSE` (`Copyright © 2026 Macrofold`), `NOTICE`, `THIRD_PARTY_NOTICES.md`, public `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, `.github/workflows/ci.yml`, `hasLocalPro` / `hasCloudSync` split in `backend/` + clients + `web/`, and live Auth0/Stripe configuration when ready to charge.
