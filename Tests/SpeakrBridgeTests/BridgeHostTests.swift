import Foundation
import XCTest
import SpeakrBridgeProtocol

/// Collects what the app end of the socket receives.
private final class Inbox: @unchecked Sendable {
    private let lock = NSLock()
    private var messages: [ToApp] = []
    private(set) var connects = 0
    private(set) var disconnects = 0

    func add(_ message: ToApp) { lock.withLock { messages.append(message) } }
    func connected() { lock.withLock { connects += 1 } }
    func disconnected() { lock.withLock { disconnects += 1 } }
    var all: [ToApp] { lock.withLock { messages } }
    var connectCount: Int { lock.withLock { connects } }
    var disconnectCount: Int { lock.withLock { disconnects } }
}

/// Runs the real speakr-bridge binary the way Chrome does: origin as the
/// argument, framed JSON on stdin and stdout.
private final class HostProcess: @unchecked Sendable {
    let process = Process()
    private let stdin = Pipe()
    private let stdout = Pipe()
    private let lock = NSLock()
    private var decoder = FrameDecoder()
    private var received: [FromApp] = []

    init(socket: String, origin: String = BridgeIdentity.allowedOrigin, environment: [String: String] = [:]) throws {
        process.executableURL = productsDirectory.appendingPathComponent("speakr-bridge")
        process.arguments = [origin]
        var env = ProcessInfo.processInfo.environment
        env["SPEAKR_BRIDGE_SOCKET"] = socket
        env.merge(environment) { $1 }
        process.environment = env
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.standardError
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self, !data.isEmpty else { return }
            self.lock.withLock {
                self.decoder.append(data)
                while let frame = try? self.decoder.next() {
                    if let message = try? JSONDecoder().decode(FromApp.self, from: frame) { self.received.append(message) }
                }
            }
        }
        try process.run()
    }

    func send(_ message: ToApp) throws {
        stdin.fileHandleForWriting.write(try BridgeFraming.frame(message))
    }

    func closeStdin() {
        try? stdin.fileHandleForWriting.close()
    }

    var messages: [FromApp] { lock.withLock { received } }

    deinit {
        stdout.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
    }
}

private var productsDirectory: URL {
    #if os(macOS)
    for bundle in Bundle.allBundles where bundle.bundlePath.hasSuffix(".xctest") {
        return bundle.bundleURL.deletingLastPathComponent()
    }
    fatalError("couldn't find the products directory")
    #else
    return Bundle.main.bundleURL
    #endif
}

private func waitUntil(_ timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        Thread.sleep(forTimeInterval: 0.02)
    }
    return condition()
}

final class BridgeHostTests: XCTestCase {
    private var directory: URL!
    private var socketPath: String { directory.appendingPathComponent("b.sock").path }

    override func setUpWithError() throws {
        // Short path: sockaddr_un holds about 100 bytes.
        directory = URL(fileURLWithPath: "/tmp").appendingPathComponent("spk-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func startServer(_ inbox: Inbox) throws -> BridgeSocketServer {
        let server = BridgeSocketServer(path: socketPath, queue: DispatchQueue(label: "test.server"))
        server.onMessage = { inbox.add($0) }
        server.onConnect = { inbox.connected() }
        server.onDisconnect = { inbox.disconnected() }
        try server.start()
        return server
    }

    func testServerAndClientExchangeFrames() throws {
        let inbox = Inbox()
        let server = try startServer(inbox)
        defer { server.stop() }
        let mode = try FileManager.default.attributesOfItem(atPath: socketPath)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)

        let fd = try BridgeSocketClient.connect(path: socketPath)
        defer { close(fd) }
        XCTAssertTrue(waitUntil { server.isConnected })
        XCTAssertTrue(BridgeSocketClient.write(fd, try BridgeFraming.frame(ToApp.pause(session: "s"))))
        XCTAssertTrue(waitUntil { inbox.all == [.pause(session: "s")] })

        server.send(.finished(session: "s"))
        var decoder = FrameDecoder()
        decoder.append(BridgeSocketClient.read(fd))
        let frame = try XCTUnwrap(try decoder.next())
        XCTAssertEqual(try JSONDecoder().decode(FromApp.self, from: frame), .finished(session: "s"))
    }

    func testHostRelaysBothWaysAndReplaysHello() throws {
        let inbox = Inbox()
        let server = try startServer(inbox)
        defer { server.stop() }
        let host = try HostProcess(socket: socketPath)

        XCTAssertTrue(waitUntil { host.messages.contains(.link(app: .connected)) })
        try host.send(.hello(protocol: 1, client: "speakr-extension", version: "1.3.0"))
        try host.send(.play(session: "s1", sentences: ["One.", "Two."], startIndex: 0, voiceId: 3, rate: 1, title: "T", launch: true))
        XCTAssertTrue(waitUntil { inbox.all.count == 2 })
        XCTAssertEqual(inbox.all.first, .hello(protocol: 1, client: "speakr-extension", version: "1.3.0"))

        server.send(.sentence(session: "s1", index: 0, durationMs: 900))
        server.send(.finished(session: "s1"))
        XCTAssertTrue(waitUntil { host.messages.contains(.finished(session: "s1")) })
        XCTAssertTrue(host.messages.contains(.sentence(session: "s1", index: 0, durationMs: 900)))

        // The app quits and comes back: the host says so, reconnects and
        // replays the extension's hello.
        server.stop()
        XCTAssertTrue(waitUntil { host.messages.last == .link(app: .unavailable) })
        let inbox2 = Inbox()
        let server2 = try startServer(inbox2)
        defer { server2.stop() }
        XCTAssertTrue(waitUntil(5) { inbox2.all.first == .hello(protocol: 1, client: "speakr-extension", version: "1.3.0") })
        XCTAssertEqual(host.messages.last, .link(app: .connected))

        host.closeStdin()
        XCTAssertTrue(waitUntil { !host.process.isRunning })
        XCTAssertEqual(host.process.terminationStatus, 0)
    }

    func testHostRefusesOtherExtensions() throws {
        let host = try HostProcess(socket: socketPath, origin: "chrome-extension://abcdefghijklmnopabcdefghijklmnop/")
        host.process.waitUntilExit()
        XCTAssertEqual(host.process.terminationStatus, 1)
        XCTAssertTrue(host.messages.isEmpty)
    }

    func testPlayWithoutTheAppReportsUnavailable() throws {
        let host = try HostProcess(socket: socketPath)
        XCTAssertTrue(waitUntil { host.messages.contains(.link(app: .unavailable)) })
        try host.send(.play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: false))
        XCTAssertTrue(waitUntil {
            host.messages.contains { if case .error("s", "app-unavailable", _, _) = $0 { return true } else { return false } }
        })
    }

    func testPlayLaunchesTheAppAndDeliversOnceItIsUp() throws {
        let inbox = Inbox()
        let marker = directory.appendingPathComponent("launched").path
        // Stand-in for `open -b com.speakr.app`: records the launch; the
        // test then brings the "app" up.
        let host = try HostProcess(socket: socketPath, environment: ["SPEAKR_BRIDGE_LAUNCH": "touch '\(marker)'"])
        XCTAssertTrue(waitUntil { host.messages.contains(.link(app: .unavailable)) })
        try host.send(.hello(protocol: 1, client: "speakr-extension", version: "1.3.0"))
        try host.send(.play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: true))
        XCTAssertTrue(waitUntil { FileManager.default.fileExists(atPath: marker) })
        let server = try startServer(inbox)
        defer { server.stop() }
        XCTAssertTrue(waitUntil {
            inbox.all == [.hello(protocol: 1, client: "speakr-extension", version: "1.3.0"),
                          .play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: true)]
        })
    }

    func testLaunchedAppCannotTouchChromesPipes() throws {
        let inbox = Inbox()
        let marker = directory.appendingPathComponent("launched").path
        let launcher = "echo NOT-A-FRAME; head -c 64 > /dev/null; touch '\(marker)'"
        let host = try HostProcess(socket: socketPath, environment: ["SPEAKR_BRIDGE_LAUNCH": launcher])
        XCTAssertTrue(waitUntil { host.messages.contains(.link(app: .unavailable)) })
        try host.send(.play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: true))
        XCTAssertTrue(waitUntil { FileManager.default.fileExists(atPath: marker) })
        try host.send(.stop(session: "s"))
        let server = try startServer(inbox)
        defer { server.stop() }
        XCTAssertTrue(waitUntil {
            inbox.all == [.play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: true),
                          .stop(session: "s")]
        })
        XCTAssertTrue(waitUntil { host.messages.last == .link(app: .connected) })
    }

    func testLaunchTimesOutWithAClearError() throws {
        let host = try HostProcess(socket: socketPath, environment: ["SPEAKR_BRIDGE_LAUNCH": "true"])
        try host.send(.play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: nil, title: nil, launch: true))
        XCTAssertTrue(waitUntil(12) {
            host.messages.contains { if case .error("s", "app-unavailable", _, _) = $0 { return true } else { return false } }
        })
    }

    func testNewestHostReplacesAnOlderConnection() throws {
        let inbox = Inbox()
        let server = try startServer(inbox)
        defer { server.stop() }
        let first = try BridgeSocketClient.connect(path: socketPath)
        defer { close(first) }
        XCTAssertTrue(waitUntil { inbox.connectCount == 1 })
        let second = try BridgeSocketClient.connect(path: socketPath)
        defer { close(second) }
        XCTAssertTrue(waitUntil { inbox.connectCount == 2 && inbox.disconnectCount == 1 })
        XCTAssertTrue(BridgeSocketClient.write(second, try BridgeFraming.frame(ToApp.stop(session: "x"))))
        XCTAssertTrue(waitUntil { inbox.all == [.stop(session: "x")] })
    }
}
