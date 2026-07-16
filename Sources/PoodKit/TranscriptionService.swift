import Foundation

public protocol TranscribingClient {
    func transcribe(audioBase64: String, systemPrompt: String) async throws -> TranscriptionResponse
}

extension OpenRouterClient: TranscribingClient {}

public enum TranscriptionResult: Equatable {
    case success(String)
    case silence
    case failure
}

// @unchecked: state ภายในมีแค่ let client — ปลอดภัยต่อการเรียกข้าม task
public final class TranscriptionService: @unchecked Sendable {
    public enum AttemptOutcome: Equatable {
        case success(String)
        case trueSilence
        case silentFailure
    }

    /// คลิปสั้นกว่านี้ที่ได้ผลว่าง = เงียบจริง ไม่นับ fail (SPEC ข้อ 6.3)
    public static let trueSilenceMaxDuration: TimeInterval = 2.0

    private let client: TranscribingClient

    public init(client: TranscribingClient) {
        self.client = client
    }

    public static func classify(
        _ response: TranscriptionResponse,
        recordedDuration: TimeInterval
    ) -> AttemptOutcome {
        guard let usage = response.usage,
              usage.promptTokens > 0 || usage.completionTokens > 0 else {
            return .silentFailure
        }
        if response.text.isEmpty {
            if recordedDuration <= trueSilenceMaxDuration {
                return .trueSilence
            }
            return .silentFailure
        }
        return .success(response.text)
    }

    public func transcribe(
        audioBase64: String,
        systemPrompt: String,
        recordedDuration: TimeInterval,
        onRetry: @escaping () -> Void
    ) async -> TranscriptionResult {
        let first = await attempt(
            audioBase64: audioBase64, systemPrompt: systemPrompt,
            recordedDuration: recordedDuration
        )
        switch first {
        case .success(let text): return .success(text)
        case .trueSilence: return .silence
        case .silentFailure: break
        }

        if Task.isCancelled { return .failure }
        onRetry()

        let second = await attempt(
            audioBase64: audioBase64, systemPrompt: systemPrompt,
            recordedDuration: recordedDuration
        )
        switch second {
        case .success(let text): return .success(text)
        case .trueSilence: return .silence
        case .silentFailure: return .failure
        }
    }

    private func attempt(
        audioBase64: String,
        systemPrompt: String,
        recordedDuration: TimeInterval
    ) async -> AttemptOutcome {
        do {
            let response = try await client.transcribe(
                audioBase64: audioBase64, systemPrompt: systemPrompt
            )
            let outcome = Self.classify(response, recordedDuration: recordedDuration)
            print("ผลถอดเสียง: outcome=\(outcome), text=\(response.text.count) ตัวอักษร, usage=\(String(describing: response.usage)), อัดไป \(String(format: "%.1f", recordedDuration)) วิ")
            return outcome
        } catch {
            print("ถอดเสียงล้มเหลวใน attempt นี้: \(error)")
            return .silentFailure
        }
    }
}
