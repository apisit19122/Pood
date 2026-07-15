// eventtap_spike.swift — spike สำหรับ ticket 007
// ยืนยันว่า CGEventTap แบบ .defaultTap (active) ใช้สิทธิ์ Accessibility อย่างเดียว
// โดยไม่ต้องขอ Input Monitoring
//
// ข้อห้ามตาม ticket: ห้ามเรียก CGRequestListenEventAccess / IOHIDRequestAccess
// (เรียกได้เฉพาะฟังก์ชัน preflight ที่เช็คสถานะโดยไม่ trigger prompt)
//
// วิธีใช้:
//   swiftc -O eventtap_spike.swift -o eventtap_spike
//   ./eventtap_spike [--suppress-fn] [--seconds N]
//
//   --suppress-fn : กลืน (suppress) event ของปุ่ม Fn เพื่อทดสอบว่า active tap
//                   บล็อก event ไม่ให้ไปถึงแอปอื่นได้จริง
//   --seconds N   : ออกอัตโนมัติหลัง N วินาที (default: รันจนกด Ctrl+C)

import AppKit
import ApplicationServices

let keyNames: [Int64: String] = [
    63: "Fn",
    54: "Right ⌘",
    61: "Right ⌥",
]

let suppressFn = CommandLine.arguments.contains("--suppress-fn")
var runSeconds: Double? = nil
if let idx = CommandLine.arguments.firstIndex(of: "--seconds"),
   idx + 1 < CommandLine.arguments.count {
    runSeconds = Double(CommandLine.arguments[idx + 1])
}

// --- 1. รายงานสถานะสิทธิ์ (เช็คอย่างเดียว ไม่ prompt) ---
let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
print("macOS: \(osVersion)")
print("Accessibility (AXIsProcessTrusted): \(AXIsProcessTrusted())")
print("Input Monitoring (CGPreflightListenEventAccess): \(CGPreflightListenEventAccess())")
print("โหมด suppress Fn: \(suppressFn)")

// --- 2. สร้าง event tap แบบ .defaultTap (active) ---
var tapRef: CFMachPort?

let mask: CGEventMask =
    (1 << CGEventType.flagsChanged.rawValue) |
    (1 << CGEventType.keyDown.rawValue) |
    (1 << CGEventType.keyUp.rawValue)

let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        print("[tap] ถูก disable โดยระบบ (type=\(type.rawValue)) — สั่ง enable ใหม่")
        if let tap = tapRef {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags

    if type == .flagsChanged {
        let name = keyNames[keyCode] ?? "keyCode \(keyCode)"
        let fnDown = flags.contains(.maskSecondaryFn)
        let cmdDown = flags.contains(.maskCommand)
        let optDown = flags.contains(.maskAlternate)
        print("[flagsChanged] \(name) (keyCode=\(keyCode)) " +
              "fn=\(fnDown) cmd=\(cmdDown) opt=\(optDown)")
        if suppressFn && keyCode == 63 {
            print("  → suppress event ของ Fn (ไม่ส่งต่อให้ระบบ)")
            return nil
        }
    } else {
        let typeName = type == .keyDown ? "keyDown" : "keyUp"
        print("[\(typeName)] keyCode=\(keyCode)")
    }
    return Unmanaged.passUnretained(event)
}

tapRef = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .defaultTap, // active tap — จุดที่ต้องการยืนยันเรื่องสิทธิ์
    eventsOfInterest: mask,
    callback: callback,
    userInfo: nil
)

guard let tap = tapRef else {
    print("ผลลัพธ์: CGEvent.tapCreate คืน nil — สร้าง active tap ไม่ได้")
    print("ให้เช็คว่าระบบพาไปขอสิทธิ์ที่ pane ไหนใน System Settings > Privacy & Security")
    print("(ความคาดหวังตาม ticket: ต้องเป็น Accessibility ไม่ใช่ Input Monitoring)")
    exit(1)
}

print("ผลลัพธ์: สร้าง active event tap (.defaultTap) สำเร็จ")

let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

if let seconds = runSeconds {
    print("รอ event \(seconds) วินาที — ลองกด Fn / Right ⌘ / Right ⌥ ได้เลย")
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
        print("ครบเวลา — จบการทดสอบ")
        exit(0)
    }
} else {
    print("กด Fn / Right ⌘ / Right ⌥ เพื่อดู event — กด Ctrl+C เพื่อออก")
}

CFRunLoopRun()
