import XCTest
@testable import PoodKit

final class OverlayStateTests: XCTestCase {
    func testAutoHideDurations() {
        XCTAssertNil(OverlayState.recording.autoHideAfter)
        XCTAssertNil(OverlayState.transcribing.autoHideAfter)
        XCTAssertNil(OverlayState.retrying.autoHideAfter)
        XCTAssertEqual(OverlayState.success.autoHideAfter, 1.0)
        XCTAssertEqual(OverlayState.error.autoHideAfter, 3.0)
        XCTAssertEqual(OverlayState.copied.autoHideAfter, 5.0)
        XCTAssertEqual(OverlayState.silent.autoHideAfter, 2.0)
    }

    func testMessages() {
        XCTAssertEqual(OverlayState.retrying.message, "กำลังลองใหม่…")
        XCTAssertEqual(OverlayState.error.message, "ถอดเสียงไม่สำเร็จ")
        XCTAssertEqual(OverlayState.copied.message, "คัดลอกไว้แล้ว — กด ⌘V เพื่อวาง")
        XCTAssertEqual(OverlayState.silent.message, "ไม่ได้ยินเสียงพูด")
        XCTAssertNil(OverlayState.recording.message)
        XCTAssertNil(OverlayState.success.message)
    }
}
