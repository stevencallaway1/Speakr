# Speakr roadmap

Execute these milestones in order. Do not start the next one until the current one passes. Acceptance criteria are in this file. Live status and the single next task are in [PROJECT_STATE.md](PROJECT_STATE.md). Test procedure is in [TESTING.md](TESTING.md).

A milestone passes only with recorded evidence. CI can pass a cloud criterion. A Mac criterion stays open until the result is written down.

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
