import Foundation

/// Fixed identities and locations shared by the app, speakr-bridge and the
/// extension.
public enum BridgeIdentity {
    /// Native messaging host name (`BRIDGE_HOST_NAME` in the extension).
    public static let hostName = "com.speakr.bridge"
    /// The extension's ID, fixed by the public `key` in its manifest so an
    /// unpacked or zipped install has the same ID everywhere.
    public static let extensionID = "jiplihbdkoaamkgganhcogapcipmchne"
    public static var allowedOrigin: String { "chrome-extension://\(extensionID)/" }
    /// Bundle identifier of Speakr.app, used to launch it on demand.
    public static let appBundleID = "com.speakr.app"
    /// Environment override for the socket path (tests and the self-test).
    public static let socketEnvironmentKey = "SPEAKR_BRIDGE_SOCKET"

    /// `~/Library/Application Support/Speakr/bridge.sock` on macOS.
    public static func defaultSocketPath(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        home.appendingPathComponent("Library/Application Support/Speakr/bridge.sock").path
    }

    public static func socketPath(environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if let override = environment[socketEnvironmentKey], !override.isEmpty { return override }
        return defaultSocketPath()
    }
}

/// The Chrome native messaging host manifest Speakr writes when Browser
/// companion is turned on.
public struct NativeHostManifest: Codable, Equatable, Sendable {
    public let name: String
    public let description: String
    public let path: String
    public let type: String
    public let allowedOrigins: [String]

    enum CodingKeys: String, CodingKey {
        case name, description, path, type
        case allowedOrigins = "allowed_origins"
    }

    public init(hostPath: String) {
        name = BridgeIdentity.hostName
        description = "Speakr browser companion: lets Speakr for Chrome read with Speakr's local voices."
        path = hostPath
        type = "stdio"
        allowedOrigins = [BridgeIdentity.allowedOrigin]
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public static var fileName: String { "\(BridgeIdentity.hostName).json" }

    /// Per-user NativeMessagingHosts folders of Chromium-family browsers on
    /// macOS, relative to `~/Library/Application Support`. Chrome's is
    /// always written; the others only when the browser is installed (its
    /// support folder exists).
    public static let browserFolders: [(name: String, folder: String, always: Bool)] = [
        ("Google Chrome", "Google/Chrome", true),
        ("Chrome Beta", "Google/Chrome Beta", false),
        ("Chrome Canary", "Google/Chrome Canary", false),
        ("Chromium", "Chromium", false),
        ("Brave", "BraveSoftware/Brave-Browser", false),
        ("Microsoft Edge", "Microsoft Edge", false),
        ("Arc", "Arc/User Data", false),
        ("Vivaldi", "Vivaldi", false),
    ]
}
