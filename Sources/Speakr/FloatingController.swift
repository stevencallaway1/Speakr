import AppKit
import SwiftUI
import SpeakrCore

/// Small always-on-top playback controller. Non-activating so it never steals
/// focus from the app being read.
@MainActor
final class FloatingController {
    private var panel: NSPanel?
    private let playback: PlaybackController
    private let settings: SettingsStore

    init(playback: PlaybackController, settings: SettingsStore) {
        self.playback = playback
        self.settings = settings
    }

    func show() {
        if panel == nil { buildPanel() }
        panel?.orderFrontRegardless()
    }

    func hide() {
        if let panel, panel.isVisible {
            settings.value.controllerPosition = panel.frame.origin
        }
        panel?.orderOut(nil)
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    private func buildPanel() {
        let content = ControllerView(playback: playback, settings: settings) { [weak self] in
            self?.hide()
        }
        let hosting = NSHostingController(rootView: content)
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.nonactivatingPanel, .titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        let size = NSSize(width: 380, height: 96)
        let origin: NSPoint
        if let saved = settings.value.controllerPosition,
           NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -50, dy: -50).contains(saved) }) {
            origin = saved
        } else if let screen = NSScreen.main {
            origin = NSPoint(x: screen.visibleFrame.maxX - size.width - 24,
                             y: screen.visibleFrame.maxY - size.height - 60)
        } else {
            origin = NSPoint(x: 200, y: 200)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        self.panel = panel
    }
}

private struct ControllerView: View {
    @ObservedObject var playback: PlaybackController
    @ObservedObject var settings: SettingsStore
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .top) {
                Text(sentenceDisplay)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 14) {
                Button { playback.previousSentence() } label: {
                    Image(systemName: "backward.fill")
                }
                .disabled(playback.currentIndex == 0)

                Button { playback.pauseResume() } label: {
                    Image(systemName: playback.state == .playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 17))
                        .frame(width: 22)
                }

                Button { playback.nextSentence() } label: {
                    Image(systemName: "forward.fill")
                }
                .disabled(playback.currentIndex >= playback.sentences.count - 1)

                Button { playback.stop() } label: {
                    Image(systemName: "stop.fill")
                }

                Spacer()

                Text(progressDisplay)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)

                SpeedControl(settings: settings, playback: playback)
            }
            .buttonStyle(.plain)

            ProgressView(value: progressFraction)
                .progressViewStyle(.linear)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(width: 380)
    }

    private var sentenceDisplay: String {
        switch playback.state {
        case .preparing: return "Preparing…"
        case .idle: return "Not reading"
        default: return playback.currentSentenceText
        }
    }

    private var progressDisplay: String {
        guard !playback.sentences.isEmpty else { return "" }
        return "\(playback.currentIndex + 1)/\(playback.sentences.count)"
    }

    private var progressFraction: Double {
        guard playback.sentences.count > 0 else { return 0 }
        return Double(playback.currentIndex) / Double(max(playback.sentences.count - 1, 1))
    }
}

private struct SpeedControl: View {
    @ObservedObject var settings: SettingsStore
    let playback: PlaybackController

    var body: some View {
        Menu {
            ForEach([0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0], id: \.self) { speed in
                Button(speedLabel(speed)) {
                    settings.value.speed = speed
                    playback.applySettingsChange()
                }
            }
        } label: {
            Text(speedLabel(settings.value.speed))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func speedLabel(_ s: Double) -> String {
        s == s.rounded() ? "\(Int(s))×" : String(format: "%.2g×", s)
    }
}
