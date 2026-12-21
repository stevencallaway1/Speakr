# Speakr project state

Updated: 2026-12-21

## Next task

Install the **Speakr 1.3.0 build 6** app and matching unpacked Chrome extension for commit `c91f8ca7581b8e875492615661a39ac4068b7f12` from GitHub Actions. [Mac app](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/artifacts/17420017689) · [Chrome extension](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351/artifacts/17420916053) Run the five [Mac acceptance checks](TESTING.md#v13-mac-acceptance-session) on the personal Apple Silicon Mac and record the app version, candidate commit or run, macOS version, Chrome version, and a pass or fail for each row.

With Wi-Fi off, test **Ava — Apple Premium** on a multi-sentence local PDF. If Ava cannot synthesize, hear Heart read the first unread sentence and continue in order through pause and resume. Record whether fallback was exercised and include the local `Voice -101 failed at sentence index …` line if present. A successful Ava read confirms offline Ava on that machine. The injected tests separately cover fallback.

## Current milestone

**v1.3 Validate and fix existing functionality.** Mac acceptance is open. The original 1.3.0 is on `main` at `0f0281a`. GitHub recorded [PR #5](https://github.com/stevencallaway1/Speakr/pull/5) as merged at 08:21 UTC with build 5 (`087bb7d`, merge `87e459b`) during the Cloud session. The build 6 recovery candidate is on `fix/v1.3-local-voice-fallback` at `c91f8ca`. That merge predates the build 6 commits. [Original release CI](https://github.com/stevencallaway1/Speakr/actions/runs/50575431773)

## Evidence and candidate changes

- Both Actions jobs passed on `c91f8ca` and produced the installable app and extension. macOS passed 173 Swift tests, the developer and signed-bundle Kokoro and browser-bridge self-tests, and signature verification. Chrome passed lint, typecheck, 78 unit tests, 27 Chromium tests, and 15 Swift bridge tests. [Candidate run](https://github.com/stevencallaway1/Speakr/actions/runs/50760424351)
- Build 5 showed a stale Accessibility entry after replacement, a Screen Recording prompt requiring user authentication, and a Chrome connection that returned after restarting old host processes. The offline Ava read logged an unavailable Apple voice and recorded output from Kokoro Heart with Ava still selected. Exact audio sequence and continuity still need a listening check. [Build 5 Mac findings](https://github.com/stevencallaway1/Speakr/pull/5#issuecomment-7905817851)
- Build 6 adds permission recovery from shortcuts, onboarding, and Settings, with instructions for stale entries and relaunch. ScreenCaptureKit permission denials surface the same recovery action. Selection hotkeys share a single clipboard fallback, and a fallback is scoped to the triggering app.
- The native port retries on exit or handshake timeout and refreshes after the app disconnects. The host launches its installed bundle and writes the replayed handshake and queued messages in order. An interrupted page read preserves pause and can fall back at the first unread sentence. Starting a read from the Chrome toolbar still works with automatic linking off.
- Local playback cancels old audio when replacing an item while its replacement imports, advances past unreadable queued items, and applies a voice change to the current sentence while paused. Offline fallback keeps the user's preference. The extension chooses an explicitly offline Chrome voice when it has to fall back.
- [TESTING.md](TESTING.md) records individual results, artifact checksums, and the install procedure. All five physical Mac rows remain open. After they pass, open the follow-up PR for the build 6 commits against `main` and record the accepted candidate. v1.4 is planned in [ROADMAP.md](ROADMAP.md#v14-reading-reliability-voice-playback-and-highlighting).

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
