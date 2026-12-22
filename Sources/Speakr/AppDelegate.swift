import AppKit
import Combine
import SwiftUI
import SpeakrBridgeProtocol
import SpeakrCore
import os.log

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: SettingsStore!
    private var playback: PlaybackController!
    private var statusBar: StatusBarController!
    private var hotkeys: HotkeyManager!
    private var floating: FloatingController!
    private var clipboardWatcher: ClipboardWatcher!
    private var servicesProvider: ServicesProvider!
    private var settingsWindow: SettingsWindowController!
    private var onboarding: OnboardingWindowController!
    private var chooserWindow: ChooserWindowController!
    private var nowPlaying: NowPlayingBridge!
    private var browserBridge: BrowserBridge!
    private var browserCompanionSetting: AnyCancellable?
    private var readingSelectionOrPage = false
    private static let log = Logger(subsystem: "com.speakr.app", category: "app")

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = SettingsStore()
        let resumeStore = ResumeStore(
            fileURL: SettingsStore.applicationSupportURL().appendingPathComponent("positions.json"))
        playback = PlaybackController(settings: settings, resumeStore: resumeStore)
        nowPlaying = NowPlayingBridge(playback: playback)
        floating = FloatingController(playback: playback, settings: settings)
        clipboardWatcher = ClipboardWatcher(settings: settings, playback: playback)
        servicesProvider = ServicesProvider(playback: playback)
        NSApp.servicesProvider = servicesProvider
        NSUpdateDynamicServices()
        browserBridge = BrowserBridge(target: playback) { [weak self] in
            self?.browserHello() ?? .hello(protocol: bridgeProtocolVersion, app: "Speakr", version: "dev",
                                           voices: [], defaultVoiceId: VoiceCatalog.defaultVoice.id, speed: 1)
        }
        settingsWindow = SettingsWindowController(settings: settings, playback: playback,
                                                  bridge: browserBridge) { [weak self] in
            self?.applyHotkeys()
        }
        onboarding = OnboardingWindowController(settings: settings) { [weak self] in
            self?.playDemo()
        }
        chooserWindow = ChooserWindowController()

        statusBar = StatusBarController(
            playback: playback, settings: settings,
            actions: .init(
                readThis: { [weak self] in self?.readThis() },
                readSelection: { [weak self] in self?.readSelectionExplicit() },
                readWindow: { [weak self] in self?.readWindow() },
                readRegion: { [weak self] in self?.readRegion() },
                readImage: { [weak self] in self?.openImage(mode: .replace) },
                openFile: { [weak self] in self?.openFile(mode: .replace) },
                addFileToQueue: { [weak self] in self?.openFile(mode: .enqueue) },
                openSettings: { [weak self] in self?.settingsWindow.show() },
                openOnboarding: { [weak self] in self?.onboarding.show() },
                playDemo: { [weak self] in self?.playDemo() }
            ))

        hotkeys = HotkeyManager()
        hotkeys.setHandler(for: .readThis) { [weak self] in self?.readThis() }
        hotkeys.setHandler(for: .readRegion) { [weak self] in self?.readRegion() }
        hotkeys.setHandler(for: .pauseResume) { [weak self] in self?.pauseResume() }
        hotkeys.setHandler(for: .stop) { [weak self] in self?.stopReading() }
        applyHotkeys()
        clipboardWatcher.start()
        browserCompanionSetting = settings.$value
            .map(\.browserCompanionEnabled)
            .removeDuplicates()
            .sink { [weak self] enabled in self?.setBrowserCompanion(enabled: enabled) }

        // Show/hide the floating controller with playback state.
        playback.onStateChange = { [weak self] in
            guard let self else { return }
            self.statusBarStateChanged()
        }

        if !settings.value.onboardingCompleted {
            onboarding.show()
        }

        // Warm the model shortly after launch so the first read is fast.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.playback.preloadModel()
        }
        Self.log.info("Speakr launched")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        submit(files: urls, mode: .replace)
    }

    func applicationWillTerminate(_ notification: Notification) {
        browserBridge.setEnabled(false)
        playback.shutdown()
    }

    private func statusBarStateChanged() {
        statusBar.refresh()
        switch playback.state {
        case .playing, .preparing, .paused:
            if settings.value.autoShowController { floating.show() }
        case .idle, .error:
            floating.hide()
        }
    }

    /// With nothing playing in the app, the pause and stop hotkeys go to
    /// Speakr for Chrome, which may be reading a page with Chrome or
    /// Speechify voices.
    private func pauseResume() {
        if playback.state == .idle, browserBridge.isExtensionConnected {
            Task { _ = await browserBridge.send(command: .pauseResume, timeout: 1) }
        } else {
            playback.pauseResume()
        }
    }

    private func stopReading() {
        if playback.state == .idle, browserBridge.isExtensionConnected {
            Task { _ = await browserBridge.send(command: .stop, timeout: 1) }
        } else {
            playback.stop()
        }
    }

    /// Turns the browser companion on or off: the socket Speakr for Chrome
    /// reaches the app through, and the native messaging host registration
    /// (rewritten on every launch so it follows the app if it moves).
    private func setBrowserCompanion(enabled: Bool) {
        if enabled {
            if let host = BrowserCompanionInstaller.hostExecutableURL() {
                do {
                    let browsers = try BrowserCompanionInstaller.install(hostPath: host.path)
                    Self.log.info("Browser companion registered with \(browsers.joined(separator: ", "))")
                } catch {
                    Self.log.error("Couldn't register the browser companion: \(String(describing: error))")
                }
            } else {
                Self.log.error("speakr-bridge is missing from the app bundle")
            }
        } else {
            BrowserCompanionInstaller.uninstall()
        }
        browserBridge.setEnabled(enabled)
    }

    private func browserHello() -> FromApp {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return .hello(protocol: bridgeProtocolVersion, app: "Speakr", version: version,
                      voices: VoiceCatalog.english.map { BridgeVoice(id: $0.id, name: $0.displayName) },
                      defaultVoiceId: settings.value.voiceID, speed: settings.value.clampedSpeed)
    }

    private func applyHotkeys() {
        let failures = hotkeys.apply(settings: settings.value)
        if !failures.isEmpty {
            let names = failures.map(\.title).joined(separator: ", ")
            HUD.show("Couldn't register shortcuts: \(names)")
        }
    }

    // MARK: - Actions

    /// The primary "Read This" intent (PRD §7.1): route to the best
    /// extractor, or toggle pause/resume if already playing and nothing new
    /// is selected.
    private func readThis() {
        let trusted = PermissionManager.accessibilityGranted
        Self.log.notice("Read This entered, Accessibility granted: \(trusted, privacy: .public)")
        guard trusted else {
            HUD.showError(.accessibilityDenied)
            return
        }
        // An AX read may fall back to a clipboard transaction. Keep repeated
        // hotkeys from starting another transaction before it has restored the clipboard.
        guard !readingSelectionOrPage else { return }
        readingSelectionOrPage = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.readingSelectionOrPage = false }
            if self.playback.state == .playing || self.playback.state == .paused {
                do {
                    if let item = try await SelectionExtractor().extract() {
                        self.playback.submit(content: .structured(item), mode: .replace)
                    } else {
                        self.playback.pauseResume()
                    }
                } catch let error as ReadError {
                    HUD.showError(error)
                } catch {
                    HUD.showError(.emptySelection)
                }
                return
            }
            let outcome = await SourceRouter.route(
                maxAutomaticWindowCharacters: self.settings.value.maxAutomaticWindowCharacters,
                browserCompanion: self.browserBridge)
            self.handle(outcome: outcome)
        }
    }

    private func handle(outcome: RouteOutcome) {
        switch outcome {
        case .handledByBrowserCompanion:
            playback.recordReadThisOutcome(succeededWithoutChooser: true)
            playback.recordExtractorResult(sourceType: .browser, success: true)
        case .item(let item):
            playback.recordReadThisOutcome(succeededWithoutChooser: true)
            playback.recordExtractorResult(sourceType: item.sourceType, success: true)
            playback.submit(content: .structured(item), mode: .replace)
        case .needsChoice(let candidates):
            playback.recordReadThisOutcome(succeededWithoutChooser: false)
            chooserWindow.show(candidates: candidates, onChoose: { [weak self] item in
                self?.playback.recordExtractorResult(sourceType: item.sourceType, success: true)
                self?.playback.submit(content: .structured(item), mode: .replace)
            }, onReadRegion: { [weak self] in
                self?.readRegion()
            })
        case .confirmLargeRead(let item):
            playback.recordReadThisOutcome(succeededWithoutChooser: false)
            let wordCount = item.speakableText().split { $0.isWhitespace }.count
            HUD.show("This is a long read (~\(wordCount) words)", actionTitle: "Read All") { [weak self] in
                self?.playback.submit(content: .structured(item), mode: .replace)
            }
        case .failed(let error):
            playback.recordReadThisOutcome(succeededWithoutChooser: false)
            playback.recordExtractorResult(sourceType: .window, success: false)
            handleWindowReadFailure(error)
        }
    }

    /// Explicit "Read Selection" menu command — reachable without a hotkey
    /// now that selection is folded into Read This.
    private func readSelectionExplicit() {
        guard PermissionManager.accessibilityGranted else {
            HUD.showError(.accessibilityDenied)
            return
        }
        guard !readingSelectionOrPage else { return }
        readingSelectionOrPage = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.readingSelectionOrPage = false }
            do {
                if let item = try await SelectionExtractor().extract() {
                    self.playback.submit(content: .structured(item), mode: .replace)
                } else {
                    HUD.showError(.emptySelection)
                }
            } catch let error as ReadError {
                HUD.showError(error)
            } catch {
                HUD.showError(.emptySelection)
            }
        }
    }

    /// Explicit "Read Page or Window" menu command — always reads the whole
    /// window, bypassing the router's confidence chooser.
    private func readWindow() {
        guard PermissionManager.accessibilityGranted else {
            HUD.showError(.accessibilityDenied)
            return
        }
        WindowReader.read { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let text):
                self.playback.submit(content: .text(text, source: .window), mode: .replace)
            case .failure(let error):
                self.handleWindowReadFailure(error)
            }
        }
    }

    private func handleWindowReadFailure(_ error: ReadError) {
        guard case .noWindowText = error, let frame = WindowReader.frontWindowFrame() else {
            HUD.showError(error)
            return
        }
        guard PermissionManager.screenRecordingGranted else {
            HUD.showError(.screenRecordingDenied)
            return
        }
        HUD.show("No accessible text — reading window with OCR")
        ocrAndRead(rect: frame, origin: .window, title: "Window")
    }

    private func readRegion() {
        guard PermissionManager.screenRecordingGranted else {
            HUD.showError(.screenRecordingDenied)
            return
        }
        RegionSelector.shared.begin { [weak self] rect in
            guard let self, let rect else { return }
            self.ocrAndRead(rect: rect, origin: .region, title: "Screen Region")
        }
    }

    private func ocrAndRead(rect: CGRect, origin: ReadOrigin, title: String) {
        Task { @MainActor in
            do {
                let image = try await ScreenCapturer.capture(rect: rect)
                let item = try await OCREngine.recognizeStructured(in: image, origin: origin, title: title)
                playback.submit(content: .structured(item), mode: .replace)
            } catch let error as ReadError {
                HUD.showError(error)
            } catch {
                HUD.showError(.captureFailed)
            }
        }
    }

    private func playDemo() {
        let sample: String
        if let url = Bundle.module.url(forResource: "sample", withExtension: "txt",
                                       subdirectory: "Resources"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            sample = text
        } else {
            sample = "Welcome to Speakr. Select any text on your Mac, press your hotkey, and hear it read aloud. Everything happens right here on your machine."
        }
        playback.submit(content: .text(sample, source: .demo), mode: .replace)
    }

    private func openFile(mode: PlaybackInsertionMode) {
        let panel = NSOpenPanel()
        panel.title = "Read with Speakr"
        panel.prompt = mode == .enqueue ? "Add to Queue" : "Read"
        panel.allowsMultipleSelection = mode == .enqueue
        panel.canChooseDirectories = false
        panel.allowedContentTypes = DocumentImporter.supportedTypes

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        submit(files: panel.urls, mode: mode)
    }

    private func openImage(mode: PlaybackInsertionMode) {
        let panel = NSOpenPanel()
        panel.title = "Read Image or Screenshot with Speakr"
        panel.prompt = mode == .enqueue ? "Add to Queue" : "Read"
        panel.allowsMultipleSelection = mode == .enqueue
        panel.canChooseDirectories = false
        panel.allowedContentTypes = DocumentImporter.supportedImageTypes

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        submit(files: panel.urls, mode: mode)
    }

    private func submit(files urls: [URL], mode: PlaybackInsertionMode) {
        for (index, url) in urls.enumerated() {
            let insertionMode: PlaybackInsertionMode = mode == .replace && index > 0 ? .enqueue : mode
            playback.submit(content: .file(url), mode: insertionMode)
        }
    }
}
