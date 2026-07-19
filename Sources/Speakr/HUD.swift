import AppKit
import SwiftUI

/// Transient toast messages, optionally with one action button
/// (e.g. "Open System Settings" when a permission is missing).
@MainActor
enum HUD {
    private static var panel: NSPanel?
    private static var dismissWork: DispatchWorkItem?

    static func show(_ message: String, actionTitle: String? = nil,
                     action: (() -> Void)? = nil) {
        dismissWork?.cancel()
        panel?.orderOut(nil)

        let content = HUDView(message: message, actionTitle: actionTitle) {
            action?()
            hide()
        }
        let hosting = NSHostingController(rootView: content)
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.nonactivatingPanel, .borderless]
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        if let screen = NSScreen.main {
            let size = hosting.view.fittingSize
            panel.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2,
                                  y: screen.visibleFrame.maxY - size.height - 24,
                                  width: size.width, height: size.height), display: true)
        }
        panel.orderFrontRegardless()
        Self.panel = panel

        let work = DispatchWorkItem { hide() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (actionTitle == nil ? 3.5 : 6.0),
                                      execute: work)
    }

    static func showError(_ error: ReadError) {
        switch error {
        case .accessibilityDenied:
            show(error.errorDescription ?? "", actionTitle: "Open System Settings") {
                PermissionManager.openAccessibilitySettings()
            }
        case .screenRecordingDenied:
            show(error.errorDescription ?? "", actionTitle: "Open System Settings") {
                PermissionManager.openScreenRecordingSettings()
            }
        default:
            show(error.errorDescription ?? "Something went wrong")
        }
    }

    static func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct HUDView: View {
    let message: String
    let actionTitle: String?
    let onAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .foregroundStyle(.secondary)
            Text(message)
                .font(.system(size: 13, weight: .medium))
            if let actionTitle {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .fixedSize()
    }
}
