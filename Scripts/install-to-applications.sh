#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_APP="${1:-"$ROOT_DIR/dist/finish-unzipped/Speakr.app"}"
TARGET_APP="/Applications/Speakr.app"

if [[ ! -d "$SOURCE_APP/Contents" ]]; then
  echo "Speakr app not found: $SOURCE_APP" >&2
  exit 1
fi

/usr/bin/codesign --verify --deep --strict "$SOURCE_APP"

/usr/bin/osascript -e 'tell application "Speakr" to quit' >/dev/null 2>&1 || true

if [[ -d "$TARGET_APP" ]]; then
  /bin/mv "$TARGET_APP" "$TARGET_APP.previous.$(/bin/date +%Y%m%d%H%M%S)"
fi

/usr/bin/ditto "$SOURCE_APP" "$TARGET_APP"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$TARGET_APP" >/dev/null
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$TARGET_APP" >/dev/null 2>&1 || true

echo "Installed Speakr to $TARGET_APP"
echo "Open Speakr from Applications. Restore any requested permission in System Settings > Privacy & Security."
