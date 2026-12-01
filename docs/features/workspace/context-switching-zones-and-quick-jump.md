# Feature Spec: Context-Aware Auto-Profile Switching, Spatial Zones & Overlay Quick-Jump

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Overlay Quick-Jump (`⌘K` / `Ctrl+K`)** and **`⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` Profile Hotkeys** are **Basic (Free)**; **Context-Aware Auto-Profile Switching** and **Spatial Zones** are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Profiles & Master List](./profiles-and-master-list.md), [Spatial Canvas & Layout](./spatial-canvas-and-layout.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Accessibility & Performance](../platform/accessibility-and-performance.md), [Local Storage & Unification](../storage/local-storage-and-unification.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP08`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-FLOW-*`)

---

## 1. Purpose & Motivation

As a user grows from 5 cards in one profile to 60+ cards across `Coding`, `Design`, `Writing`, and `Meetings`, three friction points emerge:
1. Manually switching profiles every time you move from Cursor to Figma to Zoom breaks `< 150 ms` flow.
2. A board with 20+ cards starts to feel visually crowded without lightweight spatial grouping.
3. Keyboard-first developers want to jump straight to (or trigger) any card across *any* profile in 3 keystrokes without touching the mouse.

This specification defines three cohesive spatial navigation upgrades that preserve Summon's calm visual craft: **Context-Aware Auto-Profile Switching**, **Spatial Zones**, and **Overlay Quick-Jump (`⌘K` / `Ctrl+K`)**.

---

## 2. Context-Aware Auto-Profile Switching

### 2.1 Application Binding Rules (Per Profile)
Inside **Profile Settings** (accessible from the Profile Switcher → Manage Profiles, or Settings → Profiles), any profile can be bound to **one or more host applications**:
- **Zero Extra Permissions Required:** Uses the exact same frontmost external application identity Summon already reads to restore focus (`bundleIdentifier` on macOS, e.g., `com.todesktop.230313mzl4w4u92` / `com.apple.dt.Xcode`; normalized executable name on Windows, e.g., `Cursor.exe`, `Code.exe`, `Figma.exe`).
- **Simple Picker UX:** Clicking **"+ Bind App…"** shows a clean searchable list of **currently running apps + installed apps** (with real app icons and display names—users never have to type raw bundle IDs or `.exe` names!).
- **Cross-OS Semantic App Matching (Smart Portability):**
  - Common cross-platform apps (VS Code, Cursor, Chrome, Firefox, Figma, Slack, Discord, Obsidian, Notion, Zoom, Spotify) store canonical cross-OS hints alongside OS-specific IDs so binding `"VS Code"` or `"Figma"` on macOS automatically matches the corresponding Windows app when synced or imported (with per-OS additions preserved cleanly without overwriting each other!).
- **Global Master Toggle:** **Settings → General → Auto-Switch Profiles by Active App** (default **ON** once at least one binding exists; 1-click toggle to pause globally).

### 2.2 Evaluation, Priority & Manual Override Lock
When the user summons Summon (or Hold-to-Peeks) while an external app `App X` is active:
1. **Check Manual Profile Lock First:** If the user explicitly clicked the subtle **Lock Profile (`🔒`)** toggle in the top HUD pill, Summon stays on the locked profile until unlocked—auto-switching NEVER overrides an explicit lock!
2. **Check App Bindings:**
   - If exactly one profile is bound to `App X`: Summon switches directly into that profile **before frame 1 paints** (zero visual flash of the wrong profile, staying well inside the `< 150 ms` summon budget!).
   - If multiple profiles bind `App X`: the profile with the lowest explicit rule priority (reorderable in Settings → Profiles, default creation order) wins deterministically.
   - **If NO profile binds `App X`:** Summon stays on the **last manually selected / fallback profile** (or the user's optional designated **"Default Fallback Profile"** in Settings)—so switching momentarily to Finder or Calculator never jarringly resets your board!
3. **Manual Switch Never Fights You:** If Summon auto-switched to `"Coding"` over Cursor, and the user manually switches to `"Personal"` while the overlay is open, Summon stays on `"Personal"` for the rest of that invocation (and displays a subtle **`Auto · Cursor`** badge on the Profile Switcher whenever a profile was chosen automatically, with 1 click to **Lock** or jump to **Binding Settings**).

### 2.3 Instant Keyboard Profile Switching (Basic — Free)
While the Summon overlay is open (and keyboard focus is NOT inside a text input, terminal, or browser):
- Pressing **`⌘1` through `⌘9` (macOS)** or **`Ctrl+1` through `Ctrl+9` (Windows)** switches instantaneously to the 1st–9th profile in profile order!
- Pressing **`⌘[` / `⌘]` (macOS)** or **`Ctrl+[` / `Ctrl+]` (Windows)** cycles to the previous/next profile cleanly.
- Holding `⌘` / `Ctrl` displays subtle number hints beside profiles in the Profile Switcher dropdown.

---

## 3. Spatial Zones (Visual Grouping Frames)

### 3.1 Purpose & Layering
**Spatial Zones** are optional, lightweight, labeled translucent frames placed on the canvas **strictly behind** Dedicated Cards (Layer 2.5 in [Spatial Canvas & Layout §2.3](./spatial-canvas-and-layout.md#23-stacking-order-zindex)—above the Shift-to-grid guides, below all cards and panels).

### 3.2 Creating, Styling & Editing a Spatial Zone
- **Creation Entry Points:**
  - Click **`+ Zone`** in the Master List footer or right-click empty canvas space → **New Spatial Zone**, OR
  - Select **"Wrap in Zone"** from a card's context menu to create a padded zone neatly framing that card.
- **Properties:**
  - **Label:** Concise header title at the top-left of the zone (e.g., `"AI Prompts"`, `"Dev Servers"`, `"Today's Focus"`, `"Brand Assets"`), inline-editable by double-clicking the zone title.
  - **Subtle Theme-Matched Tint:** 8 muted, WCAG-safe translucent tints (`Neutral` [default], `Slate`, `Blue`, `Teal`, `Green`, `Amber`, `Rose`, `Violet`) that adapt automatically to Light/Dark mode and all 18 Summon themes so zones organize visually without loud neon boxes.
  - **Geometry:** Independent `(x, y, width, height)` in logical coordinates (`default 420 × 320`, `minimum 180 × 120`), 8-edge resizable with live `16`-pt `Shift`-to-grid snapping and non-destructive smaller-display clamping.
  - **Delete Zone (Strictly Non-Destructive to Cards):** Deleting a Spatial Zone removes **only** the background frame—every card inside it stays completely untouched in place!

### 3.3 Dynamic Spatial Containment & Group Movement
Zones use **natural spatial containment** (no rigid parent-child lock-in!):
- **Moving a Zone Moves Its Cards Together:**
  - Dragging a Zone's **header strip** smoothly translates the Zone AND every visible dedicated card whose center point currently lies inside the Zone's bounds—preserving exact relative offsets and supporting `16`-pt `Shift`-to-grid snapping!
  - Holding **`Option` (macOS) / `Alt` (Windows)** while dragging a Zone's header moves *only* the Zone frame itself without dragging the cards inside (making reframing effortless!).
- **Moving Individual Cards Freely:**
  - Dragging any card into a Zone smoothly highlights the Zone's hairline border on drop (visual confirmation that the card now sits inside that Zone).
  - Dragging a card out of a Zone removes it from the Zone immediately with zero friction.
- **Clicking Empty Space Inside a Zone:**
  - Clicking empty background inside a Zone does **NOT** accidentally dismiss Summon if the user was aiming to select/drag the Zone header; clicking empty canvas backdrop outside all Zones still dismisses Summon normally (or clicking inside a Zone body when not dragging can optionally dismiss—see `OQ-FLOW-03`!).
- **Collapsible Zone Drawer (Optional Header Chevron `⌄`):**
  - Clicking a Zone's top-left collapse chevron collapses the Zone into a sleek compact horizontal header pill showing its title + card count (e.g., **`Dev Servers · 4`**), temporarily tucking its contained cards cleanly out of view (while keeping them 100% accessible in the Master List, `@` search, Quick-Jump, and keeping any running Terminal/Browser/Timer sessions alive—showing a pulsing running glow dot right on the collapsed Zone pill if any contained card is running!).
  - Clicking the collapsed Zone pill expands all its cards straight back to their exact stored coordinates!

---

## 4. Overlay Quick-Jump (`⌘K` / `Ctrl+K`) — Basic (Free)

### 4.1 Trigger & Scope
While the Summon overlay is open (and focus is NOT inside a text input, terminal, or browser):
- Press **`⌘K` (macOS)** or **`Ctrl+K` (Windows)** — OR simply click the compact search icon in the top HUD pill — to open the centered **Quick-Jump Command Palette** (`width 520` pt, max `8` visible rows, virtualized across `3,000+` cards in `< 15 ms`!).
- **Scope Toggle (Instant `Tab` or Pill Click):**
  - **`Current Profile`** *(Default — fastest)*: Searches all cards in the active profile (including cards hidden from the canvas!) plus quick workspace actions (`New Card…`, `New Zone`, `Switch Theme…`, `Unpin All`).
  - **`All Profiles`**: Searches cards across *every* profile (showing a subtle profile badge pill on each row) AND lets you switch profiles by name!

### 4.2 Ranking & Actions
- Uses Summon's exact **3-tier field-priority search engine** (Tier 1: Title → Tier 2: Description → Tier 3: Own Literal Content; prefix matches first) plus recent-use boost when the query is empty (showing your 6 most recently activated cards first!).
- **Keyboard Actions on the Highlighted Result:**
  - **`Enter`:** Executes the card's primary action immediately (copies/auto-pastes Snippet, opens Fill-In Popover if variables exist, runs Terminal if idle, expands Browser, runs Action/Macro/AI Transform, starts/pauses Timer). If the card is in another profile, switches smoothly to that profile (or copies directly without disrupting the current profile for Snippets!).
  - **`⌥+Enter` (macOS) / `Alt+Enter` (Windows):** Copies Snippet without Auto-Paste.
  - **`⌘E` / `Ctrl+E`:** Opens the card directly in the Shared Card Editor.
  - **`⌘P` / `Ctrl+P`:** Pins / unpins the card (Pro).
  - **`⌘L` / `Ctrl+L` (Locate):** Closes Quick-Jump and spotlights the card on the canvas with a 1.5-second ambient target glow pulse (switching to its profile if needed, or revealing it in the Master List if hidden from canvas!).
  - **`Esc`:** Closes Quick-Jump and keeps the overlay open.

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported in `.summon.json`):**
  - **Spatial Zones:** Stable UUID, owning `profileId`, label, tint preset, logical `(x, y, width, height)`, `zIndex`, and collapsed boolean.
  - **Profile App Bindings (Canonical Cross-OS App Hints):** Travel cleanly across devices!
- **Portable With Per-OS Family Scope:**
  - OS-specific app identifiers inside Profile App Bindings (macOS bundle IDs stay scoped to macOS; Windows `.exe` names stay scoped to Windows—never overwriting each other on sync!).
- **Strictly Local:** Manual Profile Lock toggle state and Quick-Jump recent-activation recency boost.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (Seamless IDE → Figma → Zoom Auto-Morphing):** User binds `"Coding"` to Cursor + Xcode, `"Design Kit"` to Figma, and `"Calls"` to Zoom. Working in Cursor and pressing `⌃Space` reveals `"Coding"` instantaneously. Switching to Figma and pressing `⌃Space` reveals `"Design Kit"` (brand swatches, SVG Drop Shelf, Figma shortcut cheat sheet) with zero manual profile switching.
- **Example 2 (Dragging a Full "Dev Servers" Spatial Zone):** User places 3 Terminal cards and 1 localhost Browser card inside a subtle blue-tinted `"Dev Servers"` Spatial Zone on the left side of their monitor. Wanting more room for prompts on the left, they drag the `"Dev Servers"` header strip to the right edge—all 4 cards glide cleanly together as one unit!
- **Example 3 (Collapsed Zone With a Running Dev Server):** User collapses the `"Dev Servers"` Zone into its compact header pill. Because `@ApiTerminal` inside it is actively running `node`, the collapsed pill shows a soft pulsing blue glow dot beside **`Dev Servers · 4`**.
- **Example 4 (Cross-Profile Quick-Jump):** User is currently in `"Coding"`, needs their personal mailing address stored in `"Personal"`, presses `⌃Space` → `⌘K` → switches scope to `All Profiles` → types `addr` → presses `Enter` → copies/auto-pastes their address and returns straight to their app in 1.5 seconds!

---

## 7. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-FLOW-03` | Whether clicking empty space *inside* a Spatial Zone body should dismiss the Summon overlay or stay open | Open | **Dismiss the overlay** on click inside empty Zone space (matching backdrop-click muscle memory across the entire canvas!), while reserving dragging/clicking the Zone's **header strip and 8 resize edges** strictly for Zone manipulation. |
| `OQ-FLOW-04` | Behavior when two Spatial Zones overlap and a card sits in the intersection | Open | The top-most Zone (`highest zIndex`) containing the card's center owns the card during a Zone drag; nested Zones inside Zones are disallowed to keep containment simple and predictable. |
