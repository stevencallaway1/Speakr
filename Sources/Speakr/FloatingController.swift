import AppKit
import SwiftUI
import SpeakrCore
import UniformTypeIdentifiers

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
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        let size = NSSize(width: 420, height: 142)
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
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleDisplay)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text(subtitleDisplay)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.tertiary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
            }

            Text(sentenceDisplay)
                .font(.system(size: 12))
                .foregroundStyle(playback.state == .idle ? .tertiary : .primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)

            ProgressView(value: progressFraction)
                .progressViewStyle(.linear)
                .controlSize(.small)

            HStack(spacing: 10) {
                Button { playback.skipBackward(15) } label: {
                    Image(systemName: "gobackward.15")
                        .frame(width: 20, height: 22)
                }
                .help("Back 15 seconds")

                Button { playback.previousSentence() } label: {
                    Image(systemName: "backward.fill")
                        .frame(width: 20, height: 22)
                }
                .disabled(playback.currentIndex == 0)

                Button { playback.pauseResume() } label: {
                    Image(systemName: playback.state == .playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 17))
                        .frame(width: 28, height: 22)
                }

                Button { playback.nextSentence() } label: {
                    Image(systemName: "forward.fill")
                        .frame(width: 20, height: 22)
                }
                .disabled(playback.currentIndex >= playback.sentences.count - 1)

                Button { playback.skipForward(15) } label: {
                    Image(systemName: "goforward.15")
                        .frame(width: 20, height: 22)
                }
                .help("Forward 15 seconds")

                Button { playback.stop() } label: {
                    Image(systemName: "stop.fill")
                        .frame(width: 20, height: 22)
                }

                Spacer()

                Text(progressDisplay)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)

                SpeedControl(settings: settings, playback: playback)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: 420, height: 142)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.white.opacity(0.18))
        }
        .onDrop(of: [UTType.fileURL.identifier, UTType.image.identifier], isTargeted: nil) { providers in
            handleDrop(providers)
        }
    }

    private var titleDisplay: String {
        playback.title.isEmpty ? "Speakr" : playback.title
    }

    private var subtitleDisplay: String {
        if playback.queueCount > 0 {
            return "\(stateDisplay) · \(playback.queueCount) queued"
        }
        return stateDisplay
    }

    private var stateDisplay: String {
        switch playback.state {
        case .idle: return "Drop a PDF, text file, or image"
        case .preparing: return "Preparing locally"
        case .playing: return "Reading privately"
        case .paused: return "Paused"
        case .error: return "Needs attention"
        }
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
        if let position = playback.structuralPosition {
            return "\(position.label) \(position.current) of \(position.total)"
        }
        return "\(playback.currentIndex + 1)/\(playback.sentences.count)"
    }

    private var progressFraction: Double {
        guard playback.sentences.count > 0 else { return 0 }
        return Double(playback.currentIndex + 1) / Double(playback.sentences.count)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else {
                        url = item as? URL
                    }
                    guard let url else { return }
                    Task { @MainActor in
                        playback.submit(content: .file(url), mode: playback.state == .idle ? .replace : .enqueue)
                    }
                }
            } else if provider.canLoadObject(ofClass: NSImage.self) {
                handled = true
                _ = provider.loadObject(ofClass: NSImage.self) { image, _ in
                    guard let image = image as? NSImage else { return }
                    Task { @MainActor in
                        playback.submit(content: .image(image), mode: playback.state == .idle ? .replace : .enqueue)
                    }
                }
            }
        }
        return handled
    }
}

private struct SpeedControl: View {
    @ObservedObject var settings: SettingsStore
    let playback: PlaybackController

    var body: some View {
        Menu {
            ForEach([0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5], id: \.self) { speed in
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
