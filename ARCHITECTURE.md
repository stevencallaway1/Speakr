# Speakr Architecture

Native Swift 6 / SwiftUI + AppKit menu bar app built with Swift Package
Manager. One process; no helpers, no embedded runtimes, no webviews. See PRD
§23 for the decision rationale versus MLX, bundled Python, Core ML, and
Tauri/Electron.

## Targets

| Target | Purpose |
|---|---|
| `SpeakrCore` | Pure logic, no AppKit: `TextCleaner`, `SentenceSplitter`, `OCRLayout`, `AppSettings`/`Hotkey` models, `VoiceCatalog`, `ResumeStore`, playback types. Fully unit-tested. |
| `CSherpaOnnx` | C shim exposing the vendored sherpa-onnx `c-api.h` to Swift. Implementation is the bundled dylib. |
| `Speakr` | The app: UI, permissions, extraction, capture, OCR, TTS, audio. |

## Data flow

```
hotkey ─► SelectionReader (AX kAXSelectedText → range attr → clipboard-preserving ⌘C)
       ─► WindowReader   (AX tree BFS, depth 24 / 4000 nodes → geometric ordering)
       ─► RegionSelector (overlay drag) ─► ScreenCapturer (SCK one-shot)
                                        ─► OCREngine (Vision .accurate) ─► OCRLayout
                     │
                     ▼
        TextCleaner ─► SentenceSplitter ─► PlaybackController
                     │
        producer Task (main-actor, synthesis detached, lookahead 3)
                     ▼
        KokoroEngine (sherpa-onnx C API, serialized queue, lazy load,
                      10-min idle auto-unload)  — or SystemSpeechEngine fallback
                     ▼
        AudioPlayer (AVAudioEngine + AVAudioPlayerNode, 24 kHz mono float,
                     .dataPlayedBack callbacks advance the sentence index)
                     ▼
        UI: StatusBarController · FloatingController (NSPanel) · HUD toasts
```

## Key design points

- **Playback pipeline.** `PlaybackController` (`@MainActor`) runs a producer
  task that synthesizes sentence-by-sentence with a bounded lookahead of 3
  buffers (`inFlight` counter decremented by playback completions). First audio
  latency = synthesis time of sentence one. Skip/speed/voice changes cancel the
  producer, bump the `AudioPlayer` generation token (invalidating stale
  completion callbacks), and restart at the target sentence.
- **Generation tokens.** Every scheduled buffer carries the generation it was
  scheduled under; `reset()` increments it, so late completions from a
  cancelled session can't corrupt state.
- **Engine fallback.** If Kokoro is missing or fails on the first sentence, the
  session transparently restarts on `SystemSpeechEngine`
  (AVSpeechSynthesizer.write → PCM) with a HUD notice. The demo works with zero
  permissions and no model.
- **Hotkeys.** Carbon `RegisterEventHotKey` — needs no extra permission, works
  across Spaces/full-screen. IDs map to `HotkeyAction`; conflicts are rejected
  in the recorder UI.
- **AX ordering.** Window text fragments are boxes (AX frames are already
  top-left-origin global coords), ordered by the same `OCRLayout` row/paragraph/
  column logic used for Vision output.
- **Capture.** One-shot `SCScreenshotManager.captureImage` with per-display
  coordinate conversion (AppKit bottom-left → CG top-left → display-local ×
  backing scale). Overlay windows are dismissed 120 ms before capture. No
  `SCStream` is ever kept alive.
- **Memory.** int8 model ≈ 600 MB resident when loaded; `KokoroEngine` destroys
  the OfflineTts after 10 min idle (setting, default on) and reloads lazily
  (~2.5 s).
- **Persistence.** One JSON blob in `UserDefaults` (settings, tolerant decode)
  plus `~/Library/Application Support/Speakr/positions.json` (SHA-256 → sentence
  index, LRU 50). Nothing else touches disk.

## Bundle layout (built by `Scripts/build-app.sh`)

```
Speakr.app/Contents/
├── MacOS/Speakr                 # SPM release binary (@rpath → ../Frameworks)
├── Frameworks/libsherpa-onnx-c-api.dylib, libonnxruntime.1.27.0.dylib
├── Resources/kokoro/            # model.int8.onnx, voices.bin, tokens.txt,
│                                # espeak-ng-data, dict, lexicons
├── Resources/Speakr_Speakr.bundle  # sample text
└── Resources/uninstall.sh
```

`install_name_tool` rewrites the binary's dylib reference to `@rpath` and adds
`@executable_path/../Frameworks`; the c-api dylib gets `@loader_path` for
onnxruntime. Ad-hoc signing omits the hardened runtime (library validation
would reject mixed ad-hoc signatures); Developer ID signing enables it.

## Deliberate omissions (PRD non-goals)

No continuous capture, no cross-app in-document highlighting (not reliably
possible via public API), no network code paths at all.
