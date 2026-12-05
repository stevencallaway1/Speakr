// swift-tools-version: 6.0
import PackageDescription

// The bridge between Speakr and Speakr for Chrome: Foundation only, so it
// also builds and tests on Linux.
var targets: [Target] = [
    // Message types, framing, the Unix socket and host-manifest model shared
    // by the app and speakr-bridge.
    .target(
        name: "SpeakrBridgeProtocol",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // Chrome's native messaging host. Relays between the extension (stdio)
    // and the app (Unix socket). Bundled at Speakr.app/Contents/MacOS/.
    .executableTarget(
        name: "speakr-bridge",
        dependencies: ["SpeakrBridgeProtocol"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(
        name: "SpeakrBridgeTests",
        dependencies: ["SpeakrBridgeProtocol", "speakr-bridge"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
]

#if os(macOS)
targets += [
    // Pure logic: text cleanup, sentence splitting, OCR layout ordering,
    // settings/hotkey models, resume store. No AppKit. Fully unit-testable.
    .target(
        name: "SpeakrCore",
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // C shim over the vendored sherpa-onnx C API (Vendor/sherpa-onnx).
    .target(
        name: "CSherpaOnnx"
    ),
    .executableTarget(
        name: "Speakr",
        dependencies: ["SpeakrCore", "CSherpaOnnx", "SpeakrBridgeProtocol"],
        resources: [.copy("Resources")],
        swiftSettings: [.swiftLanguageMode(.v5)],
        linkerSettings: [
            .linkedLibrary("sherpa-onnx-c-api"),
            .unsafeFlags([
                "-LVendor/sherpa-onnx/lib",
                "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                "-Xlinker", "-rpath", "-Xlinker", "Vendor/sherpa-onnx/lib",
            ]),
        ]
    ),
    .testTarget(
        name: "SpeakrCoreTests",
        dependencies: ["SpeakrCore"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    // App-level tests (document import fixtures, browser bridge) against the
    // executable target via @testable import.
    .testTarget(
        name: "SpeakrTests",
        dependencies: ["Speakr", "SpeakrBridgeProtocol"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
]
#endif

let package = Package(
    name: "Speakr",
    platforms: [.macOS(.v14)],
    targets: targets
)
