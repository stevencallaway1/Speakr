import AppKit
import SwiftUI
import SpeakrCore

/// The honest fallback when the router can't confidently pick a single
/// candidate (PRD §7.3, §17): shows up to three previews plus an escape to
/// Read Region, rather than reading uncontrolled UI text.
@MainActor
final class ChooserWindowController {
    private var window: NSPanel?

    func show(candidates: [StructuredReadItem],
             onChoose: @escaping (StructuredReadItem) -> Void,
             onReadRegion: @escaping () -> Void) {
        let view = ChooserView(candidates: candidates, onChoose: { [weak self] item in
            self?.close()
            onChoose(item)
        }, onReadRegion: { [weak self] in
            self?.close()
            onReadRegion()
        }, onCancel: { [weak self] in
            self?.close()
        })
        let hosting = NSHostingController(rootView: view)
        let panel = NSPanel(contentViewController: hosting)
        panel.title = "I found several possible reading areas"
        panel.styleMask = [.titled, .closable]
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.center()
        window = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        window?.close()
        window = nil
    }
}

private struct ChooserView: View {
    let candidates: [StructuredReadItem]
    let onChoose: (StructuredReadItem) -> Void
    let onReadRegion: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("I found several possible reading areas").font(.headline)
                Text("Choose which one to read, or draw a region instead.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(candidates.enumerated()), id: \.offset) { _, item in
                        CandidateRow(item: item) { onChoose(item) }
                    }
                }
                .padding(.horizontal, 20)
            }

            Divider().padding(.top, 8)
            HStack {
                Button("Cancel") { onCancel() }
                Spacer()
                Button("Read Region Instead…") { onReadRegion() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
        .frame(width: 480, height: 420)
    }
}

private struct CandidateRow: View {
    let item: StructuredReadItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(candidateLabel).font(.subheadline.bold())
                    Spacer()
                    Text(durationLabel).font(.caption).foregroundStyle(.secondary)
                }
                Text(item.previewText(maxChars: 200))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(4)
                Text("\(item.blocks.count) block\(item.blocks.count == 1 ? "" : "s")")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(candidateLabel). \(item.previewText(maxChars: 200))")
        .accessibilityAddTraits(.isButton)
    }

    private var candidateLabel: String {
        item.title.isEmpty ? "Untitled" : item.title
    }

    private var durationLabel: String {
        let seconds = DurationEstimator.estimate(text: item.speakableText())
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}
