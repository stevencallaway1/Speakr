# Changelog

## 1.1.0 — 2026-07-22

Read-anything expansion.

- Added shared content intake with replace/enqueue behavior for selection,
  clipboard, Services, files, images, and imported documents.
- Added PDF, TXT, Markdown, EPUB, DOCX, PNG, JPEG, HEIC, and TIFF import paths.
  PDFs use PDFKit text extraction with OCR fallback for scanned/empty pages;
  images use local Vision OCR.
- Added explicit `Open File...`, `Add File to Queue...`, and
  `Read Image/Screenshot...` menu commands.
- Reworked the floating controller into a compact mini player with source title,
  queue count, progress, playback controls, and speeds up to 4.5x.
- Added optional clipboard-watch mode, off by default for privacy.
- Added macOS Services provider metadata for `Read with Speakr`, accepting
  selected text and supported Finder file URLs.
- Added Finder document metadata and open-file handling for supported documents
  and images.
- Added local EPUB and DOCX archive importers.
- Added Apple system voices to the voice picker and made Apple Premium Ava the
  default when available, with old default installs migrated forward.
- Changed default global shortcuts to a more reliable Option-R family:
  `⌃⌥R`, `⌃⌥⇧R`, `⌃⌥⌘R`, `⌥⌘R`, and `⌃⌥⇧⌘R`.
- Changed the main Read Selection shortcut again to `⌃R` after real-world
  testing showed a single-modifier shortcut is easier and more reliable than
  `⌥R` on this Mac.
- Added an installer script that places the current signed app at
  `/Applications/Speakr.app` and registers its macOS metadata.
- Added optional Chatterbox Turbo premium local voice integration through a
  local Python sidecar runtime in Application Support.
- Added package metadata installer and refreshed signed local finish artifact.

## 1.0.0 — 2026-07-20

Initial release.

- Read Selection (⌥⎋): Accessibility selection extraction with
  clipboard-preserving ⌘C fallback
- Read Window (⌥⇧⎋): AX tree traversal with geometric reading order,
  nav-label dedup, OCR fallback for windows without accessible text
- Read Region (⌥⌘⎋): multi-display drag-select overlay → ScreenCaptureKit
  one-shot capture → Apple Vision OCR with paragraph/column reading order
- Kokoro-82M (int8, multi-lang v1.0) local TTS via sherpa-onnx v1.13.4;
  11 curated English voices; system-voice automatic fallback and demo mode
- Streaming playback: sentence pipeline with 3-sentence lookahead, first audio
  before full synthesis; pause/resume/stop/next/previous; speed 0.5–3.0×
- Floating non-activating controller with current sentence + progress;
  menu bar menu with full controls
- Configurable global hotkeys (Carbon), conflict detection, recorder UI
- Resume positions for long texts (SHA-256 keyed, content-free, LRU 50)
- Onboarding tutorial, permission flows with recovery HUDs, model idle
  auto-unload (10 min), launch-at-login option, uninstall script
- 41 unit tests + bundled Kokoro integration selftest

### PRD deviations
- Model switched from kokoro-int8-multi-lang-v1_1 to v1_0 (v1.1 is the
  zh-focused variant; v1.0 has the documented 53-voice set) — PRD change log
  entry 2026-07-20.
- Ad-hoc builds sign without the hardened runtime (library-validation
  incompatibility with mixed ad-hoc signatures); Developer ID builds enable it.
