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

`build-app.sh` details: SPM release binary → bundle assembly (Info.plist with
`LSUIElement`, dylibs into `Frameworks/`, model into `Resources/kokoro/`) →
`install_name_tool` rpath fixes → codesign → `--selftest`.

Signing modes:
- **Default (ad-hoc `-`):** for local use. No hardened runtime (mixed ad-hoc
  signatures fail library validation). Other Macs will need right-click→Open.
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

1. [ ] `swift test` green (41 tests)
2. [ ] `./Scripts/build-app.sh` completes incl. selftest
3. [ ] Manual test matrix in TESTING.md executed on a clean user account
4. [ ] Idle CPU/RSS within targets (Activity Monitor, 5 min)
5. [ ] `nettop -p Speakr` shows zero connections through a full workflow
6. [ ] Version bumped in `build-app.sh` Info.plist + `package.sh` zip name
7. [ ] CHANGELOG.md updated
8. [ ] Developer ID build + notarization (release only)
9. [ ] Fresh-Mac install test: unzip, open, onboarding, all three read actions
10. [ ] THIRD_PARTY_LICENSES.md reviewed (espeak-ng GPL note) before public
        distribution

## Known build environment quirks

- Folders synced by a file provider (iCloud Drive Documents) intermittently
  re-add `com.apple.FinderInfo` xattrs; `build-app.sh` clears and retries.
  Building from a non-synced path avoids it entirely.
- The prebuilt sherpa-onnx dylibs must be re-signed locally (fetch script does
  this) or macOS kills the process with "Code Signature Invalid".
