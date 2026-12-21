import Foundation

/// One local voice. Positive IDs are Kokoro speaker indexes inside voices.bin.
/// Negative IDs are other local engines resolved by `modelName`.
public struct Voice: Identifiable, Equatable, Sendable {
    public let id: Int
    public let modelName: String   // e.g. "af_heart" or an AVSpeech voice identifier
    public let displayName: String // e.g. "Heart (US female)"

    public init(id: Int, modelName: String, displayName: String) {
        self.id = id
        self.modelName = modelName
        self.displayName = displayName
    }
}

public enum VoiceCatalog {
    public static let kokoroHeart = Voice(id: 3, modelName: "af_heart", displayName: "Heart — US female")
    public static let appleFallbackVoices = [
        Voice(id: -102, modelName: "com.apple.voice.compact.en-US.Samantha", displayName: "Samantha — Apple"),
        Voice(id: -103, modelName: "com.apple.voice.super-compact.en-GB.Daniel", displayName: "Daniel — Apple UK"),
    ]

    /// Curated English voices surfaced in the UI, best-first.
    public static let english: [Voice] = [
        Voice(id: -101, modelName: "com.apple.voice.premium.en-US.Ava", displayName: "Ava — Apple Premium"),
    ] + appleFallbackVoices + [
        Voice(id: -201, modelName: "chatterbox-turbo", displayName: "Chatterbox Turbo — Premium Local"),
        kokoroHeart,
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

    public static func isSystemVoice(id: Int) -> Bool {
        (-199 ... -100).contains(id)
    }

    public static func isChatterboxVoice(id: Int) -> Bool {
        (-299 ... -200).contains(id)
    }

    public static func voice(id: Int) -> Voice? {
        english.first { $0.id == id }
    }
}
