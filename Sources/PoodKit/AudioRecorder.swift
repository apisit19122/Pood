@preconcurrency import AVFoundation
import Foundation

public struct RecordingResult {
    public let wavData: Data
    public let duration: TimeInterval
    /// จำนวน audio buffer ที่ระดับเสียงถึงเกณฑ์เสียงพูด — ใช้กรอง "เงียบจริง" ฝั่ง client
    public let voicedBuffers: Int

    public init(wavData: Data, duration: TimeInterval, voicedBuffers: Int) {
        self.wavData = wavData
        self.duration = duration
        self.voicedBuffers = voicedBuffers
    }
}

@MainActor
public final class AudioRecorder {
    public enum RecorderError: Error {
        case converterUnavailable
    }

    public var onLevel: ((Float) -> Void)?
    public var onMaxDurationReached: (() -> Void)?

    private let engine = AVAudioEngine()
    private var startedAt: Date?
    private var maxDurationTimer: Timer?

    // การแปลง/เก็บ PCM ทำ synchronous บน audio thread ภายใน callback เท่านั้น
    // (buffer ของ AVAudioEngine ถูก reuse หลัง callback return — ห้ามจับข้าม async)
    private let captureLock = NSLock()
    private nonisolated(unsafe) var capturedPCM = Data()
    private nonisolated(unsafe) var activeConverter: AVAudioConverter?
    private nonisolated(unsafe) var voicedBufferCount = 0

    /// ระดับ RMS (หลัง scale) ที่นับว่า buffer นั้น "มีเสียงพูด"
    public static let voicedLevelThreshold: Float = 0.1

    private nonisolated static let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true
    )!

    public init() {}

    public var isRecording: Bool { startedAt != nil }

    public func start(maxDuration: TimeInterval) throws {
        guard !isRecording else { return }

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: Self.targetFormat) else {
            throw RecorderError.converterUnavailable
        }
        captureLock.lock()
        capturedPCM = Data()
        activeConverter = converter
        voicedBufferCount = 0
        captureLock.unlock()

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.capture(buffer: buffer)
        }
        engine.prepare()
        try engine.start()
        startedAt = Date()

        maxDurationTimer = Timer.scheduledTimer(withTimeInterval: maxDuration, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.onMaxDurationReached?()
            }
        }
    }

    public func stop() -> RecordingResult? {
        guard let startedAt else { return nil }
        tearDown()
        let duration = Date().timeIntervalSince(startedAt)
        self.startedAt = nil

        captureLock.lock()
        let pcm = capturedPCM
        let voiced = voicedBufferCount
        capturedPCM = Data()
        captureLock.unlock()

        let wav = WavEncoder.wavData(pcm: pcm, sampleRate: 16000, channels: 1, bitsPerSample: 16)
        print("หยุดอัด: ได้ PCM \(pcm.count) bytes (~\(String(format: "%.1f", Double(pcm.count) / 32000)) วิ), จับเวลาไว้ \(String(format: "%.1f", duration)) วิ, buffer ที่มีเสียงพูด \(voiced)")
        return RecordingResult(wavData: wav, duration: duration, voicedBuffers: voiced)
    }

    public func discard() {
        guard isRecording else { return }
        tearDown()
        startedAt = nil
        captureLock.lock()
        capturedPCM = Data()
        captureLock.unlock()
    }

    private func tearDown() {
        maxDurationTimer?.invalidate()
        maxDurationTimer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        captureLock.lock()
        activeConverter = nil // callback ที่มาช้าหลัง stop จะข้ามการ append เอง
        captureLock.unlock()
    }

    private nonisolated func capture(buffer: AVAudioPCMBuffer) {
        let level = Self.rmsLevel(of: buffer)

        captureLock.lock()
        if let converter = activeConverter {
            Self.appendConverted(buffer: buffer, converter: converter, into: &capturedPCM)
            if level >= Self.voicedLevelThreshold {
                voicedBufferCount += 1
            }
        }
        captureLock.unlock()

        Task { @MainActor [weak self] in
            guard let self, self.isRecording else { return }
            self.onLevel?(level)
        }
    }

    private nonisolated static func appendConverted(
        buffer: AVAudioPCMBuffer,
        converter: AVAudioConverter,
        into pcm: inout Data
    ) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return
        }
        var fed = false
        converter.convert(to: out, error: nil) { _, outStatus in
            if fed {
                outStatus.pointee = .noDataNow
                return nil
            }
            fed = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard let channel = out.int16ChannelData, out.frameLength > 0 else { return }
        pcm.append(
            Data(bytes: channel[0], count: Int(out.frameLength) * MemoryLayout<Int16>.size)
        )
    }

    private nonisolated static func rmsLevel(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for i in 0..<count {
            let sample = samples[0][i]
            sum += sample * sample
        }
        return min(1, sqrt(sum / Float(count)) * 5)
    }
}
