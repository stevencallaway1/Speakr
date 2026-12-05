# Changelog

## 1.3.0 — 2026-12-05

Speakr for Chrome, and builds in the cloud.

- Added **Speakr for Chrome** (`Extension/`), a Manifest V3 extension that
  reads the page in the page: it extracts the article (skipping navigation,
  sidebars, footers, code and hidden text) or the selection, highlights the
  current sentence and word with the CSS Custom Highlight API, and shows a
  floating player with play/pause, previous/next sentence, speed 0.5–4.5×, a
  voice-source switch and Alt+click to jump. Toolbar button or Alt+Shift+R to
  read or pause, Alt+Shift+S to stop, and a context menu.
- Three voice sources, with automatic fallback to Chrome voices at the same
  sentence when one is unavailable or fails: Chrome voices; the **Speakr app**
  (Kokoro/Apple/Chatterbox voices, local, with word timing estimated from each
  sentence's audio); and **Speechify** with your own API key, with word
  highlighting from Speechify's speech marks (`simba-3.5`, `simba-3.2`,
  `simba-3.0`).
- Added the **browser companion** to the app: `speakr-bridge`, a native
  messaging host bundled in `Speakr.app/Contents/MacOS`, relays between Chrome
  and a new local socket served by the app (`BrowserBridge`). Off by default;
  Settings → General → Browser companion registers the host with Chrome,
  Chrome Beta/Canary, Chromium, Brave, Edge, Arc and Vivaldi and shows the
  connection status. The host only answers the extension's fixed ID, the
  socket is user-only, and the host launches Speakr in the background when a
  read needs it. `uninstall.sh` removes the registrations.
- `PlaybackController` can read an externally segmented sentence list as given
  (so indices match the page's highlights) and reports each sentence's start
  with its synthesized duration. Browser reads use the normal pipeline, so the
  floating controller, media keys and Now Playing work for them, and they never
  write resume positions.
- **Read This** (⌃R) with a Chromium browser in front and nothing selected now
  asks Speakr for Chrome to read the tab in place, falling through to the
  window extractors if it can't within 1.5 s. With nothing playing in the app,
  the pause and stop hotkeys control the page reader.
- Added `--bridge-selftest`: runs the bundled host against the app's socket
  with Kokoro synthesis; `build-app.sh` and CI run it alongside `--selftest`.
- Added GitHub Actions CI: a macOS job (build, unit tests, both self-tests,
  signed app bundle uploaded as an artifact) and an extension job (lint,
  typecheck, unit tests, `speakr-bridge` build and tests on Linux, Playwright
  browser tests against a mock Speechify API, a fake native host and the real
  host, a recorded walkthrough video, and the extension zip as artifacts).
- Added document import fixture tests (TXT, Markdown, PDF, scanned PDF and
  image OCR, EPUB spine order, DOCX, corrupt archives), generated at test time.
  TESTING.md now marks every manual row as covered by CI or needing a Mac.
- No dependency changes: sherpa-onnx stays at v1.13.4 and the Kokoro model is
  unchanged. The app itself still makes no network requests.

## 1.2.0 — 2026-08-08

Unified "Read This" routing and dependable long-form playback.

- Added `StructuredReadItem`, a typed block model (title, heading, paragraph,
  list item, quote, code, table cell, image description, footnote, caption,
  pause) that every extractor now produces, with confidence scoring,
  extraction warnings, a source locator, and a privacy classification.
- Added content-preference-aware speech flattening (`speakableText`), wired to
  new Settings → Reading controls: include code blocks, footnotes, image
  descriptions, read bylines, and URL handling (domain-only / skip / full).
- Replaced the separate Read Selection and Read Window hotkeys with one
  **Read This** (`⌃R`) that routes through an ordered priority table:
  explicit selection first, then the focused text element, then the window's
  main content, then the whole window — each scored for confidence before
  being read automatically.
- Added an honest chooser window: when nothing is confident enough, Speakr
  shows up to three labeled previews with an estimated duration each, plus a
  one-click escape to Read Region, instead of reading uncontrolled UI text.
- Added a character cap on automatic window reads (default 20,000, adjustable
  in Settings), with a "Read All" confirmation above the cap.
- Added secure-field detection: Speakr now refuses to read or capture text
  when the focused element is a password field.
- Read Selection and Read Page or Window remain on the menu bar without a
  dedicated hotkey, for forcing a specific source.
- Hardened long-form playback: skip/seek/speed changes no longer restart the
  `AVAudioEngine` (only a genuine output-device change does); inter-sentence
  silence dropped from 220 ms to 100 ms with a longer pause at paragraph
  breaks; added time-based 15-second skip backward/forward; added adaptive
  lookahead that widens the synthesis buffer when synthesis runs slower than
  realtime; sleep now pauses and saves position instead of risking a mid-sleep
  restart.
- Added media-key and Control Center (Now Playing) integration: play/pause,
  stop, 15-second skip, and next/previous paragraph.
- Added a local-only Diagnostics tab in Settings: successful first-attempt
  read rate, median time to first audio, underrun and voice-fallback counts,
  and extraction success by source — counts and durations only, never text.
- `build-app.sh` now copies the canonical `Packaging/Speakr-Info.plist`
  directly instead of a minimal inline plist, so Services and document-type
  registration no longer require a separate install step after every build.
  `package.sh` now reads the app version from the built bundle instead of a
  hardcoded string.
- Settings version bumped to 6; a custom Read Selection binding carries
  forward onto Read This, and the retired Read Window binding is dropped.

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
