import XCTest
@testable import SpeakrCore

final class SettingsAndStoreTests: XCTestCase {

    // MARK: AppSettings

    func testDefaultsRoundTrip() {
        let s = AppSettings()
        let decoded = AppSettings.decode(from: s.encoded())
        XCTAssertEqual(s, decoded)
    }

    func testGarbageDataYieldsDefaults() {
        let decoded = AppSettings.decode(from: Data("not json".utf8))
        XCTAssertEqual(decoded, AppSettings())
    }

    func testUnknownVoiceFallsBackToDefault() {
        var s = AppSettings()
        s.voiceID = 9999
        let decoded = AppSettings.decode(from: s.encoded())
        XCTAssertEqual(decoded.voiceID, VoiceCatalog.defaultVoice.id)
    }

    func testBrowserCompanionIsOffByDefaultAndPersists() {
        XCTAssertFalse(AppSettings().browserCompanionEnabled)
        var s = AppSettings()
        s.browserCompanionEnabled = true
        XCTAssertTrue(AppSettings.decode(from: s.encoded()).browserCompanionEnabled)
        // Settings saved by 1.2 (no such field) decode with it off.
        let legacy = Data(#"{"version":6,"voiceID":3,"speed":1.5}"#.utf8)
        let decoded = AppSettings.decode(from: legacy)
        XCTAssertFalse(decoded.browserCompanionEnabled)
        XCTAssertEqual(decoded.speed, 1.5)
    }

    func testSpeedClampedOnDecode() {
        var s = AppSettings()
        s.speed = 12
        let decoded = AppSettings.decode(from: s.encoded())
        XCTAssertEqual(decoded.speed, AppSettings.speedRange.upperBound)
    }

    func testHotkeyConflictDetection() {
        var s = AppSettings()
        let hk = Hotkey(keyCode: 11, modifiers: Hotkey.option)
        s.setHotkey(hk, for: .readThis)
        XCTAssertEqual(s.conflictingAction(for: hk, excluding: .readRegion), .readThis)
        XCTAssertNil(s.conflictingAction(for: hk, excluding: .readThis))
    }

    func testLegacySelectionDefaultsMigrateToControlR() {
        for old in [Hotkey(keyCode: 53, modifiers: Hotkey.option),
                    Hotkey(keyCode: 15, modifiers: Hotkey.option),
                    Hotkey(keyCode: 15, modifiers: Hotkey.option | Hotkey.control)] {
            var settings = AppSettings()
            settings.version = 4
            settings.hotkeys = ["readSelection": old]
            let migrated = AppSettings.decode(from: settings.encoded())
            XCTAssertEqual(migrated.hotkey(for: .readThis), Hotkey(keyCode: 15, modifiers: Hotkey.control))
        }
    }

    func testMigrationPreservesCustomSelectionKeys() {
        for version in [4, 5, 6] {
            var settings = AppSettings()
            settings.version = version
            // Option-Shift-R was a window default, never a selection default.
            let custom = Hotkey(keyCode: 15, modifiers: version == 4 ? Hotkey.option | Hotkey.shift : Hotkey.option)
            settings.hotkeys = [version < 6 ? "readSelection" : "readThis": custom]
            XCTAssertEqual(AppSettings.decode(from: settings.encoded()).hotkey(for: .readThis), custom)
        }
    }

    func testHotkeyMigrationCarriesCustomReadSelectionBindingToReadThis() {
        let legacyJSON = """
        {"version":5,"voiceID":-101,"speed":1.0,
         "hotkeys":{"readSelection":{"keyCode":11,"modifiers":2048},
                    "readWindow":{"keyCode":15,"modifiers":4352}},
         "launchAtLogin":false,"autoShowController":true,"autoUnloadModel":true,
         "clipboardWatchEnabled":false,"onboardingCompleted":true}
        """
        let decoded = AppSettings.decode(from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.hotkey(for: .readThis), Hotkey(keyCode: 11, modifiers: Hotkey.option))
        XCTAssertNil(decoded.hotkeys["readWindow"])
        XCTAssertNil(decoded.hotkeys["readSelection"])
    }

    func testHotkeyMigrationWithNoCustomBindingUsesNewDefault() {
        let legacyJSON = """
        {"version":5,"voiceID":-101,"speed":1.0,"hotkeys":{},
         "launchAtLogin":false,"autoShowController":true,"autoUnloadModel":true,
         "clipboardWatchEnabled":false,"onboardingCompleted":true}
        """
        let decoded = AppSettings.decode(from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.hotkey(for: .readThis), HotkeyAction.readThis.defaultHotkey)
    }

    func testHotkeyValidation() {
        XCTAssertFalse(Hotkey(keyCode: 0, modifiers: 0).isValid)          // bare "A"
        XCTAssertTrue(Hotkey(keyCode: 96, modifiers: 0).isValid)          // F5 alone OK
        XCTAssertTrue(Hotkey(keyCode: 0, modifiers: Hotkey.option).isValid)
    }

    func testHotkeyDisplayString() {
        let hk = Hotkey(keyCode: 35, modifiers: Hotkey.option | Hotkey.shift)
        XCTAssertEqual(hk.displayString, "⌥⇧P")
    }

    func testAllActionsHaveDistinctDefaults() {
        let defaults = HotkeyAction.allCases.map(\.defaultHotkey)
        XCTAssertEqual(Set(defaults).count, defaults.count)
    }

    // MARK: SpokenTextPreferences / window cap

    func testSpokenTextPreferencesRoundTrip() {
        var s = AppSettings()
        s.spokenTextPreferences.includeCodeBlocks = true
        s.spokenTextPreferences.urlHandling = .skip
        let decoded = AppSettings.decode(from: s.encoded())
        XCTAssertTrue(decoded.spokenTextPreferences.includeCodeBlocks)
        XCTAssertEqual(decoded.spokenTextPreferences.urlHandling, .skip)
    }

    func testMaxAutomaticWindowCharactersDefaultsAndRoundTrips() {
        XCTAssertEqual(AppSettings().maxAutomaticWindowCharacters,
                       AppSettings.defaultMaxAutomaticWindowCharacters)
        var s = AppSettings()
        s.maxAutomaticWindowCharacters = 5000
        let decoded = AppSettings.decode(from: s.encoded())
        XCTAssertEqual(decoded.maxAutomaticWindowCharacters, 5000)
    }

    func testMissingNewFieldsFallBackToDefaultsOnOldData() {
        // Simulate a pre-migration payload missing the new keys entirely.
        let legacyJSON = """
        {"version":5,"voiceID":-101,"speed":1.0,"hotkeys":{},"launchAtLogin":false,
         "autoShowController":true,"autoUnloadModel":true,"clipboardWatchEnabled":false,
         "onboardingCompleted":true}
        """
        let decoded = AppSettings.decode(from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.spokenTextPreferences, SpokenTextPreferences.default)
        XCTAssertEqual(decoded.maxAutomaticWindowCharacters, AppSettings.defaultMaxAutomaticWindowCharacters)
    }

    // MARK: ResumeStore

    private func makeStore() -> (ResumeStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakr-tests-\(UUID().uuidString)/positions.json")
        return (ResumeStore(fileURL: url), url)
    }

    func testSaveAndLoadPosition() {
        let (store, url) = makeStore()
        let hash = ResumeStore.hash(of: "some long text")
        store.savePosition(textHash: hash, sentenceIndex: 10, sentenceCount: 40)
        XCTAssertEqual(store.position(for: hash)?.sentenceIndex, 10)
        // Reload from disk.
        let store2 = ResumeStore(fileURL: url)
        XCTAssertEqual(store2.position(for: hash)?.sentenceIndex, 10)
    }

    func testShortTextsNotSaved() {
        let (store, _) = makeStore()
        store.savePosition(textHash: "abc", sentenceIndex: 3, sentenceCount: 10)
        XCTAssertNil(store.position(for: "abc"))
    }

    func testFinishedTextClearsPosition() {
        let (store, _) = makeStore()
        store.savePosition(textHash: "h", sentenceIndex: 10, sentenceCount: 40)
        store.savePosition(textHash: "h", sentenceIndex: 39, sentenceCount: 40) // last sentence
        XCTAssertNil(store.position(for: "h"))
    }

    func testLRUCap() {
        let (store, _) = makeStore()
        for i in 0..<60 {
            store.savePosition(textHash: "hash\(i)", sentenceIndex: 5, sentenceCount: 30)
        }
        XCTAssertNil(store.position(for: "hash0"))
        XCTAssertNotNil(store.position(for: "hash59"))
    }

    func testHashStableAndContentFree() {
        let h1 = ResumeStore.hash(of: "hello")
        let h2 = ResumeStore.hash(of: "hello")
        XCTAssertEqual(h1, h2)
        XCTAssertEqual(h1.count, 64)
        XCTAssertFalse(h1.contains("hello"))
    }
}
