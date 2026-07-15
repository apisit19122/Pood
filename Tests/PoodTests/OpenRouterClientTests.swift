import XCTest
@testable import PoodKit

final class OpenRouterClientTests: XCTestCase {
    func testBodyStructure() throws {
        let data = OpenRouterRequestBuilder.body(
            model: "google/gemini-2.5-flash-lite",
            systemPrompt: "PROMPT",
            audioBase64: "QUJD"
        )
        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        XCTAssertEqual(json["model"] as? String, "google/gemini-2.5-flash-lite")
        let usage = try XCTUnwrap(json["usage"] as? [String: Any])
        XCTAssertEqual(usage["include"] as? Bool, true)

        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0]["role"] as? String, "system")
        XCTAssertEqual(messages[0]["content"] as? String, "PROMPT")
        XCTAssertEqual(messages[1]["role"] as? String, "user")

        let parts = try XCTUnwrap(messages[1]["content"] as? [[String: Any]])
        XCTAssertEqual(parts[0]["type"] as? String, "text")
        XCTAssertEqual(parts[0]["text"] as? String, "ถอดเสียงไฟล์นี้")
        XCTAssertEqual(parts[1]["type"] as? String, "input_audio")
        let audio = try XCTUnwrap(parts[1]["input_audio"] as? [String: Any])
        XCTAssertEqual(audio["data"] as? String, "QUJD")
        XCTAssertEqual(audio["format"] as? String, "wav")
    }

    func testParseSuccessWithUsage() throws {
        let json = """
        {"choices":[{"message":{"content":"  สวัสดี hello \\n"}}],
         "usage":{"prompt_tokens":120,"completion_tokens":8}}
        """
        let result = try OpenRouterRequestBuilder.parse(Data(json.utf8))
        XCTAssertEqual(result.text, "สวัสดี hello")
        XCTAssertEqual(result.usage, TranscriptionUsage(promptTokens: 120, completionTokens: 8))
    }

    func testParseMissingUsageGivesNil() throws {
        let json = #"{"choices":[{"message":{"content":"ok"}}]}"#
        let result = try OpenRouterRequestBuilder.parse(Data(json.utf8))
        XCTAssertNil(result.usage)
    }

    func testParseMissingChoicesThrows() {
        let json = #"{"error":{"message":"bad"}}"#
        XCTAssertThrowsError(try OpenRouterRequestBuilder.parse(Data(json.utf8))) { error in
            XCTAssertEqual(error as? OpenRouterError, .malformedResponse)
        }
    }
}
