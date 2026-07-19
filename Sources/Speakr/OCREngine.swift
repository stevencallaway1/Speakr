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

    static func recognizeBoxes(in image: CGImage) async throws -> [TextBox] {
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
                var boxes: [TextBox] = []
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
                    boxes.append(TextBox(string: candidate.string, frame: frame))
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
