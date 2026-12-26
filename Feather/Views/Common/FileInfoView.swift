//
//  FileInfoView.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI

struct FileInfoView: View {
    let fileEntry: FileEntry
    @Environment(\.dismiss) private var dismiss
    @State private var fileAttributes: [String: Any] = [:]
    @State private var isLoading = true
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 文件图标和基本信息
                    HStack(spacing: 16) {
                        Image(systemName: fileEntry.iconName)
                            .font(.system(size: 60))
                            .foregroundColor(fileEntry.iconColor)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text(fileEntry.name)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .lineLimit(2)
                            
                            Text(fileEntry.isDirectory ? "文件夹" : "文件")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            if !fileEntry.isDirectory {
                                Text(fileEntry.sizeText)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                    }
                    .padding()
                    .background(Color(UIColor.systemGray6))
                    .cornerRadius(12)
                    
                    // 详细信息
                    VStack(alignment: .leading, spacing: 12) {
                        Text("详细信息")
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        if isLoading {
                            HStack {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("加载中...")
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                InfoRow(title: "位置", value: fileEntry.url.path)
                                
                                if let date = fileEntry.date {
                                    InfoRow(title: "修改时间", value: fileEntry.dateText)
                                }
                                
                                if let createdDate = fileAttributes[FileAttributeKey.creationDate.rawValue] as? Date {
                                    InfoRow(title: "创建时间", value: formatDate(createdDate))
                                }
                                
                                if let accessDate = fileAttributes[URLResourceKey.contentAccessDateKey.rawValue] as? Date {
                                    InfoRow(title: "访问时间", value: formatDate(accessDate))
                                }
                                
                                if !fileEntry.isDirectory {
                                    InfoRow(title: "大小", value: fileEntry.sizeText)
                                    
                                    if let fileSize = fileAttributes[FileAttributeKey.size.rawValue] as? Int64 {
                                        InfoRow(title: "字节大小", value: "\(fileSize) 字节")
                                    }
                                }
                                
                                InfoRow(title: "类型", value: fileEntry.url.pathExtension.isEmpty ? "无扩展名" : fileEntry.url.pathExtension.uppercased())
                                
                                if let fileType = fileAttributes[URLResourceKey.fileResourceTypeKey.rawValue] as? URLFileResourceType {
                                    InfoRow(title: "资源类型", value: fileTypeDescription(fileType))
                                }
                                
                                if let isHidden = fileAttributes[FileAttributeKey.extensionHidden.rawValue] as? Bool {
                                    InfoRow(title: "隐藏文件", value: isHidden ? "是" : "否")
                                }
                                
                                if let isReadable = fileAttributes[URLResourceKey.isReadableKey.rawValue] as? Bool {
                                    InfoRow(title: "可读", value: isReadable ? "是" : "否")
                                }
                                
                                if let isWritable = fileAttributes[URLResourceKey.isWritableKey.rawValue] as? Bool {
                                    InfoRow(title: "可写", value: isWritable ? "是" : "否")
                                }
                                
                                if let isExecutable = fileAttributes[URLResourceKey.isExecutableKey.rawValue] as? Bool {
                                    InfoRow(title: "可执行", value: isExecutable ? "是" : "否")
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(UIColor.systemGray6))
                    .cornerRadius(12)
                    
                    // 操作按钮
                    VStack(spacing: 12) {
                        Button("分享文件") {
                            shareFile()
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        
                        Button("在文件应用中打开") {
                            openInFiles()
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                }
                .padding()
            }
            .navigationTitle("文件信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            loadFileAttributes()
        }
    }
    
    private func loadFileAttributes() {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let attributes = try FileManager.default.attributesOfItem(atPath: fileEntry.url.path)
                let resourceValues = try fileEntry.url.resourceValues(forKeys: [
                    .creationDateKey,
                    .contentAccessDateKey,
                    .fileResourceTypeKey,
                    .isHiddenKey,
                    .isReadableKey,
                    .isWritableKey,
                    .isExecutableKey
                ])
                
                var allAttributes: [String: Any] = [:]
                
                // 转换 FileAttributeKey 到 String
                for (key, value) in attributes {
                    allAttributes[key.rawValue] = value
                }
                
                // 转换 URLResourceKey 到 String
                for (key, value) in resourceValues.allValues {
                    allAttributes[key.rawValue] = value
                }
                
                DispatchQueue.main.async {
                    self.fileAttributes = allAttributes
                    self.isLoading = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.isLoading = false
                }
            }
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy年MM月dd日 HH:mm:ss"
        return formatter.string(from: date)
    }
    
    private func fileTypeDescription(_ type: URLFileResourceType) -> String {
        // 使用 if-else 语句避免 switch 语句的完整性检查问题
        if type == .regular {
            return "普通文件"
        } else if type == .directory {
            return "目录"
        } else if type == .symbolicLink {
            return "符号链接"
        } else if type == .namedPipe {
            return "命名管道"
        } else if type == .socket {
            return "套接字"
        } else if type == .characterSpecial {
            return "字符设备"
        } else if type == .blockSpecial {
            return "块设备"
        } else {
            return "未知类型"
        }
    }
    
    private func shareFile() {
        let activityVC = UIActivityViewController(activityItems: [fileEntry.url], applicationActivities: nil)
        UIApplication.topViewController()?.present(activityVC, animated: true)
    }
    
    private func openInFiles() {
        UIApplication.open(fileEntry.url)
    }
}

// MARK: - Info Row
struct InfoRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
                .frame(width: 100, alignment: .leading)
            
            Text(value)
                .font(.subheadline)
                .foregroundColor(.primary)
                .lineLimit(nil)
            
            Spacer()
        }
    }
}
