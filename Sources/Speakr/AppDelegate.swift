import AppKit
import SwiftUI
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
    private static let log = Logger(subsystem: "com.speakr.app", category: "app")

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = SettingsStore()
        let resumeStore = ResumeStore(
            fileURL: SettingsStore.applicationSupportURL().appendingPathComponent("positions.json"))
        playback = PlaybackController(settings: settings, resumeStore: resumeStore)
        floating = FloatingController(playback: playback, settings: settings)
        clipboardWatcher = ClipboardWatcher(settings: settings, playback: playback)
        servicesProvider = ServicesProvider(playback: playback)
        NSApp.servicesProvider = servicesProvider
        NSUpdateDynamicServices()
        settingsWindow = SettingsWindowController(settings: settings, playback: playback) { [weak self] in
            self?.applyHotkeys()
        }
        onboarding = OnboardingWindowController(settings: settings) { [weak self] in
            self?.playDemo()
        }

        statusBar = StatusBarController(
            playback: playback, settings: settings,
            actions: .init(
                readSelection: { [weak self] in self?.readSelection() },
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
        hotkeys.setHandler(for: .readSelection) { [weak self] in self?.readSelection() }
        hotkeys.setHandler(for: .readWindow) { [weak self] in self?.readWindow() }
        hotkeys.setHandler(for: .readRegion) { [weak self] in self?.readRegion() }
        hotkeys.setHandler(for: .pauseResume) { [weak self] in self?.playback.pauseResume() }
        hotkeys.setHandler(for: .stop) { [weak self] in self?.playback.stop() }
        applyHotkeys()
        clipboardWatcher.start()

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

    private func statusBarStateChanged() {
        statusBar.refresh()
        switch playback.state {
        case .playing, .preparing, .paused:
            if settings.value.autoShowController { floating.show() }
        case .idle, .error:
            floating.hide()
        }
    }

    private func applyHotkeys() {
        let failures = hotkeys.apply(settings: settings.value)
        if !failures.isEmpty {
            let names = failures.map(\.title).joined(separator: ", ")
            HUD.show("Couldn't register shortcuts: \(names)")
        }
    }

    // MARK: - Actions

    private func readSelection() {
        guard PermissionManager.accessibilityGranted else {
            HUD.showError(.accessibilityDenied)
            return
        }
        SelectionReader.read { [weak self] result in
            switch result {
            case .success(let text):
                self?.playback.submit(content: .text(text, source: .selection), mode: .replace)
            case .failure(let error):
                HUD.showError(error)
            }
        }
    }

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
                // Window has no accessible text — fall back to OCR if we can.
                if case .noWindowText = error, PermissionManager.screenRecordingGranted,
                   let frame = WindowReader.frontWindowFrame() {
                    HUD.show("No accessible text — reading window with OCR")
                    self.ocrAndRead(rect: frame)
                } else {
                    HUD.showError(error)
                }
            }
        }
    }

    private func readRegion() {
        guard PermissionManager.screenRecordingGranted else {
            PermissionManager.requestScreenRecording()
            HUD.show("Speakr needs Screen Recording permission for OCR reading",
                     actionTitle: "Open System Settings") {
                PermissionManager.openScreenRecordingSettings()
            }
            return
        }
        RegionSelector.shared.begin { [weak self] rect in
            guard let self, let rect else { return }
            self.ocrAndRead(rect: rect)
        }
    }

    private func ocrAndRead(rect: CGRect) {
        Task { @MainActor in
            do {
                let image = try await ScreenCapturer.capture(rect: rect)
                let text = try await OCREngine.recognizeText(in: image)
                playback.submit(content: .text(text, source: .region), mode: .replace)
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
