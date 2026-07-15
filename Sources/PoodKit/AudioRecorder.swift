@preconcurrency import AVFoundation
import Foundation

public struct RecordingResult {
    public let wavData: Data
    public let duration: TimeInterval

    public init(wavData: Data, duration: TimeInterval) {
        self.wavData = wavData
        self.duration = duration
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
    private var pcmData = Data()
    private var startedAt: Date?
    private var maxDurationTimer: Timer?
    private var converter: AVAudioConverter?

    private static let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true
    )!

    public init() {}

    public var isRecording: Bool { startedAt != nil }

    public func start(maxDuration: TimeInterval) throws {
        guard !isRecording else { return }
        pcmData = Data()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: Self.targetFormat) else {
            throw RecorderError.converterUnavailable
        }
        self.converter = converter

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.process(buffer: buffer)
        }
        engine.prepare()
        try engine.start()
        startedAt = Date()

        maxDurationTimer = Timer.scheduledTimer(withTimeInterval: maxDuration, repeats: false) { _ in
            Task { @MainActor [weak self] in
                self?.onMaxDurationReached?()
            }
        }
    }

    public func stop() -> RecordingResult? {
        guard let startedAt else { return nil }
        tearDown()
        let duration = Date().timeIntervalSince(startedAt)
        self.startedAt = nil
        let wav = WavEncoder.wavData(pcm: pcmData, sampleRate: 16000, channels: 1, bitsPerSample: 16)
        pcmData = Data()
        return RecordingResult(wavData: wav, duration: duration)
    }

    public func discard() {
        guard isRecording else { return }
        tearDown()
        startedAt = nil
        pcmData = Data()
    }

    private func tearDown() {
        maxDurationTimer?.invalidate()
        maxDurationTimer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        converter = nil
    }

    private nonisolated func process(buffer: AVAudioPCMBuffer) {
        let level = Self.rmsLevel(of: buffer)
        Task { @MainActor [weak self] in
            guard let self, self.isRecording else { return }
            self.onLevel?(level)
            self.appendConverted(buffer: buffer)
        }
    }

    private func appendConverted(buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = Self.targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: capacity) else {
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
        pcmData.append(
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
