# Speakr product vision

Speakr is the private Speechify alternative for Mac. A person selects text, presses one key, and hears it. The page stays on the Mac. Core reading needs no account, subscription, or cloud service.

## Who it is for

People on Apple Silicon Macs who listen to articles, PDFs, and work documents several times a week. That includes readers who want their eyes free, and readers who will not send screen content to a cloud voice service.

## The job

When text is in front of me, in any app, I want to press one key and hear the right words, so I can keep going without reading the screen.

The product wins when that loop is reliable:

1. The right text is spoken.
2. Playback can be paused, skipped, and stopped without losing the place.
3. In Chrome, the page highlights the sentence being spoken.
4. A local voice is good enough to finish the article.
5. Setup does not require a developer.

## What Speakr is

- A local Mac menu bar app with Kokoro, Apple, and optional Chatterbox voices.
- Read This for a selection or the front window, Read Region for text that cannot be selected, and file import for PDF, EPUB, DOCX, Markdown, text, and images.
- Speakr for Chrome, which reads the open page in place and can use the Mac app's local voices.

Speechify voices in the Chrome extension are optional. They send text to Speechify only when the reader chooses that source and saves a key. Local reading never does.

## What Speakr is not

- A Speechify feature clone. Voice typing, celebrity voices, AI chat, quizzes, and a 60-language catalog are out of scope.
- A cross-device listening service. Phone sync and accounts stay out until a later evaluation says otherwise.
- A cloud reader. Core reading must work with Wi-Fi off.

## Success

A milestone passes only when its acceptance criteria in [ROADMAP.md](ROADMAP.md) are met and the evidence is recorded in [PROJECT_STATE.md](PROJECT_STATE.md). Manual Mac checks stay open until a person records the result.

The later reader test, after a build someone else can install, is:

- 4 of 5 target readers reach local audio unaided within 3 minutes of starting install.
- 3 of 5 use Speakr for their own reading on 3 separate days the following week.

Those counts are targets. They are not current traction.

## Constraints

- Development, builds, tests, and packaging run in the cloud, with GitHub Actions as the release builder.
- Local-first architecture and the privacy guarantees in [PRIVACY.md](PRIVACY.md) stay in place.
- No public publish and no paid account or certificate spend without explicit approval.
- One milestone at a time. The next milestone does not start until the current one passes.
