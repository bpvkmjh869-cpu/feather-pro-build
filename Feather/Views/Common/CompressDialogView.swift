//
//  CompressDialogView.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI
import Zip
import Foundation

struct CompressDialogView: View {
    let files: [FileEntry]
    let onComplete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var archiveName: String = ""
    @State private var compressionLevel: CompressionLevel = .medium
    @State private var isCompressing: Bool = false
    @State private var compressionProgress: Double = 0.0
    @State private var showingError: Bool = false
    @State private var errorMessage: String = ""
    
    enum CompressionLevel: String, CaseIterable {
        case low = "低"
        case medium = "中"
        case high = "高"
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // 文件列表
                VStack(alignment: .leading, spacing: 8) {
                    Text("要压缩的文件 (\(files.count) 个)")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(files, id: \.path) { file in
                                HStack {
                                    Image(systemName: file.iconName)
                                        .foregroundColor(file.iconColor)
                                        .frame(width: 20)
                                    
                                    Text(file.name)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    
                                    Spacer()
                                    
                                    if !file.isDirectory {
                                        Text(file.sizeText)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(UIColor.systemGray6))
                                .cornerRadius(8)
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                }
                
                // 压缩设置
                VStack(alignment: .leading, spacing: 12) {
                    Text("压缩设置")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("压缩包名称")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        
                        TextField("请输入压缩包名称", text: $archiveName)
                            .textFieldStyle(.roundedBorder)
                            .onAppear {
                                if archiveName.isEmpty {
                                    archiveName = "压缩包_\(Date().timeIntervalSince1970)"
                                }
                            }
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("压缩级别")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        
                        Picker("压缩级别", selection: $compressionLevel) {
                            ForEach(CompressionLevel.allCases, id: \.self) { level in
                                Text(level.rawValue).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding()
                .background(Color(UIColor.systemGray6))
                .cornerRadius(12)
                
                // 压缩进度
                if isCompressing {
                    VStack(spacing: 8) {
                        ProgressView(value: compressionProgress, total: 1.0)
                            .progressViewStyle(LinearProgressViewStyle())
                        
                        Text("压缩中... \(Int(compressionProgress * 100))%")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // 操作按钮
                HStack(spacing: 12) {
                    Button("取消") {
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                    
                    Button("开始压缩") {
                        startCompression()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(isCompressing || archiveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
            .navigationTitle("压缩文件")
            .navigationBarTitleDisplayMode(.inline)
            .alert("错误", isPresented: $showingError) {
                Button("确定") { }
            } message: {
                Text(errorMessage)
            }
        }
    }
    
    private func startCompression() {
        isCompressing = true
        compressionProgress = 0.0
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                // 创建压缩包路径
                let parentDir = files.first?.url.deletingLastPathComponent() ?? URL.documentsDirectory
                let archiveURL = parentDir.appendingPathComponent("\(archiveName).zip")
                
                // 确保文件名唯一
                let finalArchiveURL = getUniqueArchiveURL(baseURL: archiveURL)
                
                // 创建临时目录
                let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                
                defer {
                    try? FileManager.default.removeItem(at: tempDir)
                }
                
                // 复制文件到临时目录
                for (index, file) in files.enumerated() {
                    let destination = tempDir.appendingPathComponent(file.name)
                    
                    if file.isDirectory {
                        try FileManager.default.copyItem(at: file.url, to: destination)
                    } else {
                        try FileManager.default.copyItem(at: file.url, to: destination)
                    }
                    
                    DispatchQueue.main.async {
                        self.compressionProgress = Double(index + 1) / Double(files.count) * 0.8
                    }
                }
                
                // 创建ZIP文件
                try Zip.zipFiles(paths: [tempDir], zipFilePath: finalArchiveURL, password: nil, progress: { progress in
                    DispatchQueue.main.async {
                        self.compressionProgress = 0.8 + (progress * 0.2)
                    }
                })
                
                DispatchQueue.main.async {
                    self.isCompressing = false
                    self.compressionProgress = 1.0
                    
                    // 显示成功提示
                    let alert = UIAlertController(title: "压缩完成", message: "压缩包已保存到：\(finalArchiveURL.lastPathComponent)", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
                        self.onComplete()
                        self.dismiss()
                    })
                    UIApplication.topViewController()?.present(alert, animated: true)
                }
                
            } catch {
                DispatchQueue.main.async {
                    self.isCompressing = false
                    self.errorMessage = "压缩失败：\(error.localizedDescription)"
                    self.showingError = true
                }
            }
        }
    }
    
    private func getUniqueArchiveURL(baseURL: URL) -> URL {
        var counter = 1
        var finalURL = baseURL
        
        while FileManager.default.fileExists(atPath: finalURL.path) {
            let nameWithoutExt = baseURL.deletingPathExtension().lastPathComponent
            let ext = baseURL.pathExtension
            let newName = "\(nameWithoutExt)_\(counter).\(ext)"
            finalURL = baseURL.deletingLastPathComponent().appendingPathComponent(newName)
            counter += 1
        }
        
        return finalURL
    }
}
