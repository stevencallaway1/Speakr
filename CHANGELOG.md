# Changelog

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
