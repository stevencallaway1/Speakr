import AppKit
import Foundation
import SpeakrCore

@MainActor
final class ClipboardWatcher {
    private let settings: SettingsStore
    private let playback: PlaybackController
    private var timer: Timer?
    private var lastChangeCount: Int
    private var lastTextHash: String?

    init(settings: SettingsStore, playback: PlaybackController) {
        self.settings = settings
        self.playback = playback
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard settings.value.clipboardWatchEnabled else { return }
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        guard let text = pasteboard.string(forType: .string) else { return }
        let cleaned = TextCleaner.clean(text)
        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let hash = ResumeStore.hash(of: cleaned)
        guard hash != lastTextHash else { return }
        lastTextHash = hash
        playback.submit(content: .text(cleaned, source: .clipboard), mode: .replace)
    }
}
