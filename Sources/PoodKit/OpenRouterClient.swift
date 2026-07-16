import Foundation

public struct TranscriptionUsage: Equatable {
    public let promptTokens: Int
    public let completionTokens: Int

    public init(promptTokens: Int, completionTokens: Int) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
    }
}

public struct TranscriptionResponse: Equatable {
    public let text: String
    public let usage: TranscriptionUsage?

    public init(text: String, usage: TranscriptionUsage?) {
        self.text = text
        self.usage = usage
    }
}

public enum OpenRouterError: Error, Equatable {
    case missingAPIKey
    case httpError(Int)
    case malformedResponse
    case network(String)
}

public enum OpenRouterRequestBuilder {
    public static func body(model: String, systemPrompt: String, audioBase64: String) -> Data {
        let payload: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": "ถอดเสียงไฟล์นี้"],
                        [
                            "type": "input_audio",
                            "input_audio": ["data": audioBase64, "format": "wav"],
                        ],
                    ],
                ],
            ],
            "usage": ["include": true],
        ]
        return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }

    public static func parse(_ data: Data) throws -> TranscriptionResponse {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String
        else {
            throw OpenRouterError.malformedResponse
        }
        let usage = parseUsage(json["usage"])
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return TranscriptionResponse(text: text, usage: usage)
    }

    private static func parseUsage(_ raw: Any?) -> TranscriptionUsage? {
        guard
            let usage = raw as? [String: Any],
            let prompt = usage["prompt_tokens"] as? Int,
            let completion = usage["completion_tokens"] as? Int
        else {
            return nil
        }
        return TranscriptionUsage(promptTokens: prompt, completionTokens: completion)
    }
}

public final class OpenRouterClient {
    public static let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!
    public static let keyEndpoint = URL(string: "https://openrouter.ai/api/v1/key")!

    private let settings: SettingsStore
    private let session: URLSession

    public init(settings: SettingsStore, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.settings = settings
        self.session = session
    }

    public func transcribe(audioBase64: String, systemPrompt: String) async throws -> TranscriptionResponse {
        guard let apiKey = settings.apiKey, !apiKey.isEmpty else {
            throw OpenRouterError.missingAPIKey
        }
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = OpenRouterRequestBuilder.body(
            model: settings.model,
            systemPrompt: systemPrompt,
            audioBase64: audioBase64
        )

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw OpenRouterError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw OpenRouterError.httpError(http.statusCode)
        }
        return try OpenRouterRequestBuilder.parse(data)
    }

    /// ยิง GET /api/v1/key เพื่อทดสอบว่า key ใช้งานได้ (ปุ่ม "ทดสอบ key" ใน Settings/Onboarding)
    public func validateKey(_ key: String) async -> Bool {
        var request = URLRequest(url: Self.keyEndpoint)
        request.timeoutInterval = 15
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        guard let (_, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            print("ทดสอบ key: ต่อ OpenRouter ไม่ได้ (network error)")
            return false
        }
        print("ทดสอบ key: HTTP \(http.statusCode)")
        return (200...299).contains(http.statusCode)
    }
}
