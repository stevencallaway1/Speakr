import AVFoundation
import Foundation
import SpeakrCore

/// Optional premium local TTS backend powered by Resemble AI Chatterbox.
/// The Python runtime and model weights live in Application Support so the
/// normal app stays small and Kokoro remains the dependable built-in engine.
final class ChatterboxEngine: SpeechEngine {
    let name = "Chatterbox"

    private let fileManager = FileManager.default

    func synthesize(text: String, voiceID: Int, speed: Double) throws -> AudioChunk {
        let paths = try runtimePaths()
        guard fileManager.fileExists(atPath: paths.python.path) else {
            throw ChatterboxEngineError.runtimeNotInstalled(paths.python)
        }
        guard fileManager.fileExists(atPath: paths.reference.path) else {
            throw ChatterboxEngineError.referenceClipMissing(paths.reference)
        }
        guard let helper = Bundle.module.url(forResource: "chatterbox_synth", withExtension: "py",
                                             subdirectory: "Resources") else {
            throw ChatterboxEngineError.helperMissing
        }

        let workDir = paths.root.appendingPathComponent("work", isDirectory: true)
        try fileManager.createDirectory(at: workDir, withIntermediateDirectories: true)
        let input = workDir.appendingPathComponent("\(UUID().uuidString).txt")
        let output = workDir.appendingPathComponent("\(UUID().uuidString).wav")
        try text.write(to: input, atomically: true, encoding: .utf8)
        defer {
            try? fileManager.removeItem(at: input)
            try? fileManager.removeItem(at: output)
        }

        let process = Process()
        process.executableURL = paths.python
        process.arguments = [
            helper.path,
            "--text-file", input.path,
            "--output", output.path,
            "--reference", paths.reference.path,
            "--model", VoiceCatalog.voice(id: voiceID)?.modelName ?? "chatterbox-turbo",
            "--speed", String(speed)
        ]
        process.currentDirectoryURL = paths.root
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        try process.run()
        let deadline = Date().addingTimeInterval(600)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        if process.isRunning {
            process.terminate()
            throw ChatterboxEngineError.synthesisFailed("Timed out after 10 minutes. The first Chatterbox run may still be downloading model files; try again once the download finishes.")
        }

        let outputText = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard process.terminationStatus == 0 else {
            throw ChatterboxEngineError.synthesisFailed(outputText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard fileManager.fileExists(atPath: output.path) else {
            throw ChatterboxEngineError.outputMissing
        }
        return try Self.loadWAV(output)
    }

    static func supportDirectory() -> URL {
        let base = fileManagerURL(
            for: .applicationSupportDirectory,
            in: .userDomainMask).appendingPathComponent("Speakr", isDirectory: true)
        return base.appendingPathComponent("Chatterbox", isDirectory: true)
    }

    static func referenceClipURL() -> URL {
        supportDirectory().appendingPathComponent("reference.wav")
    }

    private func runtimePaths() throws -> (root: URL, python: URL, reference: URL) {
        let root = Self.supportDirectory()
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return (
            root,
            root.appendingPathComponent(".venv/bin/python"),
            Self.referenceClipURL()
        )
    }

    private static func fileManagerURL(for directory: FileManager.SearchPathDirectory,
                                       in domainMask: FileManager.SearchPathDomainMask) -> URL {
        FileManager.default.urls(for: directory, in: domainMask)[0]
    }

    private static func loadWAV(_ url: URL) throws -> AudioChunk {
        let file = try AVAudioFile(forReading: url)
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                   sampleRate: file.fileFormat.sampleRate,
                                   channels: 1,
                                   interleaved: false)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw ChatterboxEngineError.outputMissing
        }
        try file.read(into: buffer)
        let frameCount = Int(buffer.frameLength)
        guard let channel = buffer.floatChannelData?[0], frameCount > 0 else {
            throw ChatterboxEngineError.outputMissing
        }
        return AudioChunk(samples: Array(UnsafeBufferPointer(start: channel, count: frameCount)),
                          sampleRate: buffer.format.sampleRate)
    }
}
