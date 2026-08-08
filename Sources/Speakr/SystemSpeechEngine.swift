import Foundation
import AVFoundation
import SpeakrCore

/// Fallback engine using the built-in macOS voices (AVSpeechSynthesizer).
/// Used for the zero-permission demo before the Kokoro model is available and
/// as an automatic fallback if the model fails to load. Fully local.
final class SystemSpeechEngine: SpeechEngine {
    let name = "System voice"

    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk {
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        if let voice = VoiceCatalog.voice(id: voiceID),
           VoiceCatalog.isSystemVoice(id: voiceID),
           let systemVoice = AVSpeechSynthesisVoice(identifier: voice.modelName) {
            utterance.voice = systemVoice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(identifier: VoiceCatalog.defaultVoice.modelName)
                ?? AVSpeechSynthesisVoice(language: "en-US")
        }
        // Map 0.5–4.5x onto AVSpeech's 0–1 rate scale around the 0.5 default.
        utterance.rate = Float(min(max(0.5 * pow(speed, 0.6), 0.15), 0.95))

        var samples: [Float] = []
        var sampleRate: Double = 22050
        let done = DispatchSemaphore(value: 0)
        var finished = false

        synthesizer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 {
                if !finished { finished = true; done.signal() }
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
        let result = done.wait(timeout: .now() + 30)
        guard result == .success, !samples.isEmpty else {
            throw SpeechEngineError.synthesisFailed
        }
        return AudioChunk(samples: samples, sampleRate: sampleRate)
    }
}
