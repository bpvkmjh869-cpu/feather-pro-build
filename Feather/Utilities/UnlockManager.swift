//
//  UnlockManager.swift
//  Feather
//
//  Created by samara on 15.04.2025.
//

import Foundation
import UIKit
import AltSourceKit

// MARK: - 解锁响应结构
public struct UnlockResponse {
    public let status: UnlockStatus
    public let message: String
    public let isUnlocked: Bool
    
    public init(status: UnlockStatus, message: String) {
        self.status = status
        self.message = message
        self.isUnlocked = (status == .unlocked)
    }
}

// MARK: - 解锁管理器
public class UnlockManager: ObservableObject {
    public static let shared = UnlockManager()
    
    private init() {}
    
    // MARK: - 构建解锁URL
    private func buildUnlockURL(sourceURL: String, udid: String, unlockURL: String? = nil) -> String {
        // 优先使用源提供的 unlockURL 字段
        if let unlockURL = unlockURL, !unlockURL.isEmpty {
            // 如果 unlockURL 已经包含 udid 参数，替换为当前正确的UDID
            if unlockURL.contains("udid=") {
                // 使用正则表达式替换udid参数，确保使用当前正确的UDID
                // 匹配 "udid=值" 格式，值可能是任意字符直到遇到&或字符串结束
                let pattern = #"udid=[^&]*"#
                var result = unlockURL.replacingOccurrences(of: pattern, with: "udid=\(udid)", options: .regularExpression)
                
                // 验证替换是否成功
                if !result.contains("udid=\(udid)") {
                    // 如果替换失败（可能格式特殊），直接添加新的udid参数
                    let separator = unlockURL.contains("?") ? "&" : "?"
                    result = "\(unlockURL)\(separator)udid=\(udid)"
                }
                
                print("🔍 UnlockManager: 替换unlockURL中的UDID: \(unlockURL) -> \(result)")
                return result
            } else {
                // 否则添加 udid 参数
                let separator = unlockURL.contains("?") ? "&" : "?"
                return "\(unlockURL)\(separator)udid=\(udid)"
            }
        }
        
        // 如果没有提供 unlockURL，根据源URL格式自动判断：
        // 1. 如果源URL以 /appstore 结尾，使用 ?udid=xxx 格式
        // 2. 如果源URL以 /index/index/apiface 结尾，使用 ?udid=xxx 格式  
        // 3. 如果源URL以 /apiface 结尾，使用 ?udid=xxx 格式
        // 4. 其他情况直接使用源URL + ?udid=xxx 格式（更通用）
        
        if sourceURL.hasSuffix("/appstore") {
            return "\(sourceURL)?udid=\(udid)"
        } else if sourceURL.hasSuffix("/index/index/apiface") {
            return "\(sourceURL)?udid=\(udid)"
        } else if sourceURL.hasSuffix("/apiface") {
            return "\(sourceURL)?udid=\(udid)"
        } else {
            // 通用格式：直接在源URL后添加 ?udid=xxx
            // 这样可以支持各种不同的接口格式
            return "\(sourceURL)?udid=\(udid)"
        }
    }
    
    // MARK: - 获取设备UDID
    private func getDeviceUDID() -> String? {
        // 使用统一的 UDIDManager 来获取 UDID，确保与设置页面一致
        let udid = UDIDManager.shared.getDeviceUDID()
        return udid.isEmpty ? nil : udid
    }
    
    // MARK: - 检查应用解锁状态
    public func checkUnlockStatus(for sourceURL: String, appIdentifier: String? = nil) async -> UnlockResponse {
        guard let udid = getDeviceUDID() else {
            return UnlockResponse(status: .noUDID, message: "未获取设备udid")
        }
        
        // 构建解锁接口URL
        let unlockURLString = buildUnlockURL(sourceURL: sourceURL, udid: udid)
        
        guard let url = URL(string: unlockURLString) else {
            return UnlockResponse(status: .networkError, message: "无效的解锁接口URL")
        }
        
        print("🔍 UnlockManager: 检查解锁状态，UDID: \(udid)")
        print("🔍 UnlockManager: 解锁接口URL: \(unlockURLString)")
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return UnlockResponse(status: .networkError, message: "网络请求失败")
            }
            
            // 解析响应
            if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                print("🔍 UnlockManager: 收到响应: \(jsonObject)")
                
                // 检查是否是完整的源数据响应（包含apps字段）
                if let apps = jsonObject["apps"] as? [[String: Any]] {
                    print("🔍 UnlockManager: 收到完整源数据，包含 \(apps.count) 个应用")
                    
                    // 查找指定的应用（如果提供了appIdentifier）
                    if let appIdentifier = appIdentifier {
                        for app in apps {
                            if let appName = app["name"] as? String,
                               let appLock = app["lock"] as? String,
                               let downloadURL = app["downloadURL"] as? String {
                                
                                if appName == appIdentifier {
                                    if appLock == "0" || !downloadURL.isEmpty {
                                        return UnlockResponse(status: .unlocked, message: "应用已解锁")
                                    } else {
                                        return UnlockResponse(status: .notFound, message: "应用未解锁")
                                    }
                                }
                            }
                        }
                    }
                    
                    // 如果没有指定应用，检查是否有任何收费应用被解锁
                    let unlockedApps = apps.filter { app in
                        if let lock = app["lock"] as? String,
                           let downloadURL = app["downloadURL"] as? String {
                            return lock == "1" && !downloadURL.isEmpty
                        }
                        return false
                    }
                    
                    if !unlockedApps.isEmpty {
                        return UnlockResponse(status: .unlocked, message: "已解锁 \(unlockedApps.count) 个收费应用")
                    } else {
                        return UnlockResponse(status: .notFound, message: "未找到解锁的应用")
                    }
                }
                
                // 检查传统的消息响应格式
                if let message = jsonObject["msg"] as? String {
                    switch message {
                    case "ok":
                        return UnlockResponse(status: .unlocked, message: "已解锁未过期")
                    case "未获取设备udid":
                        return UnlockResponse(status: .noUDID, message: message)
                    case "解锁已到期":
                        return UnlockResponse(status: .expired, message: message)
                    case "未查到解锁记录":
                        return UnlockResponse(status: .notFound, message: message)
                    default:
                        return UnlockResponse(status: .unknown, message: message)
                    }
                }
                
                return UnlockResponse(status: .unknown, message: "未知的响应格式")
            } else {
                return UnlockResponse(status: .unknown, message: "响应格式错误")
            }
            
        } catch {
            return UnlockResponse(status: .networkError, message: "网络错误: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 批量检查多个源的解锁状态
    public func checkMultipleSourcesUnlockStatus(sources: [String]) async -> [String: UnlockResponse] {
        var results: [String: UnlockResponse] = [:]
        
        await withTaskGroup(of: (String, UnlockResponse).self) { group in
            for sourceURL in sources {
                group.addTask {
                    let response = await self.checkUnlockStatus(for: sourceURL)
                    return (sourceURL, response)
                }
            }
            
            for await (sourceURL, response) in group {
                results[sourceURL] = response
            }
        }
        
        return results
    }
    
    // MARK: - 检查特定应用的解锁状态
    public func checkAppUnlockStatus(app: ASRepository.App, sourceURL: String) async -> UnlockResponse {
        // 如果应用有lock字段且为"1"（收费），则检查解锁状态
        if app.lock == "1" {
            return await checkUnlockStatus(for: sourceURL, appIdentifier: app.id)
        } else {
            // 免费应用直接返回已解锁
            return UnlockResponse(status: .unlocked, message: "免费应用")
        }
    }
    
    // MARK: - 下载收费应用
    public func downloadPaidApp(app: ASRepository.App, source: ASRepository) async -> UnlockResponse {
        print("🔍 UnlockManager: 开始下载收费应用: \(app.name ?? "未知")")
        
        guard let sourceURL = source.sourceURL?.absoluteString else {
            return UnlockResponse(status: .networkError, message: "无效的源URL")
        }
        
        // 首先检查解锁状态
        let unlockResponse = await checkUnlockStatus(for: sourceURL, appIdentifier: app.name)
        
        guard unlockResponse.isUnlocked else {
            print("🔍 UnlockManager: 应用未解锁，无法下载")
            return unlockResponse
        }
        
        // 重新获取解锁后的应用数据
        guard let udid = getDeviceUDID() else {
            return UnlockResponse(status: .noUDID, message: "未获取设备udid")
        }
        
        let unlockURLString = buildUnlockURL(
            sourceURL: sourceURL, 
            udid: udid, 
            unlockURL: source.unlockURL?.absoluteString
        )
        
        guard let url = URL(string: unlockURLString) else {
            return UnlockResponse(status: .networkError, message: "无效的解锁接口URL")
        }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return UnlockResponse(status: .networkError, message: "网络请求失败")
            }
            
            // 解析响应，获取解锁后的下载链接
            if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
               let apps = jsonObject["apps"] as? [[String: Any]] {
                
                // 查找对应的应用
                for appData in apps {
                    if let appName = appData["name"] as? String,
                       let downloadURL = appData["downloadURL"] as? String,
                       appName == app.name,
                       !downloadURL.isEmpty {
                        
                        print("🔍 UnlockManager: 找到解锁后的下载链接: \(downloadURL)")
                        
                        // 启动下载
                        if let downloadURL = URL(string: downloadURL) {
                            let downloadId = "FeatherPaidApp_\(app.name ?? "unknown")_\(UUID().uuidString)"
                            let download = DownloadManager.shared.startDownload(from: downloadURL, id: downloadId)
                            
                            print("🔍 UnlockManager: 已启动下载，ID: \(downloadId)")
                            return UnlockResponse(status: .unlocked, message: "已开始下载应用")
                        } else {
                            return UnlockResponse(status: .networkError, message: "无效的下载链接")
                        }
                    }
                }
                
                return UnlockResponse(status: .notFound, message: "未找到应用的下载链接")
            } else {
                return UnlockResponse(status: .unknown, message: "响应格式错误")
            }
            
        } catch {
            return UnlockResponse(status: .networkError, message: "网络错误: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 使用解锁码解锁应用
    public func unlockWithCode(app: ASRepository.App, source: ASRepository, code: String) async -> UnlockResponse {
        print("🔍 UnlockManager: 使用解锁码解锁应用: \(app.name ?? "未知"), 解锁码: \(code)")
        
        guard let sourceURL = source.sourceURL?.absoluteString else {
            return UnlockResponse(status: .networkError, message: "无效的源URL")
        }
        
        guard let udid = getDeviceUDID() else {
            return UnlockResponse(status: .noUDID, message: "未获取设备udid")
        }
        
        // 构建带解锁码的解锁接口URL
        let unlockURLString: String
        if let unlockURL = source.unlockURL?.absoluteString, !unlockURL.isEmpty {
            // 使用源提供的 unlockURL
            if unlockURL.contains("udid=") {
                // 使用正则表达式替换udid参数，确保使用当前正确的UDID
                let udidPattern = #"udid=[^&]*"#
                var result = unlockURL.replacingOccurrences(of: udidPattern, with: "udid=\(udid)", options: .regularExpression)
                
                // 验证UDID替换是否成功
                if !result.contains("udid=\(udid)") {
                    // 如果替换失败，直接添加新的udid参数
                    let separator = unlockURL.contains("?") ? "&" : "?"
                    result = "\(unlockURL)\(separator)udid=\(udid)"
                }
                
                // 添加解锁码参数
                let separator = result.contains("?") ? "&" : "?"
                if result.contains("code=") {
                    // 如果已有code参数，替换它
                    let codePattern = #"code=[^&]*"#
                    result = result.replacingOccurrences(of: codePattern, with: "code=\(code)", options: .regularExpression)
                } else {
                    result = "\(result)\(separator)code=\(code)"
                }
                
                unlockURLString = result
                print("🔍 UnlockManager: 替换unlockURL中的UDID并添加解锁码: \(unlockURL) -> \(result)")
            } else {
                let separator = unlockURL.contains("?") ? "&" : "?"
                unlockURLString = "\(unlockURL)\(separator)udid=\(udid)&code=\(code)"
            }
        } else {
            // 使用默认格式
            unlockURLString = "\(sourceURL)?udid=\(udid)&code=\(code)"
        }
        
        guard let url = URL(string: unlockURLString) else {
            return UnlockResponse(status: .networkError, message: "无效的解锁接口URL")
        }
        
        print("🔍 UnlockManager: 解锁接口URL: \(unlockURLString)")
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return UnlockResponse(status: .networkError, message: "网络请求失败")
            }
            
            // 解析响应
            if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                print("🔍 UnlockManager: 收到解锁响应: \(jsonObject)")
                
                // 检查解锁码接口的标准响应格式 {"code":0,"msg":"..."}
                if let code = jsonObject["code"] as? Int,
                   let message = jsonObject["msg"] as? String {
                    
                    print("🔍 UnlockManager: 解锁码响应 - code: \(code), msg: \(message)")
                    
                    // 根据code和msg判断解锁状态
                    if code == 0 {
                        // code=0 表示成功
                        if message.contains("ok") || message.contains("解锁成功") || message.contains("success") {
                            return UnlockResponse(status: .unlocked, message: "应用解锁成功")
                        } else {
                            // code=0 但消息不是成功，可能是其他状态
                            return UnlockResponse(status: .unknown, message: message)
                        }
                    } else {
                        // code != 0 表示失败
                        if message.contains("解锁码不存在") || message.contains("解锁码无效") {
                            return UnlockResponse(status: .notFound, message: "解锁码无效")
                        } else if message.contains("解锁码已过期") {
                            return UnlockResponse(status: .expired, message: "解锁码已过期")
                        } else if message.contains("未获取设备udid") {
                            return UnlockResponse(status: .noUDID, message: message)
                        } else {
                            return UnlockResponse(status: .unknown, message: message)
                        }
                    }
                }
                
                // 检查是否是完整的源数据响应（包含apps字段）
                if let apps = jsonObject["apps"] as? [[String: Any]] {
                    print("🔍 UnlockManager: 收到完整源数据，包含 \(apps.count) 个应用")
                    
                    // 查找对应的应用
                    for appData in apps {
                        if let appName = appData["name"] as? String,
                           let appLock = appData["lock"] as? String,
                           let downloadURL = appData["downloadURL"] as? String,
                           appName == app.name {
                            
                            if appLock == "0" || !downloadURL.isEmpty {
                                print("🔍 UnlockManager: 应用解锁成功: \(appName)")
                                return UnlockResponse(status: .unlocked, message: "应用解锁成功")
                            } else {
                                print("🔍 UnlockManager: 应用仍被锁定: \(appName)")
                                return UnlockResponse(status: .notFound, message: "解锁码无效或已过期")
                            }
                        }
                    }
                    
                    return UnlockResponse(status: .notFound, message: "未找到对应的应用")
                }
                
                // 检查传统的消息响应格式
                if let message = jsonObject["msg"] as? String {
                    switch message {
                    case "ok", "success", "解锁成功":
                        return UnlockResponse(status: .unlocked, message: "应用解锁成功")
                    case "解锁码无效", "invalid code", "code invalid":
                        return UnlockResponse(status: .notFound, message: "解锁码无效")
                    case "解锁码已过期", "code expired", "expired":
                        return UnlockResponse(status: .expired, message: "解锁码已过期")
                    case "未获取设备udid":
                        return UnlockResponse(status: .noUDID, message: message)
                    default:
                        return UnlockResponse(status: .unknown, message: message)
                    }
                }
                
                return UnlockResponse(status: .unknown, message: "未知的响应格式")
            } else {
                return UnlockResponse(status: .unknown, message: "响应格式错误")
            }
            
        } catch {
            return UnlockResponse(status: .networkError, message: "网络错误: \(error.localizedDescription)")
        }
    }
}
