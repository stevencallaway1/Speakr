import Foundation
import AppKit
import Carbon.HIToolbox
import SpeakrCore
import os.log

/// Registers global hotkeys via Carbon RegisterEventHotKey (no special
/// permission required) and dispatches to action handlers.
final class HotkeyManager {
    private var handlers: [HotkeyAction: () -> Void] = [:]
    private var registered: [HotkeyAction: EventHotKeyRef] = [:]
    private var activeHotkeys: [HotkeyAction: Hotkey] = [:]
    private var eventHandler: EventHandlerRef?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var lastDispatch: (action: HotkeyAction, time: TimeInterval)?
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
        activeHotkeys = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.map {
            ($0, settings.hotkey(for: $0))
        })
        installEventMonitorIfNeeded()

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
                if action == .readThis {
                    Self.log.notice("Read This registered as \(hotkey.displayString, privacy: .public)")
                }
            } else {
                Self.log.error("Failed to register hotkey for \(action.rawValue, privacy: .public): \(status)")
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
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, hotKeyID.signature == OSType(0x53504B52) else {
                return OSStatus(eventNotHandledErr)
            }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            manager.dispatch(id: hotKeyID.id)
            return noErr
        }, 1, &eventType, selfPtr, &eventHandler)
        if status != noErr {
            Self.log.error("Hotkey event handler installation failed: \(status)")
        }
    }

    private func dispatch(id: UInt32) {
        guard let action = Self.actionIDs.first(where: { $0.value == id })?.key else { return }
        dispatch(action: action, source: "Carbon")
    }

    private func installEventMonitorIfNeeded() {
        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.dispatch(event: event)
            }
        }
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                if self?.dispatch(event: event) == true { return nil }
                return event
            }
        }
    }

    @discardableResult
    private func dispatch(event: NSEvent) -> Bool {
        let hotkey = Hotkey(keyCode: UInt32(event.keyCode), modifiers: carbonModifiers(from: event.modifierFlags))
        guard let action = activeHotkeys.first(where: { $0.value == hotkey })?.key,
              handlers[action] != nil else { return false }
        if !event.isARepeat {
            dispatch(action: action, source: "AppKit")
        }
        // A local event for an assigned shortcut stays consumed when a second
        // delivery or a held key is suppressed.
        return true
    }

    private func dispatch(action: HotkeyAction, source: String) {
        guard let handler = handlers[action] else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Both Carbon and the AppKit fallback can see the same press.
        // Apply the same guard regardless of which delivers it first.
        if let lastDispatch, lastDispatch.action == action, now - lastDispatch.time <= 0.25 {
            return
        }
        lastDispatch = (action, now)
        if action == .readThis {
            Self.log.notice("Read This shortcut dispatched via \(source, privacy: .public)")
        }
        DispatchQueue.main.async { handler() }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Hotkey.cmd }
        if flags.contains(.shift) { modifiers |= Hotkey.shift }
        if flags.contains(.option) { modifiers |= Hotkey.option }
        if flags.contains(.control) { modifiers |= Hotkey.control }
        return modifiers
    }
}
