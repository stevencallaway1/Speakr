import Foundation
import MediaPlayer
import Combine
import SpeakrCore

/// Registers macOS media-key/Control Center integration (PRD §11.3) and
/// keeps the Now Playing tile in sync with playback state. Purely additive
/// over `PlaybackController`'s existing `@Published` state — observes via
/// Combine rather than the single `onStateChange` callback AppDelegate uses.
@MainActor
final class NowPlayingBridge {
    private let playback: PlaybackController
    private var cancellables: Set<AnyCancellable> = []
    private let commandCenter = MPRemoteCommandCenter.shared()
    private let infoCenter = MPNowPlayingInfoCenter.default()

    init(playback: PlaybackController) {
        self.playback = playback
        configureCommands()
        observe()
    }

    private func configureCommands() {
        commandCenter.playCommand.addTarget { [weak self] _ in
            self?.playback.pauseResume(); return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            self?.playback.pauseResume(); return .success
        }
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.playback.pauseResume(); return .success
        }
        commandCenter.stopCommand.addTarget { [weak self] _ in
            self?.playback.stop(); return .success
        }
        commandCenter.skipForwardCommand.preferredIntervals = [15]
        commandCenter.skipForwardCommand.addTarget { [weak self] _ in
            self?.playback.skipForward(15); return .success
        }
        commandCenter.skipBackwardCommand.preferredIntervals = [15]
        commandCenter.skipBackwardCommand.addTarget { [weak self] _ in
            self?.playback.skipBackward(15); return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            self?.playback.nextSentence(); return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            self?.playback.previousSentence(); return .success
        }
    }

    private func observe() {
        playback.$state
            .combineLatest(playback.$currentIndex, playback.$title)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _ in
                self?.updateNowPlayingInfo()
            }
            .store(in: &cancellables)
    }

    private func updateNowPlayingInfo() {
        guard playback.state != .idle && playback.state != .error else {
            infoCenter.nowPlayingInfo = nil
            infoCenter.playbackState = .stopped
            return
        }
        let estimatedTotal = DurationEstimator.estimate(
            text: playback.sentences.map(\.text).joined(separator: " "))
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: playback.title.isEmpty ? "Speakr" : playback.title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: playback.elapsedTime,
            MPMediaItemPropertyPlaybackDuration: max(estimatedTotal, playback.elapsedTime),
        ]
        let totalSentences = max(playback.sentences.count, 1)
        info[MPNowPlayingInfoPropertyPlaybackProgress] = Float(playback.currentIndex) / Float(totalSentences)
        infoCenter.nowPlayingInfo = info
        infoCenter.playbackState = playback.state == .playing ? .playing : .paused
    }
}
