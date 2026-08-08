import AppKit
import Foundation

@MainActor
final class ServicesProvider: NSObject {
    private let playback: PlaybackController

    init(playback: PlaybackController) {
        self.playback = playback
    }

    @objc func readWithSpeakr(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            playback.submit(content: .text(text, source: .service), mode: .replace)
            return
        }

        let urls = (pasteboard.readObjects(forClasses: [NSURL.self],
                                           options: nil) as? [NSURL] ?? [])
            .compactMap { $0 as URL }
        if let first = urls.first {
            playback.submit(content: .file(first), mode: .replace)
            for url in urls.dropFirst() {
                playback.submit(content: .file(url), mode: .enqueue)
            }
            return
        }

        error.pointee = "Speakr could not find readable text or supported files." as NSString
    }
}
