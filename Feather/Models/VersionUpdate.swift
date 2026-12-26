//
//  VersionUpdate.swift
//  Feather
//
//  Created by Assistant on 2024.
//

import Foundation
import SwiftUI

// MARK: - 版本更新设置
struct VersionUpdateSettings: Codable {
    let checkInterval: String
    let checkOnLaunch: Bool
    let forceUpdate: Bool
    let showUpdatePrompt: Bool
    let autoDownload: Bool
    let checkTimeout: TimeInterval
    let retryCount: Int
    
    init(checkInterval: String = "2h",
         checkOnLaunch: Bool = false,
         forceUpdate: Bool = false,
         showUpdatePrompt: Bool = true,
         autoDownload: Bool = false,
         checkTimeout: TimeInterval = 30,
         retryCount: Int = 3) {
        self.checkInterval = checkInterval
        self.checkOnLaunch = checkOnLaunch
        self.forceUpdate = forceUpdate
        self.showUpdatePrompt = showUpdatePrompt
        self.autoDownload = autoDownload
        self.checkTimeout = checkTimeout
        self.retryCount = retryCount
    }
}

// MARK: - 设置响应模型
struct VersionUpdateSettingsResponse: Codable {
    let success: Bool
    let message: String?
    let data: VersionUpdateSettings?
}

// MARK: - 版本更新数据模型
struct VersionUpdate: Codable, Identifiable {
    let id: Int
    let version: String
    let buildNumber: Int
    let title: String
    let description: String
    let downloadUrl: String
    let isForced: Bool
    let isActive: Bool
    let releaseDate: String
    let createdAt: String
    let updatedAt: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case version
        case buildNumber = "build_number"
        case title
        case description
        case downloadUrl = "download_url"
        case isForced = "is_forced"
        case isActive = "is_active"
        case releaseDate = "release_date"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

// MARK: - API响应模型
struct VersionUpdateResponse: Codable {
    let success: Bool
    let message: String?
    let data: VersionUpdate?
}

// MARK: - 版本更新管理器
class VersionUpdateManager: ObservableObject {
    static let shared = VersionUpdateManager()
    
    @Published var latestVersion: VersionUpdate?
    @Published var shouldShowUpdateAlert = false
    @Published var isCheckingForUpdate = false
    
    private let userDefaults = UserDefaults.standard
    private let lastCheckKey = "Feather.lastVersionCheck"
    private let settingsKey = "Feather.versionUpdateSettings"
    
    // 默认设置
    private var checkInterval: TimeInterval = 2 * 60 * 60 // 2小时检查一次
    private var checkOnLaunch: Bool = true // 默认每次启动检查
    private var forceUpdate: Bool = false
    private var showUpdatePrompt: Bool = true
    private var autoDownload: Bool = false
    private var checkTimeout: TimeInterval = 30
    private var retryCount: Int = 3
    
    private init() {
        loadSettings()
    }
    
    // MARK: - 设置管理
    private func loadSettings() {
        // 首先尝试从本地加载设置
        if let settingsData = userDefaults.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode(VersionUpdateSettings.self, from: settingsData) {
            updateSettings(from: settings)
        }
        
        // 然后从服务器获取最新设置
        Task {
            await loadSettingsFromServer()
            // 设置获取完成后，检查是否需要立即检查更新
            await checkForUpdateAfterSettingsLoaded()
        }
    }
    
    private func checkForUpdateAfterSettingsLoaded() async {
        // 如果启用了每次启动检查，立即检查更新
        if checkOnLaunch {
            print("🔔 [VersionUpdate] 设置已加载，开始检查版本更新（每次启动检查）")
            await checkForUpdate(force: true)
        } else {
            print("🔔 [VersionUpdate] 设置已加载，按时间间隔检查更新")
            // 检查时间间隔，只有在满足条件时才检查更新
            let lastCheck = userDefaults.double(forKey: lastCheckKey)
            let now = Date().timeIntervalSince1970
            if now - lastCheck >= checkInterval {
                print("🔔 [VersionUpdate] 距离上次检查时间已足够，开始检查更新")
                await checkForUpdate(force: false)
            } else {
                let remainingTime = checkInterval - (now - lastCheck)
                print("🔔 [VersionUpdate] 距离上次检查时间不足，剩余 \(Int(remainingTime/60)) 分钟")
            }
        }
    }
    
    private func loadSettingsFromServer() async {
        guard let url = APIConfig.getVersionSettingsURL() else {
            print("❌ [VersionUpdate] 无法创建设置API URL")
            return
        }
        
        print("🔔 [VersionUpdate] 开始从服务器获取设置，URL: \(url.absoluteString)")
        
        // 重试机制
        for attempt in 1...3 {
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 10
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                
                print("📡 [VersionUpdate] 发送设置请求 (尝试 \(attempt)/3)")
                let (data, response) = try await URLSession.shared.data(for: request)
                
                if let httpResponse = response as? HTTPURLResponse {
                    print("📊 [VersionUpdate] HTTP状态码: \(httpResponse.statusCode)")
                }
                
                let responseString = String(data: data, encoding: .utf8) ?? "无法解析响应"
                print("📦 [VersionUpdate] 原始API响应: \(responseString)")
                
                if let response = try? JSONDecoder().decode(VersionUpdateSettingsResponse.self, from: data),
                   response.success,
                   let settings = response.data {
                    await MainActor.run {
                        self.updateSettings(from: settings)
                        // 保存到本地
                        if let data = try? JSONEncoder().encode(settings) {
                            self.userDefaults.set(data, forKey: self.settingsKey)
                        }
                        print("✅ [VersionUpdate] 设置已从服务器更新: checkOnLaunch=\(settings.checkOnLaunch), checkInterval=\(settings.checkInterval)")
                    }
                    return // 成功获取设置，退出重试循环
                } else {
                    print("❌ [VersionUpdate] 无法解析设置响应")
                }
            } catch {
                print("❌ [VersionUpdate] 从服务器加载设置失败 (尝试 \(attempt)/3): \(error.localizedDescription)")
                if attempt < 3 {
                    // 等待后重试
                    try? await Task.sleep(nanoseconds: UInt64(attempt * 2) * 1_000_000_000)
                }
            }
        }
        
        print("⚠️ [VersionUpdate] 无法从服务器获取设置，使用默认设置")
    }
    
    private func updateSettings(from settings: VersionUpdateSettings) {
        // 解析检查间隔字符串
        checkInterval = parseCheckInterval(settings.checkInterval)
        checkOnLaunch = settings.checkOnLaunch
        forceUpdate = settings.forceUpdate
        showUpdatePrompt = settings.showUpdatePrompt
        autoDownload = settings.autoDownload
        checkTimeout = settings.checkTimeout
        retryCount = settings.retryCount
    }
    
    private func parseCheckInterval(_ interval: String) -> TimeInterval {
        switch interval {
        case "launch":
            return 0 // 每次启动检查
        case "30m":
            return 30 * 60 // 30分钟
        case "1h":
            return 60 * 60 // 1小时
        case "2h":
            return 2 * 60 * 60 // 2小时
        case "6h":
            return 6 * 60 * 60 // 6小时
        case "12h":
            return 12 * 60 * 60 // 12小时
        case "24h":
            return 24 * 60 * 60 // 24小时
        case "weekly":
            return 7 * 24 * 60 * 60 // 每周
        default:
            return 2 * 60 * 60 // 默认2小时
        }
    }
    
    func updateSettings(_ settings: VersionUpdateSettings) {
        updateSettings(from: settings)
        if let data = try? JSONEncoder().encode(settings) {
            userDefaults.set(data, forKey: settingsKey)
        }
    }
    
    // 手动刷新设置
    func refreshSettings() async {
        await loadSettingsFromServer()
    }
    
    // MARK: - 检查版本更新
    func checkForUpdate(force: Bool = false) async {
        // 如果启用了每次启动检查，则跳过时间间隔检查
        if !force && !checkOnLaunch {
            let lastCheck = userDefaults.double(forKey: lastCheckKey)
            let now = Date().timeIntervalSince1970
            if now - lastCheck < checkInterval {
                print("🔔 [VersionUpdate] 距离上次检查时间不足，跳过检查")
                return
            }
        }
        
        await MainActor.run {
            isCheckingForUpdate = true
        }
        
        guard let url = APIConfig.getVersionUpdateURL() else {
            print("❌ [VersionUpdate] Failed to get version update URL")
            await MainActor.run {
                isCheckingForUpdate = false
            }
            return
        }
        
        print("🔔 [VersionUpdate] 开始检查版本更新，URL: \(url.absoluteString)")
        
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = checkTimeout
            
            let (data, _) = try await URLSession.shared.data(for: request)
            
            if let responseString = String(data: data, encoding: .utf8) {
                print("🔔 [VersionUpdate] API响应: \(responseString)")
            }
            
            let response = try JSONDecoder().decode(VersionUpdateResponse.self, from: data)
            
            if response.success, let versionUpdate = response.data, versionUpdate.isActive {
                print("🔔 [VersionUpdate] 服务器返回版本: \(versionUpdate.version) (Build \(versionUpdate.buildNumber))")
                
                await MainActor.run {
                    self.latestVersion = versionUpdate
                    
                    // 进行版本对比，只有在新版本可用时才显示更新提示
                    if self.isNewVersionAvailable() {
                        print("🔔 [VersionUpdate] 发现新版本: \(versionUpdate.version) (Build \(versionUpdate.buildNumber))")
                        if self.showUpdatePrompt {
                            self.shouldShowUpdateAlert = true
                        }
                    } else {
                        print("🔔 [VersionUpdate] 当前已是最新版本")
                    }
                }
            } else {
                print("🔔 [VersionUpdate] 服务器未返回有效版本信息")
            }
            
        } catch {
            print("❌ [VersionUpdate] 检查版本更新失败: \(error.localizedDescription)")
        }
        
        // 无论成功还是失败，都更新最后检查时间
        userDefaults.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
        
        await MainActor.run {
            isCheckingForUpdate = false
        }
    }
    
    // MARK: - 获取当前版本信息
    func getCurrentVersion() -> String {
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    
    func getCurrentBuildNumber() -> Int {
        let buildString = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return Int(buildString) ?? 1
    }
    
    // MARK: - 比较版本号
    func isNewVersionAvailable() -> Bool {
        guard let latestVersion = latestVersion else { return false }
        
        let currentVersion = getCurrentVersion()
        let currentBuild = getCurrentBuildNumber()
        
        print("🔔 [VersionUpdate] 版本对比:")
        print("   - 当前版本: \(currentVersion) (Build \(currentBuild))")
        print("   - 服务器版本: \(latestVersion.version) (Build \(latestVersion.buildNumber))")
        
        // 比较版本号
        let versionComparison = compareVersions(currentVersion, latestVersion.version)
        print("   - 版本号比较结果: \(versionComparison)")
        
        if versionComparison < 0 {
            print("   - 结果: 发现新版本（版本号更新）")
            return true
        }
        
        // 如果版本号相同，比较构建号
        if versionComparison == 0 {
            let buildComparison = currentBuild < latestVersion.buildNumber
            print("   - 构建号比较结果: \(buildComparison)")
            if buildComparison {
                print("   - 结果: 发现新版本（构建号更新）")
                return true
            } else {
                print("   - 结果: 当前已是最新版本")
                return false
            }
        }
        
        print("   - 结果: 当前版本更新")
        return false
    }
    
    private func compareVersions(_ version1: String, _ version2: String) -> Int {
        let v1Components = version1.split(separator: ".").compactMap { Int($0) }
        let v2Components = version2.split(separator: ".").compactMap { Int($0) }
        
        let maxLength = max(v1Components.count, v2Components.count)
        
        for i in 0..<maxLength {
            let v1 = i < v1Components.count ? v1Components[i] : 0
            let v2 = i < v2Components.count ? v2Components[i] : 0
            
            if v1 < v2 { return -1 }
            if v1 > v2 { return 1 }
        }
        
        return 0
    }
    
    
    // MARK: - 打开App Store
    func openAppStore() {
        guard let latestVersion = latestVersion else { return }
        
        if let url = URL(string: latestVersion.downloadUrl) {
            UIApplication.shared.open(url)
        }
    }
    
    // MARK: - 关闭更新提醒
    func dismissUpdateAlert() {
        shouldShowUpdateAlert = false
        // 不清除检查时间记录，让时间间隔检查逻辑正常工作
        // 如果用户想要立即检查，可以通过手动刷新设置来实现
    }
}

// MARK: - 版本更新视图
struct VersionUpdateView: View {
    @ObservedObject var versionManager: VersionUpdateManager
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        if let latestVersion = versionManager.latestVersion {
            VStack(spacing: 20) {
                // 图标
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.blue)
                
                // 标题
                Text("发现新版本")
                    .font(.title2)
                    .fontWeight(.bold)
                
                // 版本信息
                VStack(spacing: 8) {
                    Text("版本 \(latestVersion.version)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text("构建 \(latestVersion.buildNumber)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                // 更新说明
                VStack(alignment: .leading, spacing: 8) {
                    Text("更新内容")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Text(latestVersion.description)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
                
                // 按钮
                VStack(spacing: 12) {
                    // 立即更新按钮
                    Button(action: {
                        versionManager.openAppStore()
                    }) {
                        Text("立即更新")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .cornerRadius(12)
                    }
                    
                    // 稍后提醒按钮（仅非强制更新时显示）
                    if !latestVersion.isForced {
                        Button(action: {
                            versionManager.dismissUpdateAlert()
                        }) {
                            Text("稍后提醒")
                                .font(.headline)
                                .foregroundColor(.blue)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(.systemGray6))
                                .cornerRadius(12)
                        }
                    }
                }
            }
            .padding(24)
            .background(Color(.systemBackground))
            .cornerRadius(20)
            .shadow(radius: 10)
            .padding(32)
        }
    }
}

// MARK: - 版本更新弹窗
struct VersionUpdateOverlay: View {
    @ObservedObject var versionManager: VersionUpdateManager
    
    var body: some View {
        if versionManager.shouldShowUpdateAlert {
            ZStack {
                // 背景遮罩
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                
                // 更新弹窗
                VersionUpdateView(versionManager: versionManager)
            }
        }
    }
}
