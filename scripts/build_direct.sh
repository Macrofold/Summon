#!/usr/bin/env bash
set -euo pipefail

# Builds the non-sandboxed Direct / Local Universal Release bundle with native Auto-Paste (⌘V via Accessibility).
# The Mac App Store build (`build/Summon.app`) stays 100% App-Sandboxed with zero Accessibility symbols.
#
# Usage:
#   ./scripts/build_direct.sh                       # Unsigned local dev build (falls back to Application Support/Summon)
#   ./scripts/build_direct.sh --team-id ABCDE12345  # Signed unified App Group build (shares storage with signed Summon.app)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TEAM_ID=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --team-id) TEAM_ID="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--team-id <APPLE_TEAM_ID>]"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

ARCHIVE_PATH="$ROOT_DIR/build/SummonDirect.xcarchive"
APP_OUT="$ROOT_DIR/build/Summon Direct.app"

echo "[1/3] Regenerating Xcode project via xcodegen..."
xcodegen generate

rm -rf "$ARCHIVE_PATH"
mkdir -p "$ROOT_DIR/build"

if [[ -n "$TEAM_ID" ]]; then
  echo "[2/3] Archiving SIGNED Direct Universal Release binary (Team: $TEAM_ID, Unified App Group + Auto-Paste)..."
  SIGN_ARGS=(
    DEVELOPMENT_TEAM="$TEAM_ID"
    CODE_SIGN_STYLE=Automatic
    SUMMON_ENTITLEMENTS_FILE=Summon/Resources/SummonDirect.entitlements
    -allowProvisioningUpdates
  )
else
  echo "[2/3] Archiving UNSIGNED Direct Universal Release binary (arm64 + x86_64, Auto-Paste enabled)..."
  SIGN_ARGS=(
    CODE_SIGNING_ALLOWED=YES
    CODE_SIGN_IDENTITY="-"
    SUMMON_ENTITLEMENTS_FILE=Summon/Resources/SummonDirect.unsigned.entitlements
  )
fi

xcodebuild -project Summon.xcodeproj \
  -scheme SummonDirect \
  -configuration Release \
  archive \
  -archivePath "$ARCHIVE_PATH" \
  "${SIGN_ARGS[@]}" | grep -E "(\*\* ARCHIVE|error:)"

rm -rf "$APP_OUT"
cp -R "$ARCHIVE_PATH/Products/Applications/Summon Direct.app" "$APP_OUT"

echo "[3/3] Auditing Direct bundle..."
BIN="$APP_OUT/Contents/MacOS/Summon Direct"
lipo -info "$BIN"
ENTS="$(codesign -d --entitlements :- "$APP_OUT" 2>&1)"
echo "$ENTS" | grep -qE "(<false/>|\[Bool\] false)"
if [[ -n "$TEAM_ID" ]]; then
  echo "$ENTS" | grep -q "${TEAM_ID}.com.summon.shared"
  PLIST_GROUP="$(/usr/libexec/PlistBuddy -c 'Print :SummonAppGroupIdentifier' "$APP_OUT/Contents/Info.plist")"
  if [[ "$PLIST_GROUP" != "${TEAM_ID}.com.summon.shared" ]]; then
    echo "ERROR: Expected Info.plist SummonAppGroupIdentifier=${TEAM_ID}.com.summon.shared, got '$PLIST_GROUP'"
    exit 1
  fi
  echo "  Entitlements: Signed Direct build verified (App Group ${TEAM_ID}.com.summon.shared + Auto-Paste enabled)"
else
  echo "  Entitlements: Non-sandboxed unsigned Direct build verified (Auto-Paste CGEvent enabled)"
fi
echo "  Ready to run: $APP_OUT"
