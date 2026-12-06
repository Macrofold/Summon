# Feature Specification: Version History & Recovery

- **Parent Suite:** [Sync Feature Suite](README.md)
- **Status:** Canonical Specification *(core macOS, cloud backend, web portal, and Windows implementation complete; live cloud provisioning & multi-device verification open — see [Personal Cloud Sync & Billing Tracker](../../maintainers/personal-cloud-sync.md))*
- **Applies To:** macOS (`Summon` App Store & `Summon Direct`), Windows (`Summon Windows` — Phase W3)
- **Related Specs:** [Accounts & Authentication](accounts-and-authentication.md), [Personal Cloud Sync](personal-cloud-sync.md), [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Terminal Cards](../cards/terminal-cards.md)
- **Related Designs & Research:** [Cloud Hosting & Billing Plan](../../projects/cloud-hosting-and-billing-launch-plan.md) · [Sync Technical Design](../../projects/personal-cloud-sync-design.md) · [UI Blueprint](../../projects/personal-cloud-sync-ui-design.md) · [Cloud Hosting & Stripe Tax Research](../../research/cloud-hosting-and-stripe-tax-strategy.md)

---

## 1. Overview & Motivation

Prompts, templates, terminal scripts, and cards evolve continuously—and users routinely rewrite a carefully tuned prompt only to wish they could inspect last Tuesday's phrasing or recover a card they deleted last week.

Summon's **Version History** brings a calm, fast **Notion / Google Docs-style** time machine to:
1. **Individual Widgets / Cards** (Snippets, Terminals, Browsers, and future composable widget archetypes), and
2. **Workspace Activity & Recently Deleted (Trash)** — a concise structural activity log and 30-day recovery bin for deleted cards and deleted workspaces.

Every revision captures clean attribution (`author`, `deviceName`, `timestamp`, `source`) so personal Version History under **Sync** seamlessly evolves into author-attributed collaborative history under future **Multiplayer**.

---

## 2. Two Complementary History Scopes

### 2.1 Widget / Card Version History
- **Entry Points:**
  - **History (Clock) button** in the Card Editor header bar (next to the card title / Saved status).
  - Context menu on any row in the **Master List** → **Version History…**
- **What It Tracks:**
  - **Snippet widgets:** Title, description, full structured body (literal text runs AND exact `@`-reference occurrences), label mode/icon/image, and card colors.
  - **Terminal widgets:** Title, description, configured working directory, canonical shell preference, click command, mini-terminal toggle, label, and card colors. *(Never captures live terminal command output or scrollback buffers; restoring a historical revision preserves the current computer's local directory and local shell overrides.)*
  - **Browser widgets:** Title, description, saved home URL, label, and card colors. *(Never captures cookies or browsing history.)*
  - **Future composable widgets:** All persisted authored content & configuration properties declared by the widget type.
- **What Is Intentionally Excluded From Version History:**
  - Canvas drag/resize layout changes (card positions, card sizes, stacking order, and Master List frame) are synced across devices, preserved in `.summon.json` export/import, and shared in future Multiplayer workspaces, but are **never** recorded as version history revisions or rolled back.

### 2.2 Workspace Activity Log & Recently Deleted (Trash)
- **Entry Points:**
  - Workspace switcher / **Manage Profiles (Workspaces)** panel → **Workspace History & Trash…**
- **Two Clean Tabs:**
  1. **Activity Log:** Chronological log of structural workspace events (workspace renamed, cards created, deleted, or restored) for audit clarity without layout rollback snapshots.
  2. **Recently Deleted (Trash):** Lists every card deleted from this workspace (and an account-level section for deleted workspaces) within the **30-day** Trash retention window, showing deletion timestamp, device name, card type badge, and a 1-click **Restore** button (plus **Delete Permanently** and **Empty Trash**).

---

## 3. Revision Creation & Coalescing Rules (Zero Keystroke Noise)

A great version history feels effortless—never cluttered with 400 per-keystroke snapshots, yet never missing a meaningful edit.

### 3.1 Automatic Coalesced Revisions
Summon groups rapid consecutive edits into clean, readable revisions using deterministic session boundaries:
1. **Idle Pause Boundary:** After edits occur, once the user pauses editing that card for **`2 minutes`** of inactivity, the accumulated delta is sealed into a revision.
2. **Long-Session Chunking:** If the user edits continuously without a 2-minute pause, a checkpoint seals every **`10 minutes`** so long drafting sessions still produce granular milestones.
3. **Explicit Session-End Triggers:** Closing the Card Editor, switching to another card, dismissing the Summon overlay, quitting the app, or flushing changes to cloud sync seals any pending dirty edit window cleanly (coalescing with the most recent automatic revision if it was created less than `60 seconds` ago on the same device by the same user!).
4. **No-Op Suppression:** If a user opens a card, types a word, and immediately undoes back to the identical state before a revision seals, **no** empty revision is recorded.

### 3.2 Guaranteed Safety & Manual Revisions (Never Coalesced Away)

Certain moments **always** produce a distinct, clearly labeled revision regardless of the coalescing window:

| Revision Type | Label / Badge | Trigger | Protected From Pruning? |
| --- | --- | --- | --- |
| **Named Version** | User's custom title (e.g., `"v2 — Launch Prompt"`) + pin icon | User clicks **Save Named Version…** (or renames/pins any existing auto-revision!) | **Yes — Pinned permanently** (until user unpins or deletes the card/account). |
| **Pre-Restore Snapshot** | `"Auto-backup before restoring [Version]"` | Captured automatically right before any **Restore This Version** action executes. | Standard retention (guarantees every restore is 100% undoable!). |
| **Conflict Backup** | `"Conflict backup · [Device Name]"` | Captured automatically when two computers edit the same field offline ([Sync §9](personal-cloud-sync.md#9-offline-resilience--non-destructive-conflict-resolution)). | Standard retention (prominently highlighted until reviewed/dismissed). |
| **Pre-Delete Snapshot** | `"Deleted from [Device Name]"` | Captured right before a card or workspace is moved to Trash. | Held for full Trash window (default 30 days). |

---

## 4. Inspecting, Diffing & Restoring Versions (UX Specification)

Opening **Version History** for a card opens a clean split-pane drawer/modal harmonized with the active Summon theme:

### 4.1 Layout & Navigation
- **Left Pane — Chronological Timeline:**
  - Grouped by relative date (**Today**, **Yesterday**, **Earlier This Week**, **November 2026**).
  - Top entry is always **`Current Version`**.
  - Filter toggle at top of timeline: **`All Versions`** vs. **`Named Versions Only`**.
  - Each row shows:
    - Revision label (custom name if named, or concise auto-summary like *"Edited body (+42 words)"*, *"Changed command"*, *"Conflict backup"*)
    - Timestamp (e.g., *"Today, 2:14 PM"*)
    - Device badge (e.g., *"Alex's MacBook Pro"*) — and in future Multiplayer, collaborator avatar & name!
    - Pin icon for Named Versions; amber badge for unreviewed Conflict Backups.
  - Keyboard navigation (`↑` / `↓` arrows) steps smoothly through revisions with instant preview updates.
- **Right Pane — Preview & Visual Diff:**
  - Toggle between **`Show Changes (Diff)`** *(default)* and **`Clean Preview`** (shows the exact rendered content of that revision as it looked then).
  - **Snippet Diff Rendering:**
    - Word/line-level additions highlighted softly in green; deletions highlighted softly in red with subtle strikethrough.
    - **Structured `@` Reference Diffs:** Embedded references render as crisp inline chips rather than raw UUIDs:
      - Unchanged reference: normal chip (`@ToneGuide`)
      - Added reference: green-tinted chip (`+ @SecurityChecklist`)
      - Removed reference: red-tinted strikethrough chip (`− @OldRules`)
      - Target currently deleted/local-only: amber warning indicator right on the chip!
  - **Terminal & Browser Property Diff Rendering:**
    - Clean two-column field comparison showing only changed fields prominently (e.g., `Command: npm run dev` → `pnpm dev --port 4000`, `Working Directory: ~/app` → `~/app/web`, `Home URL: https://...`), with unchanged metadata collapsed cleanly.
  - **Label & Appearance Diff Strip:** Compact summary pill whenever title, description, icon/image, or card colors changed in that revision.

### 4.2 Recovery & Version Management Actions

For any selected historical revision, the user has four clear actions:

1. **Restore This Version** *(Primary action)*:
   - Automatically captures a **Pre-Restore Snapshot** of the card's current state first (Invariant S5).
   - Replaces the card's content & configuration with the selected historical revision (preserving the card's stable UUID and canvas placement so all existing `@` backlinks pointing to this card remain connected and immediately resolve the restored content!).
   - Syncs the restored state to the cloud as the new latest revision.
   - Displays a brief confirmation toast: *"Restored version from Nov 24, 2:14 PM"* with an immediate **Undo** button.
2. **Duplicate as New Card** *(Secondary action)*:
   - Creates a brand-new card in the same workspace populated with the selected revision's content/config (titled `"[Original Title] (Nov 24)"`), leaving the live card and all incoming `@` references untouched.
3. **Copy Version Text** *(Snippet cards — Secondary quick action)*:
   - Copies the selected revision's resolved text directly to the clipboard without altering the live card at all (great for grabbing an old phrasing in 2 seconds!).
4. **Name / Pin This Version** *(Inline `•••` action on any timeline row)*:
   - Lets the user attach a memorable name (e.g., `"Baseline before prompt refactor"`) to any historical auto-revision, instantly pinning it against retention pruning—just like Notion / Google Docs named versions!

---

## 5. Workspace History & Recently Deleted (Trash) Behavior

### 5.1 Restoring a Deleted Card
- **Reference-Safe Deletion Guard Preserved:** Consistent with [Snippet Cards §5.2](../cards/snippet-cards-and-composition.md#52-reference-safe-deletion-guard), deleting an individual card that still has live incoming `@` references remains blocked until those references are removed. Unreferenced cards (and entire deleted workspaces) move to **Recently Deleted (Trash)** for 30 days.
1. User opens **Workspace History → Recently Deleted (Trash)** and clicks **Restore** on a deleted card.
2. The card reappears in its original workspace with its **original UUID**, title, content, label image, and last known canvas position (clamped safely to visible screen bounds if needed).
3. **Automatic `@`-Reference Re-Linking:** Any surviving cards that contained a missing `@` reference pointing to that restored card's UUID (for example, after an earlier version restore or an offline concurrent reference-vs-delete) **immediately heal and resolve again** with zero manual repair.
4. If the original workspace was also deleted, Summon offers to **Restore Original Workspace** or **Restore Card into Active Workspace**.

### 5.2 Restoring a Deleted Workspace
- Restoring a deleted workspace from Trash restores the workspace and all cards that were deleted as part of deleting that workspace (if a workspace name collides with a newly created workspace of the same name, the restored workspace disambiguates cleanly as `"[Name] (Restored)"`).

### 5.3 Restoring a Card Version That References a Deleted Card (Smart Recovery!)
- Suppose Card `A` at Revision v3 embedded `@CardB`. Later, the user removed `@CardB` from Card `A` and deleted `@CardB` (moving `@CardB` into 30-day Trash).
- When the user restores Card `A` to v3:
  - Card `A` restores cleanly with `@CardB`'s reference occurrence intact (marked missing, consistent with Summon's broken-reference invariant).
  - Summon detects `@CardB` is still in **Recently Deleted (Trash)** and shows a 1-click inline banner: *"`@CardB` was deleted yesterday. **[Restore `@CardB` Too]**"*—healing the entire composition in a single click!
- The same 1-click recovery banner appears if an offline concurrent edit on Computer 1 added a reference to `@CardB` while Computer 2 deleted `@CardB` before knowing of the new reference.
- If `@CardB` was permanently purged (no longer in Trash), the reference chip remains visibly marked missing/deleted so the user can swap or remove it deliberately.

### 5.4 Restoring a Card Version Whose Label Image Was Changed
- Because label images are content-addressed by SHA-256 and retained while referenced by any live revision, restoring an older revision with an earlier custom image automatically restores that exact image too.

---

## 6. Local-Only (`Sync = OFF` or Signed-Out) Version History

Version History is valuable even when a user is signed out or has toggled `Sync = OFF` on a sensitive workspace or card:
- **Signed-Out / Local-Only Workspaces & Cards:** Summon maintains a bounded **local-only revision history** on that computer (up to the last `30` revisions per card plus local Named Versions, stored strictly on disk and never uploaded to the cloud).
- **When a Local-Only Card Later Turns `Sync = ON`:** Its current state (and pinned Named Versions, if desired) uploads cleanly to cloud history going forward.
- **When a Synced Card Is Duplicated as Local-Only vs. Moved to Local-Only:** Duplicating as a new Local-Only card leaves the cloud card's full history intact and starts a fresh local history for the new copy; choosing **Move to Local Only (Remove From Cloud)** keeps its cached recent revisions browsable locally while new edits record locally only.

---

## 7. Retention Policy & Bounds

| Tier / Scope | Automatic Revisions | Named (Pinned) Versions | Trash (Recently Deleted) |
| --- | --- | --- | --- |
| **Free / Local-Only (Signed Out or Sync OFF)** | Last `30` revisions per card on local disk (`500` with `$29` Summon Pro) | Unlimited (within local disk) | `30` days locally |
| **Cloud Sync (`$3.99/mo` or `$36/yr` Active)** | `90` days rolling cloud history across all signed-in computers | Unlimited pinned Named Versions (soft cap `200`/card) | `30` days cloud-synced Trash |
| **Future Multiplayer / Teams** | `1` year rolling history + author attribution | Unlimited pinned Named Versions | `30–90` days configurable |

- **Pruning Rule:** Automatic revisions older than the retention window are pruned cleanly in the background **without** touching pinned Named Versions or the active live version. Pruned revisions never break active cards.

---

## 8. Worked Examples

### Worked Example 1 — Undoing an Accidental Prompt Rewrite
> 1. On Monday, Devon refines his `@SystemPrompt` card and pins it as Named Version **`"v1 — Production Baseline"`**.
> 2. On Wednesday, he experiments heavily with the prompt over 30 minutes across 3 auto-coalesced revisions, then realizes Monday's phrasing produced better code reviews.
> 3. Devon clicks the **History (Clock)** button in `@SystemPrompt`'s editor header, filters to **Named Versions** (or scrolls back to Monday), compares Monday's baseline against Wednesday's edits in the inline green/red diff, and clicks **Restore This Version**.
> 4. Summon first saves Wednesday's experiment automatically as `"Auto-backup before restoring v1 — Production Baseline"`, restores Monday's exact text and `@` references, and syncs the restored card to Devon's other Mac.
> 5. Every parent card embedding `@SystemPrompt` immediately copies Monday's restored phrasing again.

### Worked Example 2 — Smart 1-Click Recovery of a Deleted Referenced Card
> 1. On Monday, Priya's `@LaunchEmail` embeds `@ToneGuidelines`. On Tuesday, she removes `@ToneGuidelines` from `@LaunchEmail` and deletes `@ToneGuidelines` (allowed because nothing references it anymore—it moves to 30-day Trash).
> 2. On Thursday, Priya decides Monday's `@LaunchEmail` worked better. She opens `@LaunchEmail` → **Version History** and restores Monday's version.
> 3. `@LaunchEmail` restores with its `@ToneGuidelines` chip intact and shows a 1-click banner: *"`@ToneGuidelines` was deleted 2 days ago. **[Restore `@ToneGuidelines` Too]**"*.
> 4. Priya clicks **Restore `@ToneGuidelines` Too**—`@ToneGuidelines` returns with its original UUID and `@LaunchEmail` heals and resolves immediately.

### Worked Example 3 — Restoring an Old Card State Without Breaking Current Live References
> 1. Sam wants to reuse a paragraph from a 2-week-old version of `@OnboardingChecklist` for a one-off client, without rolling back the live `@OnboardingChecklist` that other prompts depend on.
> 2. Sam opens **Version History**, selects the version from 2 weeks ago, and clicks **Duplicate as New Card** (or **Copy Version Text**).
> 3. A standalone copy `@OnboardingChecklist (Nov 14)` appears on the canvas while the live `@OnboardingChecklist` and its backlinks remain untouched.

---

## 9. Edge Cases Matrix

| Edge Case | Required Behavior |
| --- | --- |
| **Viewing Version History While Offline** | Recent locally cached revisions (e.g., last 20–30 revisions per card + all pinned Named Versions) remain immediately browsable and restorable offline! Older cold revisions beyond the local cache show a calm note: *"Connect to the internet to load older cloud revisions."* |
| **Restoring a Version Offline** | Allowed immediately on any cached revision! Creates the local pre-restore snapshot, restores the card, and queues the restore to sync when connectivity returns. |
| **Restoring a Version That Would Re-Introduce a `@`-Reference Cycle** | Summon runs its standard DAG cycle detector before applying a restore (preserving [Snippet Cards §2](../cards/snippet-cards-and-composition.md#2-composable-content-model)'s strict no-cycles invariant). If restoring v2 of Card A would create a cycle (`A → B → A` because Card B was edited after v2 to reference A), Summon blocks injecting the cycle into the live card, displays the cycle chain, and offers **Duplicate as New Card** (cycle-free) or **Restore Without Cyclic Reference** (omitting only the cyclic chip). |
| **Card Created, Edited 50 Times in 40 Seconds** | Coalesced into a single clean revision rather than 50 noisy entries. |
| **Very Large Snippet (> 100 KB) Diff Performance** | Diff computation runs off the main UI thread with a crisp loading indicator if needed; falls back cleanly to line-level diff for huge texts so opening Version History never freezes the overlay. |
| **Card Type Immutability** | Because a card's widget type (`Snippet`, `Terminal`, `Browser`, etc.) is immutable for its lifetime, every revision of a card always shares the exact same type—no cross-type schema mismatch is ever possible on restore. |

---

## 10. UI & Technical Design References

- **Visual & Component Blueprint (`SYNC-OQ-07d`):** [Personal Cloud Sync UI & Web Portal Design](../../projects/personal-cloud-sync-ui-design.md#4-in-app-version-history-drawer--workspace-trash-sync-oq-07d)
- **Engineering Architecture (`VersionHistoryRecorder` & `SnippetDiffEngine`):** [Personal Cloud Sync Technical Design](../../projects/personal-cloud-sync-design.md#53-version-history-coalescer--structured-diff-engine)
