import AppKit
import CoreGraphics

@MainActor
public final class HotkeyManager {
    public var onHotkeyDown: (() -> Void)?
    public var onHotkeyUp: (() -> Void)?
    public var onEscape: (() -> Void)?
    public var shouldCaptureEscape: () -> Bool = { false }

    private static let escapeKeyCode: Int64 = 53

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hotkey: HotkeyKey
    private var hotkeyIsDown = false

    public init(hotkey: HotkeyKey) {
        self.hotkey = hotkey
    }

    /// คืน false เมื่อสร้าง tap ไม่ได้ (ยังไม่มีสิทธิ์ Accessibility — ระบบจะพาไป pane เอง)
    @discardableResult
    public func start() -> Bool {
        stop()
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
            return MainActor.assumeIsolated {
                manager.handle(type: type, event: event)
            }
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            print("สร้าง event tap ไม่ได้ — ต้องเปิดสิทธิ์ Accessibility ก่อน")
            return false
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        hotkeyIsDown = false
    }

    public func updateHotkey(_ key: HotkeyKey) {
        hotkey = key
        hotkeyIsDown = false
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // tap ถูกระบบปิดได้ — ต้อง re-enable และ reset สถานะปุ่ม (key-up อาจหายไปแล้ว)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            hotkeyIsDown = false
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if type == .flagsChanged && keyCode == hotkey.keyCode {
            return handleHotkeyFlagsChanged(event: event)
        }
        if type == .keyDown && keyCode == Self.escapeKeyCode && shouldCaptureEscape() {
            onEscape?()
            return nil // กลืน Esc เฉพาะตอนแอปกำลังทำงาน
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleHotkeyFlagsChanged(event: CGEvent) -> Unmanaged<CGEvent>? {
        let isDown = event.flags.contains(hotkey.eventFlag)
        if isDown != hotkeyIsDown {
            hotkeyIsDown = isDown
            if isDown {
                onHotkeyDown?()
            } else {
                onHotkeyUp?()
            }
        }
        // กลืนเฉพาะ Fn — กันระบบเด้ง emoji picker/เปลี่ยนภาษา (spike ยืนยันว่ากลืนได้)
        if hotkey == .fn {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }
}

extension HotkeyKey {
    var eventFlag: CGEventFlags {
        switch self {
        case .fn: return .maskSecondaryFn
        case .rightCommand: return .maskCommand
        case .rightOption: return .maskAlternate
        }
    }
}
