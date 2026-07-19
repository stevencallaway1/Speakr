# Speakr — read anything on your Mac, privately

Speakr is a local-first macOS menu bar app that reads almost anything on screen
aloud with high-quality Kokoro neural voices — entirely on your Mac. No
account, no cloud, no API keys, no network use after installation.

Three keyboard-driven actions:

| Action | Default hotkey | What it does |
|---|---|---|
| **Read Selection** | ⌥⎋ | Speaks the text you've selected in any app |
| **Read Window** | ⌥⇧⎋ | Extracts and reads the frontmost window's content |
| **Read Region** | ⌥⌘⎋ | Draw a box anywhere on screen; local OCR reads it — works on images, scanned PDFs, videos, anything |
| Pause / Resume | ⌥P | |
| Stop | ⌥⇧P | |

Also: floating playback controller (prev/next sentence, speed 0.5–3×,
progress), menu bar controls, 11 curated English voices, resume positions for
long reads, and a zero-permission demo.

**Requirements:** Apple Silicon Mac, macOS 14+. ~220 MB disk (the voice model
is bundled). ~600 MB RAM while the model is loaded (freed after 10 min idle).

## Build & run

```bash
./Scripts/fetch-deps.sh   # downloads sherpa-onnx libs + Kokoro model (~180 MB)
swift test                # unit tests
./Scripts/build-app.sh    # builds dist/Speakr.app (ad-hoc signed) + selftest
open dist/Speakr.app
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
(selection → window traversal), with a clipboard-preserving ⌘C fallback and a
ScreenCaptureKit + Apple Vision OCR path for anything else. Speech is Kokoro-82M
(int8) running through sherpa-onnx's C API in-process. Details in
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
