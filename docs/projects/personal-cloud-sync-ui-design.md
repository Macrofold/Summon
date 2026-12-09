# Visual & Component UI Design Blueprint: Personal Cloud Sync, Accounts & Version History (`SYNC-OQ-07`)

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Implemented and mounted across macOS SwiftUI (`Summon/Views/Sync/`), `account.getsummon.app` (`web/` with `$29` one-time Pro + `$3.99/mo` Cloud Sync billing UI), and Windows React (`SyncAndHistoryViews.tsx`); live visual sign-off across all 27 themes (9 Lumen + 18 Classic) and Reduce Transparency remains open. | 2026-12-06 |

## Maintained records

- Companion Engineering Design: [Personal Cloud Sync Technical Design](personal-cloud-sync-design.md)
- Implementation & TODOs: [Personal Cloud Sync Tracker](../maintainers/personal-cloud-sync.md) (`SYN01`–`SYN06`)
- Canonical Feature Specs: [Sync Suite Index](../features/sync/README.md) · [Accounts & Authentication](../features/sync/accounts-and-authentication.md) · [Personal Cloud Sync](../features/sync/personal-cloud-sync.md) · [Version History](../features/sync/version-history.md)

---

## 1. Visual Design Direction (Canonical Lumen Design System)

Every Sync, Account, Version History, Web Account Portal (`account.getsummon.app`), and Auth0 Universal Login (`auth.getsummon.app`) surface follows Summon's canonical **[Lumen Design System](../features/appearance/lumen-design-system.md)**:

1. **Calm Neutral Surfaces Over Visual Noise:** Generous padding (`16–24 px` containers, `12–16 px` section gaps), crisp `1 px` hairline borders (`#E1E3E8` Light / `#2C303A` Dark), subtle elevation, restrained foil-edge brand mark (`⌃` / `␣`), zero gratuitous background washes, and zero persistent sync spinners on the floating canvas.
2. **Clear Typographic Hierarchy:** Self-hosted `Geist` (`400–600`) for headings and body, `Geist Mono` (`400–500`, tabular numerals) for quotas, timestamps, badges, and terminal paths, and `Space Grotesk` (`600`) strictly for the lowercase `summon` wordmark.
3. **One Focal Action Per Surface:** Every modal and section highlights one high-contrast monochrome ink primary button (`#0E0F12` / `#F4F5F7`) paired with calm hairline secondary actions, Lumen Indigo (`#4B55C8` / `#8C93F0`) utility accents, and red-tinted destructive actions isolated at the bottom.
4. **In-App Theme Harmony & Modular Web Design System:**
   - **Inside Summon (macOS SwiftUI & Windows React):** Derive **100%** of surfaces, text, borders, corner radii, focus rings, and selections from `ResolvedTheme` + `AdaptiveSurface` so every Sync modal and Version History drawer defaults to Lumen while adapting live across all 27 dual-mode themes (9 Lumen + 18 Classic), Reduce Transparency, Reduce Motion, Increase Contrast, and Reading Text Scale.
   - **On the Web (`account.getsummon.app` & `auth.getsummon.app`):** Consume the modular Lumen design tokens and primitives in `web/src/design/` (`fonts.css`, `tokens.css`, `base.css`, `components.css`, `theme.ts`, `primitives.tsx`) with automatic `prefers-color-scheme` support plus an explicit System / Light / Dark switcher.

---

## 2. Settings → Account Tab & Top-HUD Sync Surface (`SYNC-OQ-07a`)

Add **`Account`** (`person.crop.circle`) as the fifth tab in `SettingsView` (`Themes & Appearance`, `Shortcut`, `General`, `Privacy & Storage`, `Account`) and add a quiet Sync status block inside the floating HUD's top-right `•••` menu.

### 2.1 Settings → Account Layouts by Account State

Use a clean single-column `ScrollView` (`max-width: 560 pt` centered inside the `700 × 680` Settings window, `16 pt` vertical section spacing, hairline-bordered grouped cards with `10 pt` corner radius):

1. **State 1 — Signed Out (Guest Mode — `Summon Free`):**
   - **Hero Card:** Minimal mark + `"Unlock unlimited workspaces or sync across computers"` heading, 2-line plain summary (`"Every local feature in Summon is free inside 1 workspace and 15 cards. Sign in to unlock Summon Pro ($29 once) or Personal Cloud Sync ($3.99/mo or $36/yr)."`), primary **`Sign In or Create Account`** button (launches `auth.getsummon.app` via `ASWebAuthenticationSession` / system browser), and quiet caption `"Optional — Summon Free works 100% locally without an account."`
   - **Plan Summary Strip:** Compact usage meter showing current local `Summon Free` usage (`1 of 1 workspace · 9 of 15 cards`) with no nag banners on the canvas.

2. **State 2 — Signed In, Verification Pending:**
   - **Identity Header:** Circular monogram/avatar (`36 pt`), display name, email, amber pill **`Verify Email`**.
   - **Action Banner (hairline amber tint):** `"Check your inbox at alex@example.com and click the verification link to enable multi-device Cloud Sync."` *(Note: if the user already purchased `$29` `Summon Pro`, local unlimited workspaces and cards are already active immediately.)*
   - **Inline Controls:** Primary **`I've Verified — Refresh`**, secondary **`Resend Email`** (shows `Resend in 48s` during 60 s cooldown), tertiary **`Sign Out`**.

3. **State 3 — Signed In, Active (`Cloud Sync` or `$29` `Summon Pro`):**
   - **Identity & Plan Card:**
     - Left: `36 pt` avatar/monogram, display name, email, subtle plan pill (`Cloud Sync` or `Summon Pro · Forever`).
     - Right: **`Manage Account ↗`** (opens `account.getsummon.app`; omitted or scoped to Apple subscription management in MAS billing context per Guideline 3.1.3(b)) + **`Sign Out`**.
   - **Sync Status & Preferences Card** *(rendered when `hasCloudSync == true`; when `proUnlockedPermanently && !hasCloudSync`, shows a quiet optional **`Add Personal Cloud Sync ($3.99/mo · $36/yr) ↗`** card instead)*:
     - Row 1: Quiet status line (`● Synced · Just now` | `Syncing 4 cards…` | `Offline · 2 edits queued` | amber action line with **Retry**) + compact **`Sync Now`** button.
     - Row 2 (Toggle, default **OFF**): **`Sync active appearance across computers`** — subtitle: `"Your saved My Themes always sync. Turn this on to also sync your active theme, blur, tint, and Light/Dark mode."`
     - Row 3: Slim storage bar (`14.2 MB of 2 GB used` · `3 workspaces · 48 cards`).
   - **Signed-In Devices Card:**
     - Clean rows (`44 pt` height): laptop/desktop icon, device name (`Alex's MacBook Pro` + subtle **`This Mac`** / **`This PC`** pill), secondary line (`Summon Direct 1.5 · macOS 15.7 · Synced 2m ago`), right-aligned hover/inline **`Rename`** (for current device) or **`Sign Out`** (for other devices).
     - Footer link when >1 device: **`Sign out all other devices`**.
   - **Danger & Recovery Footer (collapsed / quiet disclosure `Advanced & Danger Zone`):**
     - **`Reset Local Sync Cache & Re-Sync`** (preserves `Local Only` workspaces) and destructive **`Delete Account…`** (opens in-app Delete Account confirmation sheet: pre-flight subscription / `$29` Pro forfeiture notice → fresh re-auth → radio choice `Keep local copies on this computer [Recommended]` vs. `Also wipe local data` → type `DELETE` to enable red `Permanently Delete Account` button).

4. **State 4 — Signed In on `Summon Free` or Lapsed `Cloud Sync` (Without `$29` Pro):**
   - Same clean Identity Header with neutral **`Summon Free`** (or muted **`Sync Paused`**) pill.
   - Calm info card (when `cloudArchiveUntil != nil`): `"Cloud Sync is paused. All local workspaces and cards remain fully usable on this computer. Your cloud data stays archived and exportable until Feb 26, 2027."`
   - Actions:
     - **Mac App Store (`Summon`):** Native StoreKit 2 upgrade + **`Restore Purchases`** (zero external web-checkout links!).
     - **Direct & Windows:** **`Unlock Summon Pro ($29) ↗`** + **`Subscribe to Cloud Sync ↗`** (opens `account.getsummon.app/billing`) + **`Export Cloud Backup (.summon.json)`** (when cloud archive exists).

5. **State 5 — Session Expired / Revoked:**
   - Clean banner: `"Your session expired or was signed out from another device. Local edits are safe."` + primary **`Sign In Again`** button.

### 2.2 Top-HUD `•••` Menu Integration (`OverlayRootView.swift`)
- Keep the floating canvas chrome completely serene: **zero spinning badges or permanent sync text** on the HUD pill.
- When action is needed (offline edits waiting >5 min, unreviewed conflict backup, expired session, or quota reached), show a single `6 pt` amber dot on the top-right corner of the `•••` button (`accessibilityValue: "Sync attention needed"`).
- Inside the `•••` menu, add one compact status section above `Settings…`:
  - Disabled status line: `Synced · Just now` (or `Offline · 3 pending`, `Conflict saved in History`, `Sign in again to sync`)
  - Single action: **`Sync Now`** (or **`Review in Settings…`** when action is needed).

---

## 3. Granular Sync Controls, Option-B Dialog & Merge Modals (`SYNC-OQ-07b`)

### 3.1 Card Editor & Master List Sync Indicators
- **Card Editor (`CardEditorView.swift`):**
  - Header bar (immediately left of the primary `Copy Card` / `Run` / `Open Browser` button):
    1. Compact **`History`** icon button (`clock.arrow.circlepath`, `26 × 26 pt`, tooltip `"Version History"`, amber badge dot if an unreviewed Conflict Backup exists on this card).
    2. Subtle Sync status pill when signed in: clean cloud icon (`Synced`) or muted device-slash pill (`Local Only`).
  - Bottom section (right beside `Show dedicated card on canvas`): **`Sync this card`** switch (dimmed with `"Sync is off for this workspace"` caption whenever the owning workspace has `Sync = OFF`).
  - **Conflict Banner (when an unreviewed `conflict_backup` exists):** Slim dismissible amber bar right below the editor header: `"An offline edit from Home Mac Studio was saved in Version History."` + **`Compare`** (opens Version History directly on that backup!) + **`Dismiss`**.
- **Master List (`MasterListView.swift`):**
  - Synced cards show **no extra badge** (zero clutter!).
  - `Local Only` cards show a quiet `10 pt` `icloud.slash` icon beside the eye icon (`tooltip: "Local Only — stays on this computer"`).
  - Row right-click context menu adds **`Version History…`** and **`Toggle Sync…`**.
- **Cross-Boundary `@` Reference Chip (`ReferenceTextEditorView.swift` / `SnippetEditor.tsx`):**
  - When a synced card references a `Local Only` target on another computer, render the chip with a subtle dashed border + `icloud.slash` glyph (`@LocalSecrets · Local on Alex's MacBook Pro`). Clicking opens a `280 pt` popover explaining where the card lives and that enabling Sync there heals the reference automatically.

### 3.2 Option-B Sync-OFF Confirmation Modal (`380 pt` wide)
Triggered ONLY when turning Sync OFF on a workspace or card that already exists in the cloud:
- **Title:** `"Turn off sync for “<Title>”?"`
- **Two clean selectable cards (radio style, Option 1 pre-selected):**
  1. **`Keep cloud copy & create local duplicate`** *(Default)* — `"Leaves “<Title>” synced on your other computers and creates an independent “<Title> (Local)” copy here."`
  2. **`Move to Local Only (remove from cloud)`** — `"Keeps “<Title>” here only and moves the cloud copy to 30-day Trash."` *(If referenced by synced cards, shows a 1-line inline amber advisory listing those parent cards.)*
- **Footer:** `Cancel` (`Esc`) · Primary `Confirm`.

### 3.3 First Sign-In Merge Modal (`440 pt` wide) & `Summon Free` Limit Sheet (`380 pt` wide)
- **First Sign-In Merge (Scenario C):** Shows exact summary strip (`This computer: 2 workspaces, 14 cards` · `Cloud account: 3 workspaces, 45 cards`), 3 selectable radio cards (**Merge Both [Recommended]**, **Keep Local as Local-Only + Download Cloud**, **Replace This Computer With Cloud** with automatic local backup note), and `Cancel` / `Continue`.
- **Account Switch (Scenario D):** Defaults to **Start Clean for `<new-email>`** (safest against personal→work leakage) with explicit opt-in **Import & Merge Local Workspaces**.
- **`Summon Free` Limit Sheet:** Triggered only when trying to create card `#16` or workspace `#2` on `Summon Free`: calm headline `"You've reached the Summon Free limit (15 cards)"` (or `"Summon Free includes 1 workspace"`), reassurance `"Every local feature is free up to 1 workspace and 15 cards, and all existing cards stay fully usable and exportable."`, primary **`Unlock Summon Pro — $29 One-Time`** (`account.getsummon.app/billing?checkout=pro_lifetime&source=desktop` on Direct/Windows), secondary **`Or Add Cloud Sync ($3.99/mo · $36/yr)`**, **`Already purchased? Sign in / Refresh`**, and `Not Now` (`Esc`).

---

## 4. In-App Version History Drawer & Workspace Trash (`SYNC-OQ-07d`)

### 4.1 Card Version History Modal (`760 × 520 pt` resizable, centered over overlay, innermost `Esc` dismissible)
```text
┌─────────────────────────────────────────────────────────────────────────────────────┐
│  Version History · @SystemPrompt            [Show Changes | Clean Preview]     [×]  │
├──────────────────────────────┬──────────────────────────────────────────────────────┤
│ [All Versions | Named Only]  │  ● Today, 2:14 PM · Alex's MacBook Pro               │
│                              │    Edited body (+18 words, +1 @reference)            │
│ ● Current Version            │  ┌────────────────────────────────────────────────┐  │
│   Just now · This Mac        │  │ You are a staff engineer reviewing diffs.      │  │
│                              │  │ [-Always be brief.-] [+Keep feedback concise+] │  │
│ TODAY                        │  │ [+and actionable.+]                            │  │
│ ▸ 2:14 PM · MacBook Pro      │  │                                                │  │
│   Edited body (+18 words)    │  │ [+ @SecurityChecklist +]  @ToneGuidelines      │  │
│ ▸ 11:02 AM · Home Studio  ⚠  │  │ [- @OldStyleGuide -]                           │  │
│   Conflict backup            │  └────────────────────────────────────────────────┘  │
│                              │                                                      │
│ MONDAY                       │  [i] Appearance changed: Title, Color (Slate)        │
│ ★ v1 — Production Baseline   │                                                      │
│   Nov 23, 4:40 PM · Studio   │                                                      │
├──────────────────────────────┴──────────────────────────────────────────────────────┤
│  [Copy Version Text]  [Duplicate as New Card]               [Restore This Version]  │
└─────────────────────────────────────────────────────────────────────────────────────┘
```
- **Left Timeline Pane (`248 pt` fixed):**
  - Top segmented control: `All Versions` | `Named Only`.
  - Date section headers (`10.5 pt` uppercase muted tracking: `TODAY`, `YESTERDAY`, `NOVEMBER 2026`).
  - Full `↑`/`↓` keyboard traversal with instant right-pane update; row hover reveals `•••` (`Name / Pin Version…`, `Unpin`, `Rename`).
  - Pinned Named Versions display a crisp star/pin icon; unreviewed Conflict Backups show an amber warning pill.
  - When offline, cold non-cached older revisions show a quiet footer row: `"Connect to the internet to load older cloud revisions."`
- **Right Diff / Preview Pane (flexible width):**
  - **Snippet Diff:** Soft translucent green highlight (`#10B981` @ 16% bg) for additions, soft red (`#EF4444` @ 14% bg + strikethrough) for deletions; `@`-references render as inline pills (`+ @Added` green border, `− @Removed` red border + strikethrough, amber icon if target is deleted/local-only).
  - **Terminal / Browser Diff:** Two-column key-value diff table showing changed fields prominently (`Command`, `Working Directory`, `Shell`, `Home URL`, `Mini-Terminal`) with unchanged fields collapsed.
  - **Smart Trash Healing Banner (post-restore):** Inline bar when a restored version references a card in 30-day Trash: *"`@ToneGuidelines` was deleted 2 days ago."* + 1-click **`Restore @ToneGuidelines Too`**.
  - **Undo Toast:** Restoring captures a `pre_restore` snapshot and flashes a `4 s` toast (`"Restored version from Nov 23"` + **`Undo`**).

### 4.2 Workspace History & Trash Modal (`560 × 440 pt`, reachable from Manage Profiles → `History & Trash…`)
- Two clean segmented tabs:
  1. **`Recently Deleted (Trash)`** *(Default tab — highest daily utility)*: Lists deleted cards for this workspace + a collapsible `Deleted Workspaces` section, showing card type icon, title, `"Deleted 3 days ago · Alex's MacBook Pro · 27 days left"`, **`Restore`**, and overflow `Delete Permanently`. Header includes destructive **`Empty Trash…`** with confirmation.
  2. **`Activity Log`:** Concise chronological feed (`Created @PRReview`, `Deleted @Scratch`, `Restored @ToneGuidelines`, `Renamed workspace`) with device badge and relative timestamp—no layout snapshots.

### 4.3 Escape Layering & Auxiliary Modal Focus Safety
- All new Sync/History modals wire into `CanvasStore.handleEscapeKey()` strictly **innermost-first** (after inline pickers `isAtPickerOpen` / `isIconPickerOpen`, and before closing `editingCardId` or hiding the overlay): `SyncOffDialog` / `BasicLimitSheet` / `FirstSignInMergeModal` → `VersionHistoryModalView` → `WorkspaceTrashModalView` → `editingCardId` → overlay hide.
- Never intercept `Esc` when an embedded `SwiftTerm` Terminal card has keyboard focus (`OverlayWindowController` already routes focused terminal keys directly).
- `ASWebAuthenticationSession` (Auth0 login/re-auth) sets `store.isPresentingAuxiliaryModal = true` (matching `NativePanelPresenter`) so the floating overlay never auto-dismisses mid-sign-in.

---

## 5. Hosted Web Account Portal (`account.getsummon.app`) & Auth0 Universal Login (`SYNC-OQ-07e`)

### 5.1 Neutral Editorial Design Tokens (OpenAI / Anthropic / Exa Benchmark)
| Token | Light Mode | Dark Mode | Usage |
| --- | --- | --- | --- |
| `--bg-page` | `#FAFAFA` | `#0B0B0C` | Full-page canvas |
| `--bg-surface` | `#FFFFFF` | `#131316` | Auth card, dashboard sections |
| `--bg-subtle` | `#F3F3F5` | `#1C1C21` | Table headers, secondary pills, hover rows |
| `--border-hairline` | `rgba(17, 17, 19, 0.09)` | `rgba(255, 255, 255, 0.09)` | All `1 px` cards, dividers, inputs |
| `--text-primary` | `#111113` | `#F4F4F6` | Headings, primary copy (contrast > 14:1) |
| `--text-secondary` | `#5C5C66` | `#9A9AA6` | Subtitles, metadata, timestamps (contrast > 5.5:1) |
| `--action-primary-bg` / `-fg` | `#111113` / `#FFFFFF` | `#F4F4F6` / `#111113` | High-contrast neutral primary CTA |
| `--danger` | `#DC2626` | `#F87171` | Destructive confirmation actions only |
| **Typography & Geometry** | `Inter, -apple-system, BlinkMacSystemFont, sans-serif`; `JetBrains Mono, ui-monospace` for IDs/quotas | Same | `border-radius: 10px` cards, `8px` buttons/inputs, `max-width: 720px` dashboard, `380px` centered auth card |

### 5.2 Web Pages Inventory
1. **`auth.getsummon.app` (Auth0 Universal Login Custom Template):** Centered `380 px` hairline-bordered card on `--bg-page`: Summon wordmark, `"Sign in to Summon"`, two equal-height/equal-prominence provider buttons (**Continue with Google** & **Sign in with Apple** — Guideline 4.8), hairline `"or"` divider, Email + Password form (`12–128` chars with calm inline passphrase meter), `Forgot password?` link, and crisp toggle between Sign In and Create Account.
2. **`account.getsummon.app/verify`:** Single centered confirmation card (`"Email verified — you can return to Summon now"` + deep link `summon://auth/verified` + button to open dashboard).
3. **`account.getsummon.app` (Dashboard — Clean Left/Top Minimal Nav):**
   - **Overview:** Identity, display name edit, Basic/Pro/Trial status, storage usage bar, quick link to download `.summon.json` backup.
   - **Security & Sign-In Methods:** Connected providers list (`Email & Password`, `Google`, `Apple`) with re-auth-gated **Link / Add Password / Unlink** (disabled with tooltip on sole remaining method) and **Change Password**.
   - **Devices:** Full Signed-In Devices table (`Device`, `Platform & Edition`, `Last Synced`, **`Sign Out`**) + **`Sign Out All Other Devices`**.
   - **Billing:** Two-card layout for **`Summon Pro — $29 One-Time`** (`Buy Summon Pro` / `Unlocked Permanently ✓` + `View Receipt ↗`) and **`Personal Cloud Sync — $3.99/mo or $36/yr`** (`Annual $36/yr` + `Monthly $3.99/mo` / `Manage Billing & Invoices` via isolated `Summon Billing Portal`), `?checkout=<sku>` auto-handoff from `getsummon.app`, **`Open Summon`** (`summon://billing/refresh`) + OS download links, or read-only Apple App Store subscription indicator ([Cloud Hosting & Billing Plan §5](cloud-hosting-and-billing-launch-plan.md#5-public-marketing-site-getsummonapp--account-portal-web-bil04)).
   - **Data & Danger Zone:** **`Download Workspace Backup (.summon.json)`** and **`Delete Account…`** (re-auth gate + subscription warning + `DELETE` confirmation).
