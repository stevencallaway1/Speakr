// speakr-bridge: Chrome's native messaging host for Speakr for Chrome.
//
// Chrome starts this process when the extension connects and talks to it over
// stdin/stdout. It relays frames, unchanged, to the Speakr app's Unix socket
// (~/Library/Application Support/Speakr/bridge.sock), and back. It holds no
// state beyond the extension's last hello (replayed when the app comes up)
// and a short queue while it launches Speakr for a play request.
import Foundation
import SpeakrBridgeProtocol
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

signal(SIGPIPE, SIG_IGN)

func log(_ message: String) {
    FileHandle.standardError.write(Data("speakr-bridge: \(message)\n".utf8))
}

// Chrome passes the calling extension's origin as the first argument.
let origin = CommandLine.arguments.dropFirst().first { $0.hasPrefix("chrome-extension://") }
guard origin == BridgeIdentity.allowedOrigin else {
    log("refusing caller \(origin ?? "(none)")")
    exit(1)
}

let socketPath = BridgeIdentity.socketPath()
let launchTimeout: TimeInterval = 8

final class Relay: @unchecked Sendable {
    private let lock = NSLock()
    private let stdoutLock = NSLock()
    private var socketFD: Int32 = -1
    private var lastHello: Data?
    private var pending: [Data] = []
    private var launchDeadline: Date?
    private var pendingSessions: [String] = []
    private var lastLinkState: BridgeLinkState?
    private let wake = DispatchSemaphore(value: 0)

    // MARK: Chrome side

    func writeToChrome(_ payload: Data) {
        guard payload.count <= BridgeFraming.maxToChrome else {
            log("dropping \(payload.count)-byte message (over Chrome's 1 MB limit)")
            return
        }
        stdoutLock.lock()
        defer { stdoutLock.unlock() }
        FileHandle.standardOutput.write(BridgeFraming.frame(payload))
    }

    func writeToChrome(_ message: FromApp) {
        if let data = try? JSONEncoder().encode(message) { writeToChrome(data) }
    }

    func setLink(_ state: BridgeLinkState) {
        lock.lock()
        let changed = lastLinkState != state
        lastLinkState = state
        lock.unlock()
        if changed { writeToChrome(.link(app: state)) }
    }

    /// Reads frames from Chrome until stdin closes (Chrome disconnected).
    func runStdin() {
        var decoder = FrameDecoder()
        while true {
            let data = FileHandle.standardInput.availableData
            if data.isEmpty { break }
            decoder.append(data)
            do {
                while let frame = try decoder.next() { handleFromChrome(frame) }
            } catch {
                log("bad frame from Chrome: \(error)")
                break
            }
        }
        exit(0)
    }

    private func handleFromChrome(_ frame: Data) {
        let message = try? JSONDecoder().decode(ToApp.self, from: frame)
        lock.lock()
        if case .hello = message { lastHello = frame }
        let fd = socketFD
        if fd >= 0 {
            // Keep full frames and the replayed hello in order. The reader
            // owns close; shutdown just wakes it so it can detach the peer.
            let sent = BridgeSocketClient.write(fd, BridgeFraming.frame(frame))
            if !sent { _ = shutdown(fd, Int32(SHUT_RDWR)) }
            lock.unlock()
            if !sent, case let .play(session, _, _, _, _, _, _) = message {
                writeToChrome(.error(session: session, code: "app-unavailable",
                                     message: "Speakr disconnected. Open it and try the read again."))
            }
            return
        }
        guard case let .play(session, _, _, _, _, _, launch) = message else {
            // While Speakr launches, keep later requests (stop, pause…) in
            // order behind the play; hello is replayed separately.
            if !pending.isEmpty, message != nil {
                if case .hello = message {} else { pending.append(frame) }
            }
            lock.unlock()
            return
        }
        if launch {
            pending.append(frame)
            pendingSessions.append(session)
            let startLaunch = launchDeadline == nil
            if startLaunch { launchDeadline = Date().addingTimeInterval(launchTimeout) }
            lock.unlock()
            if startLaunch { launchApp() }
            wake.signal()
        } else {
            lock.unlock()
            writeToChrome(.error(session: session, code: "app-unavailable",
                                 message: "The Speakr app isn't running, or Browser companion is off in its Settings."))
        }
    }

    private func launchApp() {
        let process = Process()
        if let command = ProcessInfo.processInfo.environment["SPEAKR_BRIDGE_LAUNCH"] {
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", command]
        } else {
            #if os(macOS)
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
            let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if app.pathExtension == "app", FileManager.default.fileExists(atPath: app.path) {
                // A registered host belongs to a specific installed bundle.
                // Launch that copy even if Launch Services knows an older one.
                process.arguments = ["-g", app.path]
            } else {
                process.arguments = ["-g", "-b", BridgeIdentity.appBundleID]
            }
            #else
            return
            #endif
        }
        // stdin/stdout are Chrome's message pipes; the launcher must not touch them.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            log("could not launch Speakr: \(error)")
        }
    }

    // MARK: App side

    /// Keeps trying to reach the app's socket while disconnected.
    func runConnector() {
        var announcedUnavailable = false
        while true {
            lock.lock()
            let connected = socketFD >= 0
            let launching = launchDeadline != nil
            lock.unlock()
            if !connected {
                if let fd = try? BridgeSocketClient.connect(path: socketPath) {
                    attach(fd)
                    announcedUnavailable = false
                } else {
                    if !announcedUnavailable {
                        setLink(.unavailable)
                        announcedUnavailable = true
                    }
                    expireLaunchIfNeeded()
                }
            }
            _ = wake.wait(timeout: .now() + (launching ? 0.25 : 1.0))
        }
    }

    private func expireLaunchIfNeeded() {
        lock.lock()
        guard let deadline = launchDeadline, Date() >= deadline else {
            lock.unlock()
            return
        }
        let sessions = pendingSessions
        pending.removeAll()
        pendingSessions.removeAll()
        launchDeadline = nil
        lock.unlock()
        for session in sessions {
            writeToChrome(.error(session: session, code: "app-unavailable",
                                 message: "Speakr didn't respond. Open Speakr and check that Browser companion is on in its Settings."))
        }
    }

    private func attach(_ fd: Int32) {
        lock.lock()
        socketFD = fd
        let frames = [lastHello].compactMap { $0 } + pending
        let sessions = pendingSessions
        pending.removeAll()
        pendingSessions.removeAll()
        launchDeadline = nil
        lastLinkState = .connected
        writeToChrome(.link(app: .connected))
        Thread.detachNewThread { [self] in readSocket(fd) }
        let sent = frames.allSatisfy { BridgeSocketClient.write(fd, BridgeFraming.frame($0)) }
        if !sent { _ = shutdown(fd, Int32(SHUT_RDWR)) }
        lock.unlock()
        if !sent {
            for session in sessions {
                writeToChrome(.error(session: session, code: "app-unavailable",
                                     message: "Speakr disconnected while opening. Try the read again."))
            }
        }
    }

    private func readSocket(_ fd: Int32) {
        var decoder = FrameDecoder()
        while true {
            let data = BridgeSocketClient.read(fd)
            if data.isEmpty { break }
            decoder.append(data)
            do {
                while let frame = try decoder.next() { writeToChrome(frame) }
            } catch {
                log("bad frame from Speakr: \(error)")
                break
            }
        }
        disconnected(fd)
    }

    private func disconnected(_ fd: Int32) {
        lock.lock()
        guard socketFD == fd else {
            lock.unlock()
            return
        }
        socketFD = -1
        lastLinkState = .unavailable
        writeToChrome(.link(app: .unavailable))
        lock.unlock()
        close(fd)
        wake.signal()
    }
}

let relay = Relay()
Thread.detachNewThread { relay.runConnector() }
relay.runStdin()
