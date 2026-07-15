import XCTest
@testable import PoodKit

final class DictionaryStoreTests: XCTestCase {
    private var fileURL: URL!
    private var store: DictionaryStore!

    override func setUp() {
        super.setUp()
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PoodTests-\(UUID().uuidString)")
        fileURL = dir.appendingPathComponent("dictionary.txt")
        store = DictionaryStore(fileURL: fileURL)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
        super.tearDown()
    }

    func testMissingFileReturnsEmpty() {
        XCTAssertEqual(store.loadWords(), [])
    }

    func testSkipsCommentsAndBlankLines() throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let content = "# คำศัพท์เฉพาะ\nCGEventTap\n\n  SwiftUI  \n# comment\nถอดเสียง\n"
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(store.loadWords(), ["CGEventTap", "SwiftUI", "ถอดเสียง"])
    }

    func testSaveCreatesDirectoryAndRoundTrips() {
        store.save(words: ["OpenRouter", "แคปซูล"])
        XCTAssertEqual(store.loadWords(), ["OpenRouter", "แคปซูล"])
    }

    func testLoadRereadsFileEveryCall() throws {
        store.save(words: ["a"])
        XCTAssertEqual(store.loadWords(), ["a"])
        try "b\n".write(to: fileURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(store.loadWords(), ["b"])
    }
}
