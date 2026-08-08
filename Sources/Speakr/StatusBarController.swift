import AppKit
import SwiftUI
import SpeakrCore

/// The menu bar item and its menu.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let playback: PlaybackController
    private let settings: SettingsStore
    private let actions: AppActions

    /// Callbacks into the app layer so this class stays presentation-only.
    struct AppActions {
        /// The routed "Read This" intent (PRD §7.1) — the primary action.
        let readThis: () -> Void
        /// Explicit fallbacks, still reachable from the menu without a
        /// dedicated hotkey now that they're unified behind Read This.
        let readSelection: () -> Void
        let readWindow: () -> Void
        let readRegion: () -> Void
        let readImage: () -> Void
        let openFile: () -> Void
        let addFileToQueue: () -> Void
        let openSettings: () -> Void
        let openOnboarding: () -> Void
        let playDemo: () -> Void
    }

    init(playback: PlaybackController, settings: SettingsStore, actions: AppActions) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.playback = playback
        self.settings = settings
        self.actions = actions
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "waveform.circle",
                                   accessibilityDescription: "Speakr")
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

    }

    /// Called by the app layer whenever playback state changes.
    func refresh() {
        let symbol = playback.state == .playing ? "waveform.circle.fill" : "waveform.circle"
        statusItem.button?.image = NSImage(systemSymbolName: symbol,
                                           accessibilityDescription: "Speakr")
    }

    // Rebuild the menu each time it opens so state is always current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let state = playback.state

        // First item is state-dependent (PRD §7.2): Read This / Pause / Resume.
        switch state {
        case .idle, .error:
            menu.addItem(hotkeyItem("Read This", #selector(readThis), .readThis))
        case .preparing, .playing, .paused:
            let status = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
            status.isEnabled = false
            menu.addItem(status)
            let label = state == .paused ? "Resume" : "Pause"
            menu.addItem(hotkeyItem(label, #selector(pauseResume), .readThis))
            menu.addItem(item("Skip Back 15s", #selector(skipBack), ""))
            menu.addItem(item("Skip Forward 15s", #selector(skipForward), ""))
            menu.addItem(item("Stop", #selector(stopPlayback), ""))
        }
        menu.addItem(.separator())

        menu.addItem(item("Read Selection", #selector(readSelection), ""))
        menu.addItem(item("Read Page or Window", #selector(readWindow), ""))
        menu.addItem(hotkeyItem("Read Screen Region", #selector(readRegion), .readRegion))
        menu.addItem(item("Read Image/Screenshot…", #selector(readImage), ""))
        menu.addItem(item("Open File…", #selector(openFile), "o"))
        if state != .idle {
            menu.addItem(item("Add File to Queue…", #selector(addFileToQueue), ""))
        }
        menu.addItem(.separator())

        let voiceMenu = NSMenu()
        for voice in VoiceCatalog.english {
            let vi = NSMenuItem(title: voice.displayName, action: #selector(selectVoice(_:)),
                                keyEquivalent: "")
            vi.target = self
            vi.tag = voice.id
            vi.state = settings.value.voiceID == voice.id ? .on : .off
            voiceMenu.addItem(vi)
        }
        let voiceItem = NSMenuItem(title: "Voice", action: nil, keyEquivalent: "")
        voiceItem.submenu = voiceMenu
        menu.addItem(voiceItem)

        let speedMenu = NSMenu()
        for speed in Self.speedChoices {
            let label = speed == speed.rounded() ? "\(Int(speed))×" : String(format: "%.2g×", speed)
            let si = NSMenuItem(title: label, action: #selector(selectSpeed(_:)), keyEquivalent: "")
            si.target = self
            si.tag = Int(speed * 100)
            si.state = abs(settings.value.speed - speed) < 0.01 ? .on : .off
            speedMenu.addItem(si)
        }
        let speedItem = NSMenuItem(title: "Speed", action: nil, keyEquivalent: "")
        speedItem.submenu = speedMenu
        menu.addItem(speedItem)

        menu.addItem(.separator())
        menu.addItem(item("Play Demo", #selector(playDemo), ""))
        menu.addItem(item("Settings…", #selector(openSettings), ","))
        menu.addItem(item("Tutorial…", #selector(openOnboarding), ""))
        menu.addItem(.separator())
        menu.addItem(item("Quit Speakr", #selector(quit), "q"))
    }

    private var statusTitle: String {
        switch playback.state {
        case .preparing: return "Preparing…"
        case .playing, .paused:
            return "Sentence \(playback.currentIndex + 1) of \(playback.sentences.count)"
        default: return ""
        }
    }

    private func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    static let speedChoices = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5]

    private func hotkeyItem(_ title: String, _ action: Selector,
                            _ hotkeyAction: HotkeyAction) -> NSMenuItem {
        let hk = settings.value.hotkey(for: hotkeyAction)
        let item = NSMenuItem(title: "\(title)   \(hk.displayString)", action: action,
                              keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func pauseResume() { playback.pauseResume() }
    @objc private func stopPlayback() { playback.stop() }
    @objc private func skipBack() { playback.skipBackward(15) }
    @objc private func skipForward() { playback.skipForward(15) }
    @objc private func readThis() { actions.readThis() }
    @objc private func readSelection() { actions.readSelection() }
    @objc private func readWindow() { actions.readWindow() }
    @objc private func readRegion() { actions.readRegion() }
    @objc private func readImage() { actions.readImage() }
    @objc private func openFile() { actions.openFile() }
    @objc private func addFileToQueue() { actions.addFileToQueue() }
    @objc private func openSettings() { actions.openSettings() }
    @objc private func openOnboarding() { actions.openOnboarding() }
    @objc private func playDemo() { actions.playDemo() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func selectVoice(_ sender: NSMenuItem) {
        settings.value.voiceID = sender.tag
        playback.applySettingsChange()
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        settings.value.speed = Double(sender.tag) / 100.0
        playback.applySettingsChange()
    }
}
