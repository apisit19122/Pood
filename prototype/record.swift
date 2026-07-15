// PROTOTYPE — ตัวอัดเสียงจิ๋วสำหรับทดสอบถอดเสียง (ลบทิ้งได้)
// ใช้: swift prototype/record.swift <output.wav>
// อัดจากไมค์เป็น wav 16kHz mono 16-bit จนกว่าจะกด Enter

import AVFoundation
import Foundation

guard CommandLine.arguments.count >= 2 else {
    print("ใช้: swift record.swift <output.wav>")
    exit(1)
}
let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])

let semaphore = DispatchSemaphore(value: 0)
var granted = false
AVCaptureDevice.requestAccess(for: .audio) { ok in
    granted = ok
    semaphore.signal()
}
semaphore.wait()
guard granted else {
    print("ไม่ได้รับสิทธิ์ใช้ไมโครโฟน — ไปที่ System Settings > Privacy & Security > Microphone")
    exit(2)
}

let settings: [String: Any] = [
    AVFormatIDKey: kAudioFormatLinearPCM,
    AVSampleRateKey: 16000.0,
    AVNumberOfChannelsKey: 1,
    AVLinearPCMBitDepthKey: 16,
    AVLinearPCMIsFloatKey: false,
    AVLinearPCMIsBigEndianKey: false,
]

do {
    let recorder = try AVAudioRecorder(url: outputURL, settings: settings)
    recorder.prepareToRecord()
    guard recorder.record() else {
        print("เริ่มอัดไม่สำเร็จ")
        exit(3)
    }
    print("🎙️  กำลังอัด... พูดได้เลย แล้วกด Enter เพื่อหยุด")
    _ = readLine()
    let seconds = String(format: "%.1f", recorder.currentTime)
    recorder.stop()
    print("หยุดอัดแล้ว (~\(seconds) วินาที) → \(outputURL.path)")
} catch {
    print("อัดเสียงล้มเหลว: \(error.localizedDescription)")
    exit(3)
}
