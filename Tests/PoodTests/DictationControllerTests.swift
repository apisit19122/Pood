import XCTest
@testable import PoodKit

@MainActor
final class MockRecorder: Recording {
    var onLevel: ((Float) -> Void)?
    var onMaxDurationReached: (() -> Void)?
    var isRecording = false
    var result = RecordingResult(wavData: Data([1, 2, 3]), duration: 5.0, voicedBuffers: 50)
    private(set) var discarded = false
    private(set) var startedMaxDuration: TimeInterval?

    func start(maxDuration: TimeInterval) throws {
        isRecording = true
        startedMaxDuration = maxDuration
    }

    func stop() -> RecordingResult? {
        guard isRecording else { return nil }
        isRecording = false
        return result
    }

    func discard() {
        isRecording = false
        discarded = true
    }
}

final class MockTranscriber: TranscriptionRunning, @unchecked Sendable {
    var result: TranscriptionResult = .success("ข้อความ")
    var callsRetry = false
    private(set) var receivedDuration: TimeInterval?
    private(set) var receivedPrompt: String?

    func transcribe(
        audioBase64: String, systemPrompt: String,
        recordedDuration: TimeInterval, onRetry: @escaping () -> Void
    ) async -> TranscriptionResult {
        receivedDuration = recordedDuration
        receivedPrompt = systemPrompt
        if callsRetry { onRetry() }
        return result
    }
}

final class HangingTranscriber: TranscriptionRunning, @unchecked Sendable {
    func transcribe(
        audioBase64: String, systemPrompt: String,
        recordedDuration: TimeInterval, onRetry: @escaping () -> Void
    ) async -> TranscriptionResult {
        try? await Task.sleep(nanoseconds: 10_000_000_000)
        return .failure
    }
}

@MainActor
final class MockInjector: TextInserting {
    var outcome: InjectionOutcome = .inserted
    private(set) var insertedTexts: [String] = []

    func insert(_ text: String) -> InjectionOutcome {
        insertedTexts.append(text)
        return outcome
    }
}

@MainActor
final class MockOverlay: OverlayPresenting {
    var onCancel: (() -> Void)?
    private(set) var shownStates: [OverlayState] = []
    private(set) var hidden = false

    func show(_ state: OverlayState) { shownStates.append(state) }
    func hide() { hidden = true }
    func updateLevel(_ level: Float) {}
}

@MainActor
final class DictationControllerTests: XCTestCase {
    private var recorder: MockRecorder!
    private var transcriber: MockTranscriber!
    private var injector: MockInjector!
    private var overlay: MockOverlay!
    private var history: HistoryStore!
    private var settings: SettingsStore!
    private var currentTime: Date!

    private func makeController(
        transcriber customTranscriber: TranscriptionRunning? = nil
    ) -> DictationController {
        recorder = MockRecorder()
        transcriber = MockTranscriber()
        injector = MockInjector()
        overlay = MockOverlay()
        history = HistoryStore()
        let defaults = UserDefaults(suiteName: "PoodControllerTests")!
        defaults.removePersistentDomain(forName: "PoodControllerTests")
        settings = SettingsStore(defaults: defaults, keychain: InMemoryKeychain())
        currentTime = Date(timeIntervalSince1970: 1_000_000)
        let dictDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PoodControllerTests-\(UUID().uuidString)")
        return DictationController(
            recorder: recorder,
            transcriber: customTranscriber ?? transcriber,
            injector: injector,
            overlay: overlay,
            settings: settings,
            dictionary: DictionaryStore(fileURL: dictDir.appendingPathComponent("dictionary.txt")),
            history: history,
            now: { self.currentTime }
        )
    }

    private func advance(_ seconds: TimeInterval) {
        currentTime = currentTime.addingTimeInterval(seconds)
    }

    private func drain(_ controller: DictationController) async {
        await controller.activeTask?.value
        await Task.yield()
        await Task.yield()
    }

    func testPushToTalkHappyPath() async {
        let controller = makeController()
        controller.hotkeyDown()
        XCTAssertEqual(controller.state, .recording(toggleMode: false))
        XCTAssertEqual(overlay.shownStates, [.recording])
        XCTAssertEqual(recorder.startedMaxDuration, 120)

        advance(1.0) // กดค้างเกิน 0.5 วิ = push-to-talk
        controller.hotkeyUp()
        XCTAssertEqual(controller.state, .transcribing)
        await drain(controller)

        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(injector.insertedTexts, ["ข้อความ"])
        XCTAssertEqual(overlay.shownStates.last, .success)
        XCTAssertEqual(history.entries.count, 1)
        XCTAssertEqual(history.entries[0].text, "ข้อความ")
        XCTAssertEqual(history.entries[0].audioDuration, 5.0)
    }

    func testShortPressEntersToggleMode() async {
        let controller = makeController()
        controller.hotkeyDown()
        advance(0.2) // กดสั้น < 0.5 วิ
        controller.hotkeyUp()
        XCTAssertEqual(controller.state, .recording(toggleMode: true))
        XCTAssertTrue(recorder.isRecording)

        controller.hotkeyDown() // กดอีกทีเพื่อหยุดและส่ง
        XCTAssertEqual(controller.state, .transcribing)
        controller.hotkeyUp() // ปล่อยรอบสองต้องถูกเมิน
        await drain(controller)
        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(injector.insertedTexts, ["ข้อความ"])
    }

    func testCancelDuringRecordingDiscardsAudio() {
        let controller = makeController()
        controller.hotkeyDown()
        controller.cancel()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertTrue(recorder.discarded)
        XCTAssertTrue(overlay.hidden)
        XCTAssertTrue(injector.insertedTexts.isEmpty)
    }

    func testCancelDuringTranscribingIgnoresResult() async {
        let controller = makeController(transcriber: HangingTranscriber())
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        XCTAssertEqual(controller.state, .transcribing)

        controller.cancel()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertTrue(overlay.hidden)
        await drain(controller)
        XCTAssertFalse(overlay.shownStates.contains(.error))
        XCTAssertTrue(injector.insertedTexts.isEmpty)
    }

    func testSilenceShowsSilentStateNoHistory() async {
        let controller = makeController()
        transcriber.result = .silence
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(overlay.shownStates.last, .silent)
        XCTAssertTrue(injector.insertedTexts.isEmpty)
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testFailureShowsErrorNoHistory() async {
        let controller = makeController()
        transcriber.result = .failure
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(overlay.shownStates.last, .error)
        XCTAssertTrue(injector.insertedTexts.isEmpty)
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testSecureInputShowsCopiedState() async {
        let controller = makeController()
        injector.outcome = .copiedOnly
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(overlay.shownStates.last, .copied)
        XCTAssertEqual(history.entries.count, 1)
    }

    func testRetryShowsRetryingState() async {
        let controller = makeController()
        transcriber.callsRetry = true
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertTrue(overlay.shownStates.contains(.retrying))
        XCTAssertEqual(overlay.shownStates.last, .success)
    }

    func testMaxDurationAutoSends() async {
        let controller = makeController()
        controller.hotkeyDown()
        recorder.onMaxDurationReached?() // ครบเพดาน = เหมือนปล่อยปุ่ม
        XCTAssertEqual(controller.state, .transcribing)
        await drain(controller)
        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(injector.insertedTexts, ["ข้อความ"])
    }

    func testHotkeyIgnoredWhileTranscribing() async {
        let controller = makeController(transcriber: HangingTranscriber())
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        controller.hotkeyDown() // ต้องถูกเมิน ไม่เริ่มอัดใหม่
        XCTAssertEqual(controller.state, .transcribing)
        XCTAssertFalse(recorder.isRecording)
        controller.cancel()
        await drain(controller)
    }

    func testQuietRecordingSkipsTranscriptionAndShowsSilent() async {
        let controller = makeController()
        // ไม่มี buffer ไหนดังถึงเกณฑ์เสียงพูด → ห้ามยิง request เลย (กัน hallucination + ประหยัดเงิน)
        recorder.result = RecordingResult(wavData: Data([1, 2, 3]), duration: 3.0, voicedBuffers: 0)
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(overlay.shownStates.last, .silent)
        XCTAssertNil(transcriber.receivedPrompt, "ต้องไม่เรียก transcriber เลย")
        XCTAssertTrue(injector.insertedTexts.isEmpty)
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testBarelyVoicedRecordingStillTranscribes() async {
        let controller = makeController()
        recorder.result = RecordingResult(
            wavData: Data([1, 2, 3]), duration: 1.0,
            voicedBuffers: DictationController.minVoicedBuffers
        )
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(injector.insertedTexts, ["ข้อความ"])
    }

    func testPromptIncludesDictionaryWords() async {
        let controller = makeController()
        // dictionary ว่าง → prompt = systemPrompt เดิม
        controller.hotkeyDown()
        advance(1.0)
        controller.hotkeyUp()
        await drain(controller)
        XCTAssertEqual(transcriber.receivedPrompt, settings.systemPrompt)
        XCTAssertEqual(transcriber.receivedDuration, 5.0)
    }
}
