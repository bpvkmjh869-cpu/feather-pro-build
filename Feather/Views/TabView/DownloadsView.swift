//
//  DownloadsView.swift
//  Feather
//

import SwiftUI
import NimbleViews
import AVFoundation

struct DownloadsView: View {
    @ObservedObject var downloadManager = DownloadManager.shared
    @State private var query: String = ""
    @State private var isScanning: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingURLPrompt: Bool = false
    @State private var urlText: String = ""
    @State private var showingSettings: Bool = false
    @State private var showingBrowser: Bool = false
    @State private var browserURL: URL?
    @State private var showingInvalidQRAlert: Bool = false
    @State private var invalidQRMessage: String = ""
    
    var body: some View {
        NBNavigationView("") {
            VStack(spacing: 8) {
                _searchBar()
                List {
                    ForEach(filtered) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.fileName ?? item.url.lastPathComponent)
                                    .font(.system(size: 16, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text((item.totalBytes ?? 0).formattedByteCount)
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                            }
                            Text(item.url.absoluteString)
                                .foregroundColor(.secondary)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            
                            // 下载进度条
                            if item.state == .downloading || item.state == .waiting {
                                VStack(spacing: 2) {
                                    ProgressView(value: item.state == .downloading ? item.overallProgress : 0)
                                        .progressViewStyle(LinearProgressViewStyle(tint: item.state == .downloading ? .blue : .orange))
                                        .frame(height: 4)
                                        .background(Color.gray.opacity(0.2))
                                        .cornerRadius(2)
                                    
                                    HStack {
                                        Text(item.state == .downloading ? "\(Int(item.overallProgress * 100))%" : "等待中...")
                                            .font(.caption2)
                                            .foregroundColor(item.state == .downloading ? .blue : .orange)
                                            .fontWeight(.medium)
                                        Spacer()
                                        if item.totalBytes > 0 && item.state == .downloading {
                                            Text("\(item.bytesDownloaded.formattedByteCount) / \(item.totalBytes.formattedByteCount)")
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                }
                            }
                            
                            Text(_statusText(for: item))
                                .foregroundColor(_statusColor(for: item))
                                .font(.caption)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            _showDownloadMenu(item)
                        }
                        .overlay(alignment: .trailing) {
                            // 为失败的任务添加重试按钮
                            if item.state == .failed {
                                Button {
                                    _retryDownload(item)
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.blue)
                                        .frame(width: 32, height: 32)
                                        .background(Color.blue.opacity(0.1))
                                        .clipShape(Circle())
                                }
                                .padding(.trailing, 8)
                            }
                        }
                        .contextMenu {
                            _downloadContextMenu(for: item)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                downloadManager.removeRecord(item)
                            } label: {
                                Label("删除记录", systemImage: "trash")
                            }
                        }
                    }
                }
                .refreshable {
                    await _refreshDownloads()
                }
                .listStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .safeAreaInset(edge: .top) { _topBar() }
            .onReceive(NotificationCenter.default.publisher(for: .downloadsCleared)) { _ in
                Task {
                    await _refreshDownloads()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .allDataCleared)) { _ in
                Task {
                    await _refreshDownloads()
                }
            }
        }
    }
    
    private var filtered: [Download] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return downloadManager.downloads }
        return downloadManager.downloads.filter { ($0.fileName ?? $0.url.lastPathComponent).localizedCaseInsensitiveContains(query) }
    }
    
    private func _refreshDownloads() async {
        print("🔍 DownloadsView: 下拉刷新下载列表")
        // 下载列表的刷新主要是重新加载DownloadManager中的数据
        // DownloadManager会自动更新@Published属性，UI会自动响应
        await MainActor.run {
            // 触发UI更新
            downloadManager.objectWillChange.send()
        }
    }
    
    @ViewBuilder private func _topBar() -> some View {
        ZStack {
            (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)).ignoresSafeArea(edges: .top)
            Text("下载管理")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
            HStack {
                Spacer()
                Menu {
                    Button("扫一扫") { isScanning = true }
                    Button("网址") { showingURLPrompt = true }
                    Button("书签") { }
                    Button("配置") { showingSettings = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 56)
    }
    
    @ViewBuilder private func _searchBar() -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(.localized("搜索"), text: $query).textFieldStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(UIColor.systemGray6)))
        .sheet(isPresented: $isScanning) {
            QRScannerView { code in
                isScanning = false
                print("🔍 DownloadsView: 扫描到二维码: \(code ?? "nil")")
                
                if let s = code, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    // 清理二维码内容
                    let cleanedCode = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    print("🔍 DownloadsView: 清理后的二维码: \(cleanedCode)")
                    
                    if let url = URL(string: cleanedCode) {
                        print("🔍 DownloadsView: 成功解析URL: \(url)")
                        _handleURLInput(url)
                    } else {
                        print("🔍 DownloadsView: URL解析失败: \(cleanedCode)")
                        _showInvalidQRCodeAlert(cleanedCode)
                    }
                } else {
                    print("🔍 DownloadsView: 二维码内容为空")
                    _showInvalidQRCodeAlert("二维码内容为空")
                }
            }
        }
        .alert("输入下载链接", isPresented: $showingURLPrompt) {
            TextField("https://", text: $urlText)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
            Button("取消", role: .cancel) { urlText = "" }
            Button("确定") {
                let trimmedURL = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: trimmedURL) {
                    _handleURLInput(url)
                }
                urlText = ""
            }
        } message: {
            Text("请输入要下载的文件链接")
        }
        .onChange(of: showingURLPrompt) { isShowing in
            if isShowing {
                // 异步获取粘贴板内容，避免阻塞主线程
                DispatchQueue.global(qos: .userInitiated).async {
                    let clipboardContent = UIPasteboard.general.string
                    
                    DispatchQueue.main.async {
                        if let content = clipboardContent,
                           !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            // 检查粘贴板内容是否看起来像URL
                            if content.hasPrefix("http://") || 
                               content.hasPrefix("https://") ||
                               content.contains(".") {
                                urlText = content
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showingSettings) { DownloadSettingsView() }
        .sheet(isPresented: $showingBrowser) {
            if let browserURL = browserURL {
                WebBrowserView(url: browserURL)
            }
        }
        .alert("二维码无效", isPresented: $showingInvalidQRAlert) {
            Button("确定") { }
        } message: {
            Text(invalidQRMessage)
        }
    }
}

// MARK: - QR Scanner
// 使用新的QRScannerView组件，已移至独立文件

// MARK: - Settings Sheet
fileprivate struct DownloadSettingsView: View {
    @AppStorage("Feather.download.maxConcurrency") private var maxConcurrency: Int = 2
    @AppStorage("Feather.download.speedLimitKBps") private var speedLimitKBps: Int = 0 // 0=不限速
    @AppStorage("Feather.download.autoImport") private var autoImport: Bool = true
    @AppStorage("Feather.download.autoDeleteAfterImport") private var autoDeleteAfterImport: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("并发与限速")) {
                    Stepper(value: $maxConcurrency, in: 1...6) {
                        HStack { Text("最大并发"); Spacer(); Text("\(maxConcurrency)") }
                    }
                    VStack(alignment: .leading) {
                        HStack { Text("下载限速"); Spacer(); Text(speedLimitKBps == 0 ? "不限速" : "\(speedLimitKBps) KB/s").foregroundColor(.secondary) }
                        Slider(value: Binding(get: { Double(speedLimitKBps) }, set: { speedLimitKBps = Int($0) }), in: 0...20480, step: 128)
                    }
                }
                Section(header: Text("自动处理")) {
                    Toggle("下载完成自动导入", isOn: $autoImport)
                    Toggle("导入后自动删除", isOn: $autoDeleteAfterImport)
                }
            }
            .navigationTitle("配置")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// ScannerController已移至独立的ScannerViewController.swift文件

// MARK: - Helpers
extension DownloadsView {
    fileprivate func _handleURLInput(_ url: URL) {
        if _isDirectDownloadURL(url) {
            // 直接下载链接，立即开始下载
            _ = downloadManager.startDownload(from: url, id: "FeatherManualDownload_\(UUID().uuidString)")
        } else {
            // 网页链接，打开内置浏览器
            browserURL = url
            showingBrowser = true
        }
    }
    
    fileprivate func _isDirectDownloadURL(_ url: URL) -> Bool {
        let pathExtension = url.pathExtension.lowercased()
        let directDownloadExtensions = ["ipa", "zip", "dmg", "pkg", "deb", "apk", "exe", "msi"]
        
        // 排除常见的页面文件类型
        let pageExtensions = ["php", "html", "htm", "asp", "aspx", "jsp", "py", "rb", "go", "js", "css", "xml", "json"]
        if pageExtensions.contains(pathExtension) {
            return false
        }
        
        // 检查URL是否包含下载相关的关键词
        let urlString = url.absoluteString.lowercased()
        let downloadKeywords = ["download", "file", "attachment", "direct"]
        let hasDownloadKeyword = downloadKeywords.contains { urlString.contains($0) }
        
        return directDownloadExtensions.contains(pathExtension) || hasDownloadKeyword
    }
    
    fileprivate func _statusText(for d: Download) -> String {
        switch d.state {
        case .waiting:
            return "等待中"
        case .downloading:
            let percent = Int((d.totalBytes > 0 ? Double(d.bytesDownloaded) / Double(d.totalBytes) : d.progress) * 100)
            return "下载中 \(percent)%"
        case .completed:
            if d.totalBytes > 0 { return "下载完成 (\(d.totalBytes.formattedByteCount))" }
            return "下载完成"
        case .failed:
            return "已失败"
        }
    }
    
    fileprivate func _statusColor(for d: Download) -> Color {
        switch d.state {
        case .waiting:
            return .orange
        case .downloading:
            return .blue
        case .completed:
            return .green
        case .failed:
            return .red
        }
    }
    
    // MARK: - Download Actions
    private func _showDownloadMenu(_ item: Download) {
        let alert = UIAlertController(title: item.fileName ?? item.url.lastPathComponent, message: nil, preferredStyle: .actionSheet)
        
        // 重试下载（仅限失败的任务）
        if item.state == .failed {
            alert.addAction(UIAlertAction(title: "重试下载", style: .default) { _ in
                self._retryDownload(item)
            })
        }
        
        
        // 导入应用库（仅限IPA文件）
        if item.state == .completed && item.url.pathExtension.lowercased() == "ipa" {
            alert.addAction(UIAlertAction(title: "导入应用库", style: .default) { _ in
                self._importToLibrary(item)
            })
        }
        
        // 分享
        alert.addAction(UIAlertAction(title: "分享", style: .default) { _ in
            self._shareDownload(item)
        })
        
        // 删除
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { _ in
            self._deleteDownload(item)
        })
        
        // 取消
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        
        // iPad支持
        if let popover = alert.popoverPresentationController {
            popover.sourceView = UIApplication.topViewController()?.view
            popover.sourceRect = CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    @ViewBuilder
    private func _downloadContextMenu(for item: Download) -> some View {
        // 重试下载（仅限失败的任务）
        if item.state == .failed {
            Button("重试下载", systemImage: "arrow.clockwise") {
                _retryDownload(item)
            }
        }
        
        
        // 导入应用库（仅限IPA文件）
        if item.state == .completed && item.url.pathExtension.lowercased() == "ipa" {
            Button("导入应用库", systemImage: "plus.circle") {
                _importToLibrary(item)
            }
        }
        
        // 分享
        Button("分享", systemImage: "square.and.arrow.up") {
            _shareDownload(item)
        }
        
        Divider()
        
        // 删除
        Button("删除", systemImage: "trash", role: .destructive) {
            _deleteDownload(item)
        }
    }
    
    private func _viewFileLocation(_ item: Download) {
        guard item.state == .completed else { return }
        
        // 获取下载文件的本地路径
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let downloadsPath = documentsPath.appendingPathComponent("Downloads")
        let fileName = item.fileName ?? item.url.lastPathComponent
        let fileURL = downloadsPath.appendingPathComponent(fileName)
        
        if FileManager.default.fileExists(atPath: fileURL.path) {
            // 打开文件管理器到该文件位置
            let fileManager = UIDocumentInteractionController(url: fileURL)
            fileManager.presentOpenInMenu(from: CGRect.zero, in: UIApplication.topViewController()?.view ?? UIView(), animated: true)
        } else {
            // 文件不存在，显示提示
            let alert = UIAlertController(title: "文件不存在", message: "下载的文件可能已被移动或删除", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .default))
            UIApplication.topViewController()?.present(alert, animated: true)
        }
    }
    
    private func _importToLibrary(_ item: Download) {
        guard item.state == .completed && item.url.pathExtension.lowercased() == "ipa" else { return }
        
        // 获取下载文件的本地路径
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let downloadsPath = documentsPath.appendingPathComponent("Downloads")
        let fileName = item.fileName ?? item.url.lastPathComponent
        let fileURL = downloadsPath.appendingPathComponent(fileName)
        
        if FileManager.default.fileExists(atPath: fileURL.path) {
            // 显示导入进度
            let progressAlert = UIAlertController(title: "正在导入", message: "请稍候...", preferredStyle: .alert)
            UIApplication.topViewController()?.present(progressAlert, animated: true)
            
            // 使用FR.handlePackageFile来处理IPA文件导入
            FR.handlePackageFile(fileURL) { error in
                DispatchQueue.main.async {
                    progressAlert.dismiss(animated: true) {
                        if let error = error {
                            let errorAlert = UIAlertController(title: "导入失败", message: "导入过程中出现错误：\(error.localizedDescription)", preferredStyle: .alert)
                            errorAlert.addAction(UIAlertAction(title: "确定", style: .default))
                            UIApplication.topViewController()?.present(errorAlert, animated: true)
                        } else {
                            let successAlert = UIAlertController(title: "导入成功", message: "应用已成功导入到应用库", preferredStyle: .alert)
                            successAlert.addAction(UIAlertAction(title: "确定", style: .default))
                            UIApplication.topViewController()?.present(successAlert, animated: true)
                        }
                    }
                }
            }
        } else {
            let alert = UIAlertController(title: "文件不存在", message: "下载的文件可能已被移动或删除", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .default))
            UIApplication.topViewController()?.present(alert, animated: true)
        }
    }
    
    private func _shareDownload(_ item: Download) {
        // 获取下载文件的本地路径
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let downloadsPath = documentsPath.appendingPathComponent("Downloads")
        let fileName = item.fileName ?? item.url.lastPathComponent
        let fileURL = downloadsPath.appendingPathComponent(fileName)
        
        if FileManager.default.fileExists(atPath: fileURL.path) {
            // 分享文件
            let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
            UIApplication.topViewController()?.present(activityVC, animated: true)
        } else {
            // 分享下载链接
            let activityVC = UIActivityViewController(activityItems: [item.url], applicationActivities: nil)
            UIApplication.topViewController()?.present(activityVC, animated: true)
        }
    }
    
    private func _retryDownload(_ item: Download) {
        print("🔄 DownloadsView: 重试下载任务: \(item.fileName)")
        
        // 重置下载状态和进度
        if let index = downloadManager.getDownloadIndex(by: item.id) {
            let download = downloadManager.downloads[index]
            
            // 重置状态
            download.state = .waiting
            download.progress = 0.0
            download.bytesDownloaded = 0
            download.totalBytes = 0
            download.finishedAt = nil
            
            // 取消现有任务（如果有）
            download.task?.cancel()
            download.task = nil
            download.resumeData = nil
            
            // 重新开始下载
            downloadManager.resumeDownload(download)
            
            // 显示重试提示
            let alert = UIAlertController(title: "重试下载", message: "正在重新开始下载 \(item.fileName)", preferredStyle: .alert)
            UIApplication.topViewController()?.present(alert, animated: true)
            
            // 1秒后自动关闭提示
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                alert.dismiss(animated: true)
            }
        }
    }
    
    private func _deleteDownload(_ item: Download) {
        let alert = UIAlertController(title: "删除下载", message: "确定要删除这个下载记录吗？", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { _ in
            // 删除下载记录
            self.downloadManager.removeRecord(item)
            
            // 如果文件存在，也删除文件
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let downloadsPath = documentsPath.appendingPathComponent("Downloads")
            let fileName = item.fileName ?? item.url.lastPathComponent
            let fileURL = downloadsPath.appendingPathComponent(fileName)
            
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _showInvalidQRCodeAlert(_ message: String) {
        invalidQRMessage = "扫描到的二维码内容无效：\(message)\n\n请确保二维码包含有效的下载链接或网页地址。"
        showingInvalidQRAlert = true
    }
}
