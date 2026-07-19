import Foundation
import AVFoundation
import os.log

/// Streams synthesized sentence buffers through AVAudioEngine. Buffers are
/// scheduled on an AVAudioPlayerNode; completion callbacks report when each
/// sentence has been heard so the pipeline can advance the UI and refill.
final class AudioPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private var generation = 0
    private static let log = Logger(subsystem: "com.speakr.app", category: "audio")

    /// Padding of silence appended after each sentence.
    private let interSentenceSilence = 0.22

    init() {
        engine.attach(player)
        NotificationCenter.default.addObserver(
            self, selector: #selector(configChanged),
            name: .AVAudioEngineConfigurationChange, object: engine)
    }

    /// Invalidate all outstanding completion callbacks and stop output.
    /// Returns the new generation token.
    @discardableResult
    func reset() -> Int {
        generation += 1
        player.stop()
        engine.stop()
        return generation
    }

    var currentGeneration: Int { generation }

    /// Schedule one sentence chunk. `onPlayed` fires (main thread) after the
    /// audio has been heard, unless the player was reset since scheduling.
    func schedule(chunk: AudioChunk, generation gen: Int, onPlayed: @escaping () -> Void) throws {
        guard gen == generation else { return }
        let fmt = try ensureEngineRunning(sampleRate: chunk.sampleRate)

        let silence = Int(chunk.sampleRate * interSentenceSilence)
        let frameCount = AVAudioFrameCount(chunk.samples.count + silence)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frameCount) else {
            throw SpeechEngineError.synthesisFailed
        }
        buffer.frameLength = frameCount
        chunk.samples.withUnsafeBufferPointer { src in
            let dst = buffer.floatChannelData![0]
            dst.update(from: src.baseAddress!, count: chunk.samples.count)
            (dst + chunk.samples.count).update(repeating: 0, count: silence)
        }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                onPlayed()
            }
        }
        if !player.isPlaying { player.play() }
    }

    func pause() {
        player.pause()
    }

    func resume() {
        if engine.isRunning {
            player.play()
        } else {
            try? engine.start()
            player.play()
        }
    }

    // MARK: - Private

    private func ensureEngineRunning(sampleRate: Double) throws -> AVAudioFormat {
        if let format, format.sampleRate == sampleRate, engine.isRunning {
            return format
        }
        let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                channels: 1, interleaved: false)!
        engine.connect(player, to: engine.mainMixerNode, format: fmt)
        format = fmt
        if !engine.isRunning {
            try engine.start()
        }
        return fmt
    }

    /// Output device changed (headphones plugged etc.) — restart the engine;
    /// the playback controller resynthesizes from the current sentence.
    @objc private func configChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NotificationCenter.default.post(name: .speakrAudioInterrupted, object: nil)
            _ = self.reset()
        }
    }
}

extension Notification.Name {
    static let speakrAudioInterrupted = Notification.Name("speakr.audio.interrupted")
}
