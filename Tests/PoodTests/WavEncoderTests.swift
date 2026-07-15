import XCTest
@testable import PoodKit

final class WavEncoderTests: XCTestCase {
    func testHeaderFieldsFor16kMono16bit() {
        let pcm = Data(repeating: 0, count: 3200) // 0.1 วิ ที่ 16k/16bit mono
        let wav = WavEncoder.wavData(pcm: pcm, sampleRate: 16000, channels: 1, bitsPerSample: 16)

        XCTAssertEqual(wav.count, 44 + pcm.count)
        XCTAssertEqual(String(data: wav[0..<4], encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav[8..<12], encoding: .ascii), "WAVE")
        XCTAssertEqual(String(data: wav[12..<16], encoding: .ascii), "fmt ")
        XCTAssertEqual(String(data: wav[36..<40], encoding: .ascii), "data")

        func le32(_ offset: Int) -> UInt32 {
            wav.subdata(in: offset..<(offset + 4)).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        }
        func le16(_ offset: Int) -> UInt16 {
            wav.subdata(in: offset..<(offset + 2)).withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) }
        }
        XCTAssertEqual(le32(4), UInt32(36 + pcm.count))   // RIFF chunk size
        XCTAssertEqual(le16(20), 1)                        // PCM format
        XCTAssertEqual(le16(22), 1)                        // channels
        XCTAssertEqual(le32(24), 16000)                    // sample rate
        XCTAssertEqual(le32(28), 32000)                    // byte rate = 16000*1*2
        XCTAssertEqual(le16(32), 2)                        // block align
        XCTAssertEqual(le16(34), 16)                       // bits per sample
        XCTAssertEqual(le32(40), UInt32(pcm.count))        // data chunk size
    }
}
