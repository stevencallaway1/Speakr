import Foundation
import Carbon.HIToolbox
import SpeakrCore
import os.log

/// Registers global hotkeys via Carbon RegisterEventHotKey (no special
/// permission required) and dispatches to action handlers.
final class HotkeyManager {
    private var handlers: [HotkeyAction: () -> Void] = [:]
    private var registered: [HotkeyAction: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private static let log = Logger(subsystem: "com.speakr.app", category: "hotkeys")

    // Stable numeric IDs per action for the Carbon callback.
    private static let actionIDs: [HotkeyAction: UInt32] = {
        var map: [HotkeyAction: UInt32] = [:]
        for (i, action) in HotkeyAction.allCases.enumerated() { map[action] = UInt32(i + 1) }
        return map
    }()

    init() {
        installHandlerIfNeeded()
    }

    func setHandler(for action: HotkeyAction, _ handler: @escaping () -> Void) {
        handlers[action] = handler
    }

    /// (Re)registers all hotkeys from settings. Returns actions that failed
    /// (e.g. taken by another app).
    @discardableResult
    func apply(settings: AppSettings) -> [HotkeyAction] {
        for (_, ref) in registered { UnregisterEventHotKey(ref) }
        registered.removeAll()

        var failures: [HotkeyAction] = []
        for action in HotkeyAction.allCases {
            let hotkey = settings.hotkey(for: action)
            guard hotkey.isValid else { failures.append(action); continue }
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: OSType(0x53504B52) /* SPKR */,
                                         id: Self.actionIDs[action]!)
            let status = RegisterEventHotKey(hotkey.keyCode, hotkey.modifiers, hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registered[action] = ref
            } else {
                Self.log.error("Failed to register hotkey for \(action.rawValue): \(status)")
                failures.append(action)
            }
        }
        return failures
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            manager.dispatch(id: hotKeyID.id)
            return noErr
        }, 1, &eventType, selfPtr, &eventHandler)
    }

    private func dispatch(id: UInt32) {
        guard let action = Self.actionIDs.first(where: { $0.value == id })?.key,
              let handler = handlers[action] else { return }
        DispatchQueue.main.async { handler() }
    }
}
