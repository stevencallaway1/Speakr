# Speakr — Codex project instructions

## Mission and sources of truth

Maintain Speakr as a local-first macOS reading app with a synchronized Chrome companion. Keep the core reading experience offline, reliable, fast, and free of required accounts or subscriptions. Preserve privacy and the working toolbar path while fixing keyboard shortcuts.

Before changing anything, read the latest `PROJECT_STATE.md`, `ROADMAP.md`, `TESTING.md`, `PRODUCT_VISION.md`, relevant architecture documentation, and recent GitHub pull requests/CI results. Reconcile any disagreement using current evidence. Do not treat an older release or successful CI run as evidence for a newer candidate.

## Cloud-first workflow

- Work in a Codex Cloud environment (Linux is fine for repository analysis and the Chrome extension). Do not require the developer's Mac to be online for normal coding, builds, or automated tests.
- Use the existing GitHub Actions workflow (`.github/workflows/ci.yml`) as the authoritative remote Apple Silicon macOS build/test environment. Its macOS job checks toolchain architecture, Swift build and unit tests, Kokoro and browser-bridge integration self-tests, and the packaged app. The Ubuntu job checks the Chrome extension, the native bridge, and Playwright browser tests.
- In a Linux workspace run applicable extension/bridge checks. From `Extension/`: `npm ci`, `npm run lint`, `npm run typecheck`, `npm test`, `npm run build`; install Chromium with `npx playwright install --with-deps chromium` if supported. Run `npm run test:e2e` with the bridge built as documented in CI. From the repo root, run `swift build --product speakr-bridge` and `swift test --filter SpeakrBridgeTests` if the Swift toolchain is available. Do not attempt to compile the macOS app on Linux.
- On a macOS runner follow the exact existing CI steps and environment variables; use `Scripts/fetch-deps.sh`, `swift build`, `swift test`, and `Scripts/build-app.sh`. Do not skip required jobs or lower test coverage to get green CI.
- Use a focused branch and a pull request for code changes. Capture the tested commit SHA, CI run link, job results, and unresolved checks. Investigate failures using logs and add regression tests for fixes. Only claim results that were actually observed.
- Use manual CI dispatch or an approved main merge to generate installable app/extension artifacts; PR builds validate code but do not upload installable zips. Artifacts expire; provide the current run link.
- Keep setup minimal; use existing subscriptions and standard GitHub-hosted runners where available. Do not enable paid services, buy infrastructure, add secrets, or change repository visibility/permissions without explicit approval.

- If GitHub Actions macOS capacity or usage is unavailable, use the manual Codemagic Apple Silicon backup workflow (`codemagic.yaml` on `ci/codemagic-build9`) on a fresh, focused branch based on the candidate being tested. The Speakr app is connected to the personal free plan; verify remaining free M2 minutes and leave paid billing, priority builds, webhooks and publishing disabled. Check the submitted commit and test/artifact results, and never substitute this build for the real Mac acceptance session. The backup configuration must be validated before claiming it works.

## Scope, acceptance, and handoff

Follow the current milestone in `PROJECT_STATE.md` and `ROADMAP.md`. Prioritize known blockers before starting future milestones. For the v1.3 candidate, investigate the reported shortcut issue and voice fallback as the latest evidence indicates; distinguish the Chrome extension shortcut from the macOS global shortcut. Read `TESTING.md` for precise checks.

Do not mark Mac acceptance complete from CI, headless browser tests, simulated permissions, or a recording without audible evidence. Global shortcuts, real Accessibility/Screen Recording permissions, and audible playback require verification on a real Apple Silicon Mac. Keep manual checks open until verified. Never claim the next milestone or release is ready while a required gate remains open.

Keep changes small and reviewable. No automatic merging, release publication, notarization, store submission, or external distribution without explicit approval. Do not change unrelated project settings. At the end of each task, report the exact changes, test evidence, remaining blockers, and one concise next action if human input is truly needed.
