#!/usr/bin/env bash
# build-app.sh now copies Packaging/Speakr-Info.plist directly, so this is a
# repair tool for pre-existing bundles (e.g. one built before that change,
# or one whose plist was overwritten some other way) — safe to re-run anytime.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="${1:-"$ROOT_DIR/dist/Speakr.app"}"
SOURCE_PLIST="$ROOT_DIR/Packaging/Speakr-Info.plist"
TARGET_PLIST="$APP_PATH/Contents/Info.plist"

if [[ ! -d "$APP_PATH/Contents" ]]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

install -m 0644 "$SOURCE_PLIST" "$TARGET_PLIST"
/usr/bin/plutil -lint "$TARGET_PLIST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$APP_PATH" >/dev/null 2>&1 || true
/usr/bin/open -Ra "$APP_PATH" >/dev/null 2>&1 || true

echo "Installed packaging metadata for $APP_PATH"
