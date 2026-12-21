# Speakr project state

Updated: 2026-12-20

## Next task

Run the v1.3 Mac acceptance session on a personal Apple Silicon Mac and record pass or fail for each check in [TESTING.md](TESTING.md).

This is the only next task. Cloud work for v1.3 can continue around it. v1.4 does not start until this session is recorded and any daily-read failure is fixed.

## Current milestone

**v1.3 Validate and fix existing functionality.** Not passed.

Shipped code on `main` is Speakr 1.3.0, commit `0f0281a`. [PR #1](https://github.com/stevencallaway1/Speakr/pull/1) merged that work on 2026-12-19 at 7:24 PM PT. [CI run 50575431773](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773) passed both jobs on that commit. Artifacts from that run are the current download: `Speakr-app`, `Speakr-extension`, and `Speakr-extension-demo`.

## Evidence

| Check | Result | Evidence |
|---|---|---|
| `main` CI, both jobs | Pass | [Run 50575431773](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773), commit `0f0281a` |
| Local cloud validation on this branch | Pass | `swift test` 168 tests, 0 failures. Kokoro self-test and bridge self-test passed. App bundle self-tests passed. Ad-hoc zip `Speakr-1.3.0.zip` built. Extension lint, typecheck, 71 unit tests, and 25 browser tests passed. |
| Chrome fallback browser test | Fixed | The test waited for one short sentence and could miss it. It now pauses after playback passes the title and checks that Chrome voices resume on the same sentence. |
| Mac acceptance session | Not recorded | No pass or fail has been written down for the 1.3.0 build |
| v1.3 milestone | Open | Mac criteria in [ROADMAP.md](ROADMAP.md) are unmet |

Do not mark a Mac row passed without a recorded result from the machine that ran it.

## Reconciliation

GitHub and ClickUp described the same product and disagreed on status.

- Product name in the repository is Speakr. ClickUp tasks are titled Readr / Speakr. The shipping name stays Speakr.
- ClickUp still pointed the acceptance task at the 2026-12-05 CI run. That run's artifacts expired. The build to test is the `main` run above.
- The browser companion is merged and CI-verified. Mac handoff, highlighting by ear, and real Chrome audio are still untested.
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
