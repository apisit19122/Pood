import Foundation
import Security

public protocol KeychainStoring {
    func read() -> String?
    func save(_ value: String)
    func delete()
}

public final class KeychainHelper: KeychainStoring {
    private let service = "com.oat.pood"
    private let account = "openrouter"

    public init() {}

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ value: String) {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(value.utf8)
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("บันทึก API key ลง Keychain ไม่สำเร็จ: OSStatus \(status)")
        } else {
            print("บันทึก API key ลง Keychain สำเร็จ")
        }
    }

    public func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
