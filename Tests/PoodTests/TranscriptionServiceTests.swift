import XCTest
@testable import PoodKit

final class MockClient: TranscribingClient {
    var results: [Result<TranscriptionResponse, Error>] = []
    private(set) var callCount = 0

    func transcribe(audioBase64: String, systemPrompt: String) async throws -> TranscriptionResponse {
        let result = results[min(callCount, results.count - 1)]
        callCount += 1
        return try result.get()
    }
}

final class TranscriptionServiceTests: XCTestCase {
    private let okUsage = TranscriptionUsage(promptTokens: 100, completionTokens: 10)

    private func ok(_ text: String) -> TranscriptionResponse {
        TranscriptionResponse(text: text, usage: okUsage)
    }

    // --- classify (SPEC ข้อ 6.3) ---

    func testClassifySuccess() {
        let outcome = TranscriptionService.classify(ok("สวัสดี"), recordedDuration: 5)
        XCTAssertEqual(outcome, .success("สวัสดี"))
    }

    func testClassifyZeroUsageIsSilentFailure() {
        let response = TranscriptionResponse(
            text: "Hello I",
            usage: TranscriptionUsage(promptTokens: 0, completionTokens: 0)
        )
        XCTAssertEqual(TranscriptionService.classify(response, recordedDuration: 10), .silentFailure)
    }

    func testClassifyMissingUsageIsSilentFailure() {
        let response = TranscriptionResponse(text: "ok", usage: nil)
        XCTAssertEqual(TranscriptionService.classify(response, recordedDuration: 10), .silentFailure)
    }

    func testClassifyEmptyTextLongClipIsSilentFailure() {
        XCTAssertEqual(TranscriptionService.classify(ok(""), recordedDuration: 5), .silentFailure)
    }

    func testClassifyEmptyTextShortClipIsTrueSilence() {
        XCTAssertEqual(TranscriptionService.classify(ok(""), recordedDuration: 1.5), .trueSilence)
    }

    // --- retry policy (SPEC ข้อ 6) ---

    func testSuccessFirstAttemptNoRetry() async {
        let client = MockClient()
        client.results = [.success(ok("ผลลัพธ์"))]
        var retried = false
        let result = await TranscriptionService(client: client)
            .transcribe(audioBase64: "x", systemPrompt: "p", recordedDuration: 5) { retried = true }
        XCTAssertEqual(result, .success("ผลลัพธ์"))
        XCTAssertEqual(client.callCount, 1)
        XCTAssertFalse(retried)
    }

    func testHttpErrorThenSuccessRetriesOnce() async {
        let client = MockClient()
        client.results = [.failure(OpenRouterError.httpError(500)), .success(ok("รอบสอง"))]
        var retried = false
        let result = await TranscriptionService(client: client)
            .transcribe(audioBase64: "x", systemPrompt: "p", recordedDuration: 5) { retried = true }
        XCTAssertEqual(result, .success("รอบสอง"))
        XCTAssertEqual(client.callCount, 2)
        XCTAssertTrue(retried)
    }

    func testSilentFailureAlsoRetries() async {
        let client = MockClient()
        client.results = [
            .success(TranscriptionResponse(text: "", usage: okUsage)),
            .success(ok("รอบสอง")),
        ]
        let result = await TranscriptionService(client: client)
            .transcribe(audioBase64: "x", systemPrompt: "p", recordedDuration: 5) {}
        XCTAssertEqual(result, .success("รอบสอง"))
        XCTAssertEqual(client.callCount, 2)
    }

    func testTwoFailuresGiveFailure() async {
        let client = MockClient()
        client.results = [.failure(OpenRouterError.httpError(500))]
        let result = await TranscriptionService(client: client)
            .transcribe(audioBase64: "x", systemPrompt: "p", recordedDuration: 5) {}
        XCTAssertEqual(result, .failure)
        XCTAssertEqual(client.callCount, 2)
    }

    func testTrueSilenceDoesNotRetry() async {
        let client = MockClient()
        client.results = [.success(TranscriptionResponse(text: "", usage: okUsage))]
        let result = await TranscriptionService(client: client)
            .transcribe(audioBase64: "x", systemPrompt: "p", recordedDuration: 1.0) {}
        XCTAssertEqual(result, .silence)
        XCTAssertEqual(client.callCount, 1)
    }
}
