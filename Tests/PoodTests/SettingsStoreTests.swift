import XCTest
@testable import PoodKit

final class InMemoryKeychain: KeychainStoring {
    var stored: String?
    func read() -> String? { stored }
    func save(_ value: String) { stored = value }
    func delete() { stored = nil }
}

final class SettingsStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var keychain: InMemoryKeychain!
    private var store: SettingsStore!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "PoodTests")
        defaults.removePersistentDomain(forName: "PoodTests")
        keychain = InMemoryKeychain()
        store = SettingsStore(defaults: defaults, keychain: keychain)
    }

    func testDefaults() {
        XCTAssertEqual(store.model, "google/gemini-2.5-flash-lite")
        XCTAssertEqual(store.hotkey, .fn)
        XCTAssertEqual(store.maxRecordingSeconds, 120)
        XCTAssertFalse(store.onboardingCompleted)
        XCTAssertTrue(store.systemPrompt.contains("dictation transcription engine"))
        XCTAssertNil(store.apiKey)
    }

    func testApiKeyGoesToKeychainOnly() {
        store.apiKey = "sk-test"
        XCTAssertEqual(keychain.stored, "sk-test")
        XCTAssertNil(defaults.string(forKey: "apiKey"))
        store.apiKey = nil
        XCTAssertNil(keychain.stored)
    }

    func testMaxRecordingSecondsClamped() {
        store.maxRecordingSeconds = 10
        XCTAssertEqual(store.maxRecordingSeconds, 30)
        store.maxRecordingSeconds = 999
        XCTAssertEqual(store.maxRecordingSeconds, 300)
    }

    func testPersistence() {
        store.model = "openai/gpt-audio-mini"
        store.hotkey = .rightCommand
        store.onboardingCompleted = true
        let reloaded = SettingsStore(defaults: defaults, keychain: keychain)
        XCTAssertEqual(reloaded.model, "openai/gpt-audio-mini")
        XCTAssertEqual(reloaded.hotkey, .rightCommand)
        XCTAssertTrue(reloaded.onboardingCompleted)
    }

    func testHotkeyKeyCodes() {
        XCTAssertEqual(HotkeyKey.fn.keyCode, 63)
        XCTAssertEqual(HotkeyKey.rightCommand.keyCode, 54)
        XCTAssertEqual(HotkeyKey.rightOption.keyCode, 61)
    }
}
