//
//  UDIDManager.swift
//  Feather
//
//  Created by Assistant on 07.09.2025.
//

import Foundation
import Security
import IDeviceSwift

/// 统一的 UDID 管理器，提供一致的 UDID 获取和存储逻辑
class UDIDManager {
    static let shared = UDIDManager()

    /// UserDefaults 兜底缓存键（Keychain 偶发不可读时使用）
    private let _cacheKey = "Feather.cachedDeviceUDID"
    private let _account = "DeviceUDID"

    private init() {}

    /// 获取设备 UDID，使用统一的优先级策略
    /// 优先级：Keychain（描述文件/手动回传）> 本地缓存 > MobileGestalt UniqueDeviceID > SerialNumber
    func getDeviceUDID() -> String {
        // 方法1: 从 Keychain 获取（描述文件安装后系统回传的 UDID）
        if let udid = _getUDIDFromKeychain(), !udid.isEmpty {
            print("✅ UDIDManager: Got UDID from Keychain: \(udid)")
            return udid
        }

        // 方法2: 本地缓存兜底
        if let cached = UserDefaults.standard.string(forKey: _cacheKey), !cached.isEmpty {
            print("✅ UDIDManager: Got UDID from local cache: \(cached)")
            // 尝试回填 Keychain
            _ = saveUDIDToKeychain(cached)
            return cached
        }

        // 方法3: 尝试从 MobileGestalt 获取 UniqueDeviceID（越狱/可读取环境）
        if let udid = MobileGestalt().getStringForName("UniqueDeviceID"), !udid.isEmpty {
            print("✅ UDIDManager: Got UDID from MobileGestalt UniqueDeviceID: \(udid)")
            _ = saveUDIDToKeychain(udid)
            return udid
        }

        // 方法4: SerialNumber 兜底
        if let serialNumber = MobileGestalt().getStringForName("SerialNumber"), !serialNumber.isEmpty {
            print("✅ UDIDManager: Got UDID from MobileGestalt SerialNumber: \(serialNumber)")
            return serialNumber
        }

        print("❌ UDIDManager: Failed to get real UDID from all methods")
        return ""
    }

    /// 保存 UDID 到 Keychain（并写入本地缓存）
    @discardableResult
    func saveUDIDToKeychain(_ udid: String) -> Bool {
        let value = udid.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !value.isEmpty else { return false }

        UserDefaults.standard.set(value, forKey: _cacheKey)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: _account
        ]
        SecItemDelete(query as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: _account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(value.utf8)
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status != errSecSuccess {
            print("⚠️ UDIDManager: 写入 Keychain 失败 status=\(status)，已使用本地缓存")
        }
        return status == errSecSuccess
    }

    /// 从 Keychain 获取 UDID
    private func _getUDIDFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: _account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecSuccess,
           let data = result as? Data,
           let udid = String(data: data, encoding: .utf8) {
            let value = udid.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }

        return nil
    }

    /// 清除已保存的 UDID（调试用）
    func clearUDID() {
        UserDefaults.standard.removeObject(forKey: _cacheKey)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: _account
        ]
        SecItemDelete(query as CFDictionary)
        NotificationCenter.default.post(name: .deviceUDIDUpdated, object: nil)
    }
}
