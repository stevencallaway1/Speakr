# Speakr — read anything on your Mac, privately

Speakr is a local-first macOS menu bar app that reads almost anything on screen
aloud with high-quality Kokoro neural voices — entirely on your Mac. No
account, no cloud, no API keys, no network use after installation.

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

First run: grant **Accessibility** (required for reading selections/windows)
and, if you use region reading, **Screen Recording**. The built-in tutorial
walks through both. Try the demo from the menu bar — it needs no permissions.

Dev loop without bundling:

```bash
swift build
SPEAKR_MODEL_DIR="$PWD/Vendor/kokoro-int8-multi-lang-v1_0" \
DYLD_LIBRARY_PATH="$PWD/Vendor/sherpa-onnx/lib" ./.build/debug/Speakr
```

`--selftest` synthesizes one sentence with Kokoro and exits — used by the
build script as an integration check.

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
hashes. The app makes zero network requests at runtime. See
[PRIVACY.md](PRIVACY.md).

## Uninstall

Quit Speakr, delete `Speakr.app`, then run the bundled
`Speakr.app/Contents/Resources/uninstall.sh` (or manually remove
`~/Library/Application Support/Speakr` and `defaults delete com.speakr.app`).

## License notes

Speakr bundles sherpa-onnx (Apache-2.0), onnxruntime (MIT), Kokoro-82M weights
(Apache-2.0), and espeak-ng data (GPL-3.0 — see
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) before redistributing
binaries).
