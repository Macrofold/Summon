# Feature Spec: Open-Core Tiers, Entitlements & Open-Source Distribution

- **Applies To:** macOS (`Summon Direct` & `Summon` App Store), Windows (`Summon Windows`), Hosted Web Account Portal (`https://account.getsummon.app`), and Public Open-Source Repository (`Macrofold/Summon`)
- **Status:** Canonical Specification *(`$29` one-time Pro + `$3.99/mo` Cloud Sync entitlement split implemented & automated-verified across macOS, Windows, backend, and web portal with runtime paid gates toggled off until live Auth0/Stripe/App Store Connect keys are provisioned — see [MVP Rollout Plan](../../roadmap/mvp.md) & [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Related Specs:** [MVP Rollout Plan](../../roadmap/mvp.md), [Accounts & Authentication](../sync/accounts-and-authentication.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md), [Version History](../sync/version-history.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md), [Onboarding & Starter Boards](../workspace/onboarding-and-starter-boards.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`OSS01`–`OSS05`, `EXP11`) · [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(all `OQ-DIST-*` resolved)*

---

## 1. Purpose & Philosophy

Summon follows a **community-first, transparent Open-Core model**:
1. **100% Public Open-Source Codebase (Apache 2.0):** The full monorepo (`Summon/`, `windows/`, `backend/`, `web/`, and documentation) is licensed under **Apache License 2.0**—giving developers maximum transparency (critical for an app with terminal, clipboard, and browser capabilities), zero contributor CLA paperwork, clean Mac App Store / Setapp compatibility, patent protection, and explicit **Section 6 trademark reservation** protecting the **Summon** name, logo, app icon, and official signed builds.
2. **Genuinely Useful Free Core (`Basic` — `$0`, Zero Account Required):** Anyone can install official Summon builds and use the core floating spatial workbench locally forever with zero mandatory sign-up, zero ads, zero telemetry, and full `.summon.json` export/import.
3. **One-Time Perpetual `Pro` Unlock (`$29`, With Automatic 14-Day Free Trial):** Power local workflows—inline merge-tag placeholders & saved Presets, conditional `@` prompt builders, tear-off pinning, Hold-to-Peek, auto-profile switching, resizable/collapsible Spatial Zones, File Board, Launcher/Macro cards, AI Task & AI Quick Chat cards (powered by Claude Code / Codex subscriptions, API keys, local models, or Apple Intelligence), all 18+ themes + Theme Studio, and unlimited boards/cards—unlock permanently with a **single `$29` one-time purchase** (zero recurring subscription required for local features!).
4. **Optional Cross-Device `Cloud Sync` Add-On (`$3.99/month`):** Users who also want automatic multi-computer **Personal Cloud Sync** + **90-day rolling Cloud Version History & Synced Trash** across macOS and Windows can add Cloud Sync for **`$3.99/month`**.
5. **Never Hold User Data Hostage:** Ending a 14-day Pro trial or cancelling Cloud Sync **never deletes, hides, or breaks** existing user boards, cards, or files—and `.summon.json` export stays free forever.

---

## 2. Canonical Basic vs. Pro vs. Cloud Sync Matrix

| Capability Area | **Summon Basic (`$0` Free — No Account Required)** | **Summon Pro (`$29` One-Time Unlock · 14-Day Free Trial)** | **Cloud Sync Add-On (`$3.99/month` Optional)** |
| --- | --- | --- | --- |
| **Workspaces (Profiles) & Card Limits** | Up to **3 Workspaces (Profiles)** and **50 cards total** across all workspaces | **Unlimited** Workspaces and **Unlimited** cards locally forever | Syncs across devices *(cloud soft cap: `25,000` cards / `2 GB` storage)* |
| **Floating Spatial Canvas & Core UX** | Full `< 150 ms` overlay, global hotkey, freeform drag, 8-edge resize, 16-pt Shift-to-grid, Master List, **`⌘K` / `Ctrl+K` Quick-Jump**, **`⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` Profile Hotkeys**, Auto-Paste (Direct/Windows), non-destructive multi-display clamping | Same + **Hold-to-Peek Ghost Mode (`550 ms`)**, **Individual Card Tear-Off Pinning**, **Context-Aware Auto-Profile Switching**, and **Spatial Zones (Grouping Frames)** | Syncs Zone layouts & canonical app-binding hints across devices |
| **Card Types** | **`Snippet`** (full `@` Snippet-to-Snippet live composition, backlinks, deletion guard, char/word counts), **`Terminal`** (Direct/Windows live PTY & mini-terminal), **`Browser`** (persistent cookies & toolbar), **`Scratchpad`** (rich-Markdown inline editor + Read-Only Cheat Sheet Lock), **`Checklist`** (standalone resettable checklist) *(+ `Reference Image` if enabled post-MVP)* | All Basic card types + **`AI Task`** (1-click or input-driven CLI Agent / worktree / API / local / Apple Intelligence workflows), **`AI Quick Chat`** (resizable floating CLI agent terminal, Direct/Windows), **`File Board`** (cross-Space file, screenshot & brand staging), **`Launcher`** (URLs, deep links, Apple Shortcuts, app/folder openers), and **`Macro`** (multi-step card sequences) *(+ `Focus Timer` & `Reference` Color Swatch Palettes post-MVP)* | Syncs portable card configs & Managed Vault File Board items across devices |
| **Advanced Composition & Prompt Metrics** | Snippet-to-Snippet `@` composition; live word & character counts | **Inline Merge-Tag Placeholders, Saved Presets & Last Used** (`{{var}}`, `{{select}}`, `{{toggle}}`, `{{multiline}}`, `{{clipboard}}`, `{{date}}`, etc.); **Conditional `@` Checklist Clauses**; **Cross-Type `@` Composition** (`@Scratchpad`, `@Terminal` output, `@AITask` chaining); **Live AI Token Counter & Budget Breakdown** | Syncs saved card Presets & `@` graphs across devices |
| **Appearance, Themes & Blur** | System / Light / Dark live mode + **4 curated dual-mode themes** (**`Studio`**, **`Tokyo Night`**, **`Kyoto Washi`**, **`Catppuccin`**) + standard backdrop blur (`Clear Frost` / `None`) & Reading Text Scale | **All 18+ curated dual-mode themes** + full **Theme Studio** (`My Themes` custom save/rename/duplicate/delete, all 7 surface materials, all 6 optical blur styles, custom palette colors, corner radius, typography, custom running glow color) | Syncs custom `My Themes` across devices |
| **Data Portability & Onboarding** | **Full `.summon.json` Export & Import** (Workspace & Single Profile), same-machine macOS App Group unification, **Starter Board Gallery** (preview & install within Basic limits) | Same (with unlimited profiles/cards and full custom theme portability) | Same + web export download on `account.getsummon.app` |
| **Version History & Trash** | Local-only history: last **`30` revisions per card** on disk + local 30-day Trash recovery | Local **`30` revisions per card** + **pinned Named Versions** locally + local 30-day Trash | **`90`-day rolling Cloud Version History**, synced Named Versions, Workspace Activity Log, and synced 30-day Trash |
| **Multi-Device Personal Cloud Sync** | Local-only (zero account required) | Local-only (portable anytime via `.summon.json`) | **Full Automatic Personal Cloud Sync** across unlimited macOS & Windows devices with Workspace & per-Widget Sync ON/OFF toggles |

---

## 3. Non-Destructive Downgrade & Calm Upgrade UX

### 3.1 Strict Non-Destructive Downgrade Contract
Whenever a user's **14-day Pro trial** ends or a **Cloud Sync subscription** lapses (without a `$29` one-time Pro unlock, returning the installation to **Basic**; note that cancelling Cloud Sync never revokes a purchased `$29` one-time Pro unlock):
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
    - If eligible for the 14-day free trial: **`Start 14-Day Free Pro Trial`** (no credit card required for trial start on Direct/Windows; standard StoreKit flow if shipped on Mac App Store).
    - Otherwise: **`Unlock Summon Pro ($29 One-Time)`** (and **`Add Cloud Sync ($3.99/mo)`** when enabling cross-device Cloud Sync).
  - **Strict Mac App Store Compliance (Apple Guidelines 2.4.5, 3.1.1 & 3.1.3(b)):**
    - If a **`Summon` (Mac App Store)** edition is published, upgrade buttons MUST open native **StoreKit 2 In-App Purchase** sheets ONLY (zero external Stripe/checkout links), AND Direct-only unsandboxed features (`Terminal`, `AI Quick Chat`, CLI Agents, Auto-Paste) MUST stay cleanly hidden at compile time (`#if DIRECT_DISTRIBUTION`)—**never** prompting users inside the Mac App Store app to download an outside Direct binary (which Apple App Review rejects).
    - In **`Summon Direct` (macOS)** and **`Summon Windows`**, upgrade buttons open Stripe checkout / billing via `https://account.getsummon.app`.
    - Signing into an account that already unlocked Pro (or Cloud Sync) unlocks that entitlement across devices.

---

## 4. Open-Source Builds vs. Official Signed Builds & Trademark Rules

Because Summon's full monorepo (`Macrofold/Summon`) is open source under **Apache 2.0**:

| Build Type | Source & Signing | Expected User-Facing Behavior |
| --- | --- | --- |
| **Official Macrofold Builds** *(signed/notarized Direct `.dmg`, Homebrew Cask, signed Windows installer, and optional Mac App Store build)* | Signed with Macrofold's Apple Developer / Windows signing certificates and connected to official `getsummon.app` services | Runs the canonical **Basic / Pro (`$29` one-time) / Cloud Sync (`$3.99/mo`)** open-core experience. Official signed builds fund solo maintenance, signing certificates, hosting, and ongoing development. |
| **Self-Compiled Open-Source Developer Builds** *(cloned from GitHub and built locally without official Macrofold signing / billing configuration)* | Built locally by contributors or power users under Apache 2.0 | Builds cleanly out of the box with zero proprietary secrets required (`./scripts/build_direct.sh`, `npm --prefix windows run build`). Local open-core features remain testable/usable by contributors developing or inspecting Summon locally without requiring live StoreKit/Stripe credentials; hosted `getsummon.app` Cloud Sync servers still require an active Cloud Sync subscription. |
| **Third-Party Forks (Apache 2.0)** | Forked under Apache 2.0 | Permitted for code reuse and modification per Apache 2.0, **strictly excluding** Macrofold's trademarks (Apache 2.0 Section 6): forks MUST NOT use the **Summon** name, app icon, official branding, or `com.summon.*` / `getsummon.app` identifiers. |

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (One-Time `$29` Local Pro Unlock Without Any Subscription):** Developer downloads **Summon Direct** on macOS, tries Pro free for 14 days, and pays **`$29` once** to unlock Summon Pro permanently. They get unlimited boards/cards, `Claude Code` & `Codex` `AI Task` worktrees, `AI Quick Chat`, Inline Merge-Tag Placeholders & Presets, Tear-Off Pinning, Hold-to-Peek, and all 18+ themes forever with `$0/month` recurring cost.
- **Example 2 (Cross-Platform Developer Adding `$3.99/mo` Cloud Sync):** The same developer gets a Windows PC and wants automatic live sync + 90-day cloud version history across both machines. They add **`$3.99/month` Cloud Sync** on `account.getsummon.app`—both machines sync workspaces, Presets, and custom themes automatically. If they cancel Cloud Sync months later, their `$29` Pro features and all local data remain unlocked forever!
- **Example 3 (Graceful Trial Expiration):** A user tries the 14-day Pro trial, builds 4 profiles with 62 cards (including 2 File Board cards and 3 AI Task cards), and decides not to unlock Pro yet. On Day 15, **all 4 profiles and 62 cards remain 100% usable locally**—nothing vanishes, nothing turns read-only, and they can export everything via `.summon.json` anytime. Trying to create card #63 calmly explains the 50-card Basic limit.
- **Example 4 (Open-Source Contributor Building Locally):** A contributor clones `github.com/Macrofold/Summon`, runs tests (`verify_app_store_ready.sh` / `npm --prefix windows run test`), fixes a bug in Checklist Cards, and submits a PR under Apache 2.0 with zero CLA paperwork or proprietary dependencies.

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-DIST-01` | Pro & Cloud Sync pricing structure | **Resolved** | **`$29` one-time perpetual unlock** for **Summon Pro** (`pro_unlocked_permanently`) + **`$3.99/month`** optional recurring subscription for cross-device **Personal Cloud Sync** & 90-day Cloud Version History ([Wave 3 Design §7.2](../../projects/workbench-cards-and-wave3-design.md#72-open-core-entitlements--stripe-wiring-exp11--resolves-oq-dist-02-oq-dist-03-oq-dist-04)). |
| `OQ-DIST-02` | Exact behavior of local Pro feature gates in unsigned/self-compiled open-source builds | **Resolved** | Unsigned open-source developer builds unlock local features out of the box (overrideable via `SUMMON_SIMULATE_TIER=basic` for testing); official signed Macrofold builds enforce canonical entitlements once live Stripe checkout is enabled ([Wave 3 Design §7.2](../../projects/workbench-cards-and-wave3-design.md#72-open-core-entitlements--stripe-wiring-exp11--resolves-oq-dist-02-oq-dist-03-oq-dist-04)). |
| `OQ-DIST-03` | Official copyright holder entity string across license, notice, and app packaging metadata | **Resolved** | **`Copyright © 2026 Macrofold`** across `LICENSE`, `NOTICE`, `Info.plist`, and `electron-builder.yml`, reserving **Summon** trademarks under Apache 2.0 Section 6 ([Wave 3 Design §7.2](../../projects/workbench-cards-and-wave3-design.md#72-open-core-entitlements--stripe-wiring-exp11--resolves-oq-dist-02-oq-dist-03-oq-dist-04)). |
| `OQ-DIST-04` | Mac App Store distribution strategy vs. `Summon Direct`-first launch | **Resolved** | Launch **`Summon Direct`** (notarized `.dmg` + Homebrew Cask + Windows NSIS installer) for MVP so 100% of features and single-stack Stripe checkout work immediately, while keeping `./scripts/verify_app_store_ready.sh` passing in CI for optional future Mac App Store publication. |
