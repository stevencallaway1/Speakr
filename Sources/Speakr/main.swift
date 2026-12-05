import AppKit

// `speakr --selftest` synthesizes one sentence with Kokoro and exits non-zero
// on failure. Used by CI/build scripts; requires the model (bundle or
// SPEAKR_MODEL_DIR).
if CommandLine.arguments.contains("--selftest") {
    guard let dir = KokoroEngine.locateModel() else {
        FileHandle.standardError.write(Data("selftest: model not found\n".utf8))
        exit(2)
    }
    let engine = KokoroEngine(modelDirectory: dir)
    do {
        let start = Date()
        let chunk = try engine.synthesize(
            text: "Speakr self test passed.", voiceID: 3, speed: 1.0)
        let seconds = Double(chunk.samples.count) / chunk.sampleRate
        let rms = (chunk.samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(chunk.samples.count)).squareRoot()
        guard seconds > 0.5, rms > 0.005 else {
            FileHandle.standardError.write(Data("selftest: implausible audio (\(seconds)s, rms \(rms))\n".utf8))
            exit(3)
        }
        print("selftest OK: \(String(format: "%.2f", seconds))s audio at \(Int(chunk.sampleRate))Hz, rms \(String(format: "%.3f", rms)), synthesized in \(String(format: "%.2f", -start.timeIntervalSinceNow))s")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("selftest failed: \(error)\n".utf8))
        exit(1)
    }
}

// `speakr --bridge-selftest` checks the browser companion path end to end
// (speakr-bridge must sit next to this executable; needs the model too).
if CommandLine.arguments.contains("--bridge-selftest") {
    exit(MainActor.assumeIsolated { BridgeSelfTest.run() })
}

// Menu bar app: no Dock icon, no main window. LSUIElement in Info.plist
// handles the bundled app; the accessory policy covers `swift run` dev builds.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
