import Foundation
import AVFoundation
import SpeakrCore

/// One synthesized sentence of mono float PCM.
struct AudioChunk {
    let samples: [Float]
    let sampleRate: Double
}

enum SpeechEngineError: LocalizedError {
    case modelNotFound
    case modelLoadFailed
    case synthesisFailed
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotFound: return "The Kokoro voice model was not found in the app bundle."
        case .modelLoadFailed: return "The Kokoro voice model failed to load."
        case .synthesisFailed: return "Speech generation failed."
        case .cancelled: return "Cancelled."
        }
    }
}

/// A local text-to-speech backend. Implementations must be safe to call from
/// a background queue (calls are serialized by the playback pipeline).
protocol SpeechEngine: AnyObject {
    var name: String { get }
    /// Synthesize one sentence. `voice` is a Kokoro speaker ID (system engine
    /// ignores it). `speed` is 0.5–3.0, 1.0 = normal.
    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk
}
