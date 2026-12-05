import Foundation

public enum PlaybackState: String, Sendable {
    case idle
    case preparing   // extracting / synthesizing first sentence
    case playing
    case paused
    case error
}

/// Where the text being read came from — used for messaging and cleanup rules.
public enum ReadOrigin: String, CaseIterable, Sendable {
    case selection
    case window
    case region
    case demo
    case clipboard
    case service
    case file
    case image
    /// A page read through Speakr for Chrome (the browser companion).
    case browser
}
