# Feature Spec: Browser Cards (Expandable Persistent-Cookie Web Cards)

- **Applies To:** macOS (App Store & Direct), Windows (Direct — Phase W1)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows, including parameterized Home URLs and Tear-Off Pinning; interactive desktop sign-off open)*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)

---

## 1. Purpose & Motivation

Knowledge workers constantly glance at the same handful of live web pages—localhost dev previews, Linear boards, docs, dashboards, ChatGPT/Claude web tabs, or reference wikis. **Browser cards** sit quietly as compact header-only tiles on the Summon canvas until clicked, expand instantaneously to their remembered window size with persistent sign-in cookies, and collapse back out of the way when dismissed or minimized.

---

## 2. Three-State Lifecycle

Every Browser card operates across three clean, explicit states:

| State | Canvas Appearance | Web Session Alive? | Top-Left Badge Glow | Triggering Card Click |
| --- | --- | --- | --- | --- |
| **1. Closed (Idle)** | Compact header-only canvas card | **No** | Off (idle) | Creates web session, expands to remembered window size, and loads configured **Home URL**. |
| **2. Expanded (Active)** | Floating resizable browser window layered above canvas & Master List | **Yes** | Pulsing (in Master List & behind card) | Already open (interacting directly with webpage/toolbar). |
| **3. Minimized (Running in Background)** | Compact header-only canvas card | **Yes** (preserves exact page, scroll position, DOM state, forms, media) | **Pulsing** with configured Running Glow Color | Re-expands instantaneously to remembered window size at the exact live page without reloading! |

### Transition Rules
- **Close Button (`×`, top-left of expanded browser):** Completely terminates the live web session (stops loading, frees page memory, clears transient navigation state) and collapses back to the header-only card. Clicking the card later starts fresh at the configured **Home URL**.
- **Minimize Button (`–`, top-left of expanded browser) or pressing `Esc`:** Collapses the expanded browser back to the header-only card while **keeping the live session alive in the background**. The card's top-left globe badge glows softly so the user immediately sees the page is still running.
- **Dismissing the Summon Overlay:** Does NOT close running Browser sessions; re-summoning Summon preserves both expanded and minimized live Browser sessions cleanly.
- **Switching Profiles:** Minimizes any expanded Browser cards in the outgoing profile while keeping their live sessions alive in the background.
- **Deleting the Card / Quitting Summon:** Closes and cleans up the web session completely.

---

## 3. Window Geometry & Remembered Expanded Size

- **Minimized Card Tile:** Uses the card's standard freeform canvas `frame` (movable, 8-edge resizable, header-only with title/icon/image).
- **Expanded Browser Window (`browserExpandedFrame`):**
  - Completely independent of the minimized card tile's frame!
  - **Default Size (First Expansion):** `860 × 620` logical points, centered cleanly in the usable canvas area.
  - **Minimum Size:** `440 × 340` logical points (clamped gracefully on ultra-small screens).
  - **Movable & 8-Edge Resizable:** Dragging the top browser toolbar repositions the expanded window; dragging any of the 8 perimeter edges/corners resizes it—both supporting live `16`-pt `Shift`-to-grid snapping.
  - **Remembered Per Card:** Every drag or resize commits `browserExpandedFrame` to storage so closing/minimizing and later re-expanding that card always restores its **last expanded size and position** (adapted non-destructively if opened on a smaller display).

---

## 4. Home URL, Address Bar & Persistent Cookies

### 4.1 Home URL & Smart URL Resolution
- Each Browser card stores a configured **Home URL** (`browserURL`, default `https://google.com`), editable in the Card Editor or updated in 1 click via **"Set current page as Home URL"** in the browser's `•••` menu.
- **Dynamic Variables & Tear-Off Pinning *(Target — Pro)*:**
  - `Home URL` may include `{{placeholders}}` and `{{clipboard}}` (e.g., `https://linear.app/acme/issue/{{Ticket={{clipboard}}}}`), prompting via the **Inline Merge-Tag Filler** when opening from the Closed state (see [Dynamic Variables & Live System Tokens §5](../composition/dynamic-variables-and-tokens.md#5-graph-wide-discovery--cross-card-usage-rules)).
  - Any Browser card can be pinned independently onto the desktop via [Tear-Off Pinning](../workspace/tear-off-pinning-and-hold-to-peek.md#33-card-type-behavior-when-pinned) while preserving its live session.
- **Smart Input Normalization** (for both Home URL and the live Address Bar):
  - Full URLs with scheme (`https://…`, `http://…`) load directly.
  - Local dev addresses (`localhost:3000`, `127.0.0.1:8080`, `[::1]:5173`) automatically prepend `http://`.
  - Host-like inputs without spaces containing a dot (e.g., `github.com/org/repo`, `docs.python.org`) automatically prepend `https://`.
  - Freeform text queries with spaces or non-host strings (e.g., `css grid cheat sheet`) automatically search using the default web search engine (`https://www.google.com/search?q=…`).
- **New-Window Links vs. Authentication Popups:**
  - Standard new-tab links (`target="_blank"`) load cleanly inside the **same** Browser card instead of dropping the click or spawning stray unstyled browser windows.
  - Script-initiated popup windows used for authentication flows (e.g., **"Sign in with Google"**, GitHub OAuth, Okta SSO) open in a **transient linked popup sheet** attached to that Browser card so opener callbacks complete sign-in cleanly, then close automatically once authentication completes (or when the user dismisses the popup).

### 4.2 Persistent Cookies, Sign-In Sessions & Background Media
- **Shared Persistent Cookie Store:** All Browser cards in a Summon installation share one local persistent cookie and web-storage store (`localStorage` / `IndexedDB`) persisting across minimizing, closing, and full app restarts—so signing into Google, GitHub, Figma, Notion, or internal dashboards once stays signed in across Browser cards. *(Optional per-profile cookie isolation is a post-W1 enhancement.)*
- While a Browser card is **Minimized** (or while the Summon overlay is hidden), active media/audio playback continues uninterrupted until paused, muted, or closed via **`×`**. *(A subtle mute toggle icon on minimized cards actively playing audio is planned as post-W1 polish.)*
- **Privacy Note:** Browser cookies and cache live in the host OS browser engine's local profile directory and are **NEVER exported** into JSON workspace exports or synced to the cloud.

### 4.3 Proposed integration recipes

An official embed loads the provider’s supported preview on request. A dedicated web app window opens its configured destination as a top-level page and refocuses that window on later activation while it is running. Both use the Browser lifecycle and shared local cookie store above. When embedding or sign-in is refused, offer the provider’s supported destination. These surfaces produce no structured `@` output. [Integration surfaces, sign-in and fallbacks](../integrations/web-and-app-surfaces.md)

---

## 5. Open in Default System Browser (`↗`)

A dedicated **"Open in System Browser"** icon button (up-right arrow `↗`) appears in **two consistent locations**:
1. **Top-Right Corner of the Minimized Canvas Card** (always visible when not dragging/resizing, next to the hover Edit button).
2. **Top-Right Corner of the Expanded Browser Toolbar** (immediately left of the `•••` menu button).

**Behavior:**
- If the Browser card currently has a live session running (expanded or minimized), clicking `↗` opens the **current live URL** (wherever the user has navigated) in the user's OS default browser (Safari, Chrome, Arc, Edge, Firefox, etc.).
- If the Browser card is currently closed/idle, clicking `↗` opens the card's configured **Home URL** in the user's OS default browser.

---

## 6. Expanded Browser Toolbar & `•••` Settings Menu

### 6.1 Top Toolbar Layout (Left to Right)
1. **Window Controls (Top-Left):**
   - **Close (`×`):** Terminates session and collapses to header.
   - **Minimize (`–`):** Keeps session running in background and collapses to header.
2. **Navigation Pill Group:**
   - **Back (`‹`)** (disabled when no back history),
   - **Forward (`›`)** (disabled when no forward history),
   - **Reload (`↻`) / Stop (`×`)** (switches dynamically while loading).
3. **Centered Editable Address / Search Bar:**
   - Security icon (`lock` for `https://`, `globe` otherwise).
   - Editable URL/search field (auto-syncs to current URL when not actively typing; pressing `Enter` navigates immediately).
   - Subtle mobile icon badge when **Mobile Viewport Mode** is active.
4. **Slim Loading Progress Bar:** Subtle 2-pt accent progress bar directly beneath the toolbar while a page is loading.
5. **Top-Right Actions:**
   - **Open in System Browser (`↗`)**
   - **Browser Actions & Settings Menu (`•••`)**

### 6.2 `•••` Browser Settings Popover Controls
Clicking `•••` opens a clean theme-matched popover containing:
1. **Find in page** (`⌘F` / `Ctrl+F`) — reveals an inline Find bar below the toolbar with live match highlighting, Previous (`‹`), Next (`›`), wrap-around search, and Close (`×`).
2. **Print** — opens the native OS Print dialog for the current webpage.
3. **Zoom Controls** — inline row with **`–`**, live percentage (`50%` to `250%` in `10%` steps), **`+`**, and **Reset (`100%`)** (`⌘+`/`⌘-`/`⌘0` on macOS; `Ctrl++`/`Ctrl+-`/`Ctrl+0` on Windows).
4. **Mobile Viewport Mode / Switch to Desktop View** — toggles between full-width Desktop user agent and a centered `390`-pt Mobile viewport with mobile user agent (great for testing responsive layouts or viewing compact mobile web apps!).
5. **Take a screenshot** — captures the visible webpage viewport directly to the OS clipboard as an image and shows a brief confirmation toast (`"Screenshot copied to clipboard"`).
6. **Go to Home URL** — navigates immediately back to the card's saved Home URL.
7. **Set current page as Home URL** — updates the card's saved `browserURL` to the page currently open.
8. **Open in system browser** — hands the current URL off to the OS default browser.
9. **Recent History** — when back-history exists in the current session, lists up to 4 recent visited pages for 1-click jump-back.
10. **Clear browsing data** *(destructive)* — prompts a lightweight confirmation (`"Clear cookies and cached site data for all Browser cards?"`), then clears cookies, cache, and site storage for the embedded browser, flashes `"Browsing data cleared"`, and reloads the page.
11. **Edit card settings…** — opens the Shared Card Editor for this Browser card (title, description, Home URL, appearance).

---

## 7. Concrete Examples & Edge Cases

- **Example 1 (Persistent Dev Dashboard):** User creates a Browser card with Home URL `localhost:3000`. User clicks the card → opens `http://localhost:3000`, resizes the browser to `1040 × 700` on the right half of the screen, signs into their local dev app, and clicks **`–` (Minimize)**. The card collapses to a compact tile with a pulsing blue globe badge. Clicking it later re-expands at `1040 × 700` with the exact authenticated page still live. Clicking **`×` (Close)** ends the session; clicking the card tomorrow reloads `http://localhost:3000` still signed in via persistent cookies.
- **Example 2 (Deep Navigation + Open in System Browser):** User opens a Browser card whose Home URL is `https://linear.app`, clicks into issue `ENG-482`, minimizes the card, and later clicks the top-right `↗` icon on the minimized card. Their default system browser opens directly to `ENG-482` (the live current URL), not the root `linear.app` homepage.
- **Example 3 (Quick Responsive Check):** While previewing `localhost:5173`, user opens `•••` → **Mobile viewport mode** → page reloads cleanly inside a `390`-pt centered mobile frame with mobile user agent. User clicks `•••` → **Take a screenshot** → pastes straight into Slack.
- **Example 4 (Offline / Unreachable URL):** User opens a Browser card pointing to `localhost:3000` before starting the dev server. The embedded web view displays a clear load error without crashing Summon; once the dev server starts, clicking **Reload** loads the page normally.

---

## 8. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-06` | Browser cookie jar scope across cards | Resolved | One shared persistent cookie jar per Summon installation by default (signing into Google/GitHub once works across cards); optional per-profile cookie isolation deferred post-W1. |
| `OQ-BC-01` | Confirmation before **Clear browsing data** | Resolved | Prompt a lightweight confirmation before wiping saved login cookies across Browser cards. |
| `OQ-BC-02` | Minimized Browser card audio mute control | Resolved | Tracked as post-W1 polish: subtle mute toggle on minimized Browser cards actively playing audio. |
