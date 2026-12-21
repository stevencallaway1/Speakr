import Foundation
import AppKit
import ApplicationServices
import CoreGraphics

/// Uses the public macOS permission APIs. The user changes grants in System Settings.
enum PermissionManager {
    enum Permission {
        case accessibility
        case screenRecording

        var title: String {
            switch self {
            case .accessibility: return "Accessibility"
            case .screenRecording: return "Screen Recording"
            }
        }

        var granted: Bool {
            switch self {
            case .accessibility: return AXIsProcessTrusted()
            case .screenRecording: return CGPreflightScreenCaptureAccess()
            }
        }

        fileprivate var settingsAnchor: String {
            switch self {
            case .accessibility: return "Privacy_Accessibility"
            case .screenRecording: return "Privacy_ScreenCapture"
            }
        }

        fileprivate var settingsPane: String {
            switch self {
            case .accessibility: return "Accessibility"
            case .screenRecording: return "Screen & System Audio Recording (Screen Recording on older macOS)"
            }
        }

        fileprivate func request() {
            switch self {
            case .accessibility:
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                AXIsProcessTrustedWithOptions(options)
            case .screenRecording:
                CGRequestScreenCaptureAccess()
            }
        }
    }

    static var accessibilityGranted: Bool { Permission.accessibility.granted }
    static var screenRecordingGranted: Bool { Permission.screenRecording.granted }

    @MainActor
    static func showRecovery(for permission: Permission) {
        let alert = NSAlert()
        alert.messageText = "Allow Speakr in \(permission.title)"
        alert.informativeText = """
            In System Settings → Privacy & Security → \(permission.settingsPane), enable Speakr. If it already appears enabled but the shortcut fails, remove that entry, then use + to add Speakr.app from Applications and enable it. Authenticate if macOS asks.

            Quit and reopen Speakr after changing the grant, then try the shortcut again.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        if !permission.granted { permission.request() }
        let privacy = "x-apple.systempreferences:com.apple.preference.security"
        if let url = URL(string: "\(privacy)?\(permission.settingsAnchor)"), NSWorkspace.shared.open(url) {
            return
        }
        if let url = URL(string: privacy) { NSWorkspace.shared.open(url) }
    }
}
