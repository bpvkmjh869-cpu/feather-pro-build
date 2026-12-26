//
//  UDIDAcquisitionService.swift
//  Feather
//
//  通过 Safari 打开 mq.p12zs.com 的 UDID 引导页，安装描述文件后系统 POST 回传 UDID，
//  客户端轮询接口取回 UDID 并写入 Keychain。全程无弹窗询问。
//

import Foundation
import UIKit

final class UDIDAcquisitionService {
    static let shared = UDIDAcquisitionService()

    /// 待回传 UDID 的会话 token（持久化，便于从 Safari 返回后继续查询）
    private let _tokenKey = "Feather.pendingUDIDToken"
    private let _tokenDateKey = "Feather.pendingUDIDTokenDate"
    /// token 有效期（秒）
    private let _tokenTTL: TimeInterval = 60 * 30

    private init() {}

    // MARK: - 状态

    var pendingToken: String? {
        guard let token = UserDefaults.standard.string(forKey: _tokenKey), !token.isEmpty else { return nil }
        let date = UserDefaults.standard.object(forKey: _tokenDateKey) as? Date ?? .distantPast
        if Date().timeIntervalSince(date) > _tokenTTL {
            _clearPending()
            return nil
        }
        return token
    }

    var isWaitingForProfile: Bool { pendingToken != nil }

    // MARK: - 启动（直接跳转 Safari，不弹任何确认）

    /// 打开 Safari 的 UDID 获取页，返回是否成功发起
    @discardableResult
    func start() -> Bool {
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        UserDefaults.standard.set(token, forKey: _tokenKey)
        UserDefaults.standard.set(Date(), forKey: _tokenDateKey)

        let base = APIConfig.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/udid?token=\(token)") else {
            _clearPending()
            return false
        }
        UIApplication.shared.open(url, options: [:]) { success in
            if !success {
                print("❌ UDIDAcquisitionService: 无法打开 Safari 获取页")
            }
        }
        return true
    }

    /// 放弃当前会话
    func cancel() { _clearPending() }

    // MARK: - 查询回传结果

    /// 主动查询一次；成功则写入 Keychain 并发送 .deviceUDIDUpdated 通知
    func check(completion: ((String?) -> Void)? = nil) {
        guard let token = pendingToken else {
            completion?(nil)
            return
        }
        let base = APIConfig.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/udid/result?token=\(token)") else {
            completion?(nil)
            return
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12

        URLSession.shared.dataTask(with: request) { data, _, _ in
            var udid: String?
            if let data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let value = (json["udid"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    udid = value.uppercased()
                }
            }
            DispatchQueue.main.async {
                if let udid {
                    _ = UDIDManager.shared.saveUDIDToKeychain(udid)
                    self._clearPending()
                    NotificationCenter.default.post(name: .deviceUDIDUpdated, object: nil)
                    print("✅ UDIDAcquisitionService: 已获取 UDID \(udid)")
                }
                completion?(udid)
            }
        }.resume()
    }

    /// 从后台/其它 App 返回时自动查询一次
    func checkIfWaiting() {
        guard isWaitingForProfile else { return }
        check()
    }

    private func _clearPending() {
        UserDefaults.standard.removeObject(forKey: _tokenKey)
        UserDefaults.standard.removeObject(forKey: _tokenDateKey)
    }
}
