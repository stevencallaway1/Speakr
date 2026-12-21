# Working on Speakr

## Visual work

The visual spec is `DESIGN_SYSTEM.md`. Token values are in `design/tokens.json`. Read both before touching any view, stylesheet or icon.

### Before you start

1. Check the Decisions table in `DESIGN_SYSTEM.md`. If a decision is not confirmed, build on the pick shown and say so in the pull request.
2. Visual work starts after 1.3.0 passes acceptance. Do not add it to the 1.3.0 release.

### Build order

One pull request per phase. Each one is revertible on its own.

1. **Tokens.** Move `design/reference/SpeakrTheme.swift` into `Sources/Speakr/` and make it compile. Replace hand-typed colors, sizes and radii in the player, toast, chooser and onboarding. In Chrome, move the player and highlight colors to the variables in `design/reference/tokens.css`, using the names `options.css` already has. No layout changes. Before and after screenshots should differ only by the intended color and size shifts.
2. **Reading loop.** Player layout, the six states, the action row for Failed and Disconnected, the word underline, disabled styles, a real loading cue, reduced motion, menu bar icon states.
3. **First run.** Onboarding page 1, the permission page, the chooser, browser companion wording.
4. **Settings and menu.** General tab groups, speed alignment, menu order.
5. **Icon and assets.** The Chrome toolbar icon is done. The Mac app icon is in its own pull request on `feature/mac-app-icon`. That branch lost the executable bit on `Scripts/build-app.sh`, which breaks the macOS CI job: restore it with `git update-index --chmod=+x Scripts/build-app.sh`, then run the Icons checklist in `DESIGN_SYSTEM.md`. Then README screenshots and the demo video.

### Rules

- No behavior changes. Shortcuts, voice choices, permissions, ranges and local-first behavior stay as they are.
- Native controls on Mac, system fonts in Chrome. No custom fonts, no web views in the app.
- Any choice that sends text off the Mac says so in words.
- Do not ship a privacy claim in UI copy without checking it against `PRIVACY.md`.
- The files in `design/reference/` have never been compiled or run. Treat them as a starting point and fix what does not build.
- The app icon and the Chrome icon are drawn by two scripts from the same geometry. Change both, or neither.
- Keep the executable bit on scripts in `Scripts/`. CI runs them directly.
- Run `swift test`, and `npm test` in `Extension/`, before opening a pull request. Attach before and after screenshots.
- Run the Acceptance list in `DESIGN_SYSTEM.md` on every surface you touched.
