# Image OCR Entry Point

Status: explicit image/screenshot file entry point added; manual OCR smoke remains.

Speakr now exposes a first-class menu command, `Read Image/Screenshot...`, which
opens an image-only file picker and routes selected screenshots/images through the
same shared file intake used by drag/drop, Finder, Services, and `Open File...`.

Supported image file types:

- PNG
- JPEG
- HEIC
- TIFF

Validation checklist:

| Input | Expected result | Status |
|---|---|---|
| Screenshot PNG with clear text | OCRs and starts reading | Untested |
| JPEG photo of text | OCRs and starts reading if text is legible | Untested |
| HEIC image | OCRs and starts reading | Untested |
| Blank image | Shows clear empty-document error | Untested |
| Drag image onto Mini Player | OCRs through shared intake | Untested |

Notes:

- This is a local Vision OCR path only; no image content leaves the Mac.
- `Read Screen Region` remains the live-capture entry point. `Read Image/Screenshot...`
  is for saved image files.
