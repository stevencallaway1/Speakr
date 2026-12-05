# EPUB and DOCX Import

Status: importers covered by generated-fixture tests in CI (`Tests/SpeakrTests/DocumentImporterTests.swift`); real-world documents still need a manual pass.

Speakr now imports EPUB and DOCX files through `DocumentImporter`.

Implementation notes:

- EPUB files are extracted locally with `/usr/bin/unzip`, then `META-INF/container.xml`
  points to the OPF package. Speakr follows the OPF spine and converts XHTML/HTML files
  into text with `NSAttributedString`'s HTML importer.
- DOCX files are extracted locally with `/usr/bin/unzip`, then `word/document.xml` is
  parsed with `XMLParser` and paragraph text is preserved in reading order.
- Both formats route through `TextCleaner` and the shared playback intake.
- No network calls or cloud services are involved.

Validation checklist:

| Input | Expected result | Status |
|---|---|---|
| Simple EPUB with one chapter | Reads chapter text in spine order | CI |
| Multi-chapter EPUB | Reads chapters in OPF spine order | CI |
| EPUB with navigation/front matter | Reads only spine content | CI |
| Simple DOCX | Reads body paragraphs in order | CI |
| DOCX with headings/lists | Preserves readable paragraph order | CI |
| Unsupported/corrupt archive | Shows clear archive error | CI |

Known limitations:

- EPUB CSS/layout, footnotes, tables, and image alt-text are not reconstructed.
- DOCX tables, comments, headers/footers, track changes, and footnotes are not fully
  modeled yet.
- Password-protected or encrypted archives are expected to fail with the archive error.
