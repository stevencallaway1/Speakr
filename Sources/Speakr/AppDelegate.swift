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
    private var settingsWindow: SettingsWindowController!
    private var onboarding: OnboardingWindowController!
    private static let log = Logger(subsystem: "com.speakr.app", category: "app")

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = SettingsStore()
        let resumeStore = ResumeStore(
            fileURL: SettingsStore.applicationSupportURL().appendingPathComponent("positions.json"))
        playback = PlaybackController(settings: settings, resumeStore: resumeStore)
        floating = FloatingController(playback: playback, settings: settings)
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

    private func statusBarStateChanged() {
        // StatusBarController also observes; forward to keep its icon fresh.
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
                self?.playback.startReading(text: text, origin: .selection)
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
            case .success(let windowText):
                self.playback.startReading(text: windowText.text, origin: .window)
            case .failure(let error):
                // Window has no accessible text — offer OCR when possible.
                if case .noWindowText = error, PermissionManager.screenRecordingGranted,
                   let frame = self.frontWindowFrame() {
                    HUD.show("No accessible text — reading window with OCR")
                    self.ocrAndRead(rect: frame)
                } else {
                    HUD.showError(error)
                }
            }
        }
    }

    /// Frontmost window frame in AppKit coordinates for the OCR fallback.
    private func frontWindowFrame() -> CGRect? {
        guard case .success(let wt) = WindowReader.readSync() else {
            // readSync failed for text, but we can still get the frame cheaply
            // from the window list.
            return nil
        }
        return wt.windowFrame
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
                playback.startReading(text: text, origin: .region)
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
        playback.startReading(text: sample, origin: .demo)
    }
}
