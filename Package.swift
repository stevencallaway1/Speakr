// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Speakr",
    platforms: [.macOS(.v14)],
    targets: [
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
            dependencies: ["SpeakrCore", "CSherpaOnnx"],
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
        // App-level tests (document import fixtures) against the executable
        // target via @testable import.
        .testTarget(
            name: "SpeakrTests",
            dependencies: ["Speakr"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
