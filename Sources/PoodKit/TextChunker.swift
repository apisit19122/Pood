import Foundation

public enum TextChunker {
    /// แบ่ง text เป็นก้อน UTF-16 ≤ maxUTF16 units โดยไม่ตัดกลาง grapheme
    /// grapheme เดี่ยวที่ยาวเกิน limit จะได้ chunk ของตัวเอง (ยอมเกิน limit ดีกว่าตัดกลางอักขระ)
    public static func chunks(of text: String, maxUTF16: Int) -> [[UInt16]] {
        var result: [[UInt16]] = []
        var current: [UInt16] = []

        for character in text {
            let units = Array(String(character).utf16)
            if !current.isEmpty && current.count + units.count > maxUTF16 {
                result.append(current)
                current = []
            }
            current.append(contentsOf: units)
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
