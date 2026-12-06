# Research: Low-Maintenance Cloud Hosting, Stripe Economics & Global Tax Strategy

- **Status:** Complete (Canonical hosting & tax research informing [`docs/features/distribution/`](../features/distribution/README.md) and [`docs/projects/cloud-hosting-and-billing-launch-plan.md`](../projects/cloud-hosting-and-billing-launch-plan.md))
- **Last Researched:** December 2026
- **Supersedes Hosting Selection In:** [Sync Auth & AWS Hosting Research §4](./sync-auth-and-aws-hosting.md#4-aws-hosting-recommendations-superseded-by-cloudflare--neon--r2--resend) *(Sections 1–3 of that document remain authoritative for NIST/OWASP auth, RFC 8252 PKCE, and Apple App Store Guidelines)*

---

## 1. Purpose

Summon's cloud surface is deliberately lightweight: `Summon` is a `< 150 ms` local-first desktop app (`summon.sqlite`), so the cloud backend only handles:
1. **Account identity & device sessions** (verifying Auth0 JWTs, linking identities, listing/revoking devices, permanent account deletion).
2. **Billing & entitlements** (creating Stripe Checkout and Billing Portal sessions, verifying signed Stripe webhooks, and serving `/v1/me` entitlement status).
3. **Optional Personal Cloud Sync** (stateless JSON `/v1/sync/push` & `/v1/sync/pull` deltas, short-lived presigned object-storage URLs for PNG/vault assets, 90-day revision snapshots, 30-day Trash, and a once-daily cleanup job).
4. **Static web surfaces** (`https://getsummon.app` public marketing site and `https://account.getsummon.app` web account portal).

Because the API performs zero heavy server-side compute, paying `$16–$25+/month` from Day 0 for an always-on AWS RDS PostgreSQL instance, VPC subnets, and an EC2 NAT instance (`backend/infra/`) adds unnecessary recurring cost and solo-maintainer ops overhead. This document records:
- **Part 1:** The 2026 hosting platform evaluation selecting **Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Cloudflare Pages + Resend** (`$0/mo` early, `~$5/mo` at steady indie scale).
- **Part 2:** Complete Stripe payment-processing math, why `$36/year` Annual Cloud Sync was added alongside `$3.99/month`, New York LLC sales-tax rules, 2025–2026 US state economic-nexus rules, UK/EU B2C VAT trade-offs, `exclusive` vs. `inclusive` tax behavior, and Merchant-of-Record comparisons.
- **Part 3:** Canonical non-secret inventory of Macrofold's live Stripe configuration for Summon.

---

## 2. Cloud Hosting Evaluation (2026)

### 2.1 Candidate Stacks Compared

| Stack | Idle / Early Monthly Cost (`0–500` active sync users) | Steady Indie Scale (`2,500–10,000` users) | Ops & Maintenance Load | Migration Effort From Current `backend/` | Critical Gotchas / Trade-Offs |
| --- | --- | --- | --- | --- | --- |
| **1. Cloudflare Workers + Neon Serverless Postgres + Cloudflare R2 + Pages + Resend *(Selected)*** | **`$0.00 / mo`** *(Workers Free 100k req/day, Neon Free 100 CU-hrs + 1 GB, R2 10 GB + `$0` egress, Pages Free, Resend 3k emails/mo, Auth0 25k MAUs)* | **`~$5 – $19 / mo`** *(Workers Paid `$5/mo` for 10M req + Neon Launch usage `~$2–$12/mo` + R2 pennies)* | **Minimal.** Zero VMs, zero VPC/NAT patching, zero TLS cert renewals, native Cloudflare Cron Triggers for nightly cleanup. | **Very Low (~1 day).** Keeps 95%+ of existing PostgreSQL SQL (`001_initial_schema.sql`, `JSONB`, transactional push/pull) via `@neondatabase/serverless`. | Neon suspends compute after 5 min of zero traffic (`~300–800 ms` wake latency on the first background sync or portal load after idle; **never** affects `< 150 ms` local overlay summon, and scale-to-zero can be toggled off on Neon Launch anytime). Never pauses after 7 days. |
| **2. 100% Cloudflare (Workers + D1 SQLite + R2 + Pages) + Resend** | **`$0.00 / mo`** | **`$5.00 / mo` flat** *(25B D1 row reads + 50M writes + 5 GB included in Workers Paid)* | **Minimal.** Single Cloudflare dashboard for DNS, Pages, API, DB, R2, and Cron. | **Moderate (~2–3 days).** Requires rewriting `backend/` PostgreSQL queries (`JSONB`, `BIGSERIAL`, `ANY(...)` arrays) to SQLite/D1 SQL. | `10 GB` max per D1 database (ample for metadata, though large `card_revisions` JSON payloads eventually benefit from R2 offloading or sharding). |
| **3. Railway (Node.js Container + Always-On Postgres) + Cloudflare R2 + Pages + Resend** | **`~$7 – $12 / mo`** *(Hobby `$5/mo` minimum; always-on Postgres RAM + Node container exceed `$5` credit running 24/7)* | **`~$15 – $35 / mo`** *(scales continuously on provisioned RAM/CPU seconds)* | **Very Low.** `git push` container deploys, zero serverless edge constraints, `0 ms` DB cold start. | **Minimal (~2 hours).** Thin `node:http` server wrapping `createApiRouter(deps)` with existing `pg.Pool`. | Charges per second for allocated RAM even at 0 requests/hour. Still needs Cloudflare R2 + Pages + Resend alongside Railway. |
| **4. Supabase + Cloudflare Pages / Vercel** | **`$25.00 / mo` required for production** *(Free tier pauses after 7 days of inactivity!)* | **`$25 – $45+ / mo`** | **Low.** Managed Postgres, Auth, and Storage in one UI. | **Moderate.** Either pay `$25/mo` just as a managed Postgres host or rewrite Auth0/S3 logic to Supabase Auth/Storage. | **7-day inactivity pause on Free tier** breaks live Stripe webhooks and returning desktop clients unless paying `$25/mo` from Day 1. |
| **5. AWS CDK (`backend/infra/`: Lambda + Always-On RDS `db.t4g.micro` + `fck-nat` EC2 + S3 + CloudFront + SES)** | **`~$16 – $25 / mo`** *(RDS `db.t4g.micro` `~$13/mo` + `t4g.nano` NAT `~$3.10/mo` + EBS + KMS)* | **`~$35 – $90 / mo`** | **High.** Private VPC routing, AL2023 `fck-nat` instance upkeep, RDS CA PEM bundling, AWS SES production sandbox review, IAM/CDK drift. | Already scaffolded, but carries the highest ongoing operational complexity for a solo maintainer. | Over-engineered for a lightweight JSON sync + Stripe webhook service; SES sandbox approval and NAT instance maintenance slow launch. |

### 2.2 Why Cloudflare + Neon + R2 + Pages + Resend Wins for Summon

1. **True `$0/month` Pre-Revenue Floor Without the 7-Day Pause Trap:**
   - Unlike AWS RDS (`~$16–$25/mo` at zero users) or Supabase (pauses the entire database after 7 quiet days unless paying `$25/mo`), Cloudflare Workers, Cloudflare Pages, Cloudflare R2, Neon Free/Launch, Resend Free, and Auth0 Free remain live 24/7/365 at **`$0.00/month`** until real customer usage grows—and still accept Stripe webhooks reliably after quiet stretches (Stripe allows up to `20–30 seconds` for webhook HTTP `200` responses, so a `0.5 s` Neon cold wake passes effortlessly).
2. **Zero Egress Fees on Synced Assets (`Cloudflare R2`):**
   - Summon's `ImageAssetStore` and `File Board` Managed Vault (`≤ 25 MB`/file, `2 GB`/account) upload and download directly via presigned S3-compatible `PUT`/`GET` URLs. AWS S3 charges `$0.09/GB` egress past free tier; **Cloudflare R2 charges `$0.00/GB` egress permanently** while speaking the exact same S3 presigned-URL protocol.
3. **Preserves Existing Battle-Tested PostgreSQL Backend Logic:**
   - `backend/src/` already has `23+` passing unit/integration tests verifying FK-ordered sync push, monotonic `BIGSERIAL` `sync_changes` cursor pulls, `JSONB` field-timestamp conflict resolution, idempotency (`applied_mutations`), and atomic `DELETE /v1/account` cascades. Running Postgres on **Neon** (via `@neondatabase/serverless`) keeps that SQL schema intact while deleting ~500 lines of AWS CDK VPC/NAT/RDS infrastructure code.
4. **Instant Transactional Email Without AWS SES Sandbox Review (`Resend` + `Cloudflare Email Routing`):**
   - **Outbound (`Resend`):** `3,000` emails/month free (`100/day`), verified via 3 DNS records on Cloudflare (`getsummon.app` SPF/DKIM/DMARC) in 2 minutes—sending `no-reply@getsummon.app` account deletion confirmations and serving as Auth0's custom SMTP provider with zero AWS SES review tickets.
   - **Inbound (`Cloudflare Email Routing`):** Free, unlimited forwarding of `support@getsummon.app` and `billing@getsummon.app` directly to `mike@macrofold.ai`.
5. **Single Domain & Edge Network (`getsummon.app` on Cloudflare DNS):**
   - `https://getsummon.app` → Cloudflare Pages (public marketing website, deployed separately per `THM06` / `OQ-VIS-01`).
   - `https://account.getsummon.app` → Cloudflare Pages (`web/` React/Vite Account & Billing Portal SPA).
   - `https://api.getsummon.app` → Cloudflare Worker custom domain (`backend/` HTTP router + daily `04:00 UTC` Cron Trigger for `runNightlyCleanup`).
   - `https://auth.getsummon.app` → Auth0 custom domain CNAME (25,000 MAU free tier).

---

## 3. Stripe Billing Economics, Sales Tax & Global VAT Strategy

*(Practical operational & financial research prepared December 2026; verify specific tax-filing elections with Macrofold LLC's CPA.)*

### 3.1 Finalized Tier & Pricing Economics (Card Processing Math)

Standard US Stripe card processing is **`2.9% + $0.30`** per successful charge (`+ 0.5%` when Stripe Tax calculates tax in a registered jurisdiction; `+ 1.5%` for international cards):

| SKU | Listed Price (USD, Tax-Exclusive) | Stripe Card Fee (`2.9% + $0.30`) | Stripe Tax Fee (`0.5%`, Registered States Only) | Effective Fee % | Net Payout Before Tax Remittance | Annualized Transactions per Buyer |
| --- | --- | --- | --- | --- | --- | --- |
| **Summon Free** | **`$0`** *(1 workspace, 15 cards, all local features, no trial)* | `$0.00` | `$0.00` | `0%` | `$0.00` | `0` |
| **Summon Pro (`pro_lifetime`)** | **`$29.00` one-time** *(unlimited workspaces & cards forever)* | `$1.14` | `$0.15` *(if taxable)* | **`3.9% – 4.4%`** | **`$27.71 – $27.86`** | `1` *(once ever)* |
| **Summon Cloud Sync — Monthly (`cloud_sync_monthly`)** | **`$3.99 / month`** | `$0.42` | `$0.02` *(if taxable)* | **`10.5% – 11.0%`** | **`$3.55 – $3.57 / mo`** *(`$42.60/yr`)* | `12 / year` |
| **Summon Cloud Sync — Annual (`cloud_sync_annual`)** | **`$36.00 / year`** *(`$3.00/mo` — 25% buyer savings)* | `$1.34` | `$0.18` *(if taxable)* | **`3.7% – 4.2%`** | **`$34.48 – $34.66 / yr`** | **`1 / year`** |

**Why Offering `$36/year` Alongside `$3.99/month` Matters:**
1. **Slashes fixed card-network fees by ~3×:** Every monthly `$3.99` renewal pays Visa/Mastercard/Stripe's fixed `$0.30` swipe fee (`$3.60/yr` in fixed fees alone = `10.5%+`). A `$36/yr` annual charge pays `$0.30` **once** per year (`3.7%` total fee).
2. **Cuts state economic-nexus transaction counts by 12×:** One annual subscriber generates `1` transaction/year instead of `12`, protecting Macrofold from prematurely tripping state transaction-count thresholds on tiny dollar volume.
3. **Avoids paid Stripe Invoicing surcharges on `$29` one-time purchases:** Enabling `invoice_creation: { enabled: true }` on Stripe Checkout `mode: 'payment'` incurs an extra `0.4%` post-payment invoicing fee. Instead, Summon relies on Stripe's **free automatic payment receipts** (`receipt_url` on the underlying `Charge` + automatic email receipts) for `$29` one-time purchases, while recurring Cloud Sync subscriptions automatically generate standard Billing Portal invoices at no extra invoicing surcharge.

### 3.2 Tax-Exclusive (`tax_behavior: "exclusive"`) & Stripe Dashboard Tax Settings Reference

In Stripe Dashboard **Settings → Tax → Include tax in prices**:
- **`No` (`exclusive` — Selected for Summon):** Tax is added *on top* of the listed USD price (`$29.00 + $2.57 NYC tax = $31.57`; unregistered states show `$0.00` tax). Macrofold keeps the full `$29.00` / `$3.99` / `$36.00` subtotal before Stripe processing fees. Virtually all USD developer tools (Cursor, Raycast, Linear, OpenAI, Vercel) price tax-exclusive, and itemized tax keeps company-card expensing and B2B reverse charges clean.
- **`Yes` (`inclusive`):** Carves tax *out* of the listed price (`$2.36` carved out of `$29.00` in NYC leaving `$26.64` before fees; under `20%–25%` EU/UK VAT plus Stripe fees on `$3.99/mo`, `inclusive` erodes `~31%` of revenue).
- **`Automatic`:** Uses `exclusive` for `USD`/`CAD` and `inclusive` for other currencies (`EUR`/`GBP`). Even if `USD` stays `exclusive`, Stripe allows setting `inclusive` per foreign currency option later if localized `EUR`/`GBP` prices are ever added.
- **Preset Product Category Fallback:** Summon's two products already carry explicit product tax codes (`txcd_10202000` and `txcd_10103000`), so leaving *Preset product category* unset on `Settings → Tax` has zero effect on Summon (it only acts as a fallback if Stripe Tax is later turned on for older Macrofold products that lack individual tax codes).
- **Where `Origin address / Head office` Lives in Stripe Dashboard:** `Settings → Tax` only displays *Product and prices* until Stripe Tax onboarding is started under **Left Sidebar → Products → More → `Tax`** (`https://dashboard.stripe.com/tax`), which unlocks **Origin / Head office address**, **Threshold monitoring**, and **Registrations**.
- **Why Stripe Displays *"Tax is now your default. You manage tax, fraud, disputes, and customer support"*:** That banner simply confirms standard **Stripe Tax** (where Macrofold LLC remains the legal seller of record) as opposed to **Stripe Managed Payments** (Stripe's `+3.5%` Merchant of Record mode). In practice for a `$29` developer tool:
  - **Fraud:** Handled automatically by built-in **Stripe Radar**.
  - **Billing Support:** Handled self-service by Summon's Billing Portal (card updates, `$3.99/mo` ↔ `$36/yr` switching, invoices, cancellation).
  - **Disputes / Chargebacks:** Kept rare by clear bank statement descriptors (`SUMMON PRO` and `SUMMON CLOUD SYNC`), unlimited-time hands-on evaluation in `Summon Free`, and issuing prompt refunds when requested to avoid Stripe's **`$15` dispute fee**.
  - **Tax Filing:** The one recurring administrative responsibility (`~15–20 min/quarter` in NY initially; see §3.4–§3.5).

### 3.3 New York State Sales Tax (Immediate Physical Nexus)

1. **Physical Nexus From Day 1:** Because **Macrofold LLC** is formed and physically operated in New York, it has immediate physical nexus in New York (New York's `$500,000` **and** `100`-transaction remote-seller threshold applies only to out-of-state businesses).
2. **Taxability in New York:** New York taxes prewritten ("canned") software as tangible personal property regardless of delivery method—both **downloadable desktop software** (`Summon Pro`, `txcd_10202000`) and **remotely accessed SaaS / cloud sync** (`Summon Cloud Sync`, `txcd_10103000`) are taxable to New York buyers at destination-based state + county/MCTD rates (`7%–8.875%`; `8.875%` in NYC).
3. **Mandatory Sequence Before Collecting NY Tax:**
   - **Step 1:** Set Macrofold LLC's **physical New York operating address** (never the Albany registered-agent address, which Stripe explicitly excludes as an origin address) as `head_office` in **Stripe Dashboard → Tax** (internal to tax calculation; customer-facing support details are configured separately in Stripe Business Settings).
   - **Step 2:** Apply for a free **New York Certificate of Authority** via New York Business Express *before* collecting NY sales tax (collecting NY sales tax without an active Certificate of Authority is prohibited under NY law).
   - **Step 3:** Once approved, add **New York** under **Stripe Dashboard → Tax → Registrations** and set `STRIPE_AUTOMATIC_TAX_ENABLED="true"` on the Summon API Worker. *(Until enabled, Stripe Tax charges `$0.00` in tax-calculation fees and collects `$0.00` tax.)*
   - **Step 4:** File quarterly NY sales tax returns (Form ST-100, `~15–20 minutes` per quarter using Stripe Tax's NY county report).

### 3.4 Other 49 US States, Filing Workload & "Zero-Return" Rule (2025–2026)

- **No Collection at Launch Outside NY:** Without physical presence in other states, Macrofold LLC only registers and collects in another US state after crossing that state's **economic nexus** threshold AND only if that state taxes downloadable software or SaaS.
- **2025–2026 Thresholds (200-Transaction Rule Largely Repealed):**
  - Most software-taxing states now use **revenue-only** thresholds: **`$100,000/year`** in a single state (e.g., WA, MA, IL, CO, UT, WI, KY, IA, NC, SD) or **`$500,000/year`** (TX; CA begins taxing SaaS January 1, 2027 at `$500k`). At `$29`, `$100k` in one state requires `~3,450` buyers in that single state in 12 months (`~$500k–$1M+` national revenue).
  - Only a small handful of software-taxing jurisdictions still retain an **"OR 200 transactions"** trigger (notably **DC, Hawaii, and Arkansas**; `17` monthly `$3.99/mo` subscribers × `12` = `204` transactions on `~$814` revenue, whereas `$36/yr` annual plans cut transaction counts by `12×`).
- **Separate State Portals & Mandatory `$0` "Zero Returns":** The US has no federal sales tax return; every registered state has its own Department of Revenue portal, login/2FA, county breakdown, and quarterly/monthly return. Once registered in a state, you must file a return every period **even in quarters with `$0` sales in that state** ("zero return") or face automatic late penalties—so **never** register in a state or add a registration in Stripe until legally required.

| Growth Stage | Jurisdictions Filed | DIY Time Commitment | Auto-Filing / Outsourcing Cost |
| --- | --- | --- | --- |
| **Launch → `~$100k+/yr`** *(NY only)* | **1 return** (NY Form ST-100, `4×/year` via NY web portal + ACH using Stripe Tax's county export) | **`~15–20 min / quarter`** *(`~1.5 hrs/year` total)* | **`$0`** *(only Stripe Tax's `0.5%` on taxable NY sales)* |
| **Multi-State / Global Indie** *(e.g., NY + `4–6` US states + UK HMRC + EU OSS)* | **`6–8` portals** (`4×/year`; note: **EU Non-Union OSS** covers all 27 EU nations in **1** single quarterly return, e.g., via Ireland; UK is 1 separate HMRC return) | **`~3–6 hrs / quarter`** + `~1–2 hrs` per initial state signup | **`0 hrs`** via auto-filers: TaxJar / Numeral / Kintsugi (`~$35–$75` per return) or **Stripe Tax Complete** (`$90/mo` for 4 filings/yr; `$430/mo` for 12/yr) |
| **Merchant of Record Alternative** *(Stripe Managed Payments)* | **0 returns** *(MoR is legal seller and files/remits globally)* | **`0 hrs` forever** | **`+3.5%` of revenue** (`~$350/yr` at `$10k`; `~$3,500/yr` at `$100k`; `~$17,500/yr` at `$500k`) |

### 3.5 International Buyers (EU, UK, Canada, Australia) & Merchant-of-Record Comparison

- **Zero Technical Checkout Block:** Stripe Checkout accepts cards in 195+ countries immediately without foreign tax registrations. Unregistered jurisdictions calculate `$0.00` tax and log toward **Stripe Dashboard → Tax → Thresholds**.
- **Legal vs. Practical Reality for Solo US Indie Developers:** Non-resident B2C digital software/SaaS technically carries a **`€0` / `£0` VAT threshold** in the **EU** and **UK** (whereas Canada `CA$30k` and Australia `AU$75k` grant thresholds). Because foreign VAT registration/filing services cost `$500–$1,500+/yr`, standard indie practice is to launch with home-state (**NY**) registration on Stripe Tax, monitor international volume in Stripe Dashboard, and either register for EU Non-Union OSS + UK HMRC or switch to a Merchant of Record once international B2C sales justify the overhead ([`RP06`](../maintainers/revisitable-policies.md#rp06--stripe-tax-ny-first--threshold-monitoring-vs-eu-oss--uk-vat--merchant-of-record); Neon scale-to-zero tracked as [`RP05`](../maintainers/revisitable-policies.md#rp05--neon-serverless-postgresql-scale-to-zero-vs-always-on-compute--hyperdrive)).
- **Direct Stripe Tax vs. Merchant-of-Record Per-Sale Payout Comparison:**
  - **Stripe + Stripe Tax *(Selected)*:** Keeps **`~$27.71–$27.86`** on `$29` Pro, **`~$34.48–$34.66`** on `$36/yr` Sync, and **`~$3.55–$3.57`** (`~89%`) on `$3.99/mo` Sync.
  - **Stripe Managed Payments (`+3.5%` on top of Stripe):** Costs `~$1.02` extra on `$29` Pro (keeping `~$26.84`), `~$1.26/yr` extra on `$36/yr`, and `~$0.14/mo` extra on `$3.99/mo` to offload global tax filing and chargebacks. *(Shared-account caveat: because `acct_1UCmoZ7SewKYT3PX` also hosts `app.macrofold.ai` subscriptions, verify Managed Payments product/checkout eligibility on the shared account or use a dedicated sub-account before ever enabling it.)*
  - **Paddle / Lemon Squeezy (`5% + $0.50`):** Costs `$1.95` (`6.7%`) on `$29` Pro and **`$0.70` (`17.5%`)** on `$3.99/mo` Sync, and would require replacing Summon's existing Stripe backend integration.

---

## 4. Live Stripe Account Inventory (`Macrofold` — `acct_1UCmoZ7SewKYT3PX`)

The following **Live Mode** resources are provisioned on Macrofold's Stripe account (isolated cleanly from Macrofold's `prod_platform_pro` and `prod_platform_scale` products):

| Resource | Live ID / Lookup Key | Configuration | Secret? |
| --- | --- | --- | --- |
| **Summon Pro (Product)** | `prod_summon_pro` | Active; `tax_code: txcd_10202000` (*Downloadable Software - personal use*); permanent unlimited workspaces & cards unlock | No |
| **Summon Pro (One-Time Price)** | `price_1UiRmc7SewKYT3PX1Bgl15PX` *(lookup: `summon_pro_lifetime`)* | **`$29.00` USD** (`unit_amount: 2900`, `one_time`), `tax_behavior: exclusive` | No *(store in `STRIPE_PRO_LIFETIME_PRICE_ID` env var)* |
| **Summon Cloud Sync (Product)** | `prod_summon_cloud_sync` | Active; `tax_code: txcd_10103000` (*SaaS - personal use*); `statement_descriptor: SUMMON CLOUD SYNC` | No |
| **Cloud Sync Monthly (Price)** | `price_1UiRmh7SewKYT3PX02h04Bxe` *(lookup: `summon_cloud_sync_monthly`)* | **`$3.99` USD / month** (`unit_amount: 399`, `recurring.interval: month`), `tax_behavior: exclusive` | No *(store in `STRIPE_CLOUD_SYNC_MONTHLY_PRICE_ID` env var)* |
| **Cloud Sync Annual (Price)** | `price_1UiSEB7SewKYT3PX7eivFXt8` *(lookup: `summon_cloud_sync_annual`)* | **`$36.00` USD / year** (`unit_amount: 3600`, `recurring.interval: year`), `tax_behavior: exclusive` | No *(store in `STRIPE_CLOUD_SYNC_ANNUAL_PRICE_ID` env var)* |
| **Summon Billing Portal Config** | `bpc_1UiRn47SewKYT3PXOUGWVCOL` | `default_return_url: https://account.getsummon.app/billing`; updates `name`/`email`/`address`/`tax_id`, invoice history, payment method, cancel `at_period_end`; `subscription_update` scoped **solely** to `prod_summon_cloud_sync` (`$3.99/mo` ↔ `$36/yr` with proration) | No *(store in `STRIPE_BILLING_PORTAL_CONFIG_ID` env var)* |
| **Summon Webhook Endpoint** | `we_1UiRmm7SewKYT3PXhRkgKAOn` | `https://api.getsummon.app/v1/billing/webhooks/stripe`; 10 events: `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed`, `customer.subscription.created`, `customer.subscription.updated`, `customer.subscription.deleted`, `invoice.paid`, `invoice.payment_failed`, `charge.refunded`, `charge.dispute.created` | Endpoint ID is non-secret; **Signing Secret (`whsec_...`) and API Secret Key (`sk_live_...`) are STRICTLY SECRET** (`wrangler secret put` only, never in Git or client apps) |

*Sandbox / Test Mode Note:* Mirror identical resources (`prod_summon_pro`, `prod_summon_cloud_sync`, `$29` / `$3.99/mo` / `$36/yr` prices, portal config, and staging webhook URL) in Macrofold's Stripe Sandbox before running end-to-end staging tests.
