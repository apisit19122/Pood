import Foundation

public enum HotkeyKey: String, CaseIterable {
    case fn
    case rightCommand
    case rightOption

    public var keyCode: Int64 {
        switch self {
        case .fn: return 63
        case .rightCommand: return 54
        case .rightOption: return 61
        }
    }

    public var displayName: String {
        switch self {
        case .fn: return "Fn (🌐)"
        case .rightCommand: return "⌘ ขวา"
        case .rightOption: return "⌥ ขวา"
        }
    }
}

public final class SettingsStore {
    public static let defaultModel = "google/gemini-2.5-flash-lite"
    public static let alternateModel = "openai/gpt-audio-mini"
    public static let defaultSystemPrompt = """
    You are a dictation transcription engine.
    - ผู้พูดพูดภาษาไทยปนอังกฤษ (code-switching) ถอดตามที่พูดจริงทุกคำ
    - คำที่พูดเป็นภาษาอังกฤษ ให้สะกดเป็นภาษาอังกฤษ ห้ามแปลเป็นไทย
    - ลบเฉพาะ filler words: เอ่อ, อ่า, อืม, แบบว่า, um, uh, like
    - เติมวรรคตอนและเว้นวรรคให้อ่านง่าย แต่ห้ามแก้คำ ห้ามสรุป ห้ามเพิ่มเนื้อหา
    - ถ้าเสียงเงียบหรือไม่มีคำพูด ให้ตอบข้อความว่าง
    - ตอบเฉพาะ transcript เท่านั้น ห้ามมีคำอธิบายหรือ markdown
    """

    private let defaults: UserDefaults
    private let keychain: KeychainStoring

    public init(defaults: UserDefaults = .standard, keychain: KeychainStoring = KeychainHelper()) {
        self.defaults = defaults
        self.keychain = keychain
    }

    public var apiKey: String? {
        get { keychain.read() }
        set {
            if let value = newValue, !value.isEmpty {
                keychain.save(value)
            } else {
                keychain.delete()
            }
        }
    }

    public var model: String {
        get { defaults.string(forKey: "model") ?? Self.defaultModel }
        set { defaults.set(newValue, forKey: "model") }
    }

    public var hotkey: HotkeyKey {
        get {
            let raw = defaults.string(forKey: "hotkey") ?? HotkeyKey.fn.rawValue
            return HotkeyKey(rawValue: raw) ?? .fn
        }
        set { defaults.set(newValue.rawValue, forKey: "hotkey") }
    }

    public var systemPrompt: String {
        get { defaults.string(forKey: "systemPrompt") ?? Self.defaultSystemPrompt }
        set { defaults.set(newValue, forKey: "systemPrompt") }
    }

    public var maxRecordingSeconds: Int {
        get {
            let stored = defaults.object(forKey: "maxRecordingSeconds") as? Int ?? 120
            return min(max(stored, 30), 300)
        }
        set { defaults.set(min(max(newValue, 30), 300), forKey: "maxRecordingSeconds") }
    }

    public var onboardingCompleted: Bool {
        get { defaults.bool(forKey: "onboardingCompleted") }
        set { defaults.set(newValue, forKey: "onboardingCompleted") }
    }
}
