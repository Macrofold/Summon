# Summon — Product Vision & Expansion Ideas
## From Floating Snippet Board to Summonable Spatial HUD & Composable Widget OS

---

## 1. The Core Insight: Why This Paradigm Is Way Bigger Than Copy-Paste

Most macOS productivity tools force an awkward trade-off:

| Existing Category | Examples | What They Nail | The Missing Gap |
| --- | --- | --- | --- |
| **Command Launchers** | Raycast, Alfred, Spotlight | Fast global summon, rich actions | **100% linear text search.** You must *remember the name* of every snippet, macro, or bookmark. Zero spatial memory, zero visual grouping, zero live composability. |
| **Hardware / Software Macro Pads** | Elgato Stream Deck, BetterTouchTool | Spatial muscle-memory buttons | Rigid icon grids, utilitarian UI, poor text/prompt composability, heavy configuration friction, or extra desk hardware. |
| **Spatial Canvases** | Muse, Obsidian Canvas, Apple Freeform | Beautiful visual clustering & spatial memory | **Trapped inside regular windows.** You must Alt-Tab / switch Spaces, breaking deep flow. |
| **macOS Desktop Widgets** | Native WidgetKit, Widgetify | Glanceable live info | **Buried underneath your windows.** Checking or clicking them requires hiding apps or clearing the desktop. |
| **Temporary Shelves** | Yoink, Dropover, CleanShot Pins | Frictionless floating staging | Single-purpose transient drop zones—not programmable, composable, multi-profile workspaces. |

### Our Unfair Advantage (Already Built in v1.0)
Summon already combines four primitives that almost nobody else combines well on macOS:

1. **Instant Spatial Summon (150 ms OS-Wide HUD):** Floats above *every* app, full-screen Space, and Stage Manager layout, then vanishes cleanly while restoring focus. Humans recall **where** something lives on a 2D surface vastly faster than recalling its exact name.
2. **Composable Live DAG Engine (`@` References + Backlinks):** Today, Card A live-embeds Card B's text. Generalize that one step further and **any widget can reference or feed live state into another widget**—turning a static board into a visual, zero-code personal operating surface.
3. **Visual Hierarchy & Tactile Craft:** Size = importance, color = category, icon/image = instant recognition, and 18 curated dual-mode Light/Dark themes make summoning the canvas feel genuinely delightful.
4. **Multi-Profile Isolation:** Distinct spatial cockpits for every role you play during the day.

**The Big Unlock:**
> Evolve from *"a floating copy-paste snippet board"* into **"a Summonable Spatial HUD & Composable Action Surface for macOS"**—part software Stream Deck, part spatial prompt/workflow IDE, part glanceable personal cockpit, part drop shelf, and part live reference screen.

---

## 2. Ten Composable Widget Archetypes (Beyond Static Text)

Every item on the canvas stays a lightweight, resizable, theme-harmonious card—but cards gain **types** and **composable outputs** that plug directly into the existing `@` reference graph.

### 2.1 Dynamic Fill-In & Conditional Template Cards
Static snippets break the moment one word changes. Upgrade text cards with inline smart tokens:
- **Fill-in fields:** `{{client_name}}`, `{{pr_number}}` — clicking the card opens a crisp 2-second inline mini-popover right on the card (`Tab` between fields → `Return` → copies resolved text & dismisses).
- **Dropdowns & toggles:** `{{select: Tone | Direct, Warm, Executive}}`, `{{toggle: Include Security Checklist}}`.
- **Live system tokens:** `{{clipboard}}`, `{{date:YYYY-MM-DD}}`, `{{date:+3 business days}}`, `{{time}}`, `{{active_app}}`, `{{active_window_title}}`.
- **Composable variables across the DAG:** If `@ReviewRules` declares `{{language}}`, every parent card referencing `@ReviewRules` automatically asks for `language` once and propagates it through the entire graph.

### 2.2 Action & Automation Tiles ("Zero-Hardware Software Stream Deck")
Clicking a card doesn't have to mean "copy text"—it can **trigger actions** while keeping 100% Mac App Store sandbox compatibility:
- **Apple Shortcuts / App Intents Runner:** Trigger any macOS Shortcut directly from a spatial tile (toggle Focus Mode, dim HomeKit studio lights, start Toggl/Timery tracking, create an Apple Reminder/Things task, mute audio, start screen recording, open a preset window layout).
- **Smart URL & Deep-Link Launchers:** Open specific Slack channels, Linear views, Figma files, Obsidian vaults, Notion pages, SSH sessions, `vscode://`, or `mailto:` links—with live `{{clipboard}}` substitution (e.g., highlight a Jira ticket ID, press `⌃Space`, click **Open in Jira**).
- **Composable Macro Stacks ("Action DAGs"):** Compose multi-step workflows using the exact same `@` reference syntax!
  - Example: `@GoLive` references `@MuteSlack` + `@EnableDND` + `@OpenOBS` + `@TurnOnKeyLight` + `@StartTimer60m`. One click runs the entire sequence with live green checkmarks per step.
- **Optional CLI / Dev Command Runner** *(via macOS Shortcuts bridge in App Store build, or direct local helper)*: Run `git status`, restart Docker containers, trigger local test suites, flush DNS, or ping staging endpoints—displaying a live green/red status pill and collapsible stdout preview right on the tile.

### 2.3 Interactive Checklists & "Live Toggle Prompt Builders"
- **Pre-Flight Checklists:** Resizable checklist cards with a 1-click **Reset** button (Deploy Pre-Flight, Podcast Recording Check, QA Smoke Test, Morning Startup, Travel Packing).
- **Killer Differentiator — Composable Conditional Checklists:** Link checklist items to `@Card` clauses! Checking `[x] Security Audit`, `[x] Perf Pass`, and leaving `[ ] Migration Check` unchecked **dynamically rebuilds** your composite `@MasterPrompt` or `@ClientProposal` card in real time. Instead of maintaining 16 variations of the same prompt or email, you maintain **one spatial control board**.

### 2.4 Scratchpad, Quick-Capture & Voice-Inbox Tiles
- **Zero-Friction Brain Dump:** Press `⌃Space`, type a fleeting thought into a live editable **Scratchpad Tile** right on the canvas, press `Esc`—back in your app in 3 seconds without ever launching Notes or Obsidian.
- **Composable Scratchpad:** Reference `@DailyScratchpad` inside `@EndOfDayStandup` to assemble your daily update automatically from notes you jotted throughout the day.
- **Append-to-File / Daily Note Sink:** Optional 1-click "Send to Obsidian / Apple Notes / Markdown file" button that clears the scratchpad and appends timestamped entries.

### 2.5 Drag-and-Drop Spatial Shelf & Asset Kit Tiles
Turn parts of the canvas into a persistent, multi-profile **Yoink + Brand Kit**:
- **Drop Shelf Zone:** Drag screenshots, PDFs, zip files, invoice templates, or code snippets onto a canvas tile while working; summon the HUD over Mail, Slack, Keynote, or Figma and drag them right back out.
- **Design & Brand Asset Tiles:** Spatial tiles holding SVG logos, transparent headshots, signature PNGs, hex/RGB/Tailwind color tokens (1-click copy), and typography scale references—always one hotkey away over any app.

### 2.6 Glanceable Live Telemetry & Personal Cockpit Cards
Desktop widgets are useless when buried behind 12 windows. On a summonable HUD, telemetry appears **only for the 2 seconds you want it**:
- **Next Meeting Countdown + 1-Click Join** *(EventKit — App Store safe)*: Shows `"In 4 min — Architecture Sync"`, a direct **Join Meet / Zoom** button, and links directly to your `@MeetingPrep` notes card sitting beside it.
- **Timers, Pomodoro & Session Clocks:** Click to start/pause a 25-minute focus sprint or client billing timer.
- **Live Converters & Mini-Calculator:** World clock strips for distributed teams (`SF / NYC / London / Tokyo`), live math/currency/unit evaluator whose output can be referenced as `@QuoteTotal` inside email snippets.
- **Developer Pulse Tiles (opt-in):** Localhost port health (`:3000 ● UP`, `:5432 ● UP`), GitHub PR review queue count, CI build status, or Stripe/PostHog/Vercel live KPI number.

### 2.7 On-Device & BYOK AI Transform Cards ("Zero-Tab-Switch AI")
Today, users copy a prompt, switch to Claude/ChatGPT, paste, copy their source text, paste again, wait, and copy back.
- **1-Click "Transform Clipboard" Cards:** Highlight text anywhere → `⌘C` → `⌃Space` → click **Tighten Prose**, **Fix Grammar**, **Translate to Natural Japanese**, **Convert JSON → Swift Struct**, or **Explain Stack Trace**.
- **Privacy-First Execution:**
  - **On-Device Apple Foundation Models (macOS 26+):** 100% local, zero API fees, zero network permissions required!
  - **Optional BYOK / Local Ollama:** Power users can plug in their own Gemini, Claude, OpenAI, or local Ollama endpoint for heavy reasoning.
- **Composable AI Context Packs:** Drop local files/folders onto a Context Tile + combine `@SystemPrompt` + `@CodingRules` + `@Clipboard` → shows a live **token counter badge** (`~2,140 tokens`) before copying or dispatching.
- **Chainable Output Nodes:** An AI Transform Card's latest output is itself referenceable (`@SummaryCard`) by downstream cards (e.g., auto-generating a Slack summary and a Jira comment from one transcript).

### 2.8 "Tear-Off Pinning" & Hold-to-Peek Ghost Mode
Two interaction modes that massively multiply utility with almost zero UI complexity:
- **Hold-to-Peek Mode:** Hold `⌃Space` (or a secondary peek hotkey) to flash the HUD instantly for 0.5 seconds, glance at a cheat sheet or timer, and release to vanish immediately—zero clicks required.
- **Individual Widget Tear-Off Pinning:** Click a subtle pin button on *any single card* (a Pomodoro timer, a talking-points cheat sheet during a Zoom call, a reference screenshot, a color palette, or a live checklist) so **only that one card** floats above your work at adjustable translucency while the rest of the canvas hides!

### 2.9 Spatial Cheat Sheets, Interactive Counters & Randomizers
- **Visual Cheat Sheet Boards:** Keyboard shortcut maps (Vim, Blender, DaVinci Resolve, Ableton, Excel), SQL/Regex syntax cards, Markdown tables, music chord charts, or medical/engineering reference formulas—instantly glanceable via Hold-to-Peek.
- **Stateful Counters, Dice & Drills:** Tally counters, habit trackers, exploding tabletop RPG dice rollers (`2d6+3`, `d20 adv`, Open Legend exploding dice!), and spaced-repetition flashcard tiles (e.g., flip a Japanese Kanji or AWS cert flashcard while waiting for a build to compile!).

### 2.10 Context-Aware Auto-Morphing Boards & Cursor Mini-Decks
- **Auto-Switch Profiles by Context:** Bind any profile to:
  - **Frontmost App** (`Xcode`/`Cursor` → Dev Cockpit; `Figma` → Brand & Token Kit; `Zoom`/`Meet` → Call Controls & Talking Points; `Discord`/`Foundry` → TTRPG GM Screen)
  - **macOS Focus Mode** (`Deep Work`, `Meetings`, `Streaming`, `Personal`)
  - **Display Configuration** (Studio 5K wide layout vs MacBook Air travel layout)
  - **Schedule** (Morning Briefing 8–10 AM → Deep Work → Evening Wrap-up)
- **Spatial Zones / Collapsible Drawers:** Optional subtle labeled background frames on the canvas to visually cluster related widgets and drag entire groups together.
- **Cursor-Anchored Mini-Decks:** Bind a secondary hotkey to summon a compact 4–8 tile radial or micro-grid *right underneath your mouse pointer* for zero-travel micro-actions.

---

## 3. Sync & Multiplayer (Cloud Continuity + Team Collaboration)

Keep single-user cross-device cloud sync cleanly separated from collaborative team workflows as two distinct first-class features:

### 3.1 Sync *(Personal Cloud Sync & Version History)*
Everything you create in Summon stays seamlessly synced across every computer signed into your account:
- **Account-Backed Cloud Sync:** Sign into your Summon account on multiple Macs (e.g., work laptop + studio desktop) to access all your workspaces, widgets/cards, layouts, custom themes, and settings automatically.
- **Granular Sync Toggles (Workspace & Per-Widget):**
  - Toggle **Sync ON** on an entire workspace or individual widget so edits propagate across all your logged-in computers automatically.
  - Toggle **Sync OFF** on any workspace or individual widget to keep changes strictly local to the current machine (ideal for machine-specific terminal working directories, local dev server commands, or private scratchpads).
- **Version History (Notion / Google Docs-Style):**
  - Automatic revision snapshots per widget/card with timestamps, visual diffs, and 1-click restore to any earlier version (plus 30-day Trash recovery for deleted cards and workspaces) so you can iterate aggressively without fear of losing a great prompt or card.
- **Full Specification & Research:** See [Sync Feature Specification Suite](docs/features/sync/README.md) ([Accounts & Auth](docs/features/sync/accounts-and-authentication.md), [Personal Cloud Sync](docs/features/sync/personal-cloud-sync.md), [Version History](docs/features/sync/version-history.md)) and [Auth, Client Architecture & AWS Hosting Research](docs/research/sync-auth-and-aws-hosting.md).

### 3.2 Multiplayer *(Team Sharing, Live Sync Control & Real-Time Presence)*
Turn Summon into a shared spatial operating surface for teams without sacrificing individual control:
- **Share Workspaces or Individual Widgets:** Share an entire team workspace (e.g., Support Playbook, Engineering Incident Deck, Sales Battlecards) *or* share a single reusable widget/card (e.g., `@SecurityReviewPrompt`, `@DeployChecklist`, `@PricingSnippet`) directly with teammates.
- **Live Sync Toggle on Shared Items (Workspace or Widget Level):**
  - **Sync ON (Shared Live Mode):** Anyone with edit access who edits the workspace or widget updates it for everyone on the team automatically.
  - **Sync OFF (Duplicate Local-Only Copy):** Even when a workspace or widget is shared, toggling sync off creates an independent local-only copy on your machine while leaving the shared team version completely intact for teammates (perfect for personal tweaks, local paths, or safe experimentation without merge headaches).
- **Real-Time Co-Editing Presence:**
  - Displays live presence indicators whenever a teammate is viewing or actively editing the exact same card/widget as you (e.g., live collaborator avatar badge, colored focus ring, and `"Alex is editing…"` status pill inside the card and editor) so teammates never blindly overwrite each other's work.
- **Collaborative Version History (Notion / Google Docs-Style):**
  - Full per-widget and per-workspace revision timeline attributing every edit by author and timestamp, with side-by-side diffs and 1-click rollback to any prior version.

---

## 4. High-Value Audiences & Concrete "I Would Pay For This Today" Use Cases

| Target Audience | Killer Spatial Board Setup | What Time/Pain It Saves | Willingness to Pay |
| --- | --- | --- | --- |
| **1. AI Power Users & Prompt Engineers** | Modular prompt legos (`@Persona` + `@Rules` + `@Format`), conditional checklist prompt builders, token counters, 1-click on-device/BYOK clipboard transforms, multi-model profile boards | Eliminates hunting through Notion/notes for prompts; updates 40 prompts by editing 1 rule card | **Very High** (\$29–\$49 one-time or \$6–\$10/mo) |
| **2. Software Engineers & DevOps** | Auto-morphs per IDE/Terminal: PR review prompts, SQL/jq/kubectl/git dynamic fill-in templates, localhost port health pills, incident-response runbook checklists, regex/architecture cheat sheets, PR link launchers | Zero terminal history hunting; faster incident triage; spatial muscle memory beats remembering aliases | **Very High** (\$39–\$59 or team budget) |
| **3. Sales Reps, Founders & Solutions Engineers** | Auto-morphs over Zoom/Mail/CRM: live demo control deck (mute/screen/links), tear-off pinned call talking points, dynamic follow-up email builder (`{{prospect}}`, `{{select: Plan}}`, `{{calendly}}`), objection-handling cards, drag-out pitch decks/case studies | Never freeze on a live demo or hunt for links while screen-sharing; consistent high-converting follow-ups | **Very High** (\$10–\$15/seat/mo B2B!) |
| **4. Customer Support & Success Teams** | Team-synced spatial macro boards organized by issue type (Billing, Bugs, Refunds) with composable `@Policy` clauses, tone dropdowns, escalation links, and instant QA checklist | Updating 1 policy card updates 50 support agents instantaneously; cuts average ticket handle time 30–50% | **Very High (B2B SaaS)** (\$10–\$18/seat/mo) |
| **5. Designers, Video Editors & Audio Producers** | Auto-morphs over Figma, DaVinci Resolve, Final Cut, Logic, Blender: spatial shortcut cheat sheets (Hold-to-Peek!), brand color & SVG drop shelf, export presets via Shortcuts, client feedback response templates, pinned reference moodboard tiles | Stops context switching to Finder/Figma libraries; replaces a \$150–\$250 physical Stream Deck on laptops | **High** (\$29–\$49) |
| **6. Content Creators, Streamers & Podcasters** | Software Stream Deck HUD: OBS scene & audio toggles, live sponsor read teleprompter card (tear-off pinned near webcam!), pre-stream checklist, chat moderation snippets, soundboard/timer tiles | Replaces hardware macro pads when traveling; keeps sponsor copy & talking points right below the camera lens | **High** (\$29–\$49 or \$5/mo) |
| **7. Tabletop RPG Game Masters & Writers** | Digital GM Screen that floats over VTTs/Discord/Obsidian: collapsible rules reference cards, live exploding dice roller, composable NPC/encounter prompt generators, faction/lore cheat sheets, ambient audio/Spotify Shortcuts tiles, initiative/HP scratchpad | Every GM already builds physical tri-fold DM screens—this is the exact digital equivalent, 150 ms away | **High + Passionate Community** (\$25–\$39 + Paid Campaign Packs!) |
| **8. Neurodivergent / ADHD Visual Thinkers** | Calm, low-clutter visual cue board ("Out of sight = out of mind" solved!): Today's Top 3 Tasks, gentle Pomodoro timer, Next Meeting countdown, quick brain-dump scratchpad, calming themes (Kyoto Washi, Everforest, Rosé Pine) | Solves working-memory overload & app-switching spirals without cluttering the screen permanently | **High & Loyal** (Huge word-of-mouth niche!) |
| **9. Writers, Journalists & Academics** | Research citation templates (`{{doi}}`, `{{author}}`), thesis outline tear-off card, editorial style guide cheat sheet, live word/character counter on clipboard, drag-out bibliography/figure shelf, focus timer | Keeps structural guardrails & citations floating over Scrivener/Word/LaTeX without split-screen cramping | **Medium–High** (\$25–\$39) |
| **10. Medical, Legal & Financial Analysts** | 100% local, zero-cloud, App-Sandboxed composable clinical note blocks / legal clause legos / financial compliance disclaimers with mandatory checklist verification and zero data ever leaving the Mac | **Privacy is the killer selling point:** enterprise/HIPAA/legal users *cannot* use cloud snippet tools; local-first sandboxed Mac App Store distribution wins immediately | **Very High** (\$49–\$99 or enterprise licenses) |
| **11. Students & Language Learners** | Hold-to-Peek grammar/conjugation/formula boards, micro-flashcard tile between tasks, LaTeX/Math symbol quick-click tiles, study Pomodoro + syllabus deadline countdown | Instant recall while writing papers or coding; replaces messy sticky notes covering the desktop | **Medium** (Freemium funnel → Pro) |
| **12. Executive Assistants & Operations Managers** | Multi-executive profiles (1 profile per exec!): world clocks, travel/airline/hotel confirmation drop shelf, scheduling response templates with timezone converter, VIP contact quick-actions | Zero-error switching between multiple executives' preferences, links, templates, and timezones | **High** (Company expensed!) |

---

## 5. The Growth & Monetization Engine

### 5.1 Viral Distribution: `.canvaspack` Shareable Boards & Community Gallery
Just like Notion Templates, Raycast Extensions, and Obsidian Vaults created massive organic growth, **spatial boards are hyper-shareable and visually photogenic** (especially with our 18 themes!):
- **1-Click Export/Import (`.canvaspack`):** Bundles cards, DAG references, SF Symbols/images, layout coordinates, and matching theme into a single validated archive (with safe scrubbing of personal data/secrets on export).
- **Creator & Community Ecosystem:**
  - *Free Starter Packs built into onboarding:* "AI Engineer Cockpit", "Meeting & Demo HUD", "Designer Brand Kit", "Tabletop GM Screen", "ADHD Focus Desk".
  - *Community / Marketplace Packs:* Power users, YouTubers, newsletter writers, and TTRPG publishers share (or sell!) curated spatial boards—every shared pack brings new users straight to the Mac App Store.

### 5.2 Monetization Strategy (Sustainable, Anti-Fatigue)
Mac users strongly reward **transparent, fair pricing** and hate unnecessary subscriptions for local-only features:

1. **Basic (Free — Zero Account Required):**
   - Full spatial snippet canvas, live `@` DAG references & backlinks, Master List, up to **3 Workspaces (Profiles)** and **50 cards total** across workspaces, 4 curated themes (Studio, Tokyo Night, Kyoto Washi, Catppuccin), System/Light/Dark mode, 100% local privacy.
   - *Goal:* High Mac App Store conversion, 5-star reviews, effortless word-of-mouth.
2. **Pro (14-Day Free Trial — Subscription or Unlock):**
   - Unlimited Workspaces (Profiles) & unlimited cards + **Context-Aware Auto-Morphing** (per-app, Focus mode, display)
   - All **18+ Themes** + Custom Theme Studio
   - **Dynamic Fill-In Variables** & **Conditional Checklist Prompt Builders**
   - **Composable Widgets:** Action/Shortcuts Tiles, Multi-Step Macro Stacks, Timers, Scratchpads, Drag-and-Drop File Shelf, Meeting Countdown HUD, Dice/Counters
   - **Hold-to-Peek Ghost Mode** + **Individual Card Tear-Off Pinning** + **Cursor Mini-Decks**
   - **Sync:** Personal cloud sync across all computers signed into your account, per-workspace & per-widget sync toggles, Notion/Google Docs-style version history, plus companion iOS/iPadOS viewer
   - **`.canvaspack` Export/Import** + On-Device / BYOK AI Transform Cards
3. **Teams & Enterprise (\$10–\$15 / seat / month — Optional B2B Tier):**
   - **Multiplayer:** Share full workspaces or individual widgets with your team, per-workspace & per-widget live-sync vs local-only toggles, real-time co-editing presence on active cards, and author-attributed Notion/Google Docs-style version history.
   - Role-based read-only vs editor permissions, audit history, and zero-telemetry local-first or SSO/private-cloud sync.
   - *Why teams pay happily:* One manager updates `@Q4PricingDisclaimer` or `@IncidentEscalation` once → every employee's HUD updates live within seconds.

---

## 6. Phased Architectural Roadmap (Built Cleanly on What Already Exists)

Our existing architecture (`Card`, `CanvasStore`, `ReferenceGraph`, `ReferenceResolver`, `CanvasStorePersistence`, `AppTheme`) was deliberately kept modular so expansion does **not** require a rewrite:

### Phase 1 — v1.1 "Power & Delight" *(Zero New Entitlements, Fastest Revenue Jump)*
- **Dynamic Variables (`{{var}}`, `{{select}}`, `{{clipboard}}`, `{{date}}`)** inside `ReferenceResolver` + inline card fill-in popover.
- **Hold-to-Peek Ghost Mode** & **Individual Card Tear-Off Pinning** (adds a lightweight floating `PinnedCardPanel` managed by `OverlayWindowController`).
- **Interactive Checklists & Conditional Reference Clauses** (extends `CardSegment` with `.checklistItem(checked:text:referencedCardId:)`).
- **Live Scratchpad Card** (direct inline editing on the canvas for quick brain dumps).
- **App-Aware Auto-Profile Switching** (reads `NSWorkspace.shared.frontmostApplication?.bundleIdentifier`—already observed by `OverlayWindowController`, zero extra permissions!).
- **`.canvaspack` Import/Export** (reuses `CanvasStoreSnapshot` + `ImageAssetStore` validation).

### Phase 2 — v1.5 "Spatial Action Deck, Sync & Personal Cockpit" *(Broadens Beyond Snippets)*
- **Polymorphic `WidgetKind` on `Card`:** `.snippet`, `.actionShortcut`, `.deepLink`, `.macroStack`, `.fileShelf`, `.timer`, `.checklist`, `.scratchpad`, `.meetingCountdown`, `.counterDice`, `.cheatSheet`.
- **Apple Shortcuts & URL Scheme Action Tiles** (100% App-Sandbox compliant via `shortcuts://` / `NSWorkspace.shared.open` + App Intents exposure so *other* apps and Siri can summon specific profiles or resolve cards!).
- **Spatial Zones / Frames** (named background regions for grouping & moving clusters) + **Cursor-Anchored Mini-Decks**.
- **EventKit Next-Meeting Countdown + 1-Click Join Tile** (opt-in Calendar permission only if user adds a Meeting widget).
- **Sync (Personal Cloud Sync + Version History):** Account-backed cloud sync across multiple computers (with opt-in end-to-end encryption), per-workspace and per-widget sync on/off toggles, Notion/Google Docs-style revision history with 1-click restore, plus **iPad / iPhone Companion Deck** (turn your iPhone or iPad on a desk stand into a touchable wireless Stream Deck mirroring your Mac's active Spatial Board!).

### Phase 3 — v2.0 "Intelligent Spatial OS, Multiplayer & Ecosystem" *(Category Creation)*
- **Multiplayer (Team Sharing & Real-Time Presence):** Share entire workspaces or individual widgets with teammates, toggle live shared sync vs local-only overrides per workspace or widget, show live real-time presence when someone else is editing the same card, and browse author-attributed version history & diffs.
- **On-Device Apple Foundation Models (macOS 26+) + BYOK AI Transform Cards:** 1-click clipboard transforms, token counters, file-context drop cards, and chainable AI node outputs.
- **Live Telemetry & Connector Tiles (Opt-In Network Entitlement or Companion Extension):** Localhost dev port pings, GitHub PR/CI status, Linear/Jira issue cards, webhook triggers.
- **Community Board Gallery** (curated `.canvaspack` showcase inside the app for instant 1-click board installation).

---

## 7. Wild-Card "10x" Moonshots Worth Keeping on the Radar

1. **iPhone / iPad "Companion Touch Surface" (Wireless Spatial Stream Deck):**
   Since your boards already sync via iCloud / local Bonjour peer-to-peer (`MultipeerConnectivity`), prop your iPhone or iPad under your monitor and your exact spatial Mac board renders as a zero-latency tactile touchscreen deck—tapping a tile on your iPad copies/runs the action straight on your Mac! *(Instantly competes with \$150–\$250 Elgato Stream Decks using hardware every Mac user already owns!)*
2. **Spatial "Visual Diff & Version Time-Machine" for Prompt Engineers:**
   Track revisions of your modular prompt DAG locally so you can compare v1 vs v4 of `@ReviewPrompt` and pin which prompt version produced your best outputs.
3. **"Ambient Focus Companion" Mode:**
   Combine our 18 handcrafted themes (like *Kyoto Washi*, *Everforest*, *Synthwave '84*, *Amber Terminal*) with optional subtle spatial audio / Pomodoro / Top-3 focus goals so summoning the HUD feels like stepping into a calm, personal studio rather than a utility dialog.
4. **App Intents / Spotlight / Siri Deep Integration:**
   Expose every Card and Profile to macOS App Intents so users can say *"Resolve my Code Review Prompt"* or pipe any card's live DAG output directly into Apple Shortcuts, Raycast, or terminal automation.

---

## 8. Guardrails: How to Stay Ambitious *Without* Turning Into Bloatware

The biggest risk when expanding a focused Mac utility is losing the **150 ms magic**. Keep these non-negotiable product laws as features grow:

1. **Speed Is Sacred:** Summon-to-interactive must *always* stay `< 150 ms` regardless of how many widget types exist. Heavy telemetry or AI widgets must load lazily and never block frame 1.
2. **Progressive Disclosure:** A new user should see a dead-simple, serene board of cards—never a cockpit covered in knobs. Advanced widget types live cleanly inside the `+ New` menu (*Text Snippet, Action Tile, Checklist, Timer, Drop Shelf, AI Transform...*).
3. **Local-First & Zero-Creep Privacy:** Keep the core app 100% offline, zero-telemetry, and App-Sandboxed. Any capability requiring network, Calendar, or AI keys must be strictly opt-in per widget.
4. **Everything Composes Through One Graph:** Resist building disconnected mini-apps. Every new widget should be able to **reference** or **be referenced by** `@` nodes—that composability is the moat nobody else has.
