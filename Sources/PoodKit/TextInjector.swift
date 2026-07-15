import AppKit
import Carbon.HIToolbox
import CoreGraphics

public enum InjectionOutcome {
    case inserted
    case copiedOnly
}

@MainActor
public final class TextInjector {
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let pasteDelay: TimeInterval = 0.15
    private static let restoreDelay: TimeInterval = 0.3

    public init() {}

    public func insert(_ text: String) -> InjectionOutcome {
        if IsSecureEventInputEnabled() {
            copyPlain(text)
            return .copiedOnly
        }
        if !pasteViaClipboard(text) {
            // clipboard ใช้ไม่ได้ → fallback พิมพ์ตรงด้วย unicode events (SPEC ข้อ 7.3)
            typeUnicode(text)
        }
        return .inserted
    }

    // MARK: - Secure Input path

    private func copyPlain(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    // MARK: - Clipboard + Cmd+V path

    /// คืน false เมื่อเขียน clipboard ไม่สำเร็จ (caller จะ fallback ไป typeUnicode)
    private func pasteViaClipboard(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        let saved = snapshot(of: pasteboard)

        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            return false
        }
        pasteboard.setString("", forType: Self.transientType)
        let ourChangeCount = pasteboard.changeCount

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pasteDelay) {
            Self.postCmdV()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.restoreDelay) {
                guard pasteboard.changeCount == ourChangeCount else { return }
                Self.restore(saved, to: pasteboard)
            }
        }
        return true
    }

    private func snapshot(of pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var copy: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                copy[type] = item.data(forType: type)
            }
            return copy
        }
    }

    private static func restore(
        _ saved: [[NSPasteboard.PasteboardType: Data]],
        to pasteboard: NSPasteboard
    ) {
        pasteboard.clearContents()
        let items = saved.map { entry in
            let item = NSPasteboardItem()
            for (type, data) in entry {
                item.setData(data, forType: type)
            }
            return item
        }
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
    }

    private static func postCmdV() {
        let vKey = CGKeyCode(kVK_ANSI_V)
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: vKey, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: vKey, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    // MARK: - Unicode typing fallback

    public func typeUnicode(_ text: String) {
        for chunk in TextChunker.chunks(of: text, maxUTF16: 20) {
            var units = chunk
            guard
                let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
            else { continue }
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
            up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            usleep(1000)
        }
    }
}
