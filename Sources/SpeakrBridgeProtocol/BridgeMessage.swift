import Foundation

/// Version of the extension ↔ app protocol. Mirrors `BRIDGE_PROTOCOL_VERSION`
/// in Extension/src/shared/bridge.ts; bump both together.
public let bridgeProtocolVersion = 1

/// One voice offered to the extension.
public struct BridgeVoice: Codable, Equatable, Sendable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

public enum BridgePlaybackState: String, Codable, Sendable {
    case preparing, playing, paused
}

public enum BridgeEndReason: String, Codable, Sendable {
    /// Something else started reading in Speakr.
    case replaced
    /// Stopped from Speakr (hotkey, menu, floating controller).
    case stopped
}

public enum BridgeCommand: String, Codable, Sendable {
    /// Read This with a Chromium browser in front: read the active tab in-page.
    case readPage = "read-page"
    case pauseResume = "pause-resume"
    case stop
}

public enum BridgeLinkState: String, Codable, Sendable {
    case connected, unavailable
}

/// Messages from the extension to the app (via speakr-bridge).
public enum ToApp: Equatable, Sendable {
    case hello(protocol: Int, client: String, version: String)
    /// Read `sentences` (already segmented by the extension; indices are
    /// shared) starting at `startIndex`.
    case play(session: String, sentences: [String], startIndex: Int, voiceId: Int?, rate: Double?,
              title: String?, launch: Bool)
    case pause(session: String)
    case resume(session: String)
    case stop(session: String)
    case seek(session: String, index: Int)
    case rate(session: String, rate: Double)
    case commandResult(id: String, handled: Bool)

    public var type: String {
        switch self {
        case .hello: return "hello"
        case .play: return "play"
        case .pause: return "pause"
        case .resume: return "resume"
        case .stop: return "stop"
        case .seek: return "seek"
        case .rate: return "rate"
        case .commandResult: return "command-result"
        }
    }
}

/// Messages from the app (or from speakr-bridge itself, for `link`) to the extension.
public enum FromApp: Equatable, Sendable {
    case hello(protocol: Int, app: String, version: String, voices: [BridgeVoice], defaultVoiceId: Int, speed: Double)
    /// Sentence `index` started playing; `durationMs` is its audio length when known.
    case sentence(session: String, index: Int, durationMs: Int?)
    case state(session: String, state: BridgePlaybackState)
    case finished(session: String)
    case ended(session: String, reason: BridgeEndReason)
    case command(id: String, name: BridgeCommand)
    case link(app: BridgeLinkState)
    case error(session: String?, code: String, message: String, index: Int? = nil)

    public var type: String {
        switch self {
        case .hello: return "hello"
        case .sentence: return "sentence"
        case .state: return "state"
        case .finished: return "finished"
        case .ended: return "ended"
        case .command: return "command"
        case .link: return "link"
        case .error: return "error"
        }
    }
}

private enum Key: String, CodingKey {
    case type, `protocol`, client, version, session, sentences, startIndex, voiceId, rate, title, launch
    case index, id, handled, app, voices, defaultVoiceId, speed, durationMs, state, reason, name, code, message
}

extension ToApp: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        func session() throws -> String { try c.decode(String.self, forKey: .session) }
        switch type {
        case "hello":
            self = .hello(protocol: try c.decode(Int.self, forKey: .protocol),
                          client: try c.decodeIfPresent(String.self, forKey: .client) ?? "",
                          version: try c.decodeIfPresent(String.self, forKey: .version) ?? "")
        case "play":
            self = .play(session: try session(),
                         sentences: try c.decode([String].self, forKey: .sentences),
                         startIndex: try c.decodeIfPresent(Int.self, forKey: .startIndex) ?? 0,
                         voiceId: try c.decodeIfPresent(Int.self, forKey: .voiceId),
                         rate: try c.decodeIfPresent(Double.self, forKey: .rate),
                         title: try c.decodeIfPresent(String.self, forKey: .title),
                         launch: try c.decodeIfPresent(Bool.self, forKey: .launch) ?? false)
        case "pause": self = .pause(session: try session())
        case "resume": self = .resume(session: try session())
        case "stop": self = .stop(session: try session())
        case "seek": self = .seek(session: try session(), index: try c.decode(Int.self, forKey: .index))
        case "rate": self = .rate(session: try session(), rate: try c.decode(Double.self, forKey: .rate))
        case "command-result":
            self = .commandResult(id: try c.decode(String.self, forKey: .id),
                                  handled: try c.decode(Bool.self, forKey: .handled))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unknown message type \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(type, forKey: .type)
        switch self {
        case let .hello(proto, client, version):
            try c.encode(proto, forKey: .protocol)
            try c.encode(client, forKey: .client)
            try c.encode(version, forKey: .version)
        case let .play(session, sentences, startIndex, voiceId, rate, title, launch):
            try c.encode(session, forKey: .session)
            try c.encode(sentences, forKey: .sentences)
            try c.encode(startIndex, forKey: .startIndex)
            try c.encodeIfPresent(voiceId, forKey: .voiceId)
            try c.encodeIfPresent(rate, forKey: .rate)
            try c.encodeIfPresent(title, forKey: .title)
            try c.encode(launch, forKey: .launch)
        case let .pause(session), let .resume(session), let .stop(session):
            try c.encode(session, forKey: .session)
        case let .seek(session, index):
            try c.encode(session, forKey: .session)
            try c.encode(index, forKey: .index)
        case let .rate(session, rate):
            try c.encode(session, forKey: .session)
            try c.encode(rate, forKey: .rate)
        case let .commandResult(id, handled):
            try c.encode(id, forKey: .id)
            try c.encode(handled, forKey: .handled)
        }
    }
}

extension FromApp: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)
        func session() throws -> String { try c.decode(String.self, forKey: .session) }
        switch type {
        case "hello":
            self = .hello(protocol: try c.decode(Int.self, forKey: .protocol),
                          app: try c.decode(String.self, forKey: .app),
                          version: try c.decode(String.self, forKey: .version),
                          voices: try c.decode([BridgeVoice].self, forKey: .voices),
                          defaultVoiceId: try c.decode(Int.self, forKey: .defaultVoiceId),
                          speed: try c.decode(Double.self, forKey: .speed))
        case "sentence":
            self = .sentence(session: try session(), index: try c.decode(Int.self, forKey: .index),
                             durationMs: try c.decodeIfPresent(Int.self, forKey: .durationMs))
        case "state":
            self = .state(session: try session(), state: try c.decode(BridgePlaybackState.self, forKey: .state))
        case "finished": self = .finished(session: try session())
        case "ended":
            self = .ended(session: try session(), reason: try c.decode(BridgeEndReason.self, forKey: .reason))
        case "command":
            self = .command(id: try c.decode(String.self, forKey: .id), name: try c.decode(BridgeCommand.self, forKey: .name))
        case "link": self = .link(app: try c.decode(BridgeLinkState.self, forKey: .app))
        case "error":
            self = .error(session: try c.decodeIfPresent(String.self, forKey: .session),
                          code: try c.decode(String.self, forKey: .code),
                          message: try c.decode(String.self, forKey: .message),
                          index: try c.decodeIfPresent(Int.self, forKey: .index))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unknown message type \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(type, forKey: .type)
        switch self {
        case let .hello(proto, app, version, voices, defaultVoiceId, speed):
            try c.encode(proto, forKey: .protocol)
            try c.encode(app, forKey: .app)
            try c.encode(version, forKey: .version)
            try c.encode(voices, forKey: .voices)
            try c.encode(defaultVoiceId, forKey: .defaultVoiceId)
            try c.encode(speed, forKey: .speed)
        case let .sentence(session, index, durationMs):
            try c.encode(session, forKey: .session)
            try c.encode(index, forKey: .index)
            try c.encodeIfPresent(durationMs, forKey: .durationMs)
        case let .state(session, state):
            try c.encode(session, forKey: .session)
            try c.encode(state, forKey: .state)
        case let .finished(session):
            try c.encode(session, forKey: .session)
        case let .ended(session, reason):
            try c.encode(session, forKey: .session)
            try c.encode(reason, forKey: .reason)
        case let .command(id, name):
            try c.encode(id, forKey: .id)
            try c.encode(name, forKey: .name)
        case let .link(app):
            try c.encode(app, forKey: .app)
        case let .error(session, code, message, index):
            try c.encodeIfPresent(session, forKey: .session)
            try c.encode(code, forKey: .code)
            try c.encode(message, forKey: .message)
            try c.encodeIfPresent(index, forKey: .index)
        }
    }
}
