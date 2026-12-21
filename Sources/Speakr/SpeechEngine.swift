import Foundation
import AVFoundation
import SpeakrCore

/// One synthesized sentence of mono float PCM.
struct AudioChunk {
    let samples: [Float]
    let sampleRate: Double
    /// Silence to append after this chunk. `nil` uses `AudioPlayer`'s default
    /// inter-sentence pad; set to a longer value at paragraph boundaries.
    var trailingSilence: TimeInterval?

    init(samples: [Float], sampleRate: Double, trailingSilence: TimeInterval? = nil) {
        self.samples = samples
        self.sampleRate = sampleRate
        self.trailingSilence = trailingSilence
    }
}

enum SpeechEngineError: LocalizedError {
    case modelNotFound
    case modelLoadFailed
    case synthesisFailed
    case systemVoiceUnavailable
    case systemSynthesisTimedOut
    case systemSynthesisProducedNoAudio
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotFound: return "The Kokoro voice model was not found in the app bundle."
        case .modelLoadFailed: return "The Kokoro voice model failed to load."
        case .synthesisFailed: return "Speech generation failed."
        case .systemVoiceUnavailable: return "The requested Apple voice is unavailable."
        case .systemSynthesisTimedOut: return "Apple speech did not finish producing audio before the timeout."
        case .systemSynthesisProducedNoAudio: return "Apple speech finished without producing audio."
        case .cancelled: return "Cancelled."
        }
    }
}

enum ChatterboxEngineError: LocalizedError {
    case runtimeNotInstalled(URL)
    case referenceClipMissing(URL)
    case helperMissing
    case synthesisFailed(String)
    case outputMissing

    var errorDescription: String? {
        switch self {
        case .runtimeNotInstalled(let url):
            return "Chatterbox is not installed yet. Run Scripts/install-chatterbox-runtime.sh, then reopen Speakr. Expected runtime at \(url.path)."
        case .referenceClipMissing(let url):
            return "Chatterbox needs a voice reference clip. Save a permitted 5–10 second WAV file at \(url.path)."
        case .helperMissing:
            return "The Chatterbox helper script is missing from the app bundle."
        case .synthesisFailed(let message):
            return "Chatterbox speech generation failed. \(message)"
        case .outputMissing:
            return "Chatterbox did not produce audio."
        }
    }
}

/// A local text-to-speech backend. Implementations must be safe to call from
/// a background queue (calls are serialized by the playback pipeline).
protocol SpeechEngine: AnyObject {
    var name: String { get }
    /// Synthesize one sentence using a voice from `VoiceCatalog`.
    /// `speed` is 0.5–4.5, 1.0 = normal.
    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk
}
