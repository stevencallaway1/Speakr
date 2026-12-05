import Foundation
import SpeakrBridgeProtocol

/// `speakr --bridge-selftest`: runs the browser companion end to end without
/// Chrome or audio hardware. Starts `BrowserBridge` on a temporary socket,
/// launches the bundled speakr-bridge exactly as Chrome would, plays two
/// sentences through it with real Kokoro synthesis (no audio output), and
/// checks the extension would see hello, both sentences with their
/// durations, and the end of the read; then round-trips a Read This command.
@MainActor
enum BridgeSelfTest {
    static func run() -> Int32 {
        guard let hostURL = BrowserCompanionInstaller.hostExecutableURL() else {
            fail("speakr-bridge not found next to the Speakr executable")
            return 2
        }
        guard let modelDir = KokoroEngine.locateModel() else {
            fail("Kokoro model not found")
            return 2
        }
        let socket = "/tmp/speakr-bridge-selftest-\(getpid()).sock"
        let target = SilentSynthesisTarget(engine: KokoroEngine(modelDirectory: modelDir))
        let bridge = BrowserBridge(target: target, socketPath: socket) {
            .hello(protocol: bridgeProtocolVersion, app: "Speakr", version: "selftest",
                   voices: [BridgeVoice(id: 3, name: "Heart")], defaultVoiceId: 3, speed: 1)
        }
        bridge.setEnabled(true)
        defer { bridge.setEnabled(false) }

        let host: FakeChrome
        do {
            host = try FakeChrome(host: hostURL, socket: socket)
        } catch {
            fail("couldn't start speakr-bridge: \(error)")
            return 1
        }
        defer { host.close() }

        let started = Date()
        guard host.waitFor({ $0.contains(.link(app: .connected)) }) else {
            fail("speakr-bridge never connected to the app (got \(host.messages))")
            return 1
        }
        host.send(.hello(protocol: bridgeProtocolVersion, client: "selftest", version: "1.3.0"))
        guard host.waitFor({ $0.contains { if case .hello = $0 { return true } else { return false } } }) else {
            fail("no hello from the app (got \(host.messages))")
            return 1
        }
        host.send(.play(session: "selftest", sentences: ["The bridge works.", "Both sentences arrived."],
                        startIndex: 0, voiceId: 3, rate: 1, title: "Self test", launch: false))
        guard host.waitFor(timeout: 90, { $0.contains(.finished(session: "selftest")) }) else {
            fail("the read didn't finish (got \(host.messages))")
            return 1
        }
        let sentences = host.messages.compactMap { message -> (Int, Int?)? in
            if case let .sentence("selftest", index, duration) = message { return (index, duration) }
            return nil
        }
        guard sentences.map(\.0) == [0, 1], sentences.allSatisfy({ ($0.1 ?? 0) > 300 }) else {
            fail("unexpected sentence events \(sentences)")
            return 3
        }

        // Read This with Chrome in front: the app asks, the extension answers.
        let handled = ResultBox()
        Task { @MainActor in handled.value = await bridge.requestReadPage(timeout: 5) }
        guard host.waitFor({ $0.contains { if case .command(_, .readPage) = $0 { return true } else { return false } } }),
              case let .command(id, _)? = host.messages.last(where: { if case .command = $0 { return true } else { return false } })
        else {
            fail("the read-page command never reached the extension")
            return 3
        }
        host.send(.commandResult(id: id, handled: true))
        let deadline = Date().addingTimeInterval(5)
        while handled.value == nil && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        guard handled.value == true else {
            fail("the command result didn't come back")
            return 3
        }

        let durations = sentences.compactMap(\.1).map(String.init).joined(separator: ", ")
        print("bridge selftest OK: 2 sentences (\(durations) ms), read-page command round trip, in \(String(format: "%.2f", -started.timeIntervalSinceNow))s")
        return 0
    }

    private static func fail(_ message: String) {
        FileHandle.standardError.write(Data("bridge selftest: \(message)\n".utf8))
    }
}

@MainActor
private final class ResultBox {
    var value: Bool?
}

/// Synthesizes each sentence with Kokoro and reports it as started, without
/// playing audio (CI runners have no sound device).
@MainActor
private final class SilentSynthesisTarget: BrowserPlaybackTarget {
    var onBrowserEvent: ((String, BrowserSessionEvent) -> Void)?
    private let engine: SpeechEngine
    private var task: Task<Void, Never>?

    init(engine: SpeechEngine) {
        self.engine = engine
    }

    func startBrowserSession(_ session: String, sentences: [String], startIndex: Int,
                             title: String, voiceID: Int?, speed: Double?) {
        task?.cancel()
        let engine = self.engine
        onBrowserEvent?(session, .state(.preparing))
        task = Task { @MainActor [weak self] in
            for index in startIndex..<sentences.count {
                let text = sentences[index]
                let chunk = try? await Task.detached {
                    try engine.synthesize(text: text, voiceID: voiceID ?? 3, speed: speed ?? 1)
                }.value
                guard !Task.isCancelled, let self else { return }
                guard let chunk else {
                    self.onBrowserEvent?(session, .failed("synthesis failed"))
                    return
                }
                if index == startIndex { self.onBrowserEvent?(session, .state(.playing)) }
                let ms = Int(Double(chunk.samples.count) / chunk.sampleRate * 1000)
                self.onBrowserEvent?(session, .sentence(index: index, durationMs: ms))
            }
            self?.onBrowserEvent?(session, .finished)
        }
    }

    func pauseBrowserSession(_ session: String) {}
    func resumeBrowserSession(_ session: String) {}
    func stopBrowserSession(_ session: String) { task?.cancel() }
    func seekBrowserSession(_ session: String, to index: Int) {}
    func setBrowserSessionSpeed(_ session: String, _ speed: Double) {}
}

/// Plays Chrome's part: runs the host with the extension's origin and
/// speaks framed JSON over its stdin/stdout.
private final class FakeChrome: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    private var decoder = FrameDecoder()
    private var received: [FromApp] = []

    init(host: URL, socket: String) throws {
        process.executableURL = host
        process.arguments = [BridgeIdentity.allowedOrigin]
        var environment = ProcessInfo.processInfo.environment
        environment[BridgeIdentity.socketEnvironmentKey] = socket
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self, !data.isEmpty else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            self.decoder.append(data)
            while let frame = try? self.decoder.next() {
                if let message = try? JSONDecoder().decode(FromApp.self, from: frame) { self.received.append(message) }
            }
        }
        try process.run()
    }

    var messages: [FromApp] {
        lock.lock()
        defer { lock.unlock() }
        return received
    }

    func send(_ message: ToApp) {
        if let frame = try? BridgeFraming.frame(message) { input.fileHandleForWriting.write(frame) }
    }

    /// Spins the main run loop (where the bridge lives) until `condition` holds.
    @MainActor
    func waitFor(timeout: TimeInterval = 10, _ condition: ([FromApp]) -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition(messages) { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return condition(messages)
    }

    func close() {
        output.fileHandleForReading.readabilityHandler = nil
        try? input.fileHandleForWriting.close()
        process.waitUntilExit()
    }
}
