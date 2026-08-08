# Finder Integration Spike

Status: source-side open-file handler and bundle document metadata added; Finder UX validation remains.

Speakr now implements `NSApplicationDelegate.application(_:open:)` and routes
Finder-opened files through the shared `PlaybackController.submit(content:mode:)`
intake. When multiple files are opened together, the first replaces current
playback and the rest are enqueued.

The canonical app plist at `Packaging/Speakr-Info.plist` declares Speakr as an
alternate viewer for readable document and image UTIs:

- `com.adobe.pdf`
- `public.plain-text`
- `public.utf8-plain-text`
- `public.text`
- `net.daringfireball.markdown`
- `org.idpf.epub-container`
- `org.openxmlformats.wordprocessingml.document`
- `public.png`
- `public.jpeg`
- `public.heic`
- `public.tiff`

Validation checklist:

| Finder action | Expected result | Status |
|---|---|---|
| Right-click PDF > Open With > Speakr | Starts reading extracted PDF text | Untested |
| Right-click TXT/MD > Open With > Speakr | Starts reading text file | Untested |
| Right-click PNG/JPEG/HEIC/TIFF > Open With > Speakr | OCRs image, then reads text | Untested |
| Multi-select mixed supported files > Open With > Speakr | Reads first item, queues the rest | Untested |
| Finder Services menu > Read with Speakr | Starts reading selected file URL | Untested |

Notes:

- Run `Scripts/install-packaging-metadata.sh dist/Speakr.app` after building so
  Finder and Launch Services see the document type declarations.
- If Finder does not show Speakr under Open With after registration, rebuild the
  app bundle, run the metadata installer, then force Launch Services registration
  again.
- Add a separate Quick Action only if Finder validation shows Open With or
  Services are too inconsistent for file intake.
