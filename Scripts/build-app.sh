#!/bin/bash
# Builds dist/Speakr.app: release binary + bundled sherpa-onnx dylibs +
# Kokoro model + Info.plist, then codesigns (ad-hoc by default; set SIGN_ID
# to a "Developer ID Application: …" identity for distribution).
set -euo pipefail
cd "$(dirname "$0")/.."

MODEL_DIR=Vendor/kokoro-int8-multi-lang-v1_0
SHERPA=Vendor/sherpa-onnx
# Assemble outside the repo: file-provider-synced folders (iCloud Documents)
# re-add FinderInfo xattrs asynchronously, which breaks codesign.
STAGE="$(mktemp -d /tmp/speakr-build.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Speakr.app"
FINAL=dist/Speakr.app
SIGN_ID="${SIGN_ID:--}"

if [ ! -d "$MODEL_DIR" ] || [ ! -d "$SHERPA" ]; then
  echo "Dependencies missing — run Scripts/fetch-deps.sh first" >&2
  exit 1
fi

echo "==> swift build -c release"
swift build -c release

echo "==> Assembling in $STAGE"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources/kokoro"

cp .build/release/Speakr "$APP/Contents/MacOS/Speakr"

# SPM resource bundle (sample text etc.)
if [ -d .build/release/Speakr_Speakr.bundle ]; then
  cp -R .build/release/Speakr_Speakr.bundle "$APP/Contents/Resources/"
fi

# Dylibs
cp "$SHERPA/lib/libsherpa-onnx-c-api.dylib" "$APP/Contents/Frameworks/"
cp "$SHERPA/lib/libonnxruntime.1.27.0.dylib" "$APP/Contents/Frameworks/"
ln -sf libonnxruntime.1.27.0.dylib "$APP/Contents/Frameworks/libonnxruntime.dylib"

# Model + all its data files
cp -R "$MODEL_DIR/." "$APP/Contents/Resources/kokoro/"
rm -f "$APP/Contents/Resources/kokoro/README.md"

# Uninstall helper
cp Scripts/uninstall.sh "$APP/Contents/Resources/uninstall.sh"
chmod +x "$APP/Contents/Resources/uninstall.sh"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Speakr</string>
    <key>CFBundleIdentifier</key><string>com.speakr.app</string>
    <key>CFBundleName</key><string>Speakr</string>
    <key>CFBundleDisplayName</key><string>Speakr</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHumanReadableCopyright</key><string>Local-first text to speech. No data leaves this Mac.</string>
    <key>NSAppleEventsUsageDescription</key><string>Speakr uses accessibility features to read the text you select.</string>
</dict>
PLIST

# Fix the binary's link references to point inside the bundle.
echo "==> Fixing install names"
BIN="$APP/Contents/MacOS/Speakr"
# The c-api dylib may be referenced by its install name or a plain name.
for ref in $(otool -L "$BIN" | awk '/sherpa-onnx-c-api/ {print $1}'); do
  install_name_tool -change "$ref" "@rpath/libsherpa-onnx-c-api.dylib" "$BIN"
done
install_name_tool -add_rpath "@executable_path/../Frameworks" "$BIN" 2>/dev/null || true
# c-api dylib references onnxruntime relative to @rpath already; give the
# dylib an rpath to its own directory.
install_name_tool -add_rpath "@loader_path" "$APP/Contents/Frameworks/libsherpa-onnx-c-api.dylib" 2>/dev/null || true

echo "==> Codesigning (identity: $SIGN_ID)"
# Hardened runtime requires all libraries signed by the same team, which
# ad-hoc signatures can't satisfy. Enable it only for real identities
# (required for notarization); ad-hoc dev builds sign without it.
RUNTIME_FLAGS=""
if [ "$SIGN_ID" != "-" ]; then
  RUNTIME_FLAGS="--options runtime"
fi

# Strip extended attributes (FinderInfo/provenance) that break codesign.
# Folders synced by a file provider (iCloud Drive etc.) re-add FinderInfo
# asynchronously, so clear right before signing and retry once on failure.
xattr -cr "$APP"
codesign --force $RUNTIME_FLAGS -s "$SIGN_ID" "$APP/Contents/Frameworks/libonnxruntime.1.27.0.dylib"
codesign --force $RUNTIME_FLAGS -s "$SIGN_ID" "$APP/Contents/Frameworks/libsherpa-onnx-c-api.dylib"
xattr -cr "$APP"
codesign --force $RUNTIME_FLAGS -s "$SIGN_ID" "$APP" || {
  sleep 1
  xattr -cr "$APP"
  codesign --force $RUNTIME_FLAGS -s "$SIGN_ID" "$APP"
}

echo "==> Verifying"
codesign --verify --deep "$APP"
"$APP/Contents/MacOS/Speakr" --selftest

mkdir -p dist
rm -rf "$FINAL"
mv "$APP" "$FINAL"
echo "Built $FINAL"
du -sh "$FINAL"
