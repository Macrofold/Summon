# Feature Specification: Personal Cloud Sync & Granular Sync Controls

- **Parent Suite:** [Sync Feature Suite](README.md)
- **Status:** Canonical Specification *(core macOS, AWS backend, web portal, and Windows implementation complete; live cloud provisioning & multi-device verification open — see [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md))*
- **Applies To:** macOS (`Summon` App Store & `Summon Direct`), Windows (`Summon Windows` — Phase W3)
- **Related Specs:** [Accounts & Authentication](accounts-and-authentication.md), [Version History](version-history.md), [Local Storage & Unification](../storage/local-storage-and-unification.md), [Windows Platform Parity](../platform/windows-platform-parity.md)
- **Related Designs & Research:** [Sync Technical Design](../../projects/personal-cloud-sync-design.md) · [UI Blueprint](../../projects/personal-cloud-sync-ui-design.md) · [Auth & AWS Hosting Research](../../research/sync-auth-and-aws-hosting.md)

---

## 1. Overview & Desired Outcome

**Personal Cloud Sync** lets a single user sign into Summon on multiple computers (e.g., a work MacBook Pro, a home Mac Studio, a Windows desktop, or a replacement machine after a hardware upgrade) and immediately recover and stay continuously synchronized with their personal workspace—every synced workspace, widget/card, `@`-reference graph, sanitized label image, and custom theme—while preserving fine-grained **Workspace-level** and **Widget-level Sync ON/OFF toggles** for anything that should remain strictly local to one computer.

---

## 2. Generalized Data Scope Matrix (What Syncs vs. What Stays Local)

Every persisted piece of Summon state falls cleanly into one of three sync tiers. New future widget archetypes (checklists, scratchpads, timers, action tiles, drop shelves) MUST declare which tier each of their properties belongs to when specified.

### 2.1 Synced to Cloud (Automatic Across All Signed-In Computers)

| Entity | Synced Properties | Notes |
| --- | --- | --- |
| **Workspaces (Profiles)** *(when Workspace Sync = ON)* | Stable unique ID, name, creation timestamp, creation order, Master List canonical frame & size, Master List scroll position hint, workspace sync preference. | Workspaces with `Sync = OFF` never leave the local computer. |
| **Widgets / Cards (Common Fields)** *(when Workspace Sync = ON AND Widget Sync = ON)* | Stable unique ID, owning Workspace ID, immutable widget type (`Snippet`, `Terminal`, `Browser`, or future type), title, description, label mode (`text` / `icon` / `image`), title-visibility toggle, canonical cross-OS icon identifier (SF Symbols on macOS, Lucide on Windows), content-addressed label image reference, background/foreground color & preset selection, canvas visibility state, canonical logical canvas frame (`x, y, width, height`) & stacking order, creation & modification timestamps. | Canonical coordinates adapt non-destructively to each display's usable work area at render time (§7). Unknown/newer-client fields are preserved round-trip rather than stripped. |
| **Snippet Widget Payload** | Ordered structured body segments (verbatim literal text runs + live `@` card reference occurrences preserving each occurrence's identity and target card ID). | See §4 for cross-boundary `@`-reference rules when a target card is `Local Only`. |
| **Terminal Widget Config** | Configured click-command, inline mini-terminal display toggle, canonical portable working directory (auto-normalized to `~/` when under the user's home directory), and canonical shell preference. | Supports optional per-computer local directory AND shell overrides (§2.2). |
| **Browser Widget Config** | Saved home URL (incl. `{{vars}}`) and remembered expanded browser window size/position. | Browser cookies & live session data NEVER sync (§2.3). |
| **Expanded Composable Widgets & Spatial Zones *(Target)*** | **Spatial Zones** (ID, label, tint, independent `expandedFrame` & `collapsedFrame`, zIndex, `isMinimized`); **Checklist** items, checked/default states & `@` links; **Scratchpad** rich-Markdown body & `isLocked`; **Reference** Color Swatch Palette or Reference Image SHA-256; **Launcher** URL/Apple Shortcut/preset config; **Macro** step list & error policy; **Focus Timer** mode/durations/chime config; **File Board** item list & Managed Vault SHA-256 blobs (`≤ 25 MB`/file, counting toward `2 GB` soft quota); **AI Task** & **AI Quick Chat** prompts, saved **Presets**, folder/branch/worktree/permission/notification settings, `quickChatExpandedFrame`, and non-secret provider/model IDs. | Live ticking timers, security-scoped file bookmarks, BYOK AI keys, CLI Agent sessions, local Ollama endpoints, active Git worktrees, and run transcripts NEVER sync (§2.3). |
| **Label Images** | Sanitized, metadata-stripped sRGB PNG image assets referenced by content hash. | Deduplicated across cards and workspaces; downloaded lazily on new computers (§8). |
| **Custom Themes (`My Themes`)** | Every saved custom theme (unique ID, name, base theme, surface effect, blur style & strength, Light/Dark backdrop tint, glow color, palette/corner-radius/font overrides). | Always synced at the account level so your saved custom theme library is available on every computer. |
| **Workspace Ergonomics Preferences** | Card Editor preferred size and recent card-type order. | Keeps creation and editing ergonomics consistent across computers. |

### 2.2 Synced With Optional Per-Computer Local Override (or Opt-In Sync)

Aligned with [Local Storage & Unification §4](../storage/local-storage-and-unification.md#4-three-tier-data-classification-aligned-with-cloud-sync--json-portability):

| Property | Default Behavior | Local Override / Opt-In Behavior |
| --- | --- | --- |
| **Active Visual Appearance Settings** *(active theme, `System`/`Light`/`Dark`, surface effect, blur style & strength, Light/Dark backdrop tint, glow color, reading text scale)* | **Per-computer by default** so different displays and environments (e.g., bright office laptop vs. dark studio monitor) keep their own active look while still sharing the synced `My Themes` library. | Settings → Account includes an opt-in **"Sync active appearance across computers"** toggle (default **OFF**). When turned ON, active appearance changes sync across every computer with that toggle enabled; older/phased clients (e.g., Windows Phase W1) preserve unrecognized theme/blur fields intact on save. |
| **Terminal Working Directory** | Automatically normalized relative to home (`~/Projects/summon`) on save/sync whenever inside the user's home folder, expanding at execution time across macOS and Windows (e.g., `/Users/alice/Projects/summon` ↔ `C:\Users\alice\Projects\summon`). | In a Terminal card's Editor, the user may toggle **"Use custom directory on this computer only."** When enabled, this computer runs commands in its local path without overwriting the synced canonical directory used by other computers. If a synced directory does not exist locally when opened/clicked, Summon shows an inline notice (*"Directory `~/Projects/summon` not found on this device — click Choose… to set a local override"*). |
| **Terminal Shell Selection** | Syncs the card's canonical shell preference (`Default`, `PowerShell`, `WSL`, `Git Bash`, `zsh`, etc.). If a synced shell is unavailable on another OS (e.g., `WSL` on macOS), Summon falls back cleanly to that machine's Global Default Shell with a non-blocking editor notice. | Users may set an explicit per-computer local shell override (e.g., `WSL: Ubuntu` on Windows while keeping macOS's login shell) without overwriting the other OS's setup on sync or Version History restore. |
| **Global Summon Shortcut** | Syncs by default **per OS family** (macOS shortcuts such as `⌃Space` sync across Macs without overwriting Windows shortcuts such as `Ctrl+Space`). | If another computer in the same OS family already reserves that shortcut (OS/IME/app conflict), Summon shows a non-destructive conflict advisory and supports a per-computer shortcut override. |
| **Active Selected Workspace** | Synced as a gentle initial default on a brand-new computer, then tracked independently per computer. | Switching to `"Work"` on your office computer does **not** yank your home computer away from `"Personal"`. |

### 2.3 Strictly Local (NEVER Synced to Cloud)

For security, privacy, and OS correctness, the following data **never** leaves the local computer:
- **Browser Runtime State:** Website cookies, persistent web login sessions, signed-in web accounts, web storage, browsing history, cached pages, and open expanded/minimized live webview tabs.
- **Terminal Runtime State:** Running shell processes, live terminal scrollback buffers, live command output, and local shell environment variables.
- **AI Credentials, CLI Agents & Worktrees *(Target)*:** All BYOK AI provider API keys (stored strictly in OS Keychain / Windows Credential Manager), CLI Agent login sessions & binary paths, local Ollama / LM Studio URLs and local tokens, active temporary Git worktrees, and AI Task / Quick Chat run transcripts.
- **Last-Used Recall, Pinning, File Bookmarks & Live Timers *(Target)*:** Per-card `"Last Used"` values & per-tag recent input history, active Tear-Off Pinned window frames/opacity/click-through lock, Hold-to-Peek settings, macOS security-scoped file bookmarks for File Board live shortcuts, and live ticking Timer/Stopwatch runtime state.
- **OS & Machine-Specific Settings:** `Launch at Login` / `Launch at Startup`, `Show in Dock` / `Show in Taskbar`, `Auto-Paste` toggle & OS Accessibility permission state, Global Default Shell, single-instance runtime lock state, and local storage folder path.
- **Ephemeral UI & Unfinished Drafts:** Unfinished invalid blank-title drafts, open popovers, search query text, and hover states.

---

## 3. Granular Sync Controls (Workspace-Level & Widget-Level Toggles)

Users must be able to keep sensitive or machine-specific boards and cards strictly local even while signed into Sync.

### 3.1 Precedence Hierarchy (Exact Rules)

Every **Workspace** has a boolean sync setting: `workspaceSyncEnabled` (**ON** by default when signed in).
Every **Widget/Card** has its own sync setting: `widgetSyncMode` (**`Synced` [default]** or **`Local Only`**).

| Workspace Sync | Widget Sync Setting | Effective Sync State | Visual Badge & Control State |
| --- | --- | --- | --- |
| **ON** | **Synced (ON)** | **Synced to Cloud** | Normal synced state (no noisy badge clutter on canvas; clean cloud icon in Card Editor & Master List detail). |
| **ON** | **Local Only (OFF)** | **Local Only** | Subtle **"Local Only"** pill (device/cloud-slash icon) in Card Editor & Master List row. Edits stay strictly on this computer. |
| **OFF** | **Synced (ON)** | **Local Only (Inherited)** | Workspace displays **"Local Workspace"** indicator. Individual widget's sync toggle appears dimmed with explanation: *"Sync is turned off for this workspace."* Its underlying widget preference is remembered if workspace sync is turned back ON later. |
| **OFF** | **Local Only (OFF)** | **Local Only** | Same as above; if workspace sync is turned ON later, this widget remains `Local Only` until explicitly toggled ON. |

### 3.2 Behavior When Toggling Sync OFF on a Previously Synced Item

- **If the workspace or widget has NEVER been uploaded to the cloud** (e.g., created while offline or just created with Sync OFF): toggling OFF is instant with no dialog.
- **If the workspace or widget ALREADY exists in the cloud:** Summon presents a crisp two-choice confirmation dialog so the user's intent is 100% unambiguous (avoiding diverging split-brain copies under the same ID):
  1. **Keep Cloud Copy & Duplicate as Local-Only** *(Default)*:
     - Leaves the synced cloud workspace/widget completely intact for this and all other computers (preserving every existing `@` reference cleanly).
     - Creates a brand-new, independent `Local Only` copy (`"[Title] (Local)"`) with a fresh unique ID on **this computer** (for a workspace, copies its cards with atomically remapped internal `@` references).
     - *(Future Multiplayer rule: shared team workspaces and widgets always use this duplicate-as-local-only path—never removing a shared item from teammates.)*
  2. **Move to Local Only (Remove From Cloud)**:
     - Keeps the full workspace/widget intact locally on **this computer** as `Local Only`.
     - Removes the item from the cloud (moving the cloud copy to [Recently Deleted / Trash](version-history.md#5-workspace-history--recently-deleted-trash-behavior) for 30 days) so other signed-in computers remove it from their synced canvas on next sync.

### 3.3 Behavior When Toggling Sync ON on a Local-Only Item

- Immediately marks the workspace (and its non-local-only widgets) or widget as eligible for cloud sync.
- Queues the entity and any referenced label image assets for background upload.

---

## 4. Composable `@` References Across Sync Boundaries

Summon's `@`-reference DAG is a defining product primitive. Syncing **must** handle mixed synced + local-only reference graphs gracefully and predictably.

### 4.1 Rules When Synced Card `A` Embeds `@LocalCardB`

1. **Authoring Advisory (On the Origin Computer — Computer 1):**
   - When the user embeds a `Local Only` card inside a `Synced` card—or turns `Sync OFF` on a card that is currently referenced by one or more `Synced` cards—Summon allows the action (never blocks local workflows!) and shows a clear non-blocking inline advisory:
     > *"Referenced by 2 synced cards (`@PRReview`, `@ReleaseNotes`). On other computers, this reference will show as unavailable until `LocalCardB` is synced."*
   - On Computer 1, clicking Card `A` still resolves and copies `LocalCardB`'s live text normally.
2. **Metadata Carried With Each Reference Occurrence:**
   - Along with `targetCardId`, the synced reference segment carries a lightweight, non-sensitive display hint (`lastKnownTitle` and optional `originDeviceName`, e.g., `"Local Secrets"` / `"Alex's MacBook Pro"`), never the local card's body text!
3. **Rendering & Copy Behavior on Another Computer (Computer 2):**
   - **Invariant S1 preserved:** Computer 2 keeps the exact `targetCardId` occurrence intact—it is NEVER deleted or converted to plain text.
   - **In the Card Editor on Computer 2:** The inline reference chip renders with a distinct local-only indicator: **`@LocalCardB · Local on Alex's MacBook Pro`** (clicking it shows a calm popover: *"This referenced card is set to Local Only on Alex's MacBook Pro. Enable Sync on that card there to resolve it here."*).
   - **Clicking Card `A` to Copy on Computer 2:** Refuses to silently copy incomplete text and displays Summon's standard resolution error banner: *"Cannot copy `Card A`: `@LocalCardB` is set to Local Only on another computer."*
   - **Automatic Healing:** The moment the user turns `Sync ON` for `LocalCardB` on Computer 1, Computer 2 downloads `LocalCardB` and Card `A` automatically resolves and copies cleanly with zero manual re-linking!

### 4.2 Reverse Case: Local-Only Card `X` Embeds `@SyncedCardY`
- Works seamlessly on the computer where `X` lives: whenever `SyncedCardY` updates from the cloud, `X` automatically resolves the updated text of `SyncedCardY`. Card `X` itself never uploads, and `SyncedCardY`'s **"Used by"** backlinks on other computers naturally exclude local-only cards that don't exist on those computers.

---

## 5. Continuous Sync Lifecycle, Triggers & Status UX

### 5.1 When Sync Runs
- **Push (Upload):** Local mutations (debounced ~`1.5 seconds` after typing/editing pauses, immediately on card editor close / drag-resize commit / theme save / workspace switch) enqueue into a durable local outbox and push asynchronously in the background.
- **Pull (Download):** Runs automatically on:
  1. App launch / wake from sleep / network reconnection.
  2. Overlay summon (non-blocking background check—never delays the `< 150 ms` summon!).
  3. Periodic lightweight stateless HTTP background heartbeat while Summon is running (every `30–60 seconds`; persistent WebSockets are deferred to v2.0 Multiplayer).
  4. Manual **"Sync Now"** click in Settings → Account or top-HUD `•••` menu.

### 5.2 Sync Status Surface (Calm & Unobtrusive)
Summon's floating canvas must stay serene—no constant spinning icons distracting the user:
- **Healthy & Up to Date:** Quietly visible in **Settings → Account** (*"Synced · Just now"*) and top-HUD `•••` menu (*"Synced"*). Zero persistent indicator on the main canvas chrome.
- **Actively Syncing (Large Initial Hydration or Asset Upload):** Subtle non-blocking status pill in Settings → Account (*"Syncing 14 cards & 3 images…"*).
- **Offline with Pending Local Edits:** Calm indicator in Settings → Account and top-HUD `•••` menu: *"Offline · 4 changes will sync automatically when back online."*
- **Action Needed (Conflict Saved / Auth Expired / Quota Exceeded / Persistent Server Error):** Subtle amber dot on the top-HUD `•••` menu button + clear actionable banner inside Settings → Account (with **Retry Sync**, **Review Conflict**, or **Sign In Again**).

---

## 6. First Sign-In, Hydration & Account Switching (Worked Examples)

### Scenario A — First Mac Sign-In (Populated Local Mac + Empty Cloud Account)
> **Setup:** Alex owns `$29` `Summon Pro` locally with 3 workspaces (`Personal`, `Engineering`, `Prompts`), 45 cards, 6 label images, and 2 custom themes (`Midnight Frost`, `Warm Paper`), and now adds `Personal Cloud Sync` (or subscribes directly from `Summon Free` with 1 workspace and 12 cards).
> **Behavior:**
> 1. Summon sees the cloud account is empty (zero cloud workspaces) and uploads all 3 workspaces, 45 cards, 6 SHA-256 label images, and 2 custom themes automatically in the background (all default to `Sync = ON`).
> 2. Zero dialogs interrupt Alex; zero duplicate `"Personal"` workspaces are created.
> 3. Settings → Account confirms: *"Synced · 3 workspaces, 45 cards."*

### Scenario B — Brand-New Second Mac Sign-In (Untouched Default Mac + Populated Cloud)
> **Setup:** Alex installs Summon on a new MacBook Air. First launch creates Summon's standard empty default `"Personal"` workspace (`0` cards, untouched default settings). Alex signs into his Summon account.
> **Behavior:**
> 1. Summon detects the local store is an **untouched empty first-launch default** (`1` default `"Personal"` workspace with `0` cards and `0` custom themes).
> 2. Summon silently replaces that empty placeholder with Alex's cloud state—hydrating `Personal`, `Engineering`, `Prompts`, all 45 cards, 2 custom themes, and core appearance preferences (and lazily downloading the 6 label images).
> 3. Alex does **not** end up with a junk duplicate `"Personal (2)"` workspace!

### Scenario C — Second Mac Sign-In With Existing Local Data + Populated Cloud
> **Setup:** Alex already used Summon locally as a guest on his work MacBook (creating 5 work cards inside its default `"Personal"` workspace and a custom theme named `"Midnight Frost"`), and now signs into his cloud account that ALSO has a populated `"Personal"` workspace and a `"Midnight Frost"` custom theme.
> **Behavior:**
> 1. Summon detects non-empty local data colliding with a populated cloud account and presents a clear, calm **Sign-In Sync Choice** dialog (before uploading or overwriting anything):
>    - **Merge Both (Recommended):** Downloads all cloud workspaces & themes AND uploads local ones. Because both have a non-empty `"Personal"` workspace with different UUIDs, cloud stays `"Personal"` and local is cleanly renamed `"Personal (Alex's Work MacBook)"`; local `"Midnight Frost"` becomes `"Midnight Frost (This Mac)"`. Zero cards are lost or overwritten!
>    - **Keep Local Data as Local-Only + Download Cloud:** Downloads cloud workspaces while marking existing local workspaces as `Sync = OFF (Local Only)` so they stay strictly on this Mac without uploading to the cloud.
>    - **Replace This Mac with Cloud Copy:** Archives a local backup file on disk first (safety net!), then replaces local workspaces with the cloud account's workspaces.

### Scenario D — Switching From Account A to Account B on the Same Mac
> **Setup:** Sam signs out of `sam@personal.com` (choosing "Keep local copy") and later signs into `sam@company.com`.
> **Behavior:**
> 1. Summon remembers the previous local owner identifier (or detects unowned local workspaces) and **NEVER** silently uploads `sam@personal.com`'s local workspaces into `sam@company.com`.
> 2. Summon prompts clearly: *"This Mac has local workspaces from a previous session. How should we start `sam@company.com`?"*
>    - **Start Clean for `sam@company.com`** *(Default — safest against accidental personal→work leakage; archives previous local data locally or leaves it untouched in an offline backup folder)*
>    - **Import & Merge Local Workspaces into `sam@company.com`** *(Explicit opt-in only)*

---

## 7. Multi-Monitor & Multi-DPI Layout Adaptation Across Computers

A user commonly syncs across displays with different dimensions and scaling (e.g., a 5K external display at `2560 × 1440` logical points, a 13" MacBook Air at `1440 × 900`, or a 150%-scaled Windows laptop):
- Each card and Master List stores its **canonical logical frame** (`x, y, width, height` — macOS logical points and Windows 96-DPI logical pixels map 1:1).
- When Summon displays the canvas on a smaller monitor, Summon applies its **non-destructive usable-work-area adaptation** in memory (respecting macOS Menu Bar/Dock and Windows Taskbar) so every card stays reachable **without writing clamped coordinates back to the cloud**.
- Only when the user **explicitly drags or resizes** a card or Master List does the new frame commit and sync.
- Result: Summoning on a laptop never scrambles a carefully arranged desktop monitor board.

---

## 8. Label Image Asset Sync

- Summon's label images are already sanitized, metadata-stripped sRGB PNGs (`<= 1024 px`) identified by their **SHA-256 content hash** (`imageAssetId`).
- **Upload:** When a synced card references an `imageAssetId` not yet present in the user's cloud asset store, Summon uploads the PNG blob once (deduplicated—if 5 cards share the same icon PNG, it uploads once).
- **Download (Hydration):** Card metadata syncs first so the entire canvas is immediately usable and copyable; referenced PNG assets download asynchronously in the background. While downloading (or if offline on a fresh computer), the card cleanly renders its text title / subtle image-loading placeholder and seamlessly swaps in the image the moment it lands.
- **Garbage Collection:** Unused cloud image assets remain retained as long as any active card **or** live [Version History](version-history.md) snapshot references their SHA-256 hash.

---

## 9. Offline Resilience & Non-Destructive Conflict Resolution

Users can edit freely on airplanes or weak Wi-Fi. Every local change persists immediately to local disk and enters a durable ordered sync queue. When connectivity returns, Summon resolves concurrent multi-computer edits deterministically and **never silently destroys text**:

| Conflict Type | Example | Deterministic Resolution Rule |
| --- | --- | --- |
| **Different Cards / Different Workspaces** | Computer 1 edits Card A; Computer 2 edits Card B. | Clean parallel sync; zero conflict. |
| **Different Fields on the Same Card** | Computer 1 moves Card A to `(400, 200)` and changes its background color; Computer 2 edits Card A's Snippet body text. | **Field-level merge:** Computer 1's frame/color AND Computer 2's body text are both preserved automatically! Zero conflict banner needed. |
| **Same Field Edited Concurrently Offline** | Computer 1 and Computer 2 both edit Card A's Snippet body offline and reconnect later. | **Latest-timestamp wins as active state + Automatic Conflict Backup:** The later edit becomes the active card content, AND the earlier competing edit is **guaranteed to be saved as a labeled Version History snapshot** (`"Conflict backup from Alex's MacBook Air"`). Card A displays a subtle dismissible **"Conflict saved in History"** pill in its editor with a 1-click **"Compare & Restore"** button opening the side-by-side diff! |
| **Edit vs. Delete (Card)** | Computer 1 edits Card A's body offline while Computer 2 deletes Card A. | **Edit wins over Delete (preserve work):** Card A stays alive with Computer 1's edits; Computer 2's delete action is recorded in Workspace Activity Log so the user can re-delete if intentional. |
| **Edit vs. Delete (Workspace)** | Computer 1 adds/edits cards in Workspace `"Sales"` offline while Computer 2 deletes Workspace `"Sales"`. | **Edit wins over Delete:** Workspace `"Sales"` is restored with Computer 1's new/edited cards (with a clear notice in Workspace Activity Log). |
| **Remote Workspace Delete With `Local Only` Cards Present** | Computer 2 deletes synced Workspace `"Engineering"`, while Computer 1 has `Local Only` cards inside `"Engineering"`. | **Never delete `Local Only` cards silently:** Synced cards move to Cloud Trash per the remote delete, while `"Engineering"` converts on Computer 1 to a **`Local Only`** workspace keeping its surviving `Local Only` cards intact, with a clear notice that the synced cards were deleted on Computer 2 (recoverable from Trash). |
| **Same Card Reordered / Renamed Differently** | Computer 1 renames Card A to `"Prompt v2"`; Computer 2 renames Card A to `"Prompt Final"`. | Latest timestamp wins for `title`; the losing title is preserved in the Conflict Backup revision in Version History. |
| **Custom Theme Edited Concurrently** | Computer 1 tweaks `"Ocean Frost"` blur radius; Computer 2 tweaks `"Ocean Frost"` accent color. | Field-level merge on independent theme fields; same-field collision keeps the latest timestamp on `"Ocean Frost"` and duplicates the competing edit as **`"Ocean Frost (Conflict — [Device Name])"`** in `My Themes` so neither edit is lost. |

### Worked Example 2 — Offline Airplane Conflict Without Data Loss
> 1. On a flight (offline), Maya opens her `"Code Review"` snippet card on her MacBook Air and adds a new Security Checklist paragraph at `10:15 AM`.
> 2. Earlier that morning (`10:05 AM`), her desktop Mac at home had an unsynced edit adding a Performance Checklist paragraph to the exact same card before sleeping.
> 3. Both computers come online at `2:00 PM`.
> 4. Summon syncs both changes: because both modified the card body (same field) from the same base revision, the `10:15 AM` edit becomes active **and** the `10:05 AM` edit is automatically saved in Version History labeled **`Conflict backup · Home Mac Studio`**.
> 5. Next time Maya opens `"Code Review"`, a calm amber bar in the Card Editor reads: *"An offline edit from Home Mac Studio was saved in Version History."* She clicks **Compare**, copies the Performance Checklist paragraph into the live card, and clicks **Dismiss**—zero work lost!

---

## 10. Unified Local Storage & Cross-Platform Integration

In alignment with [Local Storage & Unification](../storage/local-storage-and-unification.md) and [Unified Local Storage Plan](../../projects/unified-storage-app-group-plan.md):
- **macOS Dual-Build Unification:** Where signed `Summon` (Mac App Store) and `Summon Direct` share the unified App Group container on the same Mac, sync state (per-entity cursors, pending offline queue, sync ON/OFF preferences, local terminal overrides, and cached local history) lives alongside workspace data inside that container so switching builds never triggers a redundant full re-sync or loses offline queued edits.
- **Windows Unified Storage:** Summon Windows stores workspace and sync state in its single local data directory (`%LOCALAPPDATA%\Summon\`), with auth credentials kept strictly in Windows' encrypted per-user credential storage.
- *Implementation note (non-normative):* Unified local SQLite WAL persistence (`summon.sqlite`) and the Sync engine architecture are specified in [Personal Cloud Sync Technical Design](../../projects/personal-cloud-sync-design.md).

---

## 11. Quotas, Edge Cases & Error Recovery Matrix

**Account Soft Quotas:** `2 GB` total cloud storage (text + deduplicated label images + history), up to `25,000` cards, and up to `200` pinned Named Versions per card.

| Edge Case | Required Behavior |
| --- | --- |
| **Account Storage Quota Reached** | Local editing continues uninterrupted; cloud upload pauses with an explicit banner in Settings → Account (*"Cloud storage limit reached (2 GB). Free space by emptying Trash or removing unused label images, or upgrade your plan."*). |
| **Cloud Sync Subscription Lapsed** | All existing local workspaces and cards remain 100% readable, copyable/runnable, editable, and exportable forever (if the user owns `$29` `Summon Pro`, unlimited workspaces & cards remain unlocked forever; otherwise Free caps of `1` workspace / `15` active cards apply only to *net-new* creations); syncing pauses cleanly; cloud data remains safely archived (read-only and exportable via `.summon.json`) for at least **90 days** and resumes syncing automatically upon resubscribing to Cloud Sync. |
| **Active Custom Theme Deleted on Another Computer** | Falls back cleanly to that custom theme's underlying built-in base theme (or `Studio` if unavailable), matching [Themes & Theme Studio §7.4](../appearance/themes-and-theme-studio.md#74-custom-themes-lifecycle-my-themes). |
| **Card Editor Open When Remote Update Arrives for That Exact Card** | If the user is **not** actively typing (clean editor), update smoothly in place. If the user **is** actively editing dirty unsaved text in the open editor, do **not** yank their cursor mid-sentence—apply field-level merge for untouched fields, and defer/treat same-field remote updates through the non-destructive conflict backup flow once editing pauses! |
| **Clock Skew Between Two Computers** | Server assigns canonical authoritative server-received ordering & logical revision counters; client timestamps are only a tie-breaking hint, so a computer with a wrong system clock can never permanently lock out newer edits. |
| **Corrupted Local Cache / Re-Download Needed** | Settings → Account → Advanced provides **"Reset Local Sync Cache & Re-Sync from Cloud"** (preserving any `Local Only` workspaces untouched!). |

---

## 12. UI & Technical Design References

- **Visual & Component Blueprint (`SYNC-OQ-07b`):** [Personal Cloud Sync UI & Web Portal Design](../../projects/personal-cloud-sync-ui-design.md#3-granular-sync-controls-option-b-dialog--merge-modals-sync-oq-07b)
- **Engineering Architecture (`summon.sqlite`, API, Conflict Engine):** [Personal Cloud Sync Technical Design](../../projects/personal-cloud-sync-design.md)
