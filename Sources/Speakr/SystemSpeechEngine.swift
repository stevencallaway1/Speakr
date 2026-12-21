import Foundation
import AVFoundation
import SpeakrCore

/// Fallback engine using the built-in macOS voices (AVSpeechSynthesizer).
/// Used for the zero-permission demo before the Kokoro model is available and
/// as an automatic fallback if the model fails to load. Fully local.
final class SystemSpeechEngine: SpeechEngine {
    let name = "System voice"

    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk {
        guard let voice = VoiceCatalog.voice(id: voiceID),
              VoiceCatalog.isSystemVoice(id: voiceID),
              let systemVoice = AVSpeechSynthesisVoice(identifier: voice.modelName) else {
            throw SpeechEngineError.systemVoiceUnavailable
        }
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = systemVoice
        // Map 0.5–4.5x onto AVSpeech's 0–1 rate scale around the 0.5 default.
        utterance.rate = Float(min(max(0.5 * pow(speed, 0.6), 0.15), 0.95))

        var samples: [Float] = []
        var sampleRate: Double = 22050
        let done = DispatchSemaphore(value: 0)
        var finished = false

        synthesizer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer, !finished else { return }
            if pcm.frameLength == 0 {
                finished = true
                done.signal()
                return
            }
            sampleRate = pcm.format.sampleRate
            let frames = Int(pcm.frameLength)
            if let floatData = pcm.floatChannelData {
                samples.append(contentsOf: UnsafeBufferPointer(start: floatData[0], count: frames))
            } else if let int16Data = pcm.int16ChannelData {
                let buf = UnsafeBufferPointer(start: int16Data[0], count: frames)
                samples.append(contentsOf: buf.map { Float($0) / 32768.0 })
            }
        }
        // AVSpeechSynthesizer.write delivers a zero-length buffer at the end.
        let result = withExtendedLifetime(synthesizer) { done.wait(timeout: .now() + 30) }
        guard result == .success else { throw SpeechEngineError.systemSynthesisTimedOut }
        guard samples.contains(where: { $0.isFinite && abs($0) > 0.00001 }) else {
            throw SpeechEngineError.systemSynthesisProducedNoAudio
        }
        return AudioChunk(samples: samples, sampleRate: sampleRate)
    }
}
