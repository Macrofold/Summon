#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ARCHIVE_PATH="$ROOT_DIR/build/Summon-Preflight.xcarchive"
APP_OUT="$ROOT_DIR/build/Summon.app"

echo "============================================================"
echo " Summon — Automated App Store Pre-Flight"
echo "============================================================"

echo "[1/6] Regenerating Xcode project via xcodegen & verifying doc links..."
xcodegen generate
python3 "$ROOT_DIR/scripts/check_docs_links.py"

echo "[2/6] Running full Release (-O) test suite & WCAG AA 43-theme audit..."
xcodebuild -project Summon.xcodeproj \
  -scheme Summon \
  -configuration Release \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_IDENTITY="-" \
  SUMMON_ENTITLEMENTS_FILE=Summon/Resources/Summon.unsigned.entitlements \
  ENABLE_TESTABILITY=YES \
  ONLY_ACTIVE_ARCH=YES \
  test | grep -E "(Test Suite|BENCHMARK_RESULTS|Executed |\*\* TEST|error:)"

echo "[3/6] Archiving Universal Release binary (arm64 + x86_64)..."
rm -rf "$ARCHIVE_PATH" "$APP_OUT"
mkdir -p "$ROOT_DIR/build"
xcodebuild -project Summon.xcodeproj \
  -scheme Summon \
  -configuration Release \
  archive \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_IDENTITY="-" \
  SUMMON_ENTITLEMENTS_FILE=Summon/Resources/Summon.unsigned.entitlements | grep -E "(\*\* ARCHIVE|error:)"

cp -R "$ARCHIVE_PATH/Products/Applications/Summon.app" "$APP_OUT"

echo "[4/6] Auditing Universal architectures, frameworks, entitlements & plists..."
BIN="$APP_OUT/Contents/MacOS/Summon"
ARCHS="$(lipo -info "$BIN")"
echo "  Architectures: $ARCHS"
echo "$ARCHS" | grep -q "x86_64"
echo "$ARCHS" | grep -q "arm64"

# Confirm zero non-system dylibs or private frameworks across ALL architectures in the fat binary
BAD_LIBS="$(otool -L "$BIN" | grep -E '^[[:space:]]+' | awk '{print $1}' | grep -vE '^(/System/Library/Frameworks/|/usr/lib/)' || true)"
if [[ -n "$BAD_LIBS" ]]; then
  echo "ERROR: Found non-system or private linked libraries:"
  echo "$BAD_LIBS"
  exit 1
fi
echo "  Frameworks: Apple public system frameworks only across x86_64 & arm64 (OK)"

# Verify App Sandbox and minimal entitlements in unsigned preflight bundle
ENTS="$(codesign -d --entitlements - "$APP_OUT" 2>&1)"
echo "$ENTS" | grep -q "com.apple.security.app-sandbox"
echo "$ENTS" | grep -q "com.apple.security.device.audio-input"
echo "$ENTS" | grep -q "com.apple.security.files.user-selected.read-write"
echo "$ENTS" | grep -q "com.apple.security.files.bookmarks.app-scope"
echo "$ENTS" | grep -q "com.apple.security.network.client"
echo "  Entitlements: App Sandbox + audio-input + user-selected.read-write + bookmarks.app-scope + network.client (OK)"

# Verify signed entitlements & Info.plist declare identical macOS App Group ID (single dot via TeamIdentifierPrefix)
MAS_GROUP="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' Summon/Resources/Summon.entitlements)"
DIRECT_GROUP="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' Summon/Resources/SummonDirect.entitlements)"
INFO_GROUP="$(/usr/libexec/PlistBuddy -c 'Print :SummonAppGroupIdentifier' Summon/Resources/Info.plist)"
EXPECTED_GROUP='$(TeamIdentifierPrefix)com.summon.shared'
if [[ "$MAS_GROUP" != "$EXPECTED_GROUP" || "$DIRECT_GROUP" != "$EXPECTED_GROUP" || "$INFO_GROUP" != "$EXPECTED_GROUP" ]]; then
  echo "ERROR: App Group mismatch! MAS='$MAS_GROUP' Direct='$DIRECT_GROUP' Info.plist='$INFO_GROUP' (expected '$EXPECTED_GROUP')"
  exit 1
fi
echo "  Unified App Group: $EXPECTED_GROUP verified across MAS, Direct entitlements & Info.plist (OK)"

# Verify signed entitlements declare identical shared macOS Keychain Access Group
MAS_KC="$(/usr/libexec/PlistBuddy -c 'Print :keychain-access-groups:0' Summon/Resources/Summon.entitlements)"
DIRECT_KC="$(/usr/libexec/PlistBuddy -c 'Print :keychain-access-groups:0' Summon/Resources/SummonDirect.entitlements)"
EXPECTED_KC='$(AppIdentifierPrefix)com.summon.shared'
if [[ "$MAS_KC" != "$EXPECTED_KC" || "$DIRECT_KC" != "$EXPECTED_KC" ]]; then
  echo "ERROR: Keychain Access Group mismatch! MAS='$MAS_KC' Direct='$DIRECT_KC' (expected '$EXPECTED_KC')"
  exit 1
fi
echo "  Shared Keychain Access Group: $EXPECTED_KC verified across MAS & Direct entitlements (OK)"

# Lint Info.plist & PrivacyInfo.xcprivacy + verify export compliance & icons
plutil -lint "$APP_OUT/Contents/Info.plist"
plutil -lint "$APP_OUT/Contents/Resources/PrivacyInfo.xcprivacy"
EXPORT_COMPLIANCE="$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$APP_OUT/Contents/Info.plist")"
if [[ "$EXPORT_COMPLIANCE" != "false" ]]; then
  echo "ERROR: ITSAppUsesNonExemptEncryption must be false (got: $EXPORT_COMPLIANCE)"
  exit 1
fi
test -f "$APP_OUT/Contents/Resources/AppIcon.icns"
test -f "$APP_OUT/Contents/Resources/Assets.car"
echo "  Resources & Plists: AppIcon.icns, Assets.car, PrivacyInfo.xcprivacy, ITSAppUsesNonExemptEncryption=false (OK)"

# Verify App Store Connect metadata length limits (UTF-8 character counts, trimming trailing newline)
SUBTITLE_LEN=$(python3 -c 'print(len(open("AppStore/Metadata/subtitle.txt").read().strip()))')
KEYWORDS_LEN=$(python3 -c 'print(len(open("AppStore/Metadata/keywords.txt").read().strip()))')
PROMO_LEN=$(python3 -c 'print(len(open("AppStore/Metadata/promotional_text.txt").read().strip()))')
echo "  Metadata lengths: subtitle=${SUBTITLE_LEN} (<=30), keywords=${KEYWORDS_LEN} (<=100), promo=${PROMO_LEN} (<=170)"
test "$SUBTITLE_LEN" -le 30
test "$KEYWORDS_LEN" -le 100
test "$PROMO_LEN" -le 170

# Verify 2560x1600 Retina App Store screenshots exist
SHOT_COUNT=$(ls -1 "$ROOT_DIR"/AppStore/Screenshots/*.png 2>/dev/null | wc -l | tr -d ' ')
if [[ "$SHOT_COUNT" -lt 4 ]]; then
  echo "ERROR: Expected at least 4 Retina screenshots in AppStore/Screenshots/ (found $SHOT_COUNT)"
  exit 1
fi
for shot in "$ROOT_DIR"/AppStore/Screenshots/*.png; do
  W=$(sips -g pixelWidth "$shot" | awk '/pixelWidth/{print $2}')
  H=$(sips -g pixelHeight "$shot" | awk '/pixelHeight/{print $2}')
  if [[ "$W" != "2560" || "$H" != "1600" ]]; then
    echo "ERROR: Screenshot $(basename "$shot") is ${W}x${H}, expected 2560x1600"
    exit 1
  fi
done
echo "  Screenshots: ${SHOT_COUNT} Retina 2560x1600 PNGs verified (OK)"

echo "[5/6] Live sandboxed app launch smoke test..."
"$BIN" --no-initial-overlay >/tmp/summon_preflight_launch.log 2>&1 &
APP_PID=$!
sleep 2
if kill -0 "$APP_PID" 2>/dev/null; then
  echo "  Sandboxed launch succeeded (PID=$APP_PID)"
  kill -TERM "$APP_PID"
  wait "$APP_PID" 2>/dev/null || true
else
  echo "ERROR: App terminated prematurely!"
  cat /tmp/summon_preflight_launch.log
  exit 1
fi
rm -f /tmp/summon_preflight_launch.log

echo "[6/6] Checking signing certificate readiness..."
if security find-identity -v -p codesigning | grep -q "Apple Distribution\|3rd Party Mac Developer Application"; then
  echo "  Signing certificate found! Ready to run ./scripts/release_app_store.sh --team-id <TEAM_ID> --upload"
else
  echo "  NOTE: No Apple Distribution certificate installed in keychain yet."
  echo "  Built runnable Universal app is ready at: $APP_OUT"
  echo "  Once signed in to Xcode (Settings -> Accounts), run:"
  echo "    ./scripts/release_app_store.sh --team-id <YOUR_TEAM_ID> --upload"
fi

echo "============================================================"
echo " ALL AUTOMATED APP STORE PRE-FLIGHT CHECKS PASSED!"
echo "============================================================"
