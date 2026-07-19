import Foundation
import ServiceManagement
import SpeakrCore
import os.log

/// Observable wrapper around AppSettings persisted in UserDefaults.
@MainActor
final class SettingsStore: ObservableObject {
    static let defaultsKey = "speakr.settings.v1"

    @Published var value: AppSettings {
        didSet { persist() }
    }

    private static let log = Logger(subsystem: "com.speakr.app", category: "settings")

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey) {
            value = AppSettings.decode(from: data)
        } else {
            value = AppSettings()
        }
    }

    private func persist() {
        UserDefaults.standard.set(value.encoded(), forKey: Self.defaultsKey)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        value.launchAtLogin = enabled
        // SMAppService only works from a real .app bundle; ignore in dev runs.
        guard Bundle.main.bundleIdentifier != nil,
              Bundle.main.bundlePath.hasSuffix(".app") else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Self.log.error("Login item update failed: \(error.localizedDescription)")
        }
    }

    static func applicationSupportURL() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Speakr")
    }
}
