import XCTest
@testable import PoodKit

final class TextChunkerTests: XCTestCase {
    func testAsciiSplitsAtLimit() {
        let chunks = TextChunker.chunks(of: String(repeating: "a", count: 45), maxUTF16: 20)
        XCTAssertEqual(chunks.map(\.count), [20, 20, 5])
    }

    func testEmptyTextGivesNoChunks() {
        XCTAssertEqual(TextChunker.chunks(of: "", maxUTF16: 20).count, 0)
    }

    func testThaiCombiningMarksStayTogether() {
        let text = String(repeating: "น้ำ", count: 10) // grapheme ละ 2-3 UTF-16 units
        let chunks = TextChunker.chunks(of: text, maxUTF16: 20)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, 20)
        }
        let rejoined = chunks.flatMap { $0 }
        XCTAssertEqual(rejoined, Array(text.utf16))
    }

    func testSurrogatePairNotSplit() {
        let text = String(repeating: "😀", count: 15) // ตัวละ 2 units
        let chunks = TextChunker.chunks(of: text, maxUTF16: 20)
        XCTAssertEqual(chunks.map(\.count), [20, 10])
        for chunk in chunks {
            XCTAssertEqual(chunk.count % 2, 0, "ห้ามตัดกลาง surrogate pair")
        }
    }

    func testOversizedSingleGraphemeGetsOwnChunk() {
        let family = "👩‍👩‍👧‍👦" // grapheme เดียว 11 UTF-16 units
        let text = family + family + family
        let chunks = TextChunker.chunks(of: text, maxUTF16: 20)
        XCTAssertEqual(chunks.flatMap { $0 }, Array(text.utf16))
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, 22)
        }
    }
}
