# Feature Specification: Accounts, Authentication & Device Sessions

- **Parent Suite:** [Sync Feature Suite](README.md)
- **Status:** Canonical Specification *(core macOS, AWS backend, web portal, and Windows implementation complete; live cloud provisioning & multi-device verification open — see [Personal Cloud Sync Tracker](../../maintainers/personal-cloud-sync.md))*
- **Applies To:** macOS (`Summon` App Store & `Summon Direct`), Windows (`Summon Windows` — Phase W3), Hosted Web Account Portal (`https://account.getsummon.app`)
- **Related Specs:** [Personal Cloud Sync](personal-cloud-sync.md), [Version History](version-history.md), [Windows Platform Parity](../platform/windows-platform-parity.md), [JSON Import & Export](../storage/json-import-export.md)
- **Related Designs & Research:** [Sync Technical Design](../../projects/personal-cloud-sync-design.md) · [UI Blueprint](../../projects/personal-cloud-sync-ui-design.md) · [Auth & AWS Hosting Research](../../research/sync-auth-and-aws-hosting.md)

---

## 1. Overview & Motivation

Summon is local-first by default: users can install Summon and work productively offline without ever creating an account. Creating a **Summon Account** unlocks **Sync** (backing up and syncing workspaces, widgets, label images, custom themes, and version history across multiple computers) and lays the identity foundation for future **Multiplayer** team collaboration.

Authentication must feel native, fast, trustworthy, and effortless across macOS and Windows while meeting strict modern security standards (NIST SP 800-63B, OWASP, RFC 8252) and Mac App Store Review Guidelines (**§3.1.3(b)**, **§4.8**, and **§5.1.1(v)**).

---

## 2. Account States & Lifecycle

Every installation of Summon is always in exactly one of the following account states:

| State | Description | Local Editing? | Cloud Sync? | Visible UI Indicator |
| --- | --- | --- | --- | --- |
| **Signed Out (Guest Mode)** | Default state on fresh install. Zero cloud connection; 100% local (`1` workspace / `15` cards, all local features unlocked). | Full | Off | Settings → Account shows **Sign In / Create Account** card. No nag banners on the canvas. |
| **Signed In — Verification Pending** | User completed Email/Password sign-up (and may have already purchased `$29` Pro or Cloud Sync at checkout) but has not yet confirmed their email address. | Full (including `$29` Pro unlimited unlock if purchased) | Paused until verified | Settings → Account shows *"Verify your email (`alex@example.com`) to activate Sync"* with **I've Verified — Refresh**, **Resend Email**, and **Change Email** actions. |
| **Signed In — Local Only (`Free` / `$29 Pro` / `Sync Lapsed`)** | Authenticated account without an active `Cloud Sync` subscription (either on Free `1 workspace / 15 cards`, owning permanent `$29` `Summon Pro`, or after `Cloud Sync` lapsed). | Full (unlimited if `$29` Pro owned; otherwise existing local data stays 100% usable and Free caps gate only *new* cards past `15` / workspaces past `1`) | Off / Paused | Settings → Account shows account identity, current local tier (`Free` or `Summon Pro`), **Subscribe to Cloud Sync (`$3.99/mo` · `$36/yr`)** action, and read-only `.summon.json` export of any archived cloud data for at least `90` days after lapse. |
| **Signed In — Sync Active (`Cloud Sync` Subscribed)** | Authenticated, verified account with active `Cloud Sync` subscription (`$3.99/mo` or `$36/yr`, including 7-day payment-retry grace period). Sync operates according to workspace/widget settings. | Full (unlimited workspaces & cards included while active) | Active | Settings → Account displays user name/email, avatar/initial, plan status, linked sign-in methods, sync summary, and Signed-In Devices list. |
| **Session Expired / Revoked** | Refresh session expired, password was reset elsewhere, or this computer was remotely signed out from another device or the Web Account Portal. | Full (local data & verified `$29` Pro cache stay intact!) | Paused | Subtle non-blocking banner in Settings → Account and top-HUD `•••` menu: *"Sign in again to resume Sync."* |

---

## 3. Supported Sign-Up & Sign-In Methods

Summon uses a **single unified hosted sign-in flow** (`https://auth.getsummon.app`, styled cleanly to match the OpenAI / Anthropic / Exa visual direction) opened outside any embedded webview—via macOS's native system web authentication sheet or Windows's system default web browser—presenting **three primary authentication methods**:

1. **Email & Password**
2. **Continue with Google**
3. **Sign in with Apple** *(displayed with visual prominence equal to Google Sign-In across macOS, Windows, and the Web Account Portal for Apple Guideline 4.8 compliance and seamless cross-OS parity)*

Summon has **no expiring 14-day countdown trial**: users try 100% of local features freely forever inside `1` Workspace and `15` Cards without an account, and sign in whenever they are ready to purchase `$29` `Summon Pro` or subscribe to `Cloud Sync` (`$3.99/mo` or `$36/yr`).

### 3.1 Email & Password Sign-Up Flow

#### Inputs
- **Email Address** (trimmed, case-insensitive canonical comparison; validated for standard email syntax).
- **Password** (masked by default with a show/hide visibility toggle).
- **Display Name** *(optional on sign-up; defaults to email local-part if blank, editable anytime in Account Settings)*.

#### Password Rules (NIST SP 800-63B Aligned)
- **Minimum length:** `12` characters.
- **Maximum length:** `128` characters.
- **Allowed characters:** All printable ASCII and Unicode characters, including spaces and passphrases (e.g., `correct horse battery staple` is accepted and encouraged).
- **No arbitrary complexity nags:** Summon must **not** reject passwords solely for lacking uppercase letters, numbers, or special punctuation.
- **Breached-password check:** On sign-up and password reset, reject passwords appearing in known public breach corpuses with a clear, actionable message: *"This password has appeared in a known data breach. Please choose a different passphrase."*
- **Live feedback:** A calm inline strength indicator updates as the user types (showing length met + passphrase quality without nagging).

#### Verification Flow
1. Submitting valid sign-up inputs on the hosted sign-in page creates a pending account, returns cleanly to Summon, and immediately sends a verification email containing a clickable verification link (`https://account.getsummon.app/verify`).
2. Verification links expire after **24 hours** (with a rate-limited **Resend Email** button in Settings → Account, cooldown `60 seconds`).
3. While verification is pending, the user may dismiss Settings, use Summon locally with zero disruption, and even complete a `$29` `Summon Pro` or `Cloud Sync` purchase on `account.getsummon.app`; multi-device cloud sync data transmission activates automatically the instant the email is verified.

#### Anti-Enumeration Behavior on Sign-Up
- If a user attempts to sign up with an email address that **already** belongs to an existing account:
  - The on-screen response must be **indistinguishable** from a fresh sign-up: *"Check your email to continue."*
  - Instead of creating a duplicate account, Summon emails that address: *"Someone tried to create a Summon account using this email. You already have an account—sign in normally or reset your password if you forgot it."*
  - *Exception for already-signed-in account linking:* Explicit provider linking happens inside an authenticated session, not on the unauthenticated sign-up form.

### 3.2 Email & Password Sign-In Flow

- **Inputs:** Email + Password.
- **Success:** Establishes an authenticated device session, registers this computer in **Signed-In Devices**, and triggers the [First Sign-In Sync & Merge Flow](personal-cloud-sync.md#6-first-sign-in-hydration--account-switching-worked-examples).
- **Failure (Wrong Password, Unknown Email, or Social-Only Account):**
  - Displays the identical generic message: *"Incorrect email or password."* (Never reveals whether the email is registered or whether the account uses Google/Apple only.)
  - Offers a clear **"Forgot password?"** link right underneath.
- **Rate Limiting:** After repeated consecutive failures (e.g., 5 rapid attempts), introduces calm progressive cooldown messaging (*"Too many sign-in attempts. Please wait 30 seconds before trying again."*) without permanently locking the legitimate owner out of their account.

### 3.3 Password Reset ("Forgot Password") Flow

1. User clicks **Forgot password?** in Summon (or on the Web Account Portal) and enters their email address.
2. Summon always displays: *"If an account exists for that email, we've sent password reset instructions."* (Strict enumeration defense.)
3. If the email belongs to an account:
   - If the account has a password: sends a single-use reset link (opens the Web Account Portal reset page; expires in **30 minutes**).
   - If the account is social-only (Google/Apple only, no password set): emails a helpful notice explaining *"Your Summon account currently signs in with Google / Apple. Sign in using that provider, or click here to set a backup password."* (Sent only to the verified inbox—never leaked on screen.)
4. Upon setting a new password:
   - The new password must satisfy the standard NIST password rules & breach check.
   - **Security invariant:** All active sessions across all devices are immediately invalidated, forcing fresh sign-in on each computer (while preserving all local data on disk).
   - A security notification email is sent (*"Your Summon password was just changed."*).

### 3.4 Google Sign-In Flow

1. User clicks **Continue with Google**.
2. Summon initiates Google OAuth outside any embedded in-app webview—using macOS's native system web authentication sheet on macOS, or opening the user's system default web browser on Windows—displaying Google's official account chooser and consent screen requesting **only** basic identity (`email`, `name`, `profile picture`).
3. **If user cancels:** returns cleanly to the Sign-In view with zero error dialog.
4. **If user completes consent:**
   - **Case A — Existing Google-linked Summon account:** Signs in immediately and triggers Sync.
   - **Case B — Brand-new email (not yet in Summon):** Creates a verified Summon account immediately (no extra email verification step needed when Google asserts verified email!), signs in, and triggers Sync.
   - **Case C — Email matches an existing Email/Password (or Apple) Summon account that is NOT yet linked to Google:** Follows the strict [Account Linking Rules (§4)](#4-account-linking--multi-provider-rules) below—never silently merges!

### 3.5 Sign in with Apple Flow

1. User clicks **Sign in with Apple** (displayed with equal visual weight alongside **Continue with Google** across macOS, Windows, and the Web Account Portal).
2. **On macOS:** macOS presents the native **Sign in with Apple** sheet (Touch ID / Mac password). **On Windows & Web:** opens Apple's standard Sign in with Apple web authorization in the user's system default browser (never an embedded webview), ensuring users who created an account on macOS with Sign in with Apple (including **Hide My Email**) can sign into the exact same account seamlessly on Windows.
3. **First-time Apple authorization:** Summon captures and persists the user's provided display name and email (including `@privaterelay.appleid.com` addresses) immediately—since Apple only delivers the user's name once.
4. **Subsequent authorizations:** Authenticates via Apple's stable opaque user identifier, so changing the email or using Hide My Email never orphans the user's account.
5. **Cancellation / Error:** Cancelling returns calmly to the Sign-In screen with no error alert.

### 3.6 Two-Factor Authentication Roadmap
- v1 ships Email/Password, Google Sign-In, and Sign in with Apple with an MFA-ready account identity model; optional authenticator-app TOTP and Passkey 2FA are scheduled for v1.6.

---

## 4. Account Linking & Multi-Provider Rules

Users frequently forget which sign-in method they originally used. Summon handles multi-provider identity **safely** without opening pre-hijacking account-takeover holes:

| Scenario | Required Behavior |
| --- | --- |
| **Existing Verified Password Account (`alex@co.com`) + User clicks "Continue with Google" (`alex@co.com`)** | **Do NOT silently merge.** Display a clear interstitial: *"An account with `alex@co.com` already exists. Sign in with your password to link Google to your account."* Once signed in via password (fresh auth), Summon offers a 1-click **"Link Google Now"** confirmation. |
| **Existing Unverified Password Account (`alex@co.com`, never verified) + User clicks "Continue with Google" (`alex@co.com`, Google-verified)** | Treat the unverified password record as an unconfirmed squat (which holds zero synced cloud data anyway): discard the unverified pending record and allow the verified Google owner to create/claim `alex@co.com` cleanly. |
| **Existing Google Account + User wants to add Email/Password or Sign in with Apple** | Inside **Settings → Account → Sign-In Methods** (or the Web Account Portal), user clicks **Add Password** or **Link Apple Account**. Summon requires fresh re-authentication (confirming via Google) before binding the new method. |
| **Existing Sign in with Apple (Hide My Email) + User clicks "Continue with Google" (real email)** | Because the addresses differ (`xyz@privaterelay.appleid.com` vs. `alex@gmail.com`), these are distinct accounts unless the user explicitly links Google while signed into their Apple-created account inside **Settings → Account → Sign-In Methods**. |
| **Unlinking a Sign-In Method** | Allowed from **Settings → Account → Sign-In Methods** after re-authentication **only if** at least one other sign-in method remains attached. If it is the sole method, the **Unlink** control is disabled with tooltip: *"Add another sign-in method before removing this one."* |

### Worked Example 1 — Safe Account Linking
> 1. Maya creates a Summon account on her work Mac using `maya@studio.io` + a passphrase and verifies her email.
> 2. A week later on her home MacBook, she forgets she used a password and clicks **Continue with Google** (`maya@studio.io`).
> 3. Summon detects `maya@studio.io` already exists as a verified Email/Password account and does **not** automatically merge. It displays: *"You already have a Summon account for `maya@studio.io`. Sign in with your password, and we'll link Google for future 1-click sign-in."*
> 4. Maya enters her password, clicks **Link Google Account**, and from then on can sign in with either method seamlessly.

---

## 5. Multi-Device Sessions & Platform Credential Coordination

### 5.1 Signed-In Devices List

Accessible in **Settings → Account → Signed-In Devices** and in the **Web Account Portal**:
- Lists every computer currently holding an active sync session for this account:
  - **Device Name** (OS host/computer name, e.g., *"Alex's MacBook Pro"* or *"Alex's PC"*, user-renamable in Account Settings)
  - **App Edition & Version** (e.g., `Summon 1.5.0`, `Summon Direct 1.5.0`, or `Summon Windows 1.5.0`)
  - **OS Version** (e.g., `macOS 15.7`, `Windows 11`)
  - **Last Synced** (relative timestamp, e.g., *"Just now"*, *"2 hours ago"*)
  - **`This Mac`** (macOS) / **`This PC`** (Windows) badge on the current computer
- **Remote Sign-Out:** Clicking **Sign Out** next to any other device immediately revokes its cloud session.
  - On that remote computer, the next sync attempt receives a revoked response, transitions cleanly to **Session Expired / Revoked**, stops pushing/pulling cloud changes, and **retains all local data intact on disk**.
- **Sign Out All Other Devices:** Single action under **Settings → Account** (and Web Account Portal) to revoke every device except the current one.

### 5.2 Signing Out on This Computer

When the user clicks **Sign Out** on the current computer:
1. If there are **unsynced local changes** pending upload, Summon warns clearly:
   - *"You have 3 unsynced edits waiting to upload."*
   - Actions: **Sync & Sign Out** *(Primary, if online)* | **Sign Out Without Uploading** | **Cancel**
2. Summon presents a clear local-data choice (defaulting to keeping data safe!):
   - **Keep a local copy on this computer** *(Default)* — transitions to **Signed Out (Guest Mode)**; all workspaces and widgets remain fully usable locally.
   - **Remove synced data from this computer** *(Optional checkbox, e.g., when signing out of a shared or departing work machine)* — deletes locally cached copies of synced workspaces/assets on this machine while leaving the cloud copy untouched for the user's other computers (any `Local Only` workspaces prompt explicit confirmation before removal).

### 5.3 Platform Credential Storage & Dual-Build Coordination

- **macOS (`Summon` App Store + `Summon Direct` on One Mac):** Aligned with [Unified Local Storage Plan](../../projects/unified-storage-app-group-plan.md), when both signed builds share the unified App Group container and shared system credential store on the same Mac, signing in or out on one automatically applies to both—representing **one logical device** in **Signed-In Devices**—while the single-instance lock prevents competing dual-sync loops. Unsigned local dev builds keep isolated local sessions.
- **Windows (`Summon Windows`):** Session credentials are stored strictly in Windows' encrypted per-user credential storage—never in plaintext workspace files.

---

## 6. Hosted Web Account Portal Scope

A lightweight hosted **Web Account Portal** at **`https://account.getsummon.app`** (transactional emails sent from `no-reply@getsummon.app` with full SPF/DKIM/DMARC) handles browser-native account workflows cleanly without bloating native desktop binaries:

| Capability | In Native Desktop App (macOS & Windows) | In Hosted Web Account Portal |
| --- | --- | --- |
| Sign Up / Sign In (Email, Google, Apple) | Launches unified hosted sign-in (`auth.getsummon.app`) via native OS auth sheet / system browser | Same unified hosted sign-in (`auth.getsummon.app`) |
| Email Verification | Pending banner with **I've Verified — Refresh** & **Resend Email** | Verification link landing confirmation page |
| Forgot Password / Reset Password | Handled in hosted sign-in (`auth.getsummon.app`) | Secure password reset form |
| Change Password & Manage Linked Sign-In Methods | Deep links or inline controls | Full self-service management |
| View & Remotely Sign Out Devices | Full list + remote sign-out | Full list + remote sign-out (crucial if a computer is lost/stolen) |
| Subscription / Billing Management | Direct & Windows: direct link to Web Account Portal *(Mac App Store, if published post-MVP: native StoreKit 2 IAP only)* | Stripe checkout & isolated Summon Billing Portal (`$29` one-time Summon Pro + `$3.99/mo` or `$36/yr` Cloud Sync), tax-exclusive invoicing/receipts, and `$3.99/mo` ↔ `$36/yr` switching ([Billing, Checkout & Portal](../distribution/billing-checkout-and-portal.md)) |
| Account Data Export (`.summon.json`) | Local export ([JSON Import & Export](../storage/json-import-export.md)) | Self-service downloadable `.summon.json` archive (identical canonical schema) |
| **Delete Account** | **Required in-app entry** (Apple Guideline 5.1.1(v)) | Also available on web |

- **Open-Core Plans & Orthogonal Entitlements (Full Matrix in [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md) and [Billing, Checkout & Portal](../distribution/billing-checkout-and-portal.md)):**
  - **Summon Free (`$0` Forever, no account required, no time-based trial):** **100% of local features unlocked**—every card type (`Snippet`, `Terminal`, `Browser`, `Scratchpad`, `Checklist`, `AI Task`, `AI Quick Chat`, `File Board`, `Launcher`, `Macro`), Inline Merge-Tag Placeholders & Presets, Hold-to-Peek, Tear-Off Pinning, Spatial Zones, all 18+ themes + Theme Studio, Starter Boards, and `.summon.json` export/import—within **`1` Workspace and `15` active Cards**.
  - **Summon Pro (`$29` One-Time Perpetual Unlock):** Permanently unlocks **Unlimited Workspaces & Unlimited Local Cards forever** across macOS and Windows (`$0/mo`, 100% offline-capable once verified).
  - **Personal Cloud Sync (`$3.99/month` or `$36/year` Optional Subscription):** Unlocks automatic multi-device Cloud Sync, 90-day rolling Cloud Version History, and synced 30-day Trash across all signed-in macOS and Windows computers—plus Unlimited Workspaces & Cards for as long as the subscription remains active.
  - **Non-Destructive Guarantee:** Cancelling Cloud Sync never revokes `$29` `Summon Pro` or locks users out of existing workspaces, cards, or `.summon.json` exports.

---

## 7. Permanent Account Deletion (Apple Guideline 5.1.1(v))

Users must be able to permanently delete their Summon account directly from **Settings → Account → Delete Account** (and from the Web Account Portal):

1. **Pre-Flight Subscription Warning:** If an active subscription is attached, display a clear warning explaining that deleting the Summon account does not automatically cancel an Apple App Store subscription (with a 1-click **"Manage Subscription"** button) and cancels any direct web billing at period end or immediately per billing rules.
2. **Re-Authentication Gate:** Require fresh authentication (enter current password, or re-verify via Google / Sign in with Apple) within the last 5 minutes.
3. **Explicit Confirmation + Local Copy Choice:**
   - Clearly state what will be permanently deleted from Summon's cloud: all synced workspaces, cards/widgets, custom themes, uploaded label images, and cloud Version History.
   - Let the user choose what happens on **this computer**:
     - **Keep local copies on this computer (Recommended)** — converts all local workspaces to Guest Mode before wiping cloud data.
     - **Also wipe local Summon data on this computer** — removes local workspaces, assets, and caches on this computer too.
   - Require typing `DELETE` (or clicking a clearly labeled destructive **Permanently Delete Account** confirmation button).
4. **Immediate Backend Purge & Token Revocation:**
   - Invalidates all device sessions across all computers immediately.
   - Permanently deletes cloud account data, workspaces, widgets, label images, and revision history (subject only to legally mandated billing/tax invoices, which contain zero snippet content).
   - Revokes linked **Sign in with Apple** and **Google** OAuth tokens server-side.
   - Sends a final confirmation email (*"Your Summon account and cloud data have been permanently deleted."*).

---

## 8. Edge Cases & Failure Modes

| Edge Case | Required Behavior |
| --- | --- |
| **User signs up offline / network drops mid-login** | Show concise, human-readable error (*"Couldn't reach Summon servers. Check your internet connection and try again."*) while keeping typed email intact and never disturbing local workspaces. |
| **User clicks email verification link on their phone while Summon is open on their computer** | Desktop app detects verified status automatically on next focus/poll (within seconds) or via an inline **"I've verified — Refresh"** button, immediately activating Sync. |
| **User loses/sells a computer while signed in** | User opens **Settings → Account → Signed-In Devices** on another computer (or logs into the Web Account Portal from any browser) and clicks **Sign Out** on the lost device. That computer can no longer pull future updates or push changes to the cloud. |
| **Google Workspace admin restricts OAuth / Apple Sign-In service temporarily down** | Show provider-specific clear message (*"Google Sign-In couldn't complete right now. Try again or sign in with Email & Password."*). Local usage remains 100% unaffected. |
| **Stolen / replayed refresh token detected** | Server immediately revokes the entire device session family for that device, forcing clean re-authentication on that computer and emailing a security alert. |
| **User tries to delete account while offline** | Deletion requires server confirmation; disable the final confirm button with clear note: *"Connect to the internet to permanently delete your cloud account."* |

---

## 9. UI & Technical Design References

- **Visual & Component Blueprint (`SYNC-OQ-07a`, `07e`):** [Personal Cloud Sync UI & Web Portal Design](../../projects/personal-cloud-sync-ui-design.md#2-settings--account-tab--top-hud-sync-surface-sync-oq-07a)
- **Engineering Architecture (`Auth0`, Keychain, StoreKit 2 + Stripe):** [Personal Cloud Sync Technical Design](../../projects/personal-cloud-sync-design.md#4-auth0-keychain-billing--deletion-implementation-details)
