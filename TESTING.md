# Speakr Testing

## Automated

Every push to `main` or a `cursor/**` branch runs `.github/workflows/ci.yml`
on GitHub's Apple Silicon macOS runners:

```bash
./Scripts/fetch-deps.sh    # cached between runs
swift build
swift test                 # 139 tests: SpeakrCoreTests (TextCleaner,
                           # SentenceSplitter, OCRLayout, AppSettings/Hotkey,
                           # ResumeStore, StructuredReadItem, ConfidenceScorer,
                           # RouteDecider, DurationEstimator, SentenceTimeline,
                           # PlaybackMetrics) and SpeakrTests (document import
                           # fixtures: TXT, Markdown, PDF, scanned PDF via OCR,
                           # image OCR, EPUB, DOCX, corrupt archives)
./.build/debug/Speakr --selftest   # dev-tree Kokoro selftest
./Scripts/build-app.sh     # ends with the in-bundle Kokoro selftest:
                           # synthesizes a sentence, checks duration,
                           # sample rate and RMS energy
```

The signed `Speakr.app` from each run is uploaded as the `Speakr-app`
artifact (zip, kept 14 days).

The document fixtures are generated at test time (`Tests/SpeakrTests/Fixtures.swift`),
so the repository carries no binary test files.

Dev-tree selftest without bundling:

```bash
swift build
SPEAKR_MODEL_DIR="$PWD/Vendor/kokoro-int8-multi-lang-v1_0" \
DYLD_LIBRARY_PATH="$PWD/Vendor/sherpa-onnx/lib" ./.build/debug/Speakr --selftest
```

All of the above must pass before any commit is considered green.

## Manual test matrix

macOS permission-dependent behavior cannot run headless; execute this matrix on
a real machine before release.

Status key:
- **CI**: covered automatically on every push (see Automated above).
- **Mac**: needs a pass on a real Mac. Hosted runners cannot grant
  Accessibility or Screen Recording, press global hotkeys, or listen to audio.
- ✅ after the status: verified on MacBook Air M3 / macOS 26.6 during development.

### Read This routing (⌃R)
| Case | Steps | Expected | Status |
|---|---|---|---|
| Safari, selection present | Select article paragraph → ⌃R | Reads exactly the selection, not the whole page; controller appears | Mac |
| Chrome, selection present | Same | Same (AX or clipboard fallback) | Mac |
| Apple Notes, no selection | Focus a note, ⌃R | Reads the note body via the focused/main-content candidate | Mac |
| VS Code, selection present | Select code/comment → ⌃R | Reads (clipboard fallback likely) | Mac |
| Finder (low-confidence target) | ⌃R with no selection | Chooser window appears with up to three previews + "Read Region Instead" | Mac |
| Empty selection, idle | ⌃R with nothing selected and no usable window text | HUD or chooser, never a hard failure with no next step | Mac |
| Clipboard preservation | Copy an image, select text, ⌃R | After reading starts, ⌘V still pastes the image | Mac |
| Password field focused | Focus a secure text field, ⌃R | HUD "This app does not allow Speakr to capture this content"; nothing spoken | Mac |
| Already reading, new selection made | Start a read, select different text, ⌃R | Replaces the current item with the new selection | Mac |
| Already reading, no new selection | Press ⌃R again mid-read | Toggles pause/resume | Mac |
| Very large window (>20,000 chars) | Focus a huge document window, ⌃R | HUD offers "Read All" instead of reading immediately | Mac |

### Read Selection / Read Page or Window (menu only, no hotkey)
| Case | Expected | Status |
|---|---|---|
| Menu → Read Selection with a selection | Reads exactly the selection | Mac |
| Menu → Read Page or Window, Safari article | Body text read top-to-bottom; repeated nav labels deduped | Mac |
| Menu → Read Page or Window, Slack | Focused channel messages read; channel-list noise minimal | Mac |
| Menu → Read Page or Window, Preview PDF | Text extracted (AX) or OCR fallback offer | Mac |
| Menu → Read Page or Window, no accessible text (e.g. Finder icon view) | HUD explains; OCR fallback if SR granted | Mac |

### Region OCR (⌃⌘R)
| Case | Expected | Status |
|---|---|---|
| Text inside an image | Speech < 3 s | Mac |
| Scanned PDF page region | Correct order, paragraphs respected | Mac |
| Custom UI (e.g. game/menus) | Visible text read | Mac |
| Two-column layout | Left column fully before right | CI (ordering logic, `OCRLayoutTests`); Mac for capture |
| Esc during drag | Overlay dismissed, nothing read | Mac |
| Click without drag | Cancels | Mac |
| Second display / Retina | Correct region captured on both | Mac |

### Permissions
| Case | Expected | Status |
|---|---|---|
| AX missing → selection/window | HUD names permission + "Open System Settings" button | Mac |
| SR missing → region | System prompt triggered + HUD with settings link; no crash | Mac |
| Revoke AX while running | Next action shows HUD; no crash | Mac |

### Playback
| Case | Expected | Status |
|---|---|---|
| 20+ sentence read: pause/resume/stop/next/prev | All function; no audible gap > 150 ms between sentences | Mac |
| Skip forward/back 15 seconds (menu, mini player, media key) | Lands within one sentence of the target time | Mac |
| Rapid pause/resume mashing | No stuck state, no double audio, no engine restart click | Mac |
| Repeated ⌃R presses | Each press restarts with new content; no overlap | Mac |
| Change voice mid-read | Restarts current sentence in new voice, no engine restart click | Mac |
| Change speed mid-read | Applies from current sentence, no engine restart click | Mac |
| Long article (100+ sentences) | Playback starts before full synthesis; steady | Mac |
| Unplug/plug headphones mid-read | Resumes at current sentence on new device | Mac |
| Mac sleeps mid-read | Pauses and saves position before sleeping; stays paused on wake | Mac |
| Unplug headphones while paused | Stays paused — does not silently resume | Mac |
| Media keys / Control Center | Play/pause, stop, skip ±15s, next/previous paragraph all work; title and elapsed time shown | Mac |
| Quit & relaunch, re-read same long text | "Resuming from sentence N" offer | Mac |
| Offline (Wi-Fi off) | Everything above still works | Mac |

### App behavior
| Case | Expected | Status |
|---|---|---|
| Launch | Menu bar icon < 2 s; no Dock icon | Mac ✅ |
| Idle | < 0.5 % CPU, < 120 MB before model load | Mac ✅ (0 % / 57 MB) |
| Model idle unload | RSS drops ~10 min after last read | Mac |
| Demo with zero permissions | Plays sample via Kokoro | Mac |
| Kokoro selftest in bundle | Passes | CI ✅ |
| Hotkey rebinding | Recorder captures combo; rejects conflicts & bare keys; persists | Mac |
| Uninstall script | Removes Application Support + defaults | Mac |

### Document import
| Case | Expected | Status |
|---|---|---|
| Plain text file | Reads text, title from file name | CI |
| Markdown file | Headings, list items and paragraphs read in order | CI |
| Empty text file | "No readable text found" | CI |
| Unsupported file type | Lists the supported formats | CI |
| PDF with a text layer | Pages read in order; title from PDF metadata, else file name; page count shown | CI |
| Scanned PDF (no text layer) | Falls back to OCR | CI |
| Image (PNG/JPEG/HEIC/TIFF) | OCRs, then reads | CI |
| Multi-chapter EPUB | Chapters read in OPF spine order, not file order | CI |
| EPUB with a navigation document | Reads only spine content | CI |
| Simple DOCX / DOCX with headings and lists | Paragraphs in order; split runs joined | CI |
| Corrupt EPUB or DOCX, DOCX without `word/document.xml` | Clear archive error | CI |
| Password-protected PDF | "This PDF is password protected." | Mac |
| Finder: Open With > Speakr, multi-select, Services menu | See `FINDER_INTEGRATION_SPIKE.md` | Mac |
| Services menu from Safari, Chrome, Arc, Brave | See `SERVICE_COMPATIBILITY_SPIKE.md` | Mac |

## Performance benchmarks (targets from PRD §28)

Measured via the selftest + Activity Monitor; record results per release:

| Metric | Target | 1.0.0 measured |
|---|---|---|
| Launch → menu bar | < 2 s | ~1 s |
| Model load (lazy) | < 4 s | ~2.5 s |
| Warm synthesis, 1 sentence | < 1.5 s | ~0.3–0.6 s (selftest: 1.65 s audio in 2.65 s cold incl. load) |
| Idle CPU / RSS | < 0.5 % / < 120 MB | 0 % / 57 MB |
