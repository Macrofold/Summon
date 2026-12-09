# Feature Spec: Independent Profiles & Movable Master List

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows, including movable top Control Bar + attached Cards dropdown on macOS, Auto-Profile Switching, `⌘1`–`⌘9` / `Ctrl+1`–`9` hotkeys, Quick-Jump & Starter Gallery entry points)*
- **Last Updated:** `2026-12-04 00:56 EST`
- **Related Specs:** [Spatial Canvas & Layout](./spatial-canvas-and-layout.md), [Card Creation & Type System](./card-creation-and-type-system.md), [Context Switching, Zones & Quick-Jump](./context-switching-zones-and-quick-jump.md), [Onboarding & Starter Boards](./onboarding-and-starter-boards.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [JSON Import & Export](../storage/json-import-export.md)

---

## 1. Purpose & Motivation

Users wear different hats throughout the day—coding in one project, managing a different client, running a tabletop game, or drafting emails. **Profiles** isolate distinct spatial cockpits cleanly so boards never turn into cluttered walls of 200 unrelated tiles, while the **Master List** gives a fast searchable directory of *every* card in the active profile—including cards temporarily hidden from the freeform canvas.

---

## 2. Independent Profiles

### 2.1 Profile Isolation Guarantees
Each Profile owns its own completely isolated workspace:
- **Cards & Layout:** Every card belongs to exactly one `profileId` with its own canvas coordinates, visibility state, and `zIndex`.
- **Reference Graph Boundary:** Live `@` references and derived **Used by** backlinks exist **strictly within a single profile**. Cross-profile live references are forbidden by design (ensuring profiles remain self-contained, deletable, and cleanly exportable).
- **Master List State:** Each profile remembers its own Master List floating panel frame `(x, y, width, height)` and vertical pixel scroll offset.
- **Theme & Surface Styling:** Each profile owns its own independent theme selection, physical surface finish, backdrop blur/tint, running-glow color, and Theme Studio overrides (`ProfileThemeSettings`). Changing a theme affects only that profile (and any uncustomized `theme_default` cards inside it), while **Appearance Mode** (`System`/`Light`/`Dark`) and the **My Themes** saved library remain shared across profiles.
- **First-Launch Default:** On first launch with no existing store, Summon creates one empty profile named **`Personal`** and selects it as the active profile.

### 2.2 Profile Creation, Renaming & Deletion Rules
- **Name Validation (Create & Rename):**
  - Leading and trailing whitespace is trimmed before validation and storage.
  - Blank or whitespace-only names are rejected with an inline error (`"Profile name cannot be empty."`).
  - Profile names MUST be unique across all profiles using **case-insensitive** comparison (e.g., if `"Work"` exists, creating `"work"` or `" WORK "` is rejected with `"A profile named ‘...’ already exists."`).
  - Renaming a profile to its own name with different casing (e.g., `"work"` → `"Work"`) IS allowed.
- **Create Profile Behavior:**
  - Appends the new profile with an incrementing `creationOrder`, initializes a default top-right Master List frame, and switches directly into the newly created profile.
- **Delete Profile Behavior:**
  - **Final-Profile Guard:** If only **1 profile** remains, deletion is strictly disabled/rejected (`"You must keep at least one profile."`).
  - **Explicit Confirmation:** Deleting a profile prompts a confirmation modal explicitly naming the profile and showing its **exact card count** (e.g., `"Delete ‘Work’ and all 14 cards in it? This cannot be undone."`).
  - **Cleanup on Delete:** Terminates any running Terminal sessions and closes any open Browser sessions belonging to cards in that profile, deletes all cards/drafts in that profile, prunes any now-unreferenced label image assets from disk, and removes the profile.
  - **Active Profile Fallback:** If the deleted profile was the active profile, Summon cancels any in-flight copy/modal state and switches automatically to the **oldest remaining profile** (lowest `creationOrder`).

### 2.3 Profile Switching Contract
Switching from Profile A to Profile B MUST execute cleanly in under `200 ms` without stalling UI responsiveness:
1. Flush/commit any pending dirty edits asynchronously in the background.
2. Cancel any in-flight snippet copy/resolution from Profile A (a late completion from Profile A MUST NEVER dismiss Profile B or overwrite the clipboard).
3. Close transient modals/popovers, close the Card Editor (retaining any recoverable unfinished title drafts), and minimize any expanded Browser cards in Profile A (keeping their live background sessions alive!).
4. Activate Profile B, restoring Profile B's dedicated cards, Master List frame, and Master List scroll position.
5. Persist `lastSelectedProfileId` so Summon reopens directly into Profile B on next launch.

*(Note: Live Terminal processes, minimized Browser sessions, ticking Focus Timers, running Macro/AI tasks, and Tear-Off Pinned cards in Profile A continue running silently in the background when switching to Profile B; switching back to Profile A immediately reflects their live running state and glowing badges. Profiles may also switch automatically by frontmost host application or via `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` hotkeys per [Context Switching, Zones & Quick-Jump](./context-switching-zones-and-quick-jump.md).)*

---

## 3. Cards Dropdown (macOS Control Bar) & Master List Panel (Windows)

### 3.1 Presentation & Controls
- **macOS (Attached Top Control Bar Dropdown):** To keep the spatial canvas completely uncluttered, the Master List attaches directly as a **Cards dropdown** on the movable top Control Bar. Clicking the Cards button drops down the searchable list; clicking a card row highlights/focuses it on the canvas **without** auto-closing the dropdown so users can browse or toggle multiple cards smoothly.
- **Windows (Movable, Resizable Panel):** Floats on the canvas alongside dedicated cards (default placement: top-right, `320 × 520` logical points; minimum size `260 × 200`), freely draggable and 8-edge resizable with live `Shift`-to-grid snapping and per-profile saved bounds.
- **Shared Controls:**
  - Compact **Profile Switcher** button (shows active profile name + optional `Auto · <App>` badge when auto-switched; clicking the profile name opens the switcher with **Create Profile**, **Manage Profiles** with `"Sync to the cloud"` instant tooltips, **Lock Profile**, and **Browse Starter Boards…**).
  - **`+ New`** button (opens the New Card Type Picker modal) and **`+ Zone`** action.
  - Search input bar for instant live filtering of all cards in the active profile (cross-profile keyboard jump is available anytime via **`⌘K` / `Ctrl+K`** Quick-Jump).

### 3.2 List Behavior & Row Capabilities
- **Canonical Ordering:** When the search bar is empty, all cards in the active profile are listed in **case-insensitive title order** with a stable ID tie-breaker.
- **Live Search:** Typing in the Master List search bar filters cards using the exact same **3-tier field-priority search engine** as the `@` Mention Picker (Tier 1: Canonical Title → Tier 2: Description → Tier 3: Own Literal Content; prefix matches precede substring matches; matched excerpts highlight exact original substrings).
- **Virtualized Performance:** Supports `3,000+` cards smoothly via row virtualization while preserving exact per-profile vertical scroll offset across profile switches and overlay dismissals.
- **Per-Row Presentation & Actions:**
  - **Card Type Icon** (pulsating with the configured running glow color if that Terminal, Browser, Focus Timer, Macro, AI Task, or AI Quick Chat card is currently active/running—or Amber when waiting for input!).
  - **Title** + optional subtle subtitle (description or matched search excerpt).
  - **Click Row:** Executes the card's primary action (copies/auto-pastes Snippet, runs Terminal command if idle, expands Browser or AI Quick Chat card, runs Launcher/Macro/AI Task, starts/pauses Timer, or opens Checklist/Scratchpad/Reference/File Board).
  - **Dedicated Visibility Toggle (`Eye` icon):** Toggles `isDedicatedVisible` directly from the row without opening the editor:
    - Turning **OFF** hides the card from the freeform canvas while keeping it fully accessible in the Master List, `@` references, and backlinks (and preserving its stored canvas coordinates!).
    - Turning **ON** restores the card to its saved canvas frame (or assigns a clean cascading frame if it had never been displayed on the canvas before) and brings it to the front.
  - **Edit Button (`✎`):** Opens the Shared Card Editor for that card (row context menu also provides **Pin / Unpin Card** and **Duplicate**).

### 3.3 Soft Ambient Target Highlighting
- Hovering or keyboard-focusing a Master List row whose card is visible on the canvas (or hovering a **Used by** backlink row in the Card Editor) radiates a **soft, non-interactive ambient glow highlight** around that target card on the canvas (tinted with the user's configured highlight/glow color).
- The highlight renders on a dedicated top-most non-interactive layer so the target card is unmistakably locatable even on a crowded board, without blocking clicks or shifting layout.

---

## 4. Concrete Examples & Edge Cases

- **Example 1 (Hidden Utility Snippets):** A user creates 25 small boilerplate clause cards (e.g., `@ToneDirect`, `@OutputJSON`, `@SecurityRules`) that they only embed inside larger master prompts. They click the Eye toggle in the Master List to hide all 25 from the canvas, keeping their 2D canvas uncluttered with just their 8 master prompt cards while all 25 clause cards remain searchable via `@` and Master List.
- **Example 2 (Running Terminal Across Profile Switch):** User starts `npm run dev` in a Terminal card inside their `"Frontend"` profile, switches to their `"Writing"` profile to copy an email snippet, and switches back to `"Frontend"`. The dev server never stopped; the Terminal card's badge is still pulsing and its live output is intact.
- **Example 3 (Deleting Active Profile):** User has profiles `"Personal"` (created first), `"Work"`, and `"Staging"` (active, with 5 cards). User deletes `"Staging"`, sees `"Delete ‘Staging’ and all 5 cards in it?"`, confirms → all 5 cards and any active sessions in `"Staging"` terminate cleanly, and Summon switches to `"Personal"` (the oldest remaining profile).

---

## 5. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-PML-01` | Optional collapse/minimize toggle on Master List | Resolved | Deferred as optional post-W1 polish (keeping Master List always reachable via top HUD if added). |
| `OQ-PML-02` | Running indicator on Master List rows when canvas card is hidden | Resolved | **Yes.** The card type icon inside the Master List row pulses with the running glow color whenever the session is active, even when the dedicated canvas tile is hidden. |
