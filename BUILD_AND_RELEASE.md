# Build & Release

## Prerequisites
- Apple Silicon Mac, macOS 14+, Xcode 15+ command line tools (`swift` in PATH)
- ~1 GB free disk for Vendor/ + build products
- Network only for the one-time `fetch-deps.sh`

## Build

```bash
./Scripts/fetch-deps.sh    # one-time: sherpa-onnx v1.13.4 dylibs (arm64) +
                           # kokoro-int8-multi-lang-v1_0 model, from official
                           # k2-fsa GitHub releases; re-signs dylibs ad-hoc
swift test                 # unit tests (must be green)
./Scripts/build-app.sh     # release build → dist/Speakr.app, signed,
                           # verified, Kokoro selftest run in-bundle
```

`build-app.sh` details: SPM release binaries → bundle assembly (Info.plist with
`LSUIElement`, `speakr-bridge` next to `Speakr` in `MacOS/`, dylibs into
`Frameworks/`, model into `Resources/kokoro/`) → `install_name_tool` rpath
fixes → codesign (dylibs, then `speakr-bridge`, then the app) → `--selftest`
and `--bridge-selftest` from inside the bundle.

CI (`.github/workflows/ci.yml`) validates pull requests and non-documentation
pushes to `main`, and can be triggered manually. Installable app and extension
zips are uploaded only on `main` and manual runs (kept 5 days). The walkthrough
video is optional via the manual `include_demo` input. See TESTING.md.

## Speakr for Chrome

```bash
cd Extension
npm ci
npm run build              # → dist/ (load unpacked, or zip for the Web Store)
npm test && npm run test:e2e
```

The manifest's `key` fixes the extension ID (`jiplihbdkoaamkgganhcogapcipmchne`)
that `speakr-bridge` allows. A Chrome Web Store listing gets its own ID: set
`BridgeIdentity.extensionID` (`Sources/SpeakrBridgeProtocol/BridgePaths.swift`)
to it before publishing; the host check and the registered host manifest's
`allowed_origins` both follow it.

Signing modes:
- **Default (ad-hoc `-`):** for local use. No hardened runtime (mixed ad-hoc
  signatures fail library validation). Other Macs block the first launch;
  allow it in System Settings → Privacy & Security → **Open Anyway**
  (right-click→Open no longer works on macOS 15+).
- **Developer ID:** `SIGN_ID="Developer ID Application: Name (TEAMID)"
  ./Scripts/build-app.sh` — enables hardened runtime, required for
  notarization.

## Package & notarize

```bash
./Scripts/package.sh                          # zip only
NOTARY_PROFILE=my-profile ./Scripts/package.sh  # zip + notarize + staple
```

Store credentials once:
`xcrun notarytool store-credentials my-profile --apple-id … --team-id … --password <app-specific>`

Requires a paid Apple Developer account; cannot be automated without those
credentials.

## Release checklist

Public distribution waits for the v1.5 criteria in [ROADMAP.md](ROADMAP.md) and
for approval before any paid account, certificate, or store listing.

1. [ ] CI green on the release commit (both jobs)
2. [ ] `./Scripts/build-app.sh` completes incl. both selftests
3. [ ] v1.3 Mac acceptance session in TESTING.md recorded, then the manual
       matrix executed on a clean user account before public release
4. [ ] Idle CPU/RSS within targets (Activity Monitor, 5 min)
5. [ ] `nettop -p Speakr` shows zero connections through a full workflow
       (`speakr-bridge` too, while reading from Chrome)
6. [ ] Version bumped in `Packaging/Speakr-Info.plist` and, for the extension,
       `Extension/static/manifest.json` and `Extension/package.json`
7. [ ] CHANGELOG.md updated
8. [ ] Developer ID build + notarization (v1.5, and only after approval)
9. [ ] Fresh-Mac install test: unzip, open, onboarding, all three read actions
10. [ ] THIRD_PARTY_LICENSES.md reviewed (espeak-ng GPL note) before public
        distribution

## Known build environment quirks

- Folders synced by a file provider (iCloud Drive Documents) intermittently
  re-add `com.apple.FinderInfo` xattrs; `build-app.sh` clears and retries.
  Building from a non-synced path avoids it entirely.
- The prebuilt sherpa-onnx dylibs must be re-signed locally (fetch script does
  this) or macOS kills the process with "Code Signature Invalid".
