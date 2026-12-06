# Feature Spec: Billing, Public Website Checkout, Sales Tax & Account Portal

- **Parent Suite:** [Distribution, Open-Core Tiers & Billing](./README.md)
- **Applies To:** Public Marketing Website (`https://getsummon.app`), Hosted Web Account Portal (`https://account.getsummon.app`), Native Desktop Apps (`Summon Direct` on macOS, `Summon Windows`, and optional `Summon` Mac App Store), and Hosted Payment & Billing Portal surfaces
- **Status:** Canonical Specification *(Live Stripe products, prices, webhook, and isolated Billing Portal provisioned; `BIL01`–`BIL05` checkout handoff, tax flags, and Cloudflare + Neon backend implemented & automated-verified; live deployment & NY Tax activation tracked under `BIL06` in [Cloud Hosting & Billing Launch Plan](../../projects/cloud-hosting-and-billing-launch-plan.md))*
- **Related Specs:** [Open-Core Tiers & Entitlements](./open-core-tiers-and-entitlements.md), [Accounts & Authentication](../sync/accounts-and-authentication.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md)

## Maintained records

- Technical Design & Project Plan: [Cloud Hosting & Billing Launch Plan](../../projects/cloud-hosting-and-billing-launch-plan.md)
- Implementation & TODOs: [Personal Cloud Sync & Billing Tracker](../../maintainers/personal-cloud-sync.md) (`SYN04`–`SYN06`, `BIL01`–`BIL06`) · [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP11`)
- Supporting Research: [Cloud Hosting & Stripe Tax Strategy](../../research/cloud-hosting-and-stripe-tax-strategy.md)

---

## 1. Overview & Commercial Lineup

Summon offers one free local tier and three paid purchase SKUs billed in USD with **tax-exclusive (`exclusive`) pricing** (applicable local sales tax / VAT added on top at checkout where registered):

| Plan / SKU Identifier | Price (USD, Tax-Exclusive) | Billing Model | What It Unlocks |
| --- | --- | --- | --- |
| **Summon Free** *(no checkout)* | **`$0`** | Free forever (no card, no account, no trial) | `1` Workspace and `15` active Cards with 100% of local features unlocked. |
| **`pro_lifetime`** — **Summon Pro** | **`$29.00` one-time** | Single one-time payment | Permanent, lifetime unlock for **Unlimited Workspaces & Unlimited Local Cards** across macOS and Windows. |
| **`cloud_sync_monthly`** — **Summon Cloud Sync (Monthly)** | **`$3.99 / month`** | Monthly recurring subscription | Automatic multi-computer **Personal Cloud Sync**, **90-day Cloud Version History**, synced 30-day Trash, `2 GB` / `25,000`-card cloud storage, **plus Unlimited Workspaces & Cards while active**. |
| **`cloud_sync_annual`** — **Summon Cloud Sync (Annual)** | **`$36.00 / year`** *(`$3.00/mo` — 25% savings)* | Annual recurring subscription | Identical entitlement to Monthly Cloud Sync, billed once per year at a 25% discount. |

All payment entry points—whether clicked on the **Public Marketing Website** (`getsummon.app`), inside **Summon on macOS or Windows**, or directly inside the **Hosted Web Account Portal** (`account.getsummon.app`)—converge onto **one unified, account-authenticated checkout pipeline** so every purchase is reliably bound to a Summon user account and duplicate purchases are impossible.

---

## 2. Entry Point 1: Public Marketing Website Payment Integration (`https://getsummon.app`)

The public marketing website is designed and hosted as a fast static web property (independent of the signed-in Account Portal SPA) and integrates with billing through **stateless, intent-preserving URLs** requiring zero secret keys or client-side payment SDKs on the marketing page.

### 2.1 Marketing Page Pricing Actions & Outbound Destinations

| Visitor Action on `getsummon.app` | Target Destination | Immediate User Experience |
| --- | --- | --- |
| **Download Free (macOS / Windows)** | Direct signed installer URL (`.dmg` / `.exe`) or Homebrew command (`brew install --cask summon`) | Downloads immediately with **zero** login, email capture, or checkout screen. |
| **Buy Summon Pro — `$29` One-Time** | `https://account.getsummon.app/billing?checkout=pro_lifetime` | Opens the Account Portal with `pro_lifetime` purchase intent queued. |
| **Add Cloud Sync — `$3.99 / month`** | `https://account.getsummon.app/billing?checkout=cloud_sync_monthly` | Opens the Account Portal with `cloud_sync_monthly` purchase intent queued. |
| **Add Cloud Sync — `$36 / year` *(Save 25%)*** | `https://account.getsummon.app/billing?checkout=cloud_sync_annual` | Opens the Account Portal with `cloud_sync_annual` purchase intent queued. |
| **Sign In / Account** *(header/footer link)* | `https://account.getsummon.app` | Opens the Account Portal Overview / Sign-In screen with no auto-checkout triggered. |

### 2.2 Sign-In First & Preserved Checkout Intent Flow

When a visitor arrives at `https://account.getsummon.app/billing?checkout=<sku>` (where `<sku>` is `pro_lifetime`, `cloud_sync_monthly`, or `cloud_sync_annual`):

1. **If Signed Out:**
   - The Account Portal preserves `checkout=<sku>` in its post-login return state and immediately initiates Summon's unified sign-in / sign-up screen (`https://auth.getsummon.app`: **Continue with Google**, **Sign in with Apple**, or **Email & Password**).
   - A concise context header/message makes the step obvious: signing in creates or selects the Summon account that will own the license across computers.
   - **If the user cancels sign-in:** returns cleanly to `account.getsummon.app` (showing a calm *"Sign in to continue to checkout"* card with a 1-click **Continue to Sign In** button and a link back to `getsummon.app`)—never an unhandled error screen.
2. **Email Verification & Immediate Checkout Eligibility:**
   - **Google** and **Sign in with Apple** accounts arrive already verified (`emailVerified = true`).
   - **Brand-New Email & Password Sign-Ups (`emailVerified = false`):** The user **is permitted to complete Checkout immediately** right after creating their account so impulse buyers on `getsummon.app` are never lost to inbox context-switching. Their purchase attaches immediately to their new `userId`! *(Per [Accounts & Authentication §3.1](../sync/accounts-and-authentication.md#31-email--password-sign-up-flow), multi-device Cloud Sync data transmission still waits until they click the verification link in their inbox, with a clear reminder banner on the post-checkout screen.)*
3. **Pre-Checkout Duplicate-Purchase & Conflict Checks (Once Signed In):**
   Before redirecting to hosted payment checkout, the Account Portal and Backend check the user's live entitlements:
   - **Case A — Eligible for `<sku>`:** Automatically requests a new hosted Checkout session for `<sku>` and redirects the browser directly to the hosted payment page (`Redirecting to secure checkout…`, with a visible fallback **`Continue to Checkout →`** button if browser navigation is delayed).
   - **Case B — User Already Owns `$29` `Summon Pro` (`checkout=pro_lifetime` and `proUnlockedPermanently == true`):**
     - **Does NOT open payment checkout or charge the card again.**
     - Displays a clear green confirmation banner: *"Summon Pro is already permanently unlocked on `<email>`."*
     - Presents direct next-step buttons: **`Open Summon`** (deep link `summon://billing/refresh`), **`Download for macOS`**, **`Download for Windows`**, and **`Add Optional Cloud Sync ($3.99/mo or $36/yr)`**.
   - **Case C — User Already Has Active `Cloud Sync` (`checkout=cloud_sync_*` and `hasCloudSync == true`):**
     - **Does NOT create a duplicate parallel subscription.**
     - Displays: *"Personal Cloud Sync is already active on `<email>`."*
     - If billed via Stripe: offers **`Manage Billing / Switch Monthly ↔ Annual`** (opening the Summon Billing Portal where proration is handled cleanly). If billed via Apple App Store: offers **`Manage in Apple Account ↗`**.
   - **Case D — Invalid or Unknown `checkout` Query Value:**
     - Silently ignores the unrecognized query parameter and renders the standard `/billing` page normally without error banners.

---

## 3. Entry Point 2: Native Desktop App Upgrade & Unlock Flow (`Summon Direct` & `Summon Windows`)

### 3.1 Contextual, Zero-Nag Upgrade Triggers
- Summon **never** interrupts `< 150 ms` overlay summoning (`⌃Space` / `Ctrl+Space`), never shows unsolicited popups or countdown banners on the canvas, and never nags Guest users working inside `1` Workspace and `15` Cards.
- The **Upgrade Modal / Sheet** appears **only** when a user explicitly triggers a gated action:
  1. Clicking **`+ New Card`**, **Duplicate Card**, **Save Revision as New Card**, **Restore Card from Trash**, or **Import** when the action would bring active cards above **`15`** on Free.
  2. Clicking **`+ New Workspace / Profile`**, **Duplicate Workspace**, **Restore Workspace from Trash**, or **Import as New Workspace** when the action would bring active workspaces above **`1`** on Free.
  3. Toggling **Cloud Sync ON** or clicking **Subscribe to Cloud Sync** under **Settings → Account** without an active `Cloud Sync` subscription.

### 3.2 Upgrade Sheet Content & Actions (`Summon Direct` & `Summon Windows`)
- **When triggered by the `1` Workspace or `15` Card cap:**
  - Clear, factual headline: *"You've reached the Summon Free limit (15 cards)"* or *"Summon Free includes 1 workspace"*.
  - Concise explanation: *"Every local feature in Summon is free up to 1 workspace and 15 cards. Unlock Unlimited Workspaces & Unlimited Cards forever with a single $29 payment—no subscription required."*
  - **Primary CTA:** **`Unlock Summon Pro — $29 One-Time`** → opens `https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop` in the system default web browser.
  - **Secondary CTA:** **`Or Add Cloud Sync ($3.99/mo · $36/yr)`** *(notes that Cloud Sync also includes unlimited workspaces/cards while subscribed plus multi-computer sync)* → opens `https://account.getsummon.app/billing` in the system browser.
  - **Already Purchased Link:** **`Already purchased? Sign in / Refresh status`** → if Signed Out, launches sign-in (`auth.getsummon.app`); if Signed In, immediately refreshes `/v1/me`!
  - **Dismiss (`Esc` or `Not Now`):** Closes instantly and returns the user to their board untouched.
- **Strict Optional Mac App Store Boundary (If Published Post-MVP):**
  - Inside a sandboxed Mac App Store binary (`Summon`), upgrade sheets must invoke native **StoreKit 2 In-App Purchase** exclusively and **never** render external links or copy directing users to `account.getsummon.app` or Stripe (Apple App Review Guidelines `3.1.1` & `3.1.3(b)`). Signing into an account that unlocked Pro or Cloud Sync on any platform unlocks that entitlement everywhere.

### 3.3 Seamless Return from Browser Checkout to Desktop App
Once a user completes payment in their system browser:
1. **One-Click Deep Link (`Open Summon`):** The post-checkout confirmation banner on `account.getsummon.app/billing?status=success` includes an **`Open Summon`** button invoking `summon://billing/refresh`. When clicked on a machine with Summon installed:
   - If the desktop app is already signed into that account: Summon immediately fetches `/v1/me`, persists the updated entitlement to local SQLite, dismisses any open Free-limit prompt, and displays a non-blocking confirmation toast (*"Summon Pro unlocked — unlimited workspaces & cards enabled"* or *"Cloud Sync active — syncing workspaces now"*).
   - If the desktop app was still in **Guest Mode (Signed Out)** when the user clicked Upgrade: Summon opens **Settings → Account** and prompts 1-click Sign-In so the newly purchased license attaches to the local installation immediately (running the standard non-destructive [First Sign-In Merge Flow](../sync/personal-cloud-sync.md#6-first-sign-in-hydration--account-switching-worked-examples) if Cloud Sync is active).
2. **Automatic Window-Focus Fallback (Zero Deep-Link Click Needed):** Even if the user simply closes the browser tab and switches back to Summon (`⌘Tab` / `Alt+Tab`), Summon refreshes `/v1/me` automatically on app/settings activation whenever signed in and unlocks in `< 1 second`.

---

## 4. Hosted Payment Checkout, Sales Tax & B2B Expensing Behavior

When a Checkout session opens on Stripe Hosted Checkout (`checkout.stripe.com`):

1. **Pricing & Tax Calculation (`exclusive`):**
   - Displays the exact base USD price (`$29.00` one-time, `$3.99/month`, or `$36.00/year`).
   - Collects the buyer's **billing address** (`billing_address_collection: required`) so Stripe Tax always has sufficient location data to assess tax accurately without failing with missing-location errors.
   - In jurisdictions where Macrofold LLC holds an active tax registration (starting with **New York State** once NY Certificate of Authority + origin address are active), applicable sales tax is calculated automatically and **added on top of the subtotal** (`tax_behavior: exclusive`). In unregistered jurisdictions, tax displays as `$0.00`.
2. **Developer Expensing, Business Tax IDs & Promo Codes:**
   - **Tax ID / VAT ID Collection Enabled:** Business buyers can toggle *"I'm purchasing as a business"*, enter their legal company name and Tax ID / VAT / GST number, and have both recorded on their receipt/invoice (and applied for reverse-charge rules where applicable).
   - **Promotion Codes Enabled:** Checkout displays an optional **Add promotion code** field so launch discounts, creator partner codes, student/OSS contributor grants, or `100%`-off review codes created in the Stripe Dashboard work out of the box with zero app updates.
3. **Payment Methods & Receipts:**
   - Supports major credit/debit cards, Apple Pay, Google Pay, and Link.
   - **Receipts & Invoices (Zero Extra Invoicing Surcharge):**
     - **`$29` One-Time `Summon Pro`:** Stripe automatically emails an itemized payment receipt (including company name, Tax ID if entered, and any sales tax breakdown) and exposes a permanent viewable/printable **View Receipt ↗** link inside `account.getsummon.app/billing`—without enabling Stripe's paid post-payment invoicing add-on.
     - **`$3.99/mo` & `$36/yr` `Summon Cloud Sync`:** Generates full downloadable PDF subscription invoices accessible anytime in the **Summon Billing Portal**.
4. **Canceled or Abandoned Checkout:**
   - Clicking the back arrow on Stripe Checkout returns the user to `https://account.getsummon.app/billing?status=canceled`, displaying a calm notice (*"Checkout was canceled. No charges were made."*) and restoring interactive purchase buttons immediately.

---

## 5. Entry Point 3: Hosted Web Account Portal (`https://account.getsummon.app/billing`) & Self-Service Billing Portal

### 5.1 Two-Card Layout on `account.getsummon.app/billing`

The Account Portal Billing page presents Summon's two orthogonal paid offerings as two distinct, unambiguous cards:

1. **Card 1 — `Summon Pro — $29 One-Time`:**
   - **When `proUnlockedPermanently == true`:** Badge **`Unlocked Permanently`** (green); explains that unlimited local workspaces and cards are permanently tied to the account (`$0/mo`); shows **`View Receipt ↗`** (linking directly to the Stripe charge receipt) and **`Download Summon (macOS / Windows)`** + **`Open Summon`** links.
   - **When `proUnlockedPermanently == false` and `hasCloudSync == true`:** Badge **`Included While Cloud Sync Is Active`**; explains that active Cloud Sync already grants unlimited workspaces & cards, while still allowing the user to buy **`Buy Permanent Offline Pro ($29 One-Time)`** if they want lifetime local insurance independent of their subscription!
   - **When `proUnlockedPermanently == false` and `hasCloudSync == false`:** Badge **`Free Tier (1 Workspace · 15 Cards)`**; primary button **`Buy Summon Pro ($29 One-Time)`**.
2. **Card 2 — `Personal Cloud Sync — $3.99/mo or $36/yr (Optional)`:**
   - **When Not Subscribed (`hasCloudSync == false`):** Explains multi-computer sync, `2 GB` asset vault, 90-day Cloud Version History, and synced 30-day Trash (plus 90-day read-only archive countdown if recently lapsed); shows two side-by-side buttons: **`Annual ($36/yr — Save 25%)`** *(Primary)* and **`Monthly ($3.99/mo)`** *(Secondary)*.
   - **When Subscribed via Stripe (`hasCloudSync == true`):** Shows **`Active`** badge (or amber **`Payment Retry — Grace Period`** banner with exact deadline if a renewal failed), current billing interval (`$3.99/month` or `$36/year`), next renewal / period-end date (or *"Cancels on `<date>`"* if `cancel_at_period_end` is set), and primary button **`Manage Billing & Invoices`**.
   - **When Subscribed via Apple App Store:** Shows **`Mac App Store`** badge and **`Manage in Apple Account ↗`** link.

### 5.2 Post-Purchase Confirmation Banner (Handling Both Web-First & Desktop-First Buyers)
When redirected back to `account.getsummon.app/billing?status=success&sku=<sku>`:
- If the backend webhook is still in flight (e.g., browser arrived 200 ms before Stripe's webhook), the portal polls `/v1/me` briefly (up to 5 seconds) until the updated entitlement appears, showing *"Confirming your purchase…"* followed by the confirmed green banner.
- The confirmation banner always includes **both**:
  1. **`Open Summon`** (`summon://billing/refresh`) — for users who already have Summon installed.
  2. **`Download for macOS`** & **`Download for Windows`** — for web-first visitors who bought on `getsummon.app` before installing Summon!

### 5.3 Isolated Summon Self-Service Billing Portal (`billing.stripe.com`)
Clicking **`Manage Billing & Invoices`** opens Macrofold's **dedicated Summon Billing Portal configuration** (strictly isolated from Macrofold's other products):
- **Allowed Actions:**
  - Switch subscription interval between **Monthly (`$3.99/mo`)** and **Annual (`$36.00/yr`)** with automatic proration.
  - Update default payment method (card / Link).
  - Update customer billing name, email, billing address, and business Tax ID / VAT ID.
  - View and download all past Cloud Sync PDF invoices and receipts.
  - Cancel Cloud Sync **at the end of the current billing period** (`at_period_end`, collecting optional cancellation reason; access continues uninterrupted until `currentPeriodEnd`).
- **Strict Product Isolation:** Unrelated Macrofold products (such as `app.macrofold.ai` hosted-agent plans) **never** appear anywhere in Summon's Billing Portal, and clicking *"Return to Macrofold / Summon"* always returns to `https://account.getsummon.app/billing`.

---

## 6. Renewal Failures, Refunds, Chargebacks & Account Deletion

| Lifecycle Event | Required System & User-Facing Behavior |
| --- | --- |
| **Initial Checkout Payment Fails** | User remains on Stripe Checkout with card-issuer error message and can retry another card immediately. **Never** grants a 7-day grace period on a failed initial subscription creation (`billing_reason == subscription_create`). |
| **Delayed / Async Payment Method** | If a payment method completes asynchronously (`payment_status != paid` at redirect), portal shows *"Payment processing — your plan will unlock automatically as soon as payment clears"* and unlocks only upon `checkout.session.async_payment_succeeded` (or ignores on `async_payment_failed`). |
| **Recurring Renewal Fails (`invoice.payment_failed`)** | Transitions `Cloud Sync` into a **7-day Grace Period** (`status = grace_period`): multi-device sync stays active so a brief expired card never disrupts work mid-day, while Settings → Account and `account.getsummon.app/billing` show a clear amber warning with **`Update Payment Method`**. Repeated Stripe retry failures within that cycle **keep the original 7-day deadline** (never extending grace indefinitely). |
| **Subscription Canceled / Unpaid After Grace (`customer.subscription.deleted`)** | `hasCloudSync` becomes `false` (`status = lapsed`); cloud data enters the **90-day read-only Cloud Archive** (`cloudArchiveUntil = periodEnd + 90 days`, downloadable anytime as `.summon.json`). If the user owns `$29` `Summon Pro`, `hasLocalPro` stays `true` forever; otherwise local data stays 100% intact under Free's non-destructive rule. |
| **Full Refund or Chargeback on `$29` `Summon Pro` (`charge.refunded` / `charge.dispute.created`)** | Revokes `proUnlockedPermanently` (`false`) on the account (while leaving any separate active `Cloud Sync` subscription untouched; partial courtesy discounts/refunds `< 100%` do *not* revoke Pro!). Next time the user's signed-in desktop app refreshes `/v1/me`, `hasLocalPro` updates to `false`—still honoring the **Non-Destructive Rule** (existing local workspaces/cards are never deleted!). |
| **Permanent Account Deletion (`DELETE /v1/account`)** | Pre-deletion modal warns clearly if the account holds an active `Cloud Sync` subscription **or** a permanent `$29` `Summon Pro` license (*"Deleting your account permanently cancels any active Cloud Sync subscription, forfeits your account's Summon Pro license, and erases all synced cloud data"*). Upon fresh-auth confirmation (`DELETE`), backend cancels any active Stripe subscription immediately, purges cloud data/S3/R2 assets/Auth0 identity, and transitions the desktop app per the user's local-copy choice ([Accounts & Authentication §7](../sync/accounts-and-authentication.md#7-permanent-account-deletion-apple-guideline-511v)). |

---

## 7. Concrete Worked Examples

- **Example 1 (Web-First Impulse Buyer on `getsummon.app`):** Jordan watches the hero video on `https://getsummon.app` and clicks **`Buy Summon Pro — $29`** before downloading Summon. Browser opens `account.getsummon.app/billing?checkout=pro_lifetime` → Jordan clicks **Continue with Google** (`jordan@dev.io`) → portal verifies Jordan doesn't own Pro yet and redirects straight to Stripe Checkout (`$29.00 + $0.00 tax` in Oregon) → Jordan pays with Apple Pay → lands on `account.getsummon.app/billing?status=success&sku=pro_lifetime`, sees **`Summon Pro — Unlocked Permanently`**, clicks **`Download for macOS`**, installs Summon, and signs in with Google. Unlimited workspaces and cards unlock immediately.
- **Example 2 (Preventing Accidental Double `$29` Purchase):** Six months later, Jordan gets a Windows PC, visits `getsummon.app`, forgets they already bought Pro, and clicks **`Buy Summon Pro — $29`**. After 1-click Google sign-in on `account.getsummon.app`, the portal detects `proUnlockedPermanently == true`, **skips Stripe Checkout completely**, displays *"Summon Pro is already permanently unlocked on `jordan@dev.io`!"*, and gives Jordan a 1-click **`Download for Windows`** button.
- **Example 3 (Switching Monthly `$3.99/mo` → Annual `$36/yr`):** Sam subscribes to `$3.99/mo` Cloud Sync to test multi-Mac sync for a month, loves it, opens `account.getsummon.app/billing` → clicks **`Manage Billing & Invoices`** → switches to **`Annual ($36.00/yr)`** inside Summon's Billing Portal. Stripe prorates the remaining days of the `$3.99` month automatically, fires `customer.subscription.updated` to `api.getsummon.app`, and Sam's renewal date updates to 1 year out without ever displaying Macrofold's unrelated `app.macrofold.ai` plans.
- **Example 4 (New York Buyer With Company Tax ID & Promo Code):** Taylor in Brooklyn (`11211`) clicks **`Unlock Summon Pro — $29`** from Summon's 16th-card sheet, enters a `LAUNCH20` promo code (`-$5.80` → `$23.20` subtotal), checks *"I'm purchasing as a business"* (`Taylor Studio LLC` + EIN), and Stripe Tax adds `8.875%` NYC sales tax (`+$2.06` → `$25.26` total). Taylor clicks **`Open Summon`** on the success screen (`summon://billing/refresh`), immediately creates Card `#16`, and downloads the itemized tax receipt via **`View Receipt ↗`** for bookkeeping.
