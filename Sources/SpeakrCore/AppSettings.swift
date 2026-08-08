import Foundation

/// All persisted user settings, stored as one versioned JSON blob in
/// UserDefaults. Decoding is tolerant: unknown/missing fields fall back to
/// defaults so upgrades never lose the whole settings object.
public struct AppSettings: Codable, Equatable, Sendable {
    public var version: Int
    public var voiceID: Int
    public var speed: Double            // 0.5 ... 4.5
    public var hotkeys: [HotkeyAction.RawValue: Hotkey]
    public var launchAtLogin: Bool
    public var autoShowController: Bool
    public var autoUnloadModel: Bool    // free Kokoro memory after 10 min idle
    public var clipboardWatchEnabled: Bool
    public var onboardingCompleted: Bool
    public var controllerPosition: CGPoint?

    public static let currentVersion = 5
    public static let speedRange: ClosedRange<Double> = 0.5...4.5

    public init() {
        version = Self.currentVersion
        voiceID = VoiceCatalog.defaultVoice.id
        speed = 1.0
        hotkeys = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.map { ($0.rawValue, $0.defaultHotkey) })
        launchAtLogin = false
        autoShowController = true
        autoUnloadModel = true
        clipboardWatchEnabled = false
        onboardingCompleted = false
        controllerPosition = nil
    }

    public func hotkey(for action: HotkeyAction) -> Hotkey {
        hotkeys[action.rawValue] ?? action.defaultHotkey
    }

    public mutating func setHotkey(_ hotkey: Hotkey, for action: HotkeyAction) {
        hotkeys[action.rawValue] = hotkey
    }

    /// Rejects a binding already used by a different action.
    public func conflictingAction(for hotkey: Hotkey, excluding action: HotkeyAction) -> HotkeyAction? {
        for other in HotkeyAction.allCases where other != action {
            if self.hotkey(for: other) == hotkey { return other }
        }
        return nil
    }

    public var clampedSpeed: Double {
        min(max(speed, Self.speedRange.lowerBound), Self.speedRange.upperBound)
    }

    // MARK: - Tolerant codec

    enum CodingKeys: String, CodingKey {
        case version, voiceID, speed, hotkeys, launchAtLogin, autoShowController,
             autoUnloadModel, clipboardWatchEnabled, onboardingCompleted, controllerPosition
    }

    public init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedVersion = (try? c.decode(Int.self, forKey: .version)) ?? 1
        version = Self.currentVersion
        voiceID = (try? c.decode(Int.self, forKey: .voiceID)) ?? d.voiceID
        speed = (try? c.decode(Double.self, forKey: .speed)) ?? d.speed
        hotkeys = (try? c.decode([String: Hotkey].self, forKey: .hotkeys)) ?? d.hotkeys
        launchAtLogin = (try? c.decode(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        autoShowController = (try? c.decode(Bool.self, forKey: .autoShowController)) ?? d.autoShowController
        autoUnloadModel = (try? c.decode(Bool.self, forKey: .autoUnloadModel)) ?? d.autoUnloadModel
        clipboardWatchEnabled = (try? c.decode(Bool.self, forKey: .clipboardWatchEnabled)) ?? d.clipboardWatchEnabled
        onboardingCompleted = (try? c.decode(Bool.self, forKey: .onboardingCompleted)) ?? d.onboardingCompleted
        controllerPosition = try? c.decodeIfPresent(CGPoint.self, forKey: .controllerPosition)
        if VoiceCatalog.voice(id: voiceID) == nil { voiceID = d.voiceID }
        if decodedVersion < 2 && voiceID == 3 {
            voiceID = VoiceCatalog.defaultVoice.id
        }
        if decodedVersion < 5 {
            for action in HotkeyAction.allCases {
                let current = hotkey(for: action)
                if action.legacyDefaultHotkeys.contains(current) {
                    hotkeys[action.rawValue] = action.defaultHotkey
                }
            }
        }
        speed = min(max(speed, Self.speedRange.lowerBound), Self.speedRange.upperBound)
    }

    public static func decode(from data: Data) -> AppSettings {
        (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }
}
