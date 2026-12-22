# Speakr Testing

Milestone pass rules are in [ROADMAP.md](ROADMAP.md). Current status is in [PROJECT_STATE.md](PROJECT_STATE.md).

## Evidence rules

- CI can mark a cloud check passed.
- A Mac check stays **Mac** until a person records pass or fail from the machine that ran it.
- Do not mark a Mac check passed from a CI result, a screen recording with no audio, or a stand-in app.
- Record the app version, commit or CI run, macOS version, and Chrome version with every Mac session.
- A failed daily-read check blocks the milestone until it is fixed and retested.

## v1.3 Mac acceptance session

This is the only Mac session required to pass v1.3. Run it on a personal Apple Silicon Mac with a personal Chrome profile. A managed browser that blocks unpacked extensions is a recorded restriction, not a bypass.

### Control-R comparison

For the quick build 8 check, install the app from the [build 8 run](https://github.com/stevencallaway1/Speakr/actions/runs/50936103106#artifacts) once CI is green. Stop playback, select one line in Notes and press Control-R once. Pass if only that line is spoken once. If silent, choose Read This from the Speakr menu with the same line selected and report what happens. Use the log below only if more detail is needed.

1. Before changing anything, record app version and build, run or commit, macOS and Chrome versions. In **Speakr → Settings → Shortcuts**, record the exact **Read This** binding. In **General**, record Speakr’s Accessibility indicator. Stop current playback completely.
2. In Notes, make two paragraphs, “Read this sentence.” and “Leave this sentence silent.” Select just the first and press **Control-R** once. Record speech, silence, any alert and any action taken by Notes. Stop playback, reselect the first paragraph and choose **Speakr menu → Read This**. Record the same observations. Both should speak only the first paragraph.
3. If the binding differs, try the displayed shortcut first. To restore the default click the binding, press Control-R, and retest. Existing saved shortcuts survive app replacement. If only the menu works, record any “Couldn't register shortcuts” message and test an unused binding temporarily, then restore the original preference. If Speakr requests Accessibility, use the recovery steps below and repeat. If both paths fail with access granted, try **General → Preview Voice** and record whether it speaks.
4. Repeat the selection check in ChatGPT using harmless text. Record any difference from Notes. Keep each build’s results separate.

For a silent failure on build 7 or later, quit and reopen Speakr, test the shortcut once and then the menu once. In Terminal run the following and record only the matching registration, dispatch and entry lines. The menu should show entry without keyboard dispatch.

```sh
/usr/bin/log show --last 5m --style compact --predicate 'subsystem == "com.speakr.app" AND (category == "hotkeys" OR (category == "app" AND eventMessage CONTAINS "Read This"))'
```

### Install and recover after replacing the app

1. Download `Speakr-app` and `Speakr-extension` from the [candidate run](https://github.com/stevencallaway1/Speakr/actions/runs/50936103106#artifacts). Quit Speakr, unzip both downloads (including the inner zip when downloading through Actions), then replace **Applications → Speakr.app** in Finder and open it there. If macOS blocks the ad-hoc candidate, use **Privacy & Security → Open Anyway** if offered on your personal Mac.
2. In Speakr **Settings → General**, turn on **Browser companion**. In `chrome://extensions`, load the unpacked extension in a personal profile using Developer mode. To update an existing unpacked extension, reload it from the same installed folder, or remove it and load the new folder if the path changed. In its options choose **Speakr app (local)**. Confirm **Connected to Speakr**. For the Control-R article check, click the extension toolbar button once on that tab to give page access, then close the player, or use the extension's optional all-sites access.
3. If a shortcut reports missing permission, choose **Restore Access**. Under **Privacy & Security**, enable Speakr in **Accessibility** and **Screen & System Audio Recording**. If macOS shows an enabled entry that still fails, remove that entry, add **/Applications/Speakr.app** with **+**, enable it, and authenticate if prompted. Quit and reopen Speakr, then retry. App and extension preferences persist across an in-place app replacement.

Record the app version/build, commit or CI run, macOS version, and Chrome version. Disable Wi-Fi after the test article is loaded. Keep the **Speakr app (local)** engine selected for the Chrome check.

| # | Check | Pass when |
|---|---|---|
| 1 | Selected paragraph | In Safari or Notes, select one paragraph and press Control-R. Only that paragraph is spoken. |
| 2 | PDF and EPUB | Open one PDF and one EPUB. Each starts reading. |
| 3 | Region OCR | Press Control-Command-R, draw a box over text in an image, and hear that text. |
| 4 | Chrome local read | With Browser companion on and Speakr app voices selected, read a Chrome article with Control-R and nothing selected. The article is spoken, the sentence highlight moves with the voice, pause keeps the place, skip moves, and stop ends the read. |
| 5 | Voice change | Choose a different local voice and start a new read. The new voice is the one heard. |

For row 4, enable **Stay connected to the Speakr app** in extension options. On a normal article, click the toolbar icon, listen for local speech and watch two sentence changes. Pause, resume, skip and close. Without navigating or selecting text, press **Control-R** and repeat. Close, then test **Option-Shift-R** separately (Chrome’s toolbar command, check its assignment at `chrome://extensions/shortcuts`). A fresh tab needs a toolbar grant or optional site access. Record each start separately, including the displayed engine and any fallback. Chrome voices cannot confirm local app playback.

Reply with pass or fail for each row. For a fail, include the app, the step, and what happened. v1.3 passes only when all five rows are recorded as pass and the cloud criteria in ROADMAP.md are met.

For the offline fallback check, select **Ava — Apple Premium** and open the local PDF. If Ava fails, listen for Heart on the first unread sentence and verify that pause and resume keep the place. Record whether Ava played and whether Heart took over. To capture the sentence index and error from the local playback log, run `/usr/bin/log show --last 10m --predicate 'subsystem == "com.speakr.app" AND category == "playback"'`. For the voice row, change **Heart → Adam** and listen to a fresh read of the same passage.

### Recorded Mac observations from build 5

Apple Silicon, macOS 27.3 (26C62), Chrome 159.0.8154.113, Speakr 1.3.0 build 5, commit `087bb7d`, run `50752594190`. These observations describe build 5. Build 6 requires its own five results. [Full Mac report](https://github.com/stevencallaway1/Speakr/pull/5#issuecomment-7905817851)

| Check | Build 5 observation | Build 6 result |
|---|---|---|
| Selected paragraph | Control-R reported missing Accessibility despite a Settings entry. | Pending |
| PDF and EPUB | Both opened and produced recorded audio. Offline Ava was unavailable and Kokoro produced audio. Listening order and continuity pending. | Pending |
| Region OCR | Shortcut reached Speakr. macOS required Touch ID or password for Screen Recording. | Pending |
| Chrome local read | Control-R was blocked by Accessibility. The toolbar read highlighted sentences and accepted playback controls after the native host was restarted. Listening and replacement recovery still require a retest. | Pending |
| Voice change | Heart and Adam produced distinct recordings. Listening confirmation pending. | Pending |

### Build 8 automated evidence

Speakr 1.3.0 build 8 came from `627c9687fa5d45339ab52a45dad402de544392d7`. Both jobs passed. Mac acceptance is pending. [Cloud run](https://github.com/stevencallaway1/Speakr/actions/runs/50936103106) · [Mac app](https://github.com/stevencallaway1/Speakr/actions/runs/50936103106/artifacts/17496183458) · [Chrome extension](https://github.com/stevencallaway1/Speakr/actions/runs/50936103106/artifacts/17496346184)

### Build 7 automated evidence

Speakr 1.3.0 build 7 and Chrome extension 1.3.0 came from `21c37b29b1e179da64fcb831786783abcb3900d9`. [Build 7 run](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206) · [Mac app](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206/artifacts/17493403973) · [Chrome extension](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206/artifacts/17493343674)

Both jobs passed. macOS passed 175 Swift tests and the Kokoro and bridge self-tests in both builds. Chrome passed lint, typecheck, production build, 78 unit tests, 27 browser tests and 15 Swift bridge tests. All 13 files in the unpacked extension matched build 6 byte for byte. The tests simulate toolbar activation and audio. All five build 7 Mac rows and offline Ava listening remain pending.

Outer archive SHA-256 values reported by GitHub

- Speakr-app `71d451e3d07395fcc73c5ddb4248b020889d2949b912340745a9482b174490bb`
- Speakr-extension `4e94aea35d860ee08edd9a44f6255b6fc8bc0be3b1135d54d6fcfa317a1a1a58`

### Build 6 automated evidence

[Candidate run 50760424351](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351) builds both artifacts from commit `c91f8ca7581b8e875492615661a39ac4068b7f12`.

| Check | Verified result |
|---|---|
| macOS debug build and XCTest | Built successfully. 173 tests passed with zero failures. [macOS job](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/job/156638226906) |
| Kokoro and browser bridge | Both self-tests passed in the developer build and again inside the ad-hoc signed bundle. Signature verification passed. [macOS job](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/job/156638226906) |
| Extension lint, typecheck and production build | Passed. [Chrome job](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/job/156638227428) |
| Extension unit and browser tests | 78 unit tests and 27 Chromium tests passed. The browser tests used simulated audio and exercised the real native host in the socket scenarios. [Chrome job](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/job/156638227428) |
| Swift native bridge on Linux | 15 tests passed with zero failures. [Chrome job](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/job/156638227428) |

GitHub retains the candidate artifacts for five days. The SHA-256 values below are for the outer GitHub Actions downloads.

| Artifact | SHA-256 |
|---|---|
| [Speakr-app](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/artifacts/17420017689) | `c9727d5612ecfc7e01ed7e43c9205d5cffea30990c85fb4e28d1992d6932b31a` |
| [Speakr-extension](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/artifacts/17420916053) | `357510be231167c489d22f272eab2727be245ca2a824b07cb9b79eaccea37fa4` |

The Linux Cloud workspace verified the extension archive against its GitHub digest and matched all 13 files to the independent production build. Download the Mac archive directly from GitHub. The 142,649,624-byte archive exceeds the workspace's 32 MiB file-transfer limit, and the Cloud download proxy returned HTTP 403 on the alternate transfer. The Mac rows cover audible playback, native permissions, and actual Chrome handoff.

The matrix below is the fuller release checklist. It is not required to start the v1.3 session, and its Mac rows stay open until recorded.

## Later milestone checks

v1.4, v1.5, and v2.0 checks are the acceptance criteria in ROADMAP.md. Add a recorded result here when that milestone starts. Do not run those checks as a substitute for the v1.3 session.

## Automated

Pull requests, non-documentation pushes to `main`, and manual runs execute
`.github/workflows/ci.yml`. Root Markdown and `Extension/README.md`-only
pushes to `main` skip CI. Both jobs must be green for code changes.
Nothing needs a local toolchain.

**macOS job** (GitHub's Apple Silicon runners):

```bash
./Scripts/fetch-deps.sh    # cached between runs
swift build
swift test                 # SpeakrCoreTests (TextCleaner, SentenceSplitter,
                           # OCRLayout, AppSettings/Hotkey, ResumeStore,
                           # StructuredReadItem, ConfidenceScorer, RouteDecider
                           # incl. browser companion routing, DurationEstimator,
                           # SentenceTimeline, SentenceAnnouncer, PlaybackMetrics),
                           # SpeakrTests (document import fixtures: TXT, Markdown,
                           # PDF, scanned PDF via OCR, image OCR, EPUB, DOCX,
                           # corrupt archives; BrowserBridge over its real socket;
                           # host manifest installer) and SpeakrBridgeTests
./.build/debug/Speakr --selftest          # dev-tree Kokoro selftest
./.build/debug/Speakr --bridge-selftest   # browser companion end to end
./Scripts/build-app.sh     # bundles speakr-bridge, signs, then runs both
                           # selftests inside the bundle
```

`--selftest` synthesizes a sentence and checks duration, sample rate and RMS
energy. `--bridge-selftest` starts the app's `BrowserBridge` on a temporary
socket, launches the bundled `speakr-bridge` exactly as Chrome would (with
the extension's origin), plays two sentences through it with real Kokoro
synthesis (no audio output), checks both "sentence started" events carry
plausible durations and the read finishes, then round-trips a Read This
`read-page` command.

The signed `Speakr.app` is uploaded on `main` and manual runs as the
`Speakr-app` artifact (zip, kept 5 days). Pull requests still build and run
bundle self-tests but do not upload installable zips. The document fixtures are generated at test time
(`Tests/SpeakrTests/Fixtures.swift`), so the repository carries no binary test
files.

**Extension job** (Ubuntu):

```bash
cd Extension
npm ci && npm run lint && npm run typecheck
npm test                   # unit: segmentation, timing, text map, extraction,
                           # reader queue and fallbacks, engines
npm run build
swift build --product speakr-bridge && swift test --filter SpeakrBridgeTests
npm run test:e2e           # Playwright, real Chromium with the extension loaded
npm run demo               # optional; manual CI input include_demo
```

The browser tests cover: reading an article with sentence and word
highlighting; skipping navigation, sidebars, footers, code and hidden text;
selection-only reads; player controls; Alt+click; toolbar toggling; restricted
pages; the Speechify engine against a mock API (speech-mark word highlighting,
voice and model choice, missing key, quota error fallback mid-page, rejected
key, engine switching); the options page; and the Speakr engine, both with a
fake native host and through the real `speakr-bridge` to a stand-in for the
app's socket (play, highlights, controls, Read This/pause/stop commands from
the app, stop in the app, app failure fallback, host not installed, unreadable
tab, and the host launching the app on demand). The extension is uploaded as `Speakr-extension` on `main` and manual runs
(kept 5 days). The walkthrough is only recorded and uploaded as
`Speakr-extension-demo` on manual runs with `include_demo` enabled (kept 3 days).
Failed Playwright reports are retained for 2 days.

Dev-tree selftests without bundling:

```bash
swift build
SPEAKR_MODEL_DIR="$PWD/Vendor/kokoro-int8-multi-lang-v1_0" \
DYLD_LIBRARY_PATH="$PWD/Vendor/sherpa-onnx/lib" ./.build/debug/Speakr --selftest   # or --bridge-selftest
```

## Manual test matrix

macOS permission-dependent behavior cannot run headless; execute this matrix on
a real machine before release.

Status key:
- **CI**: covered automatically on validation runs (see Automated above).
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

### Browser companion and Speakr for Chrome

These need your Mac because they involve your real Chrome profile, the macOS
permission prompts, global hotkeys, or listening to audio. Everything else
about the companion is covered in CI (see Automated).

| Case | Steps | Expected | Status |
|---|---|---|---|
| Turn on the companion | Settings → General → Browser companion on | Caption says "Waiting for Speakr for Chrome"; `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.speakr.bridge.json` points into `Speakr.app` | Mac (CI covers the manifest contents and installer) |
| Install the extension | Load the `Speakr-extension` artifact unpacked; choose "Speakr app (local)" in its options | Options page says "Connected to Speakr 1.3.0" and lists Speakr's voices; Settings caption says "Connected" | Mac (CI covers this with a stand-in app) |
| Read a page with Speakr voices | Click the toolbar button on an article | Kokoro audio from the Mac; sentence highlight moves in step with the voice; words highlight roughly in time | Mac (audio and sync by ear; CI covers events and highlights) |
| App controls during a browser read | Floating controller, media keys, ⌥⌘R during a Speakr-voice page read | Page player follows (paused/playing); stop closes it | Mac |
| Read This in Chrome | Chrome in front, nothing selected, ⌃R | The tab is read in place with highlighting (needs "any page" allowed on the options page, or the toolbar clicked once on that tab) | Mac (CI covers routing logic and the command round trip) |
| Read This with a selection in Chrome | Select text, ⌃R | The app reads the selection itself (selection wins) | Mac |
| Read This on chrome:// pages | Open `chrome://settings`, ⌃R | Falls through to the window extractors; no hang longer than ~1.5 s | Mac |
| Pause/stop hotkeys with Chrome voices | Read a page with Chrome voices, press ⌥⌘R then ⌃⇧⌘R | Page reader pauses, then closes | Mac |
| App not running | Quit Speakr, read with "Speakr app (local)" | Speakr launches in the background and the read starts within a few seconds | Mac (CI covers the launch path with a stand-in) |
| Companion off | Turn the setting off, read with "Speakr app (local)" | Page says how to turn it on and continues with Chrome voices | Mac |
| Other Chromium browsers | Brave/Edge/Arc with the extension loaded | Same as Chrome | Mac |
| Speechify with a real key | Options → paste your key → Save key (it is checked first); read an article | Speechify voice; words highlight in sync | Mac (needs your key; CI uses a mock API) |
| Uninstall | Run `uninstall.sh` | The `com.speakr.bridge.json` files are gone | Mac |

## Performance benchmarks (targets from PRD §28)

Measured via the selftest + Activity Monitor; record results per release:

| Metric | Target | 1.0.0 measured |
|---|---|---|
| Launch → menu bar | < 2 s | ~1 s |
| Model load (lazy) | < 4 s | ~2.5 s |
| Warm synthesis, 1 sentence | < 1.5 s | ~0.3–0.6 s (selftest: 1.65 s audio in 2.65 s cold incl. load) |
| Idle CPU / RSS | < 0.5 % / < 120 MB | 0 % / 57 MB |
