import AppKit
import Foundation
import PDFKit
import SpeakrCore
import UniformTypeIdentifiers

enum DocumentImportError: LocalizedError {
    case unsupportedType
    case passwordProtected
    case emptyDocument
    case unreadableImage
    case unreadableArchive

    var errorDescription: String? {
        switch self {
        case .unsupportedType:
            return "Speakr can read PDF, TXT, Markdown, DOCX, EPUB, and common image files."
        case .passwordProtected:
            return "This PDF is password protected."
        case .emptyDocument:
            return "No readable text found in this document."
        case .unreadableImage:
            return "Couldn't read that image."
        case .unreadableArchive:
            return "Couldn't open that document archive."
        }
    }
}

enum DocumentImporter {
    static let supportedTypes: [UTType] = {
        var types: [UTType] = [.pdf, .plainText, .utf8PlainText, .text, .png, .jpeg, .heic, .tiff]
        types.append(UTType(filenameExtension: "epub") ?? UTType(importedAs: "org.idpf.epub-container"))
        types.append(UTType(filenameExtension: "docx") ?? UTType(importedAs: "org.openxmlformats.wordprocessingml.document"))
        return types
    }()
    static let supportedImageTypes: [UTType] = [.png, .jpeg, .heic, .tiff]

    static func importFile(_ url: URL) async throws -> ImportedDocument {
        let values = try url.resourceValues(forKeys: [.contentTypeKey])
        let type = values.contentType ?? UTType(filenameExtension: url.pathExtension)

        if type?.conforms(to: .pdf) == true {
            return try await importPDF(url)
        }
        if type?.conforms(to: .image) == true {
            guard let image = NSImage(contentsOf: url) else { throw DocumentImportError.unreadableImage }
            return try await importImage(image, title: url.deletingPathExtension().lastPathComponent, fileURL: url)
        }
        let pathExtension = url.pathExtension.lowercased()
        if pathExtension == "epub" {
            return try await importEPUB(url)
        }
        if pathExtension == "docx" {
            return try await importDOCX(url)
        }
        let isMarkdown = ["md", "markdown"].contains(pathExtension)
        if type?.conforms(to: .text) == true || isMarkdown {
            let text = try String(contentsOf: url, encoding: .utf8)
            let cleaned = TextCleaner.clean(text)
            guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw DocumentImportError.emptyDocument
            }
            return ImportedDocument(
                title: url.deletingPathExtension().lastPathComponent,
                sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
                fileURL: url,
                pageRange: nil,
                originalFormat: isMarkdown ? .markdown : .text,
                extractionMethod: .textLayer,
                usedOCR: false,
                text: cleaned)
        }

        throw DocumentImportError.unsupportedType
    }

    static func importImage(_ image: NSImage, title: String = "Image", fileURL: URL? = nil) async throws -> ImportedDocument {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw DocumentImportError.unreadableImage
        }
        let text = TextCleaner.clean(try await OCREngine.recognizeText(in: cgImage))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyDocument
        }
        return ImportedDocument(
            title: title,
            sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
            fileURL: fileURL,
            pageRange: nil,
            originalFormat: .image,
            extractionMethod: .ocr,
            usedOCR: true,
            text: text)
    }

    private static func importPDF(_ url: URL) async throws -> ImportedDocument {
        guard let pdf = PDFDocument(url: url) else { throw DocumentImportError.emptyDocument }
        if pdf.isLocked { throw DocumentImportError.passwordProtected }

        var parts: [String] = []
        var usedText = false
        var usedOCR = false

        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            let extracted = normalizePDFPageText(page.string ?? "")
            if extracted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let image = render(page: page),
                   let ocr = try? await OCREngine.recognizeText(in: image),
                   !ocr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    parts.append(ocr)
                    usedOCR = true
                }
            } else {
                parts.append(extracted)
                usedText = true
            }
        }

        let text = TextCleaner.clean(parts.joined(separator: "\n\n"))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyDocument
        }

        return ImportedDocument(
            title: pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String
                ?? url.deletingPathExtension().lastPathComponent,
            sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
            fileURL: url,
            pageRange: pdf.pageCount > 0 ? 1...pdf.pageCount : nil,
            originalFormat: .pdf,
            extractionMethod: usedText && usedOCR ? .mixed : (usedOCR ? .ocr : .textLayer),
            usedOCR: usedOCR,
            text: text)
    }

    private static func importEPUB(_ url: URL) async throws -> ImportedDocument {
        let directory = try unzipToTemporaryDirectory(url)
        defer { try? FileManager.default.removeItem(at: directory) }

        let containerURL = directory.appendingPathComponent("META-INF/container.xml")
        guard let rootfilePath = XMLRootfileParser.parse(url: containerURL) else {
            throw DocumentImportError.unreadableArchive
        }

        let packageURL = directory.appendingPathComponent(rootfilePath)
        let package = EPUBPackageParser.parse(url: packageURL)
        let baseURL = packageURL.deletingLastPathComponent()
        let spineURLs = package.spineHrefs.map { baseURL.appendingPathComponent($0) }
        let contentURLs = spineURLs.isEmpty ? findHTMLFiles(in: directory) : spineURLs
        let parts = contentURLs.compactMap { htmlText(from: $0) }

        let text = TextCleaner.clean(parts.joined(separator: "\n\n"))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyDocument
        }

        return ImportedDocument(
            title: url.deletingPathExtension().lastPathComponent,
            sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
            fileURL: url,
            pageRange: nil,
            originalFormat: .epub,
            extractionMethod: .textLayer,
            usedOCR: false,
            text: text)
    }

    private static func importDOCX(_ url: URL) async throws -> ImportedDocument {
        let directory = try unzipToTemporaryDirectory(url)
        defer { try? FileManager.default.removeItem(at: directory) }

        let documentURL = directory.appendingPathComponent("word/document.xml")
        guard let text = DOCXTextParser.parse(url: documentURL) else {
            throw DocumentImportError.unreadableArchive
        }
        let cleaned = TextCleaner.clean(text)
        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyDocument
        }

        return ImportedDocument(
            title: url.deletingPathExtension().lastPathComponent,
            sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
            fileURL: url,
            pageRange: nil,
            originalFormat: .docx,
            extractionMethod: .textLayer,
            usedOCR: false,
            text: cleaned)
    }

    private static func normalizePDFPageText(_ text: String) -> String {
        text.replacingOccurrences(of: "-\\s*\\n\\s*", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s*\\n\\s*", with: " ", options: .regularExpression)
    }

    private static func unzipToTemporaryDirectory(_ url: URL) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpeakrImport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-qq", "-o", url.path, "-d", directory.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw DocumentImportError.unreadableArchive
        }
        return directory
    }

    private static func htmlText(from url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ]
        if let attributed = try? NSAttributedString(data: data, options: options, documentAttributes: nil) {
            return attributed.string
        }
        guard let html = String(data: data, encoding: .utf8) else { return nil }
        return html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
    }

    private static func findHTMLFiles(in directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles])
        else { return [] }

        return enumerator.compactMap { item in
            guard let url = item as? URL else { return nil }
            let ext = url.pathExtension.lowercased()
            return ["html", "htm", "xhtml"].contains(ext) ? url : nil
        }
        .sorted { $0.path < $1.path }
    }

    private static func render(page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let width = Int(max(bounds.width * scale, 1))
        let height = Int(max(bounds.height * scale, 1))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        context.restoreGState()
        return context.makeImage()
    }
}

private final class XMLRootfileParser: NSObject, XMLParserDelegate {
    private var fullPath: String?

    static func parse(url: URL) -> String? {
        guard let parser = XMLParser(contentsOf: url) else { return nil }
        let delegate = XMLRootfileParser()
        parser.delegate = delegate
        return parser.parse() ? delegate.fullPath : nil
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        guard elementName == "rootfile" else { return }
        fullPath = attributeDict["full-path"]
    }
}

private final class EPUBPackageParser: NSObject, XMLParserDelegate {
    private var manifest: [String: String] = [:]
    private var spineIDs: [String] = []

    var spineHrefs: [String] {
        spineIDs.compactMap { manifest[$0] }
    }

    static func parse(url: URL) -> EPUBPackageParser {
        let delegate = EPUBPackageParser()
        guard let parser = XMLParser(contentsOf: url) else { return delegate }
        parser.delegate = delegate
        _ = parser.parse()
        return delegate
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "item":
            guard let id = attributeDict["id"],
                  let href = attributeDict["href"],
                  let mediaType = attributeDict["media-type"],
                  mediaType.contains("html")
            else { return }
            manifest[id] = href.removingPercentEncoding ?? href
        case "itemref":
            if let idref = attributeDict["idref"] {
                spineIDs.append(idref)
            }
        default:
            break
        }
    }
}

private final class DOCXTextParser: NSObject, XMLParserDelegate {
    private var text = ""
    private var currentRun = ""
    private var isInTextRun = false

    static func parse(url: URL) -> String? {
        guard let parser = XMLParser(contentsOf: url) else { return nil }
        let delegate = DOCXTextParser()
        parser.delegate = delegate
        return parser.parse() ? delegate.text : nil
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if localName(elementName) == "t" {
            currentRun = ""
            isInTextRun = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isInTextRun {
            currentRun += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        switch localName(elementName) {
        case "t":
            text += currentRun
            currentRun = ""
            isInTextRun = false
        case "p":
            text += "\n"
        default:
            break
        }
    }

    private func localName(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }
}

extension DocumentImporter {
    /// Adapts a flat-text `ImportedDocument` into a `StructuredReadItem`.
    /// Deeper structural extraction (real headings, tables, footnotes) is
    /// out of scope here — paragraphs are recovered from blank-line breaks,
    /// which is what the existing parsers already produce.
    static func structuredItem(from document: ImportedDocument) -> StructuredReadItem {
        let paragraphs = document.text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let blocks: [ReadBlock] = paragraphs.isEmpty
            ? [.paragraph(document.text.trimmingCharacters(in: .whitespacesAndNewlines))]
            : paragraphs.map(ReadBlock.paragraph)

        let locator: SourceLocator = document.fileURL.map { .file(path: $0.path, bookmark: nil) } ?? .transient
        let confidence = ExtractionConfidence(score: 1.0, reasons: ["file import"])

        return StructuredReadItem(
            sourceType: document.source.readOrigin,
            title: document.title,
            siteOrApp: document.sourceApplication,
            blocks: blocks,
            confidence: confidence,
            warnings: document.usedOCR ? ["used OCR fallback"] : [],
            locator: locator,
            privacy: .normal,
            extractorVersion: "document-1",
            totalStructuralUnits: document.originalFormat == .pdf ? document.pageRange?.count : nil,
            structuralUnitLabel: document.originalFormat == .pdf ? "Page" : nil)
    }
}

/// Wraps document import (file panel, Finder, drag-drop) as a router
/// extractor. Applicable only when the caller already has a specific file
/// URL — there is no ambient "current document" probing in v1.
struct DocumentExtractor: Extractor {
    let version = "document-1"
    let url: URL

    func extract() async throws -> StructuredReadItem? {
        let document = try await DocumentImporter.importFile(url)
        return DocumentImporter.structuredItem(from: document)
    }
}
