import XCTest
@testable import PoodKit

final class PromptBuilderTests: XCTestCase {
    func testEmptyDictionaryReturnsBasePromptUnchanged() {
        let result = PromptBuilder.build(basePrompt: "BASE", dictionaryWords: [])
        XCTAssertEqual(result, "BASE")
    }

    func testInjectsDictionaryWords() {
        let result = PromptBuilder.build(
            basePrompt: "BASE",
            dictionaryWords: ["CGEventTap", "OpenRouter"]
        )
        XCTAssertEqual(
            result,
            "BASE\n\nคำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: CGEventTap, OpenRouter"
        )
    }
}
