# Speakr design system

The visual spec for Speakr on Mac and Chrome. It is the handoff for whoever builds the visual update, human or agent. Read `AGENTS.md` first for the build order and rules.

Status: **proposed, not built.** Nothing in `Sources/` or `Extension/` has changed yet. The reference files in `design/` are not wired into any build.

## Decisions

These six picks drive every value below. They are assumed until Steven confirms them. If one changes, update `design/tokens.json` first, then this file.

| # | Decision | Pick | Confirmed |
|---|----------|------|-----------|
| 1 | Name | Speakr | No |
| 2 | Accent | One violet for reading (current word, progress, play/pause, primary action). The system accent stays for standard Mac controls and focus rings. | No |
| 3 | Chrome player theme | Follow the system theme | No |
| 4 | Transport set | Play/pause, previous sentence, next sentence, speed. Stop, 15 second skip and voice sit behind one More control and stay reachable by keyboard. | No |
| 5 | Current-word cue | Sentence tint plus a 2pt underline on the word | No |
| 6 | Speed | 0.1 steps everywhere, one label format (`1.2×`) | No |

## Rules

- **No behavior changes.** Shortcuts, voice choices, permissions and local-first behavior stay as they are. Ranges and limits (for example the Chrome speed range) stay as they are in code.
- **Native controls on Mac, system fonts in Chrome.** No custom fonts, no web views in the app.
- **Cloud is labeled in words.** Any choice that sends text off the Mac says so in its label before it is selected.
- **Small, revertible changes.** A visual change can be backed out without touching reading behavior.
- **Not a gate on 1.3.0.** Only a reading or accessibility blocker found in acceptance goes into that release.
- **Violet means reading.** Do not use the accent for decoration, links in body copy on dark pages, or focus rings.
- **Color is never the only cue.** States change words and glyphs as well as color.

## Tokens

Source of truth: `design/tokens.json`. Use the same role names in SwiftUI and CSS. Reference implementations: `design/reference/SpeakrTheme.swift` and `design/reference/tokens.css`.

### Color roles

| Role | Light | Dark | Use |
|------|-------|------|-----|
| surface | `#F6F5FB` | `#15141F` | Window and page background |
| raised | `#FFFFFF` | `#1E1C2C` | Cards, player, menus |
| text | `#1D1B2E` | `#F1EFFB` | Primary text |
| textSecondary | `#625E7C` | `#A7A2C9` | Status lines, captions, counts |
| line | `#E4E1F2` | `#2F2C45` | Dividers, progress track |
| hairline | `rgba(29,27,46,0.07)` | `rgba(255,255,255,0.10)` | 1px border on raised surfaces |
| accent | `#6B5CE7` | `#9A8CFF` | Progress fill, word underline, selection border, waveform mark |
| accentText | `#5646D8` | `#9A8CFF` | Accent-colored text on raised surfaces (meets AA on white) |
| onAccent | `#FFFFFF` | `#15141F` | Glyph or label on an accent fill |
| sentenceTint | accent at 18% | accent at 26% | Background of the sentence being read |
| focus | system accent | system accent | Focus rings only |
| success | `#1D7A46` | `#6FD39C` | Ready, allowed, connected |
| warning | `#8A5200` | `#FFD38A` | Not allowed yet, disconnected, text leaves the Mac |
| error | `#B3261E` | `#FF9C9C` | Failed |

The eight variables already in `Extension/static/options.css` map as: `--bg` surface, `--card` raised, `--text` text, `--muted` textSecondary, `--line` line, `--accent` accent, `--ok` success, `--bad` error. Their values already match this table.

### Finish

These three details carry the premium feel. Use them only where listed.

| Token | Light | Dark | Where |
|-------|-------|------|-------|
| accentFill | `#7667F5` to `#5646D8`, top to bottom | `#B3A7FF` to `#8D7EFA`, top to bottom | Play/pause button, primary buttons, action pills. Nowhere else. |
| accentGlow | `0 5px 14px rgba(107,92,231,0.45)` | `0 5px 14px rgba(154,140,255,0.35)` | Shadow under an accentFill control |
| playerShadow | `0 16px 32px rgba(40,30,90,0.17)` | `0 16px 32px rgba(15,10,40,0.40)` | Floating player and floating panels |
| playerSurface | raised | `#252339` to `#171521`, top to bottom | Chrome player card. The Mac player keeps system material. |
| iconFill | `#8474FF` to `#5142D2` at 160 degrees | same | App icon and Chrome toolbar icon |

Shadow values are CSS (`x y blur color`). In SwiftUI, `shadow(radius:)` is roughly half the CSS blur: use radius 16 for playerShadow and radius 7 for accentGlow.

### Type

System font on both platforms. 11 is the floor: nothing renders smaller.

| Role | Size | Weight | Use |
|------|------|--------|-----|
| title | 17 | semibold | Window and sheet headings |
| body | 13 | regular | Sentence text, descriptions, menu items |
| label | 12 | semibold | Buttons, speed value, player title uses 13 semibold |
| caption | 11 | regular | Status line, counts, hints |

### Spacing, radius, icons, motion

- Spacing: 4, 8, 12, 16, 24.
- Radius: 8 for controls, 14 for cards and the player. Pills and the play button are fully round.
- Icon sizes: 16 and 20.
- Motion: 150ms for controls, 250ms for the player appearing or changing state.
- Reduced motion: no bounce and no slide. Fades only, and the waveform mark holds still.

## The mark

Five vertical bars with fully round ends. One drawing for the app icon, menu bar glyph, Chrome toolbar icon and player.

- Bar heights: 34%, 62%, 90%, 62%, 34% of the mark height, centered vertically.
- Bar width: 13% of the mark height. Gap: 8% of the mark height.
- Files: `design/speakr-mark.svg` (template, `currentColor`) and `design/speakr-app-icon.svg` (1024 canvas, macOS icon grid).

## Player

One layout on Mac and Chrome.

- Width 360, padding 16, radius 14, hairline border, playerShadow.
- Mac: system material background, as today. Chrome: playerSurface, following `prefers-color-scheme`.
- Header row: mark (20 high, accent while playing, textSecondary otherwise), title (13 semibold, one line, truncates), status line under it (11), then More (three dots) and Close on the right. Each target is at least 28 by 28.
- Sentence: 13 regular, two lines maximum.
- Progress: 4 high, radius 2, track in line, fill in accent.
- Transport row: count on the left (`12 of 84`, 11, textSecondary), previous, play/pause, next in the center, speed on the right (`−  1.2×  +`, 12 semibold).
- Play/pause: 36 round, accentFill, accentGlow, onAccent glyph. It is the only filled control on the player.
- Previous and next: plain 12 high glyphs in 28 targets. Disabled controls render at 35% opacity, including the speed buttons at their limits.
- More holds stop, skip 15 seconds back and forward, and voice. Every control has a tooltip and an accessibility label.

### States

| State | Status line | Body | Controls |
|-------|-------------|------|----------|
| Preparing | `Preparing the voice on this Mac` | `Getting the first sentence ready.` in textSecondary | Indeterminate progress. Play button at 45% opacity showing three dots. Previous and next disabled. |
| Playing | `Reading on this Mac` | Current sentence | Pause glyph. Mark in accent. |
| Paused | `Paused` | Current sentence | Play glyph. Mark in textSecondary. |
| Finished | `Finished` | `End of the article. 84 sentences in 11 minutes.` | Progress full. Play starts again from the top. |
| Failed | `Couldn't read this page`, in error, semibold | `No readable text found here. Select the text you want, then press Read This.` | Action row replaces the transport row. Stays until dismissed. |
| Disconnected (Chrome) | `Speakr app not connected`, in warning, semibold | `Open Speakr on this Mac, or switch to Chrome voices to keep reading.` | Action row replaces the transport row. Progress keeps its place. |

When a cloud voice is reading, the status line says so in words, for example `Reading with Speechify`.

### Action row

Failed and Disconnected swap the transport row for an action row, so the recovery action never competes with skip controls.

- Primary: pill, 28 high, fully round, accentFill, accentGlow, 12 semibold onAccent label, 14 horizontal padding.
- Secondary: text button, 12 medium, text color, 14 to the right of the pill.
- Failed: `Try again`, then `Dismiss`.
- Disconnected: `Use Chrome voices`, then `Open Speakr`, with the count (`12 of 84`) on the right.

The failure message stays on the player until the reader dismisses it or the read recovers. A toast alone is not enough.

## Highlight (Chrome)

- Sentence: sentenceTint background. No text color change.
- Word: 2px underline in accent, offset 3px, plus semibold is not available through `::highlight()`, so the underline is the non-color cue. Use `text-decoration: underline; text-decoration-color; text-decoration-thickness: 2px; text-underline-offset: 3px`.
- Light and dark values switch on `prefers-color-scheme`.
- Check on a light article, a dark article, a violet-heavy page, and at 200% zoom.

## Menu bar icon

Four states, all template images:

| State | Glyph |
|-------|-------|
| Idle | Mark |
| Reading | Mark inside a filled circle |
| Paused | Pause glyph |
| Needs attention | Mark with a badge. The badge is the one non-template element, in error. |

## First run

The next step is always the most prominent control on the screen.

- **Onboarding page 1.** Title `Hear it first`. Body `No permission needed. Speakr reads a short sample with a voice that runs on this Mac.` Primary button `Play the sample` (accentFill). Text link under it: `Then set up reading in other apps`. Footer: `1 of 4` and a secondary `Continue`.
- **Permission page.** Title `Let Speakr read text`. Body `Speakr only looks when you press Read This. It never watches your screen.` One status pill: `Accessibility: not allowed yet` (warning) or `Accessibility: allowed` (success). One primary button: `Open System Settings`. Hint: `Privacy & Security, then Accessibility, then turn on Speakr`.
- **Chooser.** Title `Which part should I read?` Subtitle `Pick one. Return reads the first.` Candidates are cards with a name, a duration and two lines of preview. The first is selected with a 2pt accent border. Footer: `Cancel` and a text button `Draw a region instead`.

Check the permission body copy against `PRIVACY.md` before shipping it. Do not ship a privacy claim the code does not keep.

## Settings and menu

- **Mac Settings, General tab.** Three groups in this order: Voice (voice, speed), Behavior (the existing toggles), Status (voice engine, Accessibility, Screen Recording, browser companion). Each status row is a dot, then words: `Allowed`, `Not allowed: open Settings`, `Kokoro ready`, `Connected to Chrome`. Keep every existing setting. This is a regrouping, not a change to what is offered.
- **Browser companion.** Four words, the same in Mac Settings and Chrome options: `Off`, `Waiting`, `Connected`, `Failed`.
- **Menu bar menu.** Order: sentence count, Pause, Stop, divider, Read Selection, Read Page or Window, Read Screen Region, Open File…, divider, Voice, Speed, divider, Settings…, Tutorial…, Quit Speakr. Shortcuts show in the native shortcut column and do not change.
- **Chrome options, voice source.** Three choices with a one-line description each: Chrome voices, `Runs in Chrome, on this Mac`. Speakr app, `Text stays on this Mac`. Speechify, `Sends the text to Speechify`, in warning.
- **Speed.** 0.1 steps in the menu, player, Settings and Chrome. Label format `1.2×`.

## Where each piece lands

| Surface | File |
|---------|------|
| Mac floating player | `Sources/Speakr/FloatingController.swift` |
| Toasts | `Sources/Speakr/HUD.swift` |
| Menu bar item and menu | `Sources/Speakr/StatusBarController.swift` |
| Onboarding | `Sources/Speakr/OnboardingWindow.swift` |
| Settings | `Sources/Speakr/SettingsWindow.swift` |
| Chooser | `Sources/Speakr/ChooserWindow.swift` |
| Region selector | `Sources/Speakr/RegionSelector.swift` |
| Chrome player | `Extension/src/content/player.ts` |
| Chrome highlight | `Extension/static/highlight.css`, `Extension/src/content/highlight.ts` |
| Chrome options | `Extension/static/options.css`, `Extension/static/options.html` |
| Chrome icons | `Extension/scripts/icons.mjs` |
| App icon | `Packaging/Speakr-Info.plist`, `Scripts/build-app.sh` (neither names or copies an icon today) |

## Acceptance

A phase is done when its change passes all of these on the surfaces it touched:

- Keyboard only: every control reachable and operable.
- VoiceOver: every control labeled, order matches the visual order.
- Reduced motion on: no bounce, no slide.
- Increased contrast on: text and borders still readable.
- Light and dark.
- 200% zoom in Chrome.
- A long title truncates without pushing controls.
- Text contrast meets WCAG AA.
- A reader can tell playing from paused from failed in under a second.
- Existing tests pass: `swift test`, and `npm test` in `Extension/`.

## What this spec does not cover

- It was written from the code and from drawn mockups, not from screenshots of the running app. Confirm each surface by eye before changing it.
- The mockups use Inter as a stand-in for the system font. Use the system font.
- Region selector and toast layouts are not drawn. Apply the tokens and leave the layout.
