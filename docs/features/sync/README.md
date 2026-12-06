# Feature Specification Suite: Sync (Personal Cloud Sync, Accounts & Version History)

- **Status:** Canonical Specification *(core macOS, AWS backend, web portal, and Windows implementation complete; live cloud provisioning & multi-device verification open — see [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md))*
- **Feature Index:** [Feature Specifications Index](../README.md)
- **Feature Pillar:** **Sync** (Single-user multi-computer cloud continuity & time-travel version history; distinct from future **Multiplayer** team collaboration)
- **Target Release:** v1.5 (macOS + Web Portal; Windows integration in Phase W3 — see [PRODUCT_IDEAS.md §3.1 & §6](../../../PRODUCT_IDEAS.md) and [Windows Platform Parity](../platform/windows-platform-parity.md))
- **Applies To:** **Summon** (macOS App Store), **Summon Direct** (macOS Direct), **Summon Windows** (Direct — Phase W3), and the hosted **Web Account Portal** (`https://account.getsummon.app`)

## Maintained records

- Implementation & TODOs: [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md) (`SYN01`–`SYN06`)
- Technical & UI Designs: [Personal Cloud Sync Technical Design](../../projects/personal-cloud-sync-design.md) · [UI & Web Portal Blueprint](../../projects/personal-cloud-sync-ui-design.md)
- Technical Research: [Auth, Client Architecture & AWS Hosting](../../research/sync-auth-and-aws-hosting.md)

---

## 1. Suite Document Map

This feature suite is split into three focused, standalone specification documents so every behavioral surface can be read, reviewed, and tested independently without ambiguity:

| Document | Role & Scope |
| --- | --- |
| [accounts-and-authentication.md](accounts-and-authentication.md) | **Accounts, Sign-Up, Sign-In & Sessions** — Guest (signed-out) mode, Email/Password sign-up & verification, Google Sign-In, Sign in with Apple, account linking & anti-hijacking rules, password reset, multi-device session management, Web Account Portal scope, and permanent account deletion. |
| [personal-cloud-sync.md](personal-cloud-sync.md) | **Personal Cloud Sync & Granular Sync Controls** — Complete data scope matrix (synced vs. per-computer override vs. strictly local), Workspace & per-Widget Sync ON/OFF toggles, `@`-reference behavior across sync boundaries, first sign-in merge & second-computer hydration, offline resilience, non-destructive conflict handling, label image sync, and unified local-storage coordination. |
| [version-history.md](version-history.md) | **Version History & Recovery** — Notion/Google Docs-style revision timelines for individual widgets/cards, automatic coalescing cadence, pinned Named Versions, inline text & `@`-reference diffs, non-destructive restore & duplicate-as-new, Workspace Activity Log & 30-day Trash (Recently Deleted) recovery, and local-only history behavior. |

### Related Documents

| Document | Relationship |
| --- | --- |
| [Sync Auth, Client Architecture & AWS Hosting Research](../../research/sync-auth-and-aws-hosting.md) | External standards research (NIST SP 800-63B, OWASP, RFC 8252, Apple Guidelines 4.8 & 5.1.1(v)), Native vs. Electron vs. Web Portal recommendation, and AWS hosting & cost modeling. |
| [Local Storage & Unification](../storage/local-storage-and-unification.md) & [JSON Import & Export](../storage/json-import-export.md) | Shared 3-tier portable/local data classification and canonical `.summon.json` export schema used by both local export and the Web Account Portal. |
| [Windows Platform Parity](../platform/windows-platform-parity.md) | Cross-OS parity rules for Windows (Phase W3 sync integration, system-browser Apple/Google Sign-In, per-device shell/path overrides). |
| [Unified Local Storage Plan (macOS App Group)](../../projects/unified-storage-app-group-plan.md) | macOS App Group container & single-instance lock shared by signed `Summon` and `Summon Direct`. |
| [Product Vision & Roadmap](../../../PRODUCT_IDEAS.md) | Strategic roadmap separating **Sync** (§3.1) from **Multiplayer** (§3.2). |

---

## 2. Product Vision & Core Principles

A Summon user should be able to install Summon on a brand-new computer, sign into their account, and within seconds summon their exact spatial operating surface—every workspace, card, `@`-reference graph, custom theme, label image, and revision timeline—without sacrificing Summon's defining speed or privacy posture.

Five non-negotiable design principles govern every rule in this suite:

1. **Local-First, Zero Speed Tax:** Summon's `< 150 ms` summon-to-interactive speed and full offline usability remain sacred. Signing in and syncing must **never** block opening the overlay, clicking a card to copy/run, dragging/resizing cards, or switching workspaces. All network synchronization happens quietly in the background.
2. **Account & Cloud Are Strictly Opt-In:** A user who never creates an account uses Summon 100% locally with zero nags, zero locked local features, and zero cloud transmission.
3. **Never Silently Lose User Work:** First-time sign-in merges, offline concurrent edits, sync toggles, account switches, and version restores must **never** silently overwrite or discard authored content. Whenever two states collide, the superseded state is preserved automatically (either as a disambiguated copy or as a labeled Version History snapshot).
4. **Explicit Local vs. Cloud Boundaries:** Users have transparent, granular control at both the **Workspace** and **Widget** level (`Sync ON` vs. `Local Only`), and sensitive machine-bound runtime state (browser login cookies, live terminal sessions, OS permissions) is **never** uploaded to the cloud.
5. **Standard Cloud Encryption & Composable Readiness:** Cloud data is encrypted in transit (modern TLS) and at rest (provider-managed server-side encryption), enabling seamless password recovery, social sign-in, multi-device restore, and a frictionless future upgrade into **Multiplayer** without breaking existing personal workspaces.

---

## 3. Terminology & Generalization Glossary

To keep these specifications timeless and ready for future widget archetypes (see [PRODUCT_IDEAS.md §2](../../../PRODUCT_IDEAS.md)):

| Term in This Suite | Meaning |
| --- | --- |
| **Workspace** *(currently surfaced in UI as "Profile")* | An independent named spatial board containing its own widgets/cards, canvas arrangement, Master List placement, and sync setting. All rules in this spec apply identically whether the UI label reads "Profile" or "Workspace." |
| **Widget / Card** | Any item placed on a Workspace canvas or stored in its Master List—currently `Snippet`, `Terminal`, and `Browser` cards, and generalized to cover any future composable widget archetype (checklists, scratchpads, timers, action tiles, drop shelves, etc.). |
| **Sync ON (Synced)** | The workspace or widget participates in cloud synchronization across all computers signed into the user's account. |
| **Sync OFF (Local Only)** | The workspace or widget stays strictly on the current computer; local edits are never pushed to the cloud and cloud updates are never applied to it. |
| **Revision / Version** | An immutable historical snapshot of a widget/card state captured automatically (via coalesced editing sessions), manually (Named Version), or as a safety checkpoint (pre-restore, pre-delete, conflict backup). |
| **Dual-Build Unified Mac** | A single Mac that has both `Summon` (Mac App Store) and `Summon Direct` installed and signed under the same developer team, sharing one unified local storage container per [Unified Storage Plan](../../projects/unified-storage-app-group-plan.md). |

---

## 4. System-Wide Invariants

Every behavior defined across the three child specifications must uphold these invariants:

1. **Invariant S1 — Verbatim Copy & Reference Integrity:** Cloud syncing and version restores must preserve exact authored character sequences and exact `@`-reference target UUIDs. Unreachable targets (e.g., a local-only card on another computer, or a deleted card) must remain preserved in the referencing card's structure rather than silently stripped.
2. **Invariant S2 — Zero Cross-Account Contamination:** Signing out of Account A and signing into Account B on the same computer must never upload Account A's workspaces into Account B without the user's explicit opt-in confirmation.
3. **Invariant S3 — Privacy of Runtime Secrets:** Browser cookies, site login sessions, web storage, live interactive Terminal output/scrollback, and OS Accessibility/Login-Item states are **never** synced to the cloud or included in cloud Version History.
4. **Invariant S4 — Cross-Edition & Cross-OS Parity:** Every feature in this suite (Email/Password, Google Sign-In, Sign in with Apple, Sync, Granular Sync toggles, Version History, and In-App Account Deletion) works consistently across **Summon** (Mac App Store), **Summon Direct**, and **Summon Windows** (Phase W3)—subject only to each edition's existing capability boundary (e.g., live Terminal execution remains Direct-only on macOS, though Terminal card *configurations* still sync cleanly so you can view/edit them in any edition).
5. **Invariant S5 — Undoable Recovery:** Restoring any historical version automatically captures a pre-restore snapshot of the current state first, so restoring a version can never cause irreversible loss.

---

## 5. Cross-Feature Interaction Matrix

How **Sync & Version History** interacts with existing and planned Summon features:

| Existing / Planned Feature | Interaction With Sync & Version History |
| --- | --- |
| **Snippet Cards & `@` Reference DAG** | Syncs full structured snippet bodies (exact literal text runs and target card reference IDs). Upholds Summon's [Reference-Safe Deletion Guard](../cards/snippet-cards-and-composition.md#52-reference-safe-deletion-guard). If a synced card embeds a `@` reference to a `Local Only` card, the reference stays intact and shows *"Local on [Device Name]"* on other computers; turning Sync ON for the target heals it automatically everywhere. Version History diffs show both text edits and `@`-reference additions/removals. |
| **Terminal Cards** | Syncs title, description, command, appearance, mini-terminal toggle, canonical portable working directory (auto-normalized to `~/` when under the user's home folder), and canonical shell preference. Supports optional **per-computer local directory and shell overrides** so macOS and Windows setups (e.g., `/Users/me/app` + `zsh` vs. `D:\app` + `WSL: Ubuntu`) never overwrite each other. Live shell processes and terminal output never sync. |
| **Browser Cards** | Syncs title, description, saved home URL, last expanded window size, and appearance. Never syncs cookies, signed-in web sessions, open navigation history, or page cache. |
| **Card Icons & Label Images** | Icons sync via Summon's canonical cross-OS icon IDs (SF Symbols on macOS, Lucide on Windows). Label images sync lazily as deduplicated, metadata-stripped PNGs; cards render immediately with a clean placeholder while an image downloads on a new computer. |
| **Custom Themes (`My Themes`) & Appearance** | All saved `My Themes` entries sync across computers automatically. Active appearance settings (active theme, Light/Dark mode, blur, tint, glow) stay per-computer by default with an opt-in **"Sync active appearance across computers"** toggle in Settings → Account. Unknown/newer fields (e.g., Windows Phase W1 reading Phase W2 blur fields) are preserved tolerantly round-trip. |
| **Multi-Monitor & Multi-DPI Spatial Layout** | Canonical logical card frames and Master List frames sync across macOS points and Windows DIPs, while each computer applies non-destructive usable-work-area adaptation locally—so summoning on a 13" laptop never corrupts a 5K desktop layout. |
| **Local Storage & Dual-Build Unification** | On macOS, signed `Summon` and `Summon Direct` share one unified App Group container, one shared system credential store session, and one single-instance lock. On Windows, Summon uses a single unified local data directory (`%LOCALAPPDATA%\Summon\`) and encrypted per-user credential storage. |
| **Future Multiplayer (v2.0)** | Every Sync entity carries stable unique IDs, workspace ownership, sync-state flags, and author/device-attributed revisions, allowing Multiplayer sharing, real-time presence, and team version history to layer directly on top without data migration breakage. |

---

## 6. Decisions & Open Design Items

| ID | Category | Topic | Status | Accepted Decision / Direction |
| --- | --- | --- | --- | --- |
| **SYNC-OQ-01** | Retention | Version History retention windows | **Accepted** | Local-only (`Signed Out` or `Sync OFF`): last `30` revisions per card on disk (`500` with `$29` Pro) + unlimited local named versions. **Cloud Sync** (`$3.99/mo` or `$36/yr`): `90` days rolling cloud history + unlimited pinned Named Versions (`200`/card soft cap). Future Teams: `1` year rolling history. |
| **SYNC-OQ-02** | Quotas | Cloud storage & item caps | **Accepted** | Soft caps per Cloud Sync account: `2 GB` total cloud storage, `25,000` cards, `200` pinned Named Versions per card. **Summon Free** (local tier): `1` workspace and `15` active cards (with 100% of local features unlocked; `$29` one-time **Summon Pro** unlocks unlimited workspaces & cards forever). |
| **SYNC-OQ-03** | Sync Scope | Global Summon Shortcut | **Accepted** | Sync by default per OS family (macOS shortcuts stay separate from Windows shortcuts), with automatic non-destructive local conflict advisory and optional per-computer override. |
| **SYNC-OQ-04** | Auth / UX | Sign-in flow & pending email verification | **Accepted** | Unified hosted Auth0 Universal Login (`auth.getsummon.app`) via native OS auth sheet / system browser for Email/Password, Google, and Sign in with Apple. Allow immediate local use and payment checkout while email verification link is pending; cloud sync data transfer activates once verified. |
| **SYNC-OQ-05** | Auth / Security | Optional TOTP / Passkey 2FA | **Accepted** | Scheduled for v1.6 (v1 ships Email/Password + Google + Sign in with Apple via Auth0 with an MFA-ready identity model). |
| **SYNC-OQ-06** | Billing / Access | Open-Core tiers, `$29` one-time Pro, `$3.99/mo` or `$36/yr` Cloud Sync & lapsed sync | **Accepted** | **Summon Free** (`$0`, no account required, no time-based trial, `1` workspace & `15` active cards with 100% of local card types, AI workflows, Pinning, Placeholders, Spatial Zones, and all 18+ themes unlocked), **Summon Pro** (**`$29` one-time perpetual unlock** for unlimited local workspaces & cards forever), and **Personal Cloud Sync** (**`$3.99/month` or `$36/year` optional subscription** unlocking multi-device Cloud Sync + 90-day Cloud Version History + unlimited workspaces/cards while subscribed — see [Distribution & Billing Suite](../distribution/README.md)). Cancelling Cloud Sync pauses syncing without ever revoking `$29` Pro or locking existing local data; cloud copy remains archived (read-only & exportable) for at least `90` days. |
| **SYNC-OQ-07** | Visual Design | UI design for: (a) Settings → Account, (b) Workspace/Card Sync badges & Sync-OFF dialog, (c) First Sign-In Merge modal, (d) Version History drawer & inline `@`-reference diff, (e) Web Account Portal & Auth0 Universal Login | **Designed** | Specified in [UI & Web Portal Blueprint](../../projects/personal-cloud-sync-ui-design.md) benchmarked against **OpenAI, Anthropic, and Exa** aesthetics—harmonized with native OS conventions and Summon's 18-theme system. |
| **SYNC-OQ-08** | Trash | Recently Deleted retention window | **Accepted** | `30` days before permanent purge, with explicit **Delete Permanently** and **Empty Trash** actions. |
| **SYNC-OQ-09** | Portability | Terminal home-folder path normalization | **Accepted** | Auto-normalize paths under the user's home folder to `~/` on save/sync and expand at runtime, plus optional per-computer local override. |
| **SYNC-OQ-10** | Branding / Ops | Production domain & email sender | **Accepted** | **`getsummon.app`** (`https://getsummon.app`, Web Portal `https://account.getsummon.app`, sender `no-reply@getsummon.app`) with full SPF/DKIM/DMARC authentication. |
