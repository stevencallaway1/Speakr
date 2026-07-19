import AppKit
import SwiftUI
import SpeakrCore

/// First-run tutorial: what Speakr does, Accessibility permission, hotkeys +
/// demo. Re-openable from the menu bar ("Tutorial…").
@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?
    private let settings: SettingsStore
    private let playDemo: () -> Void

    init(settings: SettingsStore, playDemo: @escaping () -> Void) {
        self.settings = settings
        self.playDemo = playDemo
    }

    func show() {
        if window == nil {
            let view = OnboardingView(settings: settings, playDemo: playDemo) { [weak self] in
                self?.settings.value.onboardingCompleted = true
                self?.window?.close()
            }
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Welcome to Speakr"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct OnboardingView: View {
    @ObservedObject var settings: SettingsStore
    let playDemo: () -> Void
    let onFinish: () -> Void

    @State private var page = 0
    @State private var axGranted = PermissionManager.accessibilityGranted
    private let pollTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: welcome
                case 1: accessibility
                case 2: hotkeys
                default: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)

            Divider()
            HStack {
                if page > 0 {
                    Button("Back") { page -= 1 }
                }
                Spacer()
                Text("\(page + 1) of 4").foregroundStyle(.tertiary).font(.caption)
                Spacer()
                if page < 3 {
                    Button("Continue") { page += 1 }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Start Using Speakr") { onFinish() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(width: 560, height: 440)
        .onReceive(pollTimer) { _ in
            axGranted = PermissionManager.accessibilityGranted
        }
    }

    private var welcome: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Speakr reads anything on your Mac aloud").font(.title2.bold())
            VStack(alignment: .leading, spacing: 10) {
                Label("Select text anywhere and press a hotkey to hear it",
                      systemImage: "text.cursor")
                Label("Read a whole window — articles, email, chats",
                      systemImage: "macwindow")
                Label("Draw a box around anything — even images — and it's read with local OCR",
                      systemImage: "rectangle.dashed")
                Label("Everything happens on this Mac. Nothing is uploaded, ever.",
                      systemImage: "lock.shield")
            }
            .frame(maxWidth: 400, alignment: .leading)
            Button("Hear a sample now") { playDemo() }
        }
    }

    private var accessibility: some View {
        VStack(spacing: 16) {
            Image(systemName: axGranted ? "checkmark.circle.fill" : "hand.raised.circle")
                .font(.system(size: 56))
                .foregroundStyle(axGranted ? .green : .orange)
            Text("Allow Speakr to read text").font(.title2.bold())
            Text("macOS requires the Accessibility permission for Speakr to see selected text and window content. Speakr only reads text when you press a hotkey — it never monitors your screen.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if axGranted {
                Text("Accessibility permission granted ✓").foregroundStyle(.green)
            } else {
                Button("Grant Accessibility Permission") {
                    PermissionManager.requestAccessibility()
                    PermissionManager.openAccessibilitySettings()
                }
                .buttonStyle(.borderedProminent)
                Text("System Settings → Privacy & Security → Accessibility → enable Speakr")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Screen-region OCR also needs Screen Recording — Speakr will ask the first time you use it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 400)
        }
    }

    private var hotkeys: some View {
        VStack(spacing: 16) {
            Image(systemName: "keyboard").font(.system(size: 48)).foregroundStyle(.tint)
            Text("Your shortcuts").font(.title2.bold())
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    GridRow {
                        Text(settings.value.hotkey(for: action).displayString)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        Text(action.title)
                    }
                }
            }
            Text("Change them anytime in Settings → Shortcuts.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var done: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56)).foregroundStyle(.green)
            Text("You're ready").font(.title2.bold())
            Text("Try it now: select this sentence in any app and press \(settings.value.hotkey(for: .readSelection).displayString).")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            Text("Speakr lives in your menu bar — look for the waveform icon.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
