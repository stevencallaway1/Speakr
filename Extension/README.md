# Speakr for Chrome

Reads the page you're on aloud, in the page, with the current sentence and
word highlighted and a floating player. It works on its own with Chrome's
voices, and gets better with either of two optional voice sources:

| Voice source | What you need | Word highlighting | Where the text goes |
|---|---|---|---|
| **Chrome voices** (default) | An available offline Chrome voice | From Chrome's word events | Stays on your device |
| **Speakr app (local)** | Speakr 1.3+ on your Mac with Settings → General → **Browser companion** on | Estimated from each sentence's audio length | Stays on your Mac: Chrome → `speakr-bridge` → the Speakr app over a local socket |
| **Speechify** | Your own Speechify API key (options page) | Exact, from Speechify's speech marks | Sent to `api.speechify.ai`, one sentence at a time |

If the chosen source isn't available (no key, the app isn't running, a quota
error), the reader says why and uses an offline Chrome voice at the first
unread sentence if one is available.

## Use it

- Click the toolbar button or press **Option+Shift+R** on Mac (**Alt+Shift+Y**
  elsewhere) to read the page. Repeat to pause or resume. **Alt+Shift+S** stops.
  Check or change the assigned keys at `chrome://extensions/shortcuts`.
- Select text first to read just the selection.
- **Alt+click** any sentence to read from there.
- The player has play/pause, previous/next sentence, speed (0.5–4.5×), a
  voice-source switch and close. Right-click a page for "Read this page aloud".
- With the Speakr app connected, its **Read This** hotkey (⌃R) reads the
  Chrome tab in front in the page instead of capturing the window, and its
  pause and stop hotkeys control the page reader. Allow "any page" on the
  options page so this works on tabs you haven't clicked the button on.

Only the article is read: navigation, headers and footers, sidebars, related
links, code blocks, hidden text and the player itself are skipped.

## Install

From a CI run: download the `Speakr-extension` artifact, unzip it, open
`chrome://extensions`, turn on Developer mode, **Load unpacked**, and pick the
unzipped folder (the artifact download is a zip holding `speakr-extension.zip`,
so unzip twice and pick the folder that contains `manifest.json`).

"Extension installation is blocked by policy" means the browser is managed by
an organization (`chrome://policy` lists the rules, `chrome://management` says
who manages it) and blocks extensions that aren't on its allowlist. Ask the
administrator to allowlist `jiplihbdkoaamkgganhcogapcipmchne`, or use an
unmanaged Chromium browser or Chrome install. Speakr supports Chrome, Brave,
Edge, Arc, Chromium and Vivaldi.

From source:

```bash
npm ci
npm run build        # → dist/, load it unpacked
```

The manifest carries a fixed `key`, so the extension ID is always
`jiplihbdkoaamkgganhcogapcipmchne`. The Speakr app's native messaging host only
answers that ID.

To use the Speakr app's voices, turn on **Browser companion** in Speakr's
Settings. That registers `speakr-bridge` (inside `Speakr.app`) with Chrome,
Chrome Beta/Canary, Chromium, Brave, Edge, Arc and Vivaldi.

After replacing Speakr.app, open the copy in Applications with **Browser
companion** enabled. Chrome retries the native connection automatically.
In the extension options, check that it reports **Connected to Speakr**. If
Chrome has no offline voice and the app is unavailable, the reader shows
an error. Only the explicitly selected, configured Speechify engine sends
text to a speech service.

## Develop

```bash
npm run lint
npm run typecheck
npm test             # unit tests (vitest)
npm run test:e2e     # browser tests (Playwright, real Chromium, headless)
npm run demo         # records demo-output/speakr-for-chrome.webm
```

The browser tests load a test build (`dist-test`, built automatically) that
plays Chrome voices silently and exposes a test hook for the toolbar click. They
use a mock Speechify API (`tests/e2e/server.ts`) and two stand-ins for the
Speakr app: `fake-host.mjs`, a native host that plays both roles, and
`fake-app-socket.mjs`, which serves the app's socket behind the real
`speakr-bridge`. The real-bridge tests need it built in the repo root:
`swift build --product speakr-bridge` (works on Linux and macOS).

## Layout

```
src/content/      extraction, text map, sentence splitting, player (Shadow DOM),
                  CSS Custom Highlight painting, Alt+click, auto-scroll
src/background/   service worker: reader queue, engines, native link to the app,
                  Speechify client, toolbar/commands/context menus
  engines/        browser (chrome.tts), speakr (native messaging), speechify
                  (offscreen audio + speech marks)
src/offscreen/    plays Speechify audio and reports progress
src/options/      options page
src/shared/       messages, settings, bridge protocol types, timing helpers
static/           manifest, HTML, CSS
```

The reader keeps one sentence list per page. Engines speak sentence by
sentence and report "sentence N started" and "word at offset" events; the page
maps offsets back to DOM ranges through the text map and paints them with the
CSS Custom Highlight API, so the page's DOM is never modified.
