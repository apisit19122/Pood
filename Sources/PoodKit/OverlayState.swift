import Foundation

public enum OverlayState: Equatable {
    case recording
    case transcribing
    case retrying
    case success
    case error
    case copied
    case silent

    public var autoHideAfter: TimeInterval? {
        switch self {
        case .recording, .transcribing, .retrying: return nil
        case .success: return 1.0
        case .error: return 3.0
        case .copied: return 5.0
        case .silent: return 2.0
        }
    }

    public var message: String? {
        switch self {
        case .retrying: return "กำลังลองใหม่…"
        case .error: return "ถอดเสียงไม่สำเร็จ"
        case .copied: return "คัดลอกไว้แล้ว — กด ⌘V เพื่อวาง"
        case .silent: return "ไม่ได้ยินเสียงพูด"
        case .recording, .transcribing, .success: return nil
        }
    }
}
