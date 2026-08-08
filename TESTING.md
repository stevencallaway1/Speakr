# Speakr Testing

## Automated

```bash
swift test                 # unit tests: TextCleaner, SentenceSplitter,
                           # OCRLayout, AppSettings/Hotkey, ResumeStore,
                           # StructuredReadItem, ConfidenceScorer, RouteDecider,
                           # DurationEstimator, SentenceTimeline, PlaybackMetrics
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

### Read This routing (⌃R)
| Case | Steps | Expected | Status |
|---|---|---|---|
| Safari, selection present | Select article paragraph → ⌃R | Reads exactly the selection, not the whole page; controller appears | ⬜ |
| Chrome, selection present | Same | Same (AX or clipboard fallback) | ⬜ |
| Apple Notes, no selection | Focus a note, ⌃R | Reads the note body via the focused/main-content candidate | ⬜ |
| VS Code, selection present | Select code/comment → ⌃R | Reads (clipboard fallback likely) | ⬜ |
| Finder (low-confidence target) | ⌃R with no selection | Chooser window appears with up to three previews + "Read Region Instead" | ⬜ |
| Empty selection, idle | ⌃R with nothing selected and no usable window text | HUD or chooser, never a hard failure with no next step | ⬜ |
| Clipboard preservation | Copy an image, select text, ⌃R | After reading starts, ⌘V still pastes the image | ⬜ |
| Password field focused | Focus a secure text field, ⌃R | HUD "This app does not allow Speakr to capture this content"; nothing spoken | ⬜ |
| Already reading, new selection made | Start a read, select different text, ⌃R | Replaces the current item with the new selection | ⬜ |
| Already reading, no new selection | Press ⌃R again mid-read | Toggles pause/resume | ⬜ |
| Very large window (>20,000 chars) | Focus a huge document window, ⌃R | HUD offers "Read All" instead of reading immediately | ⬜ |

### Read Selection / Read Page or Window (menu only, no hotkey)
| Case | Expected | Status |
|---|---|---|
| Menu → Read Selection with a selection | Reads exactly the selection | ⬜ |
| Menu → Read Page or Window, Safari article | Body text read top-to-bottom; repeated nav labels deduped | ⬜ |
| Menu → Read Page or Window, Slack | Focused channel messages read; channel-list noise minimal | ⬜ |
| Menu → Read Page or Window, Preview PDF | Text extracted (AX) or OCR fallback offer | ⬜ |
| Menu → Read Page or Window, no accessible text (e.g. Finder icon view) | HUD explains; OCR fallback if SR granted | ⬜ |

### Region OCR (⌃⌘R)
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
| 20+ sentence read: pause/resume/stop/next/prev | All function; no audible gap > 150 ms between sentences | ⬜ |
| Skip forward/back 15 seconds (menu, mini player, media key) | Lands within one sentence of the target time | ⬜ |
| Rapid pause/resume mashing | No stuck state, no double audio, no engine restart click | ⬜ |
| Repeated ⌃R presses | Each press restarts with new content; no overlap | ⬜ |
| Change voice mid-read | Restarts current sentence in new voice, no engine restart click | ⬜ |
| Change speed mid-read | Applies from current sentence, no engine restart click | ⬜ |
| Long article (100+ sentences) | Playback starts before full synthesis; steady | ⬜ |
| Unplug/plug headphones mid-read | Resumes at current sentence on new device | ⬜ |
| Mac sleeps mid-read | Pauses and saves position before sleeping; stays paused on wake | ⬜ |
| Unplug headphones while paused | Stays paused — does not silently resume | ⬜ |
| Media keys / Control Center | Play/pause, stop, skip ±15s, next/previous paragraph all work; title and elapsed time shown | ⬜ |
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
