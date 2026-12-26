//
//  APIConfig.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation

/// API 配置管理
struct APIConfig {
    
    // MARK: - 服务器配置
    
    /// 服务器基础 URL（根据构建环境切换）
    static let baseURL = APIConfig.currentEnvironment.baseURL
    
    /// API 版本前缀
    static let apiPrefix = "/api"
    
    // MARK: - 公共接口
    
    /// 推荐软件源接口
    static let recommendedSources = "\(baseURL)\(apiPrefix)/public/recommended-sources"
    
    /// 强制推荐软件源接口
    static let forceRecommendedSources = "\(baseURL)\(apiPrefix)/public/force-recommended-sources"
    
    /// 检查软件源是否黑名单
    static let checkSource = "\(baseURL)\(apiPrefix)/public/check-source"

    /// 检查 UDID 是否黑名单
    static let checkUdid = "\(baseURL)\(apiPrefix)/public/check-udid"
    
    /// 卡密兑换接口
    static let redeemCode = "\(baseURL)\(apiPrefix)/public/redeem-code"
    
    /// 公告接口
    static let announcements = "\(baseURL)\(apiPrefix)/public/announcements"
    
    /// 版本更新接口
    static let versionUpdate = "\(baseURL)\(apiPrefix)/public/version-update"
    
    /// 版本更新设置接口
    static let versionSettings = "\(baseURL)\(apiPrefix)/public/version-settings"
    
    /// 云端证书接口
    static let cloudCertificates = "\(baseURL)\(apiPrefix)/public/cloud-certificates"
    
    /// 秒签更新检查（mq.p12zs.com 发布的最新版本）
    static let redeemAPI = "\(baseURL)/api/redeem"
    static let appVersionInfo = "\(baseURL)/api/appversion"
    
    // MARK: - 管理接口（如果需要）
    
    /// 用户认证接口
    static let auth = "\(baseURL)\(apiPrefix)/auth"
    
    /// 软件源管理接口
    static let sources = "\(baseURL)\(apiPrefix)/admin/sources"
    
    // MARK: - 工具方法
    
    /// 构建完整的 API URL
    /// - Parameter path: API 路径
    /// - Returns: 完整的 URL 字符串
    static func buildURL(_ path: String) -> String {
        return "\(baseURL)\(apiPrefix)\(path)"
    }
    
    /// 获取推荐软件源 URL
    /// - Returns: 推荐软件源的 URL
    static func getRecommendedSourcesURL() -> URL? {
        return URL(string: recommendedSources)
    }
    
    /// 获取强制推荐软件源 URL
    /// - Returns: 强制推荐软件源的 URL
    static func getForceRecommendedSourcesURL() -> URL? {
        let urlString = forceRecommendedSources
        print("🔗 [APIConfig] Force recommended sources URL: \(urlString)")
        
        guard let url = URL(string: urlString) else {
            print("❌ [APIConfig] Failed to create URL from string: \(urlString)")
            return nil
        }
        
        print("✅ [APIConfig] Successfully created URL: \(url.absoluteString)")
        return url
    }
    
    /// 获取黑名单源检测 URL
    static func getCheckSourceURL() -> URL? {
        return URL(string: checkSource)
    }

    /// 获取 UDID 黑名单检测 URL
    static func getCheckUdidURL() -> URL? {
        return URL(string: checkUdid)
    }
    
    /// 获取卡密兑换 URL
    static func getRedeemCodeURL() -> URL? {
        return URL(string: redeemCode)
    }
    
    /// 获取公告 URL
    static func getAnnouncementsURL() -> URL? {
        return URL(string: announcements)
    }
    
    /// 获取版本更新 URL
    static func getVersionUpdateURL() -> URL? {
        return URL(string: versionUpdate)
    }
    
    /// 获取版本更新设置 URL
    static func getVersionSettingsURL() -> URL? {
        return URL(string: versionSettings)
    }
    
    /// 获取云端证书 URL
    static func getCloudCertificatesURL() -> URL? {
        return URL(string: cloudCertificates)
    }
    
    /// 获取云端证书下载 URL
    static func getCloudCertificateDownloadURL(id: Int) -> URL? {
        return URL(string: "\(cloudCertificates)/\(id)/download")
    }
    
    /// 检查服务器是否可用
    /// - Returns: 服务器可用性状态
    static func isServerAvailable() -> Bool {
        // 这里可以添加服务器健康检查逻辑
        return true
    }
}

// MARK: - 环境配置

extension APIConfig {
    
    /// 开发环境配置
    struct Development {
        // 为了真机调试也直连生产域名，开发环境同样使用外网域名
        static let baseURL = "https://mq.p12zs.com"
    }
    
    /// 生产环境配置
    struct Production {
        static let baseURL = "https://mq.p12zs.com"
    }
    
    /// 当前环境
    static var currentEnvironment: Environment {
        #if DEBUG
        return .development
        #else
        return .production
        #endif
    }
    
    enum Environment {
        case development
        case production
        
        var baseURL: String {
            switch self {
            case .development:
                return Development.baseURL
            case .production:
                return Production.baseURL
            }
        }
    }
}
