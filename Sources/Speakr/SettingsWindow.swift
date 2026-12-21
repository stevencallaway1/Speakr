import AppKit
import SwiftUI
import SpeakrCore

/// The Settings window (General / Shortcuts / About).
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: SettingsStore
    private let playback: PlaybackController
    private let bridge: BrowserBridge
    private let onHotkeysChanged: () -> Void

    init(settings: SettingsStore, playback: PlaybackController, bridge: BrowserBridge,
         onHotkeysChanged: @escaping () -> Void) {
        self.settings = settings
        self.playback = playback
        self.bridge = bridge
        self.onHotkeysChanged = onHotkeysChanged
    }

    func show() {
        if window == nil {
            let view = SettingsRootView(settings: settings, playback: playback, bridge: bridge,
                                        onHotkeysChanged: onHotkeysChanged)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Speakr Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct SettingsRootView: View {
    @ObservedObject var settings: SettingsStore
    let playback: PlaybackController
    let bridge: BrowserBridge
    let onHotkeysChanged: () -> Void

    var body: some View {
        TabView {
            GeneralTab(settings: settings, playback: playback, bridge: bridge)
                .tabItem { Label("General", systemImage: "gearshape") }
            ReadingTab(settings: settings)
                .tabItem { Label("Reading", systemImage: "text.book.closed") }
            ShortcutsTab(settings: settings, onHotkeysChanged: onHotkeysChanged)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            DiagnosticsTab(playback: playback)
                .tabItem { Label("Diagnostics", systemImage: "waveform.path.ecg") }
            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 460)
        .padding(.bottom, 8)
    }
}

private struct GeneralTab: View {
    @ObservedObject var settings: SettingsStore
    let playback: PlaybackController
    @ObservedObject var bridge: BrowserBridge
    @State private var accessibilityGranted = PermissionManager.accessibilityGranted
    @State private var screenRecordingGranted = PermissionManager.screenRecordingGranted

    var body: some View {
        Form {
            Picker("Voice", selection: $settings.value.voiceID) {
                ForEach(VoiceCatalog.english) { voice in
                    Text(voice.displayName).tag(voice.id)
                }
            }
            HStack {
                Slider(value: $settings.value.speed, in: AppSettings.speedRange, step: 0.1) {
                    Text("Speed")
                }
                Text(String(format: "%.1f×", settings.value.speed))
                    .monospacedDigit()
                    .frame(width: 42, alignment: .trailing)
            }
            Button("Preview Voice") {
                playback.startReading(
                    text: "This is how I sound. I hope you like my voice.", origin: .demo)
            }

            Divider().padding(.vertical, 4)

            Toggle("Launch at login", isOn: Binding(
                get: { settings.value.launchAtLogin },
                set: { settings.setLaunchAtLogin($0) }))
            Toggle("Show floating controller when reading", isOn: $settings.value.autoShowController)
            Toggle("Read new clipboard text automatically",
                   isOn: $settings.value.clipboardWatchEnabled)
            Toggle("Free voice-model memory after 10 minutes idle",
                   isOn: $settings.value.autoUnloadModel)
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Browser companion (Speakr for Chrome)",
                       isOn: $settings.value.browserCompanionEnabled)
                Text(browserCompanionCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider().padding(.vertical, 4)

            LabeledContent("Voice engine") {
                Text(playback.kokoroAvailable
                     ? "Kokoro (local neural voices)"
                     : "System voice — Kokoro model missing from app bundle")
                    .foregroundStyle(playback.kokoroAvailable ? .green : .orange)
            }
            LabeledContent("Chatterbox reference") {
                Text(playback.chatterboxReferenceClipPath)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            LabeledContent("Permissions") {
                VStack(alignment: .trailing) {
                    PermissionStatusRow(permission: .accessibility, granted: accessibilityGranted)
                    PermissionStatusRow(permission: .screenRecording, granted: screenRecordingGranted)
                }
            }
        }
        .padding(20)
        .onChange(of: settings.value.speed) { playback.applySettingsChange() }
        .onChange(of: settings.value.voiceID) { playback.applySettingsChange() }
        .onChange(of: settings.value.autoUnloadModel) { playback.applySettingsChange() }
        .onAppear(perform: refreshPermissions)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
    }

    private func refreshPermissions() {
        accessibilityGranted = PermissionManager.accessibilityGranted
        screenRecordingGranted = PermissionManager.screenRecordingGranted
    }

    private var browserCompanionCaption: String {
        switch bridge.status {
        case .off:
            return "Lets the Speakr for Chrome extension read pages with Speakr's voices, on this Mac."
        case .waiting:
            return "Waiting for Speakr for Chrome. Install the extension and choose \"Speakr app (local)\" as its engine."
        case .connected(let version):
            return "Connected to Speakr for Chrome \(version)."
        case .failed(let reason):
            return "Couldn't start: \(reason)"
        }
    }
}

private struct ReadingTab: View {
    @ObservedObject var settings: SettingsStore

    private static let urlOptions: [(SpokenTextPreferences.URLHandling, String)] = [
        (.domainOnly, "Speak domain only"),
        (.skip, "Skip links"),
        (.full, "Speak full link"),
    ]
    private static let windowCapOptions: [(Int, String)] = [
        (5_000, "5,000 characters"),
        (20_000, "20,000 characters"),
        (50_000, "50,000 characters"),
        (Int.max, "No limit"),
    ]

    var body: some View {
        Form {
            Section("Content") {
                Toggle("Read bylines and author names", isOn: $settings.value.spokenTextPreferences.readBylines)
                Toggle("Read code blocks", isOn: $settings.value.spokenTextPreferences.includeCodeBlocks)
                Toggle("Read footnotes", isOn: $settings.value.spokenTextPreferences.includeFootnotes)
                Toggle("Read image descriptions", isOn: $settings.value.spokenTextPreferences.includeImageDescriptions)
                Picker("Links", selection: $settings.value.spokenTextPreferences.urlHandling) {
                    ForEach(Self.urlOptions, id: \.0) { option, label in
                        Text(label).tag(option)
                    }
                }
            }
            Section("Window reading") {
                Picker("Automatic read limit", selection: $settings.value.maxAutomaticWindowCharacters) {
                    ForEach(Self.windowCapOptions, id: \.0) { count, label in
                        Text(label).tag(count)
                    }
                }
                Text("Above this size, Speakr asks before reading a whole window automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
    }
}

private struct DiagnosticsTab: View {
    let playback: PlaybackController
    @State private var refreshToken = 0

    var body: some View {
        let metrics = playback.metrics
        Form {
            Section("Reading") {
                LabeledContent("Successful first-attempt reads", value: percent(metrics.firstAttemptSuccessRate))
                LabeledContent("Read This invocations", value: "\(metrics.readThisInvocationCount)")
            }
            Section("Playback") {
                LabeledContent("Median time to first audio",
                               value: metrics.medianTimeToFirstAudio.map { String(format: "%.2fs", $0) } ?? "—")
                LabeledContent("Underruns", value: "\(metrics.underrunCount)")
                LabeledContent("Neural → Apple voice fallbacks", value: "\(metrics.neuralToAppleFallbackCount)")
            }
            Section("Extraction success by source") {
                ForEach(ReadOrigin.allCases, id: \.self) { origin in
                    if let rate = metrics.successRate(for: origin.rawValue) {
                        LabeledContent(origin.rawValue.capitalized, value: percent(rate))
                    }
                }
            }
            Text("Counts and durations only — never source text, URLs, or window titles. Not sent anywhere.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .id(refreshToken)
        .toolbar {
            Button("Refresh") { refreshToken += 1 }
        }
    }

    private func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.0f%%", value * 100)
    }
}

private struct PermissionStatusRow: View {
    let permission: PermissionManager.Permission
    let granted: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(granted ? .green : .orange)
                .accessibilityHidden(true)
            Text(permission.title)
                .accessibilityValue(granted ? "Granted" : "Needs permission")
            if !granted {
                Button("Restore Access") {
                    PermissionManager.showRecovery(for: permission)
                }
                .controlSize(.small)
                .accessibilityLabel("Restore \(permission.title) access")
            }
        }
        .font(.system(size: 12))
    }
}

private struct ShortcutsTab: View {
    @ObservedObject var settings: SettingsStore
    let onHotkeysChanged: () -> Void
    @State private var recordingAction: HotkeyAction?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            ForEach(HotkeyAction.allCases, id: \.self) { action in
                LabeledContent(action.title) {
                    Button {
                        recordingAction = recordingAction == action ? nil : action
                        errorMessage = nil
                    } label: {
                        Text(recordingAction == action
                             ? "Press keys…"
                             : settings.value.hotkey(for: action).displayString)
                            .frame(minWidth: 90)
                    }
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Text("Click a shortcut, then press the new key combination. Shortcuts need at least one modifier key (⌘⌥⇧⌃) unless they use a function key.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(KeyCaptureView(isActive: recordingAction != nil) { hotkey in
            guard let action = recordingAction else { return }
            if !hotkey.isValid {
                errorMessage = "Add a modifier key (⌘⌥⇧⌃) to this shortcut."
            } else if let conflict = settings.value.conflictingAction(for: hotkey, excluding: action) {
                errorMessage = "Already used by “\(conflict.title)”."
            } else {
                settings.value.setHotkey(hotkey, for: action)
                onHotkeysChanged()
                errorMessage = nil
            }
            recordingAction = nil
        })
    }
}

/// Invisible NSView that grabs the next keyDown while recording a shortcut.
private struct KeyCaptureView: NSViewRepresentable {
    let isActive: Bool
    let onCapture: (Hotkey) -> Void

    func makeNSView(context: Context) -> CaptureView { CaptureView() }

    func updateNSView(_ view: CaptureView, context: Context) {
        view.onCapture = onCapture
        if isActive {
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        }
        view.isActive = isActive
    }

    final class CaptureView: NSView {
        var onCapture: ((Hotkey) -> Void)?
        var isActive = false

        override var acceptsFirstResponder: Bool { isActive }

        override func keyDown(with event: NSEvent) {
            guard isActive else { return super.keyDown(with: event) }
            var mods: UInt32 = 0
            if event.modifierFlags.contains(.command) { mods |= Hotkey.cmd }
            if event.modifierFlags.contains(.shift) { mods |= Hotkey.shift }
            if event.modifierFlags.contains(.option) { mods |= Hotkey.option }
            if event.modifierFlags.contains(.control) { mods |= Hotkey.control }
            onCapture?(Hotkey(keyCode: UInt32(event.keyCode), modifiers: mods))
        }
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Speakr").font(.title2.bold())
            Text("A local-first reading voice for your Mac. All text extraction, OCR, and speech generation happen on this machine. Nothing you read is ever uploaded, logged, or stored.")
            Text("Voices: Kokoro-82M (Apache 2.0) via sherpa-onnx (Apache 2.0). OCR: Apple Vision. Capture: ScreenCaptureKit.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            Text("Uninstall").font(.headline)
            Text("Quit Speakr, delete Speakr.app, then remove:\n~/Library/Application Support/Speakr\n(defaults: speakr.settings.v1 in the app's preferences)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
