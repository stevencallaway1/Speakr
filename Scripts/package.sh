#!/bin/bash
# Packages dist/Speakr.app into a distributable zip and (optionally)
# notarizes it. Notarization requires a Developer ID identity and an App
# Store Connect API key / app-specific password:
#
#   SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./Scripts/build-app.sh
#   NOTARY_PROFILE=my-profile ./Scripts/package.sh
#
# (create the keychain profile once with:
#   xcrun notarytool store-credentials my-profile --apple-id you@example.com \
#     --team-id TEAMID --password app-specific-password)
set -euo pipefail
cd "$(dirname "$0")/.."

APP=dist/Speakr.app

[ -d "$APP" ] || { echo "Build the app first: Scripts/build-app.sh" >&2; exit 1; }

VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
ZIP="dist/Speakr-${VERSION}.zip"

echo "==> Zipping"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
du -sh "$ZIP"

if [ -n "${NOTARY_PROFILE:-}" ]; then
  echo "==> Notarizing (profile: $NOTARY_PROFILE)"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "==> Stapling"
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Notarized and stapled: $ZIP"
else
  echo "Skipped notarization (set NOTARY_PROFILE to enable)."
  echo "Ad-hoc builds show a Gatekeeper warning on other Macs."
  echo "On macOS 15 and later, use System Settings → Privacy & Security → Open Anyway."
  echo "Or run: xattr -dr com.apple.quarantine Speakr.app"
fi
