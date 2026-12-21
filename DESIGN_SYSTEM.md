# Speakr Design System 2

The visual spec for Speakr on Mac and Chrome. It is the handoff for whoever builds the visual update, human or agent. Read `AGENTS.md` first for the build order and rules.

Status: **proposed, not built.** The one exception is the Chrome toolbar icon, which is wired into the extension build (see Icons). The Mac app icon is in a separate pull request on `feature/mac-app-icon` and is not on `main`. Nothing else in `Sources/` or `Extension/` has changed. The reference files in `design/` are not wired into any build and have never been compiled or run.

Version 2 adds principles, materials, elevation, corner rules, motion, control states, symbols and a quality bar. Color roles, type sizes, layout and copy are unchanged from version 1.

## Principles

Every choice below follows from these five. When the spec is silent, decide by them.

1. **Content first.** The words being read are the hero. Controls are quiet until needed.
2. **One light.** Violet marks the reading position and the one primary action. Nothing else is violet.
3. **Native first.** System materials, system fonts, SF Symbols, standard controls. Speakr should feel like part of the Mac.
4. **Say it in words.** State and privacy are written out. Color and icons support the words and never replace them.
5. **Calm motion.** Motion explains a change of state. It never decorates, and the reading position never lags behind the voice.

## Decisions

These six picks drive every value below. They are assumed until Steven confirms them. If one changes, update `design/tokens.json` first, then this file.

| # | Decision | Pick | Confirmed |
|---|----------|------|-----------|
| 1 | Name | Speakr | No |
| 2 | Accent | One violet for reading (current word, progress, play/pause, primary action). Standard Mac controls keep the system accent. | No |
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
- **Color is never the only cue.** States change words and glyphs as well as color.

## Tokens

Source of truth: `design/tokens.json`. Use the same role names in SwiftUI and CSS. Reference implementations: `design/reference/SpeakrTheme.swift` and `design/reference/tokens.css`.

### Color roles

| Role | Light | Dark | Use |
|------|-------|------|-----|
| surface | `#F6F5FB` | `#15141F` | Window and page background |
| raised | `#FFFFFF` | `#1E1C2C` | Cards, menus, opaque player fallback |
| text | `#1D1B2E` | `#F1EFFB` | Primary text |
| textSecondary | `#625E7C` | `#A7A2C9` | Status lines, captions, counts |
| line | `#E4E1F2` | `#2F2C45` | Dividers, progress track |
| hairline | `rgba(29,27,46,0.07)` | `rgba(255,255,255,0.10)` | 1px border on raised and material surfaces |
| accent | `#6B5CE7` | `#9A8CFF` | Progress fill, word underline, selection border, waveform mark |
| accentText | `#5646D8` | `#9A8CFF` | Accent-colored text on raised surfaces (meets AA on white) |
| onAccent | `#FFFFFF` | `#15141F` | Glyph or label on an accent fill |
| sentenceTint | accent at 18% | accent at 26% | Background of the sentence being read |
| success | `#1D7A46` | `#6FD39C` | Ready, allowed, connected |
| warning | `#8A5200` | `#FFD38A` | Not allowed yet, disconnected, text leaves the Mac |
| error | `#B3261E` | `#FF9C9C` | Failed |

The eight variables already in `Extension/static/options.css` map as: `--bg` surface, `--card` raised, `--text` text, `--muted` textSecondary, `--line` line, `--accent` accent, `--ok` success, `--bad` error. Their values already match this table.

**Focus.** On Mac, use the system focus ring and do not restyle it. In Chrome, keep what `options.css` does today: `outline: 2px solid var(--accent); outline-offset: 2px`, on `:focus-visible` only.

### Materials

Depth comes from material and shadow, so color can stay quiet.

| Surface | Mac | Chrome |
|---------|-----|--------|
| Player | System material, as today. If the view is rebuilt, use SwiftUI `.regularMaterial` in a continuous rounded rectangle. Do not draw a custom blur. | `--player-material` over `backdrop-filter: blur(30px) saturate(180%)` |
| Menus, popovers | System | Not used |
| Windows, cards | Opaque: surface and raised | Opaque: surface and raised |

Chrome player material values: light `rgba(255,255,255,0.78)`, dark `rgba(30,28,44,0.72)`. Add a top edge highlight with `box-shadow: inset 0 1px 0 rgba(255,255,255,0.5)` in light and `rgba(255,255,255,0.08)` in dark, and the hairline border.

Fall back to the opaque raised color when `backdrop-filter` is unsupported, and when the reader has asked for less transparency (`prefers-reduced-transparency: reduce`, where Chrome supports it). On Mac the system material already honors Reduce Transparency.

The page behind the Chrome player is not ours. Check the material over a white article, a dark article, a photo and a violet-heavy page. If text contrast drops below AA on any of them, raise the material opacity rather than adding a text shadow.

### Elevation

Three levels. Each is two shadows: a tight one for contact and a wide one for air. Values are CSS (`x y blur color`).

| Level | Use | Light | Dark |
|-------|-----|-------|------|
| 1 | Cards, buttons at rest | `0 1px 2px rgba(20,16,50,0.06), 0 2px 8px rgba(20,16,50,0.06)` | `0 1px 2px rgba(0,0,0,0.30), 0 2px 8px rgba(0,0,0,0.24)` |
| 2 | Menus, popovers, toasts | `0 2px 6px rgba(20,16,50,0.08), 0 12px 28px rgba(20,16,50,0.14)` | `0 2px 6px rgba(0,0,0,0.32), 0 12px 28px rgba(0,0,0,0.40)` |
| 3 | Floating player | `0 4px 10px rgba(20,16,50,0.10), 0 24px 48px rgba(20,16,50,0.20)` | `0 4px 10px rgba(0,0,0,0.30), 0 24px 48px rgba(0,0,0,0.50)` |

On Mac, windows and panels use the shadow the system draws for them. Do not add a second one. Levels apply to views drawn inside a window and to everything in Chrome. In SwiftUI, `shadow(radius:)` is roughly half the CSS blur.

### Accent finish

| Token | Light | Dark | Where |
|-------|-------|------|-------|
| accentFill | `#7667F5` to `#5646D8`, top to bottom | `#B3A7FF` to `#8D7EFA`, top to bottom | Play/pause button, primary buttons, action pills. Nowhere else. |
| accentGlow | `0 5px 14px rgba(107,92,231,0.45)` | `0 5px 14px rgba(154,140,255,0.35)` | Shadow under an accentFill control |
| iconFill | `#8474FF` to `#5142D2` at 160 degrees | same | App icon and Chrome toolbar icon |

### Type

System font on both platforms: SF Pro through `Font.system` on Mac and `-apple-system` first in the Chrome font stack. 11 is the floor: nothing renders smaller.

| Role | Size / line | Weight | Use |
|------|-------------|--------|-----|
| title | 17 / 22 | semibold | Window and sheet headings |
| body | 13 / 18 | regular | Sentence text, descriptions, menu items |
| label | 12 / 16 | semibold | Buttons, speed value. The player title is 13 semibold. |
| caption | 11 / 14 | regular | Status line, counts, hints |

- **Do not set letter spacing.** The system font adjusts its own spacing by size.
- **Tabular digits** for anything that changes while you look at it: the sentence count, speed, durations and times. `.monospacedDigit()` in SwiftUI, `font-variant-numeric: tabular-nums` in CSS.
- Sentence case everywhere. No all-caps labels in the product.
- Honor the reader's text size in Chrome: sizes are in `px` today, so check the player at 200% zoom.

### Spacing

4, 8, 12, 16, 24. Nothing in between. Related items sit 8 apart, groups 16, sections 24.

### Corners

- Radius 8 for controls, 14 for cards and the player. Pills and the play button are fully round.
- **Continuous curves.** On Mac use `RoundedRectangle(cornerRadius:style: .continuous)`. CSS has no equivalent, so plain `border-radius` is fine in Chrome.
- **Nested corners stay parallel.** Inner radius is the outer radius minus the inset, with a floor of 4. A control inset 8 inside a 14 card has radius 6.

### Motion

| Token | Value | Use |
|-------|-------|-----|
| press | 120ms, ease out, scale to 0.96 | Any control while pressed |
| state | 200ms crossfade | Status line, body text and glyph changing between states |
| appear | Spring, response 0.35, damping 0.86. CSS: 350ms `cubic-bezier(0.2, 0.9, 0.3, 1)` | Player arriving: opacity 0 to 1, scale 0.96 to 1. Leaving: 200ms fade, no scale. |
| progress | 250ms ease out | Progress bar moving to a new sentence |
| reading position | 0ms | The sentence tint and word underline move instantly, always |

- **The mark moves only while audio is playing.** Five bars, a 900ms loop, each bar offset 90ms from the last. It holds still when paused, preparing, finished or failed.
- **The player never changes size between states.** Text swaps inside a fixed frame, so nothing jumps under the pointer.
- **Reduced motion:** no scale and no slide, fades only, and the mark holds still. `accessibilityReduceMotion` on Mac, `prefers-reduced-motion: reduce` in Chrome.

### Control states

Every interactive control has all five. A control that lacks one is not finished.

| State | Plain glyph button | accentFill control |
|-------|--------------------|--------------------|
| Rest | Glyph in text color | Fill and glow |
| Hover | 8% text-color circle or rounded rect behind the glyph | Fill 6% lighter |
| Pressed | Background 14%, scale 0.96 | Fill 8% darker, scale 0.96, glow halved |
| Disabled | 35% opacity, no hover, no pointer | 45% opacity, no glow |
| Focus | System ring on Mac, accent outline in Chrome | Same |

### Symbols

On Mac, use SF Symbols at the weight of the text beside them. In Chrome, draw the same shapes as inline SVG in `currentColor`.

| Control | SF Symbol |
|---------|-----------|
| Play | `play.fill` |
| Pause | `pause.fill` |
| Previous sentence | `backward.end.fill` |
| Next sentence | `forward.end.fill` |
| Back 15 seconds | `gobackward.15` |
| Forward 15 seconds | `goforward.15` |
| Stop | `stop.fill` |
| More | `ellipsis` |
| Close | `xmark` |

Center the play glyph by eye: its visual weight sits left, so move it 1pt right of true center. Icon sizes are 16 and 20.

## The mark

Five vertical bars with fully round ends. One drawing for the app icon, menu bar glyph, Chrome toolbar icon and player.

- Bar heights: 34%, 62%, 90%, 62%, 34% of the mark height, centered vertically.
- Bar width: 13% of the mark height. Gap: 8% of the mark height.
- At 16 px and below, five bars blur into one shape. Use the small variant there: three bars, 2 px wide with a 1 px gap, on whole pixels.
- Files: `design/speakr-mark.svg` (template, `currentColor`), `design/speakr-app-icon.svg` (1024 canvas, macOS icon grid) and `design/speakr-app-icon-16.svg` (the 16 px variant).

## Icons

The Mac app icon and the Chrome toolbar icon are one design: white bars on an iconFill tile. Both are drawn by script at build time, so the repository carries no binary images.

| Size | Design | Used for |
|------|--------|----------|
| 16 px | Small variant: three 2 px bars, tile inset 1 px, radius 3 px | Chrome toolbar at 1x, Finder list view |
| 32 px and up | Five bars on the macOS icon grid: 824 tile on a 1024 canvas, 100 margin, radius 185.4 | Chrome toolbar at 2x, Chrome extensions page, Dock, Finder, Settings |

| Platform | Drawn by | Sizes | Wired in by | Status |
|----------|----------|-------|-------------|--------|
| Chrome | `Extension/scripts/icons.mjs` | 16, 32, 48, 128 | `Extension/scripts/build.mjs`, `Extension/static/manifest.json` (unchanged) | In this pull request. Extension CI passes. |
| Mac | `Scripts/make-app-icon.swift`, packed into `AppIcon.icns` with `iconutil` | 16 to 1024, the ten `.iconset` entries | `Scripts/build-app.sh` and `CFBundleIconFile` in `Packaging/Speakr-Info.plist` | Separate pull request on `feature/mac-app-icon`. Its macOS CI job fails, cause not yet found. |

The two scripts share the same numbers. Change both, or neither.

In the Mac pull request, `build-app.sh` is meant to warn and ship the generic icon if the icon step fails, rather than fail the build. The macOS job fails anyway, so read that job's log before trusting this.

**Known gaps.** The tile uses plain rounded corners, not the continuous curve Corners asks for. The menu bar glyph is a separate template image and is not drawn yet (see Menu bar icon).

**Chrome icon, check before release:**

- [ ] `npm run build` in `Extension/`, then the toolbar icon is sharp at 1x and 2x, on a light and a dark Chrome theme.
- [ ] At 16 px the three bars read as separate bars.

**Mac icon, check on a real Mac before merging its pull request:**

- [ ] The macOS CI job passes.
- [ ] `Scripts/build-app.sh` prints `Wrote AppIcon.icns` with no warning.
- [ ] `dist/Speakr.app` shows the icon in Finder, the Dock and System Settings, Privacy and Security, Accessibility.
- [ ] Codesign verification and both self-tests still pass.

Finder caches icons. If the old one sticks, run `Scripts/install-packaging-metadata.sh`.

## Player

One layout on Mac and Chrome.

- Width 360, padding 16, radius 14, hairline border, elevation 3 in Chrome.
- Background: the player material. See Materials.
- Header row: mark (20 high, accent while playing, textSecondary otherwise), title (13 semibold, one line, truncates), status line under it (11), then More and Close on the right. Each target is at least 28 by 28.
- Sentence: 13 regular, two lines maximum.
- Progress: 4 high, radius 2, track in line, fill in accent.
- Transport row: count on the left (`12 of 84`, 11, textSecondary, tabular), previous, play/pause, next in the center, speed on the right (`−  1.2×  +`, 12 semibold, tabular).
- Play/pause: 36 round, accentFill, accentGlow, onAccent glyph. It is the only filled control on the player.
- Previous and next: plain 12 high glyphs in 28 targets.
- More holds stop, skip 15 seconds back and forward, and voice. Every control has a tooltip and an accessibility label.

### States

| State | Status line | Body | Controls |
|-------|-------------|------|----------|
| Preparing | `Preparing the voice on this Mac` | `Getting the first sentence ready.` in textSecondary | Indeterminate progress. Play button disabled, showing three dots. Previous and next disabled. |
| Playing | `Reading on this Mac` | Current sentence | Pause glyph. Mark in accent, moving. |
| Paused | `Paused` | Current sentence | Play glyph. Mark in textSecondary, still. |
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
- Word: 2px underline in accent, offset 3px. `::highlight()` accepts only a few properties, and weight is not one of them, so the underline is the non-color cue: `text-decoration: underline; text-decoration-color; text-decoration-thickness: 2px; text-underline-offset: 3px`.
- Light and dark values switch on `prefers-color-scheme`.
- Both move instantly. See Motion.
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

- **Mac Settings, General tab.** Three groups in this order: Voice (voice, speed), Behavior (the existing toggles), Status (voice engine, Accessibility, Screen Recording, browser companion). Each status row is a dot, then words: `Allowed`, `Not allowed: open Settings`, `Kokoro ready`, `Connected to Chrome`. Keep every existing setting. This is a regrouping, not a change to what is offered. Use standard `Form`, `Toggle` and `Picker` controls and leave their look to the system.
- **Browser companion.** Four words, the same in Mac Settings and Chrome options: `Off`, `Waiting`, `Connected`, `Failed`.
- **Menu bar menu.** Order: sentence count, Pause, Stop, divider, Read Selection, Read Page or Window, Read Screen Region, Open File…, divider, Voice, Speed, divider, Settings…, Tutorial…, Quit Speakr. Shortcuts show in the native shortcut column and do not change. It is a standard `NSMenu`: do not restyle it.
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
| Chrome icons | `Extension/scripts/icons.mjs` (done) |
| App icon | `Scripts/make-app-icon.swift`, `Scripts/build-app.sh`, `Packaging/Speakr-Info.plist` (on `feature/mac-app-icon`, not merged) |

## The quality bar

This is what separates finished from done. Check each line on every surface you touch.

- Numbers never shift width as they change.
- The player keeps one size through every state.
- Every control has rest, hover, pressed, disabled and focus looks.
- Every target is at least 28 by 28, and nothing sits closer than 8 to another target.
- Text, glyphs and hairlines land on whole pixels at 1x and 2x. No blurry edges.
- The play glyph looks centered, not just measures centered.
- Nested corners are parallel.
- Long titles truncate with an ellipsis and never push a control.
- Light and dark are equally finished. Neither is an inverted copy of the other.
- Increase Contrast: hairlines go to 30% and translucent surfaces become opaque.
- Reduce Transparency: the Chrome player uses the opaque raised color.
- Nothing animates that does not change state.
- The app icon and the Chrome icon match, and the smallest size is still legible.

## Acceptance

A phase is done when its change passes all of these on the surfaces it touched:

- Keyboard only: every control reachable and operable.
- VoiceOver: every control labeled, order matches the visual order.
- Reduced motion on: no scale, no slide, mark still.
- Increased contrast on: text and borders still readable.
- Light and dark.
- 200% zoom in Chrome.
- Text contrast meets WCAG AA, including over the Chrome player material on light, dark, photo and violet-heavy pages.
- A reader can tell playing from paused from failed in under a second.
- The quality bar above.
- Existing tests pass: `swift test`, and `npm test` in `Extension/`.

## What this spec does not cover

- It was written from the code and from drawn mockups, not from screenshots of the running app. Confirm each surface by eye before changing it.
- The mockups use Inter as a stand-in for the system font, and a flat tint as a stand-in for real blur. Use the system font and the real material.
- Material, spring and hover values are starting points. They have not been tuned in a running build. Tune them by eye on a real Mac and say what changed in the pull request.
- Region selector and toast layouts are not drawn. Apply the tokens and leave the layout.
