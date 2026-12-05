import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum BridgeSocketError: Error, CustomStringConvertible {
    case pathTooLong(String)
    case system(String, Int32)

    public var description: String {
        switch self {
        case .pathTooLong(let path): return "Socket path too long: \(path)"
        case .system(let call, let code): return "\(call) failed: \(String(cString: strerror(code)))"
        }
    }
}

enum POSIXSocket {
    static func makeAddress(_ path: String) throws -> (sockaddr_un, socklen_t) {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < capacity else { throw BridgeSocketError.pathTooLong(path) }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        #if canImport(Darwin)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        #endif
        return (addr, socklen_t(MemoryLayout<sockaddr_un>.size))
    }

    static func newStreamSocket() throws -> Int32 {
        #if canImport(Darwin)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        #else
        let fd = socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        guard fd >= 0 else { throw BridgeSocketError.system("socket", errno) }
        noSigPipe(fd)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        return fd
    }

    static func noSigPipe(_ fd: Int32) {
        #if canImport(Darwin)
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        #endif
    }

    /// Writes all of `data`, retrying on EINTR. Returns false if the peer is gone.
    static func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw -> Bool in
            guard var p = raw.baseAddress else { return true }
            var remaining = raw.count
            while remaining > 0 {
                #if canImport(Darwin)
                let n = Darwin.send(fd, p, remaining, 0)
                #else
                let n = Glibc.send(fd, p, remaining, Int32(MSG_NOSIGNAL))
                #endif
                if n < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                remaining -= n
                p = p.advanced(by: n)
            }
            return true
        }
    }

    /// Blocking read of up to `max` bytes; empty on EOF or error.
    static func readSome(_ fd: Int32, max: Int = 64 * 1024) -> Data {
        var buffer = [UInt8](repeating: 0, count: max)
        while true {
            let n = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, max) }
            if n < 0 && errno == EINTR { continue }
            return n > 0 ? Data(buffer[0..<n]) : Data()
        }
    }

    /// The connecting process's user ID, where the platform can tell.
    static func peerUID(_ fd: Int32) -> uid_t? {
        #if canImport(Darwin)
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 ? uid : nil
        #else
        return nil
        #endif
    }
}

/// Connects to the app's socket (used by speakr-bridge and the self-test).
public enum BridgeSocketClient {
    public static func connect(path: String) throws -> Int32 {
        let fd = try POSIXSocket.newStreamSocket()
        var (addr, length) = try POSIXSocket.makeAddress(path)
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                #if canImport(Darwin)
                Darwin.connect(fd, $0, length)
                #else
                Glibc.connect(fd, $0, length)
                #endif
            }
        }
        guard result == 0 else {
            let code = errno
            close(fd)
            throw BridgeSocketError.system("connect", code)
        }
        return fd
    }

    public static func write(_ fd: Int32, _ data: Data) -> Bool {
        POSIXSocket.writeAll(fd, data)
    }

    public static func read(_ fd: Int32) -> Data {
        POSIXSocket.readSome(fd)
    }
}

/// The app end of the bridge: a Unix socket in Application Support that one
/// speakr-bridge process at a time connects to. Readable and writable only
/// by the current user (mode 0600, and the peer's uid is checked on macOS).
/// Callbacks run on `queue`.
public final class BridgeSocketServer: @unchecked Sendable {
    public let path: String
    public var onMessage: ((ToApp) -> Void)?
    public var onConnect: (() -> Void)?
    public var onDisconnect: (() -> Void)?

    private let queue: DispatchQueue
    private let io = DispatchQueue(label: "com.speakr.bridge.socket")
    private var listenFD: Int32 = -1
    private var listenSource: DispatchSourceRead?
    private var clientFD: Int32 = -1
    private var clientSource: DispatchSourceRead?
    private var decoder = FrameDecoder()
    private var connected = false
    private let lock = NSLock()

    public init(path: String, queue: DispatchQueue = .main) {
        self.path = path
        self.queue = queue
    }

    deinit {
        stop()
    }

    /// True while a speakr-bridge process is connected.
    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return connected
    }

    public func start() throws {
        try FileManager.default.createDirectory(
            at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        unlink(path)
        let fd = try POSIXSocket.newStreamSocket()
        var (addr, length) = try POSIXSocket.makeAddress(path)
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, length) }
        }
        guard bound == 0 else {
            let code = errno
            close(fd)
            throw BridgeSocketError.system("bind", code)
        }
        chmod(path, 0o600)
        guard listen(fd, 4) == 0 else {
            let code = errno
            close(fd)
            throw BridgeSocketError.system("listen", code)
        }
        listenFD = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: io)
        source.setEventHandler { [weak self] in self?.acceptClient() }
        source.setCancelHandler { close(fd) }
        listenSource = source
        source.resume()
    }

    public func stop() {
        io.sync {
            dropClient(notify: false)
            listenSource?.cancel()
            listenSource = nil
            if listenFD >= 0 {
                listenFD = -1
                unlink(path)
            }
        }
    }

    public func send(_ message: FromApp) {
        guard let data = try? BridgeFraming.frame(message) else { return }
        io.async { [weak self] in
            guard let self, self.clientFD >= 0 else { return }
            if !POSIXSocket.writeAll(self.clientFD, data) { self.dropClient(notify: true) }
        }
    }

    // MARK: - On `io`

    private func acceptClient() {
        let fd = accept(listenFD, nil, nil)
        guard fd >= 0 else { return }
        POSIXSocket.noSigPipe(fd)
        if let uid = POSIXSocket.peerUID(fd), uid != getuid() {
            close(fd)
            return
        }
        // A new host process means Chrome reconnected; the newest wins.
        dropClient(notify: true)
        clientFD = fd
        decoder = FrameDecoder()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: io)
        source.setEventHandler { [weak self] in self?.readClient(fd) }
        source.setCancelHandler { close(fd) }
        clientSource = source
        source.resume()
        setConnected(true)
        queue.async { [weak self] in self?.onConnect?() }
    }

    private func readClient(_ fd: Int32) {
        guard fd == clientFD else { return }
        let data = POSIXSocket.readSome(fd)
        if data.isEmpty {
            dropClient(notify: true)
            return
        }
        decoder.append(data)
        do {
            while let frame = try decoder.next() {
                guard let message = try? JSONDecoder().decode(ToApp.self, from: frame) else { continue }
                queue.async { [weak self] in self?.onMessage?(message) }
            }
        } catch {
            dropClient(notify: true)
        }
    }

    private func dropClient(notify: Bool) {
        guard clientFD >= 0 else { return }
        clientSource?.cancel()
        clientSource = nil
        clientFD = -1
        setConnected(false)
        if notify { queue.async { [weak self] in self?.onDisconnect?() } }
    }

    private func setConnected(_ value: Bool) {
        lock.lock()
        connected = value
        lock.unlock()
    }
}
