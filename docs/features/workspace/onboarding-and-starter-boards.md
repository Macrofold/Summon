# Feature Spec: First-Run Onboarding & Built-In Curated Starter Boards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows with 8 bundled role `.summon.json` Starter Boards paired to the Lumen themes; signed Finder/Explorer double-click verification tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **All Tiers (Included in Summon Free)** — every user can install curated Starter Boards (`1` workspace, `8–9` cards) during first-run onboarding or anytime later *(replaces an empty default workspace in place so it stays within Free's `1` workspace / `15` card limit with `6–7` free card slots remaining; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [JSON Import & Export](../storage/json-import-export.md), [Profiles & Master List](./profiles-and-master-list.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Card Creation & Type System](./card-creation-and-type-system.md), [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP10`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-FLOW-05`–`06` resolved)*

---

## 1. Purpose & Motivation

A blank canvas is intimidating—new users who open Summon for the first time on the Mac App Store or from GitHub need an immediate **"aha!" moment in under 30 seconds**. Instead of a sluggish multi-screen onboarding wizard or forced sign-up wall, Summon opens directly onto the live spatial overlay and offers a calm, 1-click **Starter Board Picker** powered by Summon's own portable `.summon.json` format.

---

## 2. First-Run Welcome Experience (Zero Account Wall)

When Summon launches for the very first time on a fresh install (`0` user-created cards):
1. **Immediate Live Overlay:** Summon opens directly over the user's desktop so they immediately feel the floating frosted-glass HUD (never trapped behind an opaque onboarding wizard or login gate).
2. **Calm Floating Welcome Card (Centered, Dismissible Anytime):**
   - **Header:** `"Welcome to Summon"` + live shortcut reminder (`"Press ⌃Space anytime to summon or hide"` on macOS; `"Press Ctrl+Space…"` on Windows).
   - **Primary Choice — Pick a Starter Board (or Start Blank):**
     - Displays visual preview tiles for **8 curated role Starter Boards** matching the marketing site gallery (see §3), each displaying its paired Lumen theme plus an optional **Apply board's paired theme** toggle, alongside a clean **`Start With Blank Canvas`** option.
     - Clicking any Starter Board imports it immediately into a named Profile (`< 150 ms`) and closes the welcome card so the user can immediately click a card, try a `@` reference, check a box, or test a variable!
   - **Quick Setup Footnote (Non-Blocking):**
     - On **macOS Direct**: subtle 1-line link to grant optional Auto-Paste Accessibility permission (never blocks first-run!).
     - On **all editions**: subtle link `"Already have a Summon account? Sign in"` (strictly optional—never pushes sign-up!).
3. **Zero Repeat Nagging:** Once the user picks a Starter Board, clicks `Start With Blank Canvas`, creates their first card, or dismisses the welcome card, it never reappears on subsequent launches.

---

## 3. Built-In Curated Starter Boards (Bundled `.summon.json` Templates)

All curated Starter Boards are bundled locally inside the app (zero internet required!) as validated `.summon.json` templates—so they also double as living examples in the public open-source GitHub repository for users to inspect, remix, and share!

| Starter Board | Paired Theme | Audience | What It Showcases Out of the Box (Exact Zones & Active MVP Cards) |
| --- | --- | --- | --- |
| **1. Builder — Command Center** (`builder-command-center.summon.json`) | **Gridline** | Developers & Builders | **Zones:** `Prompts & Agents`, `Shell & Preview`. **Cards:** `Conventions` + `Implement a feature` (`@Conventions` + placeholders & presets) Snippets, `Review a PR` AI Task, `Ask the repo` AI Quick Chat, `Architecture notes` Scratchpad, `Release checklist` Checklist, `Start dev server` Terminal, `Local preview` Browser, `Screenshots for the PR` File Board. |
| **2. Life — Today's Game Plan** (`life-game-plan.summon.json`) | **Golden Hour** | Daily Focus & Personal | **Zones:** `Today & Family`, `Lists & Quick Help`. **Cards:** `Today` Browser, `To-do` Checklist, `Family details` Scratchpad, `For forms` Snippet, `Summer photos` File Board, `Dinner ideas` AI Quick Chat, `Groceries` Checklist, `Family Drive` Launcher. |
| **3. Marketer — Brand Voice Studio** (`marketer-brand-voice.summon.json`) | **Billboard** | Marketers & Growth | **Zones:** `Voice Library`, `Campaigns & Assets`. **Cards:** `Voice: Everyday`, `Voice: Social`, `Voice: When We Mess Up`, and `Campaign brief` Snippets, `Rewrite in our voice` + `Generate ten subject lines` AI Tasks, `Campaign ideas` AI Quick Chat, `Launch day` Checklist, `Logos and product shots` File Board. |
| **4. Designer — Taste Studio** (`designer-taste-studio.summon.json`) | **Gallery** | Designers & Art Directors | **Zones:** `Brand System`, `Critique & Export`. **Cards:** `Brand palette` + `Type pairing` Scratchpads, `Logo files` File Board, `Critique this layout` AI Task, `Name this colour` AI Quick Chat, `Print-ready` Checklist, `Client feedback reply` Snippet, `Open Figma` Launcher. |
| **5. Seller — Talk Tracks** (`seller-talk-tracks.summon.json`) | **Daylight** | Sales & Account Execs | **Zones:** `On the Call`, `Prep & Follow-Up`. **Cards:** `Talk track` Scratchpad, `Discovery` Checklist, `My Zoom link` + `Follow-up email` Snippets, `Prep for call` Macro, `Account page` Browser, `Research a company` + `Summarise my notes` AI Tasks, `Deck and case studies` File Board. |
| **6. Writer — Quiet Page** (`writer-quiet-page.summon.json`) | **Quiet Page** | Writers & Editors | **Zones:** `Voice & Craft`, `Outline & Notes`. **Cards:** `House voice` Snippet, `Find the word` AI Quick Chat, `Polish paragraph` + `Synonyms by tone` AI Tasks, `Research tab` Browser, `Outline`, `Lines I am saving`, and `Style sheet` Scratchpads, `Revision passes` Checklist. |
| **7. Leader — Next Decision** (`leader-next-decision.summon.json`) | **Compass** | Leaders & Execs | **Zones:** `Priorities & Schedule`, `Decisions & Updates`. **Cards:** `Today` Browser, `Top 3 this week` + `Before I decide` Checklists, `My Zoom link` + `Weekly update` Snippets, `Decision log` Scratchpad, `Summarise this thread` + `Argue the other side` AI Tasks, `Board pack` File Board. |
| **8. Gamer — Quest Log** (`gamer-quest-log.summon.json`) | **Elemental** | Gamers & Tabletop GMs | **Zones:** `Wiki & Builds`, `Run Prep & Squad`. **Cards:** `Boss wiki` + `Crafting recipes` Browsers, `What is a good build?` AI Quick Chat, `What is this boss weak against?` AI Task, `Run notes` + `Upgrade materials` Scratchpads, `Before the Spire` Checklist, `Looking for group` Snippet. |

---

## 4. Installing Additional Starter Boards Later (Starter Gallery)

The proposed [Card Library](../integrations/role-library.md) adds discovery by profession and task and supports adding individual recipes to an existing Profile. Whole boards follow the installation rules here.

- Accessible anytime from **Profile Switcher → Browse Starter Boards…** or **Settings → Privacy & Storage → Starter Boards**.
- **Empty Single Workspace Replacement:** When the user currently has `1` workspace with `0` active cards (such as a fresh install or cleared board), clicking **Install Board** replaces that empty workspace in place—leaving `1` workspace and `8–10` cards (`5–7` free card slots remaining on Summon Free!).
- **Non-Empty Workspace & Free Tier Cap Interaction:** When the user already has non-empty cards:
  - With **Summon Pro (`$29`)** or active **Cloud Sync**: installs cleanly via **`Import as New Profile`** (never overwriting existing profiles or cards).
  - On **Summon Free (`1` workspace / `15` cards)**: if `activeCards + starterBoardCards <= 15`, offers **Add to Current Workspace** alongside **Unlock Summon Pro ($29 One-Time) to Install as Separate Workspace**; if `activeCards + starterBoardCards > 15`, offers **Replace Current Workspace** (with confirmation & Trash safety) or **Unlock Summon Pro ($29 One-Time)**—never silently truncating half a board!

---

## 5. Community Board Sharing (`.summon.json`)

- Because every Starter Board uses the exact same canonical `.summon.json` format specified in [JSON Import & Export](../storage/json-import-export.md):
  - Any user can click **Profile Management → Export Profile…** with **"Sanitize for Sharing"** enabled to strip personal paths, localhost URLs, and optional bulky shelf binaries—producing a single clean `.summon.json` file ready to share in GitHub Discussions, Reddit (`r/macapps`, `r/ClaudeAI`), or a community gallery!
  - Opening a `.summon.json` file via OS double-click or drag-and-drop onto Summon opens Summon's standard **Import Preview Modal** (verifying size bounds, image sanitization, and cross-OS advisories before touching live data!).

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (First Launch in Under 20 Seconds):** A user installs Summon, opens it, clicks **"Life — Today's Game Plan"**, immediately checks off an item on `To-do`, jots a note into `Family details`, and pins their checklist—experiencing Summon's full value in 20 seconds without creating an account.
- **Example 2 (Installing a Second Board Later):** A developer started with **"Builder — Command Center"** and later opens **Profile Switcher → Browse Starter Boards…** to add **"Gamer — Quest Log"**. Summon imports it as a brand-new independent profile without affecting `Builder`.
- **Example 3 (Importing a Shared Community `.summon.json` From GitHub):** A user downloads `cursor-rust-cockpit.summon.json` from a community repo and double-clicks it. Summon brings up the Import Preview Modal showing `1 Profile · 12 Cards (5 Snippets, 2 Terminals, 2 AI Tasks, 1 Checklist, 1 Scratchpad, 1 Browser)` with `"Import as New Profile"` pre-selected safely.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-FLOW-05` | How Starter Boards behave for a Summon Free (`1` workspace / `15` cards) user during first-run onboarding | **Resolved** | Each Starter Board has `1` workspace and `8–10` cards (`<= 15`), all local card types are unlocked on Free, and installing onto an empty single workspace replaces the blank default workspace in place so total workspaces stay `1` ([Open-Core Tiers & Entitlements §3.2](../distribution/open-core-tiers-and-entitlements.md#32-action-by-action-behavior-at-the-free-boundary)). |
| `OQ-FLOW-06` | Registering OS file association for `.summon.json` double-click import on macOS and Windows | **Resolved** | Exported UTI `app.getsummon.workspace` in `Info.plist` (macOS) + `fileAssociations` in `electron-builder.yml` (Windows) routing straight to Summon's non-destructive Import Preview Modal ([Wave 3 Design §7.1](../../projects/workbench-cards-and-wave3-design.md#71-bundled-starter-boards--double-click-summonjson-oq-flow-05--oq-flow-06-resolved)). |
