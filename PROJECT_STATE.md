# Speakr project state

Updated: 2026-12-21

## Next task

Run the v1.3 Mac acceptance session on a personal Apple Silicon Mac with the `Speakr-app` and `Speakr-extension` artifacts from the successful candidate build on `fix/v1.3-local-voice-fallback`. Record the app version, CI run, macOS version, Chrome version, and pass or fail for all five checks in [TESTING.md](TESTING.md). [Candidate CI runs](https://github.com/stevencallaway1/Speakr/actions/workflows/ci.yml?query=branch%3Afix%2Fv1.3-local-voice-fallback)

For the Ava retest, select **Ava — Apple Premium**, turn Wi-Fi off, and open a multi-sentence local document such as a PDF. Record whether Ava plays. If it fails, verify that Heart audibly reads the first unread sentence, continues in order, and keeps its place through pause and resume. Record whether the test exercised fallback. If Ava fails, include the `Voice -101 failed` line from the playback log, which reports the sentence index and error without document text. Then verify Accessibility from the actual Control-R selection read in Safari or Notes and verify audible Chrome playback with sentence highlighting and controls as specified in the checklist.

Keep v1.3 open until the candidate meets the cloud criteria and every required Mac check is recorded as passed. v1.4 stays parked.

## Current milestone

**v1.3 Validate and fix existing functionality.** Not passed.

The shipped 1.3.0 release came from commit `0f0281a`. Both jobs passed again after the CI optimization at `d6790da`. The Ava fix is a v1.3 candidate. [Release PR](https://github.com/stevencallaway1/Speakr/pull/1) · [Release CI](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773) · [Optimized main CI](https://github.com/stevencallaway1/Speakr/actions/runs/50751116392)

## Evidence

| Check | Result | Evidence |
|---|---|---|
| `main` CI, both jobs | Pass | [Run 50575431773](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773), commit `0f0281a` |
| Earlier v1.3 cloud validation | Pass | `swift test` 168 tests, 0 failures. Kokoro self-test and bridge self-test passed. App bundle self-tests passed. Ad-hoc zip `Speakr-1.3.0.zip` built. Extension lint, typecheck, 71 unit tests, and 25 browser tests passed. |
| Chrome fallback browser test | Fixed | The test waited for one short sentence and could miss it. It now pauses after playback passes the title and checks that Chrome voices resume on the same sentence. |
| Ava document read | Failed on the acceptance Mac | The tester reported a synthesis error and stalled reading on Ava. Manually selecting Kokoro Heart was the workaround. macOS build and Apple speech diagnostics were unavailable for that attempt. |
| Chrome native connection | Observed | The tester reported that Chrome connects to Speakr 1.3.0. Audible Chrome playback and Accessibility remain unverified. |
| Local voice recovery | Candidate regression tests | Injected Ava failures cover both the first sentence of a resumed read and a failure after an earlier sentence was queued. The tests check ordered audio, sentence indices, completion, and sample-rate conversion for fallback audio. [Candidate CI runs](https://github.com/stevencallaway1/Speakr/actions/workflows/ci.yml?query=branch%3Afix%2Fv1.3-local-voice-fallback) |
| Mac acceptance session | Incomplete | Record all five results on the candidate using [TESTING.md](TESTING.md). |
| v1.3 milestone | Open | Mac criteria in [ROADMAP.md](ROADMAP.md) are unmet |

Do not mark a Mac row passed without a recorded result from the machine that ran it.

## Ava investigation

In 1.3.0 the initial synthesis-error handler treated the presence of Kokoro as proof that Kokoro had failed. It cleared Kokoro and restarted with the selected voice ID, which routed straight back to Ava. A later failure skipped the sentence and could leave the read waiting for completion that would never arrive. The candidate keeps the queue intact and retries the failed sentence in bundled Kokoro Heart, then in an available compact Apple voice if needed. It keeps the selected voice preference. Apple voice lookup, synthesis timeout, and empty audio now report distinct errors in the local playback log. The original Ava failure did not contain enough diagnostic detail to identify which condition macOS hit.

## Reconciliation

GitHub and ClickUp described the same product and disagreed on status.

- Product name in the repository is Speakr. ClickUp tasks are titled Readr / Speakr. The shipping name stays Speakr.
- ClickUp still pointed the acceptance task at the 2026-12-05 CI run. That run's artifacts expired. Use the candidate build named above.
- The browser companion is CI-verified. The acceptance Mac reported a Chrome connection. Mac handoff, highlighting by ear, and real Chrome audio still need verification.
- The ClickUp release task mixed v1.3 acceptance with notarization and pilot distribution. Notarization and store distribution are v1.5. Public release stays blocked.
- The five-reader pilot and the follow-up task stay backlog until a v1.5 install exists.
- The lab tasks to evaluate and benchmark speech models stay intake until v1.4, and only if the listening check fails.
- Spike notes for Finder, Services, and image OCR describe code that exists. Their Mac rows are still untested. They are not a separate plan.
- [READ_ANYTHING_MAC_PRD.md](READ_ANYTHING_MAC_PRD.md) remains the 1.0 implementation spec. This file, [PRODUCT_VISION.md](PRODUCT_VISION.md), and [ROADMAP.md](ROADMAP.md) are the current plan.

## ClickUp

| Task | Role now |
|---|---|
| [Readr / Speakr](https://app.clickup.com/t/1k5y82fcer3) | Product record. Points at this file. |
| [Mac and Chrome acceptance](https://app.clickup.com/t/1k5y82fcere) | The next task. Checklist stays unresolved until results are recorded. |
| [Browser companion](https://app.clickup.com/t/1k5y82fcerc) | CI verified. Mac confirmation belongs to the acceptance task. |
| [v1.3.0 release](https://app.clickup.com/t/1k5y82fcerh) | Blocked on acceptance. Notarization moved to v1.5. |
| [Five-reader pilot](https://app.clickup.com/t/1k5y82fenzz) | Backlog until v1.5. |
| [Act on pilot results](https://app.clickup.com/t/1k5y82fep00) | Backlog until the pilot runs. |
| [Evaluate speech models](https://app.clickup.com/t/1k5y82fcerr) | Parked until v1.4. |
| [Benchmark speech models](https://app.clickup.com/t/1k5y82fcert) | Parked until v1.4. |

## Blocked

- v1.3 cannot pass without the Mac acceptance session. Hosted CI cannot grant Accessibility or Screen Recording, press global hotkeys, or judge audio.
- v1.5 notarization needs an Apple Developer ID and explicit approval before any account or certificate spend.
- Chrome Web Store publication needs approval before listing.

## Parked

v1.4, v1.5, and v2.0 stay parked until the previous milestone passes. See [ROADMAP.md](ROADMAP.md).
