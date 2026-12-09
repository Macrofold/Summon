# Feature Spec: Context-Aware Auto-Profile Switching, Spatial Zones & Overlay Quick-Jump

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS, Windows, and Cloud Sync backend; interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-08`
- **Tier:** **All Tiers (Included in Summon Free)** — Spatial Zones, Overlay Quick-Jump (`⌘K` / `Ctrl+K`), Profile App Bindings, and `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` Profile Hotkeys are unlocked across all tiers (`Summon Free` includes `1` Workspace and `15` active Cards; `Summon Pro` and `Summon Cloud Sync` unlock Unlimited Workspaces so multi-workspace switching and per-app workspace morphing scale without caps — see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))
- **Related Specs:** [Profiles & Master List](./profiles-and-master-list.md), [Spatial Canvas & Layout](./spatial-canvas-and-layout.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Accessibility & Performance](../platform/accessibility-and-performance.md), [Local Storage & Unification](../storage/local-storage-and-unification.md)

## Maintained records

- Technical Design: [Wave 1 Design (Auto-Switch & Quick-Jump)](../../projects/composable-foundation-and-wave1-design.md) · [Wave 3 Design (`Spatial Zones`)](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP08a`, `EXP08b`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-FLOW-03`–`04` resolved)*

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

### 2.3 Instant Keyboard Profile Switching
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
- **Properties & First-Class Editing:**
  - **Unified Canvas Element Inspector:** Clicking the top-right **Edit** (`slider.horizontal.3` / `SlidersHorizontal`) button on any Zone (or **Edit Zone…** in its context menu) opens the same movable, resizable floating Inspector window used for Cards, positioned contextually beside the Zone. From here users can edit the Zone's **Title**, optional **Description** (shown on hover), **Appearance Theme Binding** (`Workspace Theme`, any of the 43 built-in themes or `My Themes`, or `Custom` with **Save as Theme…**), an always-visible **Editable Blur Bar (`0%–100%`)** + **6 Frost Types** + **Light/Dark Fill Opacity**, **Quick Accent Tint** chips, independent **Light & Dark** colors, frame/border/radius/shadow/font knobs, minimize/expand state, and safe deletion options.
  - **Subtle Mostly-Transparent Frosted Glass by Default (Editable Blur Bar):** Each Spatial Zone defaults to `Workspace Theme` with subtle mostly-transparent frosted blur (`Clear Frost` at `12%` ≈ `3.2 px` optical blur and `5–6%` fill opacity) across every theme (respecting OS Reduce Transparency and skipping redundant nested blur layers when full-overlay backdrop blur is active). Dragging the Zone's Blur Strength bar to `0%` (or selecting `None`) switches the Zone cleanly to an unblurred surface; dragging up to `100%` increases frosted optical blur smoothly.
  - **Label & Focus Indicator:** Concise title at the top-left of the zone (inline-editable via hover-revealed pencil icon or double-click). Clicking/focusing a Zone brings it to the front of Layer 2.5 and displays a **dotted accent border** and deeper focus drop shadow; pressing `Delete` / `Backspace` while a Zone is focused removes it cleanly without deleting contained cards.
  - **Subtle Theme-Matched Tint & Custom Light/Dark Appearance:** Muted, WCAG-safe accent tints (`Neutral`, `Slate`/`Indigo`, `Blue`, `Teal`, `Green`, `Amber`, `Rose`, `Violet`) plus full Light/Dark composable appearance knobs matching Cards ([Themes & Theme Studio §3.1](../appearance/themes-and-theme-studio.md#31-composable-per-component-appearance-knobs-light--dark-independent)).
  - **Geometry:** Independent `(x, y, width, height)` in logical coordinates (`default 420 × 320`, `minimum 180 × 120`), 8-edge resizable with live `16`-pt `Shift`-to-grid snapping and non-destructive smaller-display clamping.
  - **Delete Zone (Strictly Non-Destructive to Cards by Default):** Deleting a Spatial Zone removes only the background frame while leaving every card inside untouched in place, with an explicit confirmation choice in the Zone Inspector when the zone contains cards (`Delete Zone (Keep Cards)` vs. `Delete Zone & N Cards`).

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
- **Minimize / Collapse & Independent Dual-State Geometry (`expandedFrame` + `collapsedFrame`):**
  - Clicking a Zone's header **Minimize (`–` / `⌄`)** button tucks all cards whose centers currently lie inside that Zone cleanly out of view on the canvas (while keeping them 100% accessible in the Master List, `@` search, and Quick-Jump, and keeping any running Terminal, Browser, Timer, Macro, or AI sessions alive—displaying a pulsing running-glow or amber-attention dot right on the minimized Zone tile if any contained card is active!).
  - **Default Minimized Shape (First Collapse):** Collapses cleanly to a compact **draggable square tile** (`112 × 112` logical pt, minimum `72 × 48` pt, anchored initially at the Zone's top-left corner) displaying the Zone's label, card count, and any active running indicator.
  - **Freely Draggable & 8-Edge Resizable in BOTH Minimized and Expanded States:**
    - While **Minimized**, the user can drag the collapsed Zone anywhere on the canvas AND resize/reshape it from any of its **8 outer edges and corners** into any custom rectangle, strip, or square (supporting live `16`-pt `Shift`-to-grid snapping)! That custom minimized size and position is saved persistently as `collapsedFrame`—every future minimize returns to that exact reshaped size!
    - Clicking **Expand (`+` / double-clicking the minimized Zone)** restores the Zone to its exact saved **`expandedFrame`** (resizing or moving the expanded Zone updates `expandedFrame` independently without overwriting your custom `collapsedFrame`!).
    - **Relative Card Offset Continuity:** If the user drags a Minimized Zone from the left side of the monitor to the right side and later expands it (or expands it in place), its contained cards stay positioned cleanly at their preserved relative offsets inside `expandedFrame` (clamped non-destructively inside usable screen bounds).

---

## 4. Overlay Quick-Jump (`⌘K` / `Ctrl+K`)

### 4.1 Trigger & Scope
While the Summon overlay is open (and focus is NOT inside a text input, unlocked Scratchpad editor, terminal, or browser—where `⌘K` / `Ctrl+K` performs its local editor or terminal shortcut, such as inserting a Scratchpad link):
- Press **`⌘K` (macOS)** or **`Ctrl+K` (Windows)** — OR simply click the compact search icon in the top HUD pill — to open the centered **Quick-Jump Command Palette** (`width 520` pt, max `8` visible rows, virtualized across `3,000+` cards in `< 15 ms`!).
- **Scope Toggle (Instant `Tab` or Pill Click):**
  - **`Current Profile`** *(Default — fastest)*: Searches all cards in the active profile (including cards hidden from the canvas!) plus quick workspace actions (`New Card…`, `New Zone`, `Switch Theme…`, `Unpin All`).
  - **`All Profiles`**: Searches cards across *every* profile (showing a subtle profile badge pill on each row) AND lets you switch profiles by name!

### 4.2 Ranking & Actions
- Uses Summon's exact **3-tier field-priority search engine** (Tier 1: Title → Tier 2: Description → Tier 3: Own Literal Content; prefix matches first) plus recent-use boost when the query is empty (showing your 6 most recently activated cards first!).
- **Keyboard Actions on the Highlighted Result:**
  - **`Enter`:** Executes the card's primary action immediately (copies/auto-pastes Snippet, opens Inline Merge-Tag Filler if interactive placeholders exist, runs Terminal if idle, expands Browser or AI Quick Chat, runs Launcher/Macro/AI Task, starts/pauses Timer). If the card is in another profile, switches smoothly to that profile (or copies directly without disrupting the current profile for Snippets!).
  - **`⌥+Enter` (macOS) / `Alt+Enter` (Windows):** Copies Snippet without Auto-Paste.
  - **`⌘E` / `Ctrl+E`:** Opens the card directly in the Shared Card Editor.
  - **`⌘P` / `Ctrl+P`:** Pins / unpins the card on screen.
  - **`⌘L` / `Ctrl+L` (Locate):** Closes Quick-Jump and spotlights the card on the canvas with a 1.5-second ambient target glow pulse (switching to its profile if needed, or revealing it in the Master List if hidden from canvas!).
  - **`Esc`:** Closes Quick-Jump and keeps the overlay open.

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported in `.summon.json`):**
  - **Spatial Zones:** Stable UUID, owning `profileId`, title, optional `zoneDescription`, tint preset, `surfaceStyle`, unified `appearance` binding (`workspace` / `theme` / `custom` with Light/Dark composable knobs and editable blur bar), legacy Light/Dark surface color fields, independent `expandedFrame` `(x, y, width, height)` and `collapsedFrame` `(x, y, width, height)`, `zIndex`, and `isMinimized` boolean (along with member card IDs captured while minimized so expanding restores exact membership).
  - **Profile App Bindings (Canonical Cross-OS App Hints):** Travel cleanly across devices!
- **Portable With Per-OS Family Scope:**
  - OS-specific app identifiers inside Profile App Bindings (macOS bundle IDs stay scoped to macOS; Windows `.exe` names stay scoped to Windows—never overwriting each other on sync!).
- **Strictly Local:** Manual Profile Lock toggle state and Quick-Jump recent-activation recency boost.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (Seamless IDE → Figma → Zoom Auto-Morphing):** User binds `"Coding"` to Cursor + Xcode, `"Design Kit"` to Figma, and `"Calls"` to Zoom. Working in Cursor and pressing `⌃Space` reveals `"Coding"` instantaneously. Switching to Figma and pressing `⌃Space` reveals `"Design Kit"` (brand swatches, SVG File Board, locked Figma shortcut Scratchpad) with zero manual profile switching.
- **Example 2 (Dragging a Full "Dev Servers" Spatial Zone):** User places 3 Terminal cards and 1 localhost Browser card inside a subtle blue-tinted `"Dev Servers"` Spatial Zone (`460 × 360`) on the left side of their monitor. Wanting more room for prompts on the left, they drag the `"Dev Servers"` header strip to the right edge—all 4 cards glide cleanly together as one unit!
- **Example 3 (Minimizing & Custom-Reshaping a Zone With a Running Server):** User clicks Minimize (`–`) on `"Dev Servers"`. It collapses into a `112 × 112` square tile; the user drags its right edge to reshape it into a tidy `180 × 64` wide badge in the top corner. Because `@ApiTerminal` inside it is actively running `node`, the `180 × 64` minimized Zone tile shows a soft pulsing blue glow dot beside **`Dev Servers · 4`**. Expanding it restores the `460 × 360` Zone and all 4 cards; minimizing it again returns straight to `180 × 64`!
- **Example 4 (Cross-Profile Quick-Jump):** User is currently in `"Coding"`, needs their personal mailing address stored in `"Personal"`, presses `⌃Space` → `⌘K` → switches scope to `All Profiles` → types `addr` → presses `Enter` → copies/auto-pastes their address and returns straight to their app in 1.5 seconds!

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-FLOW-03` | Clicking inside an expanded Spatial Zone body | **Resolved** | Clicking a Spatial Zone focuses it (displaying its dotted focus border and allowing `Delete` key removal) instead of dismissing Summon, while clicking empty canvas backdrop outside all Zones dismisses Summon cleanly. |
| `OQ-FLOW-04` | Behavior when two Spatial Zones overlap and a card sits in the intersection | **Resolved** | Highest-`zIndex` Zone containing the card's center owns it during group drag or minimize; nested Zones are disallowed ([Wave 3 Design §4.2](../../projects/workbench-cards-and-wave3-design.md#42-containment-120-hz-group-drag--backdrop-click-oq-flow-03--oq-flow-04-resolved)). |
