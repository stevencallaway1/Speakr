# Read Anything for Mac — Product Requirements Document

**Product name (working):** Speakr
**Version:** 1.0 (MVP)
**Date:** 2026-07-20
**Status:** Approved for implementation. This document is the source of truth; material deviations must be recorded in the Change Log at the bottom.

---

## 1. Executive summary

Speakr is a local-first macOS menu bar application that reads almost anything on screen aloud using the Kokoro neural TTS model running entirely on-device. Three keyboard-driven actions cover the whole surface of the Mac: read the current selection, read the focused window, and read a user-drawn screen region via OCR. There is no account, no cloud, no API key, and no network use after installation. The app is a native Swift/SwiftUI application; Kokoro runs through the sherpa-onnx ONNX runtime via its C API, bundled inside the app with the model, so users install one .app and nothing else.

Target hardware: Apple Silicon (validated on MacBook Air M3, 16 GB). Target OS: macOS 14+.

## 2. Problem statement

High-quality read-aloud on the Mac is fragmented and mostly cloud-bound. Speechify requires an account and subscription, streams content to servers, and is heavyweight. Apple's built-in Spoken Content is fully local but its workflow is limited (selection only, dated voice UX, no OCR of arbitrary regions). TextSniper does OCR-to-clipboard well but is not a listening product. Nothing combines: (a) modern neural voice quality, (b) full privacy, (c) universal capture (selection + window + OCR region), and (d) a fast keyboard-first workflow.

## 3. Target user

- Knowledge workers who consume long-form text (email, docs, Slack, PDFs) and prefer listening.
- People with dyslexia, low vision, or reading fatigue who need reliable read-aloud everywhere, including in apps with no selectable text.
- Privacy-conscious users who will not send screen content to a cloud service.
- Developers/writers who proof their own text by ear.

Assumed competence: comfortable granting macOS permissions when guided; happy with hotkeys.

## 4. Jobs to be done

1. "When I have text in front of me in any app, I want to press one key and hear it, so I can rest my eyes / multitask."
2. "When an article or email is long, I want the whole thing read from the window without manually selecting it."
3. "When text isn't selectable (image, scanned PDF, video slide, custom UI), I want to draw a box and hear it."
4. "While listening, I want to pause, jump back a sentence, and change speed without hunting for a window."
5. "I want none of this content to leave my machine."

## 5. Product positioning

"The private Speechify." One-line pitch: *Select, press, listen — everything stays on your Mac.* Differentiators: local Kokoro voices approaching cloud quality; OCR fallback that makes coverage effectively universal; single lightweight menu bar app; no subscription.

## 6. Competitive analysis

| Product | Strengths | Weaknesses we exploit |
|---|---|---|
| Speechify (Mac) | Best-in-class voices, floating player, speed ramping | Cloud TTS, account + subscription, heavy Electron-style UX, privacy |
| Apple Spoken Content / "Read & Speak" | Free, local, system-integrated | Selection-only workflow, weaker voices by default, no region OCR, minimal player |
| TextSniper | Excellent region OCR UX (⇧⌘2-style capture), local | OCR→clipboard focus; TTS is an afterthought (system voices), no player/controls |
| NaturalReader | Many voices, document handling | Cloud voices for quality tier, dated UI, account |
| Speech Central | Accessibility focus, queueing | Complex UI, system voices, iOS-first feel |

Workflow lessons adopted: Speechify's persistent mini-player and speed control; TextSniper's crosshair region capture; Apple's "highlight + hotkey" immediacy. Nothing proprietary is copied.

## 7. Core user workflows

**W1 Read selection:** User selects text anywhere → presses ⌥⎋ (default "Read Selection" hotkey) → playback starts within ~1 s; floating controller appears near the menu bar showing the current sentence.

**W2 Read window:** User presses ⌥⇧⎋ → app extracts readable text of the frontmost window via Accessibility, cleans it, and starts reading from the top. If the window yields no accessible text, app offers OCR of the window in one keypress.

**W3 Read region:** User presses ⌥⌘⎋ → screen dims with crosshair cursor → user drags a rectangle → capture + OCR + playback within ~3 s. Esc cancels.

**W4 Control playback:** Space (when controller focused) or menu bar / controller buttons: play/pause, stop, ±sentence, speed 0.5–3.0×, voice picker. Global hotkey ⌥P toggles pause without focusing anything.

**W5 First run:** Onboarding window explains the three actions, requests Accessibility permission (required) and Screen Recording permission (optional, for OCR), and offers a demo that reads a built-in sample immediately.

## 8. Detailed functional requirements

FR1. Global hotkeys (default: Read This ⌃R — routes to selection, then window content; Read Region ⌃⌘R, Pause/Resume ⌥⌘R, Stop ⌃⇧⌘R), each rebindable in Settings via a key-capture control, persisted locally. Conflicting duplicates are rejected with a message. Read Selection and Read Page or Window remain available from the menu bar without a dedicated hotkey now that they're unified behind Read This (see `SPEAKR_PRODUCT_REQUIREMENTS.md` §7.1 and §9 for the routing model).
FR2. Read Selection: obtain selected text via AX `kAXSelectedText` on the focused UI element; if empty/unsupported, fall back to a clipboard-preserving synthetic ⌘C (pasteboard saved and restored, change-count checked, 250 ms timeout). Empty result → HUD message "No text selected."
FR3. Read Window: traverse the AX tree of the frontmost window (depth- and node-capped), collect text from value/title attributes of textual roles, in geometric top-to-bottom, left-to-right order; apply cleanup (§18). If < 40 characters extracted, offer OCR of the window bounds (uses W3 pipeline with the window rect).
FR4. Read Region: full-screen transparent overlay windows on all displays, drag-rectangle with dimming and live size badge; on mouse-up capture that rect with ScreenCaptureKit at native (Retina) scale, run Vision OCR (accurate mode, language auto), assemble text in reading order (§18), speak. Esc or click-without-drag cancels. The overlay excludes itself from capture.
FR5. TTS: Kokoro (multi-lang v1.0, int8) via sherpa-onnx as the default local neural engine, with Apple system voices (AVSpeechSynthesizer) as an automatic fallback and an optional Chatterbox Turbo premium local voice; 15 curated voices exposed across the three engines with friendly display names; playback speed 0.5–4.5× (0.1 steps) applied as Kokoro length-scale (time-stretch-free, pitch-preserving).
FR6. Playback controls: play, pause, resume, stop, next sentence, previous sentence, and a time-based 15-second skip backward/forward, plus media-key and Control Center (Now Playing) integration.
FR7. Floating controller: small non-activating always-on-top panel (420×142 pt) showing current sentence, progress "sentence i / n", queue count, buttons for 15s-back/prev/play-pause/next/15s-forward/stop, a speed menu, and close. Draggable; position persisted. Hidden when idle.
FR8. Menu bar: status item with waveform icon; menu shows playback state, play/pause/stop, the three read actions with their hotkeys, voice submenu, speed submenu, Settings…, Tutorial…, Quit. Icon animates (subtle) while speaking.
FR9. Current-sentence display in controller; sentence-level "highlighting" = the controller display (in-app highlight of the source document is out of scope for MVP; noted in roadmap — cross-app DOM/AX highlighting is not reliably possible).
FR10. Text cleanup per §18 before synthesis.
FR11. Chunking per §19; audio begins before full synthesis (§20).
FR12. Resume position: for texts ≥ 25 sentences, the last position is persisted (keyed by SHA-256 of cleaned text) and offered on re-read of identical content ("Resume from sentence 37?" HUD action); stored locally, max 50 entries LRU.
FR13. Settings window (SwiftUI): Voice (with per-voice "Preview" button), Speed, Hotkeys, Launch at login, Show controller automatically, Reset onboarding, model status, uninstall instructions link.
FR14. Onboarding per §11. Demo mode: "Play sample" button reads bundled sample text with Kokoro; requires no permissions.
FR15. Errors surfaced as transient HUD toasts (non-modal) with a "Fix…" action when a permission is the cause (§26).
FR16. Clean uninstall: Settings → "Uninstall help" shows exact paths; a bundled `uninstall.sh` in the app resources removes Application Support data and preferences; quitting the app removes the login item if enabled.

## 9. Non-functional requirements

- Launch (process start → menu bar ready) < 2 s; model loads lazily on first read or in background 3 s after launch (configurable), never blocking UI.
- Selection → first audio < 1.5 s for ≤ 2 sentences with model warm (M3 Air).
- Region OCR → first audio < 3 s for a typical paragraph region.
- Idle CPU < 0.5 %; idle RSS < 120 MB before model load, < 900 MB with model resident. Model can be unloaded after 10 min idle (default on).
- All synthesis on background queues; UI thread never blocked > 50 ms.
- App size ≤ ~220 MB (dominated by the int8 model).
- Works fully offline.

## 10. Privacy and security requirements

- No network calls at runtime. No telemetry. No analytics SDKs.
- Captured screen images live only in memory; never written to disk; released immediately after OCR.
- Extracted text is never logged. Log statements must not interpolate user content (enforced by convention + review; `os_log` privacy defaults help).
- Resume-position store contains only SHA-256 hashes and sentence indexes — no text.
- Pasteboard fallback restores prior clipboard contents.
- Hardened runtime enabled for release; no entitlements beyond what features need (no network entitlement in sandbox terms; note: app is not App-Sandboxed because global AX reading is incompatible — documented in PRIVACY.md).

## 11. Permissions and onboarding

- **Accessibility** (required for selection/window reading and the ⌘C fallback): onboarding step with `AXIsProcessTrustedWithOptions` prompt + deep link to System Settings pane; live status polling to auto-advance.
- **Screen Recording** (only for region OCR / window OCR): requested lazily the first time the user invokes Read Region, with a pre-prompt explainer; `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`; deep link to pane. The app functions without it (OCR features show a clear "needs permission" state).
- Onboarding = 4 pages: Welcome/what it does → Accessibility → hotkeys cheat-sheet + demo button → done. Re-openable from menu. First-run detection via a settings flag.
- Missing-permission errors always name the permission and offer "Open System Settings".

## 12. User interface and screens

1. **Menu bar menu** (NSMenu, described in FR8).
2. **Floating controller** — NSPanel, `.nonactivatingPanel`, level `.floating`, joins all Spaces; SwiftUI content: sentence text (secondary label style), controls row, thin progress bar. Appears at last position or top-right of the active screen.
3. **Settings window** — SwiftUI `Settings`-style window, tabs: General (voice, speed, behavior), Shortcuts, About/Privacy.
4. **Onboarding window** — 640×480 SwiftUI paged flow.
5. **Region overlay** — borderless windows per screen at `.screenSaver` level; dim (35 % black), clear "marching ants" selection rect, size badge, Esc hint label.
6. **HUD toasts** — small centered-top panel, auto-dismiss 3.5 s.

Visual style: native materials, SF Symbols, system accent color, dark/light automatic. No custom branding beyond an icon.

## 13. Keyboard shortcut system

- Registration via Carbon `RegisterEventHotKey` (no extra permission, works in sandboxless apps, robust across Spaces/full-screen). One handler dispatches by hotkey ID.
- Model: `Hotkey { keyCode: UInt32, modifiers: UInt32 }` per action, stored in settings as JSON.
- Recorder UI: SwiftUI wrapper over an NSView that captures the next keyDown with modifiers; validates against duplicates and bare keys without modifiers (except F-keys).
- Defaults chosen to avoid common conflicts (⌥-based, Escape family).

## 14. Accessibility API extraction strategy

- **Selection:** `AXUIElementCreateSystemWide` → `kAXFocusedUIElementAttribute` → `kAXSelectedTextAttribute`. If that fails: focused element's `kAXSelectedTextRangeAttribute` + `kAXStringForRangeParameterizedAttribute` (helps some editors). If both fail or return empty → clipboard fallback (FR2). Known holdouts (Chromium sometimes, Electron apps, terminals with blocked AX) are exactly why the fallback exists.
- **Window text:** frontmost app via `NSWorkspace.frontmostApplication` → `AXUIElementCreateApplication(pid)` → `kAXFocusedWindowAttribute`. BFS traversal, caps: depth 24, 4 000 nodes visited, 200 ms budget refreshed per 1 000 nodes; collect from roles AXStaticText, AXTextArea, AXTextField, AXLink, AXHeading, AXCell (value/title), skip roles AXMenuBar, AXToolbar, AXTabGroup labels duplicated in content, and elements with zero size or off-window frames. Order collected nodes by frame (rows bucketed by y within tolerance = line height, then x). Deduplicate identical short strings that repeat > 3 times (nav labels).
- Web areas: prefer `AXWebArea` subtree when present (Safari exposes rich AX; Chrome exposes AX when a client is attached — creating the AX observer/attribute reads activates it).
- All AX calls on a utility queue with a watchdog; never on main.

## 15. ScreenCaptureKit capture strategy

- `SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)` → find `SCDisplay` containing the selection rect (per display; a rect is clamped to a single display).
- `SCScreenshotManager.captureImage(contentFilter:configuration:)` with `SCContentFilter(display:excludingWindows:[overlay windows])`; configuration: sourceRect in display points, width/height = points × backingScaleFactor for native-resolution pixels, `capturesAudio` off, color space sRGB.
- One-shot capture only; no `SCStream` kept alive; no continuous capture anywhere in the codebase.
- Multi-display + Retina handled by per-display coordinate conversion (AppKit global coords → display-local points → pixels).

## 16. Apple Vision OCR strategy

- `VNRecognizeTextRequest`, `recognitionLevel = .accurate`, `usesLanguageCorrection = true`, `automaticallyDetectsLanguage = true`, revision latest.
- Results: observations with normalized bounding boxes → convert to image coords → group into lines (already lines) → group lines into blocks/paragraphs: sort by y; new paragraph when vertical gap > 0.8 × median line height or x-indent jump; column detection: if x-histogram shows two disjoint clusters covering > 70 % of lines, split into columns and read left column top-to-bottom first (§18 reading order).
- Confidence < 0.3 candidates dropped. Empty result → HUD "No text found in that area."
- Input `CGImage` released immediately after request completes.

## 17. Kokoro integration strategy

- **Runtime:** sherpa-onnx v1.13.4 prebuilt `osx-arm64-shared` dylibs (`libsherpa-onnx-c-api.dylib`, `libonnxruntime.dylib`), bundled in `Speakr.app/Contents/Frameworks`, loaded via rpath. C API exposed to Swift through a small C shim target (`CSherpaOnnx`) with a module map over `c-api.h`.
- **Model:** `kokoro-int8-multi-lang-v1_1` (model.int8.onnx ≈ 130 MB, voices.bin, tokens.txt, espeak-ng-data, dict, lexicons) bundled in `Contents/Resources/kokoro/` at build time by script. License: Kokoro weights Apache-2.0; sherpa-onnx Apache-2.0; espeak-ng data GPL-3.0 — **espeak-ng note:** sherpa-onnx links espeak-ng (GPL-3.0) into its dylib; distributing the app therefore carries GPL obligations for that component. MVP (unreleased, personal build) accepts this; before public distribution either comply (ship sources/offer) or switch model packaging. Recorded in THIRD_PARTY_LICENSES.md and §30.
- **API use:** `SherpaOnnxOfflineTtsConfig` with `kokoro` sub-config (model, voices, tokens, dataDir, dictDir, lexicon, lengthScale); `SherpaOnnxCreateOfflineTts` once (lazy, background); per-sentence `SherpaOnnxOfflineTtsGenerate(tts, text, speakerId, speed)` → `{samples: [Float], sampleRate}` (24 kHz). Voice = speaker ID index from the model's voice list; speed = 1/lengthScale semantics handled by API's speed param.
- Engine protocol `SpeechEngine { func synthesize(sentence, voice, speed) async throws -> AudioChunk }` with two implementations: `KokoroEngine` and `SystemSpeechEngine` (AVSpeechSynthesizer → PCM via write API) used for instant demo and as automatic fallback if the model fails to load. Engine selection automatic; surfaced in Settings status.
- Memory: single OfflineTts instance ≈ 500–700 MB resident with int8; auto-unload after 10 min idle (destroy + recreate lazily).

## 18. Text cleanup and reading-order strategy

Pure-Swift `TextCleaner` pipeline (unit-tested), applied to all sources:
1. Unicode normalization (NFC), strip zero-width/control chars, normalize quotes/dashes for the tokenizer only where they break sentence splitting.
2. Collapse runs of whitespace; join hard-wrapped lines (a line ending without terminal punctuation followed by a lowercase start merges with next) while preserving paragraph breaks (blank lines).
3. Strip: bare URLs → spoken as the registrable domain ("example.com link"); email headers boilerplate; markdown/HTML artifacts (`*`, `#`, `|`, `>` gutters); code-fence blocks reduced to "(code block skipped)"; emoji runs reduced to at most one.
4. Deduplicate repeated short lines (≤ 4 words appearing ≥ 3 times — nav labels, "Reply", timestamps pattern) when reading windows.
5. Number/abbreviation friendliness is delegated to Kokoro/espeak (it handles numbers well); we expand only a tiny list ("e.g." → "for example", "i.e." → "that is", "vs." → "versus") to protect sentence splitting.
Reading order: AX = geometric sort (§14); OCR = paragraph/column logic (§16); selection = as-is.

## 19. Long-document chunking strategy

- `SentenceSplitter` uses `NLTokenizer(unit: .sentence)` with post-fixes (don't split on the protected abbreviations; split overly long sentences > 400 chars at clause boundaries `; : —` else hard-wrap at 300 with word boundary) → array of `Sentence { text, index }`.
- The playback queue is the sentence array; synthesis pipeline keeps a look-ahead window of 3 sentences synthesized beyond the one playing (bounded memory). A 10 000-sentence text costs only the string storage.

## 20. Audio generation and buffering strategy

- `AVAudioEngine` + `AVAudioPlayerNode`; Kokoro float samples wrapped in `AVAudioPCMBuffer` (mono, 24 kHz float32); engine's mainMixer handles device-rate conversion.
- Producer task synthesizes sentences sequentially into a bounded `AsyncChannel`-style queue (max 3 ahead); consumer schedules buffers on the player node with per-buffer completion callbacks that advance `currentSentenceIndex`.
- First audio latency = synthesis time of sentence 1 only (~0.3–0.8 s warm).
- Pause = `playerNode.pause()`; Resume = `.play()`; Stop = cancel producer, `playerNode.stop()`, reset engine; Skip = stop node, clear scheduled buffers, restart pipeline at target index (re-synthesis of ≤ 3 sentences; cached chunks for the look-ahead window reused when skipping forward by 1).
- Speed changes take effect from the next synthesized sentence (documented behavior); skip-restart applies it immediately.

## 21. Playback state management

`PlaybackController` (single `@MainActor` observable) with state machine: `idle → preparing → playing ⇄ paused → idle`, plus `error`. All UI (menu, controller panel, HUD) observes it. Events: startReading(text, origin), pauseToggle, stop, next, prev, setSpeed, setVoice. Re-entrant hotkey presses while playing: a new read action stops the current session and starts the new one (matches user intent); pause hotkey toggles. State transitions logged (state names only, never content).

## 22. Local storage design

- `UserDefaults` (suite standard): settings struct encoded as JSON under one key (`speakr.settings.v1`) — voice, speed, hotkeys, flags. Versioned for migration.
- `~/Library/Application Support/Speakr/positions.json` — resume store: `[ { sha256, sentenceIndex, sentenceCount, updatedAt } ]`, LRU-capped 50.
- Nothing else touches disk. No caches of audio or text.

## 23. Chosen technical architecture

**Decision: Native Swift 6 / SwiftUI + AppKit menu bar app, built with Swift Package Manager, with Kokoro via bundled sherpa-onnx C dylibs.**

Rationale vs. alternatives:
- *Swift + MLX (mlx-audio Kokoro):* attractive, but Swift Kokoro-on-MLX ports are young; G2P (phonemization) quality and packaging are weaker than sherpa-onnx's mature espeak-ng pipeline. Higher risk, similar performance.
- *Bundled Python runtime:* +300 MB, brittle signing/notarization, slow start, violates "no separate deps" spirit. Rejected.
- *Core ML conversion:* Kokoro's istft/complex ops convert poorly; weeks of risk. Rejected.
- *Tauri/Electron:* wrong tool — the hard parts (AX, SCK, hotkeys, panels) are native; a webview adds memory and packaging cost with no benefit. Rejected.
- *Helper process:* unnecessary — the C API is in-process and stable; one process simplifies lifecycle and IPC away.
- *SPM vs .xcodeproj:* SPM keeps the project fully text-based and agent/CI-friendly; a script assembles the .app bundle (Info.plist, frameworks, resources, codesign). Xcode can still open the package for debugging.

Performance expectation on M3: Kokoro int8 ≈ real-time factor 3–8× faster than realtime per sentence on CPU; well within targets.

## 24. Repository structure

```
Speakr/
├── Package.swift
├── Sources/
│   ├── SpeakrCore/            # pure logic, no AppKit: TextCleaner, SentenceSplitter,
│   │                          #  Chunking, Settings model, Hotkey model, ResumeStore,
│   │                          #  OCRLayout (paragraph/column ordering), PlaybackState
│   ├── CSherpaOnnx/           # C module wrapping Vendor/sherpa-onnx/include/c-api.h
│   └── Speakr/                # the app: main, StatusBarController, HotkeyManager,
│       │                      #  AXReader, SelectionReader, RegionSelector,
│       │                      #  ScreenCapturer, OCREngine, KokoroEngine,
│       │                      #  SystemSpeechEngine, AudioPlayer, PlaybackController,
│       │                      #  FloatingController, SettingsView, OnboardingView, HUD
│       └── Resources/         # sample text, uninstall.sh
├── Tests/SpeakrCoreTests/
├── Scripts/fetch-deps.sh      # downloads sherpa-onnx libs + Kokoro model into Vendor/
├── Scripts/build-app.sh       # swift build → assemble Speakr.app (plist, dylibs, model, sign)
├── Scripts/package.sh         # DMG/zip + notarization steps (requires Dev ID)
├── Vendor/                    # (gitignored) sherpa-onnx/, kokoro-int8-multi-lang-v1_1/
├── READ_ANYTHING_MAC_PRD.md  ARCHITECTURE.md  PRIVACY.md  TESTING.md
├── BUILD_AND_RELEASE.md  THIRD_PARTY_LICENSES.md  CHANGELOG.md  README.md
```

## 25. Data flow diagrams

```mermaid
flowchart LR
  HK[Global hotkey] --> D{Action}
  D -->|Selection| AXS[AX selected text] -->|empty| CB[Clipboard fallback ⌘C]
  D -->|Window| AXW[AX window traversal] -->|too little text| ROCR
  D -->|Region| OV[Overlay drag rect] --> SCK[ScreenCaptureKit one-shot] --> ROCR[Vision OCR + layout]
  AXS --> CL[TextCleaner]
  CB --> CL
  AXW --> CL
  ROCR --> CL
  CL --> SS[SentenceSplitter] --> PC[PlaybackController]
  PC --> SYN[Kokoro synth producer<br/>lookahead 3] --> BUF[PCM buffer queue] --> AE[AVAudioEngine] --> SPK((Speaker))
  PC --> UI[Menu bar + Floating controller + HUD]
```

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> preparing: startReading
  preparing --> playing: first buffer scheduled
  preparing --> error: extraction/synthesis failed
  playing --> paused: pauseToggle
  paused --> playing: pauseToggle
  playing --> playing: next/prev (pipeline restart)
  playing --> idle: stop / finished
  paused --> idle: stop
  error --> idle: dismissed
```

## 26. Error states

| Condition | Behavior |
|---|---|
| Accessibility not granted | HUD "Speakr needs Accessibility permission to read selections" + Open System Settings button; onboarding step re-shown from menu |
| Screen Recording not granted | Pre-prompt on first region use; if denied, HUD with settings link; region action disabled-with-explanation, not silent |
| Empty selection | HUD "No text selected" |
| Window yields no text | HUD offering "Read window with OCR instead?" (if SR granted) |
| OCR finds nothing | HUD "No text found in that area" |
| Model missing/corrupt | Automatic fallback to system voice + persistent Settings warning with re-check |
| Model load OOM/failure | Same fallback; error state logged (no content) |
| Audio device change mid-playback | Engine restart, resume at current sentence |
| Hotkey registration conflict | Settings inline error; action left unbound rather than silently broken |

## 27. Testing strategy

- **Unit (XCTest, `swift test`):** TextCleaner (URLs, dedup, wraps, emoji), SentenceSplitter (abbreviations, long-sentence split), OCRLayout ordering (synthetic boxes: two columns, indents), ResumeStore LRU + hashing, Settings codec/migration, Hotkey validation.
- **Integration (build machine, headless-safe):** Kokoro engine smoke test behind env flag `SPEAKR_MODEL_DIR` — synthesizes a sentence, asserts sample count > 0 and RMS > threshold. Audio pipeline test writes to a file-render engine.
- **UI/manual:** permission-dependent flows cannot be automated reliably in CI; TESTING.md defines the full manual matrix (all §"Required testing scenarios" items) with steps and expected results.
- Every PR-equivalent change: `swift test` + `build-app.sh` must pass.

## 28. Performance benchmarks (targets)

| Metric | Target | Method |
|---|---|---|
| Cold launch → menu bar ready | < 2 s | manual + os_signpost |
| Selection → first audio (warm model, ≤ 2 sentences) | < 1.5 s | signpost |
| Region OCR → first audio | < 3 s | signpost |
| Model load (lazy) | < 4 s | signpost |
| Idle CPU | < 0.5 % | Activity Monitor 5-min sample |
| RSS idle / loaded | < 120 MB / < 900 MB | footprint tool |
| Skip latency | < 300 ms | signpost |

## 29. Packaging, signing, and notarization

- `build-app.sh`: `swift build -c release` → assemble `dist/Speakr.app` (Info.plist with LSUIElement, usage strings; copy dylibs to Frameworks with `install_name_tool` rpath fixes; copy model to Resources; `codesign --force --deep --options runtime` with ad-hoc identity by default, `SIGN_ID` env for Developer ID).
- `package.sh`: zip (ditto) → `xcrun notarytool submit --wait` → `stapler` (requires Developer ID credentials; documented, cannot run without them).
- First-launch Gatekeeper note for ad-hoc builds documented in README.

## 30. Licensing considerations

- sherpa-onnx: Apache-2.0. onnxruntime: MIT. Kokoro model weights: Apache-2.0 (hexgrad/Kokoro-82M). Vision/SCK/AVFoundation: OS frameworks.
- **espeak-ng data & code (inside sherpa-onnx TTS build): GPL-3.0.** Consequence: public binary distribution requires GPL compliance for that component (source offer; GPL's terms extend to the combined sherpa-onnx dylib, which is open source anyway — the practical obligation is attribution + source links, but legal review advised before commercial distribution). Fully documented in THIRD_PARTY_LICENSES.md.
- No other third-party code is bundled.

## 31. Risks and mitigations

| Risk | Mitigation |
|---|---|
| AX selection unreadable in some apps (Electron, terminals) | Clipboard fallback (FR2); window OCR fallback |
| Chrome AX tree inactive until client attaches | First AX read activates it; retry once after 150 ms |
| Kokoro int8 quality/voice artifacts | Curated voice list; fp16/full model swap is a build-script flag |
| Memory pressure on 16 GB | int8 model, single instance, idle auto-unload, bounded lookahead |
| sherpa-onnx dylib notarization quirks | Re-sign dylibs with our identity in build script (standard practice) |
| GPL (espeak-ng) in distribution | Documented; acceptable pre-release; revisit before public release |
| SPM cannot express dylib bundling | Bundling handled by build script (proven pattern) |
| macOS 26 API drift (SCK) | Use stable SCScreenshotManager APIs (macOS 14+) |

## 32. MVP acceptance criteria

1. `swift test` passes; `Scripts/build-app.sh` produces a launchable Speakr.app.
2. Menu bar icon appears < 2 s after launch; no Dock icon.
3. Read Selection works in Safari, Notes, VS Code (via AX or clipboard fallback) with Kokoro audio.
4. Read Window produces sensible speech for a Safari article page.
5. Read Region OCR-reads a screenshot region of an image containing text.
6. All five default hotkeys work and are rebindable; bindings persist across restart.
7. Pause/resume/stop/next/prev function during a ≥ 20-sentence read.
8. Voice and speed changes function and persist.
9. Both permissions have onboarding + recovery paths; app never crashes when a permission is missing.
10. Demo sample plays with zero permissions granted.
11. No network connections at runtime (verifiable with Little Snitch/nettop).
12. Resume offer appears for a long text re-read after restart.

## 33. Future roadmap

v1.1: in-page sentence highlighting where AX allows (Safari), word-level timing via Kokoro durations, clipboard-watch reading mode, PDF-file drag-and-drop reading. v1.2: more languages (model already multi-lang), pronunciation dictionary, audio export. v2: optional MLX backend, Shortcuts actions, App Intents.

## 34. Detailed implementation plan

Phases (each ends green: builds + tests pass):
**P1 Foundation** — Package.swift, SpeakrCore with TextCleaner/SentenceSplitter/Settings/ResumeStore/OCRLayout + tests; fetch-deps script.
**P2 App shell** — app target, LSUIElement status item, menus, Settings persistence, HUD, launch-at-login.
**P3 Hotkeys + AX** — Carbon hotkeys + recorder UI; AX permission flow; SelectionReader (AX + clipboard fallback); WindowReader traversal.
**P4 TTS + audio** — CSherpaOnnx module, KokoroEngine, SystemSpeechEngine, AudioPlayer, PlaybackController pipeline, floating controller.
**P5 OCR** — region overlay, ScreenCapturer, OCREngine + layout, SR permission flow, window-OCR fallback.
**P6 Polish** — onboarding, demo, resume store wiring, idle unload, error matrix, animated icon.
**P7 Ship** — build-app.sh hardening, package.sh, all docs, manual test pass, perf validation, final report.

## 35. Ordered engineering task list

1. `Package.swift` with 3 targets + test target; `.gitignore` (Vendor/, .build/, dist/).
2. SpeakrCore: `Hotkey`, `AppSettings` (+JSON codec), `VoiceCatalog`.
3. SpeakrCore: `TextCleaner` + tests.
4. SpeakrCore: `SentenceSplitter` + tests.
5. SpeakrCore: `OCRLayout` (line→paragraph/column ordering over abstract boxes) + tests.
6. SpeakrCore: `ResumeStore` + tests.
7. App: `SpeakrApp` main, `StatusBarController`, menu, HUD panel.
8. App: `SettingsStore` (UserDefaults-backed observable) + Settings window (General tab).
9. App: `HotkeyManager` (Carbon) + Shortcuts tab with recorder.
10. App: `PermissionManager` (AX + SR status/request/deep-links).
11. App: `SelectionReader` (AX primary, pasteboard fallback).
12. App: `WindowReader` (AX traversal + geometric ordering).
13. CSherpaOnnx target over Vendor headers; link + rpath plumbing in build script.
14. App: `KokoroEngine` (lazy load, synthesize, unload timer), `SystemSpeechEngine`.
15. App: `AudioPlayer` (engine/player node, buffer scheduling, seek/skip support).
16. App: `PlaybackController` (state machine, producer pipeline, origin tracking).
17. App: `FloatingControllerPanel` + SwiftUI content, position persistence.
18. App: `RegionSelector` overlay windows + `ScreenCapturer` (SCK) + `OCREngine` (Vision) + layout wiring.
19. Window-OCR fallback path; empty-result HUDs.
20. Onboarding window + demo mode + first-run flag.
21. Resume-position wiring (hash, offer HUD, save on stop/finish).
22. Error matrix pass (§26), audio-device-change handling.
23. Integration smoke test for Kokoro (env-gated); audio render test.
24. `build-app.sh` (assemble, sign) + `package.sh`; app icon.
25. Docs: ARCHITECTURE, PRIVACY, TESTING, BUILD_AND_RELEASE, THIRD_PARTY_LICENSES, README, CHANGELOG, uninstall.sh.
26. Full manual test matrix; perf signposts; fixes; final report.

---

## Change log (PRD deviations)

- **2026-07-20 — Model changed from kokoro-int8-multi-lang-v1_1 to kokoro-int8-multi-lang-v1_0.** Inspection showed v1.1 is the Chinese-focused variant (Kokoro-82M-v1.1-zh) with a different, smaller English voice set. v1.0 provides the documented 53-speaker set (af_heart, af_bella, am_michael, bf_emma, bm_george, …) with a verified speaker-ID mapping from the sherpa-onnx voice-packing script. Size is comparable (132 MB int8).
