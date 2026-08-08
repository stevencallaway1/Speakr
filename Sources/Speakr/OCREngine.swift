import Foundation
@preconcurrency import Vision
import SpeakrCore
import os.log

/// Local OCR via Apple Vision. Input images are processed in memory and
/// released immediately; recognized text is never logged.
enum OCREngine {
    private static let log = Logger(subsystem: "com.speakr.app", category: "ocr")
    static let minimumConfidence: Float = 0.3

    /// Recognizes text and returns it in reading order (paragraphs/columns).
    static func recognizeText(in image: CGImage) async throws -> String {
        let boxes = try await recognizeBoxes(in: image)
        let text = OCRLayout.orderedText(from: boxes)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadError.noOCRText
        }
        return text
    }

    /// Recognizes text and packages it as a `StructuredReadItem`, carrying
    /// the mean Vision confidence as the item's extraction confidence.
    /// Captured images are never retained past this call.
    static func recognizeStructured(in image: CGImage, origin: ReadOrigin,
                                    title: String) async throws -> StructuredReadItem {
        let observations = try await recognizeBoxesWithConfidence(in: image)
        let boxes = observations.map(\.box)
        let text = OCRLayout.orderedText(from: boxes)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ReadError.noOCRText
        }
        let meanConfidence = observations.isEmpty ? 0 :
            observations.reduce(0) { $0 + Double($1.confidence) } / Double(observations.count)
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return StructuredReadItem(
            sourceType: origin,
            title: title,
            blocks: paragraphs.map(ReadBlock.paragraph),
            confidence: ExtractionConfidence(score: Double(meanConfidence), reasons: ["Vision OCR confidence"]),
            locator: .transient,
            privacy: .transient,
            extractorVersion: "ocr-1")
    }

    static func recognizeBoxes(in image: CGImage) async throws -> [TextBox] {
        try await recognizeBoxesWithConfidence(in: image).map(\.box)
    }

    struct ScoredBox {
        let box: TextBox
        let confidence: Float
    }

    static func recognizeBoxesWithConfidence(in image: CGImage) async throws -> [ScoredBox] {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    Self.log.error("OCR failed: \(error.localizedDescription)")
                    continuation.resume(throwing: ReadError.noOCRText)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                var boxes: [ScoredBox] = []
                for obs in observations {
                    guard let candidate = obs.topCandidates(1).first,
                          candidate.confidence >= minimumConfidence else { continue }
                    // Vision boxes are normalized, bottom-left origin.
                    // Convert to top-left-origin pixel coordinates.
                    let b = obs.boundingBox
                    let frame = CGRect(x: b.minX * width,
                                       y: (1 - b.maxY) * height,
                                       width: b.width * width,
                                       height: b.height * height)
                    boxes.append(ScoredBox(box: TextBox(string: candidate.string, frame: frame),
                                           confidence: candidate.confidence))
                }
                continuation.resume(returning: boxes)
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: ReadError.noOCRText)
                }
            }
        }
    }
}
