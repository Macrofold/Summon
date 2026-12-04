# Mac App Store Submission Checklist — Summon

## 1. Bundle & Capabilities Audit (Verified)

| Check | Status | Details |
| --- | --- | --- |
| Universal Binary | Verified | `arm64` + `x86_64` fat Mach-O binary (`lipo -info`) |
| Deployment Target | Verified | macOS 14.0 (`LSMinimumSystemVersion = 14.0`) |
| App Sandbox | Verified | `com.apple.security.app-sandbox = true` |
| Minimal Entitlements | Verified | `com.apple.security.files.user-selected.read-write = true` (label-image / File Board staging via `NSOpenPanel` and `.summon.json` workspace export/import via `NSSavePanel`/`NSOpenPanel`), `com.apple.security.files.bookmarks.app-scope = true` (File Board security-scoped local file shortcuts), `com.apple.security.network.client = true` (embedded Browser cards, optional local/BYOK AI endpoints & opt-in Cloud Sync), `com.apple.security.device.audio-input = true` (strictly user-initiated on-device Apple Speech dictation in the AI composer), `com.apple.security.application-groups = [$(TeamIdentifierPrefix)com.summon.shared]` (unified local SQLite storage with signed Direct build), and `keychain-access-groups = [$(AppIdentifierPrefix)com.summon.shared]` (shared signed session token). Zero Accessibility, Input Monitoring, or temporary exception entitlements. |
| Hardened Runtime | Verified | `ENABLE_HARDENED_RUNTIME = YES` with zero relaxation exceptions (`allow-jit`, `disable-library-validation`, etc. all disabled). |
| Privacy Manifest | Verified | `PrivacyInfo.xcprivacy` bundled and `plutil -lint` validated (`NSPrivacyTracking = false`, optional linked Account/Sync data types declared for App Functionality only, required-reason APIs declared for `UserDefaults` `CA92.1` and `FileTimestamp` `C617.1`). |
| App Category & Metadata | Verified | `LSApplicationCategoryType = public.app-category.productivity`, `LSUIElement = true`, `ITSAppUsesNonExemptEncryption = false`, `NSSupportsAutomaticTermination = false`, `NSSupportsSuddenTermination = false`. |
| App Icon | Verified | Complete macOS `AppIcon.appiconset` (16×16 through 512×512 @1x/@2x) compiled into `AppIcon.icns` & `Assets.car`. |
| Private Frameworks | Verified | `otool -L` confirms strictly Apple public system frameworks only across both `arm64` and `x86_64` (`MarkdownUI` is statically compiled SwiftUI; `SwiftTerm` is linked exclusively in `SummonDirect`). |
| Login Items API | Verified | Uses modern Mac App Store-compliant `SMAppService.mainApp`. |
| Global Shortcut API | Verified | Uses Carbon `RegisterEventHotKey` (works inside App Sandbox without Accessibility permission). |
| Automated Test Suite | Verified | 115/115 Release `-O` unit, TextKit 2 editor, placeholder/composition, AI/workbench card, Spatial Zone, security, unified SQLite WAL (`summon.sqlite`) persistence, Version History/Trash/Myers diff, Basic/Pro/Cloud Sync split & mocked-HTTP sync, `.summon.json` export/import & cross-OS golden vectors, unified App Group storage/locking, 18-theme WCAG AA Light/Dark contrast, and 3,000-card benchmark tests passing (zero Swift 6 warnings). |
| App Store Assets | Verified | Ready-to-paste copy in `AppStore/Metadata/` (length-checked), `privacy_policy.html`, and 4 Retina `2560 × 1600` PNG screenshots in `AppStore/Screenshots/`. |

## 2. Automated Verification & One-Command Upload

### Pre-Flight Verification (No Apple Account Required)
Run the automated pre-flight script anytime to verify tests, build the Universal Release binary (`build/Summon.app`), audit architectures/frameworks/entitlements/plists/metadata/screenshots, and smoke-test sandboxed launch:

```bash
./scripts/verify_app_store_ready.sh
```

### Signed Archive & Upload to App Store Connect
Once you have signed in to your Apple Developer account in **Xcode → Settings → Accounts**, run:

```bash
# Export signed Mac App Store package locally
./scripts/release_app_store.sh --team-id <YOUR_APPLE_TEAM_ID>

# Or archive, validate, and upload directly to App Store Connect
./scripts/release_app_store.sh --team-id <YOUR_APPLE_TEAM_ID> --upload
```

*(Pass `--bundle-id com.yourcompany.summon` if you register a custom Bundle ID in App Store Connect.)*

### Or Submit Visually via Xcode Organizer
1. Open `Summon.xcodeproj` in Xcode (`CODE_SIGN_STYLE = Automatic` is pre-configured).
2. Select the `Summon` target → **Signing & Capabilities**:
   - Select your **Apple Developer Team**.
   - Confirm or customize `PRODUCT_BUNDLE_IDENTIFIER` (default `com.summon.app`) to match your registered App Store Connect App ID.
3. Verify `MARKETING_VERSION` (`1.0.0`) and `CURRENT_PROJECT_VERSION` (`1`).
4. Run **Product → Archive** → **Organizer → Validate App → Distribute App → App Store Connect**.

## 3. Ready-to-Use App Store Connect Metadata & Screenshots

- **Listing copy**: `AppStore/Metadata/` contains `subtitle.txt` (<= 30 chars), `promotional_text.txt` (<= 170 chars), `keywords.txt` (<= 100 chars), `description.txt`, `whats_new.txt`, and `review_notes.txt`.
- **Retina screenshots (`2560 × 1600`)**: `AppStore/Screenshots/` contains 4 live-rendered macOS screenshots (`01_studio_light_canvas.png`, `02_tokyo_night_editor_backlinks.png`, `03_kyoto_washi_themes_gallery.png`, `04_catppuccin_mocha_profiles_grid.png`). Regenerate anytime via `TEST_RUNNER_GENERATE_APP_STORE_SCREENSHOTS=1 xcodebuild ... -only-testing:SummonTests/AppStoreScreenshotGeneratorTests test`.
- **Privacy Policy page**: Host `AppStore/Metadata/privacy_policy.html` on any static URL (e.g., GitHub Pages) and paste that URL into App Store Connect's Privacy Policy URL field.
- **Privacy Nutrition Label** (matches `PrivacyInfo.xcprivacy`):
  - **Data Collection**: Optional **App Functionality** data only when the user signs in to Cloud Sync (Email Address, Name, User ID, and synced User Content — never collected in local Basic guest mode).
  - **Tracking**: **No.**

## 4. Recommended App Review Notes

Saved in `AppStore/Metadata/review_notes.txt` (includes Basic guest mode, optional Auth0 Universal Login with equal-prominence Sign in with Apple / Google / Email, StoreKit 2 Pro IAP with zero external checkout links, in-app `Delete Account` under **Settings → Account**, and reviewer demo account placeholder).

## 5. Remaining Pre-Submission Human Checks

Tracked in [Mac App Store Release Tracker](docs/maintainers/app-store-release.md) (`REL02–REL03`) and [Storage Tracker](docs/maintainers/storage-and-unification.md) (`STO02`). Automated verification covered unit, security, unified storage/locking, TextKit 2 editor, persistence, 18-theme WCAG AA contrast, Retina screenshot generation, Universal archive auditing, sandboxed launch, and Release `-O` 3,000-card benchmarks on macOS 15.7.3 (Apple Silicon). Before clicking **Submit for Review**, complete these interactive / account-gated steps:

- [ ] Sign in to your Apple Developer account in Xcode and upload the signed archive via `./scripts/release_app_store.sh --team-id <TEAM_ID> --upload`.
- [ ] Host `AppStore/Metadata/privacy_policy.html` at a public HTTPS URL and paste the metadata & screenshots into App Store Connect.
- [ ] Summon and dismiss over full-screen Spaces and Stage Manager in Codex, Claude, and TextEdit (A01–A03).
- [ ] Verify Light/Dark mode, Reduce Transparency, Reduce Motion, and Increase Contrast visually over bright, dark, and busy apps (A42).
- [ ] Verify `NSOpenPanel` label-image / `.summon.json` import, `NSSavePanel` `.summon.json` export, and `NSColorPanel` custom color selection inside the signed sandboxed Release archive (A39).
- [ ] Smoke-test the Universal binary on macOS 14, macOS 26 (Liquid Glass rendering), and Intel hardware if available.
- [x] Capture 4 Retina `2560 × 1600` Mac App Store screenshots (`AppStore/Screenshots/*.png`) showcasing freeform cards, Master List, live embedded references, backlinks, Shift-to-grid, and the 18-theme Light/Dark gallery.
