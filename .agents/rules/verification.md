# Verification and release checks

## Select checks for the task

Select the smallest sufficient checks that prove the changed behavior and protect Summon's invariants (Mac App Store sandbox isolation, Swift 6 strict concurrency, storage durability, WCAG AA contrast and interactive performance). Reuse still-valid results from the current session; rerun a check after any edit that could affect it.

| Affected work | Required checks |
| --- | --- |
| Prose / docs / trackers / `.agents/` guidance alone | Review content accuracy against code/specs, run `python3 scripts/check_docs_links.py` to verify relative Markdown links and headings, and verify tracker/status consistency. No Xcode build needed. |
| Focused macOS Swift code change (UI, models, engine, persistence) | Regenerate `Summon.xcodeproj` (`xcodegen generate`) if files or `project.yml` changed; run `SummonTests` (`xcodebuild test`); build affected scheme(s) (`Summon` and/or `SummonDirect`) and check zero Swift 6 warnings in repo sources. |
| Changes to `#if DIRECT_DISTRIBUTION`, entitlements, `Info.plist`, `project.yml`, scripts or release metadata | Run `./scripts/verify_app_store_ready.sh` (Release `-O` tests, Universal `Summon.app` archive, framework/entitlement/App Group/plist/metadata/screenshot audits, live sandboxed launch smoke test) AND `./scripts/build_direct.sh` (Universal `Summon Direct.app` archive + entitlement audit), plus verify zero Swift 6 warnings across both schemes. |
| Changes to live daily-driver macOS Direct behavior (when installing locally) | Copy the built `Summon Direct.app` to `/Applications/Summon Direct.app`, relaunch it cleanly, verify the running PID and lock/plist state as applicable. |
| Windows Electron changes (`windows/`) | Run `npm --prefix windows run typecheck && npm --prefix windows run test && npm --prefix windows run build` (and keep physical Windows hardware checks honestly tracked in `docs/maintainers/windows-parity.md`). |
| Cloud Sync backend (`backend/`) or Account Portal (`web/`) changes | Run `npm --prefix backend run typecheck && npm --prefix backend run test && npm --prefix backend run build` and/or `npm --prefix web run typecheck && npm --prefix web run build`. |
| Signed cross-app App Group or App Store Connect release | Requires Mike's Apple Developer `TEAM_ID`: `./scripts/release_app_store.sh --team-id <TEAM_ID>` and `./scripts/build_direct.sh --team-id <TEAM_ID>`, plus Section 7.2 of [unified-storage-app-group-plan.md](../../docs/projects/unified-storage-app-group-plan.md). |

## Standard commands

All commands run from the repository root. Never pass `CODE_SIGN_ENTITLEMENTS=...` directly on the `xcodebuild` command line (it leaks into SwiftPM targets like `SwiftTerm`); always use the target-scoped `SUMMON_ENTITLEMENTS_FILE=...` build setting defined in `project.yml`.

- **Regenerate Xcode project:** `xcodegen generate`
- **Fast macOS unit tests (`SummonTests`):**
  ```bash
  xcodebuild -project Summon.xcodeproj -scheme Summon -configuration Debug -destination 'platform=macOS' \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY="-" \
    SUMMON_ENTITLEMENTS_FILE=Summon/Resources/Summon.unsigned.entitlements test
  ```
- **Full automated Mac App Store pre-flight:** `./scripts/verify_app_store_ready.sh`
- **Direct Universal Release build:** `./scripts/build_direct.sh`
- **Windows typecheck, tests & Electron build:** `npm --prefix windows run typecheck && npm --prefix windows run test && npm --prefix windows run build`
- **Backend typecheck, tests & build:** `npm --prefix backend run typecheck && npm --prefix backend run test && npm --prefix backend run build`
- **Web Account Portal typecheck & build:** `npm --prefix web run typecheck && npm --prefix web run build`
- **Documentation link & anchor check:** `python3 scripts/check_docs_links.py`

## Authoring tests and checking real paths

- Write or update unit tests in `SummonTests/` whenever adding non-trivial logic, persistence/security invariants, migration/locking rules or bug fixes that can regress silently.
- Keep unit tests completely isolated from Mike's live `~/Library/Application Support/Summon` and `~/Library/Group Containers/` directories by injecting temporary directories and mocks (`overrideDirectory`, `legacyDirectoryOverride`, `containerURLProvider`).
- Exercise real failure paths where relevant (unwritable containers, invalid App Group IDs, concurrent lock holders, damaged `store.json` backup recovery, blank-title drafts, reference cycles).
- Never delete coverage, silence Swift 6 concurrency warnings with unsafe hacks, or weaken App Store sandbox/entitlement checks to make a build pass.

## Honest evidence and human-gated checks

- Report exactly what ran, the configuration (`Debug` vs. `Release -O`, single-arch vs. Universal `arm64 + x86_64`, unsigned vs. signed), pass/fail counts and any warnings or limits.
- Never claim a full Universal Release pre-flight passed if you only ran a Debug single-arch build.
- Separate **agent-verified checks** from **human/account-gated checks** (Apple Developer signing, App Store Connect upload, visual inspection over real full-screen Spaces/Stage Manager, Reduce Transparency/Motion visual sign-off, Intel/macOS 14/macOS 26 hardware checks). Record remaining human/external checks honestly in the owning `docs/maintainers/` tracker.
- Stop temporary processes started solely for smoke tests, remove scratch logs/temp dirs you created, and leave Mike's live `/Applications/Summon Direct.app` running cleanly if you relaunched it.
