# Mac App Store Release & Submission Tracker (`REL`)

- **Release Checklist:** [`APP_STORE_SUBMISSION.md`](../../APP_STORE_SUBMISSION.md)
- **Submission Assets:** `AppStore/Metadata/` · `AppStore/Screenshots/`
- **Related Storage Gate:** [`STO02`](storage-and-unification.md#sto02--live-signed-cross-app-app-group-verification)

## Current Progress

Automated pre-flight verification (`REL01`) and submission-doc reconciliation (`REL04`) are complete (`129/129` Release `-O` tests passing with zero Swift 6 warnings, Universal `arm64 + x86_64` `build/Summon.app` audited with `SwiftTerm` and Direct external billing links strictly excluded from the App Store target, 4 refreshed Lumen-default `2560 × 1600` screenshots, live sandboxed launch verified). Remaining work to ship on the Mac App Store is Apple Developer signing/upload (`REL02`) and human interactive macOS matrix checks (`REL03`).

## Tasks & Release Gates

### `REL01` — Automated App Store Pre-Flight Readiness
- [x] **Re-verified December 8, 2026 (`./scripts/verify_app_store_ready.sh`).**
  - Universal `arm64 + x86_64` Release binary (`build/Summon.app`), Apple public frameworks only (`otool -L`; `SwiftTerm` linked exclusively in `SummonDirect`).
  - Minimal sandboxed entitlements (`app-sandbox`, `device.audio-input` for user-initiated Apple Speech dictation, `files.user-selected.read-write` for label-image/File Board import & `.summon.json` export/import, `files.bookmarks.app-scope` for File Board local shortcuts, `network.client`, plus signed App Group & Keychain Access Group consistency `com.summon.shared` across MAS entitlements, Direct entitlements and `Info.plist`).
  - `PrivacyInfo.xcprivacy` & `Info.plist` linted (`ITSAppUsesNonExemptEncryption = false`), `AppIcon.icns` & `Assets.car` verified, metadata character limits verified, 4 refreshed Retina `2560 × 1600` screenshots verified, `129/129` Release `-O` tests passed, live sandboxed launch succeeded.

### `REL02` — Apple Developer Signing, Privacy Policy Hosting and Upload
- [ ] **Open — Human/account-gated (requires Apple Developer Program enrollment & `TEAM_ID`).**
  - [ ] Complete Apple Developer Program Organization enrollment for **Macrofold LLC** (`Enrollment ID: S3HM6AH8A5`, submitted with D-U-N-S `149141406`; Apple requested photo ID, sole-member verification, and NY Articles of Organization on `2026-12-06`), pay `$99/yr` once approved, sign in under **Xcode → Settings → Accounts**, and confirm 10-char `TEAM_ID` and registered Bundle ID (`com.summon.app` or custom).
  - [ ] Run `./scripts/release_app_store.sh --team-id <TEAM_ID> --upload` (or Archive → Validate App → Distribute in Xcode Organizer) and confirm `${TEAM_ID}.com.summon.shared` assertion passes.
  - [ ] Complete [`STO02`](storage-and-unification.md#sto02--live-signed-cross-app-app-group-verification) signed cross-app App Group check alongside signed `SummonDirect`.
  - [ ] Enter listing copy, Privacy Policy URL (`https://getsummon.app/privacy` — live on Cloudflare `2026-12-06` from `AppStore/Metadata/privacy_policy.html`), Nutrition Label (`Data Collection: No`, `Tracking: No`), Review Notes and 4 screenshots in App Store Connect.

### `REL03` — Pre-Submission Human macOS Interactive Checks
- [ ] **Open — Human verification on physical macOS environments.**
  - [ ] Summon and dismiss over full-screen Spaces and Stage Manager in Codex, Claude and TextEdit (A01–A03), verifying focus restoration and zero flash.
  - [ ] Visually audit Light/Dark mode, Reduce Transparency, Reduce Motion and Increase Contrast over bright, dark and busy apps (A42; also tracked in [`THM03`](appearance-and-themes.md#thm03--human-visual-polish-audit--screenshot-refresh-check)).
  - [ ] Verify `NSOpenPanel` label-image / `.summon.json` import, `NSSavePanel` `.summon.json` export, and `NSColorPanel` custom color selection inside the **signed sandboxed** Release archive (A39).
  - [ ] Smoke-test the Universal binary on macOS 14, macOS 26 (native Liquid Glass rendering) and Intel hardware if available.

### `REL04` — Reconcile Submission Docs & Review Notes With Current Capabilities
- [x] **Completed November 28, 2026.** Updated `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/review_notes.txt` and `README.md` to reflect the current 48/48 test suite, Browser cards' user-initiated `com.apple.security.network.client` entitlement, and optional shared App Group storage with signed `Summon Direct` (removing stale `41/41` and `"zero network entitlements"` wording).
