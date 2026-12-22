import Foundation
import XCTest
import SpeakrBridgeProtocol
@testable import Speakr

/// The app end of the browser companion, driven over its real socket the
/// way speakr-bridge drives it, with playback replaced by a recorder.
@MainActor
final class BrowserBridgeTests: XCTestCase {
    private var directory: URL!
    private var target: RecordingTarget!
    private var bridge: BrowserBridge!

    override func setUp() async throws {
        directory = URL(fileURLWithPath: "/tmp").appendingPathComponent("spk-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        target = RecordingTarget()
        bridge = BrowserBridge(target: target, socketPath: directory.appendingPathComponent("b.sock").path) {
            .hello(protocol: bridgeProtocolVersion, app: "Speakr", version: "test",
                   voices: [BridgeVoice(id: 3, name: "Heart")], defaultVoiceId: 3, speed: 1.2)
        }
        bridge.setEnabled(true)
    }

    override func tearDown() async throws {
        bridge.setEnabled(false)
        try? FileManager.default.removeItem(at: directory)
    }

    private func connect() async throws -> SocketPeer {
        let peer = try SocketPeer(path: directory.appendingPathComponent("b.sock").path)
        peer.send(.hello(protocol: bridgeProtocolVersion, client: "tests", version: "1.3.0"))
        try await waitUntil { peer.messages.contains { if case .hello = $0 { return true } else { return false } } }
        return peer
    }

    func testHelloReportsVoicesAndMarksTheExtensionConnected() async throws {
        XCTAssertEqual(bridge.status, .waiting)
        let peer = try await connect()
        defer { peer.close() }
        XCTAssertEqual(peer.messages.first, .hello(protocol: bridgeProtocolVersion, app: "Speakr", version: "test",
                                                   voices: [BridgeVoice(id: 3, name: "Heart")],
                                                   defaultVoiceId: 3, speed: 1.2))
        XCTAssertEqual(bridge.status, .connected(extensionVersion: "1.3.0"))
        XCTAssertTrue(bridge.isExtensionConnected)
    }

    func testRequestsDrivePlaybackAndProgressGoesBack() async throws {
        let peer = try await connect()
        defer { peer.close() }
        peer.send(.play(session: "s1", sentences: ["One.", "Two."], startIndex: 1, voiceId: 12, rate: 1.5,
                        title: "Page", launch: false))
        peer.send(.pause(session: "s1"))
        peer.send(.resume(session: "s1"))
        peer.send(.seek(session: "s1", index: 0))
        peer.send(.rate(session: "s1", rate: 2))
        try await waitUntil { self.target.calls.count == 5 }
        XCTAssertEqual(target.calls, [
            "start s1 [One.|Two.] from 1 voice 12 speed 1.5 \"Page\"",
            "pause s1", "resume s1", "seek s1 0", "speed s1 2.0",
        ])

        target.emit("s1", .state(.playing))
        target.emit("s1", .sentence(index: 0, durationMs: 900))
        target.emit("s1", .finished)
        try await waitUntil { peer.messages.contains(.finished(session: "s1")) }
        XCTAssertEqual(Array(peer.messages.dropFirst()), [
            .state(session: "s1", state: .playing),
            .sentence(session: "s1", index: 0, durationMs: 900),
            .finished(session: "s1"),
        ])
    }

    func testFailuresAndEndingsAreReported() async throws {
        let peer = try await connect()
        defer { peer.close() }
        target.emit("s1", .failed("no voice", index: 1))
        target.emit("s2", .ended(.replaced))
        try await waitUntil { peer.messages.count == 3 }
        XCTAssertEqual(Array(peer.messages.dropFirst()), [
            .error(session: "s1", code: "playback-failed", message: "no voice", index: 1),
            .ended(session: "s2", reason: .replaced),
        ])
    }

    func testChromeGoingAwayStopsItsSession() async throws {
        let peer = try await connect()
        peer.send(.play(session: "s1", sentences: ["One."], startIndex: 0, voiceId: nil, rate: nil,
                        title: nil, launch: true))
        try await waitUntil { self.target.calls.count == 1 }
        peer.close()
        try await waitUntil { self.target.calls.last == "stop s1" }
        XCTAssertEqual(bridge.status, .waiting)
    }

    func testReadPageCommandRoundTrip() async throws {
        let peer = try await connect()
        defer { peer.close() }
        async let handled = bridge.requestReadPage(timeout: 5)
        try await waitUntil { peer.messages.contains { if case .command = $0 { return true } else { return false } } }
        guard case let .command(id, name)? = peer.messages.last else { return XCTFail("no command") }
        XCTAssertEqual(name, .readPage)
        peer.send(.commandResult(id: id, handled: true))
        let result = await handled
        XCTAssertTrue(result)
    }

    func testReadPageFallsThroughWhenUnansweredOrDisconnected() async throws {
        let unconnected = await bridge.requestReadPage(timeout: 0.2)
        XCTAssertFalse(unconnected)
        let peer = try await connect()
        defer { peer.close() }
        let unanswered = await bridge.requestReadPage(timeout: 0.3)
        XCTAssertFalse(unanswered)
    }

    func testDisablingClosesTheSocket() async throws {
        bridge.setEnabled(false)
        XCTAssertEqual(bridge.status, .off)
        XCTAssertThrowsError(try SocketPeer(path: directory.appendingPathComponent("b.sock").path))
    }

    func testInstallerRegistersChromeAndOnlyInstalledBrowsers() throws {
        let support = directory.appendingPathComponent("Application Support")
        try FileManager.default.createDirectory(at: support.appendingPathComponent("BraveSoftware/Brave-Browser"),
                                                withIntermediateDirectories: true)
        let registered = try BrowserCompanionInstaller.install(hostPath: "/Applications/Speakr.app/Contents/MacOS/speakr-bridge",
                                                               applicationSupport: support)
        XCTAssertEqual(registered, ["Google Chrome", "Brave"])
        let manifest = support.appendingPathComponent("Google/Chrome/NativeMessagingHosts/com.speakr.bridge.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any]
        XCTAssertEqual(json?["name"] as? String, "com.speakr.bridge")
        XCTAssertEqual(json?["path"] as? String, "/Applications/Speakr.app/Contents/MacOS/speakr-bridge")
        XCTAssertEqual(json?["allowed_origins"] as? [String], [BridgeIdentity.allowedOrigin])
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: support.appendingPathComponent("Microsoft Edge/NativeMessagingHosts").path))

        BrowserCompanionInstaller.uninstall(applicationSupport: support)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manifest.path))
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool,
                           file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("Timed out waiting", file: file, line: line)
                throw CancellationError()
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

@MainActor
private final class RecordingTarget: BrowserPlaybackTarget {
    var onBrowserEvent: ((String, BrowserSessionEvent) -> Void)?
    private(set) var calls: [String] = []

    func emit(_ session: String, _ event: BrowserSessionEvent) {
        onBrowserEvent?(session, event)
    }

    func startBrowserSession(_ session: String, sentences: [String], startIndex: Int,
                             title: String, voiceID: Int?, speed: Double?) {
        let voice = voiceID.map(String.init) ?? "default"
        let rate = speed.map { String($0) } ?? "default"
        calls.append("start \(session) [\(sentences.joined(separator: "|"))] from \(startIndex) voice \(voice) speed \(rate) \"\(title)\"")
    }
    func pauseBrowserSession(_ session: String) { calls.append("pause \(session)") }
    func resumeBrowserSession(_ session: String) { calls.append("resume \(session)") }
    func stopBrowserSession(_ session: String) { calls.append("stop \(session)") }
    func seekBrowserSession(_ session: String, to index: Int) { calls.append("seek \(session) \(index)") }
    func setBrowserSessionSpeed(_ session: String, _ speed: Double) { calls.append("speed \(session) \(speed)") }
}

/// Stands in for speakr-bridge: a socket client speaking framed JSON.
private final class SocketPeer: @unchecked Sendable {
    private let fd: Int32
    private let lock = NSLock()
    private var received: [FromApp] = []
    private var closed = false

    init(path: String) throws {
        fd = try BridgeSocketClient.connect(path: path)
        let fd = self.fd
        Thread.detachNewThread { [weak self] in
            var decoder = FrameDecoder(maxFrame: BridgeFraming.maxToChrome)
            while true {
                let data = BridgeSocketClient.read(fd)
                if data.isEmpty { return }
                decoder.append(data)
                while let frame = try? decoder.next() {
                    guard let message = try? JSONDecoder().decode(FromApp.self, from: frame) else { continue }
                    guard let self else { return }
                    self.lock.lock()
                    self.received.append(message)
                    self.lock.unlock()
                }
            }
        }
    }

    var messages: [FromApp] {
        lock.lock()
        defer { lock.unlock() }
        return received
    }

    func send(_ message: ToApp) {
        _ = BridgeSocketClient.write(fd, try! BridgeFraming.frame(message))
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        closed = true
        shutdown(fd, Int32(SHUT_RDWR))
        Darwin.close(fd)
    }
}
