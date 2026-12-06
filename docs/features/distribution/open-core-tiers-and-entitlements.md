# Feature Spec: Open-Core Tiers, Capacity Limits, Entitlements & Open-Source Distribution

- **Parent Suite:** [Distribution, Open-Core Tiers & Billing](./README.md)
- **Applies To:** macOS (`Summon Direct` & optional `Summon` App Store), Windows (`Summon Windows`), Public Marketing Website (`https://getsummon.app`), Hosted Web Account Portal (`https://account.getsummon.app`), and Public Open-Source Repository (`Macrofold/Summon`)
- **Status:** Canonical Specification *(`BIL01`–`BIL05` runtime implementation complete & automated-verified across macOS, Windows, Cloudflare + Neon backend, and web portal; remaining live cloud/auth/checkout verification tracked under `BIL06` in [Cloud Hosting & Billing Plan](../../projects/cloud-hosting-and-billing-launch-plan.md))*
- **Related Specs:** [Billing, Checkout & Portal](./billing-checkout-and-portal.md), [Accounts & Authentication](../sync/accounts-and-authentication.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md), [Version History](../sync/version-history.md), [Onboarding & Starter Boards](../workspace/onboarding-and-starter-boards.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Technical Design & Project Plan: [Cloud Hosting & Billing Launch Plan](../../projects/cloud-hosting-and-billing-launch-plan.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP11`, `OSS01`–`OSS05`) · [Personal Cloud Sync & Billing Tracker](../../maintainers/personal-cloud-sync.md) (`SYN04`–`SYN06`, `BIL01`–`BIL06`)
- Supporting Research: [Cloud Hosting & Stripe Tax Strategy](../../research/cloud-hosting-and-stripe-tax-strategy.md) · [Market, Licensing & Launch Strategy](../../research/market-licensing-and-launch-strategy.md)

---

## 1. Purpose & Product Philosophy

Summon uses a **transparent, zero-crippling Open-Core model** built around five commitments:

1. **100% Public Open-Source Codebase (`Apache 2.0`):** The full monorepo (`Summon/`, `windows/`, `backend/`, `web/`, and `docs/`) is licensed under **Apache License 2.0**—giving developers complete transparency for an app that interacts with terminals, CLI agents, and the clipboard, zero contributor CLA friction, clean commercial compatibility, and explicit **Apache 2.0 Section 6 trademark reservation** protecting the **Summon** name, app icon, branding, and official signed builds.
2. **Experience 100% of Local Features in `Summon Free` (`$0` — No Account, No Countdown Trial):** Anyone can download Summon and use **every single local card type, AI workflow, inline merge-tag placeholder, pinning mode, Spatial Zone, and theme** forever with zero mandatory sign-up, zero ads, zero telemetry, and **no expiring 14-day trial clock**. `Summon Free` is bounded strictly by local capacity: **`1` Workspace (Profile) and `15` active Cards**.
3. **One-Time Perpetual `Summon Pro` Unlock (`$29` USD):** When a user wants a 2nd workspace or a 16th card, a **single `$29` one-time purchase** removes all local workspace and card limits permanently across macOS and Windows (`$0/month` forever, 100% offline-capable once unlocked).
4. **Optional `Summon Cloud Sync` Subscription (`$3.99/month` or `$36/year` USD):** Users who want automatic multi-computer **Personal Cloud Sync** + **90-day rolling Cloud Version History & Synced Trash** across macOS and Windows can subscribe monthly (`$3.99/mo`) or annually (`$36/yr`, saving 25%). While active, `Summon Cloud Sync` also unlocks unlimited workspaces and cards so multi-device subscribers never hit a 15-card sync ceiling even if they did not separately buy `$29` `Summon Pro`.
5. **Never Hold User Data Hostage:** Cancelling `Cloud Sync`, signing out, or losing an entitlement **never deletes, hides, locks, or disables** existing workspaces, cards, presets, themes, or `.summon.json` exports.

---

## 2. Canonical Tier & Entitlement Matrix

| Capability Area | **Summon Free (`$0` Forever — No Account Required)** | **Summon Pro (`$29` One-Time Perpetual Unlock)** | **Summon Cloud Sync (`$3.99/mo` or `$36/yr` Optional)** |
| --- | --- | --- | --- |
| **Account Requirement** | **None** *(works 100% signed out in Guest Mode, or signed in on Free)* | **Summon Account** *(links permanent `$29` license across the user's Macs & PCs)* | **Verified Summon Account** *(required to sync data across devices)* |
| **Time Limit / Trial** | **Forever** *(no countdown trial; Free itself is the uncrippled hands-on experience)* | **Permanent / Lifetime** *(pay once, own forever)* | **Recurring Monthly or Annual** *(cancel anytime at period end)* |
| **Active Workspaces (Profiles)** | **`1` Workspace** | **Unlimited** Workspaces forever | **Unlimited** Workspaces while subscribed *(cloud soft cap: `25,000` total cards / `2 GB` assets)* |
| **Active Cards** | **Up to `15` active Cards** inside that workspace | **Unlimited** local Cards forever | **Unlimited** Cards while subscribed *(up to `25,000` synced cards)* |
| **All Card Types** | **100% Unlocked** (`Snippet`, `Terminal` [Direct/Win], `Browser`, `Scratchpad` + Cheat Sheet Lock, `Checklist`, `AI Task` + Git worktrees, `AI Quick Chat` [Direct/Win], `File Board` + Drag All, `Launcher`, `Macro`, and any future local card types) | **100% Unlocked** | **100% Unlocked** + syncs portable card configs & Managed Vault assets across devices |
| **Composition, Placeholders & Token Metrics** | **100% Unlocked** (`@` Snippet/Scratchpad/Checklist/Terminal/AITask chaining, `{{...}}` inline merge-tag pills, Saved Named Presets, Remember Last Used, Live Token/Word/Char counters) | **100% Unlocked** | **100% Unlocked** + syncs Saved Presets & `@` graphs across devices |
| **Spatial Flow Multipliers** | **100% Unlocked** (`< 150 ms` summon, `550 ms` Hold-to-Peek, Tear-Off Pinning up to 6 cards + Click-Through, `⌘K`/`Ctrl+K` Quick-Jump, Dual-Shape Spatial Zones, App Auto-Profile settings) | **100% Unlocked** *(App Auto-Profile Switching shines across multiple workspaces)* | **100% Unlocked** + syncs Spatial Zones & canonical app-binding hints across devices |
| **Appearance, Blur & Theme Studio** | **100% Unlocked** (System/Light/Dark, all 18+ built-in themes, all 7 surface materials, all 6 optical backdrop blur presets, custom Theme Studio `My Themes`) | **100% Unlocked** | **100% Unlocked** + syncs custom `My Themes` & opt-in active appearance across devices |
| **Starter Boards & `.summon.json` Portability** | **Full `.summon.json` Export** (unrestricted) + **Starter Boards** (`8–10` cards; replaces empty default workspace cleanly) + **Import** within `1` workspace / `15` cards | **Full `.summon.json` Export & Unlimited Import** | Same + self-service `.summon.json` Cloud Archive download on `account.getsummon.app` |
| **Version History & Trash** | **Local-only:** last `30` automatic revisions/card + unlimited local Named Versions + local `30`-day Trash | **Local-only:** up to `500` automatic revisions/card + unlimited local Named Versions + local `30`-day Trash | **`90`-day rolling Cloud Version History**, synced Named Versions (`200`/card soft cap), Workspace Activity Log, and synced `30`-day Trash |
| **Multi-Device Personal Cloud Sync** | Local-only | Local-only *(portable anytime via `.summon.json`)* | **Full Automatic Personal Cloud Sync** across unlimited macOS & Windows computers with Workspace & per-Card Sync ON/OFF toggles |

---

## 3. Exact Capacity Counting & Boundary Rules (`Summon Free`: `1` Workspace & `15` Cards)

To make the `1` Workspace / `15` Card Free boundary 100% predictable and frustration-free, Summon enforces the following exact rules:

### 3.1 What Counts — and What Never Counts — Toward Free Limits

| Entity / State | Counts Toward `1` Workspace Cap? | Counts Toward `15` Card Cap? | Rationale |
| --- | --- | --- | --- |
| **Active Workspace (Profile)** | **Yes (`1` each)** | — | Every non-trashed workspace in the Profile Switcher counts as 1 workspace. |
| **Active Card on Canvas** (`isDedicatedVisible = true`) | — | **Yes (`1` each)** | Visible floating card on the workspace canvas. |
| **Active Card Hidden to Master List Only** (`isDedicatedVisible = false`, not in Trash) | — | **Yes (`1` each)** | Stored active card searchable/usable from Master List, Quick-Jump, and `@` references. |
| **Active Card Inside a Minimized Spatial Zone** | — | **Yes (`1` each)** | Minimizing a Zone collapses visual clutter without deleting its member cards. |
| **Spatial Zones (Grouping Frames)** | No | **No** | Layout frames organizing cards on the board are never counted as cards. |
| **Sub-Items Inside a Card** *(Checklist rows, File Board files/shortcuts, Macro steps, `{{placeholders}}`, Saved Presets, `@` chips)* | No | **No** | Users can build rich, realistic cards without artificial micro-metering. |
| **Card Version History Snapshots** *(Automatic & Pinned Named Versions)* | No | **No** | Historical snapshots belong to their parent card. |
| **Items in 30-Day Trash** *(Trashed Cards or Trashed Workspaces)* | **No** *(while in Trash)* | **No** *(while in Trash)* | Moving a card to Trash immediately frees `1` slot so a Free user at `15/15` can delete an unwanted card and create a new one right away without being forced to permanently purge Trash first. |
| **System-Generated Conflict-Backup Cards** *(Sync conflict preservation)* | No block | **Never blocked** *(counts once created, never rejected)* | Data-safety invariants override plan caps: automatic conflict backups are always written even if total cards exceed `15`. |

### 3.2 Action-by-Action Behavior at the Free Boundary

Assume the user is on **Summon Free** (`hasLocalPro == false`, i.e., neither `$29` `Summon Pro` nor active `Cloud Sync`) and paid gates are enabled:

1. **Creating a New Card (`+ New Card`, `⌘N` / `Ctrl+N`, Canvas Paste-to-Create, or Duplicate Card):**
   - If `activeCardCount < 15`: succeeds immediately for **any** supported card type (`Snippet`, `AI Task`, `File Board`, `Macro`, etc.).
   - If `activeCardCount >= 15`: blocks creation of card `#16` and opens the calm, dismissible **Summon Pro Upgrade Sheet** showing current usage (`15 / 15 Free cards used`) with primary CTA **`Unlock Summon Pro — $29 One-Time`** (and secondary note that deleting an unused card frees a slot immediately).
2. **Creating a Second Workspace (`+ New Profile / Workspace` or Duplicate Workspace):**
   - Since `activeWorkspaceCount >= 1`: opens the **Summon Pro Upgrade Sheet** (`1 / 1 Free workspace in use — unlock Unlimited Workspaces & Cards for $29 once`).
   - Renaming, reordering, editing app bindings, or customizing the existing `1` workspace is always permitted.
3. **First-Run Onboarding & Installing Curated Starter Boards (`8–10` cards, `1` workspace):**
   - **Case A — Empty Single Workspace (`activeWorkspaceCount == 1` and `activeCardCount == 0`):** Installing any Starter Board from the Welcome screen or Starter Board Gallery **replaces the empty default workspace in place** (adopting the Starter Board's name, cards, and zones). Result: `1` workspace and `8–10` cards—100% within Free limits, leaving `5–7` free card slots for the user to create their own cards right away!
   - **Case B — Non-Empty Free Workspace (`activeCardCount > 0`):**
     - If `activeCardCount + starterBoardCardCount <= 15`: Summon offers **Add to Current Workspace** (`activeCardCount + N / 15 cards`) alongside **Unlock Summon Pro ($29) to Install as Separate Workspace**.
     - If `activeCardCount + starterBoardCardCount > 15`: Summon offers **Replace Current Workspace** (with confirmation and automatic Trash/backup safety) or **Unlock Summon Pro ($29)** for unlimited workspaces and cards.
4. **Importing `.summon.json` Files:**
   - **Exporting `.summon.json`** (Workspace or Single Profile, full or sanitized) is **100% unrestricted forever** regardless of card/workspace count.
   - **Importing `.summon.json` on Free:**
     - **Replace All Workspaces:** Permitted if the imported file contains `<= 1` workspace and `<= 15` cards; prompts `Summon Pro` if the file contains `> 1` workspace or `> 15` cards.
     - **Merge Into Current Workspace:** Permitted if `activeCardCount + netNewCards <= 15`; prompts `Summon Pro` if the merged total would exceed `15` cards.
     - **Import as New Workspace(s):** Prompts `Summon Pro` whenever `activeWorkspaceCount + importedWorkspaces > 1` or total cards `> 15`.
5. **Restoring From 30-Day Trash:**
   - Restoring a trashed card succeeds when `activeCardCount + 1 <= 15`. If already at `15` active cards, Summon explains: *"You already have 15 active cards on Summon Free. Delete another card first or unlock Summon Pro ($29 one-time) for unlimited cards."* (The trashed card stays safely in Trash until its normal 30-day expiry.)
   - Restoring a trashed workspace when `activeWorkspaceCount >= 1` similarly prompts to unlock `Summon Pro` (or replace/delete first).
6. **Version History Restore vs. "Duplicate Revision as New Card":**
   - **Restoring** an earlier version onto an existing card replaces that card's content in place (`+0` net cards) and is **always allowed** even if `activeCardCount >= 15` (even `> 15` after lapse!).
   - **Save Revision as New Card** adds `+1` card and checks `activeCardCount < 15`.

---

## 4. Orthogonal Entitlement States & Offline Permanence

Summon models paid capabilities as **two independent entitlements** (`hasLocalPro` and `hasCloudSync`) rather than a single linear tier ladder:

| Account & Billing State | `hasLocalPro` *(Unlimited Workspaces & Cards)* | `hasCloudSync` *(Multi-Device Sync & 90-Day Cloud History)* | Offline Behavior & Lapse Guarantee |
| --- | --- | --- | --- |
| **1. Guest Free (Signed Out)** | `false` *(`1` workspace / `15` cards)* | `false` *(Local-only)* | 100% offline forever; zero sign-in prompts. |
| **2. Signed-In Free (`$0` Spent)** | `false` *(`1` workspace / `15` cards)* | `false` *(Local-only)* | Account created (e.g., before checkout or after sign-in), ready to buy Pro or Cloud Sync; no automatic trial starts. |
| **3. Summon Pro Only (`$29` One-Time)** | **`true` (Permanent)** | `false` *(Local-only unless Cloud Sync added)* | **Persisted locally on disk** once verified for the signed-in account: works **100% offline forever** across app restarts and OS reboots without phoning home. |
| **4. Cloud Sync Only (`$3.99/mo` or `$36/yr` Active / 7-Day Grace)** | **`true` (While Active)** | **`true`** | Full sync + unlimited workspaces/cards while active. If cancelled later (without `$29` Pro), sync pauses and existing workspaces/cards (`> 1` / `> 15`) remain 100% usable locally forever; only net-new creations past `1` / `15` prompt upgrading. |
| **5. Summon Pro (`$29`) + Cloud Sync (`$3.99/mo` or `$36/yr`)** | **`true` (Permanent)** | **`true`** | Best of both worlds. If Cloud Sync is cancelled months or years later, `hasCloudSync` turns `false` while `hasLocalPro` **remains `true` permanently**. |
| **6. Lapsed Cloud Sync (No `$29` Pro)** | `false` *(gates net-new past `1` / `15` only)* | `false` *(90-day read-only cloud archive)* | Zero data loss locally; cloud copy remains downloadable as `.summon.json` on `account.getsummon.app` for at least `90` days. |

### 4.1 Signing Out & Switching Accounts on a Device With `$29` Pro
- While Account A (which owns `$29` Pro) is signed in on a computer, `hasLocalPro` stays cached and active offline indefinitely.
- If the user **explicitly signs out** of Account A on that computer (e.g., choosing *"Keep a local copy on this computer"* per [Accounts & Authentication §5.2](../sync/accounts-and-authentication.md#52-signing-out-on-this-computer)), the unsigned Guest session reverts to `Summon Free` (`hasLocalPro = false`) so a shared machine cannot leave paid licenses behind—while **all kept local workspaces and cards remain 100% readable, runnable, editable, and exportable** under the non-destructive guarantee! Signing back into Account A restores `hasLocalPro = true` immediately.

---

## 5. Non-Destructive Downgrade, Cancellation & Refund Contract

Whenever an installation transitions from `hasLocalPro = true` back to `Summon Free` (for example: a Cloud-Sync-only subscriber cancels Cloud Sync after building 4 workspaces and 90 cards, a `$29` Pro purchase is refunded in full, or a Pro user signs out while keeping local data):

1. **Zero Data Deletion, Hiding, or Read-Only Lockout:**
   - Every existing workspace (even if `4` workspaces) and every existing card (even if `90` cards across all 10 card types) stays visible on the canvas and Master List, searchable via Quick-Jump, copyable/runnable (including `AI Task`, `Terminal`, `Browser`, `Launcher`, `Macro`, `File Board`, `{{placeholders}}`, and `@` references), editable in place, movable/resizable, and exportable via `.summon.json` forever.
   - Switching between those existing `4` workspaces continues working normally (via Profile Switcher, `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9`, and existing App Auto-Profile bindings!).
   - All themes, `My Themes`, Spatial Zones, Tear-Off Pinning, and Hold-to-Peek continue working without restriction because local features are never locked on Free.
2. **What Summon Free Enforces After Transition:**
   - Creating a *new* workspace while `activeWorkspaceCount >= 1` prompts upgrading.
   - Creating/duplicating/importing *new* cards while `activeCardCount >= 15` prompts upgrading (until deleting down below `15`).
   - Automatic Cloud Sync uploads/downloads pause cleanly while cloud data remains archived (exportable as `.summon.json`) for at least **90 days**.

---

## 6. Open-Source Builds vs. Official Signed Builds & Trademark Rules

| Build Type | Source & Signing | Expected Entitlement Behavior |
| --- | --- | --- |
| **Official Macrofold Builds** *(signed/notarized macOS Direct `.dmg`, Homebrew Cask, signed Windows NSIS installer, and optional Mac App Store build)* | Signed with Macrofold's Apple Developer / Windows signing certificates and connected to `getsummon.app` services | Enforces the canonical **Free (`1` workspace / `15` cards) · Pro (`$29` one-time) · Cloud Sync (`$3.99/mo` or `$36/yr`)** model once live billing gates are enabled. Official signed builds fund solo maintenance, code-signing certificates, cloud sync infrastructure, and ongoing development. |
| **Self-Compiled Open-Source Developer Builds** *(cloned from `github.com/Macrofold/Summon` and built locally without Macrofold release signing)* | Built locally by contributors or power users under Apache 2.0 | Builds cleanly out of the box with zero proprietary secrets required (`./scripts/build_direct.sh`, `npm --prefix windows run build`). Unlocks local workspace/card capacity by default so open-source contributors can build, inspect, and test multi-profile/large-board code freely (overrideable with `SUMMON_SIMULATE_TIER=free` to test the `1` workspace / `15` card Free cap); official hosted `getsummon.app` Cloud Sync servers still require an active paid `Cloud Sync` subscription. |
| **Third-Party Forks (`Apache 2.0`)** | Forked under Apache License 2.0 | Permitted for code reuse and modification per Apache 2.0, **strictly excluding Macrofold's trademarks (Apache 2.0 Section 6)**: forks MUST NOT use the **Summon** name, app icon, official wordmark/branding, or `com.summon.*` / `getsummon.app` identifiers. |

---

## 7. Concrete Worked Examples

- **Example 1 (Developer Trying Everything Free With Zero Account):** Priya downloads **Summon Direct** from `getsummon.app`. Without creating an account, she installs the *AI Coding Cockpit* Starter Board (`1` workspace, `10` cards)—which replaces the blank starter workspace cleanly (`1/1` workspace, `10/15` cards). Over two weeks she customizes *Tokyo Night* in Theme Studio, pins a live server Terminal to her desktop, runs `Claude Code` `AI Task` cards in isolated Git worktrees, and adds `5` custom `{{placeholder}}` snippets (`15/15` cards). Every single feature works with zero countdown banners. On Day 18 she clicks `+ New Card` for card `#16`, sees *"15 / 15 Free cards used — Unlock Unlimited Workspaces & Cards Forever ($29 One-Time)"*, buys Pro in 30 seconds, and immediately creates separate `Coding`, `Client Calls`, and `Personal` workspaces.
- **Example 2 (`$29` One-Time Pro Owner Working Offline on a Flight):** Marcus bought `$29` Summon Pro on his MacBook Pro (no Cloud Sync subscription). On a 12-hour flight with Wi-Fi off, he restarts his Mac, opens Summon, creates a 5th workspace and 30 new cards, and runs local Ollama `AI Task` cards—zero network checks required because his verified permanent Pro entitlement is cached locally on disk.
- **Example 3 (Cloud-Sync-Only Subscriber Cancelling Later):** Elena never bought `$29` Summon Pro, instead subscribing directly to `$36/year` Cloud Sync across her Mac Studio and Windows PC. Over a year she builds `3` workspaces and `64` cards synced across both machines. When she cancels Cloud Sync at year-end, Cloud Sync pauses, her cloud archive stays downloadable for 90 days, and **both computers keep all `3` workspaces and `64` cards 100% usable, editable, and runnable locally forever**. When she later tries to add card `#65` locally, Summon calmly offers `$29` one-time Pro (or resuming Cloud Sync).
- **Example 4 (`$29` Pro + `$3.99/mo` Cloud Sync Subscriber Cancelling Sync):** Devon owns `$29` Summon Pro and tries `$3.99/mo` Cloud Sync for two months while migrating to a new laptop, then cancels Cloud Sync in the Billing Portal. At period end, Cloud Sync stops billing and **Devon's permanent `$29` Summon Pro license keeps unlimited workspaces and cards unlocked forever** on both laptops.
