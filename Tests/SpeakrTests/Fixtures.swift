import AppKit
import CoreText
import Foundation

/// Builds document fixtures on the fly so the repository carries no binary
/// test files. Everything is written under one temporary directory.
final class Fixtures {
    let directory: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpeakrFixtures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }

    func url(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    @discardableResult
    func text(_ name: String, _ contents: String) throws -> URL {
        let url = url(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @discardableResult
    func bytes(_ name: String, _ data: Data) throws -> URL {
        let url = url(name)
        try data.write(to: url)
        return url
    }

    /// A PDF with a real text layer, one string per page.
    func textPDF(_ name: String, pages: [String], title: String? = nil) throws -> URL {
        let url = url(name)
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let info = title.map { [kCGPDFContextTitle as String: $0] as CFDictionary }
        guard let context = CGContext(url as CFURL, mediaBox: &box, info) else {
            throw FixtureError.couldNotCreate(name)
        }
        for page in pages {
            context.beginPDFPage(nil)
            draw(page, in: context, rect: box.insetBy(dx: 72, dy: 72), fontSize: 14)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// A PDF whose only page is a bitmap of `text`: no text layer, so import
    /// has to fall back to OCR, like a scanned page.
    func scannedPDF(_ name: String, text: String) throws -> URL {
        let url = url(name)
        let image = try renderedText(text, size: CGSize(width: 1600, height: 500), fontSize: 64)
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
            throw FixtureError.couldNotCreate(name)
        }
        context.beginPDFPage(nil)
        context.setFillColor(NSColor.white.cgColor)
        context.fill(box)
        context.draw(image, in: CGRect(x: 36, y: 500, width: 540, height: 169))
        context.endPDFPage()
        context.closePDF()
        return url
    }

    /// Black text on white, for OCR.
    func renderedText(_ text: String, size: CGSize, fontSize: CGFloat) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw FixtureError.couldNotCreate("bitmap") }
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        draw(text, in: context, rect: CGRect(origin: .zero, size: size).insetBy(dx: 40, dy: 40), fontSize: fontSize)
        guard let image = context.makeImage() else { throw FixtureError.couldNotCreate("image") }
        return image
    }

    /// Zips `files` (relative path -> contents) with /usr/bin/zip, the
    /// counterpart of the /usr/bin/unzip the importer uses.
    func archive(_ name: String, files: [(String, String)]) throws -> URL {
        let staging = directory.appendingPathComponent("stage-\(UUID().uuidString)", isDirectory: true)
        for (path, contents) in files {
            let file = staging.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: file, atomically: true, encoding: .utf8)
        }
        let output = url(name)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = staging
        process.arguments = ["-q", "-X", "-r", output.path] + files.map(\.0)
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw FixtureError.couldNotCreate(name) }
        try? FileManager.default.removeItem(at: staging)
        return output
    }

    private func draw(_ text: String, in context: CGContext, rect: CGRect, fontSize: CGFloat) {
        let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): NSColor.black.cgColor,
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let frame = CTFramesetterCreateFrame(
            framesetter, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil)
        CTFrameDraw(frame, context)
    }
}

enum FixtureError: Error {
    case couldNotCreate(String)
}

enum EPUBFixture {
    static let container = """
    <?xml version="1.0" encoding="UTF-8"?>
    <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
      <rootfiles>
        <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
      </rootfiles>
    </container>
    """

    static func package(manifest: [(id: String, href: String, properties: String?)], spine: [String]) -> String {
        let items = manifest.map { item in
            let props = item.properties.map { " properties=\"\($0)\"" } ?? ""
            return "    <item id=\"\(item.id)\" href=\"\(item.href)\" media-type=\"application/xhtml+xml\"\(props)/>"
        }.joined(separator: "\n")
        let refs = spine.map { "    <itemref idref=\"\($0)\"/>" }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="id">speakr-fixture</dc:identifier>
            <dc:title>Fixture Book</dc:title>
            <dc:language>en</dc:language>
          </metadata>
          <manifest>
        \(items)
          </manifest>
          <spine>
        \(refs)
          </spine>
        </package>
        """
    }

    static func chapter(_ title: String, paragraphs: [String]) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml"><head><title>\(title)</title></head>
        <body><h1>\(title)</h1>\(paragraphs.map { "<p>\($0)</p>" }.joined())</body></html>
        """
    }
}

enum DOCXFixture {
    static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      <Default Extension="xml" ContentType="application/xml"/>
      <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    </Types>
    """

    /// `paragraphs` items are (style, runs); a paragraph with several runs
    /// checks that split runs are joined without spaces being lost.
    static func document(_ paragraphs: [(style: String?, runs: [String])]) -> String {
        let body = paragraphs.map { p in
            let style = p.style.map { "<w:pPr><w:pStyle w:val=\"\($0)\"/></w:pPr>" } ?? ""
            let runs = p.runs.map { "<w:r><w:t xml:space=\"preserve\">\($0)</w:t></w:r>" }.joined()
            return "<w:p>\(style)\(runs)</w:p>"
        }.joined()
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:body>\(body)</w:body>
        </w:document>
        """
    }
}
