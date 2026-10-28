// MARK: - Keychain.swift
// 登录 token 的安全存储。
// 为什么不用 UserDefaults：token 是长期凭证，UserDefaults 明文落盘且会进 iTunes/设备备份；
// Keychain 是系统加密区，App 卸载后仍可控，是凭证的唯一正确归宿。
import Foundation
import Security

enum KeychainStore {
    private static let service = "ltd.genz.zervi"
    private static let account = "auth_token"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func saveToken(_ token: String) {
        deleteToken()   // 覆盖写：先删后加，避免 errSecDuplicateItem
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("⚠️ Keychain 保存失败：\(status)")
        }
    }

    static func loadToken() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty
        else { return nil }
        return token
    }

    @discardableResult
    static func deleteToken() -> Bool {
        SecItemDelete(baseQuery as CFDictionary) == errSecSuccess
    }
}
