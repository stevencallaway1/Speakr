# Speakr roadmap

**Start here** · [Current milestone and next action](PROJECT_STATE.md) · [Mac acceptance](TESTING.md#v13-mac-acceptance-session) · [Product vision](PRODUCT_VISION.md) · [ClickUp work queue](https://app.clickup.com/t/1k5y82fcer3)

## The experience we want

A reader presses Control-R and hears the intended words in a natural voice while staying in the app they are using. A Chrome article highlights the spoken sentence. A selected message interrupts the article, plays once, and offers a way back to the interrupted sentence. For text in an image, the reader draws a box with Control-Command-R. All three work offline, without an account.

Selection takes priority. When the intended passage is unclear, show a short choice. When access is denied, explain how to restore it. Stop at protected content. Keep screen captures and message text out of logs and planning records.

## Work backward from replacing Speechify

| What the reader needs | What has to be true | What we have and where it falls short |
|---|---|---|
| Reach for Speakr first | Finish at least 19 of 20 real tasks without switching readers | Proposed [personal trial](#personal-trial-after-v14). We need actual usage evidence. |
| Return after an interruption | Keep one source and sentence available while reading a selection | [PlaybackController](Sources/Speakr/PlaybackController.swift) replaces an active browser session. [ResumeStore](Sources/SpeakrCore/ResumeStore.swift) saves positions for eligible long reads. Browser sessions are excluded from that path. |
| Follow a long article | Keep speech, controls and highlighting on the same sentence | Local voices, fallback, a queue and the [Chrome reader](Extension/src/background/reader.ts) exist. Sustained listening and word timing need a Mac check. |
| Hear the right words | Prefer selection, identify main content, ask when unclear | [SourceRouter](Sources/Speakr/SourceRouter.swift) and [Chrome extraction](Extension/src/content/extract.ts) handle selections and pages. Multiple replies and quoted mail can be ambiguous. |
| Read text that cannot be selected | Recognize a chosen region and preserve its reading order | [Document import](Sources/Speakr/DocumentImporter.swift) covers PDF, EPUB, DOCX, text, images and scanned PDF fallback. Difficult columns and numbers need examples before further work. |
| Start reliably | Deliver the shortcut, check access and give feedback | [Hotkey registration](Sources/Speakr/HotkeyManager.swift) and permission recovery exist. The reported silent Control-R failure still needs a [menu comparison](TESTING.md#control-r-comparison). |

## Build order

1. **v1.3** — Resolve the first failing step on the Mac. Preserve toolbar playback. Complete the five existing checks on one candidate, record the evidence and close the release through the follow-up PR.
2. **v1.4** — Only after v1.3 passes, work on playback continuity, then the default voice, then measured Chrome drift. Reuse the same article.
3. **After v1.4** — Run the personal trial during ordinary reading. Prepare v1.5 installation in parallel. Use trial misses to choose the next improvement.
4. **v1.5 and beyond** — Pilot an installable build with five readers. Use their results to decide which problems deserve work before expanding platforms.

## How decisions stay current

GitHub is the source of truth. This roadmap owns scope, build order and pass criteria. [Project state](PROJECT_STATE.md) owns the accepted evidence and one next action. [Testing](TESTING.md) owns procedures and results. ClickUp tracks tasks, owners and dependencies.

When a decision changes, update the relevant repository document first. Record the reason and evidence in the commit, then link the decision from the affected ClickUp task. If records disagree, reconcile ClickUp against the repository and the actual build run.

Keep one engineering change active. Reproduce the miss, check the changed path and its closest working neighbor, and add a focused regression where coverage is missing. Use existing CI for candidates. Reserve physical checks for system behavior and listening. A Mac criterion stays open until a result is recorded.

## v1.3 Validate and fix existing functionality

Goal: the 1.3 reader already on `main` works for the daily Mac loop.

[PR #5](https://github.com/stevencallaway1/Speakr/pull/5) merged the earlier build 5. The [build 6 candidate](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351) is on the recovery branch. The [build 7 shortcut candidate](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206) supersedes it for acceptance. The five Mac checks are still open. [Current evidence and next task](PROJECT_STATE.md)

Cloud criteria, all required:

- Both CI jobs are green on the candidate commit.
- `swift test`, the Kokoro self-test, the browser-bridge self-test, and the signed app bundle self-tests pass.
- Chrome extension lint, typecheck, unit tests, and browser tests pass.
- The ad-hoc app zip and the extension zip are produced by CI.

Mac criteria, one session, all required:

- Record the app version, commit or CI run, macOS version, and Chrome version.
- A selected paragraph in Safari or Notes is read, and only that paragraph.
- A PDF and an EPUB each start reading.
- Read Region speaks text drawn from an image.
- A Chrome article read with local Speakr voices speaks the article, moves the sentence highlight, and keeps place across pause, skip, and stop.
- Changing the voice uses the newly selected voice.

Pass rule: every Mac check is recorded as pass. A failed check that breaks the daily read is fixed and retested before v1.3 passes.

v1.3 does not include notarization, Chrome Web Store listing, Safari in-page reading, or a reading library.

## v1.4 Reading reliability, voice, playback, and highlighting

Starts only after v1.3 passes. Scope is limited to problems found in the v1.3 session and the criteria below.

- Every v1.3 Mac failure that blocked a daily read is fixed and retested.
- On a read of at least 20 sentences, pause, resume, skip, and stop keep the place, and the gap between sentences stays under 150 ms by ear.
- The default local voice is one the acceptance listener will finish an article with. The choice and the reason are recorded.
- On a one-minute Chrome article with local Speakr voices, the highlighted word stays within one word of the spoken word for the whole minute, judged by ear.
- CI stays green. No new network path is added to the Mac app.

### Implementation plan after the v1.3 gate

1. **Baseline.** Reuse the accepted v1.3 commit and candidate fixtures. Record a 20+ sentence local read and a one-minute Chrome article with the app and extension versions, voice, speed, initial cursor, and failure timestamps. Use the files and voices that exposed v1.3 issues to reproduce anything still in scope.
2. **Playback continuity.** Measure boundary timing from the local audio pipeline and listen across normal sentence boundaries, pause/resume, seek and stop. Fix confirmed gaps or position errors in the producer, buffering or audio-state code. Add a focused regression for each verified failure. Report paragraph boundaries separately because Speakr deliberately inserts a longer pause there.
3. **Default local voice.** Compare Heart and the best installed alternative with the same article offline. Record the listener's choice and reason. Evaluate replacement models only if the current local voices fail the listening criterion.
4. **Chrome highlighting.** Use the one-minute sample at normal speed with the app selected. Compare the word highlight against captured speech by ear. Refine the existing duration-based timing or add local timing events only if the measured drift requires it. Cover pause, seek, and changes of engine in browser tests.
5. **Close the milestone.** Rerun both CI jobs and record the signed candidate's listening results against the criteria above. Update the GitHub evidence and existing ClickUp tasks. Start v1.5 after that record passes.

## Personal trial after v1.4

Use Speakr first for 20 ordinary reading tasks across seven reading days, including five offline. Include articles, chats, email, documents and image text. Tally completions. For a miss, record the source type, action, outcome and workaround. Aim for at least 19 completions without a switch. Treat a protected read or disclosure as an immediate blocker.

The trial informs priorities while v1.5 preparation proceeds. These are conditional options in suggested order. Choose one based on frequency and harm. Skip work the trial does not justify.

| Observed failure | Smallest change to consider | Evidence of improvement |
|---|---|---|
| The wrong reply or quoted material plays | Isolate the focused passage or offer previews using the existing chooser | The missed example reads the right passage and an explicit selection still wins. |
| A short selection loses the article | Hold one interrupted source and sentence in memory. Check the tab still matches before resuming | Article → selected note → Resume returns to the expected sentence with one voice and a matching highlight. |
| A scan reads out of order | Offer explicit region choice, preview uncertain OCR and allow redraw | The missed sample reads in order or asks for correction. Cancel discards the capture. |

## v1.5 Install, updates, and distribution

Starts only after v1.4 passes. Public listing and paid Apple or Chrome developer accounts need approval before any spend or publish.

- A Developer ID build is notarized and stapled, and it opens on a clean Mac without the Open Anyway step.
- A person who is not the developer can install the Mac app and hear local audio within 3 minutes, timed from the start of install.
- Speakr for Chrome installs without Developer mode.
- The update path is written down and tested once from the previous packaged build to the new one.
- License files required for binary distribution ship with the build, including the espeak-ng GPL notice in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
- `nettop` or an equivalent check shows the Mac app makes no network connection during a local read.

## v2.0 Evaluate Safari, a local library, and optional iPhone support

Starts only after v1.5 passes. This milestone is an evaluation. It does not authorize building all three.

For each of Safari in-page reading, a local reading library, and optional iPhone support, record:

- The user problem it would solve.
- Whether it can stay local, with no account and no cloud dependency for core reading.
- The smallest build that would prove it.
- A go or no-go decision.

A no-go is a valid pass for that item. Building starts only for an item marked go, and only after the evaluation is recorded.

## Parked

These stay parked until the milestone that names them, or until a recorded decision reopens them:

- Five-reader pilot, until a v1.5 build can be installed without developer steps.
- Model replacement research, until v1.4 and only if the current local voice fails the listening criterion.
- Voice typing, accounts, subscriptions, cloud sync, and a larger voice catalog.
