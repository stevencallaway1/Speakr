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
    @Published private(set) var title: String = ""
    @Published private(set) var queueCount: Int = 0

    private let settings: SettingsStore
    private let resumeStore: ResumeStore
    private let kokoro: SpeechEngine?
    private let systemEngine: SpeechEngine
    private let chatterboxEngine = ChatterboxEngine()
    private let audioPlayer: AudioPlaying
    private var failedVoiceIDs: Set<Int> = []
    private var activeVoiceID: Int?
    private var pipelineVoiceID: Int?
    private var pipelineSpeed: Double?
    private static let log = Logger(subsystem: "com.speakr.app", category: "playback")

    /// Sentences synthesized ahead of the one currently playing. Raised from
    /// the baseline if synthesis is measured slower than realtime, so
    /// playback has a deeper buffer to draw from.
    private var lookaheadTarget = 3
    private static let baseLookahead = 3
    private static let slowSynthesisLookahead = 5
    private var producerTask: Task<Void, Never>?
    private var inFlight = 0          // scheduled but not yet played back
    private var textHash: String = ""
    private var queuedContent: [ReadableContent] = []
    private var importTask: Task<Void, Never>?
    /// Per-sentence durations, filled in as synthesis produces them, so
    /// skip-by-15-seconds has a time basis to seek against.
    private var timeline = SentenceTimeline()
    /// Page count for documents that have one (PDF today), shown as
    /// "Page N of M" in the floating controller instead of a sentence count.
    private var totalStructuralUnits: Int?
    private var structuralUnitLabel: String?
    /// Local-only, content-free counters (PRD §20). Surfaced in Settings →
    /// Diagnostics.
    private(set) var metrics = PlaybackMetrics()
    private var pipelineStartTime: DispatchTime?

    var onStateChange: (() -> Void)?

    /// The browser companion session being read, if any. Its sentences came
    /// pre-segmented from Speakr for Chrome and keep the extension's indices.
    private(set) var browserSession: String?
    private var sessionVoiceID: Int?
    private var sessionSpeed: Double?
    private var sentenceAnnouncer = SentenceAnnouncer()
    /// Progress of the browser session, for `BrowserBridge` to relay.
    var onBrowserEvent: ((String, BrowserSessionEvent) -> Void)?

    init(settings: SettingsStore, resumeStore: ResumeStore,
         kokoro: SpeechEngine? = KokoroEngine.locateModel().map { KokoroEngine(modelDirectory: $0) },
         systemEngine: SpeechEngine = SystemSpeechEngine(), audioPlayer: AudioPlaying = AudioPlayer()) {
        self.settings = settings
        self.resumeStore = resumeStore
        self.kokoro = kokoro
        self.systemEngine = systemEngine
        self.audioPlayer = audioPlayer
        if let kokoro {
            (kokoro as? KokoroEngine)?.autoUnload = settings.value.autoUnloadModel
        } else {
            Self.log.error("Kokoro model not found; using system voice fallback")
        }
        NotificationCenter.default.addObserver(
            forName: .speakrAudioInterrupted, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleAudioInterruption() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleWillSleep() }
        }
    }

    var kokoroAvailable: Bool { kokoro != nil }
    var chatterboxReferenceClipPath: String { ChatterboxEngine.referenceClipURL().path }

    /// Warm the model in the background so the first read is fast.
    func preloadModel() {
        guard let kokoro = kokoro as? KokoroEngine else { return }
        Task.detached(priority: .utility) {
            try? kokoro.preload()
        }
    }

    // MARK: - Commands

    func submit(content: ReadableContent, mode: PlaybackInsertionMode = .replace) {
        switch mode {
        case .replace:
            closeBrowserSession(.ended(.replaced))
            queuedContent.removeAll()
            queueCount = 0
            importTask?.cancel()
            stopInternal(savePosition: true)
            importTask = Task { [weak self] in
                await self?.prepareAndStart(content: content)
            }
        case .enqueue:
            if state == .idle && importTask == nil {
                submit(content: content, mode: .replace)
            } else {
                queuedContent.append(content)
                queueCount = queuedContent.count
                HUD.show("Added to queue")
            }
        }
    }

    /// Begin reading. Replaces any current session.
    func startReading(text: String, origin: ReadOrigin, fromSentence: Int? = nil) {
        closeBrowserSession(.ended(.replaced))
        queuedContent.removeAll()
        queueCount = 0
        importTask?.cancel()
        importTask = nil
        startReadingPrepared(text: text, origin: origin, title: origin.rawValue.capitalized,
                             fromSentence: fromSentence)
    }

    private func startReadingPrepared(text: String, origin: ReadOrigin, title: String,
                                      fromSentence: Int? = nil,
                                      totalStructuralUnits: Int? = nil,
                                      structuralUnitLabel: String? = nil) {
        closeBrowserSession(.ended(.replaced))
        stopInternal(savePosition: true)

        let cleaned = TextCleaner.clean(
            text, options: .init(dedupeRepeatedLines: origin == .window))
        let split = SentenceSplitter.split(cleaned)
        guard !split.isEmpty else {
            HUD.show("No readable text found")
            if !startNextQueuedContent() { setState(.idle) }
            return
        }
        sentences = split
        self.origin = origin
        self.title = title
        textHash = ResumeStore.hash(of: cleaned)
        timeline = SentenceTimeline()
        failedVoiceIDs.removeAll()
        activeVoiceID = nil
        self.totalStructuralUnits = totalStructuralUnits
        self.structuralUnitLabel = structuralUnitLabel

        var startIndex = fromSentence ?? 0
        if fromSentence == nil, origin != .demo,
           let saved = resumeStore.position(for: textHash),
           saved.sentenceCount == split.count {
            startIndex = saved.sentenceIndex
            HUD.show("Resuming from sentence \(startIndex + 1) of \(split.count)")
        }
        currentIndex = min(max(startIndex, 0), split.count - 1)
        setState(.preparing)
        startPipeline(at: currentIndex)
    }

    func pauseResume() {
        switch state {
        case .playing, .preparing:
            guard producerTask != nil, importTask == nil else { return }
            audioPlayer.pause()
            setState(.paused)
        case .paused:
            if inFlight > 0 {
                audioPlayer.resume()
                setState(.playing)
                announceSentence(currentIndex)
            } else {
                setState(.preparing)
            }
        default:
            break
        }
    }

    func stop() {
        closeBrowserSession(.ended(.stopped))
        importTask?.cancel()
        importTask = nil
        queuedContent.removeAll()
        queueCount = 0
        stopInternal(savePosition: true)
        setState(.idle)
    }

    /// Full engine teardown for app quit — distinct from `stop()`, which
    /// keeps the audio engine warm for the next read.
    func shutdown() {
        producerTask?.cancel()
        producerTask = nil
        audioPlayer.shutdown()
    }

    /// Elapsed time within the current item, using measured sentence
    /// durations — feeds Now Playing / Control Center (PRD §11.4).
    var elapsedTime: TimeInterval { timeline.time(ofIndex: currentIndex) }

    /// Rough page position for documents that have one (PDF today),
    /// estimated proportionally from sentence progress. Nil for
    /// selection/window/region reads and other formats.
    var structuralPosition: (label: String, current: Int, total: Int)? {
        guard let structuralUnitLabel, let totalStructuralUnits,
              let current = StructuralPosition.estimate(
                currentIndex: currentIndex, sentenceCount: sentences.count, totalUnits: totalStructuralUnits)
        else { return nil }
        return (structuralUnitLabel, current, totalStructuralUnits)
    }

    /// Records the PRD §20 headline metric: did this "Read This" invocation
    /// begin correct audio without requiring another capture action?
    func recordReadThisOutcome(succeededWithoutChooser: Bool) {
        metrics.recordReadThisInvocation(succeededWithoutChooser: succeededWithoutChooser)
    }

    /// Records per-source-type extractor success/failure, content-free.
    func recordExtractorResult(sourceType: ReadOrigin, success: Bool) {
        if success {
            metrics.recordExtractorSuccess(sourceType.rawValue)
        } else {
            metrics.recordExtractorFailure(sourceType.rawValue)
        }
    }

    func nextSentence() { skip(to: currentIndex + 1) }
    func previousSentence() { skip(to: currentIndex - 1) }

    /// Time-based skip (PRD §11.3): moves by `seconds` using the durations
    /// measured so far, landing on the containing sentence.
    func skipBackward(_ seconds: TimeInterval = 15) {
        skip(to: timeline.seek(from: currentIndex, by: -seconds))
    }

    func skipForward(_ seconds: TimeInterval = 15) {
        skip(to: timeline.seek(from: currentIndex, by: seconds))
    }

    func skip(to index: Int) {
        restartPipeline(at: index, keepPaused: false)
    }

    private func restartPipeline(at index: Int, keepPaused: Bool) {
        guard producerTask != nil, importTask == nil else { return }
        guard index >= 0, index < sentences.count else { return }
        producerTask?.cancel()
        currentIndex = index
        if !keepPaused { setState(.preparing) }
        startPipeline(at: index)
    }

    /// Speed/voice changes restart synthesis from the current sentence so the
    /// change is heard immediately.
    func applySettingsChange() {
        (kokoro as? KokoroEngine)?.autoUnload = settings.value.autoUnloadModel
        let voiceID = sessionVoiceID ?? settings.value.voiceID
        let speed = sessionSpeed ?? settings.value.clampedSpeed
        guard voiceID != pipelineVoiceID || speed != pipelineSpeed else { return }
        if voiceID != pipelineVoiceID { failedVoiceIDs.removeAll() }
        restartPipeline(at: currentIndex, keepPaused: state == .paused)
    }

    // MARK: - Pipeline

    private struct PlaybackVoice {
        let voice: Voice
        let engine: SpeechEngine
    }

    private func startPipeline(at startIndex: Int) {
        let generation = audioPlayer.reset()
        inFlight = 0
        lookaheadTarget = Self.baseLookahead
        pipelineStartTime = DispatchTime.now()
        let sentencesSnapshot = sentences
        let voiceID = sessionVoiceID ?? settings.value.voiceID
        let speed = sessionSpeed ?? settings.value.clampedSpeed
        pipelineVoiceID = voiceID
        pipelineSpeed = speed
        let voices = playbackVoices(requestedID: voiceID).filter { !failedVoiceIDs.contains($0.voice.id) }
        sentenceAnnouncer.reset()

        // This Task inherits the main actor; synthesis itself runs detached so
        // the UI stays responsive.
        producerTask = Task { [weak self] in
            var index = startIndex
            var candidates = voices[...]
            while index < sentencesSnapshot.count, let candidate = candidates.first {
                while let self, self.inFlight > self.lookaheadTarget {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
                if Task.isCancelled { return }
                let sentence = sentencesSnapshot[index]
                let startedAt = DispatchTime.now()
                var chunk: AudioChunk
                do {
                    chunk = try await Self.synthesize(
                        engine: candidate.engine, text: sentence.text, voiceID: candidate.voice.id, speed: speed)
                } catch {
                    guard !Task.isCancelled, let self, generation == self.audioPlayer.currentGeneration else { return }
                    self.failedVoiceIDs.insert(candidate.voice.id)
                    candidates.removeFirst()
                    let reason = (error as? SpeechEngineError)?.errorDescription ?? "The local engine rejected synthesis."
                    Self.log.error("Voice \(candidate.voice.id) failed at sentence index \(index): \(reason, privacy: .public)")
                    // Retry this index and leave earlier queued audio in place.
                    continue
                }

                guard !Task.isCancelled, let self, generation == self.audioPlayer.currentGeneration else { return }
                chunk.trailingSilence = sentence.endsParagraph
                    ? AudioPlayer.paragraphSilence : AudioPlayer.sentenceSilence
                let wallTime = Double(DispatchTime.now().uptimeNanoseconds - startedAt.uptimeNanoseconds) / 1_000_000_000
                let audioDuration = Double(chunk.samples.count) / chunk.sampleRate
                if wallTime > audioDuration {
                    self.lookaheadTarget = Self.slowSynthesisLookahead
                }
                do {
                    try self.deliver(chunk: chunk, forSentence: index, generation: generation,
                                     voice: candidate, requestedID: voiceID)
                } catch {
                    Self.log.error("Could not schedule audio at sentence index \(index): \(error.localizedDescription)")
                    self.failPlayback(message: "Audio playback failed", index: self.currentIndex)
                    return
                }
                index += 1
            }

            guard index < sentencesSnapshot.count else { return }
            // All available voices failed. Let the earlier sentences finish so
            // the visible and saved position lands on the unread sentence.
            while let self, self.inFlight > 0 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            guard !Task.isCancelled, let self, generation == self.audioPlayer.currentGeneration else { return }
            self.failPlayback(message: "None of the available local voices could generate speech", index: index)
        }
    }

    private nonisolated static func synthesize(
        engine: SpeechEngine, text: String, voiceID: Int, speed: Double
    ) async throws -> AudioChunk {
        try await Task.detached(priority: .userInitiated) {
            try engine.synthesize(text: text, voiceID: voiceID, speed: speed)
        }.value
    }

    private func playbackVoices(requestedID: Int) -> [PlaybackVoice] {
        let requested = VoiceCatalog.voice(id: requestedID) ?? VoiceCatalog.defaultVoice
        var voices: [PlaybackVoice] = []
        if VoiceCatalog.isChatterboxVoice(id: requested.id) {
            voices.append(PlaybackVoice(voice: requested, engine: chatterboxEngine))
        } else if VoiceCatalog.isSystemVoice(id: requested.id) {
            voices.append(PlaybackVoice(voice: requested, engine: systemEngine))
        }
        if let kokoro {
            let voice = voices.isEmpty ? requested : VoiceCatalog.kokoroHeart
            voices.append(PlaybackVoice(voice: voice, engine: kokoro))
        }
        voices += VoiceCatalog.appleFallbackVoices.filter { $0.id != requested.id }.map {
            PlaybackVoice(voice: $0, engine: systemEngine)
        }
        return voices
    }

    private func deliver(chunk: AudioChunk, forSentence index: Int,
                         generation: Int, voice: PlaybackVoice, requestedID: Int) throws {
        try audioPlayer.schedule(chunk: chunk, generation: generation, startPlayback: state != .paused) { [weak self] in
            guard let self else { return }
            self.inFlight -= 1
            self.sentenceFinished(index)
        }
        inFlight += 1
        timeline.setDuration(Double(chunk.samples.count) / chunk.sampleRate, at: index)
        if activeVoiceID != voice.voice.id {
            activeVoiceID = voice.voice.id
            activeEngineName = voice.engine.name
            if voice.voice.id != requestedID {
                if VoiceCatalog.isSystemVoice(id: voice.voice.id) && !VoiceCatalog.isSystemVoice(id: requestedID) {
                    metrics.recordFallbackToApple()
                }
                if browserSession == nil {
                    HUD.show("Using \(voice.voice.displayName) for this read")
                }
            }
        }
        if state == .preparing {
            if let started = pipelineStartTime {
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds)
                    / 1_000_000_000
                metrics.recordTimeToFirstAudio(elapsed)
                pipelineStartTime = nil
            }
            currentIndex = index
            setState(.playing)
            announceSentence(index)
        } else if state == .playing && index == currentIndex {
            // Playback reached this sentence before its audio was ready.
            announceSentence(index)
        }
    }

    private func sentenceFinished(_ index: Int) {
        guard state == .playing || state == .paused else { return }
        if index >= sentences.count - 1 {
            resumeStore.clear(textHash: textHash)
            textHash = ""
            closeBrowserSession(.finished)
            stopInternal(savePosition: false)
            if !startNextQueuedContent() {
                setState(.idle)
            }
        } else {
            currentIndex = index + 1
            if state == .playing && inFlight > 0 { announceSentence(currentIndex) }
            saveResumePosition()
        }
    }

    private func startNextQueuedContent() -> Bool {
        guard !queuedContent.isEmpty else { return false }
        let next = queuedContent.removeFirst()
        queueCount = queuedContent.count
        importTask = Task { [weak self] in
            await self?.prepareAndStart(content: next)
        }
        return true
    }

    private func failPlayback(message: String, index: Int) {
        currentIndex = index
        if browserSession == nil { HUD.show(message) }
        closeBrowserSession(.failed(message, index: index))
        stopInternal(savePosition: true)
        setState(.error)
    }

    private func stopInternal(savePosition: Bool) {
        producerTask?.cancel()
        producerTask = nil
        audioPlayer.reset()
        inFlight = 0
        if savePosition { saveResumePosition() }
    }

    private func saveResumePosition() {
        guard !textHash.isEmpty, origin != .demo, origin != .browser else { return }
        resumeStore.savePosition(textHash: textHash, sentenceIndex: currentIndex,
                                 sentenceCount: sentences.count)
    }

    private func handleAudioInterruption() {
        // Deliberately excludes .paused: a route change (headphones
        // unplugged) while paused should not silently resume playback.
        if state == .playing || state == .preparing {
            skip(to: currentIndex)
        }
    }

    private func handleWillSleep() {
        guard state == .playing || state == .preparing else { return }
        audioPlayer.pause()
        setState(.paused)
        saveResumePosition()
    }

    private func setState(_ new: PlaybackState) {
        state = new
        if browserSession != nil {
            switch new {
            case .preparing: emitBrowserEvent(.state(.preparing))
            case .playing: emitBrowserEvent(.state(.playing))
            case .paused: emitBrowserEvent(.state(.paused))
            case .idle, .error: break
            }
        }
        onStateChange?()
    }

    // MARK: - Browser companion

    /// Reads sentences sent by Speakr for Chrome. They are spoken as given
    /// (no re-splitting) so sentence indices match the page's highlights.
    func startBrowserSession(_ session: String, sentences texts: [String], startIndex: Int,
                             title: String, voiceID: Int?, speed: Double?) {
        closeBrowserSession(.ended(.replaced))
        queuedContent.removeAll()
        queueCount = 0
        importTask?.cancel()
        importTask = nil
        stopInternal(savePosition: true)

        let list = texts.enumerated().map { offset, text in
            Sentence(index: offset, text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard !list.isEmpty else {
            onBrowserEvent?(session, .failed("There was nothing to read on this page."))
            setState(.idle)
            return
        }
        sentences = list
        origin = .browser
        self.title = title.isEmpty ? "Web page" : title
        textHash = ""
        timeline = SentenceTimeline()
        failedVoiceIDs.removeAll()
        activeVoiceID = nil
        totalStructuralUnits = nil
        structuralUnitLabel = nil
        sessionVoiceID = voiceID.flatMap { VoiceCatalog.voice(id: $0) != nil ? $0 : nil }
        sessionSpeed = speed.map { min(max($0, AppSettings.speedRange.lowerBound), AppSettings.speedRange.upperBound) }
        browserSession = session
        currentIndex = min(max(startIndex, 0), list.count - 1)
        setState(.preparing)
        startPipeline(at: currentIndex)
    }

    func pauseBrowserSession(_ session: String) {
        guard browserSession == session, state == .playing || state == .preparing else { return }
        pauseResume()
    }

    func resumeBrowserSession(_ session: String) {
        guard browserSession == session, state == .paused else { return }
        pauseResume()
    }

    func seekBrowserSession(_ session: String, to index: Int) {
        guard browserSession == session else { return }
        skip(to: index)
    }

    func setBrowserSessionSpeed(_ session: String, _ speed: Double) {
        guard browserSession == session else { return }
        sessionSpeed = min(max(speed, AppSettings.speedRange.lowerBound), AppSettings.speedRange.upperBound)
        applySettingsChange()
    }

    /// Stops a session the extension ended, without echoing "stopped" back.
    func stopBrowserSession(_ session: String) {
        guard browserSession == session else { return }
        browserSession = nil
        sessionVoiceID = nil
        sessionSpeed = nil
        stop()
    }

    private func announceSentence(_ index: Int) {
        guard browserSession != nil else { return }
        let known = index < timeline.durations.count ? timeline.durations[index] : nil
        if let announcement = sentenceAnnouncer.announce(index: index, duration: known) {
            emitBrowserEvent(.sentence(index: announcement.index, durationMs: announcement.durationMs))
        }
    }

    private func emitBrowserEvent(_ event: BrowserSessionEvent) {
        guard let session = browserSession else { return }
        onBrowserEvent?(session, event)
    }

    /// Ends the browser session (if any), telling the extension why.
    private func closeBrowserSession(_ event: BrowserSessionEvent) {
        guard let session = browserSession else { return }
        browserSession = nil
        sessionVoiceID = nil
        sessionSpeed = nil
        onBrowserEvent?(session, event)
    }

    var currentSentenceText: String {
        guard currentIndex < sentences.count else { return "" }
        return sentences[currentIndex].text
    }

    private func prepareAndStart(content: ReadableContent) async {
        setState(.preparing)
        if case .structured(let item) = content {
            guard !Task.isCancelled else { return }
            importTask = nil
            startReadingPrepared(text: item.speakableText(settings.value.spokenTextPreferences),
                                 origin: item.sourceType, title: item.title,
                                 totalStructuralUnits: item.totalStructuralUnits,
                                 structuralUnitLabel: item.structuralUnitLabel)
            return
        }
        do {
            let document = try await importedDocument(for: content)
            guard !Task.isCancelled else { return }
            let isPDF = document.originalFormat == .pdf
            importTask = nil
            startReadingPrepared(text: document.text, origin: document.source.readOrigin,
                                 title: document.title,
                                 totalStructuralUnits: isPDF ? document.pageRange?.count : nil,
                                 structuralUnitLabel: isPDF ? "Page" : nil)
        } catch {
            guard !Task.isCancelled else { return }
            importTask = nil
            HUD.show(error.localizedDescription)
            if !startNextQueuedContent() {
                setState(.idle)
            }
        }
    }

    private func importedDocument(for content: ReadableContent) async throws -> ImportedDocument {
        switch content {
        case .text(let text, let source):
            return ImportedDocument(
                title: source.displayName,
                sourceApplication: NSWorkspace.shared.frontmostApplication?.localizedName,
                fileURL: nil,
                pageRange: nil,
                originalFormat: .text,
                extractionMethod: .textLayer,
                usedOCR: false,
                text: text)
        case .file(let url):
            return try await Task.detached(priority: .userInitiated) {
                try await DocumentImporter.importFile(url)
            }.value
        case .image(let image):
            return try await DocumentImporter.importImage(image)
        case .document(let document):
            return document
        case .structured:
            // Handled directly in prepareAndStart(content:) before this is reached.
            fatalError("structured content must be handled by prepareAndStart")
        }
    }
}
