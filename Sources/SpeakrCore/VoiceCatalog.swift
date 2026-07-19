import Foundation

/// One Kokoro voice. `id` is the speaker index inside voices.bin of
/// kokoro-multi-lang-v1_0 (mapping from sherpa-onnx scripts/kokoro/v1.0).
public struct Voice: Identifiable, Equatable, Sendable {
    public let id: Int
    public let modelName: String   // e.g. "af_heart"
    public let displayName: String // e.g. "Heart (US female)"

    public init(id: Int, modelName: String, displayName: String) {
        self.id = id
        self.modelName = modelName
        self.displayName = displayName
    }
}

public enum VoiceCatalog {
    /// Curated English voices surfaced in the UI, best-first.
    public static let english: [Voice] = [
        Voice(id: 3, modelName: "af_heart", displayName: "Heart — US female"),
        Voice(id: 2, modelName: "af_bella", displayName: "Bella — US female"),
        Voice(id: 6, modelName: "af_nicole", displayName: "Nicole — US female (soft)"),
        Voice(id: 9, modelName: "af_sarah", displayName: "Sarah — US female"),
        Voice(id: 11, modelName: "am_adam", displayName: "Adam — US male"),
        Voice(id: 16, modelName: "am_michael", displayName: "Michael — US male"),
        Voice(id: 14, modelName: "am_fenrir", displayName: "Fenrir — US male (deep)"),
        Voice(id: 21, modelName: "bf_emma", displayName: "Emma — UK female"),
        Voice(id: 23, modelName: "bf_lily", displayName: "Lily — UK female"),
        Voice(id: 26, modelName: "bm_george", displayName: "George — UK male"),
        Voice(id: 25, modelName: "bm_fable", displayName: "Fable — UK male"),
    ]

    public static let defaultVoice = english[0]

    public static func voice(id: Int) -> Voice? {
        english.first { $0.id == id }
    }
}
