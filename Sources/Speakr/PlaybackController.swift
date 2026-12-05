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
    private var kokoro: KokoroEngine?
    private let systemEngine = SystemSpeechEngine()
    private let chatterboxEngine = ChatterboxEngine()
    private let audioPlayer = AudioPlayer()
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
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleWillSleep() }
        }
    }

    var kokoroAvailable: Bool { kokoro != nil }
    var chatterboxReferenceClipPath: String { ChatterboxEngine.referenceClipURL().path }

    /// Warm the model in the background so the first read is fast.
    func preloadModel() {
        guard let kokoro else { return }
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
            setState(.idle)
            return
        }
        sentences = split
        self.origin = origin
        self.title = title
        textHash = ResumeStore.hash(of: cleaned)
        timeline = SentenceTimeline()
        self.totalStructuralUnits = totalStructuralUnits
        self.structuralUnitLabel = structuralUnitLabel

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

    // MARK: - Pipeline

    private func startPipeline(at startIndex: Int) {
        let generation = audioPlayer.reset()
        inFlight = 0
        lookaheadTarget = Self.baseLookahead
        pipelineStartTime = DispatchTime.now()
        let sentencesSnapshot = sentences
        let voiceID = sessionVoiceID ?? settings.value.voiceID
        let speed = sessionSpeed ?? settings.value.clampedSpeed
        let engine = selectedEngine(for: voiceID)
        sentenceAnnouncer.reset()
        activeEngineName = engine.name

        // This Task inherits the main actor; synthesis itself runs detached so
        // the UI stays responsive.
        producerTask = Task { [weak self] in
            for i in startIndex..<sentencesSnapshot.count {
                if Task.isCancelled { return }
                // Bound the lookahead window.
                while let self, self.shouldThrottle() {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
                if Task.isCancelled { return }
                let sentence = sentencesSnapshot[i]
                do {
                    let startedAt = DispatchTime.now()
                    var chunk = try await Self.synthesize(
                        engine: engine, text: sentence.text, voiceID: voiceID, speed: speed)
                    chunk.trailingSilence = sentence.endsParagraph
                        ? AudioPlayer.paragraphSilence : AudioPlayer.sentenceSilence
                    if Task.isCancelled { return }
                    guard let self else { return }
                    let wallTime = Double(DispatchTime.now().uptimeNanoseconds
                        - startedAt.uptimeNanoseconds) / 1_000_000_000
                    let audioDuration = Double(chunk.samples.count) / chunk.sampleRate
                    if wallTime > audioDuration {
                        self.lookaheadTarget = Self.slowSynthesisLookahead
                    }
                    let usedFallback = (engine is KokoroEngine) == false
                    self.deliver(chunk: chunk, forSentence: i,
                                 generation: generation, usedFallback: usedFallback)
                } catch {
                    if Task.isCancelled { return }
                    guard let self else { return }
                    let recovered = self.handleSynthesisFailure(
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
        inFlight > lookaheadTarget
    }

    private func selectedEngine(for voiceID: Int) -> SpeechEngine {
        if VoiceCatalog.isChatterboxVoice(id: voiceID) {
            return chatterboxEngine
        }
        if VoiceCatalog.isSystemVoice(id: voiceID) {
            return systemEngine
        }
        return kokoro ?? systemEngine
    }

    private func deliver(chunk: AudioChunk, forSentence index: Int,
                         generation: Int, usedFallback: Bool) {
        guard generation == audioPlayer.currentGeneration else { return }
        inFlight += 1
        timeline.setDuration(Double(chunk.samples.count) / chunk.sampleRate, at: index)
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
            if usedFallback && kokoro != nil {
                HUD.show("Kokoro unavailable — using system voice")
                metrics.recordFallbackToApple()
            }
        } else if index == currentIndex {
            // Playback reached this sentence before its audio was ready.
            announceSentence(index)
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
            closeBrowserSession(.finished)
            stopInternal(savePosition: false)
            if !startNextQueuedContent() {
                setState(.idle)
            }
        } else {
            currentIndex = index + 1
            announceSentence(index + 1)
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

    /// On the first sentence, a Kokoro failure falls back to the system voice
    /// for the whole session. Mid-session failures skip the sentence.
    private func handleSynthesisFailure(sentence: Sentence, index: Int,
                                        generation: Int, error: Error) -> Bool {
        Self.log.error("Synthesis failed at sentence index \(index): \(error.localizedDescription)")
        guard !Task.isCancelled else { return false }
        if state == .preparing && index == currentIndex {
            if kokoro != nil {
                // Retry the whole session on the system engine.
                kokoro = nil
                activeEngineName = systemEngine.name
                HUD.show("Kokoro failed to load — using system voice")
                metrics.recordFallbackToApple()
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
            case .error: closeBrowserSession(.failed("Speakr couldn't generate speech for this page."))
            case .idle: break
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
        guard browserSession == session, state == .playing else { return }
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
        if state == .playing || state == .preparing {
            skip(to: currentIndex)
        }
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
            startReadingPrepared(text: item.speakableText(settings.value.spokenTextPreferences),
                                 origin: item.sourceType, title: item.title,
                                 totalStructuralUnits: item.totalStructuralUnits,
                                 structuralUnitLabel: item.structuralUnitLabel)
            importTask = nil
            return
        }
        do {
            let document = try await importedDocument(for: content)
            guard !Task.isCancelled else { return }
            let isPDF = document.originalFormat == .pdf
            startReadingPrepared(text: document.text, origin: document.source.readOrigin,
                                 title: document.title,
                                 totalStructuralUnits: isPDF ? document.pageRange?.count : nil,
                                 structuralUnitLabel: isPDF ? "Page" : nil)
            importTask = nil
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
