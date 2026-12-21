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

    private func assertRecovery(startIndex: Int, expectedSamples: [Float], expectedIndices: [Int],
                                file: StaticString = #filePath, line: UInt = #line) async {
        let audio = RecordingAudioPlayer()
        let playback = PlaybackController(
            settings: SettingsStore(),
            resumeStore: ResumeStore(fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)),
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
        completions.append(onPlayed)
        onScheduled?()
    }

    func finishNext() {
        guard !completions.isEmpty else { return }
        completions.removeFirst()()
    }
}
