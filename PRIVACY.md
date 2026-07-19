# Speakr Privacy

Speakr is built so that nothing you read can leave your Mac.

## Guarantees

1. **No network use.** The app contains no networking code. No telemetry, no
   analytics, no update checks, no cloud TTS. Verify with Little Snitch or
   `nettop -p Speakr`.
2. **Capture only on command.** Screen capture and OCR run only when you press
   the Read Region hotkey (or accept the window-OCR fallback). There is no
   continuous monitoring, no timers that capture, no `SCStream` held open.
3. **Captures are ephemeral.** Screenshots exist as in-memory `CGImage`s,
   are handed to Vision, and are released. They are never written to disk.
4. **Text is never logged or stored.** Log statements record state names and
   counts only — never content. The resume feature stores a SHA-256 hash of the
   text plus a sentence index (`~/Library/Application Support/Speakr/
   positions.json`); the text itself is not recoverable from it.
5. **Clipboard respect.** The selection fallback that synthesizes ⌘C saves the
   pasteboard first and restores it immediately after reading it.
6. **Local model.** Kokoro runs in-process via sherpa-onnx. Audio is generated
   and played locally, never saved.

## Permissions and why

| Permission | Used for | When requested |
|---|---|---|
| Accessibility | Reading your selection / window text; the ⌘C fallback | Onboarding |
| Screen Recording | Region & window OCR only | First use of Read Region |

Both are revocable anytime in System Settings; Speakr degrades gracefully and
explains what's missing.

## Data inventory (complete)

| Data | Where | Contents |
|---|---|---|
| Settings | `defaults` domain `com.speakr.app` | voice, speed, hotkeys, flags, controller position |
| Resume positions | `~/Library/Application Support/Speakr/positions.json` | SHA-256 hashes + sentence indexes, max 50 |

That is everything. `uninstall.sh` removes both.

## Sandboxing note

Speakr is not App-Sandboxed: reading other applications' accessibility trees is
fundamentally incompatible with the sandbox. The hardened runtime is enabled in
Developer ID builds. The privacy guarantees above are enforced by code review
and by the absence of any networking/persistence code paths, not by entitlement
theater.
