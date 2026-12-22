import Foundation
import XCTest
@testable import SpeakrBridgeProtocol

final class BridgeProtocolTests: XCTestCase {
    private func json(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    /// The extension's messages, exactly as Extension/src/shared/bridge.ts builds them.
    func testDecodesExtensionMessages() throws {
        let decoder = JSONDecoder()
        XCTAssertEqual(
            try decoder.decode(ToApp.self, from: json(["type": "hello", "protocol": 1, "client": "speakr-extension", "version": "1.3.0"])),
            .hello(protocol: 1, client: "speakr-extension", version: "1.3.0"))
        XCTAssertEqual(
            try decoder.decode(ToApp.self, from: json([
                "type": "play", "session": "s1", "sentences": ["One.", "Two."], "startIndex": 1,
                "voiceId": 3, "rate": 1.5, "title": "Doc", "launch": true,
            ])),
            .play(session: "s1", sentences: ["One.", "Two."], startIndex: 1, voiceId: 3, rate: 1.5, title: "Doc", launch: true))
        // voiceId undefined in JS is simply absent.
        XCTAssertEqual(
            try decoder.decode(ToApp.self, from: json(["type": "play", "session": "s", "sentences": ["A."], "startIndex": 0, "rate": 1, "title": "", "launch": true])),
            .play(session: "s", sentences: ["A."], startIndex: 0, voiceId: nil, rate: 1, title: "", launch: true))
        XCTAssertEqual(try decoder.decode(ToApp.self, from: json(["type": "seek", "session": "s", "index": 4])), .seek(session: "s", index: 4))
        XCTAssertEqual(try decoder.decode(ToApp.self, from: json(["type": "rate", "session": "s", "rate": 2.25])), .rate(session: "s", rate: 2.25))
        XCTAssertEqual(try decoder.decode(ToApp.self, from: json(["type": "command-result", "id": "c1", "handled": true])),
                       .commandResult(id: "c1", handled: true))
        XCTAssertThrowsError(try decoder.decode(ToApp.self, from: json(["type": "nope"])))
    }

    func testEncodesAppMessagesWithTheExtensionsFieldNames() throws {
        let encoder = JSONEncoder()
        func object(_ message: FromApp) throws -> [String: Any] {
            try JSONSerialization.jsonObject(with: encoder.encode(message)) as! [String: Any]
        }
        let hello = try object(.hello(protocol: 1, app: "Speakr", version: "1.3.0",
                                      voices: [BridgeVoice(id: 3, name: "Heart")], defaultVoiceId: 3, speed: 1.2))
        XCTAssertEqual(hello["type"] as? String, "hello")
        XCTAssertEqual(hello["defaultVoiceId"] as? Int, 3)
        XCTAssertEqual((hello["voices"] as? [[String: Any]])?.first?["name"] as? String, "Heart")

        let sentence = try object(.sentence(session: "s", index: 2, durationMs: 1234))
        XCTAssertEqual(sentence["durationMs"] as? Int, 1234)
        XCTAssertNil(try object(.sentence(session: "s", index: 2, durationMs: nil))["durationMs"])
        XCTAssertEqual(try object(.command(id: "c", name: .readPage))["name"] as? String, "read-page")
        XCTAssertEqual(try object(.command(id: "c", name: .pauseResume))["name"] as? String, "pause-resume")
        XCTAssertEqual(try object(.ended(session: "s", reason: .replaced))["reason"] as? String, "replaced")
        XCTAssertEqual(try object(.link(app: .unavailable))["app"] as? String, "unavailable")
        XCTAssertNil(try object(.error(session: nil, code: "x", message: "y"))["session"])
    }

    func testRoundTripsEveryMessage() throws {
        let toApp: [ToApp] = [
            .hello(protocol: 1, client: "c", version: "v"),
            .play(session: "s", sentences: ["a", "b"], startIndex: 1, voiceId: -101, rate: 0.5, title: "t", launch: false),
            .pause(session: "s"), .resume(session: "s"), .stop(session: "s"),
            .seek(session: "s", index: 9), .rate(session: "s", rate: 4.5), .commandResult(id: "i", handled: false),
        ]
        for message in toApp {
            XCTAssertEqual(try JSONDecoder().decode(ToApp.self, from: JSONEncoder().encode(message)), message)
        }
        let fromApp: [FromApp] = [
            .hello(protocol: 1, app: "a", version: "v", voices: [], defaultVoiceId: 1, speed: 1),
            .sentence(session: "s", index: 0, durationMs: 10), .state(session: "s", state: .paused),
            .finished(session: "s"), .ended(session: "s", reason: .stopped), .command(id: "i", name: .stop),
            .link(app: .connected), .error(session: "s", code: "c", message: "m", index: 2),
        ]
        for message in fromApp {
            XCTAssertEqual(try JSONDecoder().decode(FromApp.self, from: JSONEncoder().encode(message)), message)
        }
    }

    func testFramingSplitsAndJoinsAcrossReads() throws {
        let a = BridgeFraming.frame(Data("{\"a\":1}".utf8))
        let b = BridgeFraming.frame(Data(repeating: 0x41, count: 70_000))
        XCTAssertEqual(Array(a.prefix(4)), [7, 0, 0, 0])
        var decoder = FrameDecoder()
        let stream = a + b
        var frames: [Data] = []
        var offset = 0
        while offset < stream.count {
            let end = min(offset + 1000, stream.count)
            decoder.append(stream.subdata(in: offset..<end))
            while let frame = try decoder.next() { frames.append(frame) }
            offset = end
        }
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames[0], Data("{\"a\":1}".utf8))
        XCTAssertEqual(frames[1].count, 70_000)
    }

    func testFramingRejectsOversizedFrames() {
        var decoder = FrameDecoder(maxFrame: 10)
        decoder.append(BridgeFraming.frame(Data(repeating: 1, count: 11)))
        XCTAssertThrowsError(try decoder.next()) { error in
            XCTAssertEqual(error as? FramingError, .frameTooLarge(11))
        }
    }

    func testHostManifestMatchesChromesFormat() throws {
        let manifest = NativeHostManifest(hostPath: "/Applications/Speakr.app/Contents/MacOS/speakr-bridge")
        let object = try JSONSerialization.jsonObject(with: manifest.json()) as! [String: Any]
        XCTAssertEqual(object["name"] as? String, "com.speakr.bridge")
        XCTAssertEqual(object["type"] as? String, "stdio")
        XCTAssertEqual(object["path"] as? String, "/Applications/Speakr.app/Contents/MacOS/speakr-bridge")
        XCTAssertEqual(object["allowed_origins"] as? [String], ["chrome-extension://jiplihbdkoaamkgganhcogapcipmchne/"])
        XCTAssertEqual(NativeHostManifest.fileName, "com.speakr.bridge.json")
    }

    func testSocketPathDefaultsToApplicationSupport() {
        XCTAssertEqual(BridgeIdentity.socketPath(environment: ["SPEAKR_BRIDGE_SOCKET": "/tmp/x.sock"]), "/tmp/x.sock")
        XCTAssertEqual(BridgeIdentity.defaultSocketPath(home: URL(fileURLWithPath: "/Users/me")),
                       "/Users/me/Library/Application Support/Speakr/bridge.sock")
    }
}
