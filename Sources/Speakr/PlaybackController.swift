import Foundation
import AppKit
import SpeakrCore
import os.log

/// The central playback state machine. Owns the sentence list, the synthesis
/// producer task, and the audio player. All published state is main-actor.
@MainActor
final class PlaybackController: ObservableObject {
    @Published private(set) var state: PlaybackState = .idle
    @Published private(set) var sentences: [Sentence] = []
    @Published private(set) var currentIndex: Int = 0
    @Published private(set) var origin: ReadOrigin = .selection
    @Published private(set) var activeEngineName: String = ""

    private let settings: SettingsStore
    private let resumeStore: ResumeStore
    private var kokoro: KokoroEngine?
    private let systemEngine = SystemSpeechEngine()
    private let audioPlayer = AudioPlayer()
    private static let log = Logger(subsystem: "com.speakr.app", category: "playback")

    /// Sentences synthesized ahead of the one currently playing.
    private let lookahead = 3
    private var producerTask: Task<Void, Never>?
    private var inFlight = 0          // scheduled but not yet played back
    private var textHash: String = ""

    var onStateChange: (() -> Void)?

    init(settings: SettingsStore, resumeStore: ResumeStore) {
        self.settings = settings
        self.resumeStore = resumeStore
        if let modelDir = KokoroEngine.locateModel() {
            kokoro = KokoroEngine(modelDirectory: modelDir)
            kokoro?.autoUnload = settings.value.autoUnloadModel
        } else {
            Self.log.error("Kokoro model not found; using system voice fallback")
        }
        NotificationCenter.default.addObserver(
            forName: .speakrAudioInterrupted, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleAudioInterruption() }
        }
    }

    var kokoroAvailable: Bool { kokoro != nil }

    /// Warm the model in the background so the first read is fast.
    func preloadModel() {
        guard let kokoro else { return }
        Task.detached(priority: .utility) {
            try? kokoro.preload()
        }
    }

    // MARK: - Commands

    /// Begin reading. Replaces any current session.
    func startReading(text: String, origin: ReadOrigin, fromSentence: Int? = nil) {
        stopInternal(savePosition: true)

        let cleaned = TextCleaner.clean(
            text, options: .init(dedupeRepeatedLines: origin == .window))
        let split = SentenceSplitter.split(cleaned)
        guard !split.isEmpty else {
            HUD.show("No readable text found")
            return
        }
        sentences = split
        self.origin = origin
        textHash = ResumeStore.hash(of: cleaned)

        var startIndex = fromSentence ?? 0
        if fromSentence == nil, origin != .demo,
           let saved = resumeStore.position(for: textHash),
           saved.sentenceCount == split.count {
            startIndex = saved.sentenceIndex
            HUD.show("Resuming from sentence \(startIndex + 1) of \(split.count)")
        }
        currentIndex = min(startIndex, split.count - 1)
        setState(.preparing)
        startPipeline(at: currentIndex)
    }

    func pauseResume() {
        switch state {
        case .playing:
            audioPlayer.pause()
            setState(.paused)
        case .paused:
            audioPlayer.resume()
            setState(.playing)
        default:
            break
        }
    }

    func stop() {
        stopInternal(savePosition: true)
        setState(.idle)
    }

    func nextSentence() { skip(to: currentIndex + 1) }
    func previousSentence() { skip(to: currentIndex - 1) }

    func skip(to index: Int) {
        guard state == .playing || state == .paused || state == .preparing else { return }
        guard index >= 0, index < sentences.count else { return }
        producerTask?.cancel()
        audioPlayer.reset()
        inFlight = 0
        currentIndex = index
        setState(.preparing)
        startPipeline(at: index)
    }

    /// Speed/voice changes restart synthesis from the current sentence so the
    /// change is heard immediately.
    func applySettingsChange() {
        kokoro?.autoUnload = settings.value.autoUnloadModel
        if state == .playing || state == .preparing {
            skip(to: currentIndex)
        }
    }

    func previewVoice(_ voiceID: Int) {
        startReading(text: "This is how I sound. I hope you like my voice.",
                     origin: .demo, fromSentence: 0)
        // Preview uses the requested voice even before settings are saved.
        // (settings store is updated by the caller before invoking preview)
        _ = voiceID
    }

    // MARK: - Pipeline

    private func startPipeline(at startIndex: Int) {
        let generation = audioPlayer.reset()
        inFlight = 0
        let sentencesSnapshot = sentences
        let voiceID = settings.value.voiceID
        let speed = settings.value.clampedSpeed
        let engine: SpeechEngine = kokoro ?? systemEngine
        activeEngineName = engine.name

        producerTask = Task { [weak self] in
            for i in startIndex..<sentencesSnapshot.count {
                if Task.isCancelled { return }
                // Bound the lookahead window (checked on main actor).
                while let self, await self.shouldThrottle() {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
                if Task.isCancelled { return }
                let sentence = sentencesSnapshot[i]
                do {
                    let chunk = try await Self.synthesize(
                        engine: engine, text: sentence.text, voiceID: voiceID, speed: speed)
                    if Task.isCancelled { return }
                    guard let self else { return }
                    let usedFallback = (engine is KokoroEngine) == false
                    await self.deliver(chunk: chunk, forSentence: i,
                                       generation: generation, usedFallback: usedFallback)
                } catch {
                    if Task.isCancelled { return }
                    guard let self else { return }
                    let recovered = await self.handleSynthesisFailure(
                        sentence: sentence, index: i, generation: generation, error: error)
                    if !recovered { return }
                }
            }
        }
    }

    private nonisolated static func synthesize(
        engine: SpeechEngine, text: String, voiceID: Int, speed: Double
    ) async throws -> AudioChunk {
        try await Task.detached(priority: .userInitiated) {
            try engine.synthesize(text: text, voiceID: voiceID, speed: speed)
        }.value
    }

    private func shouldThrottle() -> Bool {
        inFlight > lookahead
    }

    private func deliver(chunk: AudioChunk, forSentence index: Int,
                         generation: Int, usedFallback: Bool) {
        guard generation == audioPlayer.currentGeneration else { return }
        inFlight += 1
        if state == .preparing {
            currentIndex = index
            setState(.playing)
            if usedFallback && kokoro != nil {
                HUD.show("Kokoro unavailable — using system voice")
            }
        }
        try? audioPlayer.schedule(chunk: chunk, generation: generation) { [weak self] in
            guard let self else { return }
            self.inFlight -= 1
            self.sentenceFinished(index)
        }
    }

    private func sentenceFinished(_ index: Int) {
        guard state == .playing || state == .paused else { return }
        if index >= sentences.count - 1 {
            resumeStore.clear(textHash: textHash)
            stopInternal(savePosition: false)
            setState(.idle)
        } else {
            currentIndex = index + 1
            saveResumePosition()
        }
    }

    /// On the first sentence, a Kokoro failure falls back to the system voice
    /// for the whole session. Mid-session failures skip the sentence.
    private func handleSynthesisFailure(sentence: Sentence, index: Int,
                                        generation: Int, error: Error) -> Bool {
        Self.log.error("Synthesis failed at sentence index \(index): \(error.localizedDescription)")
        if state == .preparing && index == currentIndex {
            if kokoro != nil {
                // Retry the whole session on the system engine.
                kokoro = nil
                activeEngineName = systemEngine.name
                HUD.show("Kokoro failed to load — using system voice")
                startPipeline(at: index)
                return false
            }
            setState(.error)
            HUD.show("Speech generation failed")
            return false
        }
        return true // skip this sentence, keep going
    }

    private func stopInternal(savePosition: Bool) {
        producerTask?.cancel()
        producerTask = nil
        audioPlayer.reset()
        inFlight = 0
        if savePosition { saveResumePosition() }
    }

    private func saveResumePosition() {
        guard !textHash.isEmpty, origin != .demo else { return }
        resumeStore.savePosition(textHash: textHash, sentenceIndex: currentIndex,
                                 sentenceCount: sentences.count)
    }

    private func handleAudioInterruption() {
        if state == .playing || state == .preparing {
            skip(to: currentIndex)
        }
    }

    private func setState(_ new: PlaybackState) {
        state = new
        onStateChange?()
    }

    var currentSentenceText: String {
        guard currentIndex < sentences.count else { return "" }
        return sentences[currentIndex].text
    }
}
