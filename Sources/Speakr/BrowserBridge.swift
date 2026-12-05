import AppKit
import Foundation
import SpeakrBridgeProtocol
import SpeakrCore
import os.log

/// Progress of a browser companion session, reported by the playback target.
enum BrowserSessionEvent: Equatable {
    case sentence(index: Int, durationMs: Int?)
    case state(BridgePlaybackState)
    case finished
    case ended(BridgeEndReason)
    case failed(String)
}

/// What `BrowserBridge` drives. `PlaybackController` in the app; a silent
/// synthesizer in `--bridge-selftest`; a fake in tests.
@MainActor
protocol BrowserPlaybackTarget: AnyObject {
    var onBrowserEvent: ((String, BrowserSessionEvent) -> Void)? { get set }
    func startBrowserSession(_ session: String, sentences: [String], startIndex: Int,
                             title: String, voiceID: Int?, speed: Double?)
    func pauseBrowserSession(_ session: String)
    func resumeBrowserSession(_ session: String)
    func stopBrowserSession(_ session: String)
    func seekBrowserSession(_ session: String, to index: Int)
    func setBrowserSessionSpeed(_ session: String, _ speed: Double)
}

extension PlaybackController: BrowserPlaybackTarget {}

/// The app end of the browser companion. Serves the local socket that
/// speakr-bridge (started by Chrome for Speakr for Chrome) connects to,
/// turns the extension's requests into playback, and reports progress back
/// so the page can highlight what is being read. Nothing leaves the Mac.
@MainActor
final class BrowserBridge: ObservableObject {
    enum Status: Equatable {
        case off
        /// Listening; Speakr for Chrome hasn't connected (Chrome closed, or
        /// the extension isn't installed).
        case waiting
        case connected(extensionVersion: String)
        case failed(String)
    }

    @Published private(set) var status: Status = .off

    private let target: BrowserPlaybackTarget
    private let socketPath: String
    private let hello: () -> FromApp
    private var server: BridgeSocketServer?
    private var activeSession: String?
    private var pendingCommands: [String: CheckedContinuation<Bool, Never>] = [:]
    private static let log = Logger(subsystem: "com.speakr.app", category: "bridge")

    init(target: BrowserPlaybackTarget, socketPath: String = BridgeIdentity.socketPath(),
         hello: @escaping () -> FromApp) {
        self.target = target
        self.socketPath = socketPath
        self.hello = hello
        target.onBrowserEvent = { [weak self] session, event in
            self?.relay(session: session, event: event)
        }
    }

    /// True when Speakr for Chrome is connected and has said hello.
    var isExtensionConnected: Bool {
        if case .connected = status { return true }
        return false
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            guard server == nil else { return }
            let server = BridgeSocketServer(path: socketPath)
            server.onMessage = { [weak self] message in
                MainActor.assumeIsolated { self?.handle(message) }
            }
            server.onDisconnect = { [weak self] in
                MainActor.assumeIsolated { self?.clientGone() }
            }
            do {
                try server.start()
                self.server = server
                status = .waiting
            } catch {
                Self.log.error("Browser companion socket failed: \(String(describing: error))")
                status = .failed(String(describing: error))
            }
        } else {
            server?.stop()
            server = nil
            clientGone()
            status = .off
        }
    }

    /// Asks the extension to read the active tab in-page (Read This with a
    /// Chromium browser in front). False if it didn't answer in time or
    /// couldn't read the tab, so the caller falls back to reading the window.
    func requestReadPage(timeout: TimeInterval = 1.5) async -> Bool {
        await send(command: .readPage, timeout: timeout)
    }

    func send(command: BridgeCommand, timeout: TimeInterval) async -> Bool {
        guard let server, isExtensionConnected else { return false }
        let id = UUID().uuidString
        return await withCheckedContinuation { continuation in
            pendingCommands[id] = continuation
            server.send(.command(id: id, name: command))
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                self?.completeCommand(id, handled: false)
            }
        }
    }

    // MARK: - Messages

    private func handle(_ message: ToApp) {
        switch message {
        case let .hello(_, _, version):
            status = .connected(extensionVersion: version)
            server?.send(hello())
        case let .play(session, sentences, startIndex, voiceId, rate, title, _):
            activeSession = session
            target.startBrowserSession(session, sentences: sentences, startIndex: startIndex,
                                       title: title ?? "", voiceID: voiceId, speed: rate)
        case let .pause(session):
            target.pauseBrowserSession(session)
        case let .resume(session):
            target.resumeBrowserSession(session)
        case let .stop(session):
            if activeSession == session { activeSession = nil }
            target.stopBrowserSession(session)
        case let .seek(session, index):
            target.seekBrowserSession(session, to: index)
        case let .rate(session, rate):
            target.setBrowserSessionSpeed(session, rate)
        case let .commandResult(id, handled):
            completeCommand(id, handled: handled)
        }
    }

    private func relay(session: String, event: BrowserSessionEvent) {
        switch event {
        case let .sentence(index, durationMs):
            server?.send(.sentence(session: session, index: index, durationMs: durationMs))
        case let .state(state):
            server?.send(.state(session: session, state: state))
        case .finished:
            if activeSession == session { activeSession = nil }
            server?.send(.finished(session: session))
        case let .ended(reason):
            if activeSession == session { activeSession = nil }
            server?.send(.ended(session: session, reason: reason))
        case let .failed(message):
            if activeSession == session { activeSession = nil }
            server?.send(.error(session: session, code: "playback-failed", message: message))
        }
    }

    private func completeCommand(_ id: String, handled: Bool) {
        pendingCommands.removeValue(forKey: id)?.resume(returning: handled)
    }

    /// Chrome closed or the extension went away: nothing can show or control
    /// its session any more, so stop it.
    private func clientGone() {
        if let session = activeSession {
            activeSession = nil
            target.stopBrowserSession(session)
        }
        for id in Array(pendingCommands.keys) { completeCommand(id, handled: false) }
        if server != nil { status = .waiting }
    }
}

/// Registers speakr-bridge with Chromium browsers (the native messaging host
/// manifest), so Speakr for Chrome can reach the app.
enum BrowserCompanionInstaller {
    /// speakr-bridge sits next to the app's executable: Contents/MacOS in the
    /// bundle, .build/<config>/ in a dev build.
    static func hostExecutableURL(executable: URL? = Bundle.main.executableURL) -> URL? {
        guard let executable else { return nil }
        let host = executable.resolvingSymlinksInPath().deletingLastPathComponent().appendingPathComponent("speakr-bridge")
        return FileManager.default.isExecutableFile(atPath: host.path) ? host : nil
    }

    static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    /// Writes the manifest for Chrome and every other installed Chromium
    /// browser. Returns the browsers registered.
    @discardableResult
    static func install(hostPath: String, applicationSupport: URL = applicationSupport) throws -> [String] {
        let data = try NativeHostManifest(hostPath: hostPath).json()
        var registered: [String] = []
        for browser in NativeHostManifest.browserFolders {
            let root = applicationSupport.appendingPathComponent(browser.folder)
            guard browser.always || FileManager.default.fileExists(atPath: root.path) else { continue }
            let folder = root.appendingPathComponent("NativeMessagingHosts")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(NativeHostManifest.fileName), options: .atomic)
            registered.append(browser.name)
        }
        return registered
    }

    static func uninstall(applicationSupport: URL = applicationSupport) {
        for browser in NativeHostManifest.browserFolders {
            let file = applicationSupport.appendingPathComponent(browser.folder)
                .appendingPathComponent("NativeMessagingHosts")
                .appendingPathComponent(NativeHostManifest.fileName)
            try? FileManager.default.removeItem(at: file)
        }
    }
}

/// Chromium-family browsers whose pages Speakr for Chrome can read.
enum ChromiumBrowsers {
    static let bundleIDs: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "org.chromium.Chromium", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi",
    ]

    static func isFrontmost(_ app: NSRunningApplication? = NSWorkspace.shared.frontmostApplication) -> Bool {
        guard let id = app?.bundleIdentifier else { return false }
        return bundleIDs.contains(id)
    }
}
