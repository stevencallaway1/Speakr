# Speakr — read anything on your Mac, privately

Speakr is a local-first macOS menu bar app that reads almost anything on screen
aloud with high-quality Kokoro neural voices — entirely on your Mac. No
account, no cloud, no API keys, no network use after installation.

Start with the [Speakr roadmap](ROADMAP.md) for the desired experience, current gaps and build order. See [project state](PROJECT_STATE.md) for the next action.

One shortcut does the deciding — **Read This** routes to whichever extractor
fits what's in front of you: your current selection first, then the
frontmost window's focused text or main content, falling back to an honest
chooser (rather than reading uncontrolled UI text) when nothing is confident
enough. Region reading stays a separate, explicit action.

Keyboard-driven actions:

| Action | Default hotkey | What it does |
|---|---|---|
| **Read This** | ⌃R | Routes to the best source: selection, then window content; offers a chooser when unsure. While reading, toggles pause/resume, or reads a fresh selection if you just made one. |
| **Read Region** | ⌃⌘R | Draw a box anywhere on screen; local OCR reads it — works on images, scanned PDFs, videos, anything |
| Pause / Resume | ⌥⌘R | Toggles playback |
| Stop | ⌃⇧⌘R | Stops playback |

Read Selection and Read Page or Window remain available from the menu bar
without their own shortcuts, for when you want to force a specific source.

Also: PDF, TXT, Markdown, EPUB, DOCX, PNG, JPEG, HEIC, and TIFF imports;
drag/drop and Finder Open With support; macOS Services; optional clipboard-watch
mode; a compact floating mini player with queue/progress controls and a
15-second skip; media-key and Control Center (Now Playing) integration; speed
0.5–4.5×; Apple system voices, curated Kokoro voices, optional Chatterbox premium
local voices; resume positions for long reads; a local-only Diagnostics panel;
and a zero-permission demo.

## Speakr for Chrome (new in 1.3)

A companion Chrome extension in [`Extension/`](Extension/README.md) reads the
page you're on *in the page*: the current sentence and word are highlighted
as they're spoken, with a floating player (play/pause, skip, speed, voice
source) and Alt+click to jump to any sentence. Three voice sources:

- **Chrome voices**: use voices Chrome reports as offline, when available.
- **Speakr app (local)**: the Mac app's Kokoro and Apple voices, through a
  small native messaging host (`speakr-bridge`) bundled inside `Speakr.app`.
  Text never leaves your Mac. Turn on Settings → General → **Browser
  companion** to connect it.
- **Speechify**: Speechify's voices with your own API key, entered on the
  extension's options page. Word highlighting comes from Speechify's speech
  marks. This is the only path that sends text off your Mac, and only when you
  choose it.

With the extension connected, **Read This** (⌃R) with Chrome (or Brave, Edge,
Arc, Vivaldi, Chromium) in front reads the tab in place with highlighting
instead of capturing the window, and the pause and stop hotkeys control the
page reader.

**Requirements:** Apple Silicon Mac, macOS 14+. ~220 MB disk (the voice model
is bundled). ~600 MB RAM while the model is loaded (freed after 10 min idle).

## Build & run

```bash
./Scripts/fetch-deps.sh   # downloads sherpa-onnx libs + Kokoro model (~180 MB)
swift test                # unit tests
./Scripts/build-app.sh    # builds dist/Speakr.app (ad-hoc signed) + selftest
./Scripts/install-packaging-metadata.sh dist/Speakr.app
open dist/Speakr.app
```

Optional premium local Chatterbox Turbo voice:

```bash
./Scripts/install-chatterbox-runtime.sh
# then save a permitted 5-10 second WAV reference clip at:
# ~/Library/Application Support/Speakr/Chatterbox/reference.wav
```

Grant **Accessibility** for selections and windows, and **Screen Recording**
for region OCR. Use **Restore Access** from a blocked shortcut or Speakr
Settings to open the relevant macOS pane. If an enabled entry still fails after
an update, remove it in System Settings, add **Speakr.app** from Applications,
enable it, then quit and reopen Speakr. The menu bar demo needs no permissions.

Dev loop without bundling:

```bash
swift build
SPEAKR_MODEL_DIR="$PWD/Vendor/kokoro-int8-multi-lang-v1_0" \
DYLD_LIBRARY_PATH="$PWD/Vendor/sherpa-onnx/lib" ./.build/debug/Speakr
```

`--selftest` synthesizes one sentence with Kokoro and exits; `--bridge-selftest`
runs the browser companion end to end (the bundled `speakr-bridge` talking to
the app's socket, with Kokoro synthesis, no audio). Both are run by the build
script and CI as integration checks.

## Builds from CI

GitHub Actions (`.github/workflows/ci.yml`) validates pull requests and
non-documentation pushes to `main`, so nothing needs a local toolchain.
Installable artifacts are uploaded on `main` and manual runs (kept 5 days),
not on pull requests. Root Markdown and `Extension/README.md`-only pushes
to `main` skip CI. A manual run can include the optional walkthrough video:

| Artifact | Contents |
|---|---|
| `Speakr-app` | `Speakr.zip`: the signed (ad-hoc) app bundle, self-tests passed |
| `Speakr-extension` | `speakr-extension.zip`: unzip and **Load unpacked** in `chrome://extensions` (Developer mode) |
| `Speakr-extension-demo` | Optional: select `include_demo` when running CI manually; kept 3 days |

The app is ad-hoc signed and not notarized, so macOS blocks the first launch
with "Apple could not verify "Speakr" is free of malware". Click **Done**
(not Move to Trash), then open System Settings → Privacy & Security, scroll to
"Speakr was blocked to protect your Mac", click **Open Anyway** and confirm.
If a managed Mac blocks the app, its administrator controls whether it can
run. Developer ID signing and notarization, which remove this step,
are in [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md).

## How it works

Native Swift/SwiftUI. Text comes from the macOS Accessibility API
(selection → window traversal), file/document importers, macOS Services, Finder
file opens, optional clipboard watch, and a ScreenCaptureKit + Apple Vision OCR
path for anything else. Speech is Kokoro-82M (int8) running through sherpa-onnx's
C API in-process. Details in
[ARCHITECTURE.md](ARCHITECTURE.md); privacy guarantees in [PRIVACY.md](PRIVACY.md);
full product spec in [READ_ANYTHING_MAC_PRD.md](READ_ANYTHING_MAC_PRD.md).

## Privacy, in one paragraph

Screen capture and text extraction happen only when you press a hotkey — never
continuously. Captures live in memory and are discarded after OCR. Extracted
text is never logged or written to disk; the resume feature stores only SHA-256
hashes. The app makes zero network requests at runtime. The browser companion
talks to the extension over a local socket only your user account can open.
The extension sends text to Speechify only if you choose Speechify voices and
add your own key. See [PRIVACY.md](PRIVACY.md).

## Uninstall

Quit Speakr, delete `Speakr.app`, then run the bundled
`Speakr.app/Contents/Resources/uninstall.sh` (or manually remove
`~/Library/Application Support/Speakr` and `defaults delete com.speakr.app`).
The script also removes the browser companion's registration
(`NativeMessagingHosts/com.speakr.bridge.json` in each Chromium browser's
folder). Remove Speakr for Chrome from `chrome://extensions`.

## License notes

Speakr bundles sherpa-onnx (Apache-2.0), onnxruntime (MIT), Kokoro-82M weights
(Apache-2.0), and espeak-ng data (GPL-3.0 — see
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) before redistributing
binaries).
