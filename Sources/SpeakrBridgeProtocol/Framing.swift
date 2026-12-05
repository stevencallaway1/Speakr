import Foundation

/// Chrome native messaging framing: a 4-byte little-endian length, then that
/// many bytes of UTF-8 JSON. speakr-bridge reuses it on the app socket so
/// frames pass through unchanged.
public enum BridgeFraming {
    /// Chrome rejects host → extension messages over 1 MB.
    public static let maxToChrome = 1024 * 1024
    /// Chrome allows extension → host messages up to 64 MiB; a long page is
    /// a few hundred KB, so anything near this is a bug.
    public static let maxFromChrome = 64 * 1024 * 1024

    public static func frame(_ payload: Data) -> Data {
        var length = UInt32(payload.count).littleEndian
        var data = Data(bytes: &length, count: 4)
        data.append(payload)
        return data
    }

    public static func frame<T: Encodable>(_ message: T) throws -> Data {
        frame(try JSONEncoder().encode(message))
    }
}

public enum FramingError: Error, Equatable {
    case frameTooLarge(Int)
}

/// Accumulates bytes from a stream and yields complete frames.
public struct FrameDecoder {
    private var buffer = Data()
    private let maxFrame: Int

    public init(maxFrame: Int = BridgeFraming.maxFromChrome) {
        self.maxFrame = maxFrame
    }

    public mutating func append(_ data: Data) {
        buffer.append(data)
    }

    /// The next complete frame's payload, or nil if more bytes are needed.
    public mutating func next() throws -> Data? {
        guard buffer.count >= 4 else { return nil }
        let start = buffer.startIndex
        let length = Int(buffer[start]) | Int(buffer[start + 1]) << 8 | Int(buffer[start + 2]) << 16
            | Int(buffer[start + 3]) << 24
        guard length <= maxFrame else { throw FramingError.frameTooLarge(length) }
        guard buffer.count >= 4 + length else { return nil }
        let payload = buffer.subdata(in: (start + 4)..<(start + 4 + length))
        buffer.removeSubrange(start..<(start + 4 + length))
        return payload
    }
}
