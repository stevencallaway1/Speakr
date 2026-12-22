# Speakr project state

Updated: 2026-12-21

## Next task

Isolate the reported Control-R failure on the acceptance Mac with the [Notes comparison](TESTING.md#control-r-comparison). Record the original binding before replacing the app or changing settings. Chrome toolbar audio was reported working, while Control-R failed across Chrome, Notes and ChatGPT. Notes produced no visible or audible response. Build 7 logs registration, shortcut dispatch and Accessibility status without selected text. The exact Mac cause is open. After recording the baseline, repeat with the matched build 7 pair. [Build 7 run](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206) · [Mac app](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206/artifacts/17493403973) · [Chrome extension](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206/artifacts/17493343674)

## Current milestone

**v1.3 Validate and fix existing functionality.** Mac acceptance is open. The original 1.3.0 is on `main` at `0f0281a`. GitHub recorded [PR #5](https://github.com/stevencallaway1/Speakr/pull/5) as merged at 08:21 UTC with build 5 (`087bb7d`, merge `87e459b`) during the Cloud session. Build 6 came from `c91f8ca` on `fix/v1.3-local-voice-fallback`. Its later tip `f2cd8c2` changed documentation only. The current acceptance candidate is build 7, `21c37b2` on `fix/v13-read-this`. That merge predates the build 6 commits. [Original release CI](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773)

## Evidence and candidate changes

- [Build 7 CI](https://github.com/stevencallaway1/Speakr/actions/runs/50930226206) passed both jobs at `21c37b2`. 175 Swift tests passed, including both new settings regressions. The 13 unpacked Chrome extension files are byte-identical to build 6.
- Build 7 migration fix (`655910f`) corrects direct upgrades from pre-v5 settings. Old Read Selection defaults were copied back after migration and displaced Control-R. Previously saved current-format bindings are preserved because they may be intentional. This defect cannot explain a Mac already showing Control-R. Settings versions are independent of app build numbers.
- On Linux, the three legacy defaults failed before the fix and all 16 focused settings tests passed after it. Extension lint, typecheck, production build, 78 unit tests, 27 browser tests and 15 Swift bridge tests passed on unchanged browser and bridge code. The toolbar tests simulate the action and audio. Physical acceptance is pending.
- Both Actions jobs passed on `c91f8ca` and produced the installable app and extension. macOS passed 173 Swift tests, the developer and signed-bundle Kokoro and browser-bridge self-tests, and signature verification. Chrome passed lint, typecheck, 78 unit tests, 27 Chromium tests, and 15 Swift bridge tests. [Candidate run](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351)
- Build 5 showed a stale Accessibility entry after replacement, a Screen Recording prompt requiring user authentication, and a Chrome connection that returned after restarting old host processes. The offline Ava read logged an unavailable Apple voice and recorded output from Kokoro Heart with Ava still selected. Exact audio sequence and continuity still need a listening check. [Build 5 Mac findings](https://github.com/stevencallaway1/Speakr/pull/5#issuecomment-7905817851)
- Build 6 adds permission recovery from shortcuts, onboarding, and Settings, with instructions for stale entries and relaunch. ScreenCaptureKit permission denials surface the same recovery action. Selection hotkeys share a single clipboard fallback, and a fallback is scoped to the triggering app.
- The native port retries on exit or handshake timeout and refreshes after the app disconnects. The host launches its installed bundle and writes the replayed handshake and queued messages in order. An interrupted page read preserves pause and can fall back at the first unread sentence. Starting a read from the Chrome toolbar still works with automatic linking off.
- Local playback cancels old audio when replacing an item while its replacement imports, advances past unreadable queued items, and applies a voice change to the current sentence while paused. Offline fallback keeps the user's preference. The extension chooses an explicitly offline Chrome voice when it has to fall back.
- [TESTING.md](TESTING.md) records individual results, artifact checksums, and the install procedure. All five physical Mac rows remain open. After they pass, open the follow-up PR for the accepted candidate against `main` and record the accepted candidate. v1.4 is planned in [ROADMAP.md](ROADMAP.md#v14-reading-reliability-voice-playback-and-highlighting).

## ClickUp

| Task | Role now |
|---|---|
| [Readr / Speakr](https://app.clickup.com/t/1k5y82fcer3) | Product record. Points at this file. |
| [Mac and Chrome acceptance](https://app.clickup.com/t/1k5y82fcere) | The next task. Checklist stays unresolved until results are recorded. |
| [Browser companion](https://app.clickup.com/t/1k5y82fcerc) | Browser and bridge evidence. Mac confirmation belongs to the acceptance task. |
| [v1.3.0 release](https://app.clickup.com/t/1k5y82fcerh) | Blocked on acceptance. Notarization moved to v1.5. |
| [Five-reader pilot](https://app.clickup.com/t/1k5y82fenzz) | Backlog until v1.5. |
| [Act on pilot results](https://app.clickup.com/t/1k5y82fep00) | Backlog until the pilot runs. |
| [Mac and Chrome design](https://app.clickup.com/t/1k5y82fep03) | The acceptance session can capture the paused Mac player and active Chrome highlight as review references. |
| [Evaluate speech models](https://app.clickup.com/t/1k5y82fcerr) | Parked until v1.4. |
| [Benchmark speech models](https://app.clickup.com/t/1k5y82fcert) | Parked until v1.4. |

## Blocked

- v1.3 cannot pass without the Mac acceptance session. Hosted CI cannot grant Accessibility or Screen Recording, press global hotkeys, or judge audio.
- v1.5 notarization needs an Apple Developer ID and explicit approval before any account or certificate spend.
- Chrome Web Store publication needs approval before listing.

## Parked

v1.4, v1.5, and v2.0 stay parked until the previous milestone passes. See [ROADMAP.md](ROADMAP.md).
