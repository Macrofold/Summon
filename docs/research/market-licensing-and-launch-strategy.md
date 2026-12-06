# Research: Market Opportunity, Domain Strategy, Open-Source Licensing & Low-Maintenance GTM

- **Status:** Canonical Strategic & GTM Reference (Informs [`docs/roadmap/mvp.md`](../roadmap/mvp.md) and [`docs/features/distribution/open-core-tiers-and-entitlements.md`](../features/distribution/open-core-tiers-and-entitlements.md))

---

## 1. Audience Economic Opportunity (Ranked for Solo Low-Maintenance Return)

| Rank | Audience | Why Summon Wins | Market Willingness to Pay | Solo Maintenance Load |
| --- | --- | --- | --- | --- |
| **#1 Primary** | **AI Developers & Builders (macOS Direct & Windows)** | Plain snippet managers are commoditized; almost nothing combines `< 150 ms` composable `@` prompts + inline `{{...}}` tags & Presets + 1-click `Claude Code` / `Codex` isolated-worktree tasks + live Terminals + `localhost` Browsers in one floating spatial HUD. | **`$19–$39` one-time** (`$29` chosen for **Summon Pro**; developers strongly prefer one-time unlocks over subscriptions and often expense dev tools). | **Low** — technical users read docs, file reproducible GitHub issues, and contribute PRs when open source. |
| **#2 Secondary** | **Visual Thinkers, Designers, Founders & Knowledge Workers** | Humans recall *where* a card sits on a 2D board faster than recalling its exact command name; 18 dual-mode themes, Theme Studio, Scratchpads, Checklists, Tear-Off Pinning, and File Boards make Summon approachable beyond code. | **`$29` Pro** (or Free `1 workspace / 15 cards` tier with 100% of local features unlocked driving organic word-of-mouth and `.summon.json` board sharing; optional `$3.99/mo` or `$36/yr` Cloud Sync for multi-computer users). | **Low** when local-first. |
| **#3 Post-MVP Passive Channel** | **Setapp Bundle (macOS)** | Curated Mac subscription bundle paying developers monthly revenue share based on active usage with zero ad spend or billing maintenance. | Recurring monthly payout share once `Summon Direct` v1.0 is stable. | **Very low.** |

*Market Revenue Context (2025–2026 Indie Mac/Dev Benchmarks):* Unmarketed utilities typically earn `< $200/mo`, well-positioned niche Mac/dev tools commonly earn **`$1,000–$5,000+/mo`** solo, and breakout open-source/indie utilities (`Maccy`, `BetterDisplay`, `Rectangle Pro`) reach six figures annually with one maintainer.

---

## 2. Open-Source License Analysis & Comparable Commercial Apps

### 2.1 Why **Apache License 2.0** Beats MIT, GPLv3 & Source-Available (BSL/FSL)
1. **Apache 2.0 vs. GPLv3 (The Contributor PR Trap):** Apple's Mac App Store and Setapp terms conflict with GPLv3 unless the publisher holds 100% copyright or forces every contributor to sign a Contributor License Agreement (CLA). Under **Apache 2.0**, community contributors can submit PRs with **zero CLA paperwork** while preserving future Mac App Store, Setapp, and commercial distribution flexibility.
2. **Apache 2.0 vs. MIT:** Equally permissive and developer-trusted, while Apache 2.0 adds **explicit Section 6 trademark reservation** (forkers cannot use the **Summon** name, app icon, or official branding) and **explicit patent grants + defensive patent termination**.
3. **Apache 2.0 vs. Source-Available (BSL / non-commercial):** Non-OSI licenses trigger pushback on Hacker News and `r/macapps` and suppress community contributions, whereas true open source **increases** paid conversion on an app that touches terminals, CLI agents, and the clipboard.

### 2.2 Verified Comparable Open-Source Paid Apps

| App | Category | License | Monetization Model | Takeaway for Summon |
| --- | --- | --- | --- | --- |
| **Maccy** | macOS clipboard manager | MIT | 100% open source on GitHub; paid signed builds (~`$9.99`) | Proves developers and Mac users gladly pay for official signed, auto-updating builds even when full source is free. |
| **Rectangle + Rectangle Pro** | macOS window manager | MIT (core) + Paid Pro | Free open-source core drives massive GitHub/Homebrew adoption; `$10` one-time Pro unlock | Closest structural match to **Summon Basic (`$0`) → Summon Pro (`$29` one-time)**. |
| **Bruno** | Local-first API client | MIT (core) | Free local-first open-source core + paid one-time/Pro & Team editions | Shows local-first + permissive OSS + paid power features scales cleanly without mandatory cloud lock-in. |
| **CotEditor** | Native Swift macOS editor | Apache 2.0 | Switched from GPL to **Apache 2.0** specifically to stay community-maintained and App Store compatible | Direct precedent for native Swift + Apache 2.0. |
| **Espanso / Zed** | Text expander / Code editor | GPLv3 / GPL+Apache | Donations (Espanso) vs. VC-backed hosted AI + CLA (Zed) | Confirms Apache 2.0 + `$29` one-time Pro avoids both donation-only fragility and heavy CLA/SaaS overhead. |

---

## 3. Verified Domain Name Research (`Summon`)

Exact single-word majors (`summon.com`, `summon.app`, `summon.io`, `summon.dev`, `summon.ai`, `summon.sh`, `summon.co`) are registered. RDAP checks identified the strongest available options (verify standard non-premium pricing at Cloudflare Registrar / Porkbun before checkout):

- **Top Primary Domain (`getsummon.app` — Used Across Repo Specs):**
  - Action `.app` variants verified available at scan time: **`getsummon.app`**, `usesummon.app`, `trysummon.app`, `heysummon.app`.
  - Product `.app` variants verified available: `summonhud.app`, `summonmac.app`, `summondeck.app`, `summondesk.app`, `summonboard.app`, `summonos.app`.
- **Top `.com` Companion / Redirect Variants Verified Available:**
  - Brand-first (zero category lock-in): **`meetsummon.com`**, `mysummon.com`, `summonworks.com`.
  - Spatial / UI / HUD `.com` variants: **`summonui.com`**, **`summonhud.com`**, `summonglass.com`, `summonpane.com`, `summonlayer.com`, `summonboard.com`, `summoncanvas.com`, `summonmac.com`, `summonformac.com`.
- **Short Alternative TLDs Worth Checking at Registrar:** `summon.so`, `summon.box`, `summonhud.io`, `usesummon.io`.
- **Recommended ~`$25/yr` Pair:** **`getsummon.app`** (primary site, docs, auth/account subdomains) + **`meetsummon.com`** or **`summonhud.com`** (`301` redirect to `getsummon.app`).

---

## 4. Distribution & Low-Maintenance Launch Playbook

1. **Why `Summon Direct` Ships First (Skipping Mac App Store for MVP):**
   - Apple App Review Guidelines (`2.4.5`, `3.1.1`, `4.2`) prohibit Mac App Store apps from spawning local shells/CLIs (`claude`, `codex`, `git worktree`), using `CGEvent` Auto-Paste, linking to Stripe, or prompting users to download an outside Direct build.
   - Shipping **`Summon Direct`** (`.dmg` + `brew install --cask summon` + Windows installer) first gives 100% of users the full experience, requires only one billing integration (Stripe; or a Merchant of Record if global VAT handling is desired later), keeps ~97% of revenue, and avoids App Review delays—matching **Raycast**, **Warp**, **Cursor**, and **Obsidian**. Keep `./scripts/verify_app_store_ready.sh` green in CI so a stripped-down Mac App Store or Setapp build remains an easy post-MVP option.
2. **One-Setup, Zero-Treadmill Launch Sequence:**
   - **Landing Page (`getsummon.app`):** Put a **15–20 second silent looping video** above the fold showing `⌃Space` → inline merge-tag prompt with Preset switch → 1-click `Claude Code` worktree `AI Task` spinning → `550 ms` Hold-to-Peek over an IDE. Summon's spatial motion sells itself visually.
   - **Shareable `.summon.json` Starter Boards:** Ship the 5 bundled Starter Boards both inside the app and in the GitHub repo so users share custom boards organically on Reddit/X/GitHub.
   - **Focused 4-Channel Launch Week:**
     1. **Hacker News (`Show HN`):** Lead with `< 150 ms` native Swift/Electron engineering, Apache 2.0 source, subscription-free `$29` one-time Pro, and parallel Git worktree agent cards.
     2. **Reddit `r/macapps`:** Highest-converting community for `$19–$39` one-time native Mac utilities.
     3. **Reddit `r/ClaudeAI` & `r/cursor`:** Short workflow clip focused on 1-click worktree tasks, `Needs Input` stall notifications, and floating `AI Quick Chat`.
     4. **Homebrew Cask (`brew install --cask summon`) + 15–20 One-Time Creator DMs** (Mac/AI workflow YouTubers & newsletters with the 15s clip + free Pro unlock), followed by **Setapp** application once v1.0 settles.
