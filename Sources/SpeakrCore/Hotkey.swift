import Foundation

/// A global keyboard shortcut. Key code and modifiers use Carbon conventions
/// (kVK_* key codes; cmdKey/shiftKey/optionKey/controlKey modifier masks) so
/// they can be passed straight to RegisterEventHotKey.
public struct Hotkey: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon modifier masks (Events.h), duplicated here so SpeakrCore stays
    // free of Carbon imports and testable everywhere.
    public static let cmd: UInt32 = 0x0100
    public static let shift: UInt32 = 0x0200
    public static let option: UInt32 = 0x0800
    public static let control: UInt32 = 0x1000

    /// A hotkey must include at least one modifier unless it is a function key.
    public var isValid: Bool {
        if modifiers & (Self.cmd | Self.shift | Self.option | Self.control) != 0 { return true }
        return Self.functionKeyCodes.contains(keyCode)
    }

    public var displayString: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.cmd != 0 { s += "⌘" }
        s += Self.keyNames[keyCode] ?? "key\(keyCode)"
        return s
    }

    static let functionKeyCodes: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N",
        46: "M", 47: ".", 50: "`",
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7",
        100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
}

/// The user-invocable global actions. `readThis` unifies the former
/// `readSelection`/`readWindow` pair behind one routed intent (PRD §7.1);
/// window reading remains available from the menu without its own hotkey.
public enum HotkeyAction: String, Codable, CaseIterable, Sendable {
    case readThis
    case readRegion
    case pauseResume
    case stop

    public var title: String {
        switch self {
        case .readThis: return "Read This"
        case .readRegion: return "Read Screen Region"
        case .pauseResume: return "Pause / Resume"
        case .stop: return "Stop Reading"
        }
    }

    /// Defaults: Control-R family so reading controls are easy to remember while
    /// avoiding Option-R text-input behavior in apps that treat it as a character.
    public var defaultHotkey: Hotkey {
        switch self {
        case .readThis: return Hotkey(keyCode: 15, modifiers: Hotkey.control) // ⌃R
        case .readRegion: return Hotkey(keyCode: 15, modifiers: Hotkey.control | Hotkey.cmd) // ⌃⌘R
        case .pauseResume: return Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.cmd)       // ⌥⌘R
        case .stop: return Hotkey(keyCode: 15, modifiers: Hotkey.control | Hotkey.shift | Hotkey.cmd) // ⌃⇧⌘R
        }
    }

    // Before settings version 5, only these defaults belonged to Read Selection.
    static let legacySelectionDefaults = [
        Hotkey(keyCode: 53, modifiers: Hotkey.option),
        Hotkey(keyCode: 15, modifiers: Hotkey.option),
        Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control),
    ]

    /// Previous defaults used by settings migrations. Keep this narrow so custom
    /// user bindings survive upgrades.
    public var legacyDefaultHotkeys: [Hotkey] {
        switch self {
        case .readThis:
            // Everything that used to default-bind the retired readSelection
            // and readWindow actions, so a future default change recognizes
            // an untouched old default rather than treating it as custom.
            return Self.legacySelectionDefaults + [
                Hotkey(keyCode: 53, modifiers: Hotkey.option | Hotkey.shift),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.shift),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control | Hotkey.shift),
                Hotkey(keyCode: 15, modifiers: Hotkey.control | Hotkey.shift), // old readWindow default (⌃⇧R)
            ]
        case .readRegion:
            return [
                Hotkey(keyCode: 53, modifiers: Hotkey.option | Hotkey.cmd),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.cmd),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control | Hotkey.cmd)
            ]
        case .pauseResume:
            return [
                Hotkey(keyCode: 35, modifiers: Hotkey.option),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control)
            ]
        case .stop:
            return [
                Hotkey(keyCode: 35, modifiers: Hotkey.option | Hotkey.shift),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control | Hotkey.shift),
                Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control | Hotkey.shift | Hotkey.cmd)
            ]
        }
    }
}
