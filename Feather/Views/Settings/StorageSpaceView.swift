//
//  StorageSpaceView.swift
//  Feather
//
//  Created by Assistant on 07.09.2025.
//

import SwiftUI
import Foundation

// MARK: - 通知名称扩展
extension Notification.Name {
    static let cacheCleared = Notification.Name("Feather.cacheCleared")
    static let importedAppsCleared = Notification.Name("Feather.importedAppsCleared")
    static let signedAppsCleared = Notification.Name("Feather.signedAppsCleared")
    static let downloadsCleared = Notification.Name("Feather.downloadsCleared")
    static let allDataCleared = Notification.Name("Feather.allDataCleared")
}

struct StorageSpaceView: View {
    @State private var deviceStorage: DeviceStorageInfo = DeviceStorageInfo()
    @State private var appStorage: AppStorageInfo = AppStorageInfo()
    @State private var isLoading = true
    @State private var showClearCacheAlert = false
    @State private var showClearUnsignedAlert = false
    @State private var showClearSignedAlert = false
    @State private var showClearDownloadsAlert = false
    @State private var showClearAllAlert = false
    
    var body: some View {
        Form {
            // iPhone 存储空间部分
            _deviceStorageSection()
            
            // 秒签已用空间部分
            _appStorageSection()
            
            // 说明文字部分
            _infoTextSection()
            
            // 清除功能部分
            _clearStorageSection()
        }
        .formStyle(.grouped)
        .navigationTitle(.localized("存储空间"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            _loadStorageInfo()
        }
        .alert("清除缓存", isPresented: $showClearCacheAlert) {
            Button("取消", role: .cancel) { }
            Button("确认", role: .destructive) {
                _clearCache()
            }
        } message: {
            Text("这将清除所有缓存数据，包括软件源缓存和应用图标缓存。")
        }
        .alert("清除未签名文件", isPresented: $showClearUnsignedAlert) {
            Button("取消", role: .cancel) { }
            Button("确认", role: .destructive) {
                _clearUnsignedFiles()
            }
        } message: {
            Text("这将删除所有未签名的应用文件和数据库记录。")
        }
        .alert("清除已签名文件", isPresented: $showClearSignedAlert) {
            Button("取消", role: .cancel) { }
            Button("确认", role: .destructive) {
                _clearSignedFiles()
            }
        } message: {
            Text("这将删除所有已签名的应用文件和数据库记录。")
        }
        .alert("清除下载目录", isPresented: $showClearDownloadsAlert) {
            Button("取消", role: .cancel) { }
            Button("确认", role: .destructive) {
                _clearDownloadsDirectory()
            }
        } message: {
            Text("这将删除下载目录中的所有文件。")
        }
        .alert("清除所有数据", isPresented: $showClearAllAlert) {
            Button("取消", role: .cancel) { }
            Button("确认", role: .destructive) {
                _clearAllData()
            }
        } message: {
            Text("这将清除所有缓存、未签名文件、已签名文件和下载目录。此操作不可撤销！")
        }
    }
    
    // MARK: - iPhone 存储空间部分
    @ViewBuilder
    private func _deviceStorageSection() -> some View {
        Section {
            _storageRow(title: .localized("手机硬盘空间"), value: deviceStorage.totalSpace)
            _storageRow(title: .localized("手机已用空间"), value: deviceStorage.usedSpace)
            _storageRow(title: .localized("手机剩余空间"), value: deviceStorage.freeSpace)
        } header: {
            Text(.localized("iPhone 存储空间"))
        }
    }
    
    // MARK: - 秒签已用空间部分
    @ViewBuilder
    private func _appStorageSection() -> some View {
        Section {
            _storageRow(title: .localized("总已用空间"), value: appStorage.totalUsedSpace)
            
            // 子项目
            _storageRow(title: "Documents", value: appStorage.documentsSize, isSubItem: true)
            _storageRow(title: "Library", value: appStorage.librarySize, isSubItem: true)
            _storageRow(title: "SystemData", value: appStorage.systemDataSize, isSubItem: true)
            _storageRow(title: "tmp", value: appStorage.tmpSize, isSubItem: true)
        } header: {
            Text(.localized("秒签已用空间"))
        }
    }
    
    // MARK: - 说明文字部分
    @ViewBuilder
    private func _infoTextSection() -> some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text(.localized("手机设置的存储空间计算的有问题,有时候会有缓存。秒签首页文件列表存储的位置即 Documents,想清除占用空间的话,进入文件列表删除文件即可。"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.leading)
                
                Text(.localized("Library 内的文件是系统自动生成,与一些必要信息存储,不会占用太多空间,不用理会。"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(.vertical, 8)
        }
    }
    
    // MARK: - 清除功能部分
    @ViewBuilder
    private func _clearStorageSection() -> some View {
        Section {
            // 清除缓存
            Button(action: {
                showClearCacheAlert = true
            }) {
                HStack {
                    Image(systemName: "trash")
                        .foregroundColor(.orange)
                    Text("清除缓存")
                        .foregroundColor(.primary)
                    Spacer()
                    Text("软件源缓存、图标缓存等")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // 清除未签名文件
            Button(action: {
                showClearUnsignedAlert = true
            }) {
                HStack {
                    Image(systemName: "trash")
                        .foregroundColor(.blue)
                    Text("清除未签名文件")
                        .foregroundColor(.primary)
                    Spacer()
                    Text("导入的应用文件")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // 清除已签名文件
            Button(action: {
                showClearSignedAlert = true
            }) {
                HStack {
                    Image(systemName: "trash")
                        .foregroundColor(.green)
                    Text("清除已签名文件")
                        .foregroundColor(.primary)
                    Spacer()
                    Text("签名后的应用文件")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // 清除下载目录
            Button(action: {
                showClearDownloadsAlert = true
            }) {
                HStack {
                    Image(systemName: "trash")
                        .foregroundColor(.purple)
                    Text("清除下载目录")
                        .foregroundColor(.primary)
                    Spacer()
                    Text("Downloads 文件夹")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // 清除所有数据
            Button(action: {
                showClearAllAlert = true
            }) {
                HStack {
                    Image(systemName: "trash.fill")
                        .foregroundColor(.red)
                    Text("清除所有数据")
                        .foregroundColor(.red)
                    Spacer()
                    Text("危险操作")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("清除存储空间")
        } footer: {
            Text("清除操作将删除相关文件和数据库记录，请谨慎操作。")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - 存储空间行
    @ViewBuilder
    private func _storageRow(title: String, value: String, isSubItem: Bool = false) -> some View {
        HStack {
            if isSubItem {
                Text("  ") // 缩进
            }
            Text(title)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .fontWeight(.medium)
        }
        .padding(.vertical, isSubItem ? 2 : 4)
    }
    
    // MARK: - 加载存储信息
    private func _loadStorageInfo() {
        isLoading = true
        
        // 获取设备存储信息
        deviceStorage = DeviceStorageInfo()
        
        // 获取应用存储信息
        appStorage = AppStorageInfo()
        
        // 模拟加载延迟
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            isLoading = false
        }
    }
    
    // MARK: - 清除功能实现
    private func _clearCache() {
        print("🔍 StorageSpaceView: 清除缓存")
        
        // 清除 SourcesViewModel 缓存
        SourcesViewModel.shared.clearAllCache()
        
        // 清除 IconFinder 缓存
        IconFinder.clearAllCache()
        
        // 发送通知刷新UI
        NotificationCenter.default.post(name: .cacheCleared, object: nil)
        
        // 重新加载存储信息
        _loadStorageInfo()
    }
    
    private func _clearUnsignedFiles() {
        print("🔍 StorageSpaceView: 清除未签名文件")
        
        // 清除数据库记录
        Storage.shared.clearContext(request: Imported.fetchRequest())
        
        // 清除文件
        try? FileManager.default.removeFileIfNeeded(at: FileManager.default.unsigned)
        
        // 保存上下文并发送通知
        Storage.shared.saveContext()
        NotificationCenter.default.post(name: .importedAppsCleared, object: nil)
        
        // 重新加载存储信息
        _loadStorageInfo()
    }
    
    private func _clearSignedFiles() {
        print("🔍 StorageSpaceView: 清除已签名文件")
        
        // 清除数据库记录
        Storage.shared.clearContext(request: Signed.fetchRequest())
        
        // 清除文件
        try? FileManager.default.removeFileIfNeeded(at: FileManager.default.signed)
        
        // 保存上下文并发送通知
        Storage.shared.saveContext()
        NotificationCenter.default.post(name: .signedAppsCleared, object: nil)
        
        // 重新加载存储信息
        _loadStorageInfo()
    }
    
    private func _clearDownloadsDirectory() {
        print("🔍 StorageSpaceView: 清除下载目录")
        
        // 清除下载目录
        let downloadsDir = URL.documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.removeFileIfNeeded(at: downloadsDir)
        
        // 发送通知刷新下载页面
        NotificationCenter.default.post(name: .downloadsCleared, object: nil)
        
        // 重新加载存储信息
        _loadStorageInfo()
    }
    
    private func _clearAllData() {
        print("🔍 StorageSpaceView: 清除所有数据")
        
        // 清除缓存
        _clearCache()
        
        // 清除未签名文件
        _clearUnsignedFiles()
        
        // 清除已签名文件
        _clearSignedFiles()
        
        // 清除下载目录
        _clearDownloadsDirectory()
        
        // 发送全局刷新通知
        NotificationCenter.default.post(name: .allDataCleared, object: nil)
        
        // 重新加载存储信息
        _loadStorageInfo()
    }
}

// MARK: - 设备存储信息
struct DeviceStorageInfo {
    let totalSpace: String
    let usedSpace: String
    let freeSpace: String
    
    init() {
        // 获取设备存储信息
        let fileSystemAttributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        
        if let attributes = fileSystemAttributes,
           let totalSize = attributes[.systemSize] as? NSNumber,
           let freeSize = attributes[.systemFreeSize] as? NSNumber {
            
            let totalBytes = totalSize.uint64Value
            let freeBytes = freeSize.uint64Value
            let usedBytes = totalBytes - freeBytes
            
            self.totalSpace = Self._formatBytes(totalBytes)
            self.usedSpace = Self._formatBytes(usedBytes)
            self.freeSpace = Self._formatBytes(freeBytes)
        } else {
            self.totalSpace = "Unknown"
            self.usedSpace = "Unknown"
            self.freeSpace = "Unknown"
        }
    }
    
    private static func _formatBytes(_ bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }
}

// MARK: - 应用存储信息
struct AppStorageInfo {
    let totalUsedSpace: String
    let documentsSize: String
    let librarySize: String
    let systemDataSize: String
    let tmpSize: String
    
    init() {
        // 获取Documents目录大小
        let documentsSize = Self._getDirectorySize(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
        
        // 获取Library目录大小
        let librarySize = Self._getDirectorySize(FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first)
        
        // 获取tmp目录大小
        let tmpSize = Self._getDirectorySize(FileManager.default.temporaryDirectory)
        
        // 计算总大小
        let totalBytes = documentsSize + librarySize + tmpSize
        
        self.totalUsedSpace = Self._formatBytes(totalBytes)
        self.documentsSize = Self._formatBytes(documentsSize)
        self.librarySize = Self._formatBytes(librarySize)
        self.systemDataSize = "0 Bytes" // 系统数据通常无法直接计算
        self.tmpSize = Self._formatBytes(tmpSize)
    }
    
    private static func _getDirectorySize(_ url: URL?) -> UInt64 {
        guard let url = url else { return 0 }
        
        var totalSize: UInt64 = 0
        
        if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            for case let fileURL as URL in enumerator {
                do {
                    let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey])
                    if let fileSize = resourceValues.fileSize {
                        totalSize += UInt64(fileSize)
                    }
                } catch {
                    // 忽略无法访问的文件
                    continue
                }
            }
        }
        
        return totalSize
    }
    
    private static func _formatBytes(_ bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB, .useBytes]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }
}

#Preview {
    StorageSpaceView()
}
