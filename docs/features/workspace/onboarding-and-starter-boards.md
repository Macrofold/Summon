# Feature Spec: First-Run Onboarding & Built-In Curated Starter Boards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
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
     - Displays visual preview tiles for **5 curated Starter Boards** tailored directly to Summon's core audiences (see §3), plus a clean **`Start With Blank Canvas`** option.
     - Clicking any Starter Board imports it immediately into a named Profile (`< 150 ms`) and closes the welcome card so the user can immediately click a card, try a `@` reference, check a box, or test a variable!
   - **Quick Setup Footnote (Non-Blocking):**
     - On **macOS Direct**: subtle 1-line link to grant optional Auto-Paste Accessibility permission (never blocks first-run!).
     - On **all editions**: subtle link `"Already have a Summon account? Sign in"` (strictly optional—never pushes sign-up!).
3. **Zero Repeat Nagging:** Once the user picks a Starter Board, clicks `Start With Blank Canvas`, creates their first card, or dismisses the welcome card, it never reappears on subsequent launches.

---

## 3. Built-In Curated Starter Boards (Bundled `.summon.json` Templates)

All curated Starter Boards are bundled locally inside the app (zero internet required!) as validated `.summon.json` templates—so they also double as living examples in the public open-source GitHub repository for users to inspect, remix, and share!

| Starter Board | Target Audience | What It Showcases Out of the Box | Edition Adaptation (App Store vs. Direct/Windows) |
| --- | --- | --- | --- |
| **1. AI Coding Cockpit** | AI Developers & Builders | Modular `@Persona` + `@CodingRules` + `@PRReview` Snippet graph (with inline `{{Language}}` & `{{clipboard}}` tags + saved Presets), a conditional `Review Focus` Checklist, a `Quick Repo Chat` (`AI Quick Chat`), a `Fix Bug in Worktree` (`AI Task`), a locked `Git & Tmux Keys` Scratchpad cheat sheet, a `Dev Server` Terminal card, and a `Localhost :3000` Browser card—grouped in collapsible Spatial Zones (`Prompts & Agents`, `Live Tools`). | On **macOS App Store**, adapts CLI-only `Terminal` / `AI Quick Chat` slots cleanly to an `Apple Intelligence / API` `AI Task` card + `Git & Docs` `Launcher` card so every card on the board works cleanly out of the box! |
| **2. Visual Focus & Daily Desk** | Visual Thinkers, ADHD, Knowledge Workers | Serene layout in *Kyoto Washi* / *Studio* aesthetic: `Today's Top 3` interactive Checklist (ready to Tear-Off Pin!), `25m Deep Focus` Pomodoro Timer, rich-Markdown `Quick Brain Dump` Scratchpad (composable into `@EndOfDaySummary`), `Meeting Follow-Up` Snippet with inline `{{Client}}` & `{{date:+3 business days}}` tags, and a locked `Keyboard Shortcuts` Scratchpad. | 100% identical across Mac App Store, Mac Direct, and Windows Direct. |
| **3. Designer & Creator Brand Kit** | Designers, Content Creators, Founders | Interactive `Brand Colors` Color Swatch Palette Reference card, `Brand Assets` File Board (ready for logos/headshots/decks), `Client Feedback Reply` Snippet with inline `{{select: Tone \| Warm, Direct, Concise}}` tag, `Wireframe Reference` zoomable Reference Image card, and `Start Focus / Recording` Launcher & Macro cards. | 100% identical across all editions (Apple Shortcut step gracefully adapts on Windows). |
| **4. Indie Builder & Founder Desk** | Builders, PMs, Solopreneurs | `Launch Checklist` (resettable), `Customer Support Replies` composable `@Policy` snippets, `Linear / GitHub Issue Opener` (`{{clipboard}}` Launcher cards), `Metrics Dashboard` Browser card, `Weekly Update` composed from `@WinScratchpad`, and `Polish Paragraph` `AI Task` card. | 100% identical across all editions. |
| **5. Tabletop GM Screen** | Tabletop RPG Game Masters & Writers | Showcases spatial layout & visual craft: locked `Rules Quick-Ref` Markdown table Scratchpad, live `Session Notes` Scratchpad, `NPC Generator` Snippet with inline `{{select: Archetype}}` + Presets, `Session Prep` Checklist, `World Map` zoomable Reference Image card, and `Campaign Wiki` Browser card. | 100% identical across all editions. |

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

- **Example 1 (Mac App Store First Launch):** A designer downloads Summon from the Mac App Store, opens it, clicks **"Visual Focus & Daily Desk"**, immediately checks off an item on `Today's Top 3`, clicks the Pomodoro card to watch it tick, and pins it—experiencing Summon's full value in 20 seconds without creating an account.
- **Example 2 (Installing a Second Board Later):** A developer started with `"AI Coding Cockpit"` and later opens **Profile Switcher → Browse Starter Boards…** to add `"Tabletop GM Screen"`. Summon imports it as a brand-new independent profile without affecting `"AI Coding Cockpit"`.
- **Example 3 (Importing a Shared Community `.summon.json` From GitHub):** A user downloads `cursor-rust-cockpit.summon.json` from a community repo and double-clicks it. Summon brings up the Import Preview Modal showing `1 Profile · 12 Cards (5 Snippets, 2 Terminals, 2 AI Tasks, 1 Checklist, 1 Scratchpad, 1 Browser)` with `"Import as New Profile"` pre-selected safely.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-FLOW-05` | How Starter Boards containing Pro-tier card types behave for a Basic (signed-out) user during first-run onboarding | **Resolved** | Each Starter Board has `8–11` cards (`≪ 50` Basic cap); Basic's non-destructive contract allows installing and running any Starter Board immediately on first launch ([Wave 3 Design §7.1](../../projects/workbench-cards-and-wave3-design.md#71-bundled-starter-boards--double-click-summonjson-oq-flow-05--oq-flow-06-resolved)). |
| `OQ-FLOW-06` | Registering OS file association for `.summon.json` double-click import on macOS and Windows | **Resolved** | Exported UTI `app.getsummon.workspace` in `Info.plist` (macOS) + `fileAssociations` in `electron-builder.yml` (Windows) routing straight to Summon's non-destructive Import Preview Modal ([Wave 3 Design §7.1](../../projects/workbench-cards-and-wave3-design.md#71-bundled-starter-boards--double-click-summonjson-oq-flow-05--oq-flow-06-resolved)). |
