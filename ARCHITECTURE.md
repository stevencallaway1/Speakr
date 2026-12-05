# Speakr Architecture

Native Swift 6 / SwiftUI + AppKit menu bar app built with Swift Package
Manager. One process; no embedded runtimes, no webviews. The one helper is
`speakr-bridge`, a tiny native messaging host that Chrome (not Speakr) starts
for the optional browser companion. See PRD
§23 for the decision rationale versus MLX, bundled Python, Core ML, and
Tauri/Electron.

## Targets

| Target | Purpose |
|---|---|
| `SpeakrCore` | Pure logic, no AppKit: `TextCleaner`, `SentenceSplitter`, `OCRLayout`, `AppSettings`/`Hotkey` models, `VoiceCatalog`, `ResumeStore`, playback types. Fully unit-tested. |
| `CSherpaOnnx` | C shim exposing the vendored sherpa-onnx `c-api.h` to Swift. Implementation is the bundled dylib. |
| `Speakr` | The app: UI, permissions, extraction, capture, OCR, TTS, audio, and the browser companion's socket server (`BrowserBridge`). |
| `SpeakrBridgeProtocol` | Browser companion protocol shared by the app and the host: message types (`ToApp`/`FromApp`), length-prefixed framing, Unix-socket helpers, native host manifest. Foundation only; builds and is tested on Linux too. |
| `speakr-bridge` | Chrome's native messaging host for Speakr for Chrome. Relays frames between Chrome's stdio and the app's socket, launches Speakr on demand. |

The Chrome extension is a separate TypeScript project in `Extension/` (see
[its README](Extension/README.md)); it shares only the wire protocol.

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

## Browser companion (1.3)

```
Speakr for Chrome (MV3 extension)
  content script: extract article → text map → sentences → player + highlights
  service worker: Reader ─► engine (chrome.tts | Speechify API | Speakr app)
        │  chrome.runtime.connectNative("com.speakr.bridge")
        ▼  stdio, 4-byte little-endian length + JSON (Chrome's format)
speakr-bridge  (Speakr.app/Contents/MacOS; checks the caller's extension ID)
        │  same frames, unchanged
        ▼  ~/Library/Application Support/Speakr/bridge.sock (0600, peer uid checked)
BrowserBridge (app) ─► PlaybackController.startBrowserSession
        ◄─ sentence N started (+ audio duration), state, finished, ended, error
```

- **Shared sentence indices.** The extension segments the page and sends the
  sentence list; the app speaks it as given (no re-splitting) and reports
  "sentence N started" with that sentence's synthesized duration. The page
  highlights sentence N and estimates word timing from the duration, since
  Kokoro has no word timings.
- **The app stays in charge of audio.** Browser sessions go through the normal
  pipeline, so the floating controller, media keys and Now Playing work, and a
  read started anywhere else ends the browser session (`ended: replaced`).
  Browser sessions never write resume positions.
- **Read This routing.** `SourceRouter` step 2: no selection + a Chromium
  browser frontmost + extension connected → the app sends a `read-page`
  command and waits up to 1.5 s for `command-result`; anything else falls
  through to the window extractors. With nothing playing in the app, the pause
  and stop hotkeys are sent to the extension as commands too.
- **Lifecycle.** Chrome starts `speakr-bridge` when the extension connects and
  ends it when the extension disconnects. The host polls for the app's socket,
  reports `link connected/unavailable`, replays the extension's hello when the
  app comes up, and on a play request with the app closed runs
  `open -g -b com.speakr.app` and queues requests for up to 8 s.
- **Registration.** Turning on Settings → Browser companion writes
  `com.speakr.bridge.json` (pointing at the bundled host, allowing only the
  extension's fixed ID) into the `NativeMessagingHosts` folder of Chrome and
  each installed Chromium browser, and opens the socket. It is rewritten at
  every launch so it follows the app if it moves. Turning it off removes both.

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
  index, LRU 50). With the browser companion on, also the socket
  `bridge.sock` in the same folder and one host manifest per Chromium browser.
  Nothing else touches disk.

## Bundle layout (built by `Scripts/build-app.sh`)

```
Speakr.app/Contents/
├── MacOS/Speakr                 # SPM release binary (@rpath → ../Frameworks)
├── MacOS/speakr-bridge          # native messaging host for Speakr for Chrome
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

No continuous capture, no cross-app in-document highlighting from the app (not
reliably possible via public API; in Chrome the extension does it in the page
instead), no network code paths in the app at all. The extension's Speechify
engine is the only network path in the project, opt-in and off the Mac app.
