import AppKit
import XCTest
@testable import Speakr

/// Fixture-based coverage for the document formats in TESTING.md and the
/// import spikes. Imports run off the main actor, as they do in the app
/// (PlaybackController wraps DocumentImporter.importFile in Task.detached).
final class DocumentImporterTests: XCTestCase {
    private var fixtures: Fixtures!

    override func setUpWithError() throws {
        fixtures = try Fixtures()
    }

    override func tearDown() {
        fixtures.cleanUp()
    }

    private func importFile(_ url: URL) async throws -> ImportedDocument {
        try await Task.detached { try await DocumentImporter.importFile(url) }.value
    }

    private func assertInOrder(_ text: String, _ needles: [String],
                               file: StaticString = #filePath, line: UInt = #line) {
        var cursor = text.startIndex
        for needle in needles {
            guard let found = text.range(of: needle, options: .caseInsensitive, range: cursor..<text.endIndex) else {
                XCTFail("Expected \"\(needle)\" after the previous match in:\n\(text)", file: file, line: line)
                return
            }
            cursor = found.upperBound
        }
    }

    private func assertThrows(_ expected: DocumentImportError, from url: URL,
                              file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await importFile(url)
            XCTFail("Expected \(expected) for \(url.lastPathComponent)", file: file, line: line)
        } catch let error as DocumentImportError {
            XCTAssertEqual(String(describing: error), String(describing: expected), file: file, line: line)
        } catch {
            XCTFail("Unexpected error \(error)", file: file, line: line)
        }
    }

    // MARK: Plain text and Markdown

    func testPlainTextFile() async throws {
        let url = try fixtures.text("notes.txt", "First line of notes.\n\nSecond paragraph here.")
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .text)
        XCTAssertEqual(doc.title, "notes")
        XCTAssertEqual(doc.extractionMethod, .textLayer)
        XCTAssertFalse(doc.usedOCR)
        assertInOrder(doc.text, ["First line of notes.", "Second paragraph here."])
    }

    func testMarkdownFile() async throws {
        let url = try fixtures.text("readme.md", """
        # Getting started

        Speakr reads **anything** on your Mac.

        - First item in the list
        - Second item in the list

        Final paragraph.
        """)
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .markdown)
        assertInOrder(doc.text, ["Getting started", "anything", "First item", "Second item", "Final paragraph."])
    }

    func testEmptyTextFileIsRejected() async throws {
        let url = try fixtures.text("empty.txt", "  \n\n ")
        await assertThrows(.emptyDocument, from: url)
    }

    func testUnsupportedFileType() async throws {
        let url = try fixtures.bytes("data.speakr-unknown", Data([0x00, 0x01, 0x02]))
        await assertThrows(.unsupportedType, from: url)
    }

    // MARK: PDF

    func testPDFWithTextLayerReadsPagesInOrder() async throws {
        let url = try fixtures.textPDF("report.pdf", pages: [
            "The first page talks about apples.",
            "The second page talks about bananas.",
            "The third page talks about cherries.",
        ], title: "Fruit Report")
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .pdf)
        XCTAssertEqual(doc.title, "Fruit Report")
        XCTAssertEqual(doc.pageRange, 1...3)
        XCTAssertEqual(doc.extractionMethod, .textLayer)
        XCTAssertFalse(doc.usedOCR)
        assertInOrder(doc.text, ["apples", "bananas", "cherries"])
    }

    func testPDFWithoutTitleUsesFileName() async throws {
        let url = try fixtures.textPDF("untitled-scan.pdf", pages: ["Some words on a page."])
        let doc = try await importFile(url)
        XCTAssertEqual(doc.title, "untitled-scan")
    }

    func testScannedPDFFallsBackToOCR() async throws {
        let url = try fixtures.scannedPDF("scan.pdf", text: "Speakr reads scanned pages")
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .pdf)
        XCTAssertTrue(doc.usedOCR)
        XCTAssertEqual(doc.extractionMethod, .ocr)
        assertInOrder(doc.text, ["reads", "scanned"])
    }

    // MARK: Images

    func testImageOCR() async throws {
        let cgImage = try fixtures.renderedText(
            "Text inside an image", size: CGSize(width: 1400, height: 400), fontSize: 72)
        let image = NSImage(cgImage: cgImage, size: NSSize(width: 1400, height: 400))
        let doc = try await DocumentImporter.importImage(image, title: "Screenshot")
        XCTAssertEqual(doc.originalFormat, .image)
        XCTAssertTrue(doc.usedOCR)
        assertInOrder(doc.text, ["inside", "image"])
    }

    // MARK: EPUB

    private func makeEPUB(_ name: String, includeNav: Bool) throws -> URL {
        var manifest: [(id: String, href: String, properties: String?)] = [
            ("intro", "text/zz-intro.xhtml", nil),
            ("ch1", "text/aa-chapter.xhtml", nil),
        ]
        var files: [(String, String)] = [
            ("mimetype", "application/epub+zip"),
            ("META-INF/container.xml", EPUBFixture.container),
            ("OEBPS/text/zz-intro.xhtml", EPUBFixture.chapter("Introduction", paragraphs: ["The intro comes first in the spine."])),
            ("OEBPS/text/aa-chapter.xhtml", EPUBFixture.chapter("Chapter One", paragraphs: [
                "Chapter one begins here.", "It has a second paragraph.",
            ])),
        ]
        if includeNav {
            manifest.append(("nav", "nav.xhtml", "nav"))
            files.append(("OEBPS/nav.xhtml", EPUBFixture.chapter("Contents", paragraphs: ["Navigation table of contents"])))
        }
        files.append(("OEBPS/content.opf", EPUBFixture.package(manifest: manifest, spine: ["intro", "ch1"])))
        return try fixtures.archive(name, files: files)
    }

    func testEPUBReadsChaptersInSpineOrderNotFileOrder() async throws {
        let url = try makeEPUB("book.epub", includeNav: false)
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .epub)
        XCTAssertEqual(doc.title, "book")
        assertInOrder(doc.text, ["Introduction", "intro comes first", "Chapter One", "begins here", "second paragraph"])
    }

    func testEPUBSkipsNavigationDocumentOutsideSpine() async throws {
        let url = try makeEPUB("with-nav.epub", includeNav: true)
        let doc = try await importFile(url)
        XCTAssertFalse(doc.text.contains("Navigation table of contents"))
        assertInOrder(doc.text, ["intro comes first", "begins here"])
    }

    func testCorruptEPUBShowsArchiveError() async throws {
        let url = try fixtures.bytes("broken.epub", Data("this is not a zip file".utf8))
        await assertThrows(.unreadableArchive, from: url)
    }

    // MARK: DOCX

    func testDOCXReadsHeadingsListsAndParagraphsInOrder() async throws {
        let url = try fixtures.archive("letter.docx", files: [
            ("[Content_Types].xml", DOCXFixture.contentTypes),
            ("word/document.xml", DOCXFixture.document([
                ("Heading1", ["Quarterly update"]),
                (nil, ["Revenue grew ", "this quarter", "."]),
                ("ListParagraph", ["Hired two engineers."]),
                ("ListParagraph", ["Shipped the browser companion."]),
                (nil, ["Thanks for reading."]),
            ])),
        ])
        let doc = try await importFile(url)
        XCTAssertEqual(doc.originalFormat, .docx)
        XCTAssertTrue(doc.text.contains("Revenue grew this quarter."), doc.text)
        assertInOrder(doc.text, ["Quarterly update", "Revenue grew", "two engineers", "browser companion", "Thanks for reading."])
    }

    func testDOCXWithoutDocumentXMLShowsArchiveError() async throws {
        let url = try fixtures.archive("empty.docx", files: [("[Content_Types].xml", DOCXFixture.contentTypes)])
        await assertThrows(.unreadableArchive, from: url)
    }

    func testCorruptDOCXShowsArchiveError() async throws {
        let url = try fixtures.bytes("broken.docx", Data(repeating: 0x42, count: 64))
        await assertThrows(.unreadableArchive, from: url)
    }

    // MARK: Structured adaptation

    func testStructuredItemKeepsParagraphsAndPageCount() async throws {
        let url = try fixtures.textPDF("two.pdf", pages: ["Page one text.", "Page two text."])
        let doc = try await importFile(url)
        let item = DocumentImporter.structuredItem(from: doc)
        XCTAssertEqual(item.sourceType, .file)
        XCTAssertEqual(item.totalStructuralUnits, 2)
        XCTAssertEqual(item.structuralUnitLabel, "Page")
        XCTAssertFalse(item.blocks.isEmpty)
    }
}
