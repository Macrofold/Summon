# Research & Recommendations: Authentication, Client Architecture & AWS Hosting for Summon Sync

- **Status:** Complete (Living reference; update when AWS pricing or Apple Guidelines evolve)
- **Last Researched:** November 2026
- **Related Feature Specs:**
  - [Sync Feature Suite Index](../features/sync/README.md)
  - [Accounts & Authentication Spec](../features/sync/accounts-and-authentication.md)
  - [Personal Cloud Sync Spec](../features/sync/personal-cloud-sync.md)
  - [Version History Spec](../features/sync/version-history.md)
- **Related Project Plan:** [Unified Local Storage Across Mac App Store & Direct Builds](../projects/unified-storage-app-group-plan.md)

---

## 1. Purpose

This document captures external industry standards, Apple platform compliance rules, client-stack trade-offs (Swift vs. Electron vs. Web), and concrete **AWS hosting recommendations** for Summon's **Sync** (personal cloud sync + version history) feature—designed so the same backend foundation extends smoothly into **Multiplayer** (team sharing + real-time presence) without a rewrite.

---

## 2. Authentication Best Practices (Email/Password, Google Sign-In & Sign in with Apple)

### 2.1 Email & Password Authentication (NIST SP 800-63B Rev. 4 & OWASP)

Modern guidance from **NIST SP 800-63B** and the **OWASP Authentication & Password Storage Cheat Sheets** prioritizes password length, breach screening, strong slow hashing, and anti-enumeration over outdated complexity rules:

1. **Password Policy:**
   - Require a **minimum length of 12 characters** (15+ characters encouraged via an unobtrusive strength indicator; support at least **128 characters**).
   - Allow **all printable ASCII and Unicode characters**, including spaces and passphrases.
   - **Do NOT enforce arbitrary composition rules** (e.g., "must include 1 uppercase, 1 digit, 1 symbol")—research shows these reduce real entropy by nudging users toward predictable patterns like `Summer2026!`.
   - **Do NOT force periodic password rotation** unless compromise is detected.
   - **Breached-Password Screening:** Check candidate passwords on sign-up and reset against known compromised password corpuses (e.g., Auth0 Breached Password Detection or Have I Been Pwned k-anonymity range API) and reject known-breached passwords with a clear message.
2. **Password Storage (If Self-Managed):**
   - Hash passwords exclusively with **Argon2id** (OWASP baseline: ≥ 19–64 MiB memory, 2–3 iterations, parallelism 1–4) with per-user cryptographically random salts. With **Auth0**, salted password hashing, brute-force protection, and OAuth/OIDC federation are managed cleanly outside application code while Summon owns its internal `users` table in PostgreSQL.
3. **Account Enumeration Defense:**
   - **Identical responses everywhere:** Login, sign-up, and forgot-password endpoints must return uniform HTTP statuses and generic user-facing copy regardless of whether an email exists.
     - Login failure: *"Incorrect email or password."*
     - Forgot password: *"If an account exists for that email, we've sent a password reset link."*
     - Sign-up with existing email: Show *"Check your email to continue"* and send that address an informational email (*"Someone tried to create a Summon account with this email—if it was you, sign in or reset your password"*).
   - **Constant-time verification:** When a login email is not found, run a dummy password hash so response timing cannot distinguish registered vs. unregistered emails.
4. **Email Verification & Reset Tokens:**
   - Single-use, cryptographically random tokens (≥ 128 bits of entropy), stored hashed in the database, with short expiry (**15–30 minutes** for password resets; **24 hours** for email verification).
   - Password reset **immediately revokes all existing refresh tokens** across all signed-in devices (forcing re-authentication if a compromise occurred).
5. **Rate Limiting & Brute-Force Protection:**
   - Apply progressive backoff / rate limits per IP and per account identifier on login, verification resend, and password reset endpoints. Avoid permanent hard lockouts that enable trivial denial-of-service against known emails.

### 2.2 Google Sign-In on Native Desktop (macOS & Windows — RFC 8252 + PKCE)

Native desktop apps are **OAuth 2.0 public clients** (compiled binaries cannot conceal a static client secret). Per **RFC 8252 (OAuth 2.0 for Native Apps)** and Google's native-app policy:

1. **NEVER Embed Google Sign-In Inside `WKWebView` or `WebView2`:**
   - Google actively blocks OAuth inside embedded webviews (`disallowed_useragent`), and RFC 8252 forbids it because embedded views break system browser SSO and expose credentials to the host process.
2. **Use System Browser Auth + PKCE (RFC 7636):**
   - **macOS:** Launch Google OAuth via native **`ASWebAuthenticationSession`** (shares Safari/system auth context safely while isolating cookies from the app) with a custom callback scheme (e.g., `summon://auth/callback`) or hosted callback via `account.getsummon.app`.
   - **Windows (Phase W3):** Launch Google OAuth in the user's **system default web browser** with an RFC 8252 loopback redirect (`http://127.0.0.1:<ephemeral-port>/callback`) or registered custom URI scheme.
   - Both platforms generate a per-flow cryptographic **PKCE `code_verifier`** (43–128 chars), send `code_challenge = BASE64URL(SHA256(code_verifier))` with `code_challenge_method=S256`, plus random `state` (CSRF protection) and OpenID Connect `nonce` (ID token replay protection).
3. **Minimal Scopes:** Request **only** `openid email profile`. Never request Google Drive, Calendar, or unrelated scopes during sign-in.
4. **Backend Token Exchange & Verification:**
   - Exchange the authorization code via Auth0 / Summon's backend (`api.getsummon.app`) issuing **short-lived access JWTs (15 minutes)** and **rotating single-use refresh tokens (30–90 days)** with automatic reuse detection (replaying a previously rotated refresh token immediately revokes the device session family).

### 2.3 Apple App Store Compliance (Guidelines 3.1.3(b), 4.8 & 5.1.1(v)) & Cross-OS Sign in with Apple

Because Summon distributes on the **Mac App Store** (`Summon`), **macOS Direct** (`Summon Direct`), and **Windows Direct** (`Summon Windows`):

1. **Guideline 4.8 — Sign in with Apple Mandatory Alongside Google Sign-In:**
   - Any Mac App Store app offering a third-party social login (Google) **must also offer Sign in with Apple** with **equal visual prominence** on the sign-in screen.
   - Must support Apple's **Hide My Email** relay addresses (`*@privaterelay.appleid.com` configured with `getsummon.app` SPF/DKIM) without blocking or nagging the user, and must persist the user's name from the very first authorization callback (Apple only transmits `fullName` once).
   - **Platform execution:** Use native `ASAuthorizationAppleIDProvider` (`AuthenticationServices`) on macOS, and **Sign in with Apple OAuth/REST** via the system default web browser on **Windows** (with PKCE/loopback callback) and on the **Web Account Portal** (`account.getsummon.app`)—guaranteeing Mac Apple Sign-In users log straight into Windows with the same account.
2. **Guideline 5.1.1(v) — In-App Account Deletion:**
   - Any App Store app supporting account creation **must** provide a clear, discoverable **Delete Account** flow initiated directly inside the app (**Settings → Account → Delete Account**).
   - Temporary "deactivation" is rejected by App Review—deletion must permanently remove cloud data (workspaces, widgets, assets, revision history) and call **Apple's Sign in with Apple Token Revocation REST API** (and Google's revocation endpoint) server-side.
   - If the user has an active subscription, present clear cancellation instructions / direct subscription-management link before finalizing deletion.
3. **Guideline 3.1.3(b) — Multiplatform Open-Core Billing (`Free` vs. `Pro` vs. `Cloud Sync`):**
   - **Free** (`$0`, no account required, `1` workspace and `15` active cards locally with 100% of local card types, AI workflows, Pinning, Placeholders, Spatial Zones, and all 18+ themes unlocked; zero time-based trial); **Summon Pro** (`$29` one-time permanent unlock for unlimited workspaces and cards); **Summon Cloud Sync** (`$3.99/month` or `$36/year` optional recurring subscription for multi-computer sync and 90-day cloud version history). If a Mac App Store edition is published later, offer native **StoreKit 2 In-App Purchase** inside the Mac App Store binary (zero external web-checkout links) alongside **Stripe** on `getsummon.app`, `account.getsummon.app`, Summon Direct, and Summon Windows, unifying entitlements at the account level in PostgreSQL.

### 2.4 Account Linking Security (Preventing Pre-Hijacking)

Never auto-merge accounts silently on unverified emails:
- **Verified Email Assertion Required:** Only consider linking when the external provider asserts `email_verified = true` (always true for Google `@gmail.com` and Apple, but verify the claim explicitly for Google Workspace domains).
- **Explicit Re-Authentication Before Binding:** If `alex@example.com` already exists with Email/Password and someone attempts to sign in with Google (`alex@example.com`), prompt them to sign in with their existing password (or trigger linking from **Settings → Account → Sign-In Methods** after re-authenticating) rather than silently merging or creating a duplicate account.
- **Last-Method Guard:** Prevent unlinking a sign-in method if it is the sole remaining authentication method on the account.

### 2.5 Native OS Token Storage & Dual-Build Sharing

- **macOS:** Store access/refresh tokens strictly in the **macOS Keychain** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` — never synced via iCloud Keychain to avoid cross-device refresh-token rotation races, and never stored in `UserDefaults` or `store.json`). Add a shared **Keychain Access Group** (`$(AppIdentifierPrefix)com.summon.shared`) to both signed `Summon.entitlements` and `SummonDirect.entitlements` alongside `$(TeamIdentifierPrefix)com.summon.shared` (aligned with [Unified Storage App Group Plan](../projects/unified-storage-app-group-plan.md)) so both signed builds share one session without double-login.
- **Windows (Phase W3):** Store access/refresh tokens strictly in **Windows Credential Manager / DPAPI** (`safeStorage` scoped to the current Windows user, non-roaming)—never in plaintext workspace files.

---

## 3. Client Architecture Recommendation: Native Swift vs. Electron vs. Web Portal

You asked whether **Electron** (or similar) makes sense for portions of Accounts, Sync, and Version History separate from the Swift codebase.

### Recommendation: **Keep Summon 100% Native Swift on macOS + Build a Lightweight Hosted Web Account Portal (Do NOT Bundle Electron Inside Summon)**

| Dimension | Native Swift macOS + Lightweight Web Portal *(Recommended)* | Bundling Electron Inside / Alongside Summon |
| --- | --- | --- |
| **Summon Speed Budget (`< 150 ms`)** | Preserves Summon's instant overlay summon, ~35 MB RAM footprint, native `NSPanel` Space/Stage Manager layering, and native `CABackdropLayer` glass aesthetics. | Electron adds ~150–250 MB binary size and ~200+ MB idle RAM, hurting battery life and summon responsiveness. |
| **Mac App Store Compatibility** | Native `ASWebAuthenticationSession` + `ASAuthorizationAppleIDProvider` + SwiftUI Version History pass App Store Review smoothly. | Embedding a second Chromium runtime alongside `Summon.app` increases sandboxing complexity, notarization overhead, and memory footprint. |
| **Auth & Web Flows** | Google OAuth (`ASWebAuthenticationSession` / system browser), email verification links, password reset forms, billing checkout (Stripe), device revocation, and `.summon.json` data export naturally belong in a **hosted web app** (`account.getsummon.app`)—accessible from any browser even if the computer isn't nearby! | Electron is unnecessary for browser-based flows like email verification links (clicking a link in Mail always opens the user's default web browser anyway). |
| **In-App Version History & Diff UI** | Native UI renders instant revision timelines and inline snippet/reference diffs directly inside the floating Card Editor with zero IPC overhead and full theme consistency (all 18+ themes & custom themes!). | Opening a separate Electron window for Version History would feel visually disjointed from Summon's themes and slow down quick rollbacks. |
| **Future Cross-Platform Option** | Designing a clean, platform-agnostic JSON/HTTP (+ future WebSocket) Sync API (`api.getsummon.app`) serves macOS Swift, Windows Direct (Phase W3), and any future web companion with zero backend rework. | Prematurely bundling Electron into macOS Summon adds immediate memory/sandbox cost with zero cross-platform gain. |

### Clean Boundary Between Native Desktop App & Hosted Web Account Portal

- **Native Desktop Apps (`Summon`, `Summon Direct`, `Summon Windows`):**
  - Sign-In / Sign-Up trigger launching **Auth0 Universal Login (`https://auth.getsummon.app`)** via macOS `ASWebAuthenticationSession` or Windows system browser + loopback PKCE (handling Email/Password, Google, and Sign in with Apple on one unified, OpenAI/Anthropic/Exa-styled screen—avoiding deprecated password-grant APIs and triple-implementing auth forms).
  - Local-first sync engine (stateless HTTP pull/push in v1.5; no WebSockets until Multiplayer), offline mutation queue, conflict surfacing, per-workspace & per-widget Sync ON/OFF controls, and in-app Version History / Diff / Restore UI.
  - In-app **Settings → Account** (signed-in identity, Basic/Pro/trial status, opt-in active-appearance sync toggle, device list, sign out, delete account trigger, StoreKit 2 upgrade on Mac App Store, and deep link to Web Account Portal).
- **Hosted Web Account Portal (`https://account.getsummon.app` — OpenAI / Anthropic / Exa clean design direction):**
  - Email verification landing page (`https://account.getsummon.app/verify`)
  - Password reset flow (`https://account.getsummon.app/reset-password`)
  - Web sign-in & account security dashboard (manage linked providers, view/revoke signed-in devices, manage billing/subscriptions, export `.summon.json` account archive, delete account)
  - *(Future optional phase)* Browser-based read/edit companion and Multiplayer team admin console (invite members, manage seats, audit logs).

---

## 4. AWS Hosting Recommendations (Superseded by Cloudflare + Neon + R2 + Resend)

> **Superseded December 2026:** The AWS RDS + VPC + `fck-nat` + SES hosting proposal below has been **superseded** by the lower-cost, near-zero-maintenance **Cloudflare Workers + Neon Serverless PostgreSQL + Cloudflare R2 + Cloudflare Pages + Resend** stack (`$0/mo` early → `~$5/mo` at scale) documented in [Cloud Hosting & Stripe Tax Strategy](./cloud-hosting-and-stripe-tax-strategy.md) and [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md). Sections 1–3 above and the schema/bridge principles in §4.4 remain active.

Because Macrofold already has an AWS account, we can run Summon Sync on a **lean AWS + Auth0 stack** costing **~\$15–\$25/month** in Alpha (with always-on RDS Postgres for zero cold-start lag), **~\$35–\$90/month** through early launch (~15k MAUs inside Auth0's free tier), and scaling cleanly into **Multiplayer** (real-time WebSockets + team ACLs) without re-architecting.

### 4.1 Selected AWS + Auth0 Architecture

```text
Desktop Clients (macOS & Windows)            Web Account Portal (account.getsummon.app)
   │                                            │
   ├── Auth: Auth0 (auth.getsummon.app) ────────┤  (Email/Password + Google OIDC + Sign in with Apple)
   │                                            │
   ├── API: Amazon API Gateway (HTTP API)       └── CloudFront + S3 (Static Web Portal)
   │         (api.getsummon.app)
   │         └── AWS Lambda (ARM64 / Graviton, TypeScript or Go)
   │               ├── Amazon RDS PostgreSQL (always-on db.t4g.micro → scale up as needed)
   │               │     • users (Summon internal user_id + auth_identities mapping)
   │               │     • entitlements (StoreKit 2 + Stripe), devices, workspaces, cards,
   │               │       sync_cursors, revisions, trash
   │               │     • Future Multiplayer: orgs, team_members, shares, permissions
   │               ├── Amazon S3 (Encrypted with AWS KMS)
   │               │     • Content-addressed label images (<sha256>.png) via presigned URLs
   │               │     • Short-lived .summon.json cloud export downloads
   │               └── Amazon SES (no-reply@getsummon.app — verify, reset, security & deletion emails)
   └── DNS / TLS: Route 53 + AWS Certificate Manager (ACM) on getsummon.app
```

### 4.2 Why Each Service Was Chosen (and Key Pitfalls Avoided)

| Layer | Selected Service | Why This Choice | Alternatives & Caveats |
| --- | --- | --- | --- |
| **Identity / Auth** | **Auth0** *(custom domain `auth.getsummon.app` + custom SES SMTP)* **backed by Summon's own `users` table in RDS Postgres** | **25,000 MAU free tier**, smooth developer experience for Email/Password + Google + Sign in with Apple + explicit account linking + refresh-token rotation + future v1.6 MFA. Keying every database record to Summon's own stable `users.id` (mapping external `auth0_sub` in `auth_identities`) keeps the identity provider cleanly swappable later with zero schema migration. | **Free-tier notes:** Custom domains (`auth.getsummon.app`) require a verified credit card on file (still free), and Auth0's built-in Breached Password Detection is a paid feature (use the free HIBP k-anonymity API via an Auth0 Action/Lambda). Paid tiers climb steeply past 25k MAUs—owning `users.id` in Postgres makes migrating to **Amazon Cognito Lite** (\$0.0055/MAU past 10k) or self-managed Argon2id straightforward if scale economics warrant it later. |
| **API Compute** | **API Gateway (HTTP API) + AWS Lambda (Graviton ARM64)** | Permanent 1M req/mo free tier, zero idle cost, ~20% cheaper on ARM64, auto-scales effortlessly for bursty sync check-ins. **Note:** Do **not** use AWS App Runner—AWS moved App Runner into maintenance mode for new customers; for long-lived WebSocket containers in Multiplayer, use **Amazon ECS Express Mode / Fargate** or **API Gateway WebSocket API**. | **ECS Fargate (always-on container):** ~\$15–\$30/mo baseline even when idle; ideal once real-time Multiplayer presence WebSockets launch. |
| **Primary Database** | **Always-On Amazon RDS PostgreSQL (`db.t4g.micro`)** *(scaling up or to Aurora Serverless v2 at growth)* | Instant sub-50 ms responses on every login and sync (zero 15-second scale-to-zero cold wake) at a flat predictable **~\$13/mo**. Relational ACID transactions cleanly support `@`-reference graphs, sync cursors, card revision timelines, unified StoreKit 2 + Stripe entitlements, and future Multiplayer ACL joins. | **Aurora Serverless v2 (scale-to-zero):** cheaper at zero traffic, but incurs ~15 s cold wake after idle; revisit only when multi-AZ auto-scaling is needed. **DynamoDB:** awkward for revision timelines and Multiplayer ACL joins. |
| **Binary Assets & Exports** | **Amazon S3** (private bucket, **SSE-KMS**) + **Presigned URLs** | Summon's label images are already sanitized, deduplicated SHA-256 PNGs (`<= 1024px`). Clients upload/download directly to S3 via short-lived presigned URLs (keeps Lambda payloads tiny & fast!). Also handles temporary `.summon.json` cloud export downloads, while Postgres TOAST-compressed `JSONB` stores 90-day + pinned revisions directly with zero extra S3 GC complexity. | Storing PNG blobs inside Postgres bloats DB storage and backup size—always keep binaries in S3. |
| **Transactional Email** | **Amazon SES** (DKIM + SPF + DMARC on `getsummon.app`, `no-reply@getsummon.app`) | **\$0.10 per 1,000 emails**, integrates directly as Auth0's custom SMTP sender and via Lambda, rock-solid deliverability once out of SES sandbox. | Postmark / Resend (~0–\$20/mo): nicer templates/analytics if you prefer faster setup over SES sandbox approval. |
| **Billing / Entitlements** | **StoreKit 2 (Mac App Store)** + **Stripe (Web / Direct / Windows)** | Satisfies Apple Guideline 3.1.3(b) globally (15% Small Business fee on App Store purchases; 0% Apple fee on web/Direct/Windows purchases) while unifying both into one `entitlements` table in RDS Postgres. | Optional: RevenueCat can normalize Apple + Stripe webhooks if you prefer not to maintain App Store Server Notification parsing directly. |
| **Web Account Portal** | **Amazon S3 + CloudFront** (or **AWS Amplify Hosting**) | Global CDN, free ACM TLS certificates, pennies per month for static SPA/Next.js portal (`account.getsummon.app`). | Vercel: effortless Next.js deploys if you already use Vercel, pointing to AWS API (`api.getsummon.app`). |
| **Encryption & Secrets** | **AWS KMS** + **AWS Secrets Manager / SSM Parameter Store** | Transparent KMS encryption at rest across RDS, S3, and backups; TLS 1.3 everywhere via ACM. | Default AWS-managed KMS keys cost \$0/mo; customer-managed CMK is \$1/key/mo for audit/rotation control. |
| **Observability** | **CloudWatch Logs (7–14 day retention cap)** + **CloudWatch Alarms** | Prevents silent CloudWatch log storage creep while giving budget alerts and error alarms from day 1. | Set explicit log retention (14 days) on every Lambda log group. |

### 4.3 Estimated Monthly Infrastructure Costs by Growth Stage

| Stage | Monthly Active Users (MAUs) | Estimated Monthly Cost | Main Cost Drivers |
| --- | --- | --- | --- |
| **Alpha / Personal & Dogfooding** | 1 – 100 MAUs | **\$15 – \$25 / mo** | Always-on RDS `db.t4g.micro` (~\$13/mo) + storage/backups; Auth0 (25k free), Lambda (1M free), S3/SES pennies. |
| **Early Launch (Indie)** | ~2,500 – 15,000 MAUs | **\$35 – \$90 / mo** | RDS Postgres (`db.t4g.small` / `medium`) + storage, modest S3/CloudFront egress, CloudWatch logs. Auth0 stays inside its **25,000 MAU free tier**. |
| **Growth** | ~50,000 MAUs | **\$350 – \$550 / mo** *(if migrated to Cognito Lite / self-managed auth)* or **\$1,200+ / mo** *(staying on Auth0 B2C paid)* | Auth provider cost past 25k free tier is the biggest lever (why decoupling via our internal `users` table pays off), plus RDS/Aurora compute, Lambda + API Gateway, S3 assets/revisions. |
| **Multiplayer Scale** | ~200,000+ MAUs | **\$1,500 – \$3,500 / mo** | Add ECS Fargate / API Gateway WebSockets + ElastiCache (Valkey/Redis) for real-time co-editing presence fan-out. |

### 4.4 Clean Bridge From Sync (v1.5) → Multiplayer (v2.0)

Designing the Sync backend with four simple habits prevents any rewrite when Multiplayer arrives:
1. **Workspace-scoped ownership from day 1:** Model every personal workspace as a workspace with `owner_user_id` (and later a `workspace_members` table for shared roles).
2. **Per-entity monotonic sync cursors & field-level metadata:** Sync individual workspaces, cards, custom themes, and settings objects rather than uploading a monolithic `store.json` blob—unlocks both granular Sync ON/OFF toggles and real-time Multiplayer edits.
3. **Author + Device attribution on every revision:** Store `(actor_user_id, actor_device_id, created_at, change_source)` on every version-history snapshot from day 1.
4. **Local persistence evolution (`unified-storage-app-group-plan.md` §9):** Transition local persistence behind `CanvasStorePersistence` from monolithic `store.json` to **SQLite (WAL mode)** inside the shared App Group container when implementing Sync, giving fast per-card dirty flags, offline mutation queues, local revision storage, and multi-process safety.

---

## 5. Sources & References

- RFC 8252 — *OAuth 2.0 for Native Apps* & RFC 7636 — *Proof Key for Code Exchange (PKCE)*
- Apple Developer Documentation — `ASWebAuthenticationSession`, `AuthenticationServices` (Sign in with Apple), App Store Review Guidelines **§3.1.3(b)** (Multiplatform Services), **§4.8** (Login Services) & **§5.1.1(v)** (Account Deletion)
- NIST Special Publication **800-63B (Rev. 4)** — *Digital Identity Guidelines: Authentication and Lifecycle Management*
- OWASP Cheat Sheet Series — *Authentication*, *Password Storage (Argon2id)*, and *Account Linking Security*
- Auth0 Pricing & Universal Login Documentation; AWS Pricing & Service Lifecycle Documentation (RDS PostgreSQL, Lambda Graviton, S3, SES, ECS Express Mode, Cognito Lite)
