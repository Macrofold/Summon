# Mac App Store Submission Checklist — Summon

## 1. Bundle & Capabilities Audit (Verified)

| Check | Status | Details |
| --- | --- | --- |
| Universal Binary | Verified | `arm64` + `x86_64` fat Mach-O binary (`lipo -info`) |
| Deployment Target | Verified | macOS 14.0 (`LSMinimumSystemVersion = 14.0`) |
| App Sandbox | Verified | `com.apple.security.app-sandbox = true` |
| Minimal Entitlements | Verified | `com.apple.security.files.user-selected.read-write = true` (label-image import via `NSOpenPanel` and `.summon.json` workspace export/import via `NSSavePanel`/`NSOpenPanel`), `com.apple.security.network.client = true` (embedded Browser cards), and `com.apple.security.application-groups = [$(TeamIdentifierPrefix)com.summon.shared]` (unified local storage with signed Direct build). Zero Accessibility, Input Monitoring, or temporary exception entitlements. |
| Hardened Runtime | Verified | `ENABLE_HARDENED_RUNTIME = YES` with zero relaxation exceptions (`allow-jit`, `disable-library-validation`, etc. all disabled). |
| Privacy Manifest | Verified | `PrivacyInfo.xcprivacy` bundled and `plutil -lint` validated (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`, required-reason APIs declared for `UserDefaults` `CA92.1` and `FileTimestamp` `C617.1`). |
| App Category & Metadata | Verified | `LSApplicationCategoryType = public.app-category.productivity`, `LSUIElement = true`, `ITSAppUsesNonExemptEncryption = false`, `NSSupportsAutomaticTermination = false`, `NSSupportsSuddenTermination = false`. |
| App Icon | Verified | Complete macOS `AppIcon.appiconset` (16×16 through 512×512 @1x/@2x) compiled into `AppIcon.icns` & `Assets.car`. |
| Private Frameworks | Verified | `otool -L` confirms strictly Apple public system frameworks only across both `arm64` and `x86_64`. |
| Login Items API | Verified | Uses modern Mac App Store-compliant `SMAppService.mainApp`. |
| Global Shortcut API | Verified | Uses Carbon `RegisterEventHotKey` (works inside App Sandbox without Accessibility permission). |
| Automated Test Suite | Verified | 57/57 unit, TextKit 2 editor, security, dual-file persistence (`store.json` + `local.json`), `.summon.json` export/import & cross-OS fixture, unified App Group storage/locking, integration, 18-theme WCAG AA Light/Dark contrast, and Release `-O` benchmark tests passing (~2.46 s, zero Swift 6 warnings). |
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
  - **Data Collection**: **No, we do not collect data from this app.**
  - **Tracking**: **No.**

## 4. Recommended App Review Notes

Also saved in `AppStore/Metadata/review_notes.txt`:

> Summon is a menu-bar utility (`LSUIElement = true`) that invokes a floating spatial canvas via a configurable global shortcut (default: Control–Space, customizable in Settings) or from the menu bar icon ("Show Canvas").
>
> - Clicking any snippet card copies its resolved plain text to the macOS clipboard and dismisses the overlay; pasting remains an explicit user action (`⌘V`).
> - No Accessibility or Input Monitoring permissions are requested, and no analytics, telemetry, login, or background network requests occur. Outbound network access (`com.apple.security.network.client`) is used strictly when the user explicitly opens a web URL inside an embedded Browser card.
> - All user profiles, cards, custom themes, and imported label images are stored locally on-device (inside the App Sandbox container or the signed same-team App Group container `$(TeamIdentifierPrefix)com.summon.shared` when sharing local data with a signed sibling build).
> - If Control–Space is assigned to Input Source switching on the review machine, open **Settings…** from the menu bar icon to record an alternate shortcut or click **Show Canvas** directly from the menu bar.

## 5. Remaining Pre-Submission Human Checks

Tracked in [Mac App Store Release Tracker](docs/maintainers/app-store-release.md) (`REL02–REL03`) and [Storage Tracker](docs/maintainers/storage-and-unification.md) (`STO02`). Automated verification covered unit, security, unified storage/locking, TextKit 2 editor, persistence, 18-theme WCAG AA contrast, Retina screenshot generation, Universal archive auditing, sandboxed launch, and Release `-O` 3,000-card benchmarks on macOS 15.7.3 (Apple Silicon). Before clicking **Submit for Review**, complete these interactive / account-gated steps:

- [ ] Sign in to your Apple Developer account in Xcode and upload the signed archive via `./scripts/release_app_store.sh --team-id <TEAM_ID> --upload`.
- [ ] Host `AppStore/Metadata/privacy_policy.html` at a public HTTPS URL and paste the metadata & screenshots into App Store Connect.
- [ ] Summon and dismiss over full-screen Spaces and Stage Manager in Codex, Claude, and TextEdit (A01–A03).
- [ ] Verify Light/Dark mode, Reduce Transparency, Reduce Motion, and Increase Contrast visually over bright, dark, and busy apps (A42).
- [ ] Verify `NSOpenPanel` label-image / `.summon.json` import, `NSSavePanel` `.summon.json` export, and `NSColorPanel` custom color selection inside the signed sandboxed Release archive (A39).
- [ ] Smoke-test the Universal binary on macOS 14, macOS 26 (Liquid Glass rendering), and Intel hardware if available.
- [x] Capture 4 Retina `2560 × 1600` Mac App Store screenshots (`AppStore/Screenshots/*.png`) showcasing freeform cards, Master List, live embedded references, backlinks, Shift-to-grid, and the 18-theme Light/Dark gallery.
