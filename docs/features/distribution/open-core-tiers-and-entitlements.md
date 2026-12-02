# Feature Spec: Open-Core Tiers, Entitlements & Open-Source Distribution

- **Applies To:** macOS (`Summon` App Store & `Summon Direct`), Windows (`Summon Windows`), Hosted Web Account Portal (`https://account.getsummon.app`), and Public Open-Source Repository (`Macrofold/Summon`)
- **Status:** Canonical Target Specification *(Core Basic 3-workspace / 50-card cap & Sync/Billing entitlement scaffolding exist today; expanded Pro feature gating is Proposed — see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Related Specs:** [Accounts & Authentication](../sync/accounts-and-authentication.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md), [Version History](../sync/version-history.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md), [Onboarding & Starter Boards](../workspace/onboarding-and-starter-boards.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`OSS01`–`OSS05`, `EXP11`) · [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-DIST-*`)

---

## 1. Purpose & Philosophy

Summon follows a **community-first, transparent Open-Core / Freemium model**:
1. **100% Public Open-Source Codebase (Apache 2.0):** The full monorepo (`Summon/`, `windows/`, `backend/`, `web/`, and documentation) is licensed under **Apache License 2.0**—giving developers maximum transparency (critical for an app with terminal, clipboard, and browser capabilities), zero contributor CLA paperwork, clean Mac App Store / Setapp compatibility, patent protection, and explicit **Section 6 trademark reservation** protecting the **Summon** name, logo, app icon, and official signed builds.
2. **Genuinely Useful Free Core (`Basic`, Zero Account Required):** Anyone can install official Summon builds and use the core floating spatial workbench locally forever with zero mandatory sign-up, zero ads, zero telemetry, and full `.summon.json` export/import.
3. **High-Value `Pro` Upgrade (With Automatic 14-Day Free Trial):** Power workflows—inline merge-tag placeholders & saved Presets, conditional `@` prompt builders, tear-off pinning, Hold-to-Peek, auto-profile switching, resizable/collapsible Spatial Zones, File Board, Launcher/Macro cards, Focus Timers, AI Task & AI Quick Chat cards (powered by Claude Code / Codex subscriptions, API keys, local models, or Apple Intelligence), all 18+ themes + Theme Studio, unlimited boards/cards, and Personal Cloud Sync + 90-day Version History—unlock cleanly under **one unified Pro entitlement** across macOS App Store, macOS Direct, and Windows.
4. **Never Hold User Data Hostage:** Downgrading from Pro (or ending a 14-day trial) **never deletes, hides, or breaks** existing user boards, cards, or files—and `.summon.json` export stays free forever.

---

## 2. Canonical Basic vs. Pro Feature Matrix

*(Aligns 1:1 with [`SYNC-OQ-06`](../sync/README.md#6-decisions--open-design-items) and [Accounts & Authentication §6](../sync/accounts-and-authentication.md#6-hosted-web-account-portal-scope).)*

| Capability Area | **Summon Basic (Free — No Account Required)** | **Summon Pro (14-Day Free Trial + Unified Entitlement)** |
| --- | --- | --- |
| **Workspaces (Profiles) & Card Limits** | Up to **3 Workspaces (Profiles)** and **50 cards total** across all workspaces | **Unlimited** Workspaces and **Unlimited** cards *(cloud sync soft cap: `25,000` cards / `2 GB` storage)* |
| **Floating Spatial Canvas & Core UX** | Full `< 150 ms` overlay, global hotkey, freeform drag, 8-edge resize, 16-pt Shift-to-grid, Master List, **`⌘K` / `Ctrl+K` Quick-Jump**, **`⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` Profile Hotkeys**, Auto-Paste (Direct/Windows), non-destructive multi-display clamping | Same + **Hold-to-Peek Ghost Mode**, **Individual Card Tear-Off Pinning**, **Context-Aware Auto-Profile Switching**, and **Spatial Zones (Grouping Frames)** |
| **Core Card Types** | **`Snippet`** (full `@` Snippet-to-Snippet live composition, backlinks, deletion guard, char/word counts), **`Terminal`** (Direct/Windows live PTY & mini-terminal), **`Browser`** (persistent cookies & toolbar), **`Scratchpad`** (rich-Markdown inline editor + Read-Only Cheat Sheet Lock), **`Checklist`** (standalone resettable checklist), **`Reference`** (`Zoomable Reference Image` mode) | All Basic card types + **`Launcher`** (URLs, deep links, Apple Shortcuts, app/folder openers), **`Macro`** (multi-step card sequences), **`Focus Timer`** (Pomodoro/Countdown/Stopwatch), **`File Board`** (cross-Space file, screenshot & brand staging), **`AI Task`** (1-click or input-driven CLI Agent / worktree / API / local / Apple Intelligence workflows), **`AI Quick Chat`** (resizable floating CLI agent terminal, Direct/Windows), and **`Reference` Color Swatch Palette** mode |
| **Advanced Composition & Prompt Metrics** | Snippet-to-Snippet `@` composition; live word & character counts | **Inline Merge-Tag Placeholders, Saved Presets & Last Used** (`{{var}}`, `{{select}}`, `{{toggle}}`, `{{multiline}}`, `{{clipboard}}`, `{{date}}`, etc.); **Conditional `@` Checklist Clauses**; **Cross-Type `@` Composition** (`@Scratchpad`, `@Reference` Palette, `@Terminal` output, `@Timer`, `@Browser` URL, `@AITask` chaining); **Live AI Token Counter & Budget Breakdown** |
| **Appearance, Themes & Blur** | System / Light / Dark live mode + **4 curated dual-mode themes** (**`Studio`**, **`Tokyo Night`**, **`Kyoto Washi`**, **`Catppuccin`**) + standard backdrop blur (`Clear Frost` / `None`) & Reading Text Scale | **All 18+ curated dual-mode themes** + full **Theme Studio** (`My Themes` custom save/rename/duplicate/delete, all 7 surface materials, all 6 optical blur styles, custom palette colors, corner radius, typography, custom running glow color) |
| **Data Portability & Onboarding** | **Full `.summon.json` Export & Import** (Workspace & Single Profile), same-machine macOS App Group unification, **Starter Board Gallery** (preview & install within Basic limits) | Same (with unlimited profiles/cards and full custom theme portability) |
| **Version History & Trash** | Local-only history: last **`30` revisions per card** on disk + local 30-day Trash recovery | **`90`-day rolling Cloud Version History**, **unlimited pinned Named Versions** *(soft cap `200`/card)*, Workspace Activity Log, and synced 30-day Trash |
| **Multi-Device Personal Cloud Sync** | Local-only (zero account required) | **Full Personal Cloud Sync** across unlimited macOS & Windows devices with Workspace & per-Widget Sync ON/OFF toggles |

---

## 3. Non-Destructive Downgrade & Calm Upgrade UX

### 3.1 Strict Non-Destructive Downgrade Contract
Whenever a user's **14-day Pro trial** ends or a **Pro subscription** lapses (returning the installation to **Basic**):
1. **Zero Data Loss or Lockout:**
   - Every existing Workspace (even if > 3) and every existing Card (even if > 50, and **regardless of card type**—including existing Launcher, Macro, Timer, File Board, AI Task, AI Quick Chat, or Color Palette cards!) remains **100% readable, searchable, runnable/copyable locally, and exportable via `.summon.json` forever**.
   - Existing cards containing `{{placeholders}}`, saved **Presets**, or cross-type `@` references continue resolving cleanly so active daily workflows never suddenly break mid-week.
   - Existing **Spatial Zones** stay visible, resizable, collapsible, and deletable (creating *new* Spatial Zones prompts Pro).
   - Existing saved **`My Themes`** remain visible in Theme Studio (switching to a locked built-in theme or saving *new* edits in Theme Studio prompts Pro; if currently on a custom/Pro theme when lapsing, the active visual look continues rendering calmly until the user switches away, with a subtle notice in Theme Studio).
2. **What Basic Enforces After Lapse:**
   - Creating *new* Workspaces beyond `3` or *new* Cards beyond `50` prompts an upgrade (deleting down below the cap unlocks new creation cleanly).
   - Creating *new* Pro-only card types (`Launcher`, `Macro`, `Focus Timer`, `File Board`, `AI Task`, `AI Quick Chat`), turning ON Pro-only modes (`Hold-to-Peek`, `Tear-Off Pinning`, `Auto-Profile Switching`, `New Spatial Zone`), or running Cloud Sync shows a calm, honest upgrade card.
   - Cloud Sync pauses cleanly while cloud data remains archived (read-only & downloadable via `.summon.json` on `account.getsummon.app`) for at least **90 days**.

### 3.2 Calm, Honest, Guideline-Compliant Upgrade Prompts
- **Zero Nagging:** Summon MUST NEVER interrupt overlay summoning (`⌃Space` / `Ctrl+Space`), show random countdown banners on the canvas, or nag signed-out Guest users who stay within Basic features.
- **Contextual, Dismissible Pro Sheet:** Only shown when the user explicitly clicks a feature badged **`Pro`** (e.g., clicking `AI Task` in the Card Type Picker, clicking `Pin` on a card, or clicking a locked theme in Theme Library):
  - Explains clearly in 1–2 sentences what the feature unlocks.
  - Primary CTA:
    - If eligible for the 14-day free trial: **`Start 14-Day Free Pro Trial`** (no credit card required for trial start on Direct/Windows; standard StoreKit trial flow on Mac App Store).
    - Otherwise: **`Upgrade to Pro`**.
  - **Strict Mac App Store Compliance (Apple Guidelines 3.1.1 & 3.1.3(b)):**
    - In the **`Summon` (Mac App Store)** edition, upgrade buttons open native **StoreKit 2 In-App Purchase** sheets ONLY—with **zero** external pricing/checkout links pointing to Stripe or `account.getsummon.app` for purchasing.
    - In **`Summon Direct` (macOS)** and **`Summon Windows`**, upgrade buttons open Stripe checkout / billing via `https://account.getsummon.app`.
    - In **all** editions, signing into an account that already purchased Pro on *any* platform (Apple StoreKit 2 OR Stripe) unlocks Pro automatically everywhere!

---

## 4. Open-Source Builds vs. Official Signed Builds & Trademark Rules

Because Summon's full monorepo (`Macrofold/Summon`) is open source under **Apache 2.0**:

| Build Type | Source & Signing | Expected User-Facing Behavior |
| --- | --- | --- |
| **Official Macrofold Builds** *(Mac App Store, signed/notarized Direct `.dmg`, Homebrew Cask, signed Windows installer)* | Signed with Macrofold's Apple Developer / Windows signing certificates and connected to official `getsummon.app` services | Runs the canonical **Basic / Pro** open-core experience (free Basic core + 14-day Pro trial + StoreKit 2 / Stripe unified Pro entitlement + official Personal Cloud Sync). Official signed builds fund solo maintenance, signing certificates, hosting, and ongoing development. |
| **Self-Compiled Open-Source Developer Builds** *(cloned from GitHub and built locally without official Macrofold signing / billing configuration)* | Built locally by contributors or power users under Apache 2.0 | Builds cleanly out of the box with zero proprietary secrets required (`./scripts/build_direct.sh`, `npm --prefix windows run build`). Local open-core features remain testable/usable by contributors developing or inspecting Summon locally without requiring live StoreKit/Stripe credentials; hosted `getsummon.app` Cloud Sync servers still require a valid Summon Pro account. |
| **Third-Party Forks (Apache 2.0)** | Forked under Apache 2.0 | Permitted for code reuse and modification per Apache 2.0, **strictly excluding** Macrofold's trademarks (Apache 2.0 Section 6): forks MUST NOT use the **Summon** name, app icon, official branding, or `com.summon.*` / `getsummon.app` identifiers. |

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Mac App Store Visual Thinker Discovering Summon Free):** User downloads Summon free from the Mac App Store without creating an account. They use *Kyoto Washi* theme, build 2 profiles (`Daily` and `Writing`) with 18 Snippet, Checklist, Scratchpad, and Reference cards—completely free forever with zero prompts. Two weeks later they click **Pin (`📌`)** on their Checklist card → a calm native sheet explains Tear-Off Pinning + all Pro features and offers a native StoreKit 2 Pro upgrade.
- **Example 2 (Cross-Platform Developer Buying Once):** Developer installs **Summon Direct** on macOS and **Summon Windows** on their gaming/dev PC, signs into their Summon account, and subscribes via Stripe on `account.getsummon.app` (or via Mac App Store IAP). Both machines immediately unlock **Pro** (Placeholders & Presets, File Board, AI Task & AI Quick Chat, Auto-Profile Switching, 18 Themes, Cloud Sync, 90-day History).
- **Example 3 (Graceful Trial Expiration):** A user tries Pro for 14 days, builds 4 profiles with 62 cards (including 2 File Board cards and 3 AI Task cards), and decides not to subscribe yet. On Day 15, Cloud Sync pauses and **all 4 profiles and 62 cards remain 100% usable locally**—nothing vanishes, nothing turns read-only, and they can export everything via `.summon.json` anytime. Trying to create card #63 calmly explains the 50-card Basic limit.
- **Example 4 (Open-Source Contributor Building Locally):** A contributor clones `github.com/Macrofold/Summon`, runs tests (`verify_app_store_ready.sh` / `npm --prefix windows run test`), fixes a bug in Checklist Cards, and submits a PR under Apache 2.0 with zero CLA paperwork or proprietary dependencies.

---

## 6. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-DIST-01` | Pricing options for Pro: recurring subscription only (covering Cloud Sync + Pro features) vs. also offering a **one-time perpetual "Local Pro" unlock** (all local Pro features unlocked permanently without Cloud Sync) | Decision required | **Recommend evaluating both before launch:** Recurring Pro (e.g., ~\$5/mo or ~\$48/yr) funds Cloud Sync + ongoing maintenance cleanly, while an optional **Local Pro one-time purchase** (e.g., ~\$29–\$39 one-time for all local Pro features excluding Cloud Sync) removes subscription friction for privacy-first solo developers and Mac App Store buyers! *(Confirm preferred SKU structure with Mike before wiring billing UI.)* |
| `OQ-DIST-02` | Exact behavior of local Pro feature gates in unsigned/self-compiled open-source builds | Open | Default local/unsigned open-source developer builds so contributors can develop, run, and test all local features freely (while official Release-signed Macrofold builds enforce the canonical Basic/Pro entitlement state cleanly, with a developer tier-preview toggle for testing both tiers). |
| `OQ-DIST-03` | Official copyright holder entity string across license, notice, and app packaging metadata | Decision required | Confirm whether the canonical copyright string should read `Copyright © 2026 Macrofold` (cleanest for trademark/company alignment with `Macrofold/Summon`) or `Copyright © 2026 Summon Contributors`. |
