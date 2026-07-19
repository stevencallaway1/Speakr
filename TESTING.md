# Speakr Testing

## Automated

```bash
swift test                 # 41 unit tests: TextCleaner, SentenceSplitter,
                           # OCRLayout, AppSettings/Hotkey, ResumeStore
./Scripts/build-app.sh     # ends with a Kokoro integration selftest:
                           # synthesizes a sentence in-bundle, checks duration,
                           # sample rate and RMS energy
```

Dev-tree selftest without bundling:

```bash
swift build
SPEAKR_MODEL_DIR="$PWD/Vendor/kokoro-int8-multi-lang-v1_0" \
DYLD_LIBRARY_PATH="$PWD/Vendor/sherpa-onnx/lib" ./.build/debug/Speakr --selftest
```

Both must pass before any commit is considered green.

## Manual test matrix

macOS permission-dependent behavior cannot run headless; execute this matrix on
a real machine before release. ✅ = verified on MacBook Air M3 / macOS 26.6
during development; ⬜ = needs a pass on the release build.

### Selection reading (⌥⎋)
| Case | Steps | Expected | Status |
|---|---|---|---|
| Safari | Select article paragraph → hotkey | Speech starts < 1.5 s warm; controller appears | ⬜ |
| Chrome | Same | Same (AX or clipboard fallback) | ⬜ |
| Apple Notes | Select note text | Reads | ⬜ |
| Word (or Pages) | Select paragraph | Reads | ⬜ |
| VS Code | Select code/comment | Reads (clipboard fallback likely) | ⬜ |
| Empty selection | Hotkey with nothing selected | HUD "No text selected"; clipboard unchanged | ⬜ |
| Clipboard preservation | Copy an image, select text, hotkey | After reading starts, ⌘V still pastes the image | ⬜ |

### Window reading (⌥⇧⎋)
| Case | Expected | Status |
|---|---|---|
| Safari article page | Body text read top-to-bottom; repeated nav labels deduped | ⬜ |
| Slack | Focused channel messages read; channel-list noise minimal | ⬜ |
| Preview PDF | Text extracted (AX) or OCR fallback offer | ⬜ |
| Window with no text (e.g. Finder icon view) | HUD explains; OCR fallback if SR granted | ⬜ |

### Region OCR (⌥⌘⎋)
| Case | Expected | Status |
|---|---|---|
| Text inside an image | Speech < 3 s | ⬜ |
| Scanned PDF page region | Correct order, paragraphs respected | ⬜ |
| Custom UI (e.g. game/menus) | Visible text read | ⬜ |
| Two-column layout | Left column fully before right | (unit-tested logic) ⬜ |
| Esc during drag | Overlay dismissed, nothing read | ⬜ |
| Click without drag | Cancels | ⬜ |
| Second display / Retina | Correct region captured on both | ⬜ |

### Permissions
| Case | Expected | Status |
|---|---|---|
| AX missing → selection/window | HUD names permission + "Open System Settings" button | ⬜ |
| SR missing → region | System prompt triggered + HUD with settings link; no crash | ⬜ |
| Revoke AX while running | Next action shows HUD; no crash | ⬜ |

### Playback
| Case | Expected | Status |
|---|---|---|
| 20+ sentence read: pause/resume/stop/next/prev | All function; skips ≤ 300 ms | ⬜ |
| Rapid pause/resume mashing | No stuck state, no double audio | ⬜ |
| Repeated read-hotkey presses | Each press restarts with new content; no overlap | ⬜ |
| Change voice mid-read | Restarts current sentence in new voice | ⬜ |
| Change speed mid-read | Applies from current sentence | ⬜ |
| Long article (100+ sentences) | Playback starts before full synthesis; steady | ⬜ |
| Unplug/plug headphones mid-read | Resumes at current sentence on new device | ⬜ |
| Quit & relaunch, re-read same long text | "Resuming from sentence N" offer | ⬜ |
| Offline (Wi-Fi off) | Everything above still works | ⬜ |

### App behavior
| Case | Expected | Status |
|---|---|---|
| Launch | Menu bar icon < 2 s; no Dock icon | ✅ |
| Idle | < 0.5 % CPU, < 120 MB before model load | ✅ (0 % / 57 MB) |
| Model idle unload | RSS drops ~10 min after last read | ⬜ |
| Demo with zero permissions | Plays sample via Kokoro | ⬜ |
| Kokoro selftest in bundle | Passes | ✅ |
| Hotkey rebinding | Recorder captures combo; rejects conflicts & bare keys; persists | ⬜ |
| Uninstall script | Removes Application Support + defaults | ⬜ |

## Performance benchmarks (targets from PRD §28)

Measured via the selftest + Activity Monitor; record results per release:

| Metric | Target | 1.0.0 measured |
|---|---|---|
| Launch → menu bar | < 2 s | ~1 s |
| Model load (lazy) | < 4 s | ~2.5 s |
| Warm synthesis, 1 sentence | < 1.5 s | ~0.3–0.6 s (selftest: 1.65 s audio in 2.65 s cold incl. load) |
| Idle CPU / RSS | < 0.5 % / < 120 MB | 0 % / 57 MB |
