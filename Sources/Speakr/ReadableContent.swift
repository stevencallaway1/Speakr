import AppKit
import Foundation
import SpeakrCore

enum ContentSource: Sendable {
    case selection
    case window
    case region
    case demo
    case clipboard
    case service
    case file(URL)
    case image

    var readOrigin: ReadOrigin {
        switch self {
        case .selection: return .selection
        case .window: return .window
        case .region: return .region
        case .demo: return .demo
        case .clipboard: return .clipboard
        case .service: return .service
        case .file: return .file
        case .image: return .image
        }
    }

    var displayName: String {
        switch self {
        case .selection: return "Selection"
        case .window: return "Window"
        case .region: return "Screen region"
        case .demo: return "Demo"
        case .clipboard: return "Clipboard"
        case .service: return "Service"
        case .file(let url): return url.deletingPathExtension().lastPathComponent
        case .image: return "Image"
        }
    }
}

enum PlaybackInsertionMode {
    case replace
    case enqueue
}

enum ReadableContent {
    case text(String, source: ContentSource)
    case file(URL)
    case image(NSImage)
    case document(ImportedDocument)
    /// The output of `SourceRouter` / the chooser — already a fully-formed
    /// structured item, so it skips document import entirely.
    case structured(StructuredReadItem)
}

struct ImportedDocument: Sendable {
    enum Format: String, Sendable {
        case pdf = "PDF"
        case text = "Text"
        case markdown = "Markdown"
        case docx = "DOCX"
        case epub = "EPUB"
        case image = "Image"
    }

    enum ExtractionMethod: String, Sendable {
        case textLayer = "Text"
        case ocr = "OCR"
        case mixed = "Text + OCR"
    }

    let title: String
    let sourceApplication: String?
    let fileURL: URL?
    let pageRange: ClosedRange<Int>?
    let originalFormat: Format
    let extractionMethod: ExtractionMethod
    let usedOCR: Bool
    let text: String

    var source: ContentSource {
        if let fileURL { return .file(fileURL) }
        return originalFormat == .image ? .image : .service
    }
}
