# Feature Spec: Spatial Canvas, Freeform Layout & Card Geometry

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows, including Spatial Zones, inline interactive cards, GPU-isolated 120 Hz drag & Tear-Off Pin chrome)*
- **Last Updated:** `2026-12-04 00:56 EST`
- **Related Specs:** [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Profiles & Master List](./profiles-and-master-list.md), [Card Creation & Type System](./card-creation-and-type-system.md), [Tear-Off Pinning & Hold-to-Peek](./tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](./context-switching-zones-and-quick-jump.md), [Card-Type Specs](../cards/README.md)

---

## 1. Purpose & Motivation

Summon's defining advantage over linear command launchers is **spatial muscle memory**. Users arrange cards freely on a 2D surface—making frequent prompts big and bold in one corner, grouping dev terminals along an edge, and keeping reference browsers neatly stacked—so their hand knows where to click before they even read a label.

---

## 2. Coordinate Space & Freeform Placement

### 2.1 Per-Card Geometry
Every card stores its own independent geometry relative to the canvas's usable top-left origin (`(0, 0)`):
- `x`, `y` — top-left corner position in DPI-independent logical points/pixels.
- `width`, `height` — card dimensions.
- `zIndex` — integer stacking order within the card's profile.
- **Default Size (New Card):** `240 × 144`.
- **Minimum Size:** `64 × 48`.
- **Usable Margin:** `8` logical points inset from all four usable display edges so cards can never be pushed out of reach.

### 2.2 New-Card Cascading Placement (Non-Disruptive)
When a new card is created in the active profile:
- It NEVER moves or reflows existing cards.
- It is placed at a reachable default location (preferring the left/center area away from the Master List when space allows, e.g., starting near `(56, 56)`), cascading diagonally by `24` logical points per creation step (wrapping across 10 vertical slots and 3 staggered column offsets of `64` points) and clamping within usable display bounds.
- It receives the highest `zIndex` in the active profile so it appears clearly on top.

### 2.3 Stacking Order (`zIndex`)
- Starting a drag or resize on a dedicated card brings that card to the front of all dedicated cards in the active profile (`zIndex = maxZIndex + 1`) and persists the updated stacking order.
- Canvas layering strictly separates functional tiers (bottom to top):
  1. Backdrop blur & subtle tint veil
  2. Shift-to-grid visual dot grid & alignment crosshairs (visible only while Shift-snapping)
  3. **Spatial Zones** *(Target — translucent visual grouping frames behind cards; see [Context Switching, Zones & Quick-Jump §3](./context-switching-zones-and-quick-jump.md#3-spatial-zones-visual-grouping-frames))*
  4. Dedicated Canvas Cards (ordered by `zIndex`)
  5. Soft ambient target highlight glow (non-interactive, radiates around highlighted card)
  6. Floating hover description popover
  7. Floating Master List panel
  8. Expanded Browser Card, AI Quick Chat & AI Task Result windows
  9. Shared Floating Card Editor
  10. Top HUD pill & status/error banners
  11. Floating popovers & modals (Inline Merge-Tag Filler, Quick-Jump `⌘K`/`Ctrl+K`, Card Type Picker, Profile modals, Delete/Cleanup confirmation alerts, Onboarding Welcome Card)

---

## 3. Dragging, 8-Edge Resizing & Live Shift-to-Grid Snapping

### 3.1 Drag vs. Click Disambiguation
- **Drag Threshold:** `4` logical points of pointer travel from pointer-down.
- Moving **less than 4 points** before pointer-up is interpreted strictly as a **Click** (invoking the card's primary action: copy/auto-paste Snippet, run Terminal command if idle, or expand Browser).
- Moving **4 points or more** transitions cleanly into a **Drag**:
  - Cancels any hover description popover immediately.
  - Brings the card to the front.
  - Gives subtle visual lift (gentle elevation/scale, disabled under Reduce Motion).
  - Constrains the card origin within `[8, usableWidth - cardWidth - 8]` and `[8, usableHeight - cardHeight - 8]` so a card can never be stranded off-screen.
  - Commits the final frame asynchronously to storage on pointer-up.
- **Interactive Mini-Terminal Exception:** When a Terminal card displays a live interactive mini-terminal on the canvas, dragging and click-to-run apply to the card's **top header strip**, while the interior terminal viewport passes clicks, typing, text selection, and scrolling straight to the embedded shell.

### 3.2 Native 8-Edge & Corner Window-Style Resizing
Every dedicated card, the Master List panel, the Shared Card Editor, and every Expanded Browser Card support continuous resizing from **all 8 perimeter zones**:
- **4 Edges:** Top, Bottom, Left, Right (invisible hit strip along the outer `8` logical points).
- **4 Corners:** Top-Left, Top-Right, Bottom-Left, Bottom-Right (invisible `14 × 14` hit zones layered above edges so corners always win cleanly at intersections).
- **Anchoring Behavior:** Dragging any edge or corner moves *only* the dragged edge(s) while anchoring the opposite edge(s) firmly in place—matching native OS window resizing.
- **Rock-Solid Resize Cursors:** Hovering over any edge or corner displays the appropriate directional resize cursor (`↔`, `↕`, `⤡`, `⤢`) **steadily without flickering or disappearing**. Hovering a card MUST NOT scale or shift the card's geometry in a way that fights the perimeter resize cursor.
- **Minimum & Maximum Enforcement:**
  - Dedicated card: minimum `64 × 48`, clamped inside usable display bounds (`8` pt margin).
  - Master List panel: minimum `260 × 200` (gracefully shrunk on ultra-small screens).
  - Shared Card Editor: minimum `420 × 440` (default `520 × 610`).
  - Expanded Browser Card: minimum `440 × 340` (default `860 × 620`).

### 3.3 Live `Shift`-to-Grid Snapping (Both Drag & Resize)
- **Grid Spacing:** `16` logical points relative to the usable canvas top-left origin `(0, 0)`—identical across every card, Spatial Zone, panel, and floating window so any two surfaces align flush to the exact same grid lines.
- **Always-Available Shift Grid & Live Mid-Interaction Snapping:**
  - Holding `Shift` at any moment while the overlay is open (outside text inputs/terminals) reveals a subtle screen-wide `16`-pt architectural alignment grid (paired local + passive global modifier monitoring on macOS; GPU-tiled CSS background on Windows).
  - Holding `Shift` **at any moment** during a drag or resize immediately snaps the active origin (on drag) or active moving edge(s) (on resize) to the nearest `16`-point grid line—**even if the mouse pointer is completely stationary when `Shift` is pressed or released**.
  - Releasing `Shift` mid-drag or mid-resize immediately returns to smooth freeform tracking from the pointer's current position; guides vanish cleanly when `Shift` is released or the overlay hides.
- **Applies Universally:** Works identically when dragging or resizing Dedicated Cards, Spatial Zones, the top Control Bar / Master List panel, the Shared Card Editor, and Expanded Browser / AI windows.

---

## 4. Non-Destructive Multi-Display Clamping

A user frequently creates a layout on a large external monitor (e.g., `2560 × 1440` or `3840 × 2160` @ 150%) and later summons Summon on a smaller laptop display (e.g., `1280 × 800`), or transfers a workspace between macOS and Windows machines with different screen sizes.

### Required Invariants
1. **Stored Coordinates Are Sacred:** Merely summoning Summon on a smaller display MUST **NEVER overwrite** the card's stored `(x, y, width, height)` in persistence.
2. **Temporary Display Adaptation:**
   - If a card's stored width or height exceeds the smaller display's usable bounds (minus `8` pt margins), it is temporarily shrunk to fit while respecting the `64 × 48` minimum.
   - If a card's stored `(x, y)` would place any part of the card off-screen or strand its top-right Edit button, it is temporarily shifted inside `[8, usableWidth - width - 8]` and `[8, usableHeight - height - 8]`.
3. **Full Restoration on Larger Display:** Returning to the larger display restores every unedited card to its exact original stored position and size.
4. **Intentional Edit Commits:** Only when the user *intentionally* drags or resizes a card does the new frame overwrite stored geometry.

---

## 5. Clean Header-Only & Inline Interactive Card Presentation

To keep the canvas serene, scannable, and free of visual clutter:
- **Action-Button Cards (`Snippet`, closed/minimized `Browser`, closed/minimized `AI Quick Chat`, non-mini `Terminal`, `Launcher`, `Macro`, `AI Task`):** Always render a clean **header-only surface**—NEVER dumping raw multiline prompt body text onto the canvas tile.
- **Purpose-Built Inline Surface Cards (`Checklist`, `Scratchpad`, `Reference`, `Focus Timer`, `File Board`, and mini-terminal-enabled `Terminal`):** Render their clean, purpose-built interactive/glanceable interior whenever sized above their minimum inline threshold (collapsing cleanly to a compact header + summary pill when resized tiny), while reserving the **top header strip** for dragging and the **8 outer edges** for window-style resizing!

### 5.1 Visual Modes on Canvas
- **No Body-Text Clutter:** Snippet cards NEVER dump raw multiline snippet body text onto the canvas tile.
- **Title Display:** Displayed in the active theme's title typeface, truncated cleanly to a maximum of **32 grapheme clusters** (`displayShortTitle`) on the canvas without altering the card's full stored canonical title.
- **Label Modes (`Text`, `Icon`, `Image`):**
  - **Text Mode:** Centered emphasized title.
  - **Icon Mode with Title Shown:** Displays the icon (inside a soft subtle badge when room permits) paired with the title (horizontal layout on wide/short strips where `width > height × 1.65` or `height < 86`; vertical centered stack on square/tall tiles).
  - **Icon Mode with Title Hidden (`showTitleOnCard = false`):** Displays a **hero-scaled icon** filling the card cleanly (`~56%` of the card's shorter inner dimension, clamped to `26–78` pt).
  - **Image Mode with Title Shown:** Displays the sanitized label image alongside or above the title (aspect-fit, rounded corners).
  - **Image Mode with Title Hidden:** Displays a **hero-scaled image** filling up to `~90% × 88%` of the inner card area.
  - **Fallback Safety:** If `showTitleOnCard` is off, yet the card has no valid icon or image, the title is shown automatically so a card is never blank.

### 5.2 Top-Left & Top-Right Card Controls
- **Top-Left Corner:** Always displays the **Card Type Corner Badge** (Snippet copy icon, Terminal icon, or Browser globe icon), glowing with a soft pulsating halo whenever a Terminal or Browser card has an active running process/session. (See [Card Creation & Type System](./card-creation-and-type-system.md).)
- **Top-Right Corner:**
  - **Browser Cards:** Always display the **Open in System Browser (`↗`)** circular button (when not dragging/resizing).
  - **All Cards (On Hover or Keyboard Focus):** Reveal crisp circular **Pin (`📌`)** *(Target — Tear-Off Pinning, Pro)* and **Edit (`✎`)** buttons in the top-right corner. Clicking either performs its action cleanly without triggering the card's primary click action.
  - **Currently Pinned Cards *(Target)*:** Show a calm **`Pinned`** status pill on the main canvas slot so users know the card is floating independently on the desktop.
- **Copy Confirmation Badge:** When a Snippet card is clicked, a centered accent-colored pill (`✓ Copied`) appears briefly over the card during dismissal.

### 5.3 Floating Hover Description Popover & Instant Action Feedback
- **When Shown:** Appears if a card has a non-empty Description, **OR** if the card hides its title (`showTitleOnCard = false`) so the user can still inspect the full title on hover/focus.
- **Instant Timing (`0 ms`, zero fade):**
  - Hovering or keyboard-focusing a card displays the action pill overlay and description popover **instantaneously (`0 ms`, no delay or fade)** and tears down cleanly when moving off.
  - Popovers are strictly keyed by target card ID so moving between vertically adjacent cards replaces the popover in place without sliding across neighbors.
  - Top-edge drag handles on header-only cards exclude hover action pills so moving to the handle never flashes the overlay; focused cards display a significantly stronger elevated drop shadow while unfocused card corner icons/titlebars dim subtly.
- **Positioning & Screen-Edge Flipping:** Positioned directly below the card (`6–10` pt gap), aligned with its left edge; automatically flips **above** the card when near the bottom display edge and shifts horizontally to stay completely within usable bounds.
- **Non-Blocking Rule:**
  - For compact descriptions (`≤ 220` characters), the popover is **non-hit-testing** so it NEVER steals hover state or blocks clicking adjacent cards or the card's own Edit button.
  - For long descriptions (`> 220` characters), the popover becomes a bounded scrollable surface (max height `180` pt) that stays open while the pointer bridges into it to scroll.
- Automatically hides whenever a drag, resize, or Card Editor opens.

---

## 6. Concrete Examples & Edge Cases

- **Example 1 (Mid-Drag Shift Snap):** User starts dragging a card smoothly to `(137, 83)`. Without moving the mouse, user presses and holds `Shift` → card snaps immediately to `(144, 80)` and the 16-pt dot grid + dashed crosshairs appear. User releases `Shift` while still holding mouse button → card returns immediately to `(137, 83)` and guides disappear.
- **Example 2 (Corner Resize Near Screen Edge):** User drags the top-left corner of a `240 × 144` card at `(100, 100)` up-left past `(0, 0)`. The top-left corner clamps cleanly at `(8, 8)` while the bottom-right corner remains rigidly anchored at `(340, 244)`.
- **Example 3 (Laptop vs. 5K Display):** User places a card at `(2100, 1100)` on a 2560×1440 monitor. Next day on a 1280×800 laptop, summoning Summon renders the card cleanly at `(1032, 648)` so it is clickable and editable. User clicks the card to copy its snippet without dragging it. Back on the 2560×1440 monitor, the card reappears at `(2100, 1100)`.
- **Example 4 (Hidden-Title Icon Card):** User sets a Terminal card to Icon Mode with a bolt icon and turns off "Show title on card". The bolt scales up as a bold centered hero icon; hovering the card reveals the floating popover showing the card's title (and description if set).

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-SCL-01` | Shift-to-grid snap spacing (`16` pt) | Resolved | Keep fixed at `16` logical points for clean consistency across presets, default card dimensions (`240 × 144` = `15 × 9` grid units), and cross-device layouts. |
| `OQ-SCL-02` | Multi-DPI coordinate storage on Windows | Resolved | **Always store and calculate in DPI-independent logical coordinates** (never raw physical pixels) so layouts stay consistent across Retina macOS and scaled Windows monitors. |
