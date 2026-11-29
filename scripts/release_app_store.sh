#!/usr/bin/env bash
set -euo pipefail

# One-command Mac App Store signed archive, validation, and upload script.
# Usage:
#   ./scripts/release_app_store.sh --team-id ABCDE12345 [--bundle-id com.yourco.summon] [--upload]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TEAM_ID=""
BUNDLE_ID=""
DO_UPLOAD=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --team-id) TEAM_ID="$2"; shift 2 ;;
    --bundle-id) BUNDLE_ID="$2"; shift 2 ;;
    --upload) DO_UPLOAD=true; shift ;;
    -h|--help)
      echo "Usage: $0 --team-id <APPLE_TEAM_ID> [--bundle-id <BUNDLE_ID>] [--upload]"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

if [[ -z "$TEAM_ID" ]]; then
  echo "Error: --team-id <APPLE_TEAM_ID> is required."
  echo "Find your Team ID at https://developer.apple.com/account -> Membership details."
  exit 1
fi

ARCHIVE_PATH="$ROOT_DIR/build/Summon-AppStore.xcarchive"
EXPORT_DIR="$ROOT_DIR/build/AppStoreExport"
LOCAL_EXPORT_PLIST="$ROOT_DIR/AppStore/ExportOptions.local.plist"

echo "[1/4] Regenerating Xcode project and running Release tests..."
xcodegen generate
xcodebuild -project Summon.xcodeproj \
  -scheme Summon \
  -configuration Release \
  -destination 'platform=macOS' \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  ENABLE_TESTABILITY=YES \
  ONLY_ACTIVE_ARCH=YES \
  test

echo "[2/4] Archiving signed Universal Release bundle (arm64 + x86_64) with Hardened Runtime..."
rm -rf "$ARCHIVE_PATH" "$EXPORT_DIR"
EXTRA_ARGS=(DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic)
if [[ -n "$BUNDLE_ID" ]]; then
  EXTRA_ARGS+=(PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID")
fi

xcodebuild -project Summon.xcodeproj \
  -scheme Summon \
  -configuration Release \
  archive \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  "${EXTRA_ARGS[@]}"

echo "Verifying expanded macOS App Group entitlement (${TEAM_ID}.com.summon.shared)..."
codesign -d --entitlements :- "$ARCHIVE_PATH/Products/Applications/Summon.app" 2>&1 | grep -q "${TEAM_ID}.com.summon.shared"
echo "  Verified App Group: ${TEAM_ID}.com.summon.shared"

echo "[3/4] Generating local ExportOptions plist..."
sed "s/YOUR_APPLE_TEAM_ID/$TEAM_ID/g" "$ROOT_DIR/AppStore/ExportOptions-AppStore.plist" > "$LOCAL_EXPORT_PLIST"
if [[ "$DO_UPLOAD" == false ]]; then
  /usr/libexec/PlistBuddy -c "Set :destination export" "$LOCAL_EXPORT_PLIST"
fi

echo "[4/4] Exporting / Uploading to App Store Connect..."
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$LOCAL_EXPORT_PLIST" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates

rm -f "$LOCAL_EXPORT_PLIST"
echo "Done! Archive: $ARCHIVE_PATH"
if [[ "$DO_UPLOAD" == true ]]; then
  echo "Uploaded to App Store Connect. Open https://appstoreconnect.apple.com to attach metadata & submit."
else
  echo "Exported signed Mac App Store package in: $EXPORT_DIR"
  echo "Re-run with --upload to upload directly to App Store Connect."
fi
