# Feature Specification Suite: Distribution, Open-Core Tiers & Billing

- **Status:** Canonical Specification *(`BIL01`–`BIL05` runtime implementation complete & automated-verified across `backend/`, `web/`, `windows/`, and macOS; Live Stripe catalog configured; live Cloudflare + Neon + Auth0 + NY Tax deployment tracked under `BIL06` in [Cloud Hosting & Billing Launch Plan](../../projects/cloud-hosting-and-billing-launch-plan.md))*
- **Feature Index:** [Master Feature Index](../README.md)
- **Applies To:** **Summon Direct** (macOS), **Summon Windows** (Direct), **Public Marketing Website** (`https://getsummon.app`), **Hosted Web Account Portal** (`https://account.getsummon.app`), **Public Open-Source Repository** (`Macrofold/Summon`), and optional future **Summon** (Mac App Store)

## Maintained records

- Technical Design & Project Plan: [Cloud Hosting & Billing Launch Plan](../../projects/cloud-hosting-and-billing-launch-plan.md)
- Implementation & TODOs: [Personal Cloud Sync & Billing Tracker](../../maintainers/personal-cloud-sync.md) (`SYN04`–`SYN06`, `BIL01`–`BIL06`) · [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP11`, `OSS01`–`OSS05`)
- Supporting Research: [Cloud Hosting & Stripe Tax Strategy](../../research/cloud-hosting-and-stripe-tax-strategy.md) · [Market, Licensing & Launch Strategy](../../research/market-licensing-and-launch-strategy.md)
- Revisitable Policies & Open Questions: [Revisitable Policies](../../maintainers/revisitable-policies.md) (`RP05`–`RP06`) · [Needs Design & Open Decisions](../../maintainers/needs-design.md)

---

## 1. Suite Document Map

This folder defines Summon's complete commercial, entitlement, checkout, and open-source distribution behavior across two standalone, mutually linked specifications:

| Document | Role & Scope |
| --- | --- |
| [open-core-tiers-and-entitlements.md](./open-core-tiers-and-entitlements.md) | **Open-Core Tiers, Capacity Limits, Orthogonal Entitlements & Open-Source Rules** — Complete contract for **Summon Free** (`$0`, `1` Workspace & `15` active Cards, 100% of local features unlocked, zero account required, no countdown trial), **Summon Pro** (`$29` one-time permanent unlock for unlimited workspaces & cards), and **Summon Cloud Sync** (`$3.99/month` or `$36/year` optional multi-computer sync & 90-day cloud history); exact item-counting rules; Starter Board & `.summon.json` import interactions; non-destructive downgrade/lapse/refund guarantees; and Apache 2.0 open-source vs. official Macrofold build boundaries. |
| [billing-checkout-and-portal.md](./billing-checkout-and-portal.md) | **End-to-End Billing, Public Website Checkout Handoff, Sales Tax & Account Portal** — Complete user journeys, inputs, outputs, states, and edge cases across the **Public Marketing Website** (`getsummon.app`), **Desktop Upgrade Prompts** (`Summon Direct` & `Summon Windows`), **Hosted Account Portal** (`account.getsummon.app/billing`), **Hosted Payment Checkout** (USD tax-exclusive pricing, billing address & Tax ID collection, duplicate-purchase prevention), **Isolated Customer Billing Portal** (`$3.99/mo` ↔ `$36/yr` switching, receipts, card updates, cancellation), **7-Day Renewal Grace Period**, **90-Day Cloud Archive**, **Refunds/Disputes**, and **Account Deletion**. |

---

## 2. Core Principles & System-Wide Invariants

1. **Invariant D1 — Experience the Full Product Free (Zero Crippled Local Features, Zero Ticking Clock):**
   Every local capability in Summon—all card types, AI & CLI Agent orchestration, inline merge-tag placeholders & saved Presets, Hold-to-Peek, Tear-Off Pinning, Spatial Zones, all 18+ themes + Theme Studio, local Version History, and `.summon.json` export/import—works at 100% capability in **Summon Free (`$0`)** with zero account required and zero time limit. Free is bounded solely by **capacity (`1` active Workspace and `15` active Cards)** and **local-only storage**.
2. **Invariant D2 — Pay Once for Local Scale; Subscribe Only for Cloud Infrastructure:**
   Removing local workspace and card limits forever is a **single `$29` one-time purchase (`Summon Pro`)** with `$0/month` recurring obligation. Recurring billing (`$3.99/month` or `$36/year` for `Summon Cloud Sync`) exists strictly for optional ongoing cloud sync and 90-day cloud revision storage—and also includes unlimited workspaces and cards for as long as the subscription remains active.
3. **Invariant D3 — Strict Orthogonality & Offline Permanence of `Summon Pro`:**
   Cancelling or lapsing `Summon Cloud Sync` **never** revokes a `$29` `Summon Pro` unlock. Once a device verifies `Summon Pro` for the signed-in account, unlimited local workspaces and cards remain unlocked on that computer permanently—even 100% offline.
4. **Invariant D4 — Never Hold User Data Hostage (Non-Destructive Transitions):**
   Lapsing from `Summon Cloud Sync` (when the user did not separately buy `$29` `Summon Pro`), signing out to Guest mode, or processing a refund **never deletes, hides, locks, or disables** any existing workspace, card, preset, custom theme, or `.summon.json` export. Free capacity limits (`1` workspace / `15` cards) gate **only net-new workspace and card creation** while at or above the cap.
5. **Invariant D5 — Zero Duplicate Charges & Isolated Billing Surface:**
   Every purchase is tied to a verified Summon account prior to payment. Attempting to buy `$29` `Summon Pro` on an account that already owns it—or attempting to start a second `Cloud Sync` subscription when one is already active—is intercepted gracefully before payment, and Summon's self-service billing portal never exposes unrelated Macrofold products.

---

## 3. Cross-Feature Interaction Summary

| Related Feature Suite | How Distribution & Billing Interacts |
| --- | --- |
| [Accounts & Authentication](../sync/accounts-and-authentication.md) | Guest users never need an account for Free (`1` workspace / `15` cards). Creating or signing into an account is required before purchasing `Summon Pro` (`$29`) or `Summon Cloud Sync` (`$3.99/mo` or `$36/yr`), preserving purchase intent (`?checkout=<sku>`) seamlessly across sign-in. |
| [Personal Cloud Sync](../sync/personal-cloud-sync.md) & [Version History](../sync/version-history.md) | Active `Cloud Sync` (`$3.99/mo` or `$36/yr`, including its 7-day payment-retry grace period) enables multi-computer sync, 90-day cloud revisions, synced 30-day Trash, and unlimited workspaces/cards while subscribed. On lapse, sync pauses cleanly and cloud data remains read-only & exportable for at least `90` days. |
| [Onboarding & Starter Boards](../workspace/onboarding-and-starter-boards.md) & [JSON Import & Export](../storage/json-import-export.md) | Bundled Starter Boards (`1` workspace, `8–10` cards) replace an empty default workspace in place so Free users install any Starter Board cleanly with `5–7` card slots remaining. `.summon.json` export is unrestricted across all tiers forever. |
| [All Card Types](../cards/README.md), [Composition](../composition/README.md), [AI Suite](../ai/README.md), [Workspace Flow](../workspace/README.md) & [Themes](../appearance/themes-and-theme-studio.md) | 100% unlocked locally on Free within `1` workspace and `15` active cards; zero per-card-type or per-theme paywall badges. |

---

## 4. Consolidated Decisions & Open Questions

| ID | Topic | Status | Decision / Owner |
| --- | --- | --- | --- |
| `OQ-DIST-01` | Tier structure, Free limits, trial policy & SKU pricing | **Resolved** | **Summon Free** (`$0`, `1` workspace & `15` active cards, all local features unlocked, no 14-day trial); **Summon Pro** (`$29.00` USD one-time permanent unlock for unlimited workspaces & cards); **Summon Cloud Sync** (`$3.99/mo` or `$36.00/yr` USD optional subscription, including unlimited workspaces/cards while active). |
| `OQ-DIST-02` | Open-source self-compiled developer builds vs. official Macrofold signed builds | **Resolved** | Self-compiled unsigned developer builds unlock local capacity out of the box (with `SUMMON_SIMULATE_TIER=free` available to test `1 workspace / 15 card` gates); official signed Macrofold builds enforce canonical entitlements once live billing gates switch on. |
| `OQ-DIST-03` | Official copyright holder & Apache 2.0 trademark reservation | **Resolved** | `Copyright © 2026 Macrofold` across `LICENSE`, `NOTICE`, and packaging metadata; **Summon** name, icon, branding, and `getsummon.app` / `com.summon.*` identifiers reserved under Apache 2.0 Section 6. |
| `OQ-DIST-04` | MVP distribution channel (`Summon Direct` + Windows first vs. Mac App Store) | **Resolved** | Ship **`Summon Direct`** (macOS `.dmg` + Homebrew Cask) and **`Summon Windows`** first for MVP with unified web checkout on `getsummon.app` / `account.getsummon.app`; keep Mac App Store compliance checks green in CI for optional post-MVP StoreKit 2 listing. |
| `OQ-DIST-05` | Public marketing website checkout handoff model | **Resolved** | **Sign-in first with preserved checkout intent**: clicking Buy on `getsummon.app` opens `account.getsummon.app/billing?checkout=<sku>`, completes 1-click Google / Apple / Email authentication if signed out, blocks duplicate purchases, and launches hosted Stripe Checkout (`tax_behavior: exclusive`). |
| `OQ-DIST-06` | Sales tax behavior & jurisdiction rollout | **Resolved** | Tax-**exclusive** USD pricing (`exclusive`) across all prices; Stripe Tax enabled with New York registration first (upon NY Certificate of Authority + NY operating `head_office`), monitoring other US states and EU/UK thresholds via Stripe Tax ([`RP06`](../../maintainers/revisitable-policies.md#rp06--stripe-tax-ny-first--threshold-monitoring-vs-eu-oss--uk-vat--merchant-of-record)). |
