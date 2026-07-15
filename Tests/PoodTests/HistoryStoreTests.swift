import XCTest
@testable import PoodKit

final class HistoryStoreTests: XCTestCase {
    private func makeEntry(_ text: String) -> HistoryEntry {
        HistoryEntry(
            id: UUID(), text: text, timestamp: Date(),
            audioDuration: 5.0, model: "google/gemini-2.5-flash-lite", latency: 4.2
        )
    }

    func testNewestFirst() {
        let store = HistoryStore()
        store.add(makeEntry("แรก"))
        store.add(makeEntry("สอง"))
        XCTAssertEqual(store.entries.map(\.text), ["สอง", "แรก"])
    }

    func testCapAtFiftyDropsOldest() {
        let store = HistoryStore()
        for i in 1...55 {
            store.add(makeEntry("รายการ \(i)"))
        }
        XCTAssertEqual(store.entries.count, 50)
        XCTAssertEqual(store.entries.first?.text, "รายการ 55")
        XCTAssertEqual(store.entries.last?.text, "รายการ 6")
    }
}
