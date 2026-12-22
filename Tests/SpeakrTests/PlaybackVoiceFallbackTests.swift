import AVFoundation
import Foundation
import XCTest
import SpeakrCore
@testable import Speakr

@MainActor
final class PlaybackVoiceFallbackTests: XCTestCase {
    func testAvaFailureRetriesTheSameSentenceAndFinishesInOrder() async {
        await assertRecovery(startIndex: 0, expectedSamples: [1, 2, 3], expectedIndices: [0, 1, 2])
    }

    func testInitialAvaFailureStartsFallbackAtTheRequestedSentence() async {
        await assertRecovery(startIndex: 1, expectedSamples: [2, 3], expectedIndices: [1, 2])
    }

    func testFallbackAudioUsesTheFormatOfAlreadyQueuedAudio() throws {
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 22_050,
                                                 channels: 1, interleaved: false))
        let chunk = AudioChunk(samples: Array(repeating: 0.25, count: 2_400), sampleRate: 24_000,
                               trailingSilence: 0.1)
        let buffer = try AudioPlayer.makeBuffer(from: chunk, outputFormat: format)

        XCTAssertEqual(buffer.format, format)
        XCTAssertEqual(Double(buffer.frameLength) / format.sampleRate, 0.2, accuracy: 0.005)
        guard buffer.frameLength > 3_000 else {
            XCTFail("Converted audio must include the sentence and trailing silence")
            return
        }
        let channel = try XCTUnwrap(buffer.floatChannelData?[0])
        XCTAssertEqual(channel[1_000], 0.25, accuracy: 0.01)
        XCTAssertEqual(channel[3_000], 0, accuracy: 0.01)
    }

    func testVoiceChangeDuringPausedBrowserReadRestartsSameSentenceWithoutPlaying() async {
        let settings = SettingsStore()
        let previousVoice = settings.value.voiceID
        settings.value.voiceID = 3
        defer { settings.value.voiceID = previousVoice }

        let audio = RecordingAudioPlayer()
        let playback = PlaybackController(settings: settings, resumeStore: temporaryResumeStore(),
                                          kokoro: TestVoice(name: "Kokoro") { _, voiceID in Float(voiceID) },
                                          audioPlayer: audio)
        defer { playback.stop() }

        let initial = expectation(description: "Original voice scheduled")
        audio.onScheduled = { if audio.samples.count == 1 { initial.fulfill() } }
        playback.startBrowserSession("test", sentences: ["First.", "Second."], startIndex: 1,
                                     title: "Test", voiceID: nil, speed: 1)
        await fulfillment(of: [initial], timeout: 3)
        playback.pauseBrowserSession("test")

        let replacement = expectation(description: "New voice scheduled")
        audio.onScheduled = { if audio.samples.count == 2 { replacement.fulfill() } }
        settings.value.voiceID = 11
        playback.applySettingsChange()
        await fulfillment(of: [replacement], timeout: 3)

        XCTAssertEqual(playback.currentIndex, 1)
        XCTAssertEqual(playback.state, .paused)
        XCTAssertEqual(audio.samples, [3, 11])
        XCTAssertEqual(audio.startFlags, [true, false])
        playback.resumeBrowserSession("test")
        XCTAssertEqual(playback.state, .playing)
        audio.finishNext()
        XCTAssertEqual(playback.state, .idle)
    }

    func testUnreadableReplacementStopsCurrentAudioAndAdvancesQueue() async {
        let settings = SettingsStore()
        let previousVoice = settings.value.voiceID
        settings.value.voiceID = 3
        defer { settings.value.voiceID = previousVoice }
        let audio = RecordingAudioPlayer()
        let playback = PlaybackController(settings: settings, resumeStore: temporaryResumeStore(),
                                          kokoro: TestVoice(name: "Kokoro") { text, _ in text == "Before." ? 1 : 2 },
                                          audioPlayer: audio)
        defer { playback.stop() }

        let initial = expectation(description: "Initial audio scheduled")
        audio.onScheduled = { if audio.samples.count == 1 { initial.fulfill() } }
        playback.startBrowserSession("test", sentences: ["Before."], startIndex: 0,
                                     title: "Test", voiceID: 3, speed: 1)
        await fulfillment(of: [initial], timeout: 3)

        let next = expectation(description: "The queued item starts after the import fails")
        audio.onScheduled = { if audio.samples.count == 2 { next.fulfill() } }
        let generation = audio.currentGeneration
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
        playback.submit(content: .file(missing))
        XCTAssertGreaterThan(audio.currentGeneration, generation)
        playback.submit(content: .text("After.", source: .demo), mode: .enqueue)
        await fulfillment(of: [next], timeout: 3)
        XCTAssertEqual(audio.samples, [1, 2])
        XCTAssertEqual(playback.queueCount, 0)
        XCTAssertEqual(playback.currentSentenceText, "After.")
    }

    private func temporaryResumeStore() -> ResumeStore {
        ResumeStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    private func assertRecovery(startIndex: Int, expectedSamples: [Float], expectedIndices: [Int],
                                file: StaticString = #filePath, line: UInt = #line) async {
        let audio = RecordingAudioPlayer()
        let playback = PlaybackController(
            settings: SettingsStore(),
            resumeStore: temporaryResumeStore(),
            kokoro: TestVoice(name: "Kokoro") { text, voiceID in
                guard voiceID == 3 else { throw SpeechEngineError.synthesisFailed }
                switch text {
                case "Second.": return 2
                case "Third.": return 3
                default: throw SpeechEngineError.synthesisFailed
                }
            },
            systemEngine: TestVoice(name: "Apple") { text, voiceID in
                guard voiceID == -101, text == "First." else {
                    throw SpeechEngineError.synthesisFailed
                }
                return 1
            },
            audioPlayer: audio)
        defer { playback.stop() }

        var events: [BrowserSessionEvent] = []
        playback.onBrowserEvent = { _, event in events.append(event) }
        let scheduled = expectation(description: "All remaining sentences are scheduled")
        audio.onScheduled = { if audio.samples.count == expectedSamples.count { scheduled.fulfill() } }

        playback.startBrowserSession("test", sentences: ["First.", "Second.", "Third."],
                                     startIndex: startIndex, title: "Test", voiceID: -101, speed: 1)
        await fulfillment(of: [scheduled], timeout: 3)
        audio.onScheduled = nil

        XCTAssertEqual(audio.samples, expectedSamples, file: file, line: line)
        XCTAssertEqual(playback.activeEngineName, "Kokoro", file: file, line: line)
        for index in expectedIndices {
            XCTAssertEqual(playback.currentIndex, index, file: file, line: line)
            audio.finishNext()
        }

        XCTAssertEqual(playback.state, .idle, file: file, line: line)
        XCTAssertEqual(events.compactMap { event in
            if case let .sentence(index, _) = event { return index }
            return nil
        }, expectedIndices, file: file, line: line)
        XCTAssertEqual(events.last, .finished, file: file, line: line)
    }
}

private final class TestVoice: SpeechEngine {
    let name: String
    private let render: (String, Int) throws -> Float

    init(name: String, render: @escaping (String, Int) throws -> Float) {
        self.name = name
        self.render = render
    }

    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk {
        let sample = try render(text, voiceID)
        return AudioChunk(samples: Array(repeating: sample, count: 2_400), sampleRate: 24_000)
    }
}

private final class RecordingAudioPlayer: AudioPlaying {
    private(set) var currentGeneration = 0
    private(set) var samples: [Float] = []
    private(set) var startFlags: [Bool] = []
    private var completions: [() -> Void] = []
    var onScheduled: (() -> Void)?

    func reset() -> Int {
        currentGeneration += 1
        completions.removeAll()
        return currentGeneration
    }

    func shutdown() { _ = reset() }
    func pause() {}
    func resume() {}

    func schedule(chunk: AudioChunk, generation: Int, startPlayback: Bool, onPlayed: @escaping () -> Void) throws {
        guard generation == currentGeneration else { return }
        samples.append(chunk.samples[0])
        startFlags.append(startPlayback)
        completions.append(onPlayed)
        onScheduled?()
    }

    func finishNext() {
        guard !completions.isEmpty else { return }
        completions.removeFirst()()
    }
}
