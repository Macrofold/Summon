# Summon — Product Vision & Expansion Ideas
## From Floating Snippet Board to Open-Source Spatial HUD, Agent Orchestrator & Composable Widget OS

---

## 1. The Core Insight: Why This Paradigm Is Way Bigger Than Copy-Paste

Several established tools already solve parts of this problem. A proposed workflow should earn the extra setup against the one a user has already configured.

| Existing Category | Examples | What They Nail | The Missing Gap |
| --- | --- | --- | --- |
| **Command Launchers** | Raycast, Alfred, Spotlight | Fast global summon, rich actions | A single command is often the shortest path. A separate opportunity arises when the next decision depends on seeing several sources together. |
| **Saved workspaces** | PowerToys Workspaces, Raycast Window Layouts, Vivaldi, Freeter | Reopen app arrangements, saved URLs or tiled views. Freeter also groups project tools, files and web apps. | Test whether changing the incident, account or build once brings every relevant view to the correct resource more easily. [Comparative research](docs/research/task-workspaces.md) |
| **Hardware / Software Macro Pads** | Elgato Stream Deck, BetterTouchTool | Spatial muscle-memory buttons | Rigid icon grids, utilitarian UI, poor text/prompt composability, heavy configuration friction, or extra desk hardware. |
| **Spatial Canvases** | Muse, Obsidian Canvas, Apple Freeform | Beautiful visual clustering & spatial memory | **Trapped inside regular windows.** You must Alt-Tab / switch Spaces, breaking deep flow. |
| **Desktop Widgets** | Native WidgetKit, Widgetify | Glanceable live info | **Buried underneath your windows.** Checking or clicking them requires hiding apps or clearing the desktop. |
| **Temporary Shelves** | Yoink, Dropover, CleanShot Pins | Frictionless floating staging | Single-purpose transient drop zones—not programmable, composable, multi-profile workspaces. |

### Our Unfair Advantage (Built Into Summon's Foundation)
Summon already combines primitives that almost nobody else brings together across **macOS** (App Store & Direct) and **Windows**:

1. **Instant Spatial Summon (`< 150 ms` OS-Wide HUD):** Floats above *every* app, full-screen Space, Stage Manager layout, and Windows Virtual Desktop, then vanishes cleanly while restoring focus. Frequently used cards can stay in familiar positions.
2. **Composable Live DAG Engine (`@` References + Backlinks):** Card A live-embeds Card B's output. Generalize that across card types and **any card can reference, trigger, or feed live state into another card**—turning a static board into a visual, zero-code personal operating surface.
3. **Live Embedded Terminals & Persistent-Cookie Browsers:** Real interactive shell sessions (with live OS process glow) and sign-in-preserving mini web windows live right alongside prompts and notes on the same board.
4. **Visual Hierarchy & Tactile Craft:** Size = importance, color = category, icon/image = instant recognition, and 18 curated dual-mode Light/Dark themes + Theme Studio make summoning the canvas genuinely rewarding.
5. **Multi-Profile Isolation + Cross-Device Sync:** Distinct spatial cockpits for every role you play during the day, backed by portable `.summon.json` files and optional Personal Cloud Sync + Version History.

**The Big Unlock:**
> Evolve from *"a floating snippet, terminal, and browser board"* into **"an Open-Source Summonable Spatial HUD, Agent Orchestrator & Composable Action Surface for macOS and Windows"**—part software Stream Deck, part one-click AI & coding-agent command deck, part spatial prompt/note studio, part cross-Space file board, and part glanceable personal cockpit.

---

## 2. Ten Composable Card & Workflow Archetypes (Beyond Static Text)

Every item on the canvas stays a lightweight, resizable, theme-harmonious card—plugging directly into Summon's `@` reference graph and inline `{{placeholder}}` system. *(Canonical behavioral specifications live in [`docs/features/`](docs/features/README.md).)*

### 2.1 Inline Merge-Tag Placeholders, Saved Presets & "Last Used" Recall
Static templates break the moment one detail changes:
- **Inline "Mad Libs" Tag Pills:** Clicking a card with placeholders (`{{Client Name}}`, `{{multiline: Draft Text}}`, `{{select: Tone | Direct, *Warm, Executive}}`, `{{toggle+: Unit Tests | Write unit tests.}}`) opens a clean rendered text surface with interactive tag pills embedded right inside the sentences.
- **Saved Named Presets ("Versions"):** Have a rich card with 20 placeholders that mostly falls into 5 recurring setups? Pick a **Preset** from a single dropdown at the top (`Enterprise Security`, `Quick UI Polish`, `Startup Pitch`) to fill all 20 tags at once, optionally tweak one tag inline, and hit `Enter`.
- **"Remember Last Used" Recall:** Automatically pre-fill tags with the values from your previous run (or recall recent values per tag with `↓`).
- **Automatic Live System Tokens & Graph Deduplication:** `{{clipboard}}`, `{{date:+3 business days}}`, `{{time}}`, and `{{active_app}}` resolve automatically with zero extra prompts, and variables shared across nested `@` child cards or Macro steps are asked **once** and applied everywhere.

### 2.2 Launcher Cards & Composable Macros ("Zero-Hardware Software Stream Deck")
Clicking a card doesn't have to mean "copy text"—it can **launch tools and orchestrate multi-step routines**:
- **Launcher Cards:** 1-click spatial buttons that run **Apple Shortcuts** on macOS (100% App Store sandbox safe: toggle Focus Mode, dim smart lights, start time tracking, create reminders), open parameterized URLs and app deep links (`vscode://`, `cursor://`, `figma://`, `obsidian://`, Linear/Jira links using `{{clipboard}}`), or open local apps and folders.
- **Composable Macros:** Create a Macro card (e.g., `"Morning Kickoff"` or `"Prep for Client Call"`) that runs an ordered sequence of your existing cards—starting dev-server Terminals, kicking off background **AI Tasks**, opening localhost Browsers, triggering Shortcuts, and **Pinning** your checklist or talking points—with unified up-front placeholder prompting and live step-by-step checkmarks.

### 2.3 Interactive Checklists & "Live Toggle Prompt Builders"
- **Repeatable Checklists:** Resizable on-canvas checklists with a 1-click **Reset** button (Today's Top 3 Tasks, Deploy Pre-Flight, Podcast Recording Check, QA Smoke Test).
- **Composable Conditional Checklists:** Link any checkbox to a `@Card` clause! Checking `[x] Security Audit`, `[x] Perf Pass`, and leaving `[ ] Migration Check` unchecked **dynamically rebuilds** your composite `@MasterPrompt` or `@ClientProposal` card in real time—one visual toggle board instead of 16 near-duplicate templates.

### 2.4 Rich-Markdown Scratchpads (With 1-Click Cheat Sheet Lock) & Voice-Inbox Ideas
- **Zero-Friction Rich-Text / Markdown Notes:** Press `⌃Space`, click directly into a **Scratchpad** card on the canvas, and write with full **bold, italics, bullet lists, numbered lists, headings, inline checkboxes, code blocks, links, and tables** (via formatting buttons or live Markdown shortcuts), then press `Esc`—back in your app in seconds without launching a heavy note app.
- **1-Click Read-Only Cheat Sheet Lock (`🔒`):** Lock any Scratchpad in 1 click so shortcut tables, scripts, and talking points become accident-proof glanceable cheat sheets for Hold-to-Peek and Pinning.
- **Composable Scratchpad & Future Note Sinks:** Reference `@DailyScratchpad` inside `@EndOfDayStandup` to assemble updates automatically, with room for future 1-click "Append to Obsidian / Apple Notes" or quick voice-inbox capture.

### 2.5 Cross-Space File Boards & Visual Reference Cards
Turn parts of any profile into a persistent, multi-workspace **File Staging Board + Visual Brand Kit**:
- **File Board Cards:** Drag screenshots, PDFs, SVGs, zip files, or web links onto a File Board (or paste screenshots directly with `⌘V` / `Ctrl+V`) across full-screen Spaces; summon Summon over Mail, Slack, Keynote, or Figma and drag individual items—or **`Drag All`**—straight into the target app.
- **Visual Reference Cards:** Dedicated visual tiles for **1-click Color Swatch Palettes** (copy `#HEX`, `RGB`, `HSL`, or CSS/Tailwind tokens in one click) and high-clarity **Zoomable Reference Images** (architecture diagrams, UI mockups, maps).

### 2.6 Focus Timers, Glanceable Telemetry & Personal Cockpit Cards
Desktop widgets are invisible when buried under 12 windows; on a summonable HUD (or Tear-Off Pinned), they appear right when needed:
- **Focus Timers, Pomodoro & Stopwatches:** Start/pause a 25-minute focus sprint, custom countdown, or client billing stopwatch right on the board—keeping accurate time in the background across profile switches and sleep.
- **Future Personal & Dev Telemetry Tiles:** Opt-in **Next Meeting Countdown + 1-Click Join** (macOS Calendar / EventKit), world clock strips, live unit/currency/math converters, localhost port health pills (`:3000 ● UP`), or GitHub PR / CI status badges.

### 2.7 Unified AI & Subscription Agent Orchestration (`AI Task` + `AI Quick Chat`)
Bring your **entire AI stack** under one roof in **`Settings → AI & Agents`**—connecting your existing **CLI Agent Subscriptions** (**Claude Code**, **Codex**, **Gemini CLI**, custom harnesses), **BYOK API Keys** (Anthropic, OpenAI, Gemini), **Local Models** (**Ollama**, **LM Studio**), and **On-Device Apple Intelligence** (macOS 26+) so every AI picker across Summon shares one unified list with zero middleman markup:
- **1-Click `AI Task` Cards (Background Agent Workflows & Input Transforms):**
  - Configure once: pick your agent/model, write a prompt (with `@` references, inline `{{placeholders}}`, and saved **Presets**—including pasted text inputs for instant rewrites/translations!), and for coding agents choose **Project Folder**, **Base Branch**, and whether to spin up an **Isolated Git Worktree** per run.
  - Click to run (or trigger inside a **Macro**): runs quietly in the background with clear visual states (`Running`, **`Needs Input / Approval`** in amber so background agents never stall silently, and `Finished`), optional **desktop notifications**, **cleaned-up UI-fied Markdown output** on the card, expandable *Thinking & Tool Activity*, inline **follow-up chat** resuming the exact session, `@` output chaining, and a 1-click **Clean Up** button that safely removes temporary worktrees and branches!
- **1-Click `AI Quick Chat` Cards:**
  - Summon an interactive **Claude Code** or **Codex** session in 1 click inside a sizable, resizable, self-contained floating terminal window (pre-configured to your repo/folder and model, with Minimize and Tear-Off Pinning) whenever you want to ask a quick question or pair side-by-side.

### 2.8 Tear-Off Pinning (Desktop Floating Cards) & `550 ms` Hold-to-Peek
Two zero-clutter interaction modes that multiply the value of every card on your board:
- **Individual Card Tear-Off Pinning:** Click **Pin (`📌`)** on *any* card (a Pomodoro timer, Zoom call talking points, a checklist, a File Board, an `AI Quick Chat`, or a live server Terminal) so **that single card stays floating on your desktop** above all other apps even after the Summon overlay closes—complete with per-card **opacity slider** and **Click-Through Ghost Lock**.
- **Hold-to-Peek Mode (`550 ms` Press-and-Hold):** Tap `⌃Space` / `Ctrl+Space` quickly to open Summon normally, or **hold `⌃Space` / `Ctrl+Space` (~0.55 s)** to flash your board over your work, read a cheat sheet or check an agent spinner, and release to vanish immediately without stealing keyboard focus.

### 2.9 Spatial Cheat Sheets, Interactive Counters & Randomizers
- **Visual Cheat Sheet Boards:** Combine locked Rich-Markdown **Scratchpad** tables (Vim, Blender, Figma, SQL, Regex) with **Zoomable Reference Images** and **Spatial Zones**—instantly glanceable via Hold-to-Peek.
- **Future Stateful Counters, Dice & Micro-Drills:** Tally counters, habit trackers, tabletop RPG dice rollers (`2d6+3`, `d20 adv`, exploding dice), and quick spaced-repetition flashcard tiles between builds.

### 2.10 Context-Aware Auto-Morphing Boards, Dual-Shape Spatial Zones & Quick-Jump
- **Auto-Switch Profiles by Active App:** Tie profiles to specific applications (`Cursor`/`Xcode` → `Coding`; `Figma` → `Design Kit`; `Zoom` → `Meetings`; `Discord` → `GM Screen`) so Summon automatically opens the right board for whatever app you are working in (with a 1-click **Lock Profile** override, plus future macOS Focus Mode / display / schedule triggers).
- **Dual-Shape Minimizable Spatial Zones:** Subtle tinted, labeled background frames behind related cards—drag the header to move the whole group together, or **minimize** a Zone into a compact tile (defaulting to a square, freely draggable and **independently 8-edge resizable in both its minimized and expanded states**!).
- **Overlay Quick-Jump (`⌘K` / `Ctrl+K`) & Future Cursor Mini-Decks:** Jump to or trigger any card across all profiles in 3 keystrokes, with room for future cursor-anchored radial/micro-grid mini-decks.

#### Proposed task workspaces

Save a **recurring activity** as a Profile. Keep it open as an ordinary workspace window for a whole shift, summon it briefly above another app, or tear off just the card needed beside the work. Someone who already arranged their desk can keep the Summon cards and register only the outside destinations they want to reopen. A fixed desk needs no changing input. A producer switching between *Plan next show* and *On air* uses Slack in both places. Planning reopens the editorial channel beside the guest brief. Going on air brings up the crew channel beside the rundown and Q&A. Explicit placement of the producer’s real app windows is worth testing separately from opening those exact views. A desk for a queue of work can take **one selection** each time. Selecting a new pull request should cost a click, with no new card, window arrangement or Profile to build.

Consider an incident commander. The incident queue and handoff checklist always occupy the same spots. Select an incident and the desk can show its linked Slack channel, the dashboard for the affected service and environment, and the current incident document. Select a second incident and each view resolves again. On returning to the first, a private draft is still attached to the first incident. A missing link is visible and can be supplied once. The valuable part is getting the *right views of several tools* back together. Moving the same four app windows into place only solves part of that task.

Use a provider’s existing dashboard, editor or signed-in web app wherever it already does the work well. A dedicated card earns its place when it helps someone make a recurring comparison, carry verified context between tools, or finish a bounded action from the arrangement. Compare the result with a prepared desktop or tab group, including the time spent on setup. [Task layout behavior](docs/features/workspace/task-layouts.md) · [Practical examples](docs/features/integrations/workspace-examples.md)

---

## 3. Sync & Multiplayer (Cloud Continuity + Team Collaboration)

Keep single-user cross-device cloud sync cleanly separated from collaborative team workflows as two distinct first-class features:

### 3.1 Sync *(Personal Cloud Sync & Version History — Built Across macOS, Windows & Web)*
Everything you create in Summon stays seamlessly synced across every Mac and Windows PC signed into your account:
- **Account-Backed Cloud Sync:** Sign into your Summon account across computers to sync workspaces, cards, layouts, saved placeholder Presets, custom themes (`My Themes`), and sanitized visual assets automatically—while keeping API keys, CLI agent sessions, active Git worktrees, and browser cookies strictly local.
- **Granular Sync Toggles (Workspace & Per-Widget):** Toggle **Sync ON** or **Local Only** per workspace or individual card.
- **Version History & 30-Day Trash:** Notion / Google Docs-style revision snapshots per card with inline `@`-reference diffs, pinned Named Versions, and 1-click restore.
- **Full Specification & Research:** See [Sync Feature Specification Suite](docs/features/sync/README.md) and [Auth, Client Architecture & AWS Hosting Research](docs/research/sync-auth-and-aws-hosting.md).

### 3.2 Multiplayer *(Future v2.0+ — Team Sharing, Live Sync Control & Real-Time Presence)*
Turn Summon into a shared spatial operating surface for teams without sacrificing individual control:
- **Share Workspaces or Individual Widgets:** Share an entire team workspace (Support Playbook, Engineering Incident Deck, Sales Battlecards) *or* share a single reusable card (`@SecurityReviewPrompt`, `@DeployChecklist`, `@PricingSnippet`) with teammates.
- **Live Sync Toggle on Shared Items:** Keep **Sync ON** for live team updates, or toggle **Sync OFF** to fork an independent local-only copy on your machine without affecting teammates.
- **Real-Time Co-Editing Presence & Author-Attributed History:** Live collaborator badges/focus rings when editing the same card, plus full author-attributed revision timelines and 1-click rollback.

---

## 4. Audience and value hypotheses

| Audience | Example board | Expected benefit | Willingness to pay (hypothesis) |
| --- | --- | --- | --- |
| **1. AI Developers & Agent Power Users** | 1-click `AI Task` cards running **Claude Code / Codex** subscriptions in isolated Git worktrees with finish/approval notifications, floating `AI Quick Chat` repo sessions, modular `@` prompts with inline tag pills & saved Presets, live token counters | Runs parallel agents safely without branch collisions or silent permission stalls; turns 10-step CLI rituals into 1 click | **Very High** |
| **2. Software Engineers & DevOps** | Developer terminals, parameterized commands and localhost previews, or a review queue beside checks for the selected commit and its linked build | Work across a sequence of reviews or resume an incident after an interruption. For a PR already open in the browser, continue there. | **Very High** |
| **3. Sales Reps, Founders & Solutions Engineers** | Next meeting, rep-authored CRM next step with source, demo deck, pinned talking points and follow-up presets | Join directly when time is short. Cross-tool prep is valuable when a verified deal and its materials are already linked. | **Very High (Pro & B2B)** |
| **4. Customer Support & Success Teams** | Existing account dashboard beside a ticket, reproduction window, reusable policy snippets and a private handoff checklist | Resume escalations that cross the helpdesk boundary. Routine account lookups remain quick in the existing dashboard. | **Very High (Future Teams)** |
| **5. Designers, Video Editors & Audio Producers** | Approved frame beside a specific build and acceptance checklist, or an edit beside its brand swatches, shortcut sheet and approved assets | Compare the same state across tools while editing or checking work. Ordinary frame inspection stays in Figma. | **High** |
| **6. Content Creators, Streamers & Podcasters** | Software Stream Deck HUD: scene & audio Launchers, pinned sponsor-read teleprompter card (with Click-Through!), pre-stream Checklist, Focus Timer | Portable macro deck when traveling; keeps talking points right near the camera lens | **High** |
| **7. Tabletop RPG Game Masters & Writers** | Digital GM Screen floating over Discord/VTTs: locked rules-table Scratchpads, NPC generator prompts with inline Preset dropdowns, world-map Reference Images, session Scratchpad, future dice tiles | Exact digital equivalent of a physical tri-fold DM screen, 150 ms away | **High + Passionate Community** |
| **8. Neurodivergent / ADHD Visual Thinkers** | Calm visual cue board (*Kyoto Washi*, *Everforest*, *Studio*): pinned Top-3 Checklist, gentle Pomodoro Focus Timer, zero-friction rich Scratchpad, resizable Spatial Zones | Solves "out of sight = out of mind" and app-switching spirals without permanent desktop clutter | **High & Loyal** |
| **9. Writers, Journalists & Academics** | Citation snippets with inline tags, pinned outline Scratchpad, 1-click `"Polish Paragraph"` `AI Task` (Apple Intelligence / API), figure File Board, focus timer | Keeps structure, drafts, and fast edits floating over Scrivener/Docs/LaTeX without split-screen cramping | **Medium–High** |
| **10. Medical, Legal & Financial Analysts** | Local note templates, reusable clauses and checklists alongside an approved system of record | Keep reusable material in reach with control over which sources and integrations the user enables. | **Very High** |

---

## 5. Open-Source Community & Open-Core Monetization Engine

### 5.1 Open-Source Trust + Viral `.summon.json` Starter Boards
1. **100% Open-Source Monorepo (`Apache 2.0`):** Keeping Summon open on GitHub builds immediate developer trust (essential for an app touching terminals, CLI agents, and clipboard), enables zero-CLA community contributions, and stays 100% compatible with the Mac App Store and Setapp while reserving the **Summon** brand and official builds under Apache 2.0 Section 6.
2. **Shareable `.summon.json` Starter Boards & Future `.canvaspack` Gallery:**
   - **Built-In First-Run Starter Boards:** New users can jump straight into *AI Coding Cockpit*, *Visual Focus & Daily Desk*, *Designer & Creator Brand Kit*, *Indie Builder & Founder Desk*, or *Tabletop GM Screen* in one click without an account wall.
   - **Browse by profession or task:** Someone filtering to *Customer Support* could find a saved ticket queue, their team’s existing Retool account lookup, an exact-build repro window, and a private handoff checklist. Preview each with example data. Add one card, take selected pieces of a desk, or install the whole layout. A designer and an engineer can discover the same release-comparison layout from either role. The theme remains a separate visual choice. [Card library and profession banks](docs/features/integrations/role-library.md)
   - **Community Sharing:** Safe 1-click `"Sanitize for Sharing"` exports let creators, YouTubers, and developers share boards anywhere—turning every shared `.summon.json` board into organic discovery for Summon.

### 5.2 Open-Core Monetization Strategy (Transparent, Non-Destructive)
*(Full entitlement & downgrade specification in [`docs/features/distribution/open-core-tiers-and-entitlements.md`](docs/features/distribution/open-core-tiers-and-entitlements.md); phased MVP execution order in [`docs/roadmap/mvp.md`](docs/roadmap/mvp.md).)*

1. **Summon Free (`$0` Free Forever — Zero Account Required, No 14-Day Countdown Trial):**
   - Unlocks **100% of local features** inside **`1` Workspace (Profile)** and **`15` active Cards** — every card type (`Snippet`, `Terminal`, `Browser`, `AI Task`, `AI Quick Chat`, `Scratchpad`, `Checklist`, `File Board`, `Launcher`, `Macro`), `@` composition, Inline Merge-Tag Placeholders + Saved Presets + Last Used, `550 ms` Hold-to-Peek, Tear-Off Pinning, Spatial Zones, `⌘K` / `Ctrl+K` Quick-Jump, all 18+ Themes + Theme Studio (`My Themes`), Starter Boards, and full `.summon.json` Export & Import.
2. **Summon Pro (`$29` One-Time Unlock, Plus Applicable Tax):**
   - **Perpetual Local Capacity Unlock (Zero Subscription Required):** Permanently unlocks **Unlimited Workspaces & Unlimited Local Cards** across macOS and Windows (works 100% offline once activated and survives any future Cloud Sync cancellation).
   - *Strict Non-Destructive Guarantee:* Cancelling Cloud Sync or signing out never deletes, hides, or locks users out of existing cards, boards, or exports.
3. **Summon Cloud Sync (`$3.99/month` or `$36/year` Optional Subscription, Plus Applicable Tax):**
   - Automatic cross-device **Personal Cloud Sync** (`2 GB` vault), **90-day rolling Cloud Version History**, and synced 30-day Trash across unlimited macOS and Windows devices — and includes unlimited workspaces & cards for as long as the subscription remains active.
4. **Future Teams & Enterprise (Optional B2B Layer):**
   - **Multiplayer:** Shared team workspaces & widgets, live vs. local-only sync toggles, real-time co-editing presence, role permissions, and author-attributed version history.

---

## 6. High-Level Phased Roadmap

### Stage 1 — Cross-Platform Foundation & Cloud Sync *(Built in Repository Today)*
- **macOS App Store & Direct Editions + Windows Direct Parity:** `< 150 ms` overlay, freeform canvas, 8-edge resize, Shift-to-grid, `Snippet` (`@` DAG + Auto-Paste), `Terminal` (live PTY + process glow), `Browser` (persistent cookies + OAuth popups), 18 WCAG AA dual-mode themes + Theme Studio + optical blur, unified local storage, `.summon.json` export/import, and **Personal Cloud Sync + Version History + Web Account Portal**.

### Stage 2 — 3-Wave Composable & AI Agent MVP *(Sequenced in [`docs/roadmap/mvp.md`](docs/roadmap/mvp.md))*
- **Wave 1 (Core Multipliers):** Inline Merge-Tag Placeholders + Saved Presets + Last Used, `550 ms` Hold-to-Peek, Tear-Off Pinning, App Auto-Profile Switching & `⌘K`/`Ctrl+K` Quick-Jump.
- **Wave 2 (AI Developer Flagship):** Unified `Settings → AI & Agents`, `AI Task` (Claude Code / Codex worktrees, notifications, UI-fied chat), `AI Quick Chat` & Live Token Counter / `@Terminal` / `@AITask` outputs.
- **Wave 3 (Workbench, Open-Source & Billing Launch):** Rich-Markdown `Scratchpad` (+ Cheat Sheet Lock), `Checklist`, Dual-Shape `Spatial Zones`, `File Board`, `Launcher` & `Macro`, Starter Boards, Public `Apache 2.0` Repo Prep, Cloudflare + Neon cloud hosting, and live `$29` Pro + `$3.99/mo` & `$36/yr` Cloud Sync billing *(with `Reference` & `Focus Timer` deferred post-MVP)*.

### Stage 3 — Ecosystem, Telemetry, Companion Surface & Multiplayer *(Long-Term Horizon)*
- **Live Telemetry & Calendar Tiles:** Opt-in Next-Meeting Countdown + 1-Click Join, world clocks/calculators, localhost port & PR/CI status pills, stateful counters/dice.
- **Cursor-Anchored Mini-Decks, Focus-Mode / Schedule Auto-Morphing & Community Board Gallery.**
- **Companion Touch Surface & Team Multiplayer (§3.2).**

---

## 7. Wild-Card "10x" Moonshots Worth Keeping on the Radar

1. **iPhone / iPad "Companion Touch Surface" (Wireless Spatial Stream Deck):**
   Prop your iPhone or iPad under your monitor so your active desktop Summon board renders as a zero-latency tactile touchscreen deck—tapping a tile on your iPad copies a prompt, triggers a Macro, or kicks off an `AI Task` straight on your Mac or PC!
2. **Prompt & Agent Eval Time-Machine:**
   Compare outputs across saved versions of a modular `@` prompt or `AI Task` card side-by-side across different models (`Claude Code` vs. `Codex` vs. local `Ollama`) in parallel isolated worktrees.
3. **"Ambient Focus Studio" Mode:**
   Pair handcrafted themes (*Kyoto Washi*, *Everforest*, *Synthwave ’84*, *Amber Terminal*) with pinned Pomodoro sprints, Top-3 checklists, and optional subtle ambient focus cues.
4. **System-Wide App Intents / CLI / MCP Exposure:**
   Let external tools, Siri, Apple Shortcuts, scripts, or local AI agents trigger Summon cards, read a Scratchpad, or resolve a composed `@` prompt programmatically.

---

## 8. Guardrails: How to Stay Ambitious *Without* Turning Into Bloatware

1. **Speed Is Sacred:** Summon-to-interactive must *always* stay `< 150 ms` regardless of how many card types exist. Heavy web views, terminals, and background AI tasks load lazily and never block frame 1.
2. **Progressive Disclosure:** A new user sees a calm, intuitive board—never a cockpit covered in knobs. Advanced options (Presets, Git worktrees, Click-Through locks) stay tucked cleanly away until needed.
3. **Local-First & Zero-Creep Privacy:** Core local workflows require zero account and zero telemetry. Network, AI models, and notifications run strictly on explicit user opt-in, and API keys / CLI sessions never leave the user's machine.
4. **Everything Composes Through One Graph:** Resist disconnected mini-apps. Cards compose through `@` references, share one inline `{{placeholder}}` system, and chain cleanly inside **Macros**—that unified composability is Summon's moat.
