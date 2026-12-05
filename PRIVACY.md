# Speakr Privacy

Speakr is built so that nothing you read can leave your Mac.

## Guarantees

1. **No network use.** The app (including `speakr-bridge`) contains no networking code. No telemetry, no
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
7. **Browser companion is local and opt-in.** It is off until you turn on
   Settings → General → Browser companion. Speakr for Chrome then reaches the
   app through `speakr-bridge` and a Unix socket in Application Support that
   only your user account can open (mode 0600, and the app checks the
   connecting process's user ID). The host refuses any extension but Speakr
   for Chrome's fixed ID. Page text sent this way is spoken and discarded like
   any other read; it is never written to disk or logged.

## Speakr for Chrome

The extension is separate from the app and has its own data flow:

- **Chrome voices** are spoken by Chrome. Voices marked "online" in the voice
  list are Google's network voices, which Chrome sends text to; the others are
  on-device.
- **Speakr app (local)** sends the page's sentences to the Speakr app on this
  Mac, as described above. Nothing goes over the network.
- **Speechify** sends the text being read, one sentence at a time, to
  `https://api.speechify.ai` with your API key. It is used only when you pick
  Speechify as the voice source and save a key. The key is kept in the
  extension's local storage on this computer (not synced), readable only by
  the extension's own pages.
- The extension reads a page only when you ask (toolbar button, shortcut,
  context menu, or the app's Read This hotkey). It has no analytics, and it
  stores only its settings and the optional Speechify key.
- Permissions: `activeTab` and `scripting` (read the page you asked for),
  `tts`, `offscreen` (play Speechify audio), `storage`, `contextMenus`,
  `nativeMessaging` (talk to the Speakr app), host access to
  `api.speechify.ai`, and optional access to all sites, which you can grant on
  the options page so the app's Read This hotkey works without clicking the
  toolbar button first.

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
| Browser companion socket (only while on) | `~/Library/Application Support/Speakr/bridge.sock` | A socket file; holds no data |
| Browser companion registration (only while on) | `~/Library/Application Support/<browser>/NativeMessagingHosts/com.speakr.bridge.json` | The host's path and the allowed extension ID |

That is everything. `uninstall.sh` removes all of it.

## Sandboxing note

Speakr is not App-Sandboxed: reading other applications' accessibility trees is
fundamentally incompatible with the sandbox. The hardened runtime is enabled in
Developer ID builds. The privacy guarantees above are enforced by code review
and by the absence of any networking/persistence code paths, not by entitlement
theater.
