# Feature Spec: First-Run Onboarding & Built-In Curated Starter Boards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows with 8 bundled role `.summon.json` Starter Boards paired to the Lumen themes; signed Finder/Explorer double-click verification tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Basic (Free)** — every user (Guest/Basic or Pro) can install curated Starter Boards during first-run onboarding or anytime later from Settings / Profile Switcher *(Starter Boards using Pro card types stay 100% inspectable/runnable in Basic preview or activate seamlessly during the 14-day Pro trial; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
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

| Starter Board | Paired Theme | Audience | What It Showcases Out of the Box (Using Active MVP Card Types) |
| --- | --- | --- | --- |
| **1. Builder — Ship Mode** (`builder-command-center.summon.json`) | **Gridline** | Developers & Builders | `@CodingRules` + `@PRReview` Snippet graph with `{{Language}}` & `{{clipboard}}` + presets, `Ship Checklist`, `Deploy` Terminal, `Staging Logs` Browser, `Fix Bug in Worktree` AI Task, `Repo Quick Chat` AI Quick Chat, locked `Git & Tmux Keys` Scratchpad, and `Start Dev Day` Macro. |
| **2. Life — Today's Game Plan** (`life-game-plan.summon.json`) | **Golden Hour** | Daily Focus & Personal | `Today's Top 3` Checklist, `Quick Brain Dump` Scratchpad, `Dinner Ideas` Snippet with `{{select: Mood}}` + presets, `Polite Follow-Up` Snippet with `{{Name}}`, `Weekly Budget` Browser, `Meal Plan Helper` AI Task, `Family Docs` File Board, and `Start Morning` Macro. |
| **3. Marketer — Brand Voice Studio** (`marketer-brand-voice.summon.json`) | **Billboard** | Marketers & Growth | `@BrandVoice` + `@LaunchPost` Snippet graph with `{{select: Channel}}` + presets, `Launch Checklist`, `Campaign Brief` Scratchpad, `Analytics` Browser, `Rewrite Hook` AI Task, `Campaign Brainstorm` AI Quick Chat, `Brand Kit` File Board, and `Publish Prep` Macro. |
| **4. Designer — Taste Studio** (`designer-taste-studio.summon.json`) | **Gallery** | Designers & Art Directors | Locked `Design Tokens` Scratchpad, `@CritiqueReply` Snippet with `{{select: Tone}}` + presets, `Handoff Checklist`, `Brand Assets` File Board, `Design System` Browser, `Alt Text & Copy` AI Task, `Critique Partner` AI Quick Chat, and `Open Figma` Launcher. |
| **5. Seller — Talk Tracks** (`seller-talk-tracks.summon.json`) | **Daylight** | Sales & Account Execs | `@DiscoveryPlaybook` + `@FollowUpEmail` Snippet graph with `{{Prospect}}` & `{{select: Stage}}` + presets, `Call Prep` Checklist, `Deal Notes` Scratchpad, `CRM Pipeline` Browser, `Objection Coach` AI Task, `Account Prep Chat` AI Quick Chat, `One-Pagers` File Board, and `Prep Next Call` Macro. |
| **6. Writer — Quiet Page** (`writer-quiet-page.summon.json`) | **Quiet Page** | Writers & Editors | Locked `Style Rules` Scratchpad, `Working Draft` Scratchpad, `@TightenProse` Snippet with `{{select: Goal}}` + presets, `Revision Checklist`, `Research Links` Browser, `Line Editor` AI Task, `Story Partner` AI Quick Chat, `Reference Clips` File Board, and `Open Draft Folder` Launcher. |
| **7. Leader — Next Decision** (`leader-next-decision.summon.json`) | **Compass** | Leaders & Execs | `One-Page Memo` Snippet with `{{Decision}}` & `{{Owner}}`, `1:1 Questions` Snippet with presets, `Weekly Priorities` Checklist, `Decision Log` Scratchpad, `KPI Dashboard` Browser, `Synthesize Update` AI Task, `Strategy Sounding Board` AI Quick Chat, `Board Deck` File Board, and `Monday Briefing` Macro. |
| **8. Gamer — Quest Log** (`gamer-quest-log.summon.json`) | **Elemental** | Gamers & Tabletop GMs | `Session Prep` Checklist, locked `Rules & Hotkeys` Scratchpad, `Campaign Notes` Scratchpad, `NPC & Encounter` Snippet with `{{select: Archetype}}` + presets, `Wiki & Build Planner` Browser, `Lore Helper` AI Task, `Maps & Handouts` File Board, and `Launch Game Night` Macro. |

---

## 4. Installing Additional Starter Boards Later (Starter Gallery)

- Accessible anytime from **Profile Switcher → Browse Starter Boards…** or **Settings → Privacy & Storage → Starter Boards**.
- Clicking **Install Board** on any template ALWAYS uses Summon's safe **`Import as New Profile`** mode (never overwrites existing profiles or cards!), creating cleanly remapped UUIDs and switching directly into the newly installed profile.
- **Basic Tier Cap Interaction:** If installing a Starter Board would exceed Basic's 3-workspace or 50-card creation limit, Summon displays a clear, honest preview explaining how many cards the board contains and offers either **Start 14-Day Free Pro Trial** or **Manage Existing Profiles**—never silently truncating half a board!

---

## 5. Community Board Sharing (`.summon.json`)

- Because every Starter Board uses the exact same canonical `.summon.json` format specified in [JSON Import & Export](../storage/json-import-export.md):
  - Any user can click **Profile Management → Export Profile…** with **"Sanitize for Sharing"** enabled to strip personal paths, localhost URLs, and optional bulky shelf binaries—producing a single clean `.summon.json` file ready to share in GitHub Discussions, Reddit (`r/macapps`, `r/ClaudeAI`), or a community gallery!
  - Opening a `.summon.json` file via OS double-click or drag-and-drop onto Summon opens Summon's standard **Import Preview Modal** (verifying size bounds, image sanitization, and cross-OS advisories before touching live data!).

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (First Launch in Under 20 Seconds):** A designer installs Summon, opens it, clicks **"Visual Focus & Daily Desk"**, immediately checks off an item on `Today's Top 3`, jots a note into `Quick Brain Dump`, and pins their checklist—experiencing Summon's full value in 20 seconds without creating an account.
- **Example 2 (Installing a Second Board Later):** A developer started with `"AI Coding Cockpit"` and later opens **Profile Switcher → Browse Starter Boards…** to add `"Tabletop GM Screen"`. Summon imports it as a brand-new independent profile without affecting `"AI Coding Cockpit"`.
- **Example 3 (Importing a Shared Community `.summon.json` From GitHub):** A user downloads `cursor-rust-cockpit.summon.json` from a community repo and double-clicks it. Summon brings up the Import Preview Modal showing `1 Profile · 12 Cards (5 Snippets, 2 Terminals, 2 AI Tasks, 1 Checklist, 1 Scratchpad, 1 Browser)` with `"Import as New Profile"` pre-selected safely.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-FLOW-05` | How Starter Boards containing Pro-tier card types behave for a Basic (signed-out) user during first-run onboarding | **Resolved** | Each Starter Board has `8–11` cards (`≪ 50` Basic cap); Basic's non-destructive contract allows installing and running any Starter Board immediately on first launch ([Wave 3 Design §7.1](../../projects/workbench-cards-and-wave3-design.md#71-bundled-starter-boards--double-click-summonjson-oq-flow-05--oq-flow-06-resolved)). |
| `OQ-FLOW-06` | Registering OS file association for `.summon.json` double-click import on macOS and Windows | **Resolved** | Exported UTI `app.getsummon.workspace` in `Info.plist` (macOS) + `fileAssociations` in `electron-builder.yml` (Windows) routing straight to Summon's non-destructive Import Preview Modal ([Wave 3 Design §7.1](../../projects/workbench-cards-and-wave3-design.md#71-bundled-starter-boards--double-click-summonjson-oq-flow-05--oq-flow-06-resolved)). |
