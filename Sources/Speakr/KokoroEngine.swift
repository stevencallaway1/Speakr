import Foundation
import CSherpaOnnx
import SpeakrCore
import os.log

/// Kokoro TTS via the bundled sherpa-onnx C API. The model loads lazily on
/// first use and can auto-unload after idling to return ~600 MB to the system.
/// All calls are serialized on an internal queue.
final class KokoroEngine: SpeechEngine {
    let name = "Kokoro"

    private let modelDirectory: URL
    private let queue = DispatchQueue(label: "speakr.kokoro", qos: .userInitiated)
    private var tts: OpaquePointer? // const SherpaOnnxOfflineTts *
    private var unloadTimer: DispatchSourceTimer?
    var autoUnload = true
    static let idleUnloadSeconds: TimeInterval = 600
    private static let log = Logger(subsystem: "com.speakr.app", category: "kokoro")

    /// Locates the model: SPEAKR_MODEL_DIR env (dev builds) or
    /// Resources/kokoro in the bundle. Returns nil if neither exists.
    static func locateModel() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let env = ProcessInfo.processInfo.environment["SPEAKR_MODEL_DIR"] {
            candidates.append(URL(fileURLWithPath: env))
        }
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("kokoro"))
        }
        for url in candidates {
            if fm.fileExists(atPath: url.appendingPathComponent("model.int8.onnx").path) {
                return url
            }
        }
        return nil
    }

    init(modelDirectory: URL) {
        self.modelDirectory = modelDirectory
    }

    deinit {
        if let tts { SherpaOnnxDestroyOfflineTts(tts) }
    }

    var isLoaded: Bool { queue.sync { tts != nil } }

    /// Loads the model if needed. Blocking; call off the main thread.
    func preload() throws {
        try queue.sync { try loadLocked() }
    }

    func unload() {
        queue.sync {
            if let tts {
                SherpaOnnxDestroyOfflineTts(tts)
                self.tts = nil
                Self.log.info("Model unloaded after idle")
            }
        }
    }

    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk {
        try queue.sync {
            try loadLocked()
            guard let tts else { throw SpeechEngineError.modelLoadFailed }
            guard let audio = SherpaOnnxOfflineTtsGenerate(tts, text, Int32(voiceID), Float(speed)) else {
                throw SpeechEngineError.synthesisFailed
            }
            defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio) }
            let a = audio.pointee
            guard a.n > 0, let samplePtr = a.samples else {
                throw SpeechEngineError.synthesisFailed
            }
            let samples = Array(UnsafeBufferPointer(start: samplePtr, count: Int(a.n)))
            scheduleUnloadLocked()
            return AudioChunk(samples: samples, sampleRate: Double(a.sample_rate))
        }
    }

    // MARK: - Private (must hold queue)

    private func loadLocked() throws {
        guard tts == nil else { return }
        let dir = modelDirectory
        let model = dir.appendingPathComponent("model.int8.onnx").path
        guard FileManager.default.fileExists(atPath: model) else {
            throw SpeechEngineError.modelNotFound
        }
        Self.log.info("Loading Kokoro model")
        let start = Date()

        // C strings must stay alive through the create call.
        let voices = dir.appendingPathComponent("voices.bin").path
        let tokens = dir.appendingPathComponent("tokens.txt").path
        let dataDir = dir.appendingPathComponent("espeak-ng-data").path
        let dictDir = dir.appendingPathComponent("dict").path
        let lexicon = dir.appendingPathComponent("lexicon-us-en.txt").path

        var config = SherpaOnnxOfflineTtsConfig()
        let created: OpaquePointer? = model.withCString { cModel in
            voices.withCString { cVoices in
                tokens.withCString { cTokens in
                    dataDir.withCString { cData in
                        dictDir.withCString { cDict in
                            lexicon.withCString { cLex in
                                config.model.kokoro.model = cModel
                                config.model.kokoro.voices = cVoices
                                config.model.kokoro.tokens = cTokens
                                config.model.kokoro.data_dir = cData
                                config.model.kokoro.dict_dir = cDict
                                config.model.kokoro.lexicon = cLex
                                config.model.kokoro.length_scale = 1.0
                                config.model.num_threads = 2
                                config.model.debug = 0
                                config.max_num_sentences = 1
                                return "cpu".withCString { cProvider in
                                    config.model.provider = cProvider
                                    return SherpaOnnxCreateOfflineTts(&config)
                                }
                            }
                        }
                    }
                }
            }
        }
        guard let created else {
            Self.log.error("Kokoro model failed to load")
            throw SpeechEngineError.modelLoadFailed
        }
        tts = created
        Self.log.info("Kokoro loaded in \(String(format: "%.2f", -start.timeIntervalSinceNow))s, speakers: \(SherpaOnnxOfflineTtsNumSpeakers(created))")
    }

    private func scheduleUnloadLocked() {
        unloadTimer?.cancel()
        unloadTimer = nil
        guard autoUnload else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.idleUnloadSeconds)
        timer.setEventHandler { [weak self] in
            guard let self, let tts = self.tts else { return }
            SherpaOnnxDestroyOfflineTts(tts)
            self.tts = nil
            Self.log.info("Model unloaded after \(Int(Self.idleUnloadSeconds))s idle")
        }
        timer.resume()
        unloadTimer = timer
    }
}
