import Foundation

@MainActor
public protocol Recording: AnyObject {
    var onLevel: ((Float) -> Void)? { get set }
    var onMaxDurationReached: (() -> Void)? { get set }
    var isRecording: Bool { get }
    func start(maxDuration: TimeInterval) throws
    func stop() -> RecordingResult?
    func discard()
}

extension AudioRecorder: Recording {}

public protocol TranscriptionRunning: Sendable {
    func transcribe(
        audioBase64: String,
        systemPrompt: String,
        recordedDuration: TimeInterval,
        onRetry: @escaping () -> Void
    ) async -> TranscriptionResult
}

extension TranscriptionService: TranscriptionRunning {}

@MainActor
public protocol TextInserting: AnyObject {
    func insert(_ text: String) -> InjectionOutcome
}

extension TextInjector: TextInserting {}

@MainActor
public final class DictationController {
    public enum State: Equatable {
        case idle
        case recording(toggleMode: Bool)
        case transcribing
    }

    public static let toggleThreshold: TimeInterval = 0.5

    /// ต้องมี buffer ที่มีเสียงพูดอย่างน้อยเท่านี้ (~0.25 วิ) ถึงจะส่งถอด —
    /// กันโมเดล hallucinate ข้อความจากคลิปเงียบ และไม่เสียเงินยิง request ฟรี
    public static let minVoicedBuffers = 3

    public private(set) var state: State = .idle
    var activeTask: Task<Void, Never>?

    public var isActive: Bool { state != .idle }

    private let recorder: Recording
    private let transcriber: TranscriptionRunning
    private let injector: TextInserting
    private let overlay: OverlayPresenting
    private let settings: SettingsStore
    private let dictionary: DictionaryStore
    private let history: HistoryStore
    private let now: () -> Date

    private var pressStartedAt: Date?
    private var ignoreNextRelease = false

    public init(
        recorder: Recording,
        transcriber: TranscriptionRunning,
        injector: TextInserting,
        overlay: OverlayPresenting,
        settings: SettingsStore,
        dictionary: DictionaryStore,
        history: HistoryStore,
        now: @escaping () -> Date = Date.init
    ) {
        self.recorder = recorder
        self.transcriber = transcriber
        self.injector = injector
        self.overlay = overlay
        self.settings = settings
        self.dictionary = dictionary
        self.history = history
        self.now = now

        recorder.onLevel = { [weak overlay] level in
            overlay?.updateLevel(level)
        }
        recorder.onMaxDurationReached = { [weak self] in
            self?.finishRecordingAndSend()
        }
        overlay.onCancel = { [weak self] in
            self?.cancel()
        }
    }

    public func hotkeyDown() {
        switch state {
        case .idle:
            beginRecording()
        case .recording(toggleMode: true):
            ignoreNextRelease = true
            finishRecordingAndSend()
        case .recording(toggleMode: false), .transcribing:
            break
        }
    }

    public func hotkeyUp() {
        if ignoreNextRelease {
            ignoreNextRelease = false
            return
        }
        guard case .recording(toggleMode: false) = state, let pressStartedAt else { return }
        let held = now().timeIntervalSince(pressStartedAt)
        if held < Self.toggleThreshold {
            state = .recording(toggleMode: true) // กดสั้น = toggle — กดอีกทีเพื่อหยุดและส่ง
        } else {
            finishRecordingAndSend()
        }
    }

    public func cancel() {
        activeTask?.cancel()
        activeTask = nil
        recorder.discard()
        overlay.hide()
        pressStartedAt = nil
        ignoreNextRelease = false
        state = .idle
    }

    private func beginRecording() {
        do {
            try recorder.start(maxDuration: TimeInterval(settings.maxRecordingSeconds))
        } catch {
            print("เริ่มอัดเสียงไม่ได้: \(error.localizedDescription)")
            overlay.show(.error)
            return
        }
        pressStartedAt = now()
        state = .recording(toggleMode: false)
        overlay.show(.recording)
    }

    private func finishRecordingAndSend() {
        guard case .recording = state else { return }
        guard let recording = recorder.stop() else {
            state = .idle
            overlay.hide()
            return
        }
        pressStartedAt = nil

        // เงียบจริงตั้งแต่ฝั่ง client — ไม่ส่ง request (โมเดลชอบ hallucinate จากคลิปเงียบ)
        if recording.voicedBuffers < Self.minVoicedBuffers {
            state = .idle
            overlay.show(.silent)
            return
        }

        state = .transcribing
        overlay.show(.transcribing)

        // โหลด dictionary ใหม่ทุกครั้งก่อนส่ง (SPEC ข้อ 11)
        let prompt = PromptBuilder.build(
            basePrompt: settings.systemPrompt,
            dictionaryWords: dictionary.loadWords()
        )
        let audioBase64 = recording.wavData.base64EncodedString()
        let duration = recording.duration
        let model = settings.model
        let requestStartedAt = now()

        activeTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.transcriber.transcribe(
                audioBase64: audioBase64,
                systemPrompt: prompt,
                recordedDuration: duration,
                onRetry: { [weak self] in
                    Task { @MainActor in
                        self?.overlay.show(.retrying)
                    }
                }
            )
            guard !Task.isCancelled else { return }
            self.handleOutcome(outcome, duration: duration, model: model, startedAt: requestStartedAt)
        }
    }

    private func handleOutcome(
        _ outcome: TranscriptionResult,
        duration: TimeInterval,
        model: String,
        startedAt: Date
    ) {
        activeTask = nil
        state = .idle
        switch outcome {
        case .success(let text):
            let injection = injector.insert(text)
            let display: OverlayState = injection == .inserted ? .success : .copied
            overlay.show(display)
            history.add(HistoryEntry(
                id: UUID(),
                text: text,
                timestamp: now(),
                audioDuration: duration,
                model: model,
                latency: now().timeIntervalSince(startedAt)
            ))
        case .silence:
            overlay.show(.silent)
        case .failure:
            overlay.show(.error)
        }
    }
}
